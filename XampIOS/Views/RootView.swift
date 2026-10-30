import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage("appearance") private var appearance = "system"

    private var colorScheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "light" ? .light : nil
    }

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Tab("音樂庫", systemImage: "square.stack.fill", value: MusicTab.library) {
                NavigationStack { LibraryView() }
            }
            Tab("播放清單", systemImage: "music.note.list", value: MusicTab.playlists) {
                NavigationStack { PlaylistsView() }
            }
            Tab("搜尋", systemImage: "magnifyingglass", value: MusicTab.search, role: .search) {
                NavigationStack { SearchView() }
            }
        }
        .tabViewBottomAccessory {
            if let track = model.currentTrack { MiniPlayer(track: track) }
        }
        .tabBarMinimizeBehavior(.never)
        .tint(Color.accentColor)
        .preferredColorScheme(colorScheme)
        .sheet(isPresented: $model.showPlayer) { NowPlayingView() }
        .sheet(isPresented: $model.showSettings) { SettingsView() }
        .fileImporter(isPresented: $model.showFilePicker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): model.previewFiles(urls)
            case .failure:
                model.importNotice = "目前無法選取這些檔案，請稍後再試。"
            }
        }
        .alert("檔案預覽", isPresented: Binding(
            get: { model.importNotice != nil },
            set: { if !$0 { model.importNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { model.importNotice = nil }
        } message: { Text(model.importNotice ?? "") }
    }
}

struct LibraryToolbar: ToolbarContent {
    @Environment(LibraryModel.self) private var model

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("選取音樂檔案", systemImage: "plus") { model.showFilePicker = true }
                .accessibilityIdentifier("importMusic")
            Button("設定", systemImage: "gearshape") { model.showSettings = true }
                .accessibilityIdentifier("openSettings")
        }
    }
}

struct MiniPlayer: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var track: Track

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.showPlayer = true
            } label: {
                HStack(spacing: 12) {
                    ArtworkView(style: track.artwork, cornerRadius: 6).frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("UI 示範 · 無音訊").font(.caption2).foregroundStyle(Color("SecondaryText")).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("展開播放頁，\(track.title)")
            .accessibilityIdentifier("expandPlayer")
            Button(model.isPlaying ? "暫停示範" : "播放示範",
                   systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
                model.isPlaying.toggle()
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityIdentifier("miniPlayPause")
            if !typeSize.isAccessibilitySize {
                Button("下一首", systemImage: "forward.end.fill") { model.skip(1) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

#Preview {
    RootView().environment(LibraryModel())
}
