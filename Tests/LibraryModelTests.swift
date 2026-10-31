import AVFoundation
import UIKit
import MediaPlayer
import Foundation
import Testing
import SwiftUI
import XampCore
@testable import XampIOS

@MainActor
struct LibraryModelTests {
    @Test func searchMatchesChineseTitleAndCaseInsensitiveArtist() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        #expect(model.results(for: " 潮汐 ").map(\.id) == ["ocean-1"])
        #expect(model.results(for: "blue hour").map(\.id) == ["ocean-1"])
        #expect(model.results(for: " \n ").isEmpty)
    }

    @Test func skipWrapsAndResetsProgress() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        model.skip(-1)
        #expect(model.currentID == model.queue.last)
        #expect(model.progress == 0)
        model.skip(1)
        #expect(model.currentID == model.queue.first)
    }

    @Test func playlistNamesAreTrimmedAndEmptyNamesRejected() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        let count = model.playlists.count
        model.addPlaylist(" \n ")
        #expect(model.playlists.count == count)
        model.addPlaylist("  我的清單  ")
        #expect(model.playlists.last?.title == "我的清單")
    }

    @Test func addingSameTrackToPlaylistDoesNotDuplicateIt() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        model.addPlaylist("測試")
        let id = model.playlists.last!.id
        let track = model.tracks[0]
        model.add(track, to: id)
        model.add(track, to: id)
        #expect(model.playlists.last?.trackIDs == [track.id])
    }

    @Test func playNextInsertsDirectlyAfterCurrentItem() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        let item = model.tracks.last!
        model.playNext(item)
        #expect(model.queue[1] == item.id)
        #expect(model.currentID == model.queue[0])
    }

    @Test func favoriteCanBeAddedAndRemoved() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        let item = model.tracks[0]
        model.toggleFavorite(item)
        #expect(model.favorites.contains(item.id))
        model.toggleFavorite(item)
        #expect(!model.favorites.contains(item.id))
    }

    @Test func resetRestoresDemoAndPausesPreview() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        model.addPlaylist("臨時")
        model.resetDemo()
        #expect(model.playlists.count == DemoLibrary.playlists.count)
        #expect(!model.isPlaying)
        #expect(model.queue == DemoLibrary.tracks.map(\.id))
    }
}

