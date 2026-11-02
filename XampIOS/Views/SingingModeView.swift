import SwiftUI

/// An explicit destination from the lyrics icon. Entering only changes the UI;
/// preparing accompaniment and opening the microphone require separate actions.
struct SingingModeView: View {
    @Environment(LibraryModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let onExit: () -> Void
    let onSettings: () -> Void
    let onFindOnline: (Track) -> Void
    @State private var showRecordings = false
    @State private var hasEntered = false
    @State private var hasLeft = false
    @State private var previousTrackID: String?
    @State private var previousKaraoke = false
    @State private var action: Task<Void, Never>?
    @State private var savedNotice = false

    private var rehearsing: Bool { model.karaoke.enabled && model.audio.isPlaying }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 500
            VStack(spacing: 0) {
                HStack {
                    Button("返回歌詞", systemImage: "chevron.left") { leave(); onExit() }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).accessibilityIdentifier("exitSingingMode")
                    Spacer(minLength: 8)
                    Text("歌唱模式").font(.inter(.headline, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("我的錄音", systemImage: "waveform") { showRecordings = true }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).accessibilityIdentifier("singingRecordings")
                        .accessibilityValue("\(model.recordings.items.count) 段錄音")
                    Button("歌唱設定", systemImage: "slider.horizontal.3", action: onSettings)
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).accessibilityIdentifier("singingSettings")
                }
                .font(.system(size: 21)).buttonStyle(QuietPressStyle()).padding(.horizontal, 16)
                if let track = model.currentTrack {
                    if !compact {
                        Text(track.title).font(.inter(.subheadline, weight: .semibold)).lineLimit(2)
                            .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.vertical, 6)
                    }
                    LyricsView(track: track, onFindOnline: { onFindOnline(track) }, focused: true, singingStage: true)
                        .id(track.id).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                controls(compact: compact)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 700).padding(.horizontal, 20).padding(.vertical, compact ? 8 : 12)
                    .frame(maxWidth: .infinity)
                    .background(Color("Canvas").opacity(reduceTransparency ? 1 : 0.82))
            }
        }
        .foregroundStyle(Color("PrimaryText"))
        .sheet(isPresented: $showRecordings) { SingingRecordingsView() }
        .onAppear {
            guard !hasEntered else { return }
            hasEntered = true; previousTrackID = model.currentID; previousKaraoke = model.karaoke.enabled
        }
        .onDisappear { if !model.isPlayerVisible { leave() } }
        .onChange(of: model.recordings.items.count) { old, new in if new > old { savedNotice = true } }
    }

    @ViewBuilder
    private func controls(compact: Bool) -> some View {
        VStack(spacing: 10) {
            if let progress = model.karaoke.progress {
                ProgressView(value: progress) { Text(model.karaoke.cancelling ? "正在取消…" : "正在準備伴奏…") }
                    currentValueLabel: { Text(progress, format: .percent.precision(.fractionLength(0))) }
                    .accessibilityIdentifier("singingPreparation")
                Button("取消準備") { action?.cancel(); model.karaoke.cancelPreparation() }
                    .frame(minHeight: 44).disabled(model.karaoke.cancelling)
            } else if model.audio.isRecording {
                HStack {
                    Label("錄音中 \(SingingControlsView.time(model.audio.recordingDuration))", systemImage: "record.circle")
                        .font(.inter(.subheadline, weight: .semibold)).monospacedDigit()
                    Spacer()
                    Button("停止並儲存", systemImage: "stop.fill") { model.audio.pause() }
                        .buttonStyle(.borderedProminent).tint(Color("AccentColor"))
                        .foregroundStyle(Color("OnAccent"))
                        .frame(minHeight: 44).accessibilityIdentifier("stopSinging")
                }
                if !compact {
                    ProgressView(value: Double(model.audio.microphoneLevel)) { Text("麥克風音量") }
                        .font(.inter(.caption)).accessibilityIdentifier("microphoneLevel")
                }
            } else if model.recordings.isSaving {
                ProgressView("正在儲存錄音…").frame(minHeight: 44)
            } else {
                HStack(spacing: 12) {
                    Button(rehearsing ? "暫停練唱" : "開始練唱", systemImage: rehearsing ? "pause.fill" : "play.fill") {
                        if rehearsing { model.audio.pause() }
                        else { action = Task { await model.beginRehearsal() } }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.borderedProminent)
                    .tint(Color("AccentColor")).accessibilityIdentifier("rehearsalButton")
                    .foregroundStyle(Color("OnAccent"))
                    .disabled(model.currentTrack?.isDemo != false || model.recordings.requestingPermission || model.recordings.canRetry)
                    Button("開始錄音", systemImage: "record.circle") {
                        savedNotice = false
                        action = Task { await model.beginSinging() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.bordered)
                    .accessibilityIdentifier("startSinging")
                    .disabled(model.karaoke.stems == nil || model.recordings.requestingPermission || model.recordings.canRetry)
                }
                if model.recordings.requestingPermission { ProgressView("正在確認麥克風權限…") }
                else if model.karaoke.stems == nil {
                    Text("開始練唱會先準備伴奏，準備好後即可錄音。")
                        .font(.inter(.caption)).foregroundStyle(Color("PlayerSecondaryText"))
                } else {
                    HStack(spacing: 12) {
                        Text("原唱").font(.inter(.caption))
                        Slider(value: Binding(get: { Double(model.karaoke.vocalLevel) }, set: { model.setKaraokeVocalLevel(Float($0)) }), in: 0...1)
                            .accessibilityLabel("原唱音量")
                        Text(Double(model.karaoke.vocalLevel), format: .percent.precision(.fractionLength(0)))
                            .font(.inter(.caption).monospacedDigit()).frame(minWidth: 40)
                    }
                }
                if savedNotice {
                    HStack {
                        Text("錄音已儲存").font(.inter(.footnote))
                        Button("回聽") { showRecordings = true }.frame(minHeight: 44)
                    }
                }
            }
            if let failure = model.karaoke.failure ?? model.recordings.failure {
                Text(failure).font(.inter(.footnote)).fixedSize(horizontal: false, vertical: true)
                if model.recordings.permissionDenied {
                    Button("開啟系統設定") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                        .frame(minHeight: 44)
                }
                if model.recordings.canRetry { Button("重試儲存") { model.recordings.retrySave() }.frame(minHeight: 44) }
            }
        }
    }

    private func leave() {
        guard !hasLeft else { return }
        hasLeft = true; action?.cancel()
        model.leaveSingingMode(restoringKaraoke: previousKaraoke, trackID: previousTrackID)
    }
}
