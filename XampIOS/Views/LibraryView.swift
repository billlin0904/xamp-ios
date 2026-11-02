import SwiftUI

struct LibraryView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showSongs = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text("Library").font(.inter(.title, weight: .bold))
                    Spacer()
                    Button("搜尋本機音樂", systemImage: "magnifyingglass") { model.selectedTab = .search }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    ImportMusicMenu()
                }
                HStack {
                    Text("Albums").font(.inter(.title3, weight: .semibold))
                    Spacer()
                    Button("All songs") { showSongs = true }.font(.inter(.subheadline))
                        .foregroundStyle(Color("SecondaryText")).frame(minHeight: 44)
                }
                if model.albums.isEmpty {
                    ContentUnavailableView {
                        Label("你的音樂庫還是空的", systemImage: "music.note")
                    } description: { Text("匯入本機檔案，開始收藏音樂。") }
                    actions: {
                        Button("匯入音樂") { model.openMusicPicker() }
                            .buttonStyle(.borderedProminent).foregroundStyle(Color("OnAccent"))
                        Button("尋找資料夾中的音樂") { model.openFolderPicker() }
                            .frame(minHeight: 44)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 250 : 140), spacing: 20)], alignment: .leading, spacing: 28) {
                        ForEach(model.albums) { album in
                            NavigationLink { AlbumDetailView(album: album) } label: {
                                VStack(alignment: .leading, spacing: 9) {
                                    if let first = album.tracks.first { TrackArtwork(track: first, cornerRadius: 22) }
                                    Text(album.title).font(.inter(.headline, weight: .semibold))
                                        .foregroundStyle(Color("PrimaryText")).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    Text(album.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                                }
                            }
                            .buttonStyle(QuietPressStyle())
                            .accessibilityLabel("\(album.title)，\(album.artist)，\(album.tracks.count) 首")
                        }
                    }
                }
            }
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(Color("Canvas"))
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showSongs) {
            TrackCollectionView(title: "All songs", tracks: model.tracks)
        }
    }
}

struct AlbumDetailView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let album: Album
    @State private var showLocalInfo = false
    @State private var showAlbumInfo = false
    @State private var showOutput = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Button("返回音樂庫", systemImage: "chevron.left") { dismiss() }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    Spacer()
                    Button("搜尋", systemImage: "magnifyingglass") { model.selectedTab = .search }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                }
                .font(.system(size: 21, weight: .regular))
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .top, spacing: 22))) {
                    if let first = album.tracks.first {
                        TrackArtwork(track: first, cornerRadius: 22)
                            .frame(width: typeSize.isAccessibilitySize ? 104 : 132, height: typeSize.isAccessibilitySize ? 104 : 132)
                            .shadow(color: .black.opacity(0.10), radius: 16, y: 12)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Album · \(album.tracks.count) \(album.tracks.count == 1 ? "song" : "songs")")
                            .font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                        Button { showAlbumInfo = true } label: {
                            Text(album.title).font(.inter(.title2, weight: .bold))
                                .lineLimit(2).truncationMode(.tail)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(QuietPressStyle()).accessibilityLabel(album.title)
                        .accessibilityHint("顯示完整專輯資訊").accessibilityIdentifier("albumTitle")
                        Button { model.searchScope = .artist; model.searchQuery = album.artist; model.selectedTab = .search } label: {
                            Text(album.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                                .lineLimit(2).truncationMode(.tail)
                        }
                        .buttonStyle(QuietPressStyle()).accessibilityLabel("搜尋演出者 \(album.artist)")
                        HStack(spacing: 10) {
                            Menu {
                                ForEach(model.playlists) { playlist in
                                    Button(playlist.title) { for track in album.tracks { model.add(track, to: playlist.id) } }
                                }
                                Button("建立專輯播放清單", systemImage: "plus") {
                                    model.addPlaylist(album.title)
                                    if let last = model.playlists.last { for track in album.tracks { model.add(track, to: last.id) } }
                                }
                            } label: {
                                Image(systemName: "music.note")
                                    .frame(width: 25, height: 25)
                                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(lineWidth: 1.1) }
                                    .overlay(alignment: .topTrailing) {
                                        Image(systemName: "plus").font(.system(size: 11, weight: .medium))
                                            .padding(2).background(Color("Canvas")).offset(x: 6, y: -6)
                                    }
                                    .frame(width: 44, height: 44)
                            }
                                .accessibilityLabel("加入播放清單")
                            Button("本機檔案資訊", systemImage: "arrow.down.circle") { showLocalInfo = true }
                                .labelStyle(.iconOnly).frame(width: 44, height: 44)
                            Menu {
                                Button("輸出資訊", systemImage: "hifispeaker") { showOutput = true }
                                Button("匯入音樂", systemImage: "plus") { model.openMusicPicker() }
                            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 30).overlay { Capsule().strokeBorder(lineWidth: 1.3) } }
                                .frame(minHeight: 44).accessibilityLabel("專輯選項")
                        }
                        .font(.system(size: 21)).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 4)
                CollectionActions(tracks: album.tracks)
                LazyVStack(spacing: 4) {
                    ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                        TrackRow(track: track, collection: album.tracks, showArtwork: false, index: index)
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden).background(Color("Canvas"))
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showOutput) { OutputPreviewView() }
        .sheet(isPresented: $showAlbumInfo) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(album.title).font(.inter(.title2, weight: .bold)).textSelection(.enabled)
                        Text(album.artist).font(.inter(.body)).foregroundStyle(Color("SecondaryText"))
                        Text("\(album.tracks.count) 首歌曲").font(.inter(.subheadline))
                    }
                    .frame(maxWidth: 700, alignment: .leading).frame(maxWidth: .infinity).padding(24)
                }
                .background(Color("Canvas")).foregroundStyle(Color("PrimaryText"))
                .navigationTitle("專輯資訊").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showAlbumInfo = false } } }
            }
        }
        .alert("已儲存於本機", isPresented: $showLocalInfo) {
            Button("完成", role: .cancel) {}
        } message: {
            Text("這張專輯的 \(album.tracks.count) 首歌曲已複製到 XAMP，可以離線播放。")
        }
    }
}
