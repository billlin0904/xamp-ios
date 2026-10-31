import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage("appearance") private var appearance = "light"
    @AppStorage("textSizeMode") private var textSizeMode = AppTextSizeMode.design.rawValue
    private var colorScheme: ColorScheme? {
        appearance == "dark" ? .dark : appearance == "system" ? nil : .light
    }
    private var isPlayerVisible: Bool { model.showPlayer || (model.selectedTab == .home && model.currentTrack != nil) }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
          ZStack {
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
            .opacity(model.showPlayer ? 0 : 1)
            .allowsHitTesting(!model.showPlayer)
            .accessibilityHidden(model.showPlayer)
            if model.showPlayer { NowPlayingView() }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipped()
            VStack(spacing: 0) {
                if !isPlayerVisible, let track = model.currentTrack { MiniPlayer(track: track) }
                MonochromeTabBar()
                    .background(!isPlayerVisible && model.currentTrack != nil ? Color("MiniPlayerSurface") : Color("Canvas"), ignoresSafeAreaEdges: [])
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Color("Canvas").ignoresSafeArea())
        .font(.inter(.body))
        .foregroundStyle(Color("PrimaryText"))
        .tint(Color.accentColor)
        .preferredColorScheme(colorScheme)
        .onChange(of: model.selectedTab) { _, _ in model.showPlayer = false }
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
        .fileImporter(isPresented: $model.showFilePicker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await model.importFiles(urls) }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError {
                    model.importNotice = "目前無法選取這些檔案，請稍後再試。"
                }
            }
        }
        .alert("音樂庫", isPresented: Binding(
            get: { model.importNotice != nil && !isPlayerVisible },
            set: { if !$0 { model.importNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { model.importNotice = nil }
        } message: { Text(model.importNotice ?? "") }
        .appTextSize(AppTextSizeMode(rawValue: textSizeMode) ?? .design)
    }
}

struct HomeView: View {
    @Environment(LibraryModel.self) private var model
    var body: some View {
        Group {
            if model.currentTrack != nil { NowPlayingView() }
            else {
                VStack(spacing: 24) {
                    HStack {
                        Text("XAMP").font(.inter(.title2, weight: .bold))
                        Spacer()
                    }
                    Spacer()
                    ArtworkView(style: .sand).frame(width: 230, height: 230)
                    Text("讓音樂，回到主角。").font(.inter(.title3, weight: .semibold))
                    Text("從檔案匯入你的本機音樂。").font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                    Button("匯入音樂", systemImage: "plus") { model.showFilePicker = true }
                        .buttonStyle(.borderedProminent).foregroundStyle(Color("OnAccent"))
                        .accessibilityIdentifier("importMusic")
                    Spacer()
                }
                .padding(24)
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
            Button("選取音樂檔案", systemImage: "plus") { model.showFilePicker = true }
                .disabled(model.isImporting).accessibilityIdentifier("importMusic")
        }
    }
}

struct MiniPlayer: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var track: Track
    var body: some View {
        HStack(spacing: 12) {
            Button { model.showPlayer = true } label: {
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
