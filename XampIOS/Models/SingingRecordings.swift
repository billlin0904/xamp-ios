import AVFoundation
import Observation
import UIKit

@MainActor @Observable
final class SingingRecordings: NSObject, AVAudioPlayerDelegate {
    let directory: URL
    private(set) var items: [SingingRecording] = []
    private(set) var isSaving = false
    private(set) var failure: String?
    private(set) var previewID: UUID?
    private(set) var requestingPermission = false
    private(set) var permissionDenied = false
    @ObservationIgnored private var preview: AVAudioPlayer?
    @ObservationIgnored private var failedTake: SingingTake?
    var canRetry: Bool { failedTake != nil && !isSaving }

    init(directory: URL? = nil) {
        self.directory = directory ?? URL.documentsDirectory.appendingPathComponent("Karaoke Recordings", isDirectory: true)
        super.init()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }
    func requestPermission() async -> Bool {
        guard !requestingPermission else { return false }
        requestingPermission = true; failure = nil
        let granted = await AVAudioApplication.requestRecordPermission()
        requestingPermission = false; permissionDenied = !granted
        if !granted { failure = SingingError.permission.localizedDescription }
        return granted
    }
    func report(_ message: String) { failure = message }
    func accept(_ take: SingingTake) {
        guard !isSaving else { failure = "正在儲存上一段錄音，請稍後再試。"; return }
        isSaving = true; failedTake = take; failure = nil
        let background = UIApplication.shared.beginBackgroundTask(withName: "Save XAMP singing")
        Task {
            defer {
                isSaving = false
                if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
            }
            do {
                _ = try await SingingExporter.shared.save(take, to: directory)
                failedTake = nil; reload()
            } catch { failure = "錄音尚未儲存完成：\(error.localizedDescription) 請按重試儲存。" }
        }
    }
    func retrySave() { if let failedTake { accept(failedTake) } }
    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        items = files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url), let item = try? JSONDecoder().decode(SingingRecording.self, from: data),
                  item.id.uuidString == url.deletingPathExtension().lastPathComponent,
                  item.duration.isFinite, item.duration > 0,
                  FileManager.default.fileExists(atPath: audioURL(item).path) else { return nil }
            return item
        }.sorted { $0.date > $1.date }
    }
    func audioURL(_ item: SingingRecording) -> URL {
        let friendly = directory.appendingPathComponent(item.audioFilename)
        if FileManager.default.fileExists(atPath: friendly.path) { return friendly }
        return directory.appendingPathComponent(item.id.uuidString + ".m4a")
    }
    func togglePreview(_ item: SingingRecording) {
        if previewID == item.id { stopPreview(); return }
        stopPreview()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default); try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: audioURL(item))
            player.delegate = self
            guard player.play() else { throw SingingError.captureFailed }
            preview = player; previewID = item.id
        } catch { failure = "無法試聽錄音：\(error.localizedDescription)" }
    }
    func stopPreview() { preview?.stop(); preview = nil; previewID = nil }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.preview.map(ObjectIdentifier.init) == identifier else { return }
            self.stopPreview()
        }
    }
    @objc nonisolated private func background() { Task { @MainActor [weak self] in self?.stopPreview() } }
}
