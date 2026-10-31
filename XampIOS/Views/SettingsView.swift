import SwiftUI

struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage(AudioOutputMode.preferenceKey) private var outputMode = AudioOutputMode.pcm.rawValue
    @AppStorage(AudioOutputMode.confirmationKey) private var dacSupportsDoP = false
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
                        Text("黑色").tag("dark")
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
                    Toggle("我的 USB DAC 支援 DSD64 DoP", isOn: $dacSupportsDoP)
                        .accessibilityIdentifier("confirmDoPDAC")
                    Picker("音訊輸出", selection: $outputMode) {
                        Text("PCM").tag(AudioOutputMode.pcm.rawValue)
                        Text("PCM → DSD64（DoP，實驗性）")
                            .tag(AudioOutputMode.dsd64DoP.rawValue).disabled(!dacSupportsDoP)
                    }
                    .accessibilityIdentifier("audioOutputMode")
                    if outputMode == AudioOutputMode.dsd64DoP.rawValue {
                        LabeledContent("DSD", value: "2.8224 MHz · 1-bit")
                        LabeledContent("USB 傳輸", value: "DoP · 176.4 kHz／24-bit")
                        Text("PCM → 44.1 kHz → DSD64 → USB DAC")
                            .font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                    }
                    LabeledContent("目前播放", value: model.audio.signalPath)
                } header: { Text("音訊輸出") } footer: {
                    Text("DSD64 DoP 須使用相容的外接 USB DAC。系統音量須為 100%，請先降低 DAC／擴大機音量，再調整手機音量；聆聽音量由 DAC 控制。裝置、取樣率或系統音量改變時會停止。非 44.1 kHz 音源會先重取樣；此為轉換輸出，並非原始 PCM bit-perfect。實驗功能仍需以 DAC 的 DSD 指示與實際輸出驗證。切換設定後，按播放重新載入。")
                }
                .onChange(of: outputMode) { _, _ in model.outputSettingsChanged() }
                .onChange(of: dacSupportsDoP) { _, confirmed in
                    if !confirmed { outputMode = AudioOutputMode.pcm.rawValue }
                    model.outputSettingsChanged()
                }
                Section {
                    LabeledContent("版本", value: "0.5.1 · XAMP Core")
                    LabeledContent("音樂庫", value: "\(model.tracks.count) 首歌曲")
                    LabeledContent("播放模式", value: "本機音樂")
                    LabeledContent("播放引擎", value: "XAMP C++ · \(model.audio.signalPath)")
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
                Section("隱私與支援") {
                    NavigationLink("隱私權政策") { PrivacyPolicyView() }
                    Link("問題回報", destination: URL(string: "https://github.com/billlin0904/xamp2/issues")!)
                }
                Section("設計") {
                    Label("支援系統文字大小", systemImage: "textformat.size")
                    Label("支援減少動態效果", systemImage: "figure.stand")
                    Label("Inter 字體與黑白介面", systemImage: "circle.lefthalf.filled")
                }
            }
            .listRowBackground(Color("Surface"))
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color("Canvas"))
            .toolbarBackground(Color("Canvas"), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}
