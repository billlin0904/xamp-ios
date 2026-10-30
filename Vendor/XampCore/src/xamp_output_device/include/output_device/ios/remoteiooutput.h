#pragma once
#include <AudioToolbox/AudioToolbox.h>

namespace xamp::output_device::ios {
class RemoteIOOutput final {
public:
    using Render = void (*)(void*, float*, uint32_t) noexcept;
    RemoteIOOutput() = default;
    ~RemoteIOOutput();
    RemoteIOOutput(const RemoteIOOutput&) = delete;
    RemoteIOOutput& operator=(const RemoteIOOutput&) = delete;
    void open(double sample_rate, Render render, void* context);
    void start();
    void stop() noexcept;
    void close() noexcept;
private:
    static OSStatus callback(void*, AudioUnitRenderActionFlags*, const AudioTimeStamp*, UInt32, UInt32, AudioBufferList*) noexcept;
    AudioUnit unit_ = nullptr;
    Render render_ = nullptr;
    void* context_ = nullptr;
};
}
