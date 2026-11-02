import Foundation
import XampCore

enum ResamplingEngine: Int, CaseIterable, Identifiable {
    case apple, soxr, r8brain, libsamplerate
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .apple: "Apple 系統"
        case .soxr: "SoXR"
        case .r8brain: "r8brain"
        case .libsamplerate: "libsamplerate"
        }
    }
}

enum ResamplingQuality: Int, CaseIterable, Identifiable {
    case fast, balanced, best
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .fast: "省電"
        case .balanced: "均衡"
        case .best: "最高品質"
        }
    }
}

struct ResamplingSettings: Equatable {
    static let engineKey = "resamplingEngine"
    static let qualityKey = "resamplingQuality"
    static let rateKey = "resamplingPCMRate"
    static let phaseKey = "resamplingMinimumPhase"
    static let rates = [0, 44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000]
    var engine: ResamplingEngine = .apple
    var quality: ResamplingQuality = .best
    var pcmRate = 0
    var minimumPhase = false

    init(engine: ResamplingEngine = .apple, quality: ResamplingQuality = .best, pcmRate: Int = 0, minimumPhase: Bool = false) {
        self.engine = engine; self.quality = quality
        self.pcmRate = Self.rates.contains(pcmRate) ? pcmRate : 0
        self.minimumPhase = minimumPhase
    }
    init(defaults: UserDefaults) {
        self.init(engine: ResamplingEngine(rawValue: defaults.integer(forKey: Self.engineKey)) ?? .apple,
                  quality: defaults.object(forKey: Self.qualityKey).flatMap { ($0 as? Int).flatMap(ResamplingQuality.init(rawValue:)) } ?? .best,
                  pcmRate: defaults.integer(forKey: Self.rateKey), minimumPhase: defaults.bool(forKey: Self.phaseKey))
    }
    static var preferred: Self { Self(defaults: .standard) }
    func targetRate(sourceRate: Double, mode: AudioOutputMode) -> Double {
        if mode == .dsd64DoP { return 44100 }
        if mode == .dsd128DirectDoP { return sourceRate }
        return pcmRate == 0 ? sourceRate : Double(pcmRate)
    }
    var coreOptions: XAMPResamplerOptions {
        let result = XAMPResamplerOptions()
        result.engine = engine.rawValue; result.quality = quality.rawValue
        result.minimumPhase = engine == .soxr && minimumPhase
        return result
    }
    static func rateTitle(_ rate: Double) -> String {
        String(format: "%g kHz", rate / 1000)
    }
    func path(source: Double, output: Double, mode: AudioOutputMode) -> String {
        if mode == .dsd128DirectDoP {
            guard let format = try? DoPFormat.plan(sourceRate: source, mode: mode) else {
                return "PCM \(Self.rateTitle(source)) → DSD128（不支援此來源取樣率）"
            }
            return "PCM \(Self.rateTitle(source))（不做 PCM 重採樣）→ DSD128 \(format.dsdTitle) → DoP \(Self.rateTitle(format.carrierRate))"
        }
        let target = mode == .dsd64DoP ? 44100.0 : output
        let conversion = abs(source - target) > 0.01
            ? "\(engine.title) → \(Self.rateTitle(target))"
            : "\(Self.rateTitle(target))（不重採樣）"
        let pcm = "PCM \(Self.rateTitle(source)) → \(conversion)"
        return mode == .dsd64DoP ? "\(pcm) → DSD64 2.8224 MHz → DoP 176.4 kHz" : pcm
    }
}
