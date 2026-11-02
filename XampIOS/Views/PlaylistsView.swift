import SwiftUI

struct PlaylistsView: View {
    @Environment(LibraryModel.self) private var model
    @State private var showCreate = false
    @State private var title = ""

    var body: some View {
        List {
            Section {
                CollectionHeader(title: "你的收藏", detail: "\(model.playlists.count) 張播放清單")
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            Section {
                NavigationLink {
                    TrackCollectionView(title: "喜歡的歌曲", tracks: model.tracks.filter { model.favorites.contains($0.id) })
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "heart.fill")
                            .accessibilityHidden(true)
                            .font(.inter(.title2))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 56, height: 56)
                            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("喜歡的歌曲").font(.inter(.headline))
                            Text("\(model.favorites.count) 首歌曲").font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                        }
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color("Surface"))
            }
            Section("你的播放清單") {
                ForEach(model.playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlistID: playlist.id)
                    } label: {
                        HStack(spacing: 16) {
                            PlaylistCover(trackIDs: playlist.trackIDs)
                                .frame(width: 64, height: 64)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(playlist.title).font(.inter(.body, weight: .semibold))
                                Text("\(playlist.trackIDs.count) 首 · \(playlist.subtitle)")
                                    .font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(Color("Surface"))
                }
                .onDelete { model.deletePlaylists(at: $0) }
            }
            Section {
                Button("新增播放清單", systemImage: "plus") { title = ""; showCreate = true }
                    .frame(minHeight: 44)
                    .listRowBackground(Color("Surface"))
            } footer: {
                Text("播放清單與喜歡的歌曲會保存在這台裝置。")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FrostedBackground() }
        .navigationTitle("Hotlist")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增播放清單", systemImage: "plus") { title = ""; showCreate = true }
            }
        }
        .alert("新增播放清單", isPresented: $showCreate) {
            TextField("播放清單名稱", text: $title)
            Button("取消", role: .cancel) {}
            Button("建立") { model.addPlaylist(title) }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: { Text("給這一段聆聽時間取個名字。") }
    }
}

struct PlaylistCover: View {
    @Environment(LibraryModel.self) private var model
    var trackIDs: [String]

    var body: some View {
        let items = trackIDs.compactMap(model.track)
        Group {
            if items.count > 1 {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    ForEach(0..<2) { row in
                        GridRow {
                            ForEach(0..<2) { column in
                                TrackArtwork(track: items[(row * 2 + column) % items.count], cornerRadius: 0)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else if let first = items.first {
                TrackArtwork(track: first, cornerRadius: 12)
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.accentColor.opacity(0.12))
                    .overlay { Image(systemName: "music.note.list").font(.inter(.title2)).foregroundStyle(Color.accentColor) }
            }
        }
        .accessibilityHidden(true)
    }
}

struct PlaylistDetailView: View {
    @Environment(LibraryModel.self) private var model
    var playlistID: UUID
    @State private var showAdd = false

    private var playlist: MusicPlaylist? { model.playlists.first { $0.id == playlistID } }
    private var tracks: [Track] { playlist?.trackIDs.compactMap(model.track) ?? [] }

    var body: some View {
        List {
            Section {
                CollectionSummary(title: playlist?.title ?? "播放清單", subtitle: playlist?.subtitle ?? "你的收藏",
                                  detail: "\(tracks.count) 首歌曲") {
                    PlaylistCover(trackIDs: playlist?.trackIDs ?? [])
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                if !tracks.isEmpty {
                    CollectionActions(tracks: tracks)
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            if tracks.isEmpty {
                ContentUnavailableView {
                    Label("收藏下一首喜歡的歌", systemImage: "music.note.list")
                } description: {
                    Text("把音樂庫的歌曲加入這張播放清單。")
                } actions: {
                    Button("加入歌曲") { showAdd = true }.buttonStyle(.borderedProminent)
                        .foregroundStyle(Color("OnAccent"))
                }
                .listRowBackground(Color.clear)
            } else {
                Section("清單歌曲") { CollectionRows(tracks: tracks) }
            }
        }
        .scrollContentBackground(.hidden)
        .background { FrostedBackground() }
        .navigationTitle("播放清單")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("加入歌曲", systemImage: "text.badge.plus") { showAdd = true }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                List(model.tracks) { track in
                    Button {
                        model.add(track, to: playlistID)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title).foregroundStyle(.primary)
                                Text(track.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                            }
                            Spacer()
                            Image(systemName: (playlist?.trackIDs.contains(track.id) ?? false) ? "checkmark.circle.fill" : "plus.circle")
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(minHeight: 52)
                    }
                    .accessibilityLabel("\(track.title)，\((playlist?.trackIDs.contains(track.id) ?? false) ? "已加入" : "加入播放清單")")
                    .listRowBackground(Color("Surface"))
                }
                .scrollContentBackground(.hidden)
                .background { FrostedBackground() }
                .navigationTitle("加入歌曲")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { showAdd = false } }
                }
            }
        }
    }
}

struct TrackCollectionView: View {
    var title: String
    var tracks: [Track]

    var body: some View {
        Group {
            if tracks.isEmpty {
                ContentUnavailableView("還沒有喜歡的歌曲", systemImage: "heart",
                                       description: Text("在歌曲的更多選項中，點選「喜歡這首歌」。"))
            } else {
                List { CollectionRows(tracks: tracks) }
            }
        }
        .scrollContentBackground(.hidden)
        .background { FrostedBackground() }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
