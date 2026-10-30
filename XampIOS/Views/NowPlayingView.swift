import SwiftUI

struct NowPlayingView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showQueue = false
    @State private var showOutput = false

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > geometry.size.height && !typeSize.isAccessibilitySize
            let compact = geometry.size.height < 620
            ScrollView {
                VStack(spacing: 0) {
                    header
                    if let track = model.currentTrack {
                        if wide {
                            HStack(spacing: 32) {
                                cover(track).frame(width: min(240, max(120, geometry.size.height - 100)))
                                VStack(spacing: 18) {
                                    identity(track)
                                    waveform
                                    transport(compact: true)
                                }
                                .frame(maxWidth: 440)
                            }
                            .padding(.top, 10).padding(.horizontal, 28)
                        } else {
                            cover(track)
                                .frame(width: min(geometry.size.width - 64, max(140, geometry.size.height * 0.40)))
                                .padding(.top, compact ? 8 : 16)
                            identity(track).padding(.top, compact ? 18 : 30)
                            waveform.padding(.top, compact ? 18 : 30)
                            transport(compact: compact).padding(.top, compact ? 18 : 24)
                        }
                    }
                }
                .frame(maxWidth: 860).frame(maxWidth: .infinity)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("playerScroll")
        }
        .background(Color("Canvas"))
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showOutput) { OutputPreviewView() }
        .alert("播放訊息", isPresented: Binding(
            get: { model.importNotice != nil && !model.showSettings },
            set: { if !$0 { model.importNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { model.importNotice = nil }
        } message: { Text(model.importNotice ?? "") }
    }

    private var header: some View {
        HStack {
            Button("收合播放頁", systemImage: "chevron.down") {
                if model.showPlayer { model.showPlayer = false }
                else { model.selectedTab = .library }
            }
            .labelStyle(.iconOnly).frame(width: 44, height: 44)
            Spacer()
            Text("Now Playing").font(.inter(.headline, weight: .semibold))
            Spacer()
            Button("播放佇列", systemImage: "music.note.list") { showQueue = true }
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
        }
        .font(.system(size: 21, weight: .regular))
        .foregroundStyle(Color("PrimaryText"))
        .buttonStyle(QuietPressStyle())
        .padding(.horizontal, 16).padding(.top, 4)
    }

    private func cover(_ track: Track) -> some View {
        TrackArtwork(track: track, cornerRadius: 26)
            .shadow(color: .black.opacity(0.22), radius: 24, y: 22)
            .accessibilityLabel("\(track.album) 專輯封面")
    }

    private func identity(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 4) {
            Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                   systemImage: model.favorites.contains(track.id) ? "heart.fill" : "heart") { model.toggleFavorite(track) }
                .labelStyle(.iconOnly).font(.system(size: 22)).frame(width: 44, height: 44)
                .foregroundStyle(Color("SecondaryText"))
            VStack(spacing: 9) {
                Text(track.title).font(.inter(.title2, weight: .bold))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.center)
                Text(track.artist).font(.inter(.body)).foregroundStyle(Color("SecondaryText"))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            Menu {
                Button("輸出資訊", systemImage: "hifispeaker") { showOutput = true }
                Button("倒退 10 秒", systemImage: "gobackward.10") { model.seek(max(0, model.progress - 10)) }
                    .disabled(model.audio.duration == 0)
                Button("前進 10 秒", systemImage: "goforward.10") { model.seek(min(model.playbackDuration, model.progress + 10)) }
                    .disabled(model.audio.duration == 0)
                Button("匯入音樂", systemImage: "plus") { model.showFilePicker = true }
                Button("設定", systemImage: "gearshape") { model.showSettings = true }
            } label: { Image(systemName: "ellipsis").font(.system(size: 20)).frame(width: 44, height: 44) }
                .foregroundStyle(Color("SecondaryText")).accessibilityLabel("播放選項")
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
                Text(Track.timeString(model.playbackDuration)).foregroundStyle(Color("SecondaryText"))
            }
            .font(.inter(.caption).monospacedDigit()).accessibilityHidden(true)
        }
        .padding(.horizontal, 24)
    }

    private func transport(compact: Bool) -> some View {
        HStack(spacing: 0) {
            Button("隨機播放", systemImage: "shuffle") { model.shuffle.toggle() }
                .foregroundStyle(Color(model.shuffle ? "PrimaryText" : "SecondaryText"))
                .accessibilityValue(model.shuffle ? "已開啟" : "已關閉")
                .frame(maxWidth: .infinity, minHeight: 44)
            Button("上一首", systemImage: "backward.end.fill") { model.skip(-1) }
                .frame(maxWidth: .infinity, minHeight: 44)
            RoundTransportButton(isPlaying: model.isPlaying, size: compact ? 64 : 72) { model.togglePlayback() }
                .accessibilityIdentifier("playerPlayPause")
                .padding(.horizontal, 10)
            Button("下一首", systemImage: "forward.end.fill") { model.skip(1) }
                .frame(maxWidth: .infinity, minHeight: 44)
            Button("單曲重複", systemImage: model.repeatEnabled ? "repeat.1" : "repeat") { model.repeatEnabled.toggle() }
                .foregroundStyle(Color(model.repeatEnabled ? "PrimaryText" : "SecondaryText"))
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
                    LabeledContent("播放器", value: "iOS 原生音訊")
                }
                Section {
                    Text("檔案格式不代表裝置的實際輸出取樣率。此版尚未提供 DSD／DoP、升頻與 bit-perfect 保證。")
                        .foregroundStyle(Color("SecondaryText"))
                }
            }
            .navigationTitle("輸出資訊").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
