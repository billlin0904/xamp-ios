import Foundation

// USB capability cannot be inferred from a PCM sample-rate listing. The user
// must confirm their DAC supports DoP, and the active route is checked again
// immediately before opening/starting the native output.
enum AudioOutputMode: String, CaseIterable {
    case pcm
    case dsd64DoP

    static let preferenceKey = "audioOutputMode"
    static let confirmationKey = "usbDACSupportsDoP"
    static var preferred: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .pcm
    }
}

struct DoPRouteRequirements {
    let confirmed: Bool
    let isWired: Bool
    let channels: Int
    let sampleRate: Double
    let volume: Float

    var failure: String? {
        if !confirmed { return "請先在設定確認 USB DAC 支援 DSD64 DoP。" }
        if !isWired || channels != 2 { return "PCM → DSD 需要外接支援 DoP 的雙聲道 USB DAC；無法使用喇叭、藍牙或 AirPlay。" }
        if !sampleRate.isFinite || abs(sampleRate - 176_400) > 0.01 { return "USB DAC 未提供 176.4 kHz 輸出，無法啟動 DSD64 DoP（目前 \(Int(sampleRate.isFinite ? max(0, min(sampleRate, 1_000_000)) : 0)) Hz）。" }
        if volume != 1 { return "DoP 需要系統音量維持 100%，請先降低 DAC／擴大機音量，再調整 iPhone 音量；播放音量請從 DAC 控制。" }
        return nil
    }
}
