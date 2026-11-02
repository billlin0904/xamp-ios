#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <output_device/ios/remoteiooutput.h>
#include <cstring>
#include <stdexcept>
#include <string>

namespace xamp::output_device::ios {
namespace {
void check(OSStatus status, const char* operation) {
    if (status != noErr) throw std::runtime_error(std::string(operation) + " (" + std::to_string(status) + ")");
}
}
RemoteIOOutput::~RemoteIOOutput() { close(); }
void RemoteIOOutput::open(double rate, Render render, void* context) {
    close();
    AudioComponentDescription description{};
    description.componentType = kAudioUnitType_Output;
    description.componentSubType = kAudioUnitSubType_RemoteIO;
    description.componentManufacturer = kAudioUnitManufacturer_Apple;
    auto component = AudioComponentFindNext(nullptr, &description);
    if (!component) throw std::runtime_error("RemoteIO output unavailable");
    check(AudioComponentInstanceNew(component, &unit_), "Create RemoteIO");
    try {
        render_ = render; context_ = context;
        AudioStreamBasicDescription format{};
        format.mSampleRate = rate;
        format.mFormatID = kAudioFormatLinearPCM;
        format.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagsNativeEndian;
        format.mBytesPerPacket = format.mBytesPerFrame = 2 * sizeof(float);
        format.mFramesPerPacket = 1; format.mChannelsPerFrame = 2; format.mBitsPerChannel = 32;
        check(AudioUnitSetProperty(unit_, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, sizeof(format)), "Set RemoteIO format");
        AURenderCallbackStruct callback_info{&callback, this};
        check(AudioUnitSetProperty(unit_, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback_info, sizeof(callback_info)), "Set RemoteIO callback");
        check(AudioUnitInitialize(unit_), "Initialize RemoteIO");
    } catch (...) { close(); throw; }
}
void RemoteIOOutput::openDoP(double rate, DopRender render, void* context) {
    // iOS has no macOS HAL hog mode. Require matching actual hardware rate;
    // the app additionally requires an explicitly confirmed USB DoP DAC.
    open(rate, nullptr, context);
    AudioUnitUninitialize(unit_);
    try {
        render_ = nullptr; dop_render_ = render;
        AudioStreamBasicDescription format{};
        format.mSampleRate = rate; format.mFormatID = kAudioFormatLinearPCM;
        format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsAlignedHigh | kAudioFormatFlagsNativeEndian;
        format.mBytesPerPacket = format.mBytesPerFrame = 8;
        format.mFramesPerPacket = 1; format.mChannelsPerFrame = 2; format.mBitsPerChannel = 24;
        check(AudioUnitSetProperty(unit_, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &format, sizeof(format)), "Set 24-bit DoP format");
        check(AudioUnitInitialize(unit_), "Initialize DoP output");
        AudioStreamBasicDescription actual{}; UInt32 size = sizeof(actual);
        check(AudioUnitGetProperty(unit_, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &actual, &size), "Read hardware output rate");
        if (actual.mFormatID != kAudioFormatLinearPCM || actual.mSampleRate != rate || actual.mChannelsPerFrame != 2 || actual.mBitsPerChannel < 24)
            throw std::runtime_error("USB output must remain stereo at " + std::to_string(uint32_t(rate)) + " Hz with at least 24-bit precision for DoP");
        size = sizeof(actual);
        check(AudioUnitGetProperty(unit_, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &actual, &size), "Read DoP client format");
        if (actual.mSampleRate != rate || actual.mBitsPerChannel != 24 || actual.mBytesPerFrame != 8 ||
            !(actual.mFormatFlags & kAudioFormatFlagIsSignedInteger) || !(actual.mFormatFlags & kAudioFormatFlagIsAlignedHigh))
            throw std::runtime_error("RemoteIO did not preserve the requested DoP client format");
    } catch (...) { close(); throw; }
}
void RemoteIOOutput::start() { check(AudioOutputUnitStart(unit_), "Start RemoteIO"); }
void RemoteIOOutput::stop() noexcept { if (unit_) AudioOutputUnitStop(unit_); }
void RemoteIOOutput::close() noexcept {
    if (unit_) { stop(); AudioUnitUninitialize(unit_); AudioComponentInstanceDispose(unit_); }
    unit_ = nullptr; render_ = nullptr; dop_render_ = nullptr; context_ = nullptr;
}
OSStatus RemoteIOOutput::callback(void* context, AudioUnitRenderActionFlags*, const AudioTimeStamp*, UInt32, UInt32 frames, AudioBufferList* buffers) noexcept {
    // The render thread only clears/copies preallocated PCM and updates atomics.
    // No file access, locks, logging, Swift callbacks or allocations here.
    if (!buffers) return kAudio_ParamError;
    for (UInt32 i = 0; i < buffers->mNumberBuffers; ++i)
        if (buffers->mBuffers[i].mData) std::memset(buffers->mBuffers[i].mData, 0, buffers->mBuffers[i].mDataByteSize);
    if (buffers->mNumberBuffers != 1 || frames > UINT32_MAX / (2 * sizeof(float))) return kAudio_ParamError;
    auto& buffer = buffers->mBuffers[0];
    if (!buffer.mData || buffer.mDataByteSize < frames * 2 * sizeof(float)) return kAudio_ParamError;
    auto* self = static_cast<RemoteIOOutput*>(context);
    if (self->dop_render_) self->dop_render_(self->context_, static_cast<int32_t*>(buffer.mData), frames);
    else if (self->render_) self->render_(self->context_, static_cast<float*>(buffer.mData), frames);
    return noErr;
}
}

#endif // XAMP_OS_IOS
