import Foundation
import Observation
import UIKit

@MainActor @Observable
final class KaraokeController: NSObject {
    private(set) var trackID: String?
    private(set) var stems: KaraokeStems?
    private(set) var enabled = false
    private(set) var vocalLevel: Float = 0.2
    private(set) var progress: Double?
    private(set) var failure: String?
    private(set) var cancelling = false
    @ObservationIgnored private var task: Task<KaraokeStems, Error>?
    @ObservationIgnored private var job: UUID?
    var isPreparing: Bool { progress != nil }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(memoryWarning), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }
    func selectTrack(_ id: String?) {
        guard id != trackID else { return }
        task?.cancel(); task = nil; job = nil
        trackID = id; stems = nil; enabled = false
        progress = nil; failure = nil; cancelling = false
    }
    func prepare(id: String, source: URL) async -> Bool {
        selectTrack(id)
        guard !isPreparing else { return false }
        let token = UUID(); job = token; progress = 0; failure = nil; cancelling = false
        let report: @Sendable (Double) async -> Void = { [weak self] value in
            await self?.received(value, token: token)
        }
        let worker = Task.detached(priority: .userInitiated) {
            try await KaraokePreparation.shared.prepare(source, progress: report)
        }
        task = worker
        do {
            let ready = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
            guard job == token, trackID == id else { return false }
            if worker.isCancelled { throw CancellationError() }
            try Task.checkCancellation()
            stems = ready; progress = nil; task = nil; job = nil; cancelling = false
            return true
        } catch {
            guard job == token else { return false }
            task = nil; job = nil; progress = nil; cancelling = false
            if !(error is CancellationError) { failure = error.localizedDescription }
            return false
        }
    }
    func cancelPreparation() {
        guard isPreparing else { return }
        cancelling = true; task?.cancel()
    }
    func setEnabled(_ value: Bool) { enabled = value && stems != nil }
    func setLevel(_ value: Float) { vocalLevel = min(max(value.isFinite ? value : 1, 0), 1) }
    func clearReady() { enabled = false; stems = nil; failure = nil }
    private func received(_ value: Double, token: UUID) {
        guard job == token else { return }
        progress = value
    }
    @objc nonisolated private func background() {
        Task { @MainActor [weak self] in
            guard let self, self.isPreparing else { return }
            self.failure = "伴奏製作已取消，請保持 App 在前景再試一次。"
            self.cancelPreparation()
        }
    }
    @objc nonisolated private func memoryWarning() {
        Task { @MainActor [weak self] in
            guard let self, self.isPreparing else { return }
            self.failure = "可用記憶體不足，伴奏製作已取消，請稍後再試。"
            self.cancelPreparation()
        }
    }
}
