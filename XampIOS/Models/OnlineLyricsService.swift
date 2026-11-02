import Foundation

enum OnlineLyricsProvider: String, CaseIterable, Identifiable, Sendable {
    case netease, kugou, lrclib
    var id: String { rawValue }
    var title: String {
        switch self {
        case .netease: "網易雲音樂（163）"
        case .kugou: "酷狗（Kugou）"
        case .lrclib: "LRCLIB"
        }
    }
}

enum OnlineLyricsTiming: Int, Sendable {
    case unknown, plain, line, word
    var title: String? {
        switch self { case .unknown: nil; case .plain: "純文字"; case .line: "逐行同步"; case .word: "逐字同步" }
    }
}

struct OnlineLyricsCandidate: Identifiable, Hashable, Sendable {
    let provider: OnlineLyricsProvider
    let remoteID: String
    let title: String
    let artist: String
    let album: String
    let duration: Double?
    var accessKey: String? = nil
    var timing: OnlineLyricsTiming = .unknown
    var id: String { provider.rawValue + ":" + remoteID }
    var pageURL: URL? {
        guard remoteID.allSatisfy(\.isNumber), !remoteID.isEmpty else { return nil }
        switch provider {
        case .netease: return URL(string: "https://music.163.com/song?id=\(remoteID)")
        case .lrclib: return URL(string: "https://lrclib.net/api/get/\(remoteID)")
        case .kugou: return nil
        }
    }
}

enum OnlineLyricsError: LocalizedError {
    case invalidResponse, unavailable, noLyrics, tooLarge, rateLimited
    var errorDescription: String? {
        switch self {
        case .invalidResponse: "來源回傳的格式無法讀取，請更換來源或稍後重試。"
        case .unavailable: "歌詞來源暫時無法使用，請更換來源或稍後重試。"
        case .noLyrics: "這個版本沒有可用歌詞，請選另一個版本或匯入本機 LRC。"
        case .tooLarge: "來源回傳的資料過大，已停止讀取。"
        case .rateLimited: "來源暫時限制查詢次數，請稍後再試或選擇其他來源。"
        }
    }
}

protocol LyricsHTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> Data
}

struct URLSessionLyricsTransport: LyricsHTTPTransport {
    private static let rateLimit = LyricsRateLimit()
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        return URLSession(configuration: config)
    }()

    func data(for request: URLRequest) async throws -> Data {
        try await Self.rateLimit.check(host: request.url?.host ?? "")
        let (bytes, response) = try await Self.session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw OnlineLyricsError.invalidResponse }
        if response.statusCode == 429 || response.statusCode == 503 {
            await Self.rateLimit.record(host: request.url?.host ?? "", retryAfter: response.value(forHTTPHeaderField: "Retry-After"), fallback: response.statusCode == 429 ? 60 : 1)
            throw OnlineLyricsError.rateLimited
        }
        guard (200...299).contains(response.statusCode) else { throw OnlineLyricsError.unavailable }
        let limit = LyricsParser.maximumBytes
        guard response.expectedContentLength <= limit else { throw OnlineLyricsError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw OnlineLyricsError.tooLarge }
            if data.count % 4096 == 0 { try Task.checkCancellation() }
            data.append(byte)
        }
        return data
    }
}

/// Prevent even repeated manual button presses from violating a provider's Retry-After window.
actor LyricsRateLimit {
    private var deadlines: [String: Date] = [:]
    func check(host: String, now: Date = Date()) throws {
        if let deadline = deadlines[host], deadline > now { throw OnlineLyricsError.rateLimited }
    }
    func record(host: String, retryAfter: String?, fallback: Double, now: Date = Date()) {
        var delay = fallback
        if let retryAfter {
            if let seconds = Double(retryAfter), seconds.isFinite, seconds >= 0 { delay = seconds }
            else {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
                if let date = formatter.date(from: retryAfter) { delay = max(0, date.timeIntervalSince(now)) }
            }
        }
        let deadline = now.addingTimeInterval(max(1, delay) * Double.random(in: 1...1.2))
        deadlines[host] = max(deadlines[host] ?? .distantPast, deadline)
    }
}

private actor LyricsPreviewCache {
    private var values: [String: (Date, LyricsDocument)] = [:]
    func document(for id: String) -> LyricsDocument? {
        guard let value = values[id], Date().timeIntervalSince(value.0) < 300 else { values[id] = nil; return nil }
        return value.1
    }
    func insert(_ document: LyricsDocument, id: String) {
        if values.count >= 8, let oldest = values.min(by: { $0.value.0 < $1.value.0 })?.key { values[oldest] = nil }
        values[id] = (Date(), document)
    }
}

