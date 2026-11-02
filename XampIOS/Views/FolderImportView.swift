import SwiftUI

struct FolderImportView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let folder: URL
    @State private var scan: MusicScanResult?
    @State private var selected: Set<URL> = []
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let scan {
                    List {
                        Section {
                            Text(folder.lastPathComponent).font(.inter(.headline))
                            Text("找到 \(scan.files.count) 首，已選取 \(selected.count) 首")
                                .font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                            if scan.reachedLimit { Text("資料夾較大，本次最多列出 10,000 首；可分次選取較小的資料夾。") }
                            if scan.unreadableFolders > 0 { Text("部分項目無法讀取，請確認檔案已下載並可供存取。") }
                        } footer: {
                            Text("包含子資料夾；同名 LRC 會一起匯入。內容相同的歌曲會略過。原始檔案會保留。")
                        }
                        if scan.files.isEmpty {
                            ContentUnavailableView("沒有找到音樂檔", systemImage: "folder", description: Text("請選取包含 FLAC、WAV、MP3、AAC 或 ALAC 等音樂檔的資料夾。"))
                        } else {
                            Section {
                                ForEach(scan.files) { item in
                                    Toggle(isOn: Binding(get: { selected.contains(item.url) }, set: { value in
                                        if value { selected.insert(item.url) } else { selected.remove(item.url) }
                                    })) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(item.url.deletingPathExtension().lastPathComponent).font(.inter(.body))
                                            Text(item.relativePath).font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                                                .lineLimit(2)
                                            if item.lyricsURL != nil {
                                                Label("附同步歌詞", systemImage: "text.bubble")
                                                    .font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                                            }
                                        }
                                        .padding(.vertical, 5)
                                    }
                                    .toggleStyle(MusicSelectionStyle())
                                }
                            } header: {
                                HStack {
                                    Text("選取歌曲")
                                    Spacer()
                                    Button(selected.count == scan.files.count ? "清除選取" : "全部選取") {
                                        selected = selected.count == scan.files.count ? [] : Set(scan.files.map(\.url))
                                    }
                                    .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .disabled(model.isImporting)
                } else if let failure {
                    ContentUnavailableView("無法掃描資料夾", systemImage: "folder.badge.questionmark", description: Text(failure))
                } else {
                    ProgressView("正在尋找本機音樂…").accessibilityIdentifier("folderScanProgress")
                }
            }
            .background(Color("Canvas"))
            .navigationTitle("尋找本機音樂").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(model.isImporting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("匯入 \(selected.count) 首") {
                        guard let scan else { return }
                        let chosen = scan.files.filter { selected.contains($0.url) }
                        Task { await model.importScannedFiles(chosen, from: folder); dismiss() }
                    }
                    .disabled(selected.isEmpty || model.isImporting)
                    .accessibilityIdentifier("importSelectedMusic")
                }
            }
            .overlay {
                if model.isImporting {
                    ProgressView("正在複製音樂與歌詞…")
                        .padding(24).background(Color("Surface"), in: RoundedRectangle(cornerRadius: 20))
                }
            }
            .interactiveDismissDisabled(model.isImporting)
            .task {
                do {
                    let result = try await LocalMusicScanner.scan(folder)
                    try Task.checkCancellation()
                    scan = result
                    selected = Set(result.files.map(\.url))
                } catch is CancellationError { }
                catch { failure = "請重新選取資料夾，並確認雲端檔案已下載、權限可供使用。" }
            }
        }
    }
}

private struct MusicSelectionStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 16) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23)).accessibilityHidden(true)
            }
            .foregroundStyle(Color("PrimaryText")).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(QuietPressStyle())
        .accessibilityValue(configuration.isOn ? "已選取" : "未選取")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}
