import SwiftUI

struct KaraokeClock {
    static func presentationTime(position: Double, sampledAt: TimeInterval, now: TimeInterval,
                                 playing: Bool, duration: Double) -> Double {
        guard position.isFinite else { return 0 }
        let advance = playing && now.isFinite && sampledAt.isFinite ? min(max(0, now - sampledAt), 0.15) : 0
        return min(max(0, position + advance), max(0, duration))
    }
    static func fraction(at time: Double, start: Double, end: Double?) -> Double {
        guard time.isFinite, start.isFinite, time >= start else { return 0 }
        guard let end, end.isFinite, end > start else { return 1 }
        return min(max((time - start) / (end - start), 0), 1)
    }
}

struct KaraokeWordAttribute: TextAttribute {
    let id: Int
    let start: Double
    let end: Double?
}

/// SwiftUI shapes and wraps the original text. Timings attach to runs, not to
/// Unicode scalars: ligatures, combining marks and emoji keep native shaping.
struct KaraokeTextRenderer: TextRenderer {
    var time: Double
    var glow = true
    var unsung = Color("PlayerSecondaryText")
    var sung = Color("LyricHighlight")
    var animatableData: Double { get { time } set { time = newValue } }
    var displayPadding: EdgeInsets { EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var widths: [Int: CGFloat] = [:]
        for line in layout {
            for run in line {
                if let word = run[KaraokeWordAttribute.self] { widths[word.id, default: 0] += run.typographicBounds.rect.width }
            }
        }
        var consumed: [Int: CGFloat] = [:]
        for line in layout {
            for run in line {
                var base = context
                base.addFilter(.colorMultiply(unsung))
                base.draw(run)
                guard let word = run[KaraokeWordAttribute.self] else { continue }
                let bounds = run.typographicBounds.rect
                let fraction = KaraokeClock.fraction(at: time, start: word.start, end: word.end)
                let reveal = min(max((widths[word.id] ?? 0) * fraction - consumed[word.id, default: 0], 0), bounds.width)
                consumed[word.id, default: 0] += bounds.width
                guard reveal > 0 else { continue }
                let x = run.layoutDirection == .rightToLeft ? bounds.maxX - reveal : bounds.minX
                var lit = context
                lit.clip(to: Path(CGRect(x: x, y: bounds.minY - 2, width: reveal, height: bounds.height + 4)))
                lit.addFilter(.colorMultiply(sung))
                if glow { lit.addFilter(.shadow(color: sung.opacity(0.35), radius: 3)) }
                lit.draw(run)
            }
        }
    }
}

struct KaraokeLyricText: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let line: LyricLine
    let nextLineStart: Double?
    let position: Double
    let sampledAt: TimeInterval
    let playing: Bool
    let duration: Double

    private var timedText: Text {
        line.words.enumerated().reduce(Text("")) { value, item in
            value + Text(item.element.text).customAttribute(KaraokeWordAttribute(
                id: item.offset, start: item.element.start,
                end: line.wordEnd(at: item.offset, nextLineStart: nextLineStart)))
        }
    }
    var body: some View {
        let text = timedText.font(.custom("Inter-Bold", size: 32, relativeTo: .title)).foregroundStyle(.white)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing || reduceMotion)) { _ in
            text.textRenderer(KaraokeTextRenderer(time: KaraokeClock.presentationTime(
                position: position, sampledAt: sampledAt, now: ProcessInfo.processInfo.systemUptime,
                playing: playing && !reduceMotion, duration: duration), glow: !reduceMotion))
        }
        .accessibilityLabel(line.text)
    }
}
