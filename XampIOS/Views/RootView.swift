import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage("appearance") private var appearance = "light"
    @AppStorage("textSizeMode") private var textSizeMode = AppTextSizeMode.design.rawValue
    private var colorScheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "system" ? nil : .light
    }
    private var isPlayerVisible: Bool { model.isPlayerVisible }

    private var pickerTypes: [UTType] {
        switch model.filePickerKind {
        case .music: [.audio] + LyricsView.fileTypes.prefix(1)
        case .folder: [.folder]
        case .lyrics: LyricsView.fileTypes
        }
    }

    var body: some View {
        @Bindable var model = model
        GeometryReader { geometry in
            let layout = AdaptiveMusicLayout(size: geometry.size, accessibilityText: false)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    mainContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    if !isPlayerVisible, let track = model.currentTrack { MiniPlayer(track: track) }
                    if !isPlayerVisible && !layout.usesNavigationRail {
                        MonochromeTabBar(compact: layout.compactNavigation)
                            .background(!isPlayerVisible && model.currentTrack != nil ? Color("MiniPlayerSurface") : Color("Canvas"), ignoresSafeAreaEdges: [])
                            .background(Color("Canvas").ignoresSafeArea(.container, edges: .bottom))
                    }
                }
                if !isPlayerVisible && layout.usesNavigationRail {
                    MonochromeTabBar(vertical: true)
                        .frame(width: 88)
                        .background(Color("Canvas").ignoresSafeArea(.container, edges: [.top, .bottom, .trailing]))
                }
            }
        }
        .background {
            if isPlayerVisible { PlayerArtworkBackground(track: model.currentTrack) }
            else { Color("Canvas").ignoresSafeArea() }
        }
        .font(.inter(.body))
        .foregroundStyle(Color("PrimaryText"))
        .tint(Color.accentColor)
        .preferredColorScheme(colorScheme)
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if model.intro.isPlaying {
                    HStack(spacing: 12) {
                        Text("XAMP · 首次啟動音效").font(.inter(.footnote))
                        Button("略過") { model.intro.stop() }
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier("skipLaunchIntro")
                    }
                    .padding(.horizontal, 16)
                    .background(Color("Surface"), in: Capsule())
                }
                if model.isImporting {
                    ProgressView("正在匯入音樂…").padding(16).background(Color("Surface"), in: Capsule())
                        .accessibilityIdentifier("importProgress")
                }
            }
            .padding(.top, 8)
        }
        .fileImporter(isPresented: $model.isFilePickerPresented,
                      allowedContentTypes: pickerTypes,
                      allowsMultipleSelection: model.filePickerKind == .music) { result in
            let request = model.filePickerKind
            switch result {
            case .success(let urls):
                switch request {
                case .music: Task { await model.importFiles(urls) }
                case .folder:
                    if let url = urls.first { model.folderImportRequest = FolderImportRequest(url: url) }
                case .lyrics(let id):
                    if let url = urls.first, let track = model.track(id) {
                        Task { await model.replaceLyrics(url, for: track) }
                    }
                }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError {
                    model.importNotice = "目前無法選取檔案，請確認檔案已下載並可供存取。"
                }
            }
        }
        .sheet(item: $model.folderImportRequest) { request in
            FolderImportView(folder: request.url)
        }
        .alert("音樂庫", isPresented: Binding(
            get: { model.importNotice != nil && !isPlayerVisible },
            set: { if !$0 { model.importNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { model.importNotice = nil }
        } message: { Text(model.importNotice ?? "") }
        .appTextSize(AppTextSizeMode(rawValue: textSizeMode) ?? .design)
    }

    private var mainContent: some View {
        @Bindable var model = model
        return ZStack {
            TabView(selection: $model.selectedTab) {
                Tab("Home", systemImage: "house", value: MusicTab.home) {
                    NavigationStack { HomeView() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("Search", systemImage: "magnifyingglass", value: MusicTab.search) {
                    NavigationStack { SearchView() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("Library", systemImage: "square.stack", value: MusicTab.library) {
                    NavigationStack { LibraryView() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("Hotlist", systemImage: "flame", value: MusicTab.hotlist) {
                    NavigationStack { PlaylistsView() }.toolbar(.hidden, for: .tabBar)
                }
                Tab("Settings", systemImage: "gearshape", value: MusicTab.settings) {
                    SettingsView().toolbar(.hidden, for: .tabBar)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .opacity(isPlayerVisible ? 0 : 1)
            .allowsHitTesting(!isPlayerVisible)
            .accessibilityHidden(isPlayerVisible)
            if isPlayerVisible { NowPlayingView() }
        }
    }

}

struct HomeView: View {
    @Environment(LibraryModel.self) private var model
    var body: some View {
        Group {
            if model.currentTrack != nil { Color.clear }
            else {
                GeometryReader { geometry in
                  ScrollView {
                   VStack(spacing: 24) {
                    HStack {
                        Text("XAMP").font(.inter(.title2, weight: .bold))
                        Spacer()
                    }
                    Spacer()
                    ArtworkView(style: .sand).frame(width: 230, height: 230)
                    Text("讓音樂，回到主角。").font(.inter(.title3, weight: .semibold))
                    Text("從檔案匯入你的本機音樂。").font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                    Button("匯入音樂", systemImage: "plus") { model.openMusicPicker() }
                        .buttonStyle(.borderedProminent).foregroundStyle(Color("OnAccent"))
                        .accessibilityIdentifier("importMusic")
                    Button("尋找資料夾中的音樂", systemImage: "folder.badge.plus") { model.openFolderPicker() }
                        .frame(minHeight: 44)
                    Spacer()
                }
                   .padding(24)
                   .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                  }
                  .scrollIndicators(.hidden)
                }
                .background(Color("Canvas"))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct LibraryToolbar: ToolbarContent {
    @Environment(LibraryModel.self) private var model
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            ImportMusicMenu()
        }
    }
}

struct ImportMusicMenu: View {
    @Environment(LibraryModel.self) private var model
    var body: some View {
        Menu {
            Button("選取音樂檔案", systemImage: "music.note") { model.openMusicPicker() }
            Button("尋找資料夾中的音樂", systemImage: "folder.badge.plus") { model.openFolderPicker() }
        } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
        .accessibilityLabel("匯入本機音樂").accessibilityIdentifier("importMusic")
        .disabled(model.isImporting)
    }
}

struct MiniPlayer: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var track: Track
    var body: some View {
        HStack(spacing: 12) {
            Button { model.presentPlayer() } label: {
                HStack(spacing: 14) {
                    TrackArtwork(track: track, cornerRadius: 12).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title).font(.inter(.subheadline, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(track.artist).font(.inter(.caption)).foregroundStyle(Color(red: 0.75, green: 0.78, blue: 0.82)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(QuietPressStyle())
            .accessibilityLabel("展開播放頁，\(track.title)").accessibilityIdentifier("expandPlayer")
            if !typeSize.isAccessibilitySize {
                Button(model.favorites.contains(track.id) ? "取消喜歡" : "喜歡這首歌",
                       systemImage: model.favorites.contains(track.id) ? "heart.fill" : "heart") { model.toggleFavorite(track) }
                    .labelStyle(.iconOnly).font(.system(size: 23)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).buttonStyle(QuietPressStyle())
            }
            Button(model.isPlaying ? "暫停" : "播放", systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
                model.togglePlayback()
            }
            .labelStyle(.iconOnly).font(.system(size: 20, weight: .semibold))
            .foregroundStyle(Color(red: 0.09, green: 0.11, blue: 0.15))
            .frame(width: 48, height: 48).background(.white, in: RoundedRectangle(cornerRadius: 15))
            .buttonStyle(QuietPressStyle()).accessibilityIdentifier("miniPlayPause")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(Color("MiniPlayerSurface"), in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26))
    }
}

#Preview { RootView().environment(LibraryModel(useDemo: true)) }
