import SwiftUI

struct SearchView: View {
    @Environment(LibraryModel.self) private var model
    @State private var query = ""

    var body: some View {
        Group {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .font(.largeTitle)
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                            Text("下一首想聽什麼？").font(.title2.weight(.bold))
                            Text("搜尋你的歌曲、演出者與專輯。")
                                .font(.body).foregroundStyle(Color("SecondaryText"))
                        }
                        .padding(.vertical, 20)
                        .listRowBackground(Color.clear)
                    }
                    Section("探索示範音樂庫") {
                        ForEach(["XAMP", "晨光", "Blue Hour"], id: \.self) { suggestion in
                            Button {
                                query = suggestion
                            } label: {
                                Label(suggestion, systemImage: "arrow.up.left")
                                    .frame(minHeight: 44)
                            }
                        }
                    }
                }
            } else if model.results(for: query).isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    Section("\(model.results(for: query).count) 首歌曲") {
                        ForEach(model.results(for: query)) { track in TrackRow(track: track) }
                    }
                }
            }
        }
        .navigationTitle("搜尋")
        .searchable(text: $query, prompt: "歌曲、演出者或專輯")
        .toolbar { LibraryToolbar() }
    }
}
