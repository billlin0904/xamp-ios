import SwiftUI

private struct LyricsSearchRequest: Equatable {
    let id = UUID()
    let title: String
    let artist: String
    let provider: OnlineLyricsProvider?
}

struct OnlineLyricsSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let track: Track
    @State private var title: String
    @State private var artist: String
    @State private var provider: OnlineLyricsProvider? = nil
    @State private var request: LyricsSearchRequest?
    @State private var candidates: [OnlineLyricsCandidate] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var completed = false
    @State private var selected: OnlineLyricsCandidate?
    @State private var service = OnlineLyricsService()

    init(track: Track) {
        self.track = track
        _title = State(initialValue: track.title)
        _artist = State(initialValue: track.artist == "未知演出者" ? "" : track.artist)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("歌名", text: $title).accessibilityIdentifier("onlineLyricsTitle")
                    TextField("演出者（選填）", text: $artist).accessibilityIdentifier("onlineLyricsArtist")
                    Picker("歌詞來源", selection: $provider) {
                        Text("自動（逐字優先）").tag(Optional<OnlineLyricsProvider>.none)
                        ForEach(OnlineLyricsProvider.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    .accessibilityIdentifier("onlineLyricsProvider")
                    Button {
                        candidates = []; failure = nil; completed = false; loading = true
                        selected = nil
                        request = LyricsSearchRequest(title: title, artist: artist, provider: provider)
                    } label: {
                        Label(loading ? "重新搜尋" : "搜尋歌詞", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("searchOnlineLyrics")
                } header: { Text("尋找適合這個版本的歌詞") } footer: {
                    Text("搜尋會將歌名、演出者與歌曲長度傳送至來源；自動模式會查詢多個來源，不會上傳音樂。")
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled()

                if loading {
                    Section { ProgressView("正在搜尋…").frame(maxWidth: .infinity, minHeight: 70) }
                } else if let failure {
                    Section {
                        Label("暫時無法搜尋", systemImage: "wifi.exclamationmark").font(.inter(.headline))
                        Text(failure).foregroundStyle(Color("SecondaryText"))
                        Text("可更換來源，或回播放頁匯入本機 LRC。")
                    }
                } else if completed && candidates.isEmpty {
                    Section {
                        ContentUnavailableView("找不到符合的歌詞", systemImage: "text.magnifyingglass", description: Text("試著移除歌名中的版本／檔名後綴、簡化演出者，或改用其他來源。純音樂可能沒有歌詞。"))
                    }
                } else if !candidates.isEmpty {
                    Section {
                        ForEach(candidates) { candidate in
                            Button { selected = candidate } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(candidate.title).font(.inter(.title3, weight: .semibold)).foregroundStyle(Color("PrimaryText"))
                                        Text(candidate.artist.isEmpty ? "未知演出者" : ArtistName.normalized(candidate.artist))
                                            .font(.inter(.body)).foregroundStyle(Color("SecondaryText"))
                                        if !candidate.album.isEmpty { Text(candidate.album).font(.inter(.caption)).foregroundStyle(Color("SecondaryText")) }
                                        HStack {
                                            Text(candidate.provider.title)
                                            if let timing = candidate.timing.title {
                                                Text("· " + timing).foregroundStyle(Color(candidate.timing == .word ? "LyricHighlight" : "SecondaryText"))
                                            }
                                            if let duration = candidate.duration {
                                                Text("· \(Track.timeString(duration))")
                                                if let localDuration = track.duration, localDuration > 0, abs(duration - localDuration) <= 3 { Text("· 長度接近") }
                                            }
                                        }
                                        .font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").foregroundStyle(Color("SecondaryText"))
                                }
                                .frame(minHeight: 60).contentShape(Rectangle())
                            }
                            .accessibilityHint("預覽歌詞，確認後才會套用")
                        }
                    } header: { Text("\(candidates.count) 個版本 · 點選預覽") }
                }
            }
            .scrollContentBackground(.hidden).background(Color("Canvas"))
            .foregroundStyle(Color("PrimaryText"))
            .navigationTitle("網路歌詞").navigationBarTitleDisplayMode(.inline)
            .onChange(of: provider) { _, _ in clearResults() }
            .onChange(of: title) { _, _ in clearResults() }
            .onChange(of: artist) { _, _ in clearResults() }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
            .navigationDestination(item: $selected) { candidate in
                OnlineLyricsPreviewView(candidate: candidate, track: track, service: service) { dismiss() }
            }
            .task(id: request) {
                guard let request else { return }
                do {
                    let results = try await service.searchPreferWords(title: request.title, artist: request.artist, duration: track.duration, provider: request.provider)
                    try Task.checkCancellation()
                    candidates = results
                } catch is CancellationError { return }
                catch {
                    guard !Task.isCancelled else { return }
                    failure = error.localizedDescription
                }
                loading = false; completed = true
            }
        }
    }

    private func clearResults() {
        request = nil; candidates = []; loading = false; completed = false; failure = nil
    }
}

