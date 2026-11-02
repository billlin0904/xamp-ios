import Foundation

/// YRC uses absolute millisecond word timestamps; KRC uses offsets within each line.
enum NeteaseWordLyricsParser {
    static func parse(_ text: String) throws -> LyricsDocument {
        guard text.utf8.count <= LyricsParser.maximumBytes else { throw LyricsError.tooLarge }
        let linePattern = try NSRegularExpression(pattern: #"^\[(\d+),(\d+)\](.*)$"#)
        let wordPattern = try NSRegularExpression(pattern: #"\((\d+),(\d+),-?\d+\)"#)
        var values: [(Double, String, [LyricWord], Double?)] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let match = linePattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let stamp = Range(match.range(at: 1), in: line), let startMS = Double(line[stamp]),
                  let contentRange = Range(match.range(at: 3), in: line), startMS <= 86_400_000 else { continue }
            let content = String(line[contentRange])
            let lineDuration = Range(match.range(at: 2), in: line).flatMap { Double(line[$0]) }
            let lineEnd = lineDuration.flatMap { duration -> Double? in
                let end = (startMS + duration) / 1000
                return end.isFinite && end >= startMS / 1000 && end <= 86400 ? end : nil
            }
            let matches = wordPattern.matches(in: content, range: NSRange(content.startIndex..., in: content))
            let clean = wordPattern.stringByReplacingMatches(in: content, range: NSRange(content.startIndex..., in: content), withTemplate: "")
            var words: [LyricWord] = []
            if let first = matches.first, let marker = Range(first.range, in: content), marker.lowerBound != content.startIndex {
                words.append(LyricWord(start: startMS / 1000, text: String(content[..<marker.lowerBound])))
            }
            for (index, word) in matches.enumerated() {
                guard let marker = Range(word.range, in: content), let timeRange = Range(word.range(at: 1), in: content),
                      let time = Double(content[timeRange]) else { continue }
                let end = index + 1 < matches.count ? Range(matches[index + 1].range, in: content)!.lowerBound : content.endIndex
                let fragment = String(content[marker.upperBound..<end])
                let duration = Range(word.range(at: 2), in: content).flatMap { Double(content[$0]) }
                let endTime = duration.map { (time + $0) / 1000 }
                if !fragment.isEmpty { words.append(LyricWord(start: time / 1000, text: fragment, end: endTime)) }
            }
            if words.map(\.text).joined() != clean || words.contains(where: { !$0.start.isFinite || $0.start < startMS / 1000 || $0.start > 86400 }) ||
                zip(words, words.dropFirst()).contains(where: { $0.start > $1.start }) { words = [] }
            if lineEnd == nil || words.contains(where: { !($0.end ?? $0.start).isFinite || ($0.end ?? $0.start) > (lineEnd ?? 0) + 0.001 }) { words = [] }
            if !clean.isEmpty { values.append((startMS / 1000, clean, words, lineEnd)) }
        }
        let lines = values.enumerated().sorted { $0.element.0 == $1.element.0 ? $0.offset < $1.offset : $0.element.0 < $1.element.0 }
            .enumerated().map { LyricLine(id: $0.offset, start: $0.element.element.0, text: $0.element.element.1, words: $0.element.element.2, end: $0.element.element.3) }
        guard lines.contains(where: { !$0.words.isEmpty }) else { throw OnlineLyricsError.noLyrics }
        return LyricsDocument(lines: lines)
    }
}