// These integration tests use app-owned temporary directories and silent PCM fixtures.
@MainActor @Suite(.serialized)
struct LocalMusicIntegrationTests {
    private func fixture(_ name: String = "local.wav", seconds: Double = 2) throws -> (URL, URL) {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent(name)
        let frames = UInt32(seconds * 44100)
        var data = Data()
        func ascii(_ value: String) { data.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        func u32(_ value: UInt32) { var v = value.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        ascii("RIFF"); u32(36 + frames * 2); ascii("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(44100); u32(88200); u16(2); u16(16)
        ascii("data"); u32(frames * 2); data.append(Data(count: Int(frames * 2)))
        try data.write(to: source)
        return (root, source)
    }

    @Test func importCopiesFilesAndRestoresLibraryAndPlaylists() async throws {
        let (root, source) = try fixture("原始歌曲.wav")
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library")
        let model = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        #expect(model.tracks.isEmpty)
        await model.importFiles([source])
        let track = try #require(model.tracks.first)
        #expect(!track.isDemo)
        #expect(track.title == "原始歌曲")
        #expect(abs((track.duration ?? 0) - 2) < 0.1)
        try FileManager.default.removeItem(at: source)
        model.addPlaylist("收藏")
        model.add(track, to: try #require(model.playlists.first?.id))
        model.toggleFavorite(track)
        let restored = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        #expect(restored.tracks == model.tracks)
        #expect(restored.playlists.first?.trackIDs == [track.id])
        #expect(restored.favorites == [track.id])
        restored.select(track)
        defer { restored.audio.stop() }
        #expect(restored.isPlaying)
        try await Task.sleep(for: .milliseconds(350))
        #expect(restored.progress > 0)
        restored.togglePlayback()
        let paused = restored.progress
        #expect(!restored.isPlaying)
        try await Task.sleep(for: .milliseconds(250))
        #expect(abs(restored.progress - paused) < 0.05)
        restored.seek(1.2)
        #expect(abs(restored.progress - 1.2) < 0.05)
        restored.togglePlayback()
        #expect(restored.isPlaying)
    }

    @Test func partialImportRejectsInvalidAudioAndCleansUpCopies() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let invalid = root.appendingPathComponent("broken.mp3")
        try Data("not audio".utf8).write(to: invalid)
        let store = MusicLibraryStore(root: root.appendingPathComponent("Library"))
        let report = await store.importFiles([invalid, source])
        #expect(report.tracks.count == 1)
        #expect(report.failures == ["broken.mp3"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.mediaDirectory.path).count == 1)
    }

    @Test func invalidPathsCannotEscapeMusicDirectory() {
        let store = MusicLibraryStore(root: URL.temporaryDirectory)
        var track = DemoLibrary.tracks[0]
        track.localFilename = "../outside.wav"
        #expect(store.mediaURL(for: track) == nil)
    }

    @Test func endOfTrackAdvancesAndSingleRepeatKeepsCurrentTrack() async throws {
        let (root, source) = try fixture(seconds: 0.3)
        defer { try? FileManager.default.removeItem(at: root) }
        let second = root.appendingPathComponent("second.wav")
        try FileManager.default.copyItem(at: source, to: second)
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source, second])
        #expect(model.tracks.count == 2)
        let first = try #require(model.tracks.first)
        model.select(first)
        defer { model.audio.stop() }
        try await Task.sleep(for: .milliseconds(450))
        #expect(model.currentID == model.tracks.last?.id)
        model.repeatEnabled = true
        model.select(first)
        try await Task.sleep(for: .milliseconds(450))
        #expect(model.currentID == first.id)
        #expect(model.isPlaying)
    }

    @Test func failedIndexWriteRollsBackImportedFiles() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library")
        let model = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        try FileManager.default.createDirectory(at: libraryRoot.appendingPathComponent("library.json"), withIntermediateDirectories: true)
        await model.importFiles([source])
        #expect(model.tracks.isEmpty)
        #expect(model.importNotice != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: libraryRoot.appendingPathComponent("Music").path).isEmpty)
    }
    @Test func backgroundInterruptionPausesPlayback() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source])
        model.select(try #require(model.tracks.first))
        defer { model.audio.stop() }
        #expect(model.isPlaying)
        await Task.detached {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        }.value
        try await Task.sleep(for: .milliseconds(100))
        #expect(!model.isPlaying)
    }

    @Test func remoteControlsPublishAndDriveTheRealTransport() async throws {
        let (root, source) = try fixture(seconds: 6)
        defer { try? FileManager.default.removeItem(at: root) }
        let second = root.appendingPathComponent("second.wav")
        try FileManager.default.copyItem(at: source, to: second)
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        #expect(!model.nowPlaying.perform(.play))
        await model.importFiles([source, second])
        let first = try #require(model.tracks.first)
        model.select(first)
        defer { model.audio.stop() }
        #expect(model.nowPlaying.state?.trackID == first.id)
        #expect(model.nowPlaying.information[MPMediaItemPropertyTitle] as? String == first.title)
        #expect(model.nowPlaying.information[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1)
        #expect(model.nowPlaying.state?.queueCount == 2)
        #expect(model.nowPlaying.perform(.pause))
        #expect(!model.isPlaying)
        #expect(model.nowPlaying.information[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0)
        #expect(model.nowPlaying.perform(.seek(2.5)))
        #expect(abs(model.progress - 2.5) < 0.05)
        #expect(model.nowPlaying.information[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double == 2.5)
        #expect(!model.nowPlaying.perform(.seek(.nan)))
        #expect(model.nowPlaying.perform(.play))
        #expect(model.isPlaying)
        // AVAudioPlayer resumes on an audio render boundary (a few ms either side).
        #expect(abs(model.progress - 2.5) < 0.05)
        #expect(model.nowPlaying.perform(.next))
        #expect(model.currentID == model.tracks[1].id)
        #expect(model.nowPlaying.state?.queueIndex == 1)
        #expect(model.nowPlaying.perform(.previous))
        #expect(model.currentID == first.id)
        #expect(model.nowPlaying.perform(.stop))
        #expect(!model.isPlaying)
        #expect(model.progress == 0)
    }

    @Test func interruptionAndMediaResetUpdateSystemMetadata() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source])
        model.select(try #require(model.tracks.first))
        defer { model.audio.stop() }
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.nowPlaying.state?.isPlaying == false)
        #expect(model.nowPlaying.information[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0)
        #expect(model.nowPlaying.perform(.play))
        NotificationCenter.default.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.nowPlaying.state == nil)
        #expect(model.nowPlaying.information.isEmpty)
        #expect(!model.nowPlaying.perform(.play))
        #expect(model.importNotice != nil)
    }

    @Test func failedPlaybackNeverPublishesStaleNowPlayingItem() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = root.appendingPathComponent("Library")
        let model = LibraryModel(outputMode: .pcm, storageRoot: library)
        await model.importFiles([source])
        let track = try #require(model.tracks.first)
        model.select(track)
        #expect(model.nowPlaying.state != nil)
        model.audio.stop()
        try FileManager.default.removeItem(at: try #require(MusicLibraryStore(root: library).mediaURL(for: track)))
        model.select(track)
        #expect(!model.isPlaying)
        #expect(model.nowPlaying.state == nil)
        #expect(!model.nowPlaying.perform(.play))
    }

    @Test func mediaPlayerCallbacksAreSafeOnBackgroundQueues() async throws {
        let image = try #require(UIImage(systemName: "music.note"))
        let provider = NowPlayingController.artworkProvider(image)
        let width = await Task.detached { provider(CGSize(width: 64, height: 64)).size.width }.value
        #expect(width > 0)
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source])
        model.select(try #require(model.tracks.first))
        defer { model.audio.stop() }
        let controller = model.nowPlaying
        let result = await Task.detached { NowPlayingController.dispatch(.pause, to: controller).rawValue }.value
        #expect(result == MPRemoteCommandHandlerStatus.success.rawValue)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!model.isPlaying)
        #expect(model.nowPlaying.state?.isPlaying == false)
    }

    @Test func decodingFailureClearsSystemPlayerAndStopsAudio() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source])
        model.select(try #require(model.tracks.first))
        #expect(model.nowPlaying.state != nil)
        model.audio.onError?("測試解碼失敗")
        #expect(!model.isPlaying)
        #expect(model.audio.duration == 0)
        #expect(model.nowPlaying.state == nil)
        #expect(model.nowPlaying.information.isEmpty)
        #expect(model.importNotice == "測試解碼失敗")
    }

    @Test func waveformReadsTheRealFileAndPreservesSilence() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let samples = try await Task.detached { try WaveformSamples.read(source) }.value
        #expect(samples.count == 96)
        #expect(samples.allSatisfy { $0.isFinite && $0 == 0 })
        let corrupt = root.appendingPathComponent("broken-waveform.mp3")
        try Data("not audio".utf8).write(to: corrupt)
        #expect(throws: (any Error).self) { try WaveformSamples.read(corrupt) }
    }

    @Test func interFontsAreBundledAndRegistered() throws {
        for name in ["Inter-Regular", "Inter-Medium", "Inter-SemiBold", "Inter-Bold"] {
            #expect(try #require(UIFont(name: name, size: 17)).familyName == "Inter")
        }
    }

    @Test func designTextSizeStaysStableAndSystemModeStillScales() throws {
        func renderedSize(_ mode: AppTextSizeMode, systemSize: DynamicTypeSize) throws -> CGSize {
            let content = VStack {
                Text("Home").font(.inter(.caption2))
                Text("Library").font(.inter(.title, weight: .bold))
                Text("演出者 Artist").font(.inter(.body))
            }
            .fixedSize()
            .appTextSize(mode)
            .environment(\.dynamicTypeSize, systemSize)
            return try #require(ImageRenderer(content: content).uiImage).size
        }
        let standard = try renderedSize(.design, systemSize: .large)
        let enlargedDevice = try renderedSize(.design, systemSize: .xxxLarge)
        let accessibilityDevice = try renderedSize(.design, systemSize: .accessibility5)
        #expect(standard == enlargedDevice)
        #expect(standard == accessibilityDevice)
        let followingSystem = try renderedSize(.system, systemSize: .xxxLarge)
        #expect(followingSystem.height > standard.height)
        #expect(followingSystem.width > standard.width)
    }

    @Test func absentArtworkUsesFallbackWithoutInterruptingAudio() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importFiles([source])
        let track = try #require(model.tracks.first)
        model.select(track)
        defer { model.audio.stop() }
        let url = try #require(model.audioURL(for: track))
        let image = await AlbumArtworkCache.shared.image(for: url)
        #expect(image == nil)
        #expect(model.isPlaying)
        #expect(model.nowPlaying.state?.trackID == track.id)
    }

}


