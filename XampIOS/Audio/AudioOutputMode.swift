import Foundation
import XampCore

// USB capability cannot be inferred from a PCM sample-rate listing. The user
// must confirm their DAC supports DoP, and the active route is checked again
// immediately before opening/starting the native output.
enum AudioOutputMode: String, CaseIterable, Sendable {
    case pcm
    case dsd64DoP
    case dsd128DirectDoP
    var isDoP: Bool { self != .pcm }

    static let preferenceKey = "audioOutputMode"
    static let confirmationKey = "usbDACSupportsDoP"
    static let dsd128ConfirmationKey = "usbDACSupportsDSD128DoP"
    static var preferred: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .pcm
    }
}

/// The native C++ plan is authoritative for decoder, modulator and USB rates.
struct DoPFormat: Equatable, Sendable {
    let sourceRate: Double
    let pcmRate: Double
    let dsdRate: Double
    let carrierRate: Double
    let usesPCMResampling: Bool
    var dsdTitle: String { String(format: "%g MHz", dsdRate / 1_000_000) }

    private init(_ values: [String: NSNumber]) throws {
        guard let source = values["sourceRate"], let pcm = values["pcmRate"],
              let dsd = values["dsdRate"], let carrier = values["carrierRate"],
              let resampling = values["usesPCMResampling"] else { throw CocoaError(.coderReadCorrupt) }
        sourceRate = source.doubleValue; pcmRate = pcm.doubleValue
        dsdRate = dsd.doubleValue; carrierRate = carrier.doubleValue
        usesPCMResampling = resampling.boolValue
    }
    static func plan(sourceRate: Double, mode: AudioOutputMode) throws -> Self {
        try Self(XAMPCore.dsdFormat(sampleRate: sourceRate, direct128: mode == .dsd128DirectDoP))
    }
    static func inspect(_ url: URL, mode: AudioOutputMode) throws -> Self {
        try Self(XAMPCore.dsdFormat(at: url, direct128: mode == .dsd128DirectDoP))
    }
}

struct DoPRouteRequirements {
    let confirmed: Bool
    let isWired: Bool
    let channels: Int
    let sampleRate: Double
    let volume: Float
    var requiredSampleRate: Double = 176_400
    var modeLabel: String = "DSD64"

    var failure: String? {
        if !confirmed { return "請先在設定確認 USB DAC 支援 \(modeLabel) DoP。" }
        if !isWired || channels != 2 { return "PCM → DSD 需要外接支援 DoP 的雙聲道 USB DAC；無法使用喇叭、藍牙或 AirPlay。" }
        if !sampleRate.isFinite || !requiredSampleRate.isFinite || abs(sampleRate - requiredSampleRate) > 0.01 {
            return "USB DAC 未提供 \(ResamplingSettings.rateTitle(requiredSampleRate)) 輸出，無法啟動 \(modeLabel) DoP（目前 \(Int(sampleRate.isFinite ? max(0, min(sampleRate, 1_000_000)) : 0)) Hz）。"
        }
        if volume != 1 { return "DoP 需要系統音量維持 100%，請先降低 DAC／擴大機音量，再調整 iPhone 音量；播放音量請從 DAC 控制。" }
        return nil
    }
}
