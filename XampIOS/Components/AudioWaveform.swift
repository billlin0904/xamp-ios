import Foundation
import XampCore
import SwiftUI

enum WaveformSamples {
    /// Decode in bounded chunks off the main actor. Values describe the file, not live DSP.
    nonisolated static func read(_ url: URL, count: Int = 96) throws -> [Double] {
        guard count > 0, count <= 1024 else { return [] }
        let decoder = XAMPCoreDecoder()
        let rate = 22050.0
        try decoder.load(url: url, sampleRate: rate)
        let totalFrames = max(1, decoder.duration * rate)
        var energy = Array(repeating: 0.0, count: count)
        var sampleCounts = Array(repeating: 0, count: count)
        var offset = 0
        while true {
            try Task.checkCancellation()
            let data = try decoder.read(frames: 8192)
            if data.isEmpty { break }
            data.withUnsafeBytes { raw in
                let frames = raw.count / (2 * MemoryLayout<Float>.size)
                for frame in 0..<frames {
                    let bin = min(count - 1, Int(Double(offset + frame) / totalFrames * Double(count)))
                    for channel in 0..<2 {
                        let index = (frame * 2 + channel) * MemoryLayout<Float>.size
                        let amplitude = Double(raw.loadUnaligned(fromByteOffset: index, as: Float.self))
                        if amplitude.isFinite {
                            energy[bin] += amplitude * amplitude
                            sampleCounts[bin] += 1
                        }
                    }
                }
                offset += frames
            }
        }
        // A multi-second maximum is nearly full scale throughout many mastered
        // songs. RMS measures actual energy, so isolated transients cannot turn
        // the whole seek waveform into equal-height bars. Silence stays zero.
        let rms = zip(energy, sampleCounts).map { sqrt($0.0 / Double(max(1, $0.1))) }
        let ceiling = max(rms.max() ?? 0, 0.001)
        return rms.map { min($0 / ceiling, 1) }
    }
}

private actor WaveformCache {
    static let shared = WaveformCache()
    private var values: [String: [Double]] = [:]
    private var order: [String] = []

    func read(_ url: URL) async throws -> [Double] {
        let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let key = "\(url.absoluteString):\(attributes.fileSize ?? -1):\(attributes.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        if let cached = values[key] { return cached }
        let worker = Task.detached(priority: .utility) { try WaveformSamples.read(url) }
        let samples = try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: { worker.cancel() }
        try Task.checkCancellation()
        if values[key] == nil { order.append(key) }
        values[key] = samples
        while order.count > 12 { values.removeValue(forKey: order.removeFirst()) }
        return samples
    }
}

struct AudioWaveform: View {
    var url: URL?
    var position: Double
    var duration: Double
    var enabled: Bool
    var onSeek: (Double) -> Void
    @State private var samples: [Double] = []
    @State private var scrubFraction: Double?

    private var fraction: Double { min(max(scrubFraction ?? position / max(duration, 1), 0), 1) }

    var body: some View {
        Group {
            if samples.isEmpty {
                Slider(value: Binding(get: { position }, set: onSeek), in: 0...max(duration, 1))
                    .disabled(!enabled)
                    .accessibilityLabel("播放進度")
                    .accessibilityValue(Track.timeString(position))
            } else {
                GeometryReader { geometry in
                    Canvas { context, size in
                        let step = size.width / CGFloat(samples.count)
                        for (index, value) in samples.enumerated() {
                            let height = max(2, value * (size.height - 8))
                            let rect = CGRect(x: CGFloat(index) * step, y: (size.height - height) / 2,
                                              width: max(1, step * 0.38), height: height)
                            context.fill(Path(roundedRect: rect, cornerRadius: 1),
                                         with: .color(Double(index) / Double(samples.count) <= fraction ? Color("PrimaryText") : Color("PlayerSecondaryText").opacity(0.55)))
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard enabled else { return }
                            scrubFraction = min(max(value.location.x / max(geometry.size.width, 1), 0), 1)
                        }
                        .onEnded { _ in
                            if enabled, let scrubFraction { onSeek(scrubFraction * duration) }
                            scrubFraction = nil
                        })
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放進度")
                .accessibilityValue(Track.timeString(position))
                .accessibilityHint("向上或向下調整五秒")
                .accessibilityAdjustableAction { direction in
                    guard enabled else { return }
                    switch direction {
                    case .increment: onSeek(min(position + 5, duration))
                    case .decrement: onSeek(max(position - 5, 0))
                    @unknown default: break
                    }
                }
            }
        }
        .frame(height: 44)
        .disabled(!enabled)
        .task(id: url) {
            samples = []
            scrubFraction = nil
            guard let url else { return }
            let values = (try? await WaveformCache.shared.read(url)) ?? []
            guard !Task.isCancelled else { return }
            samples = values
        }
    }
}
