import SwiftUI

struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
    @State private var showReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image("BrandLogo")
                            .resizable().scaledToFit().frame(width: 48, height: 48)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("XAMP").font(.title2.weight(.bold))
                            Text("讓音樂，回到主角。").font(.subheadline).foregroundStyle(Color("SecondaryText"))
                        }
                    }
                    .padding(.vertical, 8)
                }
                Section("外觀") {
                    Picker("外觀模式", selection: $appearance) {
                        Text("跟隨系統").tag("system")
                        Text("淺色").tag("light")
                        Text("深色").tag("dark")
                    }
                }
                Section {
                    LabeledContent("版本", value: "0.1.0 · UI MVP")
                    LabeledContent("音樂庫", value: "\(model.tracks.count) 首歌曲")
                    LabeledContent("播放模式", value: "互動示範")
                } header: { Text("關於這一版") } footer: {
                    Text("本版提供可操作的介面預覽，不會播放音訊，也不會變更音訊裝置。封面、歌曲名稱與格式皆為示範資料。")
                }
                Section {
                    Button("還原示範音樂庫", systemImage: "arrow.counterclockwise") { showReset = true }
                } footer: {
                    Text("只會還原本次展示中的音樂庫、喜歡的歌曲及播放清單，不會更動「檔案」中的音樂。")
                }
                Section("設計") {
                    Label("支援系統文字大小", systemImage: "textformat.size")
                    Label("支援減少動態效果", systemImage: "figure.stand")
                    Label("原生 Liquid Glass 導覽", systemImage: "square.stack.3d.up")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .confirmationDialog("還原示範音樂庫？", isPresented: $showReset, titleVisibility: .visible) {
                Button("還原示範資料") { model.resetDemo() }
                Button("取消", role: .cancel) {}
            } message: { Text("本次新增的清單與檔名預覽將會重設。你的音樂檔案不受影響。") }
        }
    }
}