/// Only explicit user searches contact providers; no automatic upload of library contents or audio.
struct OnlineLyricsService: Sendable {
    var transport: any LyricsHTTPTransport = URLSessionLyricsTransport()
    private let previewCache = LyricsPreviewCache()

    init(transport: any LyricsHTTPTransport = URLSessionLyricsTransport()) { self.transport = transport }

    func search(title: String, artist: String, duration: Double?, provider: OnlineLyricsProvider) async throws -> [OnlineLyricsCandidate] {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        let artist = String(artist.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !title.isEmpty else { return [] }
        let query = [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
        let data: Data
        switch provider {
        case .netease:
            data = try await get("https://music.163.com/api/search/get", ["s": query, "limit": "20", "offset": "0", "type": "1"])
        case .kugou:
            var parameters = ["keyword": query, "client": "pc", "ver": "1", "man": "yes"]
            if let duration, duration.isFinite, duration > 0, duration < 86_400 { parameters["duration"] = String(Int(duration * 1000)) }
            // The desktop mobilecdn search has an invalid HTTPS certificate. Use the lyrics host directly.
            data = try await get("https://lyrics.kugou.com/search", parameters)
        case .lrclib:
            var parameters = ["track_name": title]
            if !artist.isEmpty { parameters["artist_name"] = artist }
            data = try await get("https://lrclib.net/api/search", parameters)
        }
        try Task.checkCancellation()
        let results = try Self.parseSearch(data, provider: provider)
        // Keep the provider's relevance ordering, prefer versions close to the actual local duration.
        guard let duration, duration.isFinite, duration > 0 else { return results }
        return results.enumerated().sorted {
            let left = $0.element.duration.map { abs($0 - duration) <= 3 } ?? false
            let right = $1.element.duration.map { abs($0 - duration) <= 3 } ?? false
            return left == right ? $0.offset < $1.offset : left
        }.map(\.element)
    }

    /// Probe only two close candidates per provider. Never label a result word-synced
    /// just because its provider supports KRC/YRC; verify its actual parsed content.
    func searchPreferWords(title: String, artist: String, duration: Double?, provider: OnlineLyricsProvider?) async throws -> [OnlineLyricsCandidate] {
        let sources = provider.map { [$0] } ?? [.netease, .kugou]
        var groups: [OnlineLyricsProvider: [OnlineLyricsCandidate]] = [:]
        var failures: [OnlineLyricsProvider: OnlineLyricsError] = [:]
        try await withThrowingTaskGroup(of: (OnlineLyricsProvider, [OnlineLyricsCandidate], OnlineLyricsError?).self) { tasks in
            for source in sources {
                tasks.addTask {
                    do { return (source, try await search(title: title, artist: artist, duration: duration, provider: source), nil) }
                    catch is CancellationError { throw CancellationError() }
                    catch { return (source, [], error as? OnlineLyricsError ?? .unavailable) }
                }
            }
            for try await (source, matches, failure) in tasks { groups[source] = matches; failures[source] = failure }
        }
        try Task.checkCancellation()
        var candidates = sources.flatMap { groups[$0] ?? [] }
        if candidates.isEmpty, provider == nil {
            do { candidates = try await search(title: title, artist: artist, duration: duration, provider: .lrclib) }
            catch is CancellationError { throw CancellationError() }
            catch { if failures.count == sources.count { throw failures[sources[0]] ?? .unavailable }; throw error }
        }
        if candidates.isEmpty, failures.count == sources.count { throw failures[sources[0]] ?? .unavailable }
        // The normal search already ranks nearby durations. A bounded probe also
        // makes switching to preview reuse the same content, without duplicate downloads.
        var probes: [Int] = []
        for source in OnlineLyricsProvider.allCases {
            probes += candidates.indices.filter { candidates[$0].provider == source }.prefix(2)
        }
        let snapshot = candidates
        try await withThrowingTaskGroup(of: (Int, OnlineLyricsTiming).self) { tasks in
            for index in probes {
                let candidate = snapshot[index]
                tasks.addTask {
                    do {
                        let document = try await fetch(candidate)
                        return (index, document.hasWordTiming ? .word : document.isSynced ? .line : .plain)
                    } catch is CancellationError { throw CancellationError() }
                    catch { return (index, .unknown) }
                }
            }
            for try await (index, timing) in tasks { candidates[index].timing = timing }
        }
        try Task.checkCancellation()
        return Self.rank(candidates, duration: duration)
    }

    static func rank(_ candidates: [OnlineLyricsCandidate], duration: Double?) -> [OnlineLyricsCandidate] {
        func durationTier(_ candidate: OnlineLyricsCandidate) -> Int {
            guard let duration, duration.isFinite, duration > 0, let length = candidate.duration else { return 1 }
            let difference = abs(length - duration)
            return difference <= 3 ? 0 : difference <= 10 ? 1 : 2
        }
        return candidates.enumerated().sorted {
            let left = durationTier($0.element), right = durationTier($1.element)
            if left != right { return left < right }
            if $0.element.timing != $1.element.timing { return $0.element.timing.rawValue > $1.element.timing.rawValue }
            return $0.offset < $1.offset
        }.map(\.element)
    }

    func fetch(_ candidate: OnlineLyricsCandidate) async throws -> LyricsDocument {
        guard !candidate.remoteID.isEmpty, candidate.remoteID.allSatisfy(\.isNumber) else { throw OnlineLyricsError.invalidResponse }
        if let cached = await previewCache.document(for: candidate.id) { try Task.checkCancellation(); return cached }
        var document: LyricsDocument
        switch candidate.provider {
        case .netease:
            do {
                let data = try await get("https://music.163.com/api/song/lyric/v1", ["id": candidate.remoteID, "cp": "false", "lv": "0", "kv": "0", "tv": "0", "rv": "0", "yv": "0", "ytv": "0", "yrv": "0"])
                document = try Self.parseLyrics(data, provider: .netease)
            } catch is CancellationError { throw CancellationError() }
            catch OnlineLyricsError.rateLimited { throw OnlineLyricsError.rateLimited }
            catch {
                try Task.checkCancellation()
                let data = try await get("https://music.163.com/api/song/lyric", ["id": candidate.remoteID, "lv": "-1", "kv": "-1", "tv": "-1"])
                document = try Self.parseLyrics(data, provider: .netease)
            }
        case .kugou:
            guard let key = candidate.accessKey, !key.isEmpty else { throw OnlineLyricsError.invalidResponse }
            let data = try await get("https://lyrics.kugou.com/download", ["ver": "1", "client": "pc", "id": candidate.remoteID, "accesskey": key, "fmt": "krc", "charset": "utf8"])
            document = try Self.parseLyrics(data, provider: .kugou)
        case .lrclib:
            let data = try await get("https://lrclib.net/api/get/\(candidate.remoteID)", [:])
            document = try Self.parseLyrics(data, provider: .lrclib)
        }
        try Task.checkCancellation()
        document.origin = LyricsOrigin(provider: candidate.provider.title, title: candidate.title, artist: candidate.artist, pageURL: candidate.pageURL)
        await previewCache.insert(document, id: candidate.id)
        return document
    }

    func request(_ endpoint: String, _ parameters: [String: String]) throws -> URLRequest {
        guard var url = URLComponents(string: endpoint), url.scheme == "https",
              ["music.163.com", "lyrics.kugou.com", "lrclib.net"].contains(url.host) else { throw OnlineLyricsError.invalidResponse }
        if !parameters.isEmpty { url.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let resolved = url.url else { throw OnlineLyricsError.invalidResponse }
        var request = URLRequest(url: resolved)
        request.timeoutInterval = 12
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.6.1"
        request.setValue("XAMP2/\(version) (https://billlin0904.github.io/xamp2/)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func get(_ endpoint: String, _ parameters: [String: String]) async throws -> Data {
        try Task.checkCancellation()
        let data = try await transport.data(for: request(endpoint, parameters))
        guard data.count <= LyricsParser.maximumBytes else { throw OnlineLyricsError.tooLarge }
        return data
    }

    static func parseSearch(_ data: Data, provider: OnlineLyricsProvider) throws -> [OnlineLyricsCandidate] {
        let object = try json(data)
        let rows: [[String: Any]]
        switch provider {
        case .netease:
            guard let root = object as? [String: Any], (root["code"] as? Int) == 200,
                  let result = root["result"] as? [String: Any] else { throw OnlineLyricsError.unavailable }
            rows = result["songs"] as? [[String: Any]] ?? []
        case .kugou:
            guard let root = object as? [String: Any], (root["status"] as? Int) == 200 else { throw OnlineLyricsError.unavailable }
            rows = root["candidates"] as? [[String: Any]] ?? []
        case .lrclib:
            guard let values = object as? [[String: Any]] else { throw OnlineLyricsError.invalidResponse }
            rows = values
        }
        var seen = Set<String>()
        return rows.prefix(100).compactMap { row in
            let id = (row["id"] as? NSNumber)?.stringValue ?? row["id"] as? String ?? ""
            guard !id.isEmpty, id.allSatisfy(\.isNumber), seen.insert(id).inserted else { return nil }
            let title: String
            let artist: String
            let album: String
            var duration = (row["duration"] as? NSNumber)?.doubleValue
            switch provider {
            case .netease:
                title = row["name"] as? String ?? ""
                artist = (row["artists"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: " / ")
                album = (row["album"] as? [String: Any])?["name"] as? String ?? ""
                duration = duration.map { $0 / 1000 }
            case .kugou:
                title = row["song"] as? String ?? ""
                artist = row["singer"] as? String ?? ""
                album = row["album"] as? String ?? ""
                duration = duration.map { $0 / 1000 }
            case .lrclib:
                guard row["instrumental"] as? Bool != true else { return nil }
                title = row["trackName"] as? String ?? ""
                artist = row["artistName"] as? String ?? ""
                album = row["albumName"] as? String ?? ""
            }
            guard !title.isEmpty else { return nil }
            if let value = duration, !value.isFinite || value <= 0 { duration = nil }
            return OnlineLyricsCandidate(provider: provider, remoteID: id, title: String(title.prefix(500)), artist: String(artist.prefix(500)), album: String(album.prefix(500)), duration: duration, accessKey: row["accesskey"] as? String)
        }.prefix(20).map { $0 }
    }

    static func parseLyrics(_ data: Data, provider: OnlineLyricsProvider) throws -> LyricsDocument {
        guard let root = try json(data) as? [String: Any] else { throw OnlineLyricsError.invalidResponse }
        switch provider {
        case .netease:
            guard root["code"] as? Int == 200 else { throw OnlineLyricsError.unavailable }
            guard root["nolyric"] as? Bool != true else { throw OnlineLyricsError.noLyrics }
            let yrc = (root["yrc"] as? [String: Any])?["lyric"] as? String ?? ""
            let original = (root["lrc"] as? [String: Any])?["lyric"] as? String ?? ""
            let document: LyricsDocument
            if let words = try? NeteaseWordLyricsParser.parse(yrc) { document = words }
            else {
                guard !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw OnlineLyricsError.noLyrics }
                document = try LyricsParser.parse(original)
            }
            let wordTranslation = (root["ytlrc"] as? [String: Any])?["lyric"] as? String ?? ""
            let legacyTranslation = (root["tlyric"] as? [String: Any])?["lyric"] as? String ?? ""
            for translated in document.hasWordTiming ? [wordTranslation, legacyTranslation] : [legacyTranslation] {
                if let translation = try? LyricsParser.parse(translated), translation.isSynced, document.isSynced {
                    return merge(document, translation)
                }
            }
            return document
        case .kugou:
            guard let encoded = root["content"] as? String, let bytes = Data(base64Encoded: encoded) else { throw OnlineLyricsError.noLyrics }
            return try KugouLyricsParser.decode(bytes)
        case .lrclib:
            guard root["instrumental"] as? Bool != true else { throw OnlineLyricsError.noLyrics }
            let synced = root["syncedLyrics"] as? String ?? ""
            let plain = root["plainLyrics"] as? String ?? ""
            guard !synced.isEmpty || !plain.isEmpty else { throw OnlineLyricsError.noLyrics }
            return try LyricsParser.parse(synced.isEmpty ? plain : synced)
        }
    }

    private static func merge(_ original: LyricsDocument, _ translation: LyricsDocument) -> LyricsDocument {
        let values = (original.lines + translation.lines).enumerated().sorted {
            let left = $0.element.start ?? .infinity, right = $1.element.start ?? .infinity
            return left == right ? $0.offset < $1.offset : left < right
        }
        var seen = Set<String>()
        let unique = values.map(\.element).filter { seen.insert("\($0.start ?? -1):\($0.text)").inserted }
        return LyricsDocument(lines: unique.enumerated().map { LyricLine(id: $0.offset, start: $0.element.start, text: $0.element.text, words: $0.element.words, end: $0.element.end) })
    }

    private static func json(_ data: Data) throws -> Any {
        guard data.count <= LyricsParser.maximumBytes else { throw OnlineLyricsError.tooLarge }
        do { return try JSONSerialization.jsonObject(with: data) }
        catch { throw OnlineLyricsError.invalidResponse }
    }
}
