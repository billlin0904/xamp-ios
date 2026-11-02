import CoreText
import SwiftUI
import UIKit

/// Core Text owns the ruby layout and shaping. Playback only changes clipping;
/// neither the MeCab dictionary nor text shaping runs on every animation frame.
struct KaraokeRubyLine: UIViewRepresentable {
    let line: LyricLine
    let ruby: [LyricRuby]
    let nextStart: Double?
    let time: Double
    let fontSize: CGFloat
    let current: Bool
    let trailing: Bool

    func makeUIView(context: Context) -> KaraokeRubyView { KaraokeRubyView() }
    func updateUIView(_ view: KaraokeRubyView, context: Context) {
        view.configure(line: line, ruby: ruby, nextStart: nextStart, fontSize: fontSize, current: current, trailing: trailing)
        view.time = time
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: KaraokeRubyView, context: Context) -> CGSize? {
        uiView.fittingSize(width: proposal.width ?? 300)
    }
}

final class KaraokeRubyView: UIView {
    private var line = LyricLine(id: 0, start: nil, text: "", words: [])
    private var ruby: [LyricRuby] = []
    private var nextStart: Double?
    private var fontSize: CGFloat = 36
    private var current = false
    private var trailing = false
    private var normal: CTLine?
    private var sung: CTLine?
    private var layoutWidth: CGFloat = -1
    private var textWidth: CGFloat = 0
    private var ascent: CGFloat = 0
    private var descent: CGFloat = 0
    private var intervals: [(NSRange, Double, Double?)] = []
    var time: Double = 0 { didSet { if oldValue != time { setNeedsDisplay() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false; backgroundColor = .clear; isUserInteractionEnabled = false
        isAccessibilityElement = false; accessibilityElementsHidden = true
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    func configure(line: LyricLine, ruby: [LyricRuby], nextStart: Double?, fontSize: CGFloat, current: Bool, trailing: Bool) {
        guard self.line != line || self.ruby != ruby || self.nextStart != nextStart || self.fontSize != fontSize || self.current != current || self.trailing != trailing else { return }
        self.line = line; self.ruby = ruby; self.nextStart = nextStart; self.fontSize = fontSize
        self.current = current; self.trailing = trailing; layoutWidth = -1
        var offset = 0
        intervals = line.words.enumerated().map { index, word in
            let range = NSRange(location: offset, length: word.text.utf16.count); offset += range.length
            return (range, word.start, line.wordEnd(at: index, nextLineStart: nextStart))
        }
        invalidateIntrinsicContentSize(); setNeedsLayout(); setNeedsDisplay()
    }

    private func shaped(size: CGFloat, color: UIColor) -> CTLine {
        let font = CTFontCreateWithName("Inter-Bold" as CFString, size, nil)
        let text = NSMutableAttributedString(string: line.text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ])
        for item in ruby where item.location >= 0 && item.end <= text.length && item.length > 0 {
            let annotation = CTRubyAnnotationCreateWithAttributes(.center, .none, .before, item.reading as CFString,
                [kCTRubyAnnotationSizeFactorAttributeName: 0.48,
                 kCTRubyAnnotationScaleToFitAttributeName: false,
                 kCTForegroundColorAttributeName: color.cgColor] as CFDictionary)
            text.addAttribute(NSAttributedString.Key(kCTRubyAnnotationAttributeName as String), value: annotation, range: item.range)
        }
        return CTLineCreateWithAttributedString(text)
    }

    private func prepare(width: CGFloat) {
        let width = max(1, width)
        guard layoutWidth != width else { return }
        layoutWidth = width
        let white = UIColor(named: "KaraokeStageText") ?? .white
        let highlight = UIColor(named: "KaraokeStageHighlight") ?? .white
        let baseColor = line.words.isEmpty && current ? highlight : white
        var size = fontSize
        var value = shaped(size: size, color: baseColor)
        let fullWidth = CGFloat(CTLineGetTypographicBounds(value, nil, nil, nil))
        if fullWidth > width - 8 {
            size *= max(0.15, (width - 8) / max(1, fullWidth))
            value = shaped(size: size, color: baseColor)
        }
        normal = value; sung = shaped(size: size, color: highlight)
        textWidth = CGFloat(CTLineGetTypographicBounds(value, &ascent, &descent, nil))
    }

    func fittingSize(width: CGFloat) -> CGSize {
        prepare(width: width)
        return CGSize(width: width, height: max(44, ceil(ascent + descent + 8)))
    }
    override func layoutSubviews() { super.layoutSubviews(); prepare(width: bounds.width) }
    override func draw(_ rect: CGRect) {
        prepare(width: bounds.width)
        guard let context = UIGraphicsGetCurrentContext(), let normal, let sung else { return }
        context.saveGState(); defer { context.restoreGState() }
        context.textMatrix = .identity
        context.translateBy(x: 0, y: bounds.height); context.scaleBy(x: 1, y: -1)
        let x: CGFloat = trailing ? max(4, bounds.width - textWidth - 4) : 4
        let baseline = max(descent + 4, (bounds.height - ascent - descent) / 2 + descent)
        context.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(normal, context)
        for (range, start, end) in intervals {
            let fraction = KaraokeClock.fraction(at: time, start: start, end: end)
            guard fraction > 0 else { continue }
            let first = CTLineGetOffsetForStringIndex(normal, range.location, nil)
            let last = CTLineGetOffsetForStringIndex(normal, NSMaxRange(range), nil)
            let width = abs(last - first) * fraction
            let left = first <= last ? first : first - width
            context.saveGState()
            context.clip(to: CGRect(x: x + left, y: 0, width: width, height: bounds.height))
            context.textPosition = CGPoint(x: x, y: baseline); CTLineDraw(sung, context)
            context.restoreGState()
        }
    }
}
