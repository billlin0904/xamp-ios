#pragma once
#include <base/audioformat.h>
#include <AudioToolbox/AudioToolbox.h>
#include <string>
#include <memory>
#include <stream/ios/resamplersettings.h>

namespace xamp::stream::ios {
// A streaming iOS decoder. The client format matches the active output route;
// AudioToolbox performs any necessary sample-rate/channel conversion.
class PcmFileStream final {
public:
    PcmFileStream();
    ~PcmFileStream();
    PcmFileStream(const PcmFileStream&) = delete;
    PcmFileStream& operator=(const PcmFileStream&) = delete;
    void open(const std::string& path, double output_rate, ResamplerSettings settings = {});
    // Decode at the file's actual sample rate. No PCM SRC is constructed.
    void openNative(const std::string& path);
    void close() noexcept;
    uint32_t read(float* interleaved_stereo, uint32_t frames);
    void seek(double seconds);
    double duration() const noexcept { return duration_; }
    const base::AudioFormat& sourceFormat() const noexcept { return source_format_; }
    double sourceSampleRate() const noexcept { return source_rate_; }
    double outputSampleRate() const noexcept { return output_rate_; }
    bool usesResampling() const noexcept { return source_rate_ != output_rate_; }
private:
    void openImpl(const std::string& path, double output_rate, ResamplerSettings settings);
    class Resampler;
    std::unique_ptr<Resampler> resampler_;
    ResamplerSettings settings_;
    double output_rate_ = 0;
    uint32_t readSource(float* samples, uint32_t frames);
    ExtAudioFileRef file_ = nullptr;
    base::AudioFormat source_format_;
    double duration_ = 0;
    double source_rate_ = 0;
};
}
