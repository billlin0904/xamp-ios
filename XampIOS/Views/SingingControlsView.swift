import SwiftUI

struct SingingControlsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    var showsControls = true

    var body: some View {
        let recordings = model.recordings
        if showsControls { Section {
            if model.audio.isRecording {
                Label("錄音中 \(Self.time(model.audio.recordingDuration))", systemImage: "record.circle")
                    .foregroundStyle(.red).monospacedDigit()
                ProgressView(value: Double(model.audio.microphoneLevel)) { Text("麥克風音量") }
                    .accessibilityIdentifier("microphoneLevel")
                Toggle("耳機耳返", isOn: Binding(get: { model.audio.isMonitoring }, set: { model.audio.setMonitoring($0) }))
                    .tint(Color("SwitchTrack")).disabled(!model.audio.canMonitor)
                    .accessibilityIdentifier("singingMonitoring")
                Button("停止並儲存錄音", systemImage: "stop.circle.fill", role: .destructive) { model.audio.pause() }
                    .frame(minHeight: 44).accessibilityIdentifier("stopSinging")
            } else if recordings.isSaving {
                ProgressView("正在儲存錄音…").frame(minHeight: 44).accessibilityIdentifier("savingSinging")
            } else {
                Button("開始唱歌與錄音", systemImage: "mic.fill") { Task { await model.beginSinging() } }
                    .frame(minHeight: 44).accessibilityIdentifier("startSinging")
                    .disabled(model.karaoke.stems == nil || recordings.requestingPermission || recordings.canRetry)
                if recordings.requestingPermission { ProgressView("正在確認麥克風權限…") }
            }
            if let failure = recordings.failure {
                Text(failure).foregroundStyle(Color("SecondaryText")).fixedSize(horizontal: false, vertical: true)
                if recordings.permissionDenied {
                    Button("開啟系統設定") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                        .frame(minHeight: 44)
                }
                if recordings.canRetry { Button("重試儲存") { recordings.retrySave() }.frame(minHeight: 44) }
            }
        } header: { Text("唱歌與錄音") } footer: {
            Text(model.karaoke.stems == nil ? "先製作這首歌的伴奏，即可開始錄音。" :
                "建議戴耳機錄音。耳返可讓你從耳機聽到自己的聲音；手機喇叭不提供耳返。暫停、切歌或離開 App 時會結束並儲存。")
        }
        }
        if !recordings.items.isEmpty {
            Section {
                ForEach(recordings.items) { item in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(item.title).font(.inter(.headline, weight: .semibold)).lineLimit(2)
                        Text("\(item.date.formatted(date: .abbreviated, time: .shortened)) · \(Self.time(item.duration))")
                            .font(.inter(.caption)).foregroundStyle(Color("SecondaryText"))
                        HStack {
                            Button(recordings.previewID == item.id ? "停止試聽" : "試聽",
                                   systemImage: recordings.previewID == item.id ? "stop.fill" : "play.fill") { model.previewRecording(item) }
                                .frame(minHeight: 44).disabled(model.audio.isRecording || recordings.isSaving)
                                .accessibilityLabel("\(recordings.previewID == item.id ? "停止試聽" : "試聽") \(item.title)")
                            Spacer()
                            ShareLink(item: recordings.audioURL(item)) { Label("分享", systemImage: "square.and.arrow.up") }
                                .frame(minHeight: 44)
                        }.buttonStyle(.borderless)
                    }.padding(.vertical, 8)
                }
            } header: { Text("我的錄音") } footer: {
                Text("已儲存在「檔案 → 我的 iPhone／iPad → XAMP 2 → Karaoke Recordings」。")
            }
        }
    }
    static func time(_ value: Double) -> String {
        let seconds = max(0, Int(value.isFinite ? value : 0))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct SingingRecordingsView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if model.recordings.items.isEmpty {
                    ContentUnavailableView("還沒有錄音", systemImage: "waveform", description: Text("完成錄音後，可以在這裡試聽與分享。"))
                } else { Form { SingingControlsView(showsControls: false) } }
            }
            .navigationTitle("我的錄音").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .scrollContentBackground(.hidden).background(Color("Canvas"))
        }
        .onAppear { model.recordings.reload() }
        .onDisappear { model.recordings.stopPreview() }
    }
}
