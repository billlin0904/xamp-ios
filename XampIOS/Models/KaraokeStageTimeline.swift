import Foundation

/// Two fixed singing lanes. Only real word boundaries may introduce a new cue;
/// translations sharing a timestamp do not consume the second singing lane.
struct KaraokeStageTimeline {
    struct Cue: Identifiable, Equatable {
        let line: LyricLine
        let nextStart: Double?
        let ruby: [LyricRuby]
        var id: Int { line.id }
        var start: Double { line.start ?? 0 }
    }
    let cues: [Cue]

    init(document: LyricsDocument, maximumUnits: Double, annotations: [Int: [LyricRuby]] = [:]) {
        let limit = max(4, maximumUnits)
        var groups: [[LyricLine]] = []
        for line in document.lines where line.start?.isFinite == true && !line.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let last = groups.last?.first, last.start == line.start { groups[groups.count - 1].append(line) }
            else { groups.append([line]) }
        }
        var phrases: [LyricLine] = []
        var phraseRuby: [Int: [LyricRuby]] = [:]
        for group in groups {
            guard let source = group.first(where: { !$0.words.isEmpty }) ?? group.first else { continue }
            let readings = (annotations[source.id] ?? []).filter {
                $0.location >= 0 && $0.length > 0 && $0.location <= source.text.utf16.count &&
                $0.length <= source.text.utf16.count - $0.location && Range($0.range, in: source.text) != nil
            }
            // Never omit un-timed text, invent syllables or divide a word's duration.
            guard !source.words.isEmpty, source.words.map(\.text).joined() == source.text else {
                phraseRuby[phrases.count] = readings
                phrases.append(LyricLine(id: phrases.count, start: source.start, text: source.text, words: [], end: source.end))
                continue
            }
            var chunks: [[LyricWord]] = []
            var chunk: [LyricWord] = []
            var units = 0.0
            var sourceOffset = 0
            for word in source.words {
                let wordLength = word.text.utf16.count
                let extra = readings.filter { $0.location >= sourceOffset && $0.location < sourceOffset + wordLength }.reduce(0.0) { total, reading in
                    let base = (source.text as NSString).substring(with: reading.range)
                    return total + max(0, Self.units(reading.reading) * 0.48 - Self.units(base))
                }
                let width = Self.units(word.text) + extra
                let insideRuby = readings.contains { $0.location < sourceOffset && sourceOffset < $0.end }
                if !chunk.isEmpty, !insideRuby, units + width > limit, word.start > (chunk.first?.start ?? word.start) {
                    chunks.append(chunk); chunk = []; units = 0
                }
                chunk.append(word); units += width
                sourceOffset += wordLength
            }
            if !chunk.isEmpty { chunks.append(chunk) }
            // Prefer a small font fit over leaving a final kana alone on the next cue.
            if chunks.count > 1, let tail = chunks.last {
                let lastUnits = Self.units(tail.map(\.text).joined())
                let previous = chunks[chunks.count - 2]
                if lastUnits <= 1.5 && Self.units((previous + tail).map(\.text).joined()) <= limit * 1.35 {
                    chunks[chunks.count - 2].append(contentsOf: tail); chunks.removeLast()
                }
            }
            var phraseOffset = 0
            for (index, words) in chunks.enumerated() {
                let length = words.reduce(0) { $0 + $1.text.utf16.count }
                phraseRuby[phrases.count] = readings.filter { $0.location >= phraseOffset && $0.end <= phraseOffset + length }.map {
                    LyricRuby(location: $0.location - phraseOffset, length: $0.length, reading: $0.reading)
                }
                let next = index + 1 < chunks.count ? chunks[index + 1].first?.start : source.end
                phrases.append(LyricLine(id: phrases.count,
                    start: index == 0 ? source.start : words.first?.start,
                    text: words.map(\.text).joined(), words: words,
                    end: words.last?.end ?? next))
                phraseOffset += length
            }
        }
        // Some duet lines overlap; keep the lookup chronological after splitting.
        let sorted = phrases.enumerated().sorted {
            $0.element.start == $1.element.start ? $0.offset < $1.offset : ($0.element.start ?? 0) < ($1.element.start ?? 0)
        }
        let sortedRuby = sorted.map { phraseRuby[$0.element.id] ?? [] }
        phrases = sorted.enumerated().map { index, item in
            LyricLine(id: index, start: item.element.start, text: item.element.text,
                      words: item.element.words, end: item.element.end)
        }
        var nextStarts = [Double?](repeating: nil, count: phrases.count)
        if phrases.count > 1 {
            for index in stride(from: phrases.count - 2, through: 0, by: -1) {
                nextStarts[index] = phrases[index + 1].start != phrases[index].start ? phrases[index + 1].start : nextStarts[index + 1]
            }
        }
        cues = phrases.enumerated().map { Cue(line: $0.element, nextStart: nextStarts[$0.offset], ruby: sortedRuby[$0.offset]) }
    }

    static func units(_ text: String) -> Double {
        text.reduce(0) { sum, character in
            sum + (character.isWhitespace ? 0.32 : character.unicodeScalars.allSatisfy { $0.isASCII } ? 0.62 : 1)
        }
    }

    func activeIndex(at time: Double) -> Int? {
        guard time.isFinite else { return nil }
        var low = 0, high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        return low > 0 ? low - 1 : nil
    }

    func lanes(at time: Double) -> [Cue?] {
        guard !cues.isEmpty else { return [nil, nil] }
        let index = activeIndex(at: time) ?? 0
        var result: [Cue?] = [nil, nil]
        result[index % 2] = cues[index]
        if index + 1 < cues.count { result[(index + 1) % 2] = cues[index + 1] }
        return result
    }

    func leadIn(at time: Double) -> (interlude: Bool, seconds: Int)? {
        guard time.isFinite, let first = cues.first else { return nil }
        if time < first.start { return (false, Int(ceil(first.start - time))) }
        guard let index = activeIndex(at: time), index + 1 < cues.count,
              let end = cues[index].line.end, time >= end,
              cues[index + 1].start - end >= 3 else { return nil }
        return (true, Int(ceil(cues[index + 1].start - time)))
    }
}