private final class CoreFixtureBundle: NSObject {}

@MainActor @Suite(.serialized)
struct XampCoreIntegrationTests {
    private func flac() throws -> URL {
        try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
    }

    @Test func sharedReaderExtractsUnicodeTagsReplayGainAndCover() throws {
        let url = try flac()
        let metadata = try CoreAudioMetadata.read(url)
        #expect(metadata.title == "測試の音樂")
        #expect(metadata.artist == "XAMP 測試")
        #expect(metadata.album == "PCM Core 驗證")
        #expect(metadata.sampleRate == 96000)
        #expect(abs(metadata.duration - 2) < 0.01)
        #expect(metadata.replayGainTrack == -3.25)
        let data = try #require(CoreAudioMetadata.artwork(url))
        #expect(UIImage(data: data) != nil)
    }

    @Test func decoderPreservesStereoSamplesAndSeekAndEnforcesChunkLimit() throws {
        let decoder = XAMPCoreDecoder()
        try decoder.load(url: flac(), sampleRate: 96000)
        let first = try decoder.read(frames: 1024)
        #expect(first.count == 1024 * 2 * MemoryLayout<Float>.size)
        let values = first.withUnsafeBytes { raw in
            stride(from: 0, to: raw.count, by: 4).map { raw.loadUnaligned(fromByteOffset: $0, as: Float.self) }
        }
        #expect(values.allSatisfy { $0.isFinite && abs($0) <= 1 })
        #expect((values.map(abs).max() ?? 0) > 0.08)
        for frame in 0..<1024 { #expect(abs(values[frame * 2] - values[frame * 2 + 1]) < 0.000001) }
        try decoder.seek(to: 0)
        #expect(try decoder.read(frames: 1024) == first)
        try decoder.seek(to: 1.9)
        var remaining = 0
        while true {
            let data = try decoder.read(frames: 8192)
            if data.isEmpty { break }
            remaining += data.count / 8
        }
        #expect(abs(remaining - 9600) < 2)
        #expect(throws: (any Error).self) { try decoder.read(frames: 8193) }
        #expect(throws: (any Error).self) { try decoder.seek(to: .nan) }
        #expect(throws: (any Error).self) { try decoder.load(url: flac(), sampleRate: .nan) }
    }

    @Test func flacImportUsesSharedMetadataAndNativePlaybackAndWaveform() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root)
        await model.importFiles([try flac()])
        let track = try #require(model.tracks.first)
        #expect(track.title == "測試の音樂")
        #expect(track.artist == "XAMP 測試")
        #expect(track.format == "FLAC")
        model.select(track)
        defer { model.audio.stop() }
        #expect(model.isPlaying)
        try await Task.sleep(for: .milliseconds(250))
        #expect(model.progress > 0)
        #expect(model.nowPlaying.perform(.pause))
        #expect(!model.isPlaying)
        #expect(model.nowPlaying.perform(.seek(1)))
        #expect(abs(model.progress - 1) < 0.01)
        #expect(model.nowPlaying.perform(.play))
        #expect(model.isPlaying)
        let waveformURL = try flac()
        let peaks = try await Task.detached { try WaveformSamples.read(waveformURL) }.value
        #expect(peaks.count == 96)
        #expect(peaks.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
        #expect(peaks.contains { $0 > 0.5 })
    }

    @Test func repeatedNativeLoadStopAndInvalidLoadLeaveNoStaleTransport() throws {
        let url = try flac()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        let player = XAMPCorePlayer()
        for _ in 0..<8 {
            try player.load(url: url, sampleRate: session.sampleRate)
            try player.play()
            player.pause()
            try player.seek(to: 1.5)
            #expect(abs(player.position - 1.5) < 0.001)
            player.stop()
            #expect(!player.isPlaying)
            #expect(player.duration == 0)
        }
        #expect(throws: (any Error).self) { try player.load(url: URL(fileURLWithPath: "/missing.flac"), sampleRate: session.sampleRate) }
        #expect(!player.isPlaying)
        #expect(player.duration == 0)
    }
}


