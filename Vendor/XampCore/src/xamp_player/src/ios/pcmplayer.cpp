#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <player/ios/pcmplayer.h>
#include <stream/ios/pcmfilestream.h>
#include <stream/ios/dsd64stream.h>
#include <array>
#include <output_device/ios/remoteiooutput.h>
#include <base/audiobuffer.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <thread>
#include <vector>
#include <stdexcept>

namespace xamp::player::ios {
class PcmPlayer::Impl {
public:
    // All transport methods are serialized by the Swift MainActor. Decoder
    // access transfers between that thread and the worker only after join().
    stream::ios::PcmFileStream decoder;
    base::AudioBuffer<float> fifo;
    stream::ios::Dsd64Stream dsd;
    base::AudioBuffer<uint16_t> dop_fifo;
    std::array<uint16_t, 8192 * 2> dop_chunk{}, dop_scratch{};
    std::atomic<bool> dop{false}, dop_invalidated{false};
    uint8_t marker = 0x05;
    std::vector<float> chunk = std::vector<float>(4096 * 2);
    std::thread worker;
    std::atomic<bool> quit{false}, eof{false}, finished{false}, failed{false}, playing{false};
    std::atomic<uint64_t> rendered{0};
    double rate = 0, start_position = 0;
    bool loaded = false;
    output_device::ios::RemoteIOOutput output;

