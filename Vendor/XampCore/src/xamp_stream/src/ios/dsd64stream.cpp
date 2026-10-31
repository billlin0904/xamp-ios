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
}
void Dsd64Stream::open(const std::string& path) {
    close();
    try {
        // Fixed 44.1 kHz intermediate produces standard 2.8224 MHz DSD64.
        // AudioToolbox resamples other source rates before modulation.
        decoder_.open(path, pcmRate);
        pcm_dsd_config config; pcm_dsd_default_config(&config);
        config.input_sample_rate = 44100; config.channels = 2; config.dsd_multiplier = 64;
        check(pcm_dsd_create(&config, &converter_));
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
    const auto target = uint64_t(std::clamp(seconds, 0.0, duration()) * pcmRate);
    const auto warm = std::min<uint64_t>(target, 4096);
    decoder_.seek(double(target - warm) / pcmRate);
    check(pcm_dsd_reset(converter_));
    pcm_pos_ = pcm_frames_ = raw_pos_ = raw_size_ = 0;
    source_eof_ = finished_ = false;
    std::array<uint16_t, 4096> discard{};
    uint64_t remaining = warm * 4;
    while (remaining) {
        const auto count = read(discard.data(), uint32_t(std::min<uint64_t>(remaining, 2048)));
        if (!count) break;
        remaining -= count;
    }
}
}
#endif