@MainActor @Suite(.serialized)
struct DSD64IntegrationTests {
    private func flac() throws -> URL {
        try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
    }

    private func convert(chunk: UInt32) throws -> Data {
        let decoder = XAMPCoreDSDDecoder()
        try decoder.load(url: flac())
        #expect(abs(decoder.duration - 2) < 0.01)
        var result = Data()
        while true {
            let data = try decoder.read(frames: chunk)
            #expect(data.count <= Int(chunk) * 8)
            if data.isEmpty { break }
            result.append(data)
        }
        #expect(try decoder.read(frames: 1).isEmpty)
        return result
    }

    @Test func conversionProducesValidDoPAndIsIndependentOfCallerChunks() throws {
        let start = Date()
        let result = try convert(chunk: 8192)
        let elapsed = Date().timeIntervalSince(start)
        print("DSD64: converted 2s synthetic 96k FLAC in \(elapsed)s (\(2 / elapsed)x real-time, including create/flush)")
        #expect(result.count == 352_800 * 8)
        #expect(result == (try convert(chunk: 511)))
        var ones = 0
        for frame in 0..<(result.count / 8) {
            let offset = frame * 8
            let marker: UInt8 = frame.isMultiple(of: 2) ? 0x05 : 0xfa
            #expect(result[offset] == 0 && result[offset + 4] == 0)
            #expect(result[offset + 3] == marker && result[offset + 7] == marker)
            ones += result[offset + 1].nonzeroBitCount + result[offset + 2].nonzeroBitCount
        }
        // A zero-mean test tone should produce balanced DSD, not silence or
        // accidentally interpreted PCM/marker data in the payload bits.
        let density = Double(ones) / Double(result.count / 8 * 16)
        #expect(abs(density - 0.5) < 0.01)
    }