    ~Impl() { pause(); }
    void pause() noexcept {
        output.stop();
        playing.store(false);
        quit.store(true);
        if (worker.joinable()) worker.join();
    }
    double duration() const noexcept { return dop.load() ? dsd.duration() : decoder.duration(); }
    void fillDoP(bool prime) {
        const size_t goal = size_t(rate * (prime ? 0.5 : 2.0)) * 2;
        while (!eof.load() && dop_fifo.getAvailableRead() < goal && dop_fifo.getAvailableWrite() >= dop_chunk.size()) {
            if (!prime && quit.load()) break;
            const auto frames = dsd.read(dop_chunk.data(), 8192);
            if (frames == 0) { eof.store(true); break; }
            if (!dop_fifo.tryWrite(dop_chunk.data(), frames * 2)) throw std::runtime_error("DSD queue overflow");
        }
    }
    static void renderDoP(void* context, int32_t* target, uint32_t frames) noexcept {
        auto* self = static_cast<Impl*>(context);
        if (frames > 8192) {
            self->failed.store(true); self->playing.store(false); self->quit.store(true); return;
        }
        if (self->failed.load() || self->dop_invalidated.load()) return; // Output layer preclears.
        size_t copied = 0;
        if (self->playing.load(std::memory_order_acquire))
            self->dop_fifo.tryRead(self->dop_scratch.data(), size_t(frames) * 2, copied);
        const auto real_frames = copied / 2;
        for (uint32_t i = 0; i < frames; ++i) {
            for (size_t ch = 0; ch < 2; ++ch) {
                const uint16_t payload = i < real_frames ? self->dop_scratch[i * 2 + ch] : 0x6969;
                target[i * 2 + ch] = stream::ios::dopSample(payload, self->marker);
            }
            self->marker = self->marker == 0x05 ? 0xfa : 0x05;
        }
        self->rendered.fetch_add(real_frames, std::memory_order_relaxed);
        if (self->playing.load() && real_frames < frames) {
            if (self->eof.load(std::memory_order_acquire) && self->dop_fifo.getAvailableRead() == 0) {
                // Wait one more callback so the last real buffer has played.
                if (real_frames == 0) { self->finished.store(true); self->playing.store(false); }
            } else {
                // Preserve this buffer's markers/idle, then fail closed. Never
                // continue a stream that cannot sustain its real-time deadline.
                self->failed.store(true); self->playing.store(false); self->quit.store(true);
            }
        }
    }
    void fill() {
        while (!eof.load() && fifo.getAvailableWrite() >= chunk.size()) {
            const auto frames = decoder.read(chunk.data(), 4096);
            if (frames == 0) { eof.store(true); break; }
            if (!fifo.tryWrite(chunk.data(), frames * 2)) throw std::runtime_error("PCM queue overflow");
        }
    }
    static void render(void* context, float* target, uint32_t frames) noexcept {
        auto* self = static_cast<Impl*>(context);
        if (!self->playing.load(std::memory_order_acquire)) return;
        size_t copied = 0;
        self->fifo.tryRead(target, size_t(frames) * 2, copied);
        self->rendered.fetch_add(copied / 2, std::memory_order_relaxed);
        // EOF is published after the final write. Recheck the FIFO after the
        // acquire so a concurrent final write cannot be mistaken for a drain.
        if (copied == 0 && self->eof.load(std::memory_order_acquire) && self->fifo.getAvailableRead() == 0) {
            self->finished.store(true);
            self->playing.store(false);
        }
    }
    void play() {
        if (!loaded) throw std::runtime_error("No audio loaded");
        if (playing.load()) return;
        pause();
        if (failed.load() || dop_invalidated.load()) throw std::runtime_error("Audio decoder failed; reload the track");
        // Prime the bounded queue before output starts, including after seek.
        if (dop.load()) fillDoP(true); else fill();
        quit.store(false);
        playing.store(true);
        worker = std::thread([this] {
            try {
                while (!quit.load(std::memory_order_acquire)) {
                    if (dop.load()) fillDoP(false); else fill();
                    if (eof.load()) break;
                    std::this_thread::sleep_for(std::chrono::milliseconds(10));
                }
            } catch (...) { failed.store(true); playing.store(false); }
        });
        try { output.start(); }
        catch (...) { pause(); throw; }
    }
};
PcmPlayer::PcmPlayer() : impl_(std::make_unique<Impl>()) {}
PcmPlayer::~PcmPlayer() = default;
void PcmPlayer::open(const std::string& path, double rate, stream::ios::ResamplerSettings settings) {
    stop();
    try {
        impl_->decoder.open(path, rate, settings);
        impl_->rate = rate;
        impl_->fifo.resize(static_cast<size_t>(rate) * 2 + 1); // One second, stereo.
        impl_->output.open(rate, &Impl::render, impl_.get());
        impl_->loaded = true;
    } catch (...) { stop(); throw; }
}
void PcmPlayer::openDoP(const std::string& path, stream::ios::ResamplerSettings settings, bool direct128) {
    stop();
    try {
        impl_->dsd.open(path, settings, direct128);
        impl_->rate = impl_->dsd.format().carrierRate;
        impl_->dop_fifo.resize(size_t(impl_->rate * 2) * 2 + 1);
        impl_->marker = 0x05;
        impl_->output.openDoP(impl_->rate, &Impl::renderDoP, impl_.get());
        impl_->dop.store(true); impl_->loaded = true;
    } catch (...) { stop(); throw; }
}
void PcmPlayer::invalidateDoP() noexcept {
    if (!impl_->dop.load()) return;
    impl_->dop_invalidated.store(true); impl_->playing.store(false); impl_->quit.store(true);
}
void PcmPlayer::play() {
    if (impl_->finished.load()) seek(0);
    impl_->play();
}
void PcmPlayer::pause() noexcept { impl_->pause(); }
void PcmPlayer::stop() noexcept {
    impl_->pause();
    impl_->output.close();
    impl_->decoder.close();
    impl_->dsd.close(); impl_->dop_fifo.clear(); impl_->dop.store(false);
    impl_->fifo.clear();
    impl_->rendered.store(0);
    impl_->start_position = 0;
    impl_->loaded = false;
    impl_->eof.store(false); impl_->finished.store(false); impl_->failed.store(false); impl_->dop_invalidated.store(false);
}
void PcmPlayer::seek(double seconds) {
    if (!impl_->loaded || !std::isfinite(seconds)) throw std::invalid_argument("Invalid seek");
    if (impl_->dop.load() && (impl_->failed.load() || impl_->dop_invalidated.load()))
        throw std::runtime_error("DoP output changed or underrun; reload the track");
    const bool resume = impl_->playing.load();
    impl_->pause();
    const double target = std::clamp(seconds, 0.0, duration());
    impl_->fifo.clear();
    if (impl_->dop.load()) { impl_->dop_fifo.clear(); impl_->dsd.seek(target); impl_->marker = 0x05; }
    else impl_->decoder.seek(target);
    impl_->start_position = target;
    impl_->rendered.store(0);
    impl_->eof.store(false); impl_->finished.store(false); impl_->failed.store(false);
    if (resume) impl_->play();
}
double PcmPlayer::duration() const noexcept { return impl_->duration(); }
double PcmPlayer::position() const noexcept {
    return impl_->rate > 0 ? std::min(duration(), impl_->start_position + double(impl_->rendered.load()) / impl_->rate) : 0;
}
bool PcmPlayer::isPlaying() const noexcept { return impl_->playing.load(); }
bool PcmPlayer::isFinished() const noexcept { return impl_->finished.load(); }
bool PcmPlayer::hasError() const noexcept { return impl_->failed.load() || impl_->dop_invalidated.load(); }
}

#endif // XAMP_OS_IOS
