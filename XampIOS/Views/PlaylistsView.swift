import SwiftUI

struct PlaylistsView: View {
    @Environment(LibraryModel.self) private var model
    @State private var showCreate = false
    @State private var title = ""

    var body: some View {
        List {
            Section {
                NavigationLink {
                    TrackCollectionView(title: "喜歡的歌曲", tracks: model.tracks.filter { model.favorites.contains($0.id) })
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "heart.fill")
                            .font(.title2)
                            .foregroundStyle(.pink)
                            .frame(width: 56, height: 56)
                            .background(.pink.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("喜歡的歌曲").font(.headline)
                            Text("\(model.favorites.count) 首歌曲").font(.subheadline).foregroundStyle(Color("SecondaryText"))
                        }
                    }
                    .padding(.vertical, 4)
                }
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
                                Text(playlist.title).font(.body.weight(.semibold))
                                Text("\(playlist.trackIDs.count) 首 · \(playlist.subtitle)")
                                    .font(.subheadline).foregroundStyle(Color("SecondaryText"))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete { model.playlists.remove(atOffsets: $0) }
            }
            Section {
                Button("新增播放清單", systemImage: "plus") { title = ""; showCreate = true }
                    .frame(minHeight: 44)
            } footer: {
                Text("這是 UI 預覽，播放清單的變更只保留在本次開啟期間。")
            }
        }
        .navigationTitle("播放清單")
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
        if let first = trackIDs.first.flatMap(model.track) {
            ArtworkView(style: first.artwork, cornerRadius: 10)
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.accentColor.opacity(0.12))
                .overlay { Image(systemName: "music.note.list").font(.title2).foregroundStyle(Color.accentColor) }
                .accessibilityHidden(true)
        }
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
            if tracks.isEmpty {
                ContentUnavailableView {
                    Label("收藏下一首喜歡的歌", systemImage: "music.note.list")
                } description: {
                    Text("把音樂庫的歌曲加入這張播放清單。")
                } actions: {
                    Button("加入歌曲") { showAdd = true }.buttonStyle(.borderedProminent)
                }
            } else {
                Section {
                    Button("播放示範", systemImage: "play.fill") {
                        if let first = tracks.first { model.select(first, from: tracks) }
                    }
                    .frame(minHeight: 44)
                }
                Section {
                    ForEach(tracks) { track in TrackRow(track: track, collection: tracks) }
                }
            }
        }
        .navigationTitle(playlist?.title ?? "播放清單")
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
                                Text(track.artist).font(.subheadline).foregroundStyle(Color("SecondaryText"))
                            }
                            Spacer()
                            Image(systemName: (playlist?.trackIDs.contains(track.id) ?? false) ? "checkmark.circle.fill" : "plus.circle")
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(minHeight: 52)
                    }
                    .accessibilityLabel("\(track.title)，\((playlist?.trackIDs.contains(track.id) ?? false) ? "已加入" : "加入播放清單")")
                }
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
                List(tracks) { track in TrackRow(track: track, collection: tracks) }
            }
        }
        .navigationTitle(title)
    }
}
