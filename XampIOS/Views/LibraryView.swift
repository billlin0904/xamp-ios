import SwiftUI

struct LibraryView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showTracks = false

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 154), spacing: 20)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("把喜歡的音樂，帶在身邊。").font(.subheadline).foregroundStyle(Color("SecondaryText"))
                        Text("\(model.albums.count) 張專輯 · \(model.tracks.count) 首歌曲")
                            .font(.caption).foregroundStyle(Color("SecondaryText"))
                    }
                    Spacer(minLength: 12)
                    DemoBadge()
                }

                if model.tracks.isEmpty {
                    ContentUnavailableView {
                        Label("你的音樂，從這裡開始", systemImage: "music.note")
                    } description: {
                        Text("從「檔案」選取音樂，或先探索示範音樂庫。")
                    } actions: {
                        Button("選取音樂檔案") { model.showFilePicker = true }.buttonStyle(.borderedProminent)
                        Button("載入示範資料") { model.resetDemo() }
                    }
                } else {
                    Picker("瀏覽方式", selection: $showTracks) {
                        Text("專輯").tag(false)
                        Text("歌曲").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if showTracks {
                        LazyVStack(spacing: 8) {
                            ForEach(model.tracks) { track in
                                TrackRow(track: track)
                                Divider()
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 20) {
                            HStack {
                                Text("最近加入").font(.title2.weight(.bold))
                                Spacer()
                                Text("示範收藏").font(.caption).foregroundStyle(Color("SecondaryText"))
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 28) {
                                ForEach(model.albums) { album in
                                    NavigationLink {
                                        AlbumDetailView(album: album)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 10) {
                                            ArtworkView(style: album.artwork)
                                            Text(album.title).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                                            Text(album.artist).font(.subheadline).foregroundStyle(Color("SecondaryText")).lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(album.title)，\(album.artist)，\(album.tracks.count) 首")
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .navigationTitle("音樂庫")
        .toolbar { LibraryToolbar() }
        .background(Color(.systemBackground))
    }
}

struct AlbumDetailView: View {
    @Environment(LibraryModel.self) private var model
    let album: Album

    var body: some View {
        List {
            Section {
                VStack(spacing: 16) {
                    ArtworkView(style: album.artwork).frame(maxWidth: 260)
                    VStack(spacing: 4) {
                        Text(album.title).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                        Text(album.artist).font(.body).foregroundStyle(Color("SecondaryText"))
                        Text("\(album.tracks.count) 首歌曲 · 示範專輯").font(.caption).foregroundStyle(Color("SecondaryText"))
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack { albumActions }
                        VStack { albumActions }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section("歌曲") {
                ForEach(album.tracks) { track in TrackRow(track: track, collection: album.tracks) }
            }
            Section {
                Text("UI 示範資料，尚未接上音訊播放。").font(.footnote).foregroundStyle(Color("SecondaryText"))
            }
        }
        .navigationTitle("專輯")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var albumActions: some View {
        Button("播放示範", systemImage: "play.fill") {
            if let first = album.tracks.first { model.select(first, from: album.tracks) }
        }
        .buttonStyle(.borderedProminent)
        .frame(minHeight: 44)
        Button("隨機播放", systemImage: "shuffle") {
            let order = album.tracks.shuffled()
            if let first = order.first { model.select(first, from: order) }
            model.shuffle = true
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
    }
}
