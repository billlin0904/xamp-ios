import SwiftUI

struct NowPlayingView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showQueue = false
    @State private var showOutput = false
    @State private var showKaraoke = false
    @State private var showSingingMode = false
    @State private var onlineLyricsTrack: Track?
    @State private var portraitIdentityHeight: CGFloat = 128
    @AppStorage("playerShowsLyrics") private var showLyrics = false

    var body: some View {
        Group {
            if showLyrics && showSingingMode {
                SingingModeView(onExit: { showSingingMode = false }, onSettings: { showKaraoke = true },
                                onFindOnline: { onlineLyricsTrack = $0 })
            } else { playerBody }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showOutput) { OutputPreviewView() }
        .sheet(isPresented: $showKaraoke) { KaraokeControlsView() }
        .sheet(item: $onlineLyricsTrack) { OnlineLyricsSearchView(track: $0) }
        .alert("播放訊息", isPresented: Binding(
            get: { model.importNotice != nil },
            set: { if !$0 { model.importNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { model.importNotice = nil }
        } message: { Text(model.importNotice ?? "") }
    }

    private var playerBody: some View {
        GeometryReader { geometry in
            let layout = AdaptiveMusicLayout(size: geometry.size, accessibilityText: typeSize.isAccessibilitySize)
            let wide = layout.usesPlayerColumns
            let compact = layout.compactPlayer
            VStack(spacing: 0) {
                if showLyrics { lyricsHeader(wide: layout.usesLyricsColumns) } else { header }
                if model.audio.isRecording {
                    Button { model.audio.pause() } label: {
                        Label("錄音中 \(SingingControlsView.time(model.audio.recordingDuration)) · 停止並儲存", systemImage: "stop.circle.fill")
                            .font(.inter(.subheadline, weight: .semibold)).monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .foregroundStyle(Color("LyricHighlight")).accessibilityIdentifier("stopSingingFromPlayer")
                }
                if let track = model.currentTrack {
                    if showLyrics && layout.usesLyricsColumns {
                        wideLyrics(track, layout: layout)
                    } else if showLyrics {
                        LyricsView(track: track, onFindOnline: { onlineLyricsTrack = track }, focused: true).id(track.id)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .simultaneousGesture(pageSwipe)
                    } else if wide {
                        widePlayer(track, layout: layout)
                    } else {
                            GeometryReader { content in
                                ScrollView {
                                    VStack(spacing: compact ? 14 : 20) {
                                        cover(track)
                                            .contentShape(Rectangle()).simultaneousGesture(collapseGesture)
                                            .frame(width: min(content.size.width - 40, max(120, content.size.height - portraitIdentityHeight - 40)))
                                        identity(track)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { portraitIdentityHeight = $0 }
                                    }
                                    .padding(.top, compact ? 8 : 14).padding(.bottom, 8)
                                    .frame(maxWidth: .infinity)
                                }
                                .scrollIndicators(.hidden).accessibilityIdentifier("playerScroll")
                                .simultaneousGesture(pageSwipe)
                            }
                        // Outside the scrolling/cover region: long metadata can never push this under navigation.
                        VStack(spacing: compact ? 12 : 18) {
                            waveform
                            transport(compact: compact)
                        }
                        .padding(.top, 8).padding(.bottom, compact ? 16 : 22)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: layout.playerMaxWidth).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func widePlayer(_ track: Track, layout: AdaptiveMusicLayout) -> some View {
        HStack(spacing: layout.playerColumnSpacing) {
            cover(track).frame(width: layout.sideArtworkSize)
                .contentShape(Rectangle()).simultaneousGesture(pageSwipe)
            ViewThatFits(in: .vertical) {
                widePlayerDetails(track, compact: layout.compactPlayer)
                ScrollView { widePlayerDetails(track, compact: true).padding(.vertical, 8) }
                    .scrollIndicators(.hidden)
            }
            .frame(width: layout.playerDetailsWidth)
        }
        .padding(.horizontal, layout.playerGutter).padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func widePlayerDetails(_ track: Track, compact: Bool) -> some View {
        VStack(spacing: compact ? 16 : 32) {
            identity(track, compact: compact, expanded: !compact)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: compact ? 12 : 24) {
                waveform
                transport(compact: compact, expanded: !compact)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func wideLyrics(_ track: Track, layout: AdaptiveMusicLayout) -> some View {
        HStack(spacing: layout.playerColumnSpacing) {
            VStack(spacing: 20) {
                cover(track).frame(width: layout.lyricsArtworkSize)
                    .contentShape(Rectangle()).simultaneousGesture(collapseGesture)
                identity(track, compact: true).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 16) {
                    waveform
                    transport(compact: false)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: layout.lyricsPlayerWidth)
            LyricsView(track: track, onFindOnline: { onlineLyricsTrack = track }, focused: true)
                .id(track.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .simultaneousGesture(pageSwipe)
        }
        .padding(.horizontal, layout.playerGutter).padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lyricsHeader(wide: Bool) -> some View {
        HStack {
            Button("返回封面與播放控制", systemImage: "chevron.left") { setLyrics(false) }
                .frame(width: 44, height: 44)
                .accessibilityIdentifier("exitLyricsFocus")
                .accessibilityHint("也可向左滑回到封面")
            Spacer()
            if wide {
                Text("歌詞").font(.inter(.headline, weight: .semibold))
                Spacer()
            }
            if let track = model.currentTrack {
                Menu {
                    Button("進入歌唱模式", systemImage: "mic") { enterSingingMode() }
                    Button("尋找網路歌詞", systemImage: "globe") { onlineLyricsTrack = track }
                    Button("更換本機歌詞", systemImage: "doc.badge.plus") { model.openLyricsPicker(for: track) }
                    Button("返回播放控制", systemImage: "playpause") { setLyrics(false) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .accessibilityLabel("歌詞選項").accessibilityIdentifier("lyricsOptions")
            }
            karaokeButton
            if wide {
                Button("播放佇列", systemImage: "music.note.list") { showQueue = true }
                    .frame(width: 44, height: 44)
            }
        }
        .labelStyle(.iconOnly).font(.system(size: 21))
        .foregroundStyle(Color("PrimaryText")).buttonStyle(QuietPressStyle())
        .frame(minHeight: 44).padding(.horizontal, 16)
        .contentShape(Rectangle()).simultaneousGesture(collapseGesture)
    }

    private var header: some View {
      VStack(spacing: 4) {
        Capsule().fill(Color("PlayerSecondaryText").opacity(0.6))
            .frame(width: 36, height: 4).padding(.top, 4).accessibilityHidden(true)
        HStack {
            Button("收合播放頁", systemImage: "chevron.down") {
                model.collapsePlayer()
            }
            .labelStyle(.iconOnly).frame(width: 44, height: 44)
            .accessibilityHint("也可向下拖曳收合播放器")
            Spacer()
            Text("Now Playing").font(.inter(.headline, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer()
            Button(showLyrics ? "顯示專輯封面" : "顯示歌詞", systemImage: showLyrics ? "square.stack" : "text.bubble") { setLyrics(!showLyrics) }
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
                .accessibilityValue(showLyrics ? "歌詞模式" : "封面模式")
                .accessibilityHint(showLyrics ? "也可在歌詞區向左滑回封面" : "也可在封面區向右滑進歌詞")
                .accessibilityIdentifier("toggleLyrics")
            Button("播放佇列", systemImage: "music.note.list") { showQueue = true }
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
        }
        .font(.system(size: 21, weight: .regular))
        .foregroundStyle(Color("PrimaryText"))
        .buttonStyle(QuietPressStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 16).padding(.top, 4)
      }
      .contentShape(Rectangle()).simultaneousGesture(collapseGesture)
    }

    private var karaokeButton: some View {
        Button("進入歌唱模式", systemImage: "mic") { enterSingingMode() }
            .labelStyle(.iconOnly).frame(width: 44, height: 44)
            .foregroundStyle(Color("PrimaryText"))
            .accessibilityIdentifier("openKaraoke")
            .accessibilityHint("開啟練唱、伴奏調整與錄音控制")
    }

    private func enterSingingMode() { showLyrics = true; showSingingMode = true }

    private var collapseGesture: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            if PlayerPageSwipe.shouldCollapse(translation: value.translation) { model.collapsePlayer() }
        }
    }

    private var pageSwipe: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local).onEnded { value in
            if !showLyrics && PlayerPageSwipe.shouldCollapse(translation: value.translation) && value.startLocation.y < 80 {
                model.collapsePlayer()
                return
            }
            if let destination = PlayerPageSwipe.destination(showingLyrics: showLyrics, translation: value.translation, startX: value.startLocation.x) {
                setLyrics(destination)
            }
        }
    }

    private func setLyrics(_ value: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { showLyrics = value }
    }

    private func cover(_ track: Track) -> some View {
        TrackArtwork(track: track, cornerRadius: 26)
            .shadow(color: .black.opacity(0.22), radius: 24, y: 22)
            .accessibilityLabel("\(track.album) 專輯封面")
    }

    private func identity(_ track: Track, compact: Bool = false, expanded: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 4) {
            Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                   systemImage: model.favorites.contains(track.id) ? "heart.fill" : "heart") { model.toggleFavorite(track) }
                .labelStyle(.iconOnly).font(.system(size: 22)).frame(width: 44, height: 44)
                .foregroundStyle(Color("PlayerSecondaryText"))
            VStack(spacing: 9) {
                Text(track.title).font(.inter(expanded ? .largeTitle : compact ? .title3 : .title, weight: .bold))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.center)
                Text(track.artist).font(.inter(compact ? .subheadline : .title3)).foregroundStyle(Color("PlayerSecondaryText"))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : compact ? 1 : 2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            Menu {
                Button("進入歌唱模式", systemImage: "mic") { enterSingingMode() }
                Button("輸出資訊", systemImage: "hifispeaker") { showOutput = true }
                Button("倒退 10 秒", systemImage: "gobackward.10") { model.seek(max(0, model.progress - 10)) }
                    .disabled(model.audio.duration == 0)
                Button("前進 10 秒", systemImage: "goforward.10") { model.seek(min(model.playbackDuration, model.progress + 10)) }
                    .disabled(model.audio.duration == 0)
                Button("匯入音樂", systemImage: "plus") { model.openMusicPicker() }
                Button("尋找資料夾中的音樂", systemImage: "folder.badge.plus") { model.openFolderPicker() }
            } label: { Image(systemName: "ellipsis").font(.system(size: 20)).frame(width: 44, height: 44) }
                .foregroundStyle(Color("PlayerSecondaryText")).accessibilityLabel("播放選項")
        }
        .buttonStyle(QuietPressStyle()).padding(.horizontal, 16)
    }

    private var waveform: some View {
        VStack(spacing: 6) {
            AudioWaveform(url: model.currentAudioURL, position: model.progress,
                          duration: model.playbackDuration, enabled: model.audio.duration > 0) { model.seek($0) }
            HStack {
                Text(Track.timeString(model.progress)).foregroundStyle(Color("PrimaryText"))
                Spacer()
                Text(Track.timeString(model.playbackDuration)).foregroundStyle(Color("PlayerSecondaryText"))
            }
            .font(.inter(.footnote).monospacedDigit()).accessibilityHidden(true)
        }
        .padding(.horizontal, 24)
    }

    private func transport(compact: Bool, expanded: Bool = false) -> some View {
        HStack(spacing: 0) {
            Button("隨機播放", systemImage: "shuffle") { model.shuffle.toggle() }
                .foregroundStyle(Color(model.shuffle ? "PrimaryText" : "PlayerSecondaryText"))
                .accessibilityValue(model.shuffle ? "已開啟" : "已關閉")
                .frame(maxWidth: .infinity, minHeight: 44)
            Button("上一首", systemImage: "backward.end.fill") { model.skip(-1) }
                .frame(maxWidth: .infinity, minHeight: 44)
            RoundTransportButton(isPlaying: model.isPlaying, size: expanded ? 80 : compact ? 64 : 72) { model.togglePlayback() }
                .accessibilityIdentifier("playerPlayPause")
                .padding(.horizontal, 10)
            Button("下一首", systemImage: "forward.end.fill") { model.skip(1) }
                .frame(maxWidth: .infinity, minHeight: 44)
            Button("單曲重複", systemImage: model.repeatEnabled ? "repeat.1" : "repeat") { model.repeatEnabled.toggle() }
                .foregroundStyle(Color(model.repeatEnabled ? "PrimaryText" : "PlayerSecondaryText"))
                .accessibilityValue(model.repeatEnabled ? "已開啟" : "已關閉")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .labelStyle(.iconOnly).font(.system(size: 19, weight: .regular))
        .foregroundStyle(Color("PrimaryText")).buttonStyle(QuietPressStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 16)
    }
}

struct QueueView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(model.queuedTracks.enumerated()), id: \.offset) { _, track in
                        TrackRow(track: track, collection: model.queuedTracks)
                    }
                    .onMove { model.queue.move(fromOffsets: $0, toOffset: $1) }
                } header: { Text("接下來 · \(model.queue.count) 首") } footer: {
                    Text("使用「編輯」調整播放順序。")
                }
            }
            .navigationTitle("播放佇列")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}

struct OutputPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryModel.self) private var model
    var body: some View {
        NavigationStack {
            Form {
                Section("目前輸出") {
                    LabeledContent("裝置", value: model.audio.outputName)
                    LabeledContent("播放器", value: "XAMP C++")
                    LabeledContent("訊號路徑", value: model.audio.signalPath)
                }
                Section {
                    Text("PCM → DSD64／DSD128 可在設定啟用，須搭配支援對應 DoP 速率的 USB DAC。請以 DAC 的 DSD 指示與實際輸出確認。")
                        .foregroundStyle(Color("PlayerSecondaryText"))
                }
            }
            .navigationTitle("輸出資訊").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
