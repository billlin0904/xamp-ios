#pragma once
#include <memory>
#include <string>

namespace xamp::player::ios {
// iOS PCM profile: the desktop state machine/DSP/DSD implementation remains
// separate until its additional dependencies and output modes are ported.
class PcmPlayer final {
public:
    PcmPlayer();
    ~PcmPlayer();
    PcmPlayer(const PcmPlayer&) = delete;
    PcmPlayer& operator=(const PcmPlayer&) = delete;
    void open(const std::string& path, double output_rate);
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