    @Test func converterSeekResetsStateAndFlushesFinalFrames() throws {
        let decoder = XAMPCoreDSDDecoder()
        try decoder.load(url: flac())
        let first = try decoder.read(frames: 3001)
        try decoder.seek(to: 0)
        #expect(try decoder.read(frames: 3001) == first)
        try decoder.seek(to: 1.95)
        let afterSeek = try decoder.read(frames: 127)
        #expect(afterSeek.count == 127 * 8)
        try decoder.seek(to: 1.95)
        #expect(try decoder.read(frames: 127) == afterSeek)
        var frames = 127
        while true {
            let data = try decoder.read(frames: 8192)
            if data.isEmpty { break }
            frames += data.count / 8
        }
        #expect(abs(frames - 8820) <= 4)
        #expect(throws: (any Error).self) { try decoder.read(frames: 0) }
        #expect(throws: (any Error).self) { try decoder.read(frames: 8193) }
        #expect(throws: (any Error).self) { try decoder.seek(to: .nan) }
        #expect(throws: (any Error).self) { try decoder.load(url: URL(fileURLWithPath: "/missing.flac")) }
        #expect(decoder.duration == 0)
    }

    @Test func outputPolicyRejectsUnconfirmedNonUSBWrongRateAndModifiedVolume() {
        func policy(_ confirmed: Bool = true, _ usb: Bool = true, _ channels: Int = 2,
                    _ rate: Double = 176_400, _ volume: Float = 1) -> String? {
            DoPRouteRequirements(confirmed: confirmed, isWired: usb, channels: channels, sampleRate: rate, volume: volume).failure
        }
        #expect(policy() == nil)
        #expect(policy(false) != nil)
        #expect(policy(true, false) != nil)
        #expect(policy(true, true, 1) != nil)
        #expect(policy(true, true, 2, 192_000) != nil)
        #expect(policy(true, true, 2, .nan) != nil)
        #expect(policy(true, true, 2, 176_400, 0.99) != nil)
        #expect(policy(true, true, 2, 176_400, .nan) != nil)
    }

