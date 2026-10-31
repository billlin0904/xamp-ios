import SwiftUI

struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "light"
    @AppStorage("textSizeMode") private var textSizeMode = AppTextSizeMode.design.rawValue

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image("BrandLogo")
                            .resizable().scaledToFit().frame(width: 48, height: 48)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("XAMP 2").font(.inter(.title2, weight: .bold))
                            Text("讓音樂，回到主角。").font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                        }
                    }
                    .padding(.vertical, 8)
                }
                Section {
                    Picker("外觀模式", selection: $appearance) {
                        Text("跟隨系統").tag("system")
                        Text("淺色").tag("light")
                        Text("深色").tag("dark")
                    }
                    Picker("文字大小", selection: $textSizeMode) {
                        Text("設計標準").tag(AppTextSizeMode.design.rawValue)
                        Text("跟隨系統").tag(AppTextSizeMode.system.rawValue)
                    }
                    .accessibilityIdentifier("textSizeMode")
                } header: { Text("外觀") } footer: {
                    Text("設計標準維持參考版面的字級；跟隨系統則使用 iPhone 的文字大小設定。只影響 XAMP。")
                }
                Section {
                    LabeledContent("版本", value: "0.4.2 · XAMP Core")
                    LabeledContent("音樂庫", value: "\(model.tracks.count) 首歌曲")
                    LabeledContent("播放模式", value: "本機音樂")
                    LabeledContent("播放引擎", value: "XAMP C++ · PCM")
                } header: { Text("關於這一版") } footer: {
                    Text("匯入的音樂會複製到 App 內保存；音樂庫、播放清單與喜歡的歌曲會保留。移除 App 會一併刪除這些副本，請保留原始音樂檔案。")
                }
                Section {
                    NavigationLink("開源授權") {
                        ScrollView {
                            Text(Bundle.main.url(forResource: "Core-Licenses", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
                                .font(.footnote).textSelection(.enabled).padding()
                        }
                        .navigationTitle("開源授權")
                        .navigationBarTitleDisplayMode(.inline)
                    }
                }
                Section("設計") {
                    Label("支援系統文字大小", systemImage: "textformat.size")
                    Label("支援減少動態效果", systemImage: "figure.stand")
                    Label("Inter 字體與黑白介面", systemImage: "circle.lefthalf.filled")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
