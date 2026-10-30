import SwiftUI

struct SearchView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    private var query: String { model.searchQuery }
    private var results: [Track] { model.results(for: query) }

    var body: some View {
        @Bindable var model = model
        Group {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                List {
                    Section {
                        CollectionHeader(title: "下一首，從這裡找到。", detail: model.tracks.isEmpty ? "先從右上角「＋」匯入音樂。" : "搜尋你的歌曲、演出者與專輯。")
                            .padding(.vertical, 8)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    }
                    Section("快速探索") {
                        ForEach(Array(Set(model.tracks.map(\.artist))).sorted().prefix(3), id: \.self) { suggestion in
                            Button { model.searchQuery = suggestion } label: {
                                HStack(spacing: 16) {
                                    if !typeSize.isAccessibilitySize {
                                        Image(systemName: "magnifyingglass").accessibilityHidden(true)
                                    }
                                    Text(suggestion).foregroundStyle(Color("PrimaryText"))
                                    Spacer(minLength: 8)
                                    if !typeSize.isAccessibilitySize {
                                        Image(systemName: "arrow.up.left").accessibilityHidden(true)
                                    }
                                }
                                .font(.inter(.body)).frame(minHeight: 44)
                            }
                            .listRowBackground(Color("Surface"))
                        }
                    }
                    Section("從專輯開始") {
                        ForEach(model.albums.prefix(3)) { album in
                            NavigationLink { AlbumDetailView(album: album) } label: {
                                HStack(spacing: 16) {
                                    if let first = album.tracks.first { TrackArtwork(track: first, cornerRadius: 12).frame(width: 56, height: 56) }
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(album.title).font(.inter(.headline))
                                        Text(album.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(Color("Surface"))
                        }
                    }
                }
            } else if results.isEmpty {
                ContentUnavailableView {
                    Label("沒有找到這首歌", systemImage: "magnifyingglass")
                } description: {
                    Text("試試其他歌名、演出者或專輯名稱。")
                } actions: {
                    Button("清除搜尋") { model.searchQuery = "" }.buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    Section {
                        CollectionRows(tracks: results)
                    } header: { Text("搜尋結果 · \(results.count) 首歌曲") }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { FrostedBackground() }
        .navigationTitle("搜尋")
        .searchable(text: $model.searchQuery, prompt: "歌曲、演出者或專輯")
        .toolbar { LibraryToolbar() }
    }
}