private struct OnlineLyricsPreviewView: View {
    @Environment(LibraryModel.self) private var model
    let candidate: OnlineLyricsCandidate
    let track: Track
    let service: OnlineLyricsService
    let onApplied: () -> Void
    @State private var document: LyricsDocument?
    @State private var originalDocument: LyricsDocument?
    @State private var loading = true
    @State private var applying = false
    @State private var failure: String?
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(candidate.title).font(.inter(.title2, weight: .bold))
                    Text(ArtistName.normalized(candidate.artist)).font(.inter(.body)).foregroundStyle(Color("SecondaryText"))
                    Text(candidate.provider.title).font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                    Text("將套用至：\(track.title) · \(track.artist)")
                        .font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                }
                if loading { ProgressView("正在讀取歌詞…").frame(maxWidth: .infinity, minHeight: 100) }
                if let failure {
                    Text(failure).font(.inter(.body))
                    if document == nil { Button("重試") { attempt += 1 }.frame(minHeight: 44) }
                }
                if let document {
                    Label(document.hasWordTiming ? "逐字同步" : document.isSynced ? "逐行同步" : "純文字歌詞", systemImage: "text.bubble")
                        .font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                    Text("確認歌曲與版本相符後再套用；現有歌詞會被替換。")
                        .font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(document.lines) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                if let start = line.start {
                                    Text(Track.timeString(max(0, start))).font(.inter(.caption)).monospacedDigit().foregroundStyle(Color("SecondaryText"))
                                }
                                Text(line.text.isEmpty ? "♪" : line.text).font(.inter(.title3))
                            }
                        }
                    }
                    if let url = candidate.pageURL { Link("檢視來源", destination: url).frame(minHeight: 44) }
                }
            }
            .padding(24).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Color("Canvas")).foregroundStyle(Color("PrimaryText"))
        .navigationTitle("歌詞預覽").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let originalDocument {
                Button {
                    applying = true; failure = nil
                    Task {
                        do { try await model.useOnlineLyrics(originalDocument, for: track); onApplied() }
                        catch { failure = "無法儲存歌詞：\(error.localizedDescription)" }
                        applying = false
                    }
                } label: {
                    HStack {
                        if applying { ProgressView().tint(Color("OnAccent")) }
                        Text(applying ? "正在儲存…" : "使用這份歌詞").font(.inter(.headline))
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent).tint(Color("PrimaryText"))
                .foregroundStyle(Color("OnAccent"))
                .disabled(applying || model.lyricsImportingTrackID != nil)
                .accessibilityIdentifier("applyOnlineLyrics")
                .padding(16).background(Color("Canvas"))
            }
        }
        .task(id: attempt) {
            loading = true; failure = nil
            do {
                let loaded = try await service.fetch(candidate)
                try Task.checkCancellation()
                let display = await TraditionalChineseLyrics.shared.display(loaded)
                try Task.checkCancellation()
                originalDocument = loaded
                document = display
            } catch is CancellationError { return }
            catch {
                guard !Task.isCancelled else { return }
                failure = error.localizedDescription
            }
            loading = false
        }
    }
}
