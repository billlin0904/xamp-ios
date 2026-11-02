import SwiftUI
import UniformTypeIdentifiers

struct LyricsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let track: Track
    let onFindOnline: () -> Void
    var focused = false
    var singingStage = false
    @State private var document: LyricsDocument?
    @State private var loading = true
    private var importing: Bool { model.lyricsImportingTrackID == track.id }
    @State private var followsPlayback = true
    @State private var failure: String?

    static var fileTypes: [UTType] { [UTType(filenameExtension: "lrc") ?? .plainText, .plainText] }

    var body: some View {
        VStack(spacing: 0) {
            if !focused {
              ViewThatFits(in: .horizontal) {
              HStack(spacing: 12) {
                Label(modeLabel, systemImage: "text.bubble")
                    .font(.inter(.footnote)).foregroundStyle(Color("PlayerSecondaryText"))
                Spacer(minLength: 8)
                onlineSearchButton
                Button(document == nil ? "匯入歌詞" : "更換歌詞", systemImage: "doc.badge.plus") { model.openLyricsPicker(for: track) }
                    .font(.inter(.footnote)).frame(minHeight: 44)
                    .disabled(importing).accessibilityIdentifier("importLyrics")
                    .accessibilityValue(model.isFilePickerPresented ? "正在選取歌詞" : "選取本機 LRC 或 TXT")
              }
              HStack {
                Label(modeLabel, systemImage: "text.bubble").font(.inter(.footnote)).foregroundStyle(Color("PlayerSecondaryText"))
                Spacer()
                onlineSearchButton.labelStyle(.iconOnly)
                Button("匯入本機歌詞", systemImage: "doc.badge.plus") { model.openLyricsPicker(for: track) }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44).disabled(importing)
              }
            }
            .padding(.horizontal, 24)
              if let origin = document?.origin {
                Text("\(origin.provider) · \(origin.title) — \(ArtistName.normalized(origin.artist))")
                    .font(.inter(.caption)).foregroundStyle(Color("PlayerSecondaryText"))
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 4)
              }
            }
            if let failure {
                Text(failure).font(.inter(.footnote)).foregroundStyle(Color("PrimaryText"))
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color("Surface"), in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 24)
            }
            if loading || importing {
                ProgressView(importing ? "正在匯入歌詞…" : "正在讀取歌詞…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let document {
                if singingStage && document.isSynced {
                    KaraokeStageView(document: document, onFindOnline: onFindOnline,
                                     onImport: { model.openLyricsPicker(for: track) })
                } else {
                    if singingStage {
                        Text("這份歌詞沒有同步時間").font(.inter(.footnote))
                            .foregroundStyle(Color("PlayerSecondaryText"))
                    }
                    lyricContent(document)
                }
            } else {
                ContentUnavailableView {
                    Label("讓歌詞跟著音樂走", systemImage: "text.bubble")
                } description: {
                    Text("搜尋網易、酷狗或 LRCLIB 的歌詞，或匯入本機 LRC。逐字歌詞可顯示卡拉 OK 效果。")
                } actions: {
                    Button("尋找網路歌詞", action: onFindOnline).buttonStyle(.borderedProminent)
                        .foregroundStyle(Color("OnAccent")).frame(minHeight: 44)
                    Button("選取歌詞檔案") { model.openLyricsPicker(for: track) }
                        .buttonStyle(.bordered).frame(minHeight: 44)
                }
            }
        }
        .foregroundStyle(Color("PrimaryText"))
        .task(id: track.id + ":" + String(model.lyricsRevision)) {
            document = nil; loading = true; failure = nil; followsPlayback = true
            do {
                let loaded = try await model.loadLyrics(for: track)
                try Task.checkCancellation()
                document = loaded
            } catch is CancellationError { return }
            catch { failure = "歌詞無法讀取，可以重新匯入 LRC 或 TXT。" }
            loading = false
        }
    }

    private var onlineSearchButton: some View {
        Button("網路歌詞", systemImage: "globe", action: onFindOnline)
            .font(.inter(.footnote)).frame(minWidth: 44, minHeight: 44)
            .disabled(importing).accessibilityIdentifier("findOnlineLyrics")
    }

    private var modeLabel: String {
        guard let document else { return "歌詞" }
        return document.hasWordTiming ? "逐字同步" : document.isSynced ? "逐行同步" : "純文字歌詞"
    }

    private func lyricContent(_ lyrics: LyricsDocument) -> some View {
        let active = lyrics.activeLine(at: model.progress)
        let activeStart = active.flatMap { lyrics.lines.indices.contains($0) ? lyrics.lines[$0].start : nil }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(lyrics.lines) { line in
                        let current = line.start != nil && activeStart == line.start
                        Group {
                            if let start = line.start {
                                Button { model.seek(max(0, start)); followsPlayback = true } label: {
                                    lyricText(line, current: current, nextLineStart: lyrics.lines.dropFirst(line.id + 1).compactMap(\.start).first { $0 > (line.start ?? 0) })
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(QuietPressStyle()).disabled(model.audio.duration <= 0)
                                .accessibilityLabel(line.text.isEmpty ? "間奏" : line.text)
                                .accessibilityHint("跳到 \(Track.timeString(max(0, start)))")
                                .accessibilityAddTraits(current ? .isSelected : [])
                            } else {
                                lyricText(line, current: false).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .id(line.id)
                    }
                }
                .padding(.horizontal, 28).padding(.vertical, 40)
                .frame(maxWidth: 700).frame(maxWidth: .infinity)
            }
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
                if abs(value.translation.height) > abs(value.translation.width) { followsPlayback = false }
            })
            .onChange(of: active, initial: true) { _, value in
                guard followsPlayback, let value else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { proxy.scrollTo(value, anchor: .center) }
            }
            .safeAreaInset(edge: .bottom) {
                if !followsPlayback && lyrics.isSynced {
                    Button("回到目前歌詞", systemImage: "arrow.uturn.backward") {
                        followsPlayback = true
                        if let active { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { proxy.scrollTo(active, anchor: .center) } }
                    }
                    .font(.inter(.footnote)).padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Color("Surface"), in: Capsule()).padding(.bottom, 8)
                }
            }
        }
    }

    @ViewBuilder
    private func lyricText(_ line: LyricLine, current: Bool, nextLineStart: Double? = nil) -> some View {
        if current && !line.words.isEmpty {
            KaraokeLyricText(line: line, nextLineStart: nextLineStart, position: model.progress,
                             sampledAt: model.audio.positionSampleUptime, playing: model.isPlaying,
                             duration: model.playbackDuration)
        } else {
            Text(line.text.isEmpty ? "♪" : line.text)
                .font(.custom(current ? "Inter-Bold" : "Inter-SemiBold", size: 32, relativeTo: .title))
                .foregroundColor(Color(current ? "LyricHighlight" : "PlayerSecondaryText"))
        }
    }
}
