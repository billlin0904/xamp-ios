import Foundation
import zlib

/// Port of the desktop KRC container and word timing format; output shares the iOS lyric renderer.
enum KugouLyricsParser {
    private static let key: [UInt8] = [0x40, 0x47, 0x61, 0x77, 0x5E, 0x32, 0x74, 0x47, 0x51, 0x36, 0x31, 0x2D, 0xCE, 0xD2, 0x6E, 0x69]

    static func decode(_ data: Data) throws -> LyricsDocument {
        guard data.count <= LyricsParser.maximumBytes, data.count > 4, data.starts(with: [0x6B, 0x72, 0x63, 0x31]) else { throw OnlineLyricsError.invalidResponse }
        let compressed = data.dropFirst(4).enumerated().map { $0.element ^ key[$0.offset % key.count] }
        var output = [UInt8](repeating: 0, count: LyricsParser.maximumBytes)
        var count = uLongf(output.count)
        let status = uncompress(&output, &count, compressed, uLong(compressed.count))
        guard status != Z_BUF_ERROR else { throw OnlineLyricsError.tooLarge }
        guard status == Z_OK, let text = String(bytes: output.prefix(Int(count)), encoding: .utf8) else { throw OnlineLyricsError.invalidResponse }
        return try parse(text)
    }

    static func parse(_ text: String) throws -> LyricsDocument {
        guard text.utf8.count <= LyricsParser.maximumBytes else { throw OnlineLyricsError.tooLarge }
        let linePattern = try NSRegularExpression(pattern: #"^\[(\d+),(\d+)\](.*)$"#)
        let wordPattern = try NSRegularExpression(pattern: #"<(\d+),(\d+),\d+>"#)
        var values: [(start: Double, text: String, words: [LyricWord], end: Double?)] = []
        var offset = 0.0
        var translationRows: [[String]] = []
        let rawLines = text.components(separatedBy: .newlines)
        for raw in rawLines {
            if raw.hasPrefix("[offset:"), raw.hasSuffix("]"), let ms = Double(raw.dropFirst(8).dropLast()) { offset = -ms / 1000 }
            if raw.hasPrefix("[language:"), raw.hasSuffix("]"), let bytes = Data(base64Encoded: String(raw.dropFirst(10).dropLast())),
               let root = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
               let blocks = root["content"] as? [[String: Any]],
               let translation = blocks.first(where: { $0["type"] as? Int == 1 }),
               let rows = translation["lyricContent"] as? [[String]] { translationRows = rows }
        }
        for raw in rawLines {
            guard let match = linePattern.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
                  let timeRange = Range(match.range(at: 1), in: raw), let ms = Double(raw[timeRange]),
                  let contentRange = Range(match.range(at: 3), in: raw) else { continue }
            let start = ms / 1000 + offset
            guard start.isFinite, abs(start) <= 86400 else { continue }
            let lineDuration = Range(match.range(at: 2), in: raw).flatMap { Double(raw[$0]) }
            let lineEnd = lineDuration.flatMap { duration -> Double? in
                let end = start + duration / 1000
                return end.isFinite && end >= start && end <= 86400 ? end : nil
            }
            let content = String(raw[contentRange])
            let matches = wordPattern.matches(in: content, range: NSRange(content.startIndex..., in: content))
            var words: [LyricWord] = []
            for (index, word) in matches.enumerated() {
                guard let marker = Range(word.range, in: content), let offsetRange = Range(word.range(at: 1), in: content),
                      let relative = Double(content[offsetRange]) else { continue }
                let end = index + 1 < matches.count ? Range(matches[index + 1].range, in: content)!.lowerBound : content.endIndex
                let fragment = String(content[marker.upperBound..<end])
                let duration = Range(word.range(at: 2), in: content).flatMap { Double(content[$0]) }
                let endTime = duration.map { start + (relative + $0) / 1000 }
                if !fragment.isEmpty { words.append(LyricWord(start: start + relative / 1000, text: fragment, end: endTime)) }
            }
            let clean = wordPattern.stringByReplacingMatches(in: content, range: NSRange(content.startIndex..., in: content), withTemplate: "")
            if lineEnd == nil || words.map(\.text).joined() != clean || words.contains(where: { !$0.start.isFinite || !($0.end ?? $0.start).isFinite || ($0.end ?? $0.start) > (lineEnd ?? .infinity) + 0.001 }) || zip(words, words.dropFirst()).contains(where: { $0.start > $1.start }) { words = [] }
            values.append((start, clean, words, lineEnd))
        }
        if translationRows.count == values.count {
            for (index, row) in translationRows.enumerated() {
                let translated = row.joined()
                if !translated.isEmpty, translated != values[index].text { values.append((values[index].start, translated, [], values[index].end)) }
            }
        }
        let sorted = values.enumerated().sorted { $0.element.start == $1.element.start ? $0.offset < $1.offset : $0.element.start < $1.element.start }
        guard sorted.contains(where: { !$0.element.text.isEmpty }) else { throw OnlineLyricsError.noLyrics }
        return LyricsDocument(lines: sorted.enumerated().map { LyricLine(id: $0.offset, start: $0.element.element.start, text: $0.element.element.text, words: $0.element.element.words, end: $0.element.element.end) })
    }
}