    @Test func nativeDoPRefusesTheBuiltInRouteWithoutStartingAudio() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        // This test must never emit DoP to a built-in speaker or Bluetooth.
        guard session.currentRoute.outputs.allSatisfy({ ![.usbAudio, .headphones, .lineOut].contains($0.portType) }) else { return }
        let player = XAMPCorePlayer()
        #expect(throws: (any Error).self) { try player.loadDoP(url: flac()) }
        #expect(!player.isPlaying)
        #expect(player.duration == 0)
    }
    @Test func modulationPreservesDistinctLeftAndRightChannelPolarity() throws {
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let frames = 22_050
        var wav = Data()
        func text(_ value: String) { wav.append(contentsOf: value.utf8) }
        func u16(_ value: UInt16) { var v = value.littleEndian; withUnsafeBytes(of: &v) { wav.append(contentsOf: $0) } }
        func u32(_ value: UInt32) { var v = value.littleEndian; withUnsafeBytes(of: &v) { wav.append(contentsOf: $0) } }
        text("RIFF"); u32(UInt32(36 + frames * 4)); text("WAVEfmt "); u32(16)
        u16(1); u16(2); u32(44_100); u32(176_400); u16(4); u16(16)
        text("data"); u32(UInt32(frames * 4))
        for _ in 0..<frames { u16(8_192); u16(UInt16(bitPattern: -8_192)) }
        try wav.write(to: url)
        let converter = XAMPCoreDSDDecoder()
        try converter.load(url: url)
        var index = 0, left = 0, right = 0, measured = 0
        while true {
            let data = try converter.read(frames: 4093)
            if data.isEmpty { break }
            for frame in 0..<(data.count / 8) {
                if index > 52_920 { // Discard the first 0.3s of FIR warm-up.
                    let offset = frame * 8
                    left += data[offset + 1].nonzeroBitCount + data[offset + 2].nonzeroBitCount
                    right += data[offset + 5].nonzeroBitCount + data[offset + 6].nonzeroBitCount
                    measured += 16
                }
                index += 1
            }
        }
        #expect(index == 88_200)
        #expect(measured > 0)
        // Config gain 0.5 maps +/-0.25 PCM to +/-0.125 average DSD.
        #expect(abs(Double(left) / Double(measured) - 0.5625) < 0.005)
        #expect(abs(Double(right) / Double(measured) - 0.4375) < 0.005)
    }

    @Test func negotiateConnectedUSBDoPWithoutStartingOutput() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        let outputs = session.currentRoute.outputs
        print("DoP route diagnostic: \(outputs.map { "\($0.portType.rawValue):\($0.portName)" }.joined(separator: " | ")), rate=\(session.sampleRate), channels=\(session.outputNumberOfChannels), volume=\(session.outputVolume)")
        guard outputs.count == 1 && outputs.first.map({ [.usbAudio, .headphones, .lineOut].contains($0.portType) }) == true else { return }
        let previousRate = session.preferredSampleRate
        defer { try? session.setPreferredSampleRate(previousRate) }
        try session.setActive(false)
        try session.setPreferredSampleRate(176_400)
        try session.setActive(true)
        if session.outputNumberOfChannels != 2 { try session.setPreferredOutputNumberOfChannels(2) }
        print("DoP negotiated: rate=\(session.sampleRate), channels=\(session.outputNumberOfChannels), volume=\(session.outputVolume)")
        // Non-capable routes must reject before starting audio. Capable routes
        // must accept the integer client format; neither branch calls play().
        let player = XAMPCorePlayer()
        defer { player.stop() }
        if session.sampleRate == 176_400 && session.outputNumberOfChannels == 2 {
            try XAMPCore.validateDoPClientFormat()
            print("24-bit integer DoP client negotiated successfully; audio was NOT started.")
        }
        if session.sampleRate == 176_400 && session.outputNumberOfChannels == 2 && session.outputVolume == 1 {
            try player.loadDoP(url: flac())
            #expect(player.duration > 0)
            #expect(!player.isPlaying)
            print("DoP integer RemoteIO format accepted; output was NOT started.")
        } else {
            #expect(throws: (any Error).self) { try player.loadDoP(url: flac()) }
            #expect(!player.isPlaying)
            print("DoP correctly rejected this route/rate/volume; output was NOT started.")
        }
    }

}


