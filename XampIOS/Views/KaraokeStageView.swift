import SwiftUI

/// TV-style alternating lanes; this view reads the transport and never starts it.
struct KaraokeStageView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var textScale: CGFloat = 1
    let document: LyricsDocument
    let onFindOnline: () -> Void
    let onImport: () -> Void
    @State private var timeline = KaraokeStageTimeline(document: LyricsDocument(lines: []), maximumUnits: 12)
    @State private var rubyByLine: [Int: [LyricRuby]] = [:]
    @AppStorage("singingShowsFurigana") private var showsFurigana = true

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 320
            let gutter: CGFloat = geometry.size.width >= 760 ? 48 : 20
            let fontSize = min(72, (compact ? 30 : geometry.size.width >= 760 ? 56 : 36) * textScale)
            let capacity = max(4, Double((geometry.size.width - gutter * 2 - 32) / fontSize))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.isPlaying || reduceMotion)) { _ in
                let time = KaraokeClock.presentationTime(position: model.progress,
                    sampledAt: model.audio.positionSampleUptime, now: ProcessInfo.processInfo.systemUptime,
                    playing: model.isPlaying && !reduceMotion, duration: model.playbackDuration)
                let active = timeline.activeIndex(at: time)
                VStack(spacing: compact ? 4 : 16) {
                    HStack {
                        Text(document.hasWordTiming ? "逐字同步" : "逐行同步")
                            .font(.inter(.caption, weight: .medium))
                        Spacer()
                        if let lead = timeline.leadIn(at: time) {
                            Text("\(lead.interlude ? "間奏" : "前奏") · \(lead.seconds) 秒")
                                .font(.inter(.caption, weight: .medium)).monospacedDigit()
                                .accessibilityIdentifier("singingLeadIn")
                        }
                        Menu("歌詞選項", systemImage: "ellipsis") {
                            Toggle("顯示假名", isOn: $showsFurigana).accessibilityIdentifier("showSingingFurigana")
                            Button("網路歌詞", systemImage: "globe", action: onFindOnline)
                            Button("更換本機歌詞", systemImage: "doc.badge.plus", action: onImport)
                        }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                        .accessibilityIdentifier("stageLyricsOptions")
                    }
                    .foregroundStyle(Color("KaraokeStageText").opacity(0.8))
                    VStack(spacing: compact ? 12 : 32) {
                        ForEach(0..<2) { lane in
                            let cue = timeline.lanes(at: time)[lane]
                            stageLine(cue, time: time, current: cue?.id == active, fontSize: fontSize, lane: lane, compact: compact)
                                .frame(maxWidth: .infinity,
                                       alignment: lane == 0 ? .leading : .trailing)
                        }
                    }
                    .padding(.vertical, compact ? 0 : 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, gutter).padding(.bottom, compact ? 8 : 24)
                .frame(maxWidth: 1200).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color("KaraokeStageBackground").opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
            .onChange(of: capacity, initial: true) { _, value in rebuild(capacity: value) }
            .onChange(of: document) { _, _ in rebuild(capacity: capacity) }
            .task(id: showsFurigana) {
                rubyByLine = [:]; rebuild(capacity: capacity)
                guard showsFurigana else { return }
                do {
                    let value = try await JapaneseFurigana.shared.display(document)
                    try Task.checkCancellation()
                    rubyByLine = value; rebuild(capacity: capacity)
                } catch { /* Keep original lyric rendering on cancellation or unavailable readings. */ }
            }
        }
        .clipped().padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func stageLine(_ cue: KaraokeStageTimeline.Cue?, time: Double, current: Bool,
                           fontSize: CGFloat, lane: Int, compact: Bool) -> some View {
        VStack(alignment: lane == 0 ? .leading : .trailing, spacing: 8) {
            if !compact {
                Text(cue == nil ? " " : current ? "正在唱" : "接著唱")
                    .font(.inter(.caption, weight: .medium))
                    .foregroundStyle(Color("KaraokeStageText").opacity(0.8))
                    .accessibilityHidden(true)
            }
            if let cue {
                let line = cue.line
                if !cue.ruby.isEmpty {
                    KaraokeRubyLine(line: line, ruby: cue.ruby, nextStart: cue.nextStart,
                                    time: time, fontSize: fontSize, current: current, trailing: lane == 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                let text = line.words.isEmpty ? Text(line.text) : line.words.enumerated().reduce(Text("")) { result, word in
                    result + Text(word.element.text).customAttribute(KaraokeWordAttribute(id: word.offset,
                        start: word.element.start, end: line.wordEnd(at: word.offset, nextLineStart: cue.nextStart)))
                }
                text.font(.custom("Inter-Bold", size: fontSize)).foregroundStyle(.white)
                    .textRenderer(KaraokeTextRenderer(time: time, glow: false,
                        unsung: line.words.isEmpty && current ? Color("KaraokeStageHighlight") : Color("KaraokeStageText"),
                        sung: Color("KaraokeStageHighlight")))
                    .lineLimit(1).minimumScaleFactor(0.3)
                    .multilineTextAlignment(lane == 0 ? .leading : .trailing)
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: lane == 0 ? .leading : .trailing)
                }
            } else {
                Text(" ").font(.system(size: fontSize)).frame(minHeight: 44).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cue?.line.text ?? "")
        .accessibilityValue(current ? "正在唱" : "接著唱")
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityHidden(cue == nil)
        .accessibilityIdentifier("singingLane\(lane)")
    }

    private func rebuild(capacity: Double) {
        timeline = KaraokeStageTimeline(document: document, maximumUnits: capacity, annotations: showsFurigana ? rubyByLine : [:])
    }
}
