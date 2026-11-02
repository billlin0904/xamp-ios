import Foundation
import NaturalLanguage
import OSLog
import XampCore

/// Keeps original lyrics on disk and converts a display copy off the main actor.
/// An actor owns the native converter so dictionary loading and calls are serialized.
actor TraditionalChineseLyrics {
    static let shared = TraditionalChineseLyrics()
    private var converter: XAMPOpenCC?
    private let log = Logger(subsystem: "com.billlin0904.xamp.ios", category: "Lyrics")

    private func engine() throws -> XAMPOpenCC {
        if let converter { return converter }
        guard let config = Bundle.main.url(forResource: "s2tw", withExtension: "json", subdirectory: "OpenCC") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let loaded = try XAMPOpenCC(configURL: config)
        converter = loaded
        return loaded
    }

    func convert(_ document: LyricsDocument) throws -> LyricsDocument {
        let engine = try engine()
        return LyricsDocument(lines: try document.lines.map { line in
            // Japanese and Korean original lines must keep their own character forms.
            // Translation lines are detected individually, including in bilingual lyrics.
            if Self.isJapaneseOrKorean(line.text) { return line }
            let text = try engine.convert(line.text)
            guard text != line.text else { return line }
            let characters = Array(text)
            guard !line.words.isEmpty else {
                return LyricLine(id: line.id, start: line.start, text: text, words: [], end: line.end)
            }
            // Convert the entire sentence first, so ambiguous characters use phrase
            // context even when a karaoke marker divides a phrase such as 皇/后.
            guard line.words.map(\.text).joined() == line.text,
                  characters.count == line.text.count else {
                // Never invent word timestamps or lose text for malformed/non-1:1 input.
                return LyricLine(id: line.id, start: line.start, text: text, words: [], end: line.end)
            }
            var offset = 0
            let words = line.words.map { word in
                let end = offset + word.text.count
                defer { offset = end }
                return LyricWord(start: word.start, text: String(characters[offset..<end]), end: word.end)
            }
            return LyricLine(id: line.id, start: line.start, text: text, words: words, end: line.end)
        }, origin: document.origin)
    }

    func display(_ document: LyricsDocument) -> LyricsDocument {
        do { return try convert(document) }
        catch {
            log.error("OpenCC unavailable; preserving original lyrics: \(error.localizedDescription, privacy: .public)")
            return document
        }
    }

    private static func isJapaneseOrKorean(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: {
            (0x3040...0x30FF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value)
        }) { return true }
        let language = NLLanguageRecognizer.dominantLanguage(for: text)
        return language == .japanese || language == .korean
    }
}
