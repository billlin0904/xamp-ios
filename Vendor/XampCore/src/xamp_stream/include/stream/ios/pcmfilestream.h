#pragma once
#include <base/audioformat.h>
#include <AudioToolbox/AudioToolbox.h>
#include <string>

namespace xamp::stream::ios {
// A streaming iOS decoder. The client format matches the active output route;
// AudioToolbox performs any necessary sample-rate/channel conversion.
class PcmFileStream final {
public:
    PcmFileStream() = default;
    ~PcmFileStream();
    PcmFileStream(const PcmFileStream&) = delete;
    PcmFileStream& operator=(const PcmFileStream&) = delete;
    void open(const std::string& path, double output_rate);
    void close() noexcept;
    uint32_t read(float* interleaved_stereo, uint32_t frames);
    void seek(double seconds);
    double duration() const noexcept { return duration_; }
    const base::AudioFormat& sourceFormat() const noexcept { return source_format_; }
private:
    ExtAudioFileRef file_ = nullptr;
    base::AudioFormat source_format_;
    double duration_ = 0;
    double source_rate_ = 0;
};
}
