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
void RemoteIOOutput::start() { check(AudioOutputUnitStart(unit_), "Start RemoteIO"); }
void RemoteIOOutput::stop() noexcept { if (unit_) AudioOutputUnitStop(unit_); }
void RemoteIOOutput::close() noexcept {
    if (unit_) { stop(); AudioUnitUninitialize(unit_); AudioComponentInstanceDispose(unit_); }
    unit_ = nullptr; render_ = nullptr; context_ = nullptr;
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
    self->render_(self->context_, static_cast<float*>(buffer.mData), frames);
    return noErr;
}
}

#endif // XAMP_OS_IOS
