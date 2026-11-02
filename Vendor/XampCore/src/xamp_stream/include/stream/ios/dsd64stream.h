#pragma once
#include <stream/ios/pcmfilestream.h>
#include <pcm_dsd_converter.h>
#include <array>
#include <bit>
#include <vector>
#include <cstdint>

namespace xamp::stream::ios {
struct DsdStreamFormat {
    double sourceRate = 0;
    uint32_t pcmRate = 0, dsdRate = 0, carrierRate = 0;
};
// Bounded PCM -> DSD64/128 producer. read() returns stereo 16-bit DoP payloads,
// not PCM samples. Marker insertion belongs to the render consumer so idle
// frames cannot break the alternating marker sequence.
class Dsd64Stream final {
public:
    ~Dsd64Stream();
    void open(const std::string& path, ResamplerSettings settings = {}, bool direct128 = false);
    static DsdStreamFormat formatForSourceRate(double sourceRate, bool direct128);
    const DsdStreamFormat& format() const noexcept { return format_; }
    bool usesPCMResampling() const noexcept { return decoder_.usesResampling(); }
    void close() noexcept;
    uint32_t read(uint16_t* payloads, uint32_t frames);
    void seek(double seconds);
    double duration() const noexcept { return decoder_.duration(); }
    static constexpr double carrierRate = 176400;
    static constexpr double pcmRate = 44100;
private:
    bool refill();
    PcmFileStream decoder_;
    pcm_dsd_converter* converter_ = nullptr;
    std::array<float, 2048> pcm_{};
    std::array<double, 2048> doubles_{};
    std::array<uint8_t, 32768> raw_{};
    size_t pcm_pos_ = 0, pcm_frames_ = 0, raw_pos_ = 0, raw_size_ = 0;
    bool source_eof_ = false, finished_ = false;
    DsdStreamFormat format_{};
};
// Signed 24-bit DoP left aligned in a native 32-bit container.
inline int32_t dopSample(uint16_t payload, uint8_t marker) noexcept {
    return std::bit_cast<int32_t>((uint32_t(marker) << 24) | (uint32_t(payload) << 8));
}
}
