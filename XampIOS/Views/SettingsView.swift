import SwiftUI

struct SettingsView: View {
    @Environment(LibraryModel.self) private var model
    @AppStorage(AudioOutputMode.preferenceKey) private var outputMode = AudioOutputMode.pcm.rawValue
    @AppStorage(AudioOutputMode.confirmationKey) private var dacSupportsDoP = false
    @AppStorage(AudioOutputMode.dsd128ConfirmationKey) private var dacSupportsDSD128 = false
    @State private var previewDoPFormat: DoPFormat?
    @State private var formatFailure: String?
    private var selectedMode: AudioOutputMode { AudioOutputMode(rawValue: outputMode) ?? .pcm }
    @AppStorage(ResamplingSettings.engineKey) private var resamplingEngine = ResamplingEngine.apple.rawValue
    @AppStorage(ResamplingSettings.qualityKey) private var resamplingQuality = ResamplingQuality.best.rawValue
    @AppStorage(ResamplingSettings.rateKey) private var resamplingRate = 0
    @AppStorage(ResamplingSettings.phaseKey) private var minimumPhase = false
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
                } header: { Text("外觀") }
                Section {
                    Toggle("我的 USB DAC 支援 DoP", isOn: $dacSupportsDoP)
                        .tint(Color("SwitchTrack"))
                        .accessibilityIdentifier("confirmDoPDAC")
                    Picker("音訊輸出", selection: $outputMode) {
                        Text("PCM").tag(AudioOutputMode.pcm.rawValue)
                        Text("PCM → DSD64（DoP，實驗性）")
                            .tag(AudioOutputMode.dsd64DoP.rawValue).disabled(!dacSupportsDoP)
                        Text("PCM → DSD128（原取樣率，DoP）")
                            .tag(AudioOutputMode.dsd128DirectDoP.rawValue).disabled(!dacSupportsDoP)
                    }
                    .accessibilityIdentifier("audioOutputMode")
                    if selectedMode == .dsd128DirectDoP {
                        Toggle("DAC 支援本模式的 DSD128 DoP", isOn: $dacSupportsDSD128)
                            .tint(Color("SwitchTrack")).accessibilityIdentifier("confirmDSD128DAC")
                    }
                    if selectedMode.isDoP {
                        if let format = previewDoPFormat {
                            LabeledContent("DSD", value: "\(format.dsdTitle) · 1-bit")
                            LabeledContent("USB 傳輸", value: "DoP · \(ResamplingSettings.rateTitle(format.carrierRate))／24-bit")
                        } else if let formatFailure {
                            Text(formatFailure).font(.inter(.footnote))
                        } else {
                            LabeledContent("DSD／USB 傳輸", value: "依音源取樣率")
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("目前播放").font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                        Text(model.audio.signalPath).font(.inter(.subheadline))
                            .accessibilityIdentifier("activeSignalPath")
                        if let note = model.audio.sampleRateNote {
                            Text(note).font(.inter(.footnote)).foregroundStyle(Color("SecondaryText"))
                        }
                    }.padding(.vertical, 4)
                } header: { Text("音訊輸出") } footer: {
                    if selectedMode.isDoP {
                        Text("系統音量需為 100%；請從 DAC 調整聆聽音量。")
                    }
                }
                .onChange(of: outputMode) { _, _ in model.outputSettingsChanged() }
                .onChange(of: dacSupportsDSD128) { _, _ in model.outputSettingsChanged() }
                .onChange(of: dacSupportsDoP) { _, confirmed in
                    if !confirmed { outputMode = AudioOutputMode.pcm.rawValue }
                    model.outputSettingsChanged()
                }
                Section {
                  if selectedMode == .dsd128DirectDoP {
                    LabeledContent("PCM 前級", value: "原取樣率（不重採樣）")
                  } else {
                    Picker("重採樣引擎", selection: $resamplingEngine) {
                        ForEach(ResamplingEngine.allCases) { Text($0.title).tag($0.rawValue) }
                    }.accessibilityIdentifier("resamplingEngine")
                    if resamplingEngine != ResamplingEngine.apple.rawValue {
                        Picker("處理品質", selection: $resamplingQuality) {
                            ForEach(ResamplingQuality.allCases) { Text($0.title).tag($0.rawValue) }
                        }.accessibilityIdentifier("resamplingQuality")
                    }
                    if resamplingEngine == ResamplingEngine.soxr.rawValue {
                        Picker("SoXR 相位", selection: $minimumPhase) {
                            Text("線性相位").tag(false)
                            Text("最小相位").tag(true)
                        }.accessibilityIdentifier("resamplingPhase")
                    }
                    if outputMode == AudioOutputMode.dsd64DoP.rawValue {
                        LabeledContent("DSD64 前級", value: "44.1 kHz")
                    } else {
                        Picker("PCM 目標取樣率", selection: $resamplingRate) {
                            ForEach(ResamplingSettings.rates, id: \.self) { rate in
                                Text(rate == 0 ? "自動（跟隨音源）" : ResamplingSettings.rateTitle(Double(rate))).tag(rate)
                            }
                        }.accessibilityIdentifier("resamplingRate")
                    }
                  }
                } header: { Text("重採樣") }
                .onChange(of: resamplingEngine) { _, _ in model.outputSettingsChanged() }
                .onChange(of: resamplingQuality) { _, _ in model.outputSettingsChanged() }
                .onChange(of: resamplingRate) { _, _ in model.outputSettingsChanged() }
                .onChange(of: minimumPhase) { _, _ in model.outputSettingsChanged() }
                Section {
                    LabeledContent("版本", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")")
                    LabeledContent("音樂庫", value: "\(model.tracks.count) 首歌曲")
                    LabeledContent("播放模式", value: "本機音樂")
                } header: { Text("關於") }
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
            }
            .listRowBackground(Color("Surface"))
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(Color("Canvas"))
            .toolbarBackground(Color("Canvas"), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .task(id: outputMode + ":" + (model.currentID ?? "")) {
                previewDoPFormat = nil; formatFailure = nil
                guard selectedMode.isDoP, let url = model.currentAudioURL else { return }
                let mode = selectedMode
                do {
                    let format = try await Task.detached(priority: .utility) { try DoPFormat.inspect(url, mode: mode) }.value
                    try Task.checkCancellation()
                    previewDoPFormat = format
                } catch is CancellationError { return }
                catch { formatFailure = "無法讀取此檔案，或來源取樣率不支援所選的 DSD 模式。" }
            }
        }
    }
}
