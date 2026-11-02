#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <stream/ios/pcmfilestream.h>
#include <cmath>
#include <algorithm>
#include <stdexcept>
#include <array>
#include <vector>
#include <soxr.h>
#include <samplerate.h>
#include <CDSPResampler.h>

namespace xamp::stream::ios {
namespace {
void check(OSStatus status, const char* operation) {
    if (status != noErr) throw std::runtime_error(std::string(operation) + " (" + std::to_string(status) + ")");
}
}
// Decoder-worker only: bounded blocks, persistent filters, and explicit EOF draining.
// The real-time RemoteIO consumer only reads the existing PCM/DoP FIFO.
class PcmFileStream::Resampler {
public:
    static constexpr size_t block = 2048;
    Resampler(double source, double target, ResamplerSettings options, uint64_t frames)
        : engine(options.engine), ratio(target / source), remaining(frames) {
        if (options.quality < 0 || options.quality > 2) throw std::invalid_argument("Invalid resampling quality");
        const auto capacity = size_t(std::ceil(block * std::max(1.0, ratio))) + 65536;
        scratch.resize(capacity * 2);
        if (engine == ResamplerEngine::soxr) {
            soxr_error_t error = nullptr;
            auto io = soxr_io_spec(SOXR_FLOAT32_I, SOXR_FLOAT32_I);
            auto q = soxr_quality_spec(options.quality == 0 ? SOXR_MQ : options.quality == 1 ? SOXR_HQ : SOXR_VHQ, 0);
            q.phase_response = options.minimum_phase ? 0 : 50;
            auto runtime = soxr_runtime_spec(1);
            sox = soxr_create(source, target, 2, &error, &io, &q, &runtime);
            if (!sox || error) { if (sox) soxr_delete(sox); sox = nullptr; throw std::runtime_error(error ? error : "Create SoXR"); }
        } else if (engine == ResamplerEngine::samplerate) {
            int error = 0;
            src = src_new(options.quality == 0 ? SRC_SINC_FASTEST : options.quality == 1 ? SRC_SINC_MEDIUM_QUALITY : SRC_SINC_BEST_QUALITY, 2, &error);
            if (!src) throw std::runtime_error(src_strerror(error));
        } else if (engine == ResamplerEngine::r8brain) {
            const double attenuation[] = {96, 144, 180};
            for (auto& channel : r8) channel = std::make_unique<r8b::CDSPResampler>(source, target, block, 2.0, attenuation[options.quality]);
        } else throw std::invalid_argument("Unknown resampling engine");
    }
    ~Resampler() { if (sox) soxr_delete(sox); if (src) src_delete(src); }
    uint32_t read(PcmFileStream& owner, float* output, uint32_t frames) {
        uint32_t written = 0;
        while (written < frames && remaining) {
            if (position == pending.size()) {
                pending.clear(); position = 0;
                if (!refill(owner)) break;
            }
            auto count = std::min<uint64_t>({uint64_t(frames - written), uint64_t((pending.size() - position) / 2), remaining});
            std::copy_n(pending.data() + position, count * 2, output + written * 2);
            written += count; position += count * 2; remaining -= count;
        }
        return written;
    }
private:
    bool refill(PcmFileStream& owner) {
        for (size_t attempts = 0; attempts < 4096; ++attempts) {
            if (finished) return false;
            uint32_t count = eof ? 0 : owner.readSource(input.data(), block);
            if (count == 0) eof = true;
            if (engine == ResamplerEngine::r8brain) {
                if (eof) input.fill(0); // Drain filter latency, bounded by the expected output duration.
                const auto n = eof ? block : count;
                for (size_t i = 0; i < n; ++i) { left[i] = input[i * 2]; right[i] = input[i * 2 + 1]; }
                double *l = nullptr, *r = nullptr;
                auto length = r8[0]->process(left.data(), int(n), l);
                if (length != r8[1]->process(right.data(), int(n), r)) throw std::runtime_error("r8brain channel mismatch");
                pending.resize(size_t(length) * 2);
                for (int i = 0; i < length; ++i) { pending[i * 2] = float(l[i]); pending[i * 2 + 1] = float(r[i]); }
            } else {
                size_t used = 0;
                do {
                    size_t consumed = 0, generated = 0;
                    if (engine == ResamplerEngine::soxr) {
                        auto error = soxr_process(sox, eof ? nullptr : input.data() + used * 2, count - used, &consumed,
                            scratch.data(), scratch.size() / 2, &generated);
                        if (error) throw std::runtime_error(error);
                    } else {
                        SRC_DATA data{};
                        data.data_in = input.data() + used * 2; data.input_frames = count - used;
                        data.data_out = scratch.data(); data.output_frames = scratch.size() / 2;
                        data.src_ratio = ratio; data.end_of_input = eof;
                        const auto error = src_process(src, &data);
                        if (error) throw std::runtime_error(src_strerror(error));
                        consumed = data.input_frames_used; generated = data.output_frames_gen;
                    }
                    pending.insert(pending.end(), scratch.begin(), scratch.begin() + generated * 2);
                    used += consumed;
                    if (!consumed && !generated) {
                        if (!eof && used < count) throw std::runtime_error("Resampler made no progress");
                        if (eof) finished = true;
                        break;
                    }
                } while (used < count);
            }
            if (!pending.empty()) return true;
        }
        throw std::runtime_error("Resampler could not drain its filter");
    }
    ResamplerEngine engine;
    double ratio;
    uint64_t remaining;
    soxr_t sox = nullptr;
    SRC_STATE* src = nullptr;
    std::unique_ptr<r8b::CDSPResampler> r8[2];
    std::array<float, block * 2> input{};
    std::array<double, block> left{}, right{};
    std::vector<float> scratch, pending;
    size_t position = 0;
    bool eof = false, finished = false;
};
PcmFileStream::PcmFileStream() = default;

PcmFileStream::~PcmFileStream() { close(); }
void PcmFileStream::close() noexcept {
    if (file_) ExtAudioFileDispose(file_);
    file_ = nullptr; duration_ = 0; source_rate_ = 0; output_rate_ = 0; resampler_.reset();
}
void PcmFileStream::open(const std::string& path, double output_rate, ResamplerSettings settings) {
    if (output_rate == 0) { close(); throw std::invalid_argument("Invalid output sample rate"); }
    openImpl(path, output_rate, settings);
}
void PcmFileStream::openNative(const std::string& path) { openImpl(path, 0, {}); }
void PcmFileStream::openImpl(const std::string& path, double output_rate, ResamplerSettings settings) {
    close();
    if (!std::isfinite(output_rate) || (output_rate != 0 && (output_rate < 8000 || output_rate > 768000)))
        throw std::invalid_argument("Invalid output sample rate");
    auto url = CFURLCreateFromFileSystemRepresentation(nullptr,
        reinterpret_cast<const UInt8*>(path.data()), path.size(), false);
    if (!url) throw std::runtime_error("Invalid audio file path");
    const auto status = ExtAudioFileOpenURL(url, &file_);
    CFRelease(url);
    check(status, "Open audio file");
    try {
        AudioStreamBasicDescription source{};
        UInt32 bytes = sizeof(source);
        check(ExtAudioFileGetProperty(file_, kExtAudioFileProperty_FileDataFormat, &bytes, &source), "Read audio format");
        if (!std::isfinite(source.mSampleRate) || source.mSampleRate <= 0 || source.mChannelsPerFrame == 0)
            throw std::runtime_error("Invalid audio format");
        SInt64 frames = 0;
        bytes = sizeof(frames);
        check(ExtAudioFileGetProperty(file_, kExtAudioFileProperty_FileLengthFrames, &bytes, &frames), "Read audio length");
        source_rate_ = source.mSampleRate;
        if (output_rate == 0) output_rate = source_rate_;
        duration_ = double(frames) / source_rate_;
        if (!std::isfinite(duration_) || duration_ <= 0) throw std::runtime_error("Empty audio file");
        source_format_ = base::AudioFormat(base::DataFormat::FORMAT_PCM, source.mChannelsPerFrame,
            source.mBitsPerChannel, source.mSampleRate);
        AudioStreamBasicDescription client{};
        settings_ = settings; output_rate_ = output_rate;
        client.mSampleRate = settings.engine == ResamplerEngine::apple ? output_rate : source_rate_;
        client.mFormatID = kAudioFormatLinearPCM;
        client.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagsNativeEndian;
        client.mBytesPerPacket = client.mBytesPerFrame = 2 * sizeof(float);
        client.mFramesPerPacket = 1;
        client.mChannelsPerFrame = 2;
        client.mBitsPerChannel = 32;
        check(ExtAudioFileSetProperty(file_, kExtAudioFileProperty_ClientDataFormat, sizeof(client), &client), "Configure PCM decoder");
        if (settings.engine != ResamplerEngine::apple && source_rate_ != output_rate_)
            resampler_ = std::make_unique<Resampler>(source_rate_, output_rate_, settings_, uint64_t(std::llround(duration_ * output_rate_)));
        // Validate decoding now, so corrupt/unsupported imports never enter the library.
        float validation[512 * 2];
        if (read(validation, 512) == 0) throw std::runtime_error("Audio file has no decodable frames");
        seek(0);
    } catch (...) { close(); throw; }
}
uint32_t PcmFileStream::read(float* samples, uint32_t frames) {
    if (!file_ || frames > UINT32_MAX / (2 * sizeof(float))) throw std::runtime_error("Invalid decoder read");
    if (resampler_) return resampler_->read(*this, samples, frames);
    return readSource(samples, frames);
}
uint32_t PcmFileStream::readSource(float* samples, uint32_t frames) {
    AudioBufferList buffers{};
    buffers.mNumberBuffers = 1;
    buffers.mBuffers[0] = {2, frames * UInt32(2 * sizeof(float)), samples};
    check(ExtAudioFileRead(file_, &frames, &buffers), "Decode audio");
    return frames;
}
void PcmFileStream::seek(double seconds) {
    if (!file_ || !std::isfinite(seconds)) throw std::invalid_argument("Invalid seek");
    const auto frame = static_cast<SInt64>(std::clamp(seconds, 0.0, duration_) * source_rate_);
    check(ExtAudioFileSeek(file_, frame), "Seek audio");
    if (resampler_) resampler_ = std::make_unique<Resampler>(source_rate_, output_rate_, settings_,
        uint64_t(std::llround(std::max(0.0, duration_ - double(frame) / source_rate_) * output_rate_)));
}
}

#endif // XAMP_OS_IOS
