#include <base/base.h>
#ifdef XAMP_OS_IOS
#include <player/ios/pcmplayer.h>
#include <stream/ios/pcmfilestream.h>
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
        if (failed.load()) throw std::runtime_error("Audio decoder failed; reload the track");
        // Prime the bounded queue before output starts, including after seek.
        fill();
        quit.store(false);
        playing.store(true);
        worker = std::thread([this] {
            try {
                while (!quit.load(std::memory_order_acquire)) {
                    fill();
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
void PcmPlayer::open(const std::string& path, double rate) {
    stop();
    try {
        impl_->decoder.open(path, rate);
        impl_->rate = rate;
        impl_->fifo.resize(static_cast<size_t>(rate) * 2 + 1); // One second, stereo.
        impl_->output.open(rate, &Impl::render, impl_.get());
        impl_->loaded = true;
    } catch (...) { stop(); throw; }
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
    impl_->fifo.clear();
    impl_->rendered.store(0);
    impl_->start_position = 0;
    impl_->loaded = false;
    impl_->eof.store(false); impl_->finished.store(false); impl_->failed.store(false);
}
void PcmPlayer::seek(double seconds) {
    if (!impl_->loaded || !std::isfinite(seconds)) throw std::invalid_argument("Invalid seek");
    const bool resume = impl_->playing.load();
    impl_->pause();
    const double target = std::clamp(seconds, 0.0, duration());
    impl_->fifo.clear();
    impl_->decoder.seek(target);
    impl_->start_position = target;
    impl_->rendered.store(0);
    impl_->eof.store(false); impl_->finished.store(false); impl_->failed.store(false);
    if (resume) impl_->play();
}
double PcmPlayer::duration() const noexcept { return impl_->decoder.duration(); }
double PcmPlayer::position() const noexcept {
    return impl_->rate > 0 ? std::min(duration(), impl_->start_position + double(impl_->rendered.load()) / impl_->rate) : 0;
}
bool PcmPlayer::isPlaying() const noexcept { return impl_->playing.load(); }
bool PcmPlayer::isFinished() const noexcept { return impl_->finished.load(); }
bool PcmPlayer::hasError() const noexcept { return impl_->failed.load(); }
}

#endif // XAMP_OS_IOS
