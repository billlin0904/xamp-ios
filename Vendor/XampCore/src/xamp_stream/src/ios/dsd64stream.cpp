#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <stream/ios/dsd64stream.h>
#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace xamp::stream::ios {
namespace {
void check(int code) {
    if (code != PCM_DSD_OK && code != PCM_DSD_FINISHED)
        throw std::runtime_error(pcm_dsd_status_string(code));
}
}
Dsd64Stream::~Dsd64Stream() { close(); }
void Dsd64Stream::close() noexcept {
    pcm_dsd_destroy(converter_); converter_ = nullptr;
    decoder_.close();
    pcm_pos_ = pcm_frames_ = raw_pos_ = raw_size_ = 0;
    source_eof_ = finished_ = false;
    format_ = {};
}
DsdStreamFormat Dsd64Stream::formatForSourceRate(double source, bool direct128) {
    if (!std::isfinite(source) || source < 8000 || source > 768000)
        throw std::invalid_argument("Invalid PCM source rate");
    if (!direct128) return {source, 44100, 2822400, 176400};
    // Keep the source clock family. 96k -> 48k * 128 = 6.144MHz;
    // modulation interpolates by 64 internally, never 96k -> 44.1k PCM.
    const auto rate = uint32_t(source);
    const bool supported = source == double(rate) &&
        (rate == 44100 || rate == 48000 || rate == 88200 || rate == 96000 ||
         rate == 176400 || rate == 192000 || rate == 352800 || rate == 384000);
    if (!supported) throw std::invalid_argument("Direct DSD128 requires a 44.1/48k clock-family source from 44.1 to 384kHz; PCM resampling is disabled");
    const auto base = rate % 44100 == 0 ? 44100u : 48000u;
    return {source, rate, base * 128, base * 128 / 16};
}
void Dsd64Stream::open(const std::string& path, ResamplerSettings settings, bool direct128) {
    close();
    try {
        if (direct128) decoder_.openNative(path);
        else decoder_.open(path, pcmRate, settings);
        format_ = formatForSourceRate(decoder_.sourceSampleRate(), direct128);
        if (direct128 && (decoder_.usesResampling() || decoder_.outputSampleRate() != format_.pcmRate))
            throw std::runtime_error("Direct DSD128 unexpectedly changed the PCM sample rate");
        pcm_dsd_config config; pcm_dsd_default_config(&config);
        config.input_sample_rate = format_.pcmRate; config.channels = 2; config.dsd_multiplier = direct128 ? 128 : 64;
        check(pcm_dsd_create(&config, &converter_));
        if (pcm_dsd_output_sample_rate(converter_) != format_.dsdRate)
            throw std::runtime_error("DSD converter output rate mismatch");
    } catch (...) { close(); throw; }
}
bool Dsd64Stream::refill() {
    raw_pos_ = raw_size_ = 0;
    while (!finished_) {
        if (pcm_pos_ == pcm_frames_ && !source_eof_) {
            pcm_frames_ = decoder_.read(pcm_.data(), 1024); pcm_pos_ = 0;
            source_eof_ = pcm_frames_ == 0;
            for (size_t i = 0; i < pcm_frames_ * 2; ++i) doubles_[i] = pcm_[i];
        }
        size_t used = 0, written = 0;
        if (source_eof_) {
            const int result = pcm_dsd_flush(converter_, raw_.data(), raw_.size(), &written);
            check(result); finished_ = result == PCM_DSD_FINISHED;
        } else {
            check(pcm_dsd_process(converter_, doubles_.data() + pcm_pos_ * 2,
                pcm_frames_ - pcm_pos_, raw_.data(), raw_.size(), &used, &written));
            pcm_pos_ += used;
            if (used == 0 && written == 0) throw std::runtime_error("DSD converter made no progress");
        }
        raw_size_ = written;
        if (written) return true; // FINISHED can carry final bytes.
    }
    return false;
}
uint32_t Dsd64Stream::read(uint16_t* payloads, uint32_t frames) {
    if (!converter_ || !payloads || frames == 0 || frames > 8192)
        throw std::invalid_argument("Read 1...8192 DSD carrier frames");
    uint32_t count = 0;
    while (count < frames) {
        uint8_t pair[4] = {0x69, 0x69, 0x69, 0x69};
        size_t n = 0;
        while (n < 4) {
            if (raw_pos_ == raw_size_ && !refill()) break;
            pair[n++] = raw_[raw_pos_++];
        }
        if (n == 0) break;
        if (n != 2 && n != 4) throw std::runtime_error("Incomplete stereo DSD byte pair");
        payloads[count * 2] = uint16_t(pair[0]) << 8 | pair[2];
        payloads[count * 2 + 1] = uint16_t(pair[1]) << 8 | pair[3];
        ++count;
    }
    return count;
}
void Dsd64Stream::seek(double seconds) {
    if (!converter_ || !std::isfinite(seconds)) throw std::invalid_argument("Invalid DSD seek");
    const auto target = uint64_t(std::clamp(seconds, 0.0, duration()) * format_.pcmRate);
    const auto warm = std::min<uint64_t>(target, 4096);
    decoder_.seek(double(target - warm) / format_.pcmRate);
    check(pcm_dsd_reset(converter_));
    pcm_pos_ = pcm_frames_ = raw_pos_ = raw_size_ = 0;
    source_eof_ = finished_ = false;
    std::array<uint16_t, 4096> discard{};
    uint64_t remaining = warm * format_.carrierRate / format_.pcmRate;
    while (remaining) {
        const auto count = read(discard.data(), uint32_t(std::min<uint64_t>(remaining, 2048)));
        if (!count) break;
        remaining -= count;
    }
}
}
#endif
