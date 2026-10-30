import SwiftUI

struct NowPlayingView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showQueue = false
    @State private var showOutput = false

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let isWide = geometry.size.width > geometry.size.height && !typeSize.isAccessibilitySize
                ScrollView {
                    if let track = model.currentTrack {
                        Group {
                            if isWide {
                                HStack(alignment: .center, spacing: 36) {
                                    cover(track).frame(maxWidth: 280)
                                    controls(track).frame(maxWidth: 480)
                                }
                            } else {
                                VStack(spacing: 28) {
                                    cover(track).frame(maxWidth: 360)
                                    controls(track).frame(maxWidth: 480)
                                }
                            }
                        }
                        .frame(maxWidth: 860)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 28)
                        .padding(.top, isWide ? 8 : 24)
                        .padding(.bottom, 28)
                    }
                }
                .scrollIndicators(.hidden)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("正在播放")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("收合播放頁", systemImage: "chevron.down") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) { DemoBadge() }
            }
            .sheet(isPresented: $showQueue) { QueueView() }
            .sheet(isPresented: $showOutput) { OutputPreviewView() }
        }
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
    }

    private func cover(_ track: Track) -> some View {
        ArtworkView(style: track.artwork, cornerRadius: 20)
            .shadow(color: .black.opacity(0.12), radius: 18, y: 10)
            .accessibilityLabel("\(track.album) 的示範封面")
    }

    private func controls(_ track: Track) -> some View {
        @Bindable var model = model
        return VStack(spacing: 24) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(track.title).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text(track.artist).font(.body).foregroundStyle(Color("SecondaryText"))
                    Text(track.album).font(.subheadline).foregroundStyle(Color("SecondaryText"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                       systemImage: model.favorites.contains(track.id) ? "heart.fill" : "heart") {
                    model.toggleFavorite(track)
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
            }

            VStack(spacing: 6) {
                Slider(value: $model.progress, in: 0...max(track.duration ?? 1, 1))
                    .disabled(track.duration == nil)
                    .accessibilityLabel("播放進度，示範")
                    .accessibilityValue(Track.timeString(model.progress))
                HStack {
                    Text(Track.timeString(model.progress))
                    Spacer()
                    Text(track.duration.map { "−" + Track.timeString(max(0, $0 - model.progress)) } ?? "—")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color("SecondaryText"))
                .accessibilityHidden(true)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 26) { transportControls }
                HStack(spacing: 14) { transportControls }
            }
            .frame(maxWidth: .infinity)
            .labelStyle(.iconOnly)

            HStack {
                Button("隨機播放", systemImage: "shuffle") { model.shuffle.toggle() }
                    .foregroundStyle(model.shuffle ? Color.accentColor : Color("SecondaryText"))
                    .accessibilityValue(model.shuffle ? "已開啟" : "已關閉")
                Spacer()
                Button("重複播放", systemImage: "repeat") { model.repeatEnabled.toggle() }
                    .foregroundStyle(model.repeatEnabled ? Color.accentColor : Color("SecondaryText"))
                    .accessibilityValue(model.repeatEnabled ? "已開啟" : "已關閉")
                Spacer()
                Button("播放佇列", systemImage: "list.bullet") { showQueue = true }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .buttonStyle(TransportSecondaryStyle())

            VStack(spacing: 12) {
                Text("示範格式 · \(track.format)")
                    .font(.caption).foregroundStyle(Color("SecondaryText"))
                    .multilineTextAlignment(.center)
                Button("輸出資訊", systemImage: "hifispeaker") { showOutput = true }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                Text("互動展示模式 · 不會播放聲音")
                    .font(.footnote).foregroundStyle(Color("SecondaryText"))
                    .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder private var transportControls: some View {
        Button("上一首", systemImage: "backward.end.fill") { model.skip(-1) }
            .font(.title)
            .frame(minWidth: 56, minHeight: 56)
        Button(model.isPlaying ? "暫停示範" : "播放示範",
               systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
            model.isPlaying.toggle()
        }
        .font(.largeTitle)
        .frame(width: 80, height: 80)
        .foregroundStyle(Color("OnAccent"))
        .background(Color.accentColor, in: Circle())
        .accessibilityIdentifier("playerPlayPause")
        Button("下一首", systemImage: "forward.end.fill") { model.skip(1) }
            .font(.title)
            .frame(minWidth: 56, minHeight: 56)
    }
}

private struct TransportSecondaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 48, minHeight: 48)
            .background(configuration.isPressed ? Color.primary.opacity(0.08) : .clear, in: Capsule())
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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("目前為 UI 示範模式", systemImage: "info.circle")
                    Text("音訊引擎尚未連接，這個畫面不會偵測或切換 iPhone、耳機與 USB DAC。")
                        .foregroundStyle(Color("SecondaryText"))
                }
                Section("接下來的播放 MVP") {
                    Label("本機音樂播放", systemImage: "music.note")
                    Label("背景與鎖屏控制", systemImage: "lock")
                    Label("耳機與 USB DAC 路由驗證", systemImage: "hifispeaker")
                }
            }
            .navigationTitle("輸出資訊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
