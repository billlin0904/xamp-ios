import SwiftUI

struct KaraokeControlsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let karaoke = model.karaoke
        NavigationStack {
            Form {
                if let track = model.currentTrack {
                    Section {
                        Text(track.title).font(.inter(.headline, weight: .semibold))
                        Text(track.artist).font(.inter(.subheadline)).foregroundStyle(Color("SecondaryText"))
                    }
                }
                Section {
                    if let progress = karaoke.progress {
                        ProgressView(value: progress) { Text(karaoke.cancelling ? "正在取消…" : "正在製作伴奏…") }
                            currentValueLabel: { Text(progress, format: .percent.precision(.fractionLength(0))) }
                            .accessibilityIdentifier("karaokePreparationProgress")
                        Button("取消製作", role: .cancel) { karaoke.cancelPreparation() }.disabled(karaoke.cancelling)
                    } else if karaoke.stems == nil {
                        Button("製作這首歌的伴奏", systemImage: "waveform.badge.mic") { Task { await model.prepareKaraoke() } }
                            .accessibilityIdentifier("prepareKaraoke")
                            .disabled(model.currentTrack?.isDemo != false)
                    }
                    if karaoke.stems != nil {
                        Toggle("卡拉 OK", isOn: Binding(get: { karaoke.enabled }, set: { model.setKaraokeEnabled($0) }))
                            .tint(Color("SwitchTrack")).accessibilityIdentifier("karaokeEnabled")
                            .disabled(model.audio.isRecording || model.recordings.isSaving)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("原唱音量")
                                Spacer()
                                Text(Double(karaoke.vocalLevel), format: .percent.precision(.fractionLength(0)))
                                    .monospacedDigit().foregroundStyle(Color("SecondaryText"))
                            }
                            Slider(value: Binding(get: { Double(karaoke.vocalLevel) }, set: { model.setKaraokeVocalLevel(Float($0)) }), in: 0...1)
                                .accessibilityLabel("原唱音量").accessibilityIdentifier("karaokeVocalLevel")
                            HStack { Text("伴奏"); Spacer(); Text("保留原唱") }
                                .font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                        }
                        .padding(.vertical, 8).disabled(!karaoke.enabled || model.audio.isRecording)
                    }
                    if let failure = karaoke.failure { Text(failure).foregroundStyle(Color("SecondaryText")) }
                } footer: {
                    Text(karaoke.stems == nil ? "首次製作請保持 App 在前景。音樂在此裝置處理，原始檔案會保留。" : "卡拉 OK 使用 PCM 混音；關閉後回復原本的音訊輸出設定。")
                }
                if model.audio.isRecording {
                    Section {
                        Toggle("耳機耳返", isOn: Binding(get: { model.audio.isMonitoring }, set: { model.audio.setMonitoring($0) }))
                            .tint(Color("SwitchTrack")).disabled(!model.audio.canMonitor)
                    }
                }
                if karaoke.stems != nil {
                    Section {
                        Button("移除此首伴奏", role: .destructive) { Task { await model.removeKaraokeCache() } }
                            .disabled(model.audio.isRecording || model.recordings.isSaving || model.recordings.canRetry)
                    }
                }
            }
            .navigationTitle("歌唱設定").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .scrollContentBackground(.hidden).background(Color("Canvas"))
        }
        .onDisappear { model.recordings.stopPreview() }
    }
}
