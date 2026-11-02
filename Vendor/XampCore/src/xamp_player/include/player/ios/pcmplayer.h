#pragma once
#include <memory>
#include <string>
#include <stream/ios/resamplersettings.h>

namespace xamp::player::ios {
// iOS transport: PCM plus an opt-in, USB-only experimental DSD64/DoP path.
class PcmPlayer final {
public:
    PcmPlayer();
    ~PcmPlayer();
    PcmPlayer(const PcmPlayer&) = delete;
    PcmPlayer& operator=(const PcmPlayer&) = delete;
    void open(const std::string& path, double output_rate, stream::ios::ResamplerSettings settings = {});
    void openDoP(const std::string& path, stream::ios::ResamplerSettings settings = {}, bool direct128 = false);
    // Callable from a route/volume notification: atomics only, no transport mutation.
    void invalidateDoP() noexcept;
    void play();
    void pause() noexcept;
    void stop() noexcept;
    void seek(double seconds);
    double duration() const noexcept;
    double position() const noexcept;
    bool isPlaying() const noexcept;
    bool isFinished() const noexcept;
    bool hasError() const noexcept;
private:
    class Impl;
    std::unique_ptr<Impl> impl_;
};
}