// Explicitly opt-in: normal CI/device tests must never send DoP to an attached
// accessory. Enable XAMP_DOP_HARDWARE_TEST only after arranging hardware volume.
@MainActor @Suite(.serialized)
struct DSD64HardwareTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["XAMP_DOP_HARDWARE_TEST"] == "1"))
    func liveUSBPlaybackPauseSeekAndReplay() async throws {
        let url = try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
        let defaults = UserDefaults.standard
        let oldMode = defaults.object(forKey: AudioOutputMode.preferenceKey)
        let oldConfirmation = defaults.object(forKey: AudioOutputMode.confirmationKey)
        defaults.set(AudioOutputMode.dsd64DoP.rawValue, forKey: AudioOutputMode.preferenceKey)
        defaults.set(true, forKey: AudioOutputMode.confirmationKey)
        let audio = LocalAudioPlayer()
        defer {
            audio.stop()
            if let oldMode { defaults.set(oldMode, forKey: AudioOutputMode.preferenceKey) }
            else { defaults.removeObject(forKey: AudioOutputMode.preferenceKey) }
            if let oldConfirmation { defaults.set(oldConfirmation, forKey: AudioOutputMode.confirmationKey) }
            else { defaults.removeObject(forKey: AudioOutputMode.confirmationKey) }
        }
        var failure: String?
        audio.onError = { failure = $0 }
        try audio.load(url)
        #expect(audio.activeOutputMode == .dsd64DoP)
        #expect(audio.signalPath.contains("DSD64"))
        print("DSD64 LIVE START: synthetic tone, DoP 176400/24, \(audio.outputName)")
        // Hold a stream long enough to observe a DAC's lock indicator, while
        // exercising consumer/FIFO refill and deterministic decoder reset.
        for iteration in 0..<10 {
            audio.seek(0)
            try audio.play()
            try await Task.sleep(for: .seconds(1))
            try #require(failure == nil, "DoP failed: \(failure ?? "")")
            try #require(audio.isPlaying)
            #expect(audio.position > 0.5)
            print("DSD64 LIVE second \(iteration + 1): position=\(audio.position)")
        }
        audio.pause()
        #expect(!audio.isPlaying)
        let paused = audio.position
        try await Task.sleep(for: .milliseconds(150))
        #expect(abs(audio.position - paused) < 0.01)
        audio.seek(1.5)
        #expect(abs(audio.position - 1.5) < 0.01)
        try audio.play()
        try await Task.sleep(for: .seconds(1))
        #expect(failure == nil)
        #expect(!audio.isPlaying)
        #expect(abs(audio.position - 2) < 0.02)
        print("DSD64 LIVE END: transport checks finished; DAC lock/sound still requires human confirmation.")
    }
}


@MainActor @Suite(.serialized)
struct FirstLaunchIntroTests {
    private func preferences() -> UserDefaults {
        UserDefaults(suiteName: "XampIntroTests." + UUID().uuidString)!
    }

    @Test func bundledClipContainsOnlyFirstTenSeconds() throws {
        let url = try #require(Bundle.main.url(forResource: "xamp", withExtension: "mp3"))
        let player = try AVAudioPlayer(contentsOf: url)
        #expect(abs(player.duration - 10) < 0.05)
        let decoder = XAMPCoreDecoder()
        try decoder.load(url: url, sampleRate: 44100)
        #expect(abs(decoder.duration - 10) < 0.05)
        #expect(!(try decoder.read(frames: 1024)).isEmpty)
    }

    @Test func welcomePlaysOnceAndStopsAtDeadline() async throws {
        let defaults = preferences()
        let intro = FirstLaunchIntroPlayer(defaults: defaults, volume: 0, maximumDuration: .milliseconds(100))
        defer { intro.stop() }
        intro.playIfNeeded(enabled: false)
        #expect(!intro.isPlaying)
        #expect(!defaults.bool(forKey: FirstLaunchIntroPlayer.playedKey))
        intro.playIfNeeded()
        #expect(intro.isPlaying)
        #expect(defaults.bool(forKey: FirstLaunchIntroPlayer.playedKey))
        try await Task.sleep(for: .milliseconds(180))
        #expect(!intro.isPlaying)
        intro.playIfNeeded()
        #expect(!intro.isPlaying)
        let nextLaunch = FirstLaunchIntroPlayer(defaults: defaults, volume: 0)
        nextLaunch.playIfNeeded()
        #expect(!nextLaunch.isPlaying)
    }

    @Test func skipOrBackgroundStopDoesNotReplay() {
        let defaults = preferences()
        let intro = FirstLaunchIntroPlayer(defaults: defaults, volume: 0)
        intro.playIfNeeded()
        #expect(intro.isPlaying)
        intro.stop()
        #expect(!intro.isPlaying)
        intro.playIfNeeded()
        #expect(!intro.isPlaying)
    }

    @Test func selectingMusicStopsWelcomeImmediately() async throws {
        let defaults = preferences()
        let intro = FirstLaunchIntroPlayer(defaults: defaults, volume: 0)
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { intro.stop(); try? FileManager.default.removeItem(at: root) }
        let model = LibraryModel(outputMode: .pcm, storageRoot: root, intro: intro)
        defer { model.audio.stop() }
        let flac = try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
        await model.importFiles([flac])
        intro.playIfNeeded()
        #expect(intro.isPlaying)
        let track = try #require(model.tracks.first)
        model.select(track)
        #expect(!intro.isPlaying)
        #expect(model.isPlaying)
    }
}
