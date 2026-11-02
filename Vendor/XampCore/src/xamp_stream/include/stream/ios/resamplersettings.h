#pragma once
namespace xamp::stream::ios {
enum class ResamplerEngine { apple = 0, soxr = 1, r8brain = 2, samplerate = 3 };
struct ResamplerSettings {
    ResamplerEngine engine = ResamplerEngine::apple;
    int quality = 2; // 0 fast, 1 balanced, 2 best.
    bool minimum_phase = false; // SoXR only; other engines remain linear phase.
};
}
