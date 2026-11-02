import Foundation
import NaturalLanguage
import OSLog
import XampCore

/// UTF-16 ranges match Core Text; readings do not alter the source lyric or timings.
struct LyricRuby: Equatable, Sendable {
    let location: Int
    let length: Int
    let reading: String
    var range: NSRange { NSRange(location: location, length: length) }
    var end: Int { location + length }
}

actor JapaneseFurigana {
    static let shared = JapaneseFurigana()
    private var reader: XAMPFurigana?
    private var cache: [String: [LyricRuby]] = [:]
    private var order: [String] = []
    private let log = Logger(subsystem: "com.billlin0904.xamp.ios", category: "Furigana")

    private func engine() throws -> XAMPFurigana {
        if let reader { return reader }
        guard let directory = Bundle.main.url(forResource: "MeCab", withExtension: nil) else { throw CocoaError(.fileNoSuchFile) }
        let value = try XAMPFurigana(dictionaryURL: directory)
        reader = value; return value
    }

    func annotations(for text: String) throws -> [LyricRuby] {
        if let value = cache[text] { return value }
        guard text.utf8.count <= 16384 else { return [] }
        let segments = try engine().convert(text)
        guard segments.map(\.text).joined() == text else { return [] }
        var offset = 0
        var result: [LyricRuby] = []
        for segment in segments {
            let count = segment.text.utf16.count
            if !segment.reading.isEmpty { result.append(LyricRuby(location: offset, length: count, reading: segment.reading)) }
            offset += count
        }
        if order.count >= 256, let oldest = order.first { cache.removeValue(forKey: oldest); order.removeFirst() }
        cache[text] = result; order.append(text)
        return result
    }

    func display(_ document: LyricsDocument) throws -> [Int: [LyricRuby]] {
        let japaneseContext = document.lines.contains { Self.hasKana($0.text) }
        var result: [Int: [LyricRuby]] = [:]
        for line in document.lines {
            try Task.checkCancellation()
            guard Self.isJapanese(line.text, japaneseContext: japaneseContext) else { continue }
            do { result[line.id] = try annotations(for: line.text) }
            catch { log.error("Japanese readings unavailable; keeping original lyrics: \(error.localizedDescription, privacy: .public)"); break }
        }
        return result
    }

    static func hasKana(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30ff).contains($0.value) || (0xff66...0xff9f).contains($0.value) }
    }
    static func isJapanese(_ text: String, japaneseContext: Bool) -> Bool {
        guard !text.unicodeScalars.contains(where: { (0xac00...0xd7af).contains($0.value) }) else { return false }
        if hasKana(text) { return true }
        let language = NLLanguageRecognizer.dominantLanguage(for: text)
        if language == .japanese { return true }
        // Very short all-kanji phrases are ambiguous without the rest of the song.
        let shortKanji = text.count <= 4 && text.unicodeScalars.contains { (0x3400...0x9fff).contains($0.value) }
        return japaneseContext && shortKanji && language != .korean
    }
}
