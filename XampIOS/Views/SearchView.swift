import SwiftUI

struct SearchView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    private var query: String { model.searchQuery }
    @FocusState private var queryFocused: Bool
    private var results: [Track] { model.results(for: query, scope: model.searchScope) }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    TextField("歌名、演出者、專輯或檔名", text: $model.searchQuery)
                        .focused($queryFocused).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.search).onSubmit { queryFocused = false }
                        .accessibilityLabel("搜尋本機音樂").accessibilityIdentifier("localMusicSearch")
                    if !query.isEmpty {
                        Button("清除搜尋", systemImage: "xmark.circle.fill") { model.searchQuery = "" }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                }
                .font(.inter(.body)).padding(.leading, 16).padding(.trailing, 4).frame(minHeight: 52)
                .background(Color("Surface"), in: RoundedRectangle(cornerRadius: 14))
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())) {
                    Text("本機音樂庫 · \(model.tracks.count) 首").font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Menu {
                        Picker("搜尋範圍", selection: $model.searchScope) {
                            ForEach(MusicSearchScope.allCases) { scope in Text(scope.rawValue).tag(scope) }
                        }
                    } label: { Label(model.searchScope.rawValue, systemImage: "line.3.horizontal.decrease") }
                    .font(.inter(.footnote)).frame(minHeight: 44).accessibilityLabel("搜尋範圍：\(model.searchScope.rawValue)")
                }
            }
            .padding(.horizontal, 20).padding(.top, 8)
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
                            Button { model.searchScope = .all; model.searchQuery = suggestion; queryFocused = false } label: {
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
                    Text("試試其他關鍵字或搜尋範圍，也能選取資料夾尋找尚未匯入的歌曲。")
                } actions: {
                    Button("清除搜尋") { model.searchQuery = "" }.buttonStyle(.borderedProminent)
                        .foregroundStyle(Color("OnAccent"))
                    Button("尋找資料夾中的音樂") { model.openFolderPicker() }.frame(minHeight: 44)
                }
            } else {
                List {
                    Section {
                        CollectionRows(tracks: results)
                    } header: { Text("搜尋結果 · \(results.count) 首歌曲") }
                }
            }
          }
          .scrollDismissesKeyboard(.interactively)
        }
        .scrollContentBackground(.hidden)
        .background { FrostedBackground() }
        .navigationTitle("搜尋")
        .toolbar { LibraryToolbar() }
    }
}
