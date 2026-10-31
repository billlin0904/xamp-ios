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
    using DopRender = void (*)(void*, int32_t*, uint32_t) noexcept;
    void openDoP(double sample_rate, DopRender render, void* context);
    void start();
    void stop() noexcept;
    void close() noexcept;
private:
    static OSStatus callback(void*, AudioUnitRenderActionFlags*, const AudioTimeStamp*, UInt32, UInt32, AudioBufferList*) noexcept;
    AudioUnit unit_ = nullptr;
    Render render_ = nullptr;
    DopRender dop_render_ = nullptr;
    void* context_ = nullptr;
};
}
