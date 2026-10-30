#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <stream/ios/pcmfilestream.h>
#include <cmath>
#include <algorithm>
#include <stdexcept>

namespace xamp::stream::ios {
namespace {
void check(OSStatus status, const char* operation) {
    if (status != noErr) throw std::runtime_error(std::string(operation) + " (" + std::to_string(status) + ")");
}
}
PcmFileStream::~PcmFileStream() { close(); }
void PcmFileStream::close() noexcept {
    if (file_) ExtAudioFileDispose(file_);
    file_ = nullptr; duration_ = 0; source_rate_ = 0;
}
void PcmFileStream::open(const std::string& path, double output_rate) {
    close();
    if (!std::isfinite(output_rate) || output_rate < 8000 || output_rate > 768000)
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
        duration_ = double(frames) / source_rate_;
        if (!std::isfinite(duration_) || duration_ <= 0) throw std::runtime_error("Empty audio file");
        source_format_ = base::AudioFormat(base::DataFormat::FORMAT_PCM, source.mChannelsPerFrame,
            source.mBitsPerChannel, source.mSampleRate);
        AudioStreamBasicDescription client{};
        client.mSampleRate = output_rate;
        client.mFormatID = kAudioFormatLinearPCM;
        client.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagsNativeEndian;
        client.mBytesPerPacket = client.mBytesPerFrame = 2 * sizeof(float);
        client.mFramesPerPacket = 1;
        client.mChannelsPerFrame = 2;
        client.mBitsPerChannel = 32;
        check(ExtAudioFileSetProperty(file_, kExtAudioFileProperty_ClientDataFormat, sizeof(client), &client), "Configure PCM decoder");
        // Validate decoding now, so corrupt/unsupported imports never enter the library.
        float validation[512 * 2];
        if (read(validation, 512) == 0) throw std::runtime_error("Audio file has no decodable frames");
        seek(0);
    } catch (...) { close(); throw; }
}
uint32_t PcmFileStream::read(float* samples, uint32_t frames) {
    if (!file_ || frames > UINT32_MAX / (2 * sizeof(float))) throw std::runtime_error("Invalid decoder read");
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
}
}

#endif // XAMP_OS_IOS
