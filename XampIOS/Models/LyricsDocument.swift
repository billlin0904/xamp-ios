import Foundation

struct LyricWord: Codable, Equatable, Sendable {
    let start: Double
    let text: String
    let end: Double?

    init(start: Double, text: String, end: Double? = nil) {
        self.start = start; self.text = text; self.end = end
    }
}

struct LyricLine: Identifiable, Codable, Equatable, Sendable {
    let id: Int
    let start: Double?
    let text: String
    let words: [LyricWord]
    let end: Double?

    init(id: Int, start: Double?, text: String, words: [LyricWord], end: Double? = nil) {
        self.id = id; self.start = start; self.text = text; self.words = words; self.end = end
    }

    /// Old cached LRC has starts only. Infer only a real following boundary;
    /// never divide a sentence uniformly to manufacture word timings.
    func wordEnd(at index: Int, nextLineStart: Double?) -> Double? {
        guard words.indices.contains(index) else { return nil }
        let word = words[index]
        if let end = word.end, end.isFinite, end >= word.start { return end }
        if index + 1 < words.count, words[index + 1].start > word.start { return words[index + 1].start }
        if let end, end > word.start { return end }
        if let nextLineStart, nextLineStart > word.start { return nextLineStart }
        return nil
    }
}

struct LyricsDocument: Codable, Equatable, Sendable {
    let lines: [LyricLine]
    var origin: LyricsOrigin? = nil
    var isSynced: Bool { lines.contains { $0.start != nil } }
    var hasWordTiming: Bool { lines.contains { !$0.words.isEmpty } }

    func activeLine(at position: Double) -> Int? {
        guard position.isFinite else { return nil }
        // Upper bound keeps seeks, repeats and duplicate translation timestamps deterministic.
        var low = 0
        var high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if let start = lines[middle].start, start <= position { low = middle + 1 }
            else { high = middle }
        }
        return low > 0 ? lines[low - 1].id : nil
    }
}

struct LyricsOrigin: Codable, Equatable, Sendable {
    let provider: String
    let title: String
    let artist: String
    let pageURL: URL?
}

enum LyricsError: LocalizedError {
    case tooLarge, unreadable, empty
    var errorDescription: String? {
        switch self {
        case .tooLarge: "歌詞檔案超過 2 MB，請選擇較小的 LRC 或文字檔。"
        case .unreadable: "無法讀取歌詞，請使用 UTF-8 或 UTF-16 編碼的 LRC／TXT 檔案。"
        case .empty: "檔案沒有可顯示的歌詞，原有歌詞已保留。"
        }
    }
}

enum LyricsParser {
    static let maximumBytes = 2 * 1024 * 1024

    static func decode(_ data: Data) throws -> String {
        guard data.count <= maximumBytes else { throw LyricsError.tooLarge }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) { return text }
        guard let text = String(data: data, encoding: .utf8) else { throw LyricsError.unreadable }
        return text.replacingOccurrences(of: "\u{FEFF}", with: "")
    }

    static func parse(_ input: String) throws -> LyricsDocument {
        guard input.utf8.count <= maximumBytes else { throw LyricsError.tooLarge }
        let text = input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let stamp = try NSRegularExpression(pattern: #"\[(\d{1,4}):([0-5]\d)(?:[\.:](\d{1,3}))?\]"#)
        let wordStamp = try NSRegularExpression(pattern: #"<(\d{1,4}):([0-5]\d)(?:[\.:](\d{1,3}))?>"#)
        let offsetTag = try NSRegularExpression(pattern: #"(?im)^\s*\[offset\s*:\s*([+-]?\d+)\s*\]"#)
        let allRange = NSRange(text.startIndex..., in: text)
        var offset: Double = 0
        if let match = offsetTag.matches(in: text, range: allRange).last,
           let range = Range(match.range(at: 1), in: text), let value = Double(text[range]) {
            // LRC's positive offset advances display; negative values delay it.
            guard value.isFinite, abs(value) <= 86400000 else { throw LyricsError.unreadable }
            offset = -value / 1000
        }
        func seconds(_ match: NSTextCheckingResult, _ source: String) -> Double {
            func number(_ index: Int) -> Double {
                guard let r = Range(match.range(at: index), in: source) else { return 0 }
                return Double(source[r]) ?? 0
            }
            let digits = match.range(at: 3).location == NSNotFound ? 0 : match.range(at: 3).length
            return number(1) * 60 + number(2) + (digits > 0 ? number(3) / pow(10, Double(digits)) : 0)
        }
        var timed: [(Double, String, [LyricWord], Double?)] = []
        var plain: [String] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let range = NSRange(line.startIndex..., in: line)
            let times = stamp.matches(in: line, range: range)
            guard let last = times.last, let lastRange = Range(last.range, in: line) else {
                // LRC metadata is not a lyric. Untimed text is used only for plain lyrics.
                if !(line.hasPrefix("[") && line.contains("]")) { plain.append(line) }
                continue
            }
            let content = String(line[lastRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            let wordMatches = wordStamp.matches(in: content, range: NSRange(content.startIndex..., in: content))
            let cleanText = wordStamp.stringByReplacingMatches(in: content, range: NSRange(content.startIndex..., in: content), withTemplate: "")
            for time in times {
                let lineTime = seconds(time, line)
                // Repeated line timestamps reuse the original relative word timing.
                let shift = lineTime - seconds(times[0], line) + offset
                var words: [LyricWord] = []
                if let first = wordMatches.first, let firstRange = Range(first.range, in: content) {
                    let prefix = String(content[..<firstRange.lowerBound])
                    if !prefix.isEmpty { words.append(LyricWord(start: lineTime + offset, text: prefix)) }
                }
                for (index, word) in wordMatches.enumerated() {
                    guard let marker = Range(word.range, in: content) else { continue }
                    let end = index + 1 < wordMatches.count
                        ? Range(wordMatches[index + 1].range, in: content)!.lowerBound : content.endIndex
                    let fragment = String(content[marker.upperBound..<end])
                    let endTime = index + 1 < wordMatches.count ? seconds(wordMatches[index + 1], content) + shift : nil
                    if !fragment.isEmpty { words.append(LyricWord(start: seconds(word, content) + shift, text: fragment, end: endTime)) }
                }
                // Invalid/nonmonotonic word timing still leaves usable line-synced lyrics.
                if zip(words, words.dropFirst()).contains(where: { $0.start > $1.start }) { words = [] }
                timed.append((lineTime + offset, cleanText, words, nil))
            }
        }
        let lines: [LyricLine]
        if !timed.isEmpty {
            lines = timed.enumerated().sorted {
                $0.element.0 == $1.element.0 ? $0.offset < $1.offset : $0.element.0 < $1.element.0
            }.enumerated().map { id, item in
                LyricLine(id: id, start: item.element.0, text: item.element.1, words: item.element.2, end: item.element.3)
            }
        } else {
            lines = plain.enumerated().map { LyricLine(id: $0.offset, start: nil, text: $0.element, words: []) }
        }
        guard lines.contains(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) else { throw LyricsError.empty }
        return LyricsDocument(lines: lines)
    }
}
