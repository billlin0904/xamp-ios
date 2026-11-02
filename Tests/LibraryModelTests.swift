import AVFoundation
import UIKit
import MediaPlayer
import Foundation
import Testing
import SwiftUI
import XampCore
import zlib
@testable import XampIOS

// AVAudioSession is process-wide. Keep audio integration suites and their
// MainActor DSP fixtures from interrupting/starving each other's transport tests.
@Suite(.serialized)
struct XampIOSTestSuite {

@MainActor
struct AlbumGroupingTests {
    @Test func artistAliasKeepsCollaboratorsAndPersistsInExistingLibrary() async throws {
        #expect(ArtistName.normalized("坂本 真綾") == "坂本真綾")
        #expect(ArtistName.normalized("冨田ラボ feat. 坂本　真綾") == "冨田ラボ feat. 坂本真綾")
        #expect(ArtistName.normalized("John Smith") == "John Smith")
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var old = track("alias", artist: "坂本 真綾", albumArtist: "坂本 真綾")
        old.albumMetadataVersion = 1
        try MusicLibraryStore(root: root).save(LibrarySnapshot(tracks: [old], playlists: [], favorites: [old.id]))
        let model = LibraryModel(outputMode: .pcm, storageRoot: root)
        await model.refreshAlbumMetadata()
        #expect(model.tracks[0].artist == "坂本真綾")
        #expect(model.tracks[0].albumArtist == "坂本真綾")
        #expect(LibraryModel(outputMode: .pcm, storageRoot: root).tracks == model.tracks)
    }
    private func track(_ id: String, artist: String = "Primary Artist", album: String = "Compilation", albumArtist: String? = nil,
                       number: Int? = nil, disc: Int? = nil, path: String? = nil, folder: String? = nil) -> Track {
        Track(id: id, title: id, artist: artist, album: album, duration: 1, format: "FLAC", artwork: .sand,
              isDemo: false, documentRelativePath: path, albumArtist: albumArtist, trackNumber: number,
              discNumber: disc, albumFolderID: folder)
    }
    @Test func guestArtistsStayInOne25TrackAlbumAndKeepTheirCredits() {
        let tracks = (1...25).map { i in track("t\(i)", artist: i < 22 ? "Primary Artist" : "Guest \(i)", albumArtist: "Primary Artist", number: i) }
        let albums = AlbumGrouping.albums(from: tracks)
        #expect(albums.count == 1)
        #expect(albums[0].tracks.count == 25)
        #expect(albums[0].artist == "Primary Artist")
        #expect(albums[0].tracks[24].artist == "Guest 25")
    }
    @Test func sameTitledAlbumsFromDifferentAlbumArtistsStaySeparate() {
        let albums = AlbumGrouping.albums(from: [track("a", albumArtist: "A"), track("b", albumArtist: "B")])
        #expect(albums.count == 2)
        #expect(Set(albums.map(\.id)).count == 2)
    }
    @Test func untaggedGuestsUseSourceFolderAndInheritUniqueAlbumArtist() {
        let albums = AlbumGrouping.albums(from: [track("a", albumArtist: "Primary Artist", folder: "same-folder"),
                                                track("b", artist: "Guest", folder: "same-folder")])
        #expect(albums.count == 1)
        #expect(albums[0].artist == "Primary Artist")
        let missingTags = AlbumGrouping.albums(from: [track("a", folder: "same-folder"), track("b", artist: "Guest", folder: "same-folder")])
        #expect(missingTags.count == 1)
    }
    @Test func unicodeAndArtistSpacingDoNotSplitAnAlbum() {
        let albums = AlbumGrouping.albums(from: [track("a", album: "Ｃａｆé", albumArtist: "坂本 真綾"),
                                                track("b", album: "Cafe\u{301}", albumArtist: "坂本真綾")])
        #expect(albums.count == 1)
    }
    @Test func discFoldersMergeAndSortByDiscThenTrack() {
        let albums = AlbumGrouping.albums(from: [track("d2t2", album: "Live Disc2", number: 2, path: "Artist/Live/CD2/b.flac"),
                                                track("d1t2", album: "Live Disc1", number: 2, path: "Artist/Live/CD1/b.flac"),
                                                track("d1t1", album: "Live Disc1", number: 1, path: "Artist/Live/CD1/a.flac")])
        #expect(albums.count == 1)
        #expect(albums[0].title == "Live")
        #expect(albums[0].tracks.map(\.id) == ["d1t1", "d1t2", "d2t2"])
    }
    @Test func untaggedDifferentFoldersAndDifferentArtistsAreNotMerged() {
        #expect(AlbumGrouping.albums(from: [track("a", folder: "one"), track("b", folder: "two")]).count == 2)
        #expect(AlbumGrouping.albums(from: [track("a", artist: "A"), track("b", artist: "B")]).count == 2)
    }
    private func fixture() throws -> URL {
        try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "album-grouping", withExtension: "flac", subdirectory: "Fixtures"))
    }
    @Test func sharedReaderAndImportPreserveAlbumArtistDiscAndTrack() async throws {
        let url = try fixture(), metadata = try CoreAudioMetadata.read(url)
        #expect(metadata.artist == "Guest Artist")
        #expect(metadata.albumArtist == "Primary Artist")
        #expect(metadata.trackNumber == 2)
        #expect(metadata.discNumber == 2)
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let report = await MusicLibraryStore(root: root).importFiles([url])
        let imported = try #require(report.tracks.first)
        #expect(imported.albumArtist == "Primary Artist")
        #expect(imported.albumMetadataVersion == 1)
    }
    @Test func existingLibraryBackfillsOnceWithoutReplacingIDsFavoritesOrFiles() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MusicLibraryStore(root: root)
        try FileManager.default.createDirectory(at: store.mediaDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: fixture(), to: store.mediaDirectory.appendingPathComponent("old.flac"))
        var old = track("old", artist: "Guest Artist")
        old.localFilename = "old.flac"
        try store.save(LibrarySnapshot(tracks: [old], playlists: [], favorites: ["old"]))
        let model = LibraryModel(outputMode: .pcm, storageRoot: root)
        await model.refreshAlbumMetadata()
        #expect(model.tracks[0].id == "old")
        #expect(model.tracks[0].artist == "Guest Artist")
        #expect(model.tracks[0].albumArtist == "Primary Artist")
        #expect(model.tracks[0].discNumber == 2)
        #expect(model.favorites == ["old"])
        let restored = LibraryModel(outputMode: .pcm, storageRoot: root)
        #expect(restored.tracks == model.tracks)
        #expect(restored.albums.first?.artist == "Primary Artist")
        #expect(FileManager.default.fileExists(atPath: store.mediaDirectory.appendingPathComponent("old.flac").path))
    }
}

struct TraditionalChineseLyricsTests {
    @Test func documentsMusicRejectsTraversalAndEscapingSymlinks() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MusicLibraryStore(root: root)
        try FileManager.default.createDirectory(at: store.documentsDirectory, withIntermediateDirectories: true)
        var track = Track(id: "shared", title: "Test", artist: "Test", album: "Test", duration: 1,
                          format: "FLAC", artwork: .sand, isDemo: false, documentRelativePath: "坂本真綾/專輯/song.flac")
        #expect(store.mediaURL(for: track)?.path == store.documentsDirectory.appendingPathComponent("坂本真綾/專輯/song.flac").path)
        for invalid in ["../escape.flac", "/etc/passwd", "a/../song.flac", "a//b.flac", "a\\b.flac", ""] {
            track.documentRelativePath = invalid
            #expect(store.mediaURL(for: track) == nil)
        }
        try FileManager.default.createSymbolicLink(at: store.documentsDirectory.appendingPathComponent("outside"), withDestinationURL: root)
        track.documentRelativePath = "outside/escape.flac"
        #expect(store.mediaURL(for: track) == nil)
    }

    @Test func rollbackKeepsDocumentsOriginalsAndOldIndexesStillDecode() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MusicLibraryStore(root: root)
        try FileManager.default.createDirectory(at: store.documentsDirectory, withIntermediateDirectories: true)
        let url = store.documentsDirectory.appendingPathComponent("song.flac")
        try Data([1, 2, 3]).write(to: url)
        let track = Track(id: "shared", title: "Test", artist: "Test", album: "Test", duration: 1,
                          format: "FLAC", artwork: .sand, isDemo: false, documentRelativePath: "song.flac")
        store.discard([track])
        #expect(FileManager.default.fileExists(atPath: url.path))
        let old = Data(#"{"id":"old","title":"t","artist":"a","album":"b","format":"FLAC","artwork":5,"isDemo":false,"localFilename":"old.flac"}"#.utf8)
        #expect(try JSONDecoder().decode(Track.self, from: old).documentRelativePath == nil)
    }

    @Test func bundledOpenCCConvertsTaiwanTraditionalChinese() async throws {
        let source = try LyricsParser.parse("[00:01.00]云后的音乐，头发随风飞。")
        let result = try await TraditionalChineseLyrics.shared.convert(source)
        #expect(result.lines[0].text == "雲後的音樂，頭髮隨風飛。")
        #expect(result.lines[0].id == source.lines[0].id)
        #expect(result.lines[0].start == 1)
        #expect(source.lines[0].text == "云后的音乐，头发随风飞。")
    }

    @Test func phraseContextSpansKaraokeWordBoundaries() async throws {
        let text = "[00:01]<00:01>皇<00:02>后<00:03>在这里<00:04>听见了音乐 👨‍👩‍👧‍👦"
        let source = try LyricsParser.parse(text)
        let result = try await TraditionalChineseLyrics.shared.convert(source)
        #expect(result.lines[0].text == "皇后在這裡聽見了音樂 👨‍👩‍👧‍👦")
        #expect(result.lines[0].words.map(\.start) == source.lines[0].words.map(\.start))
        #expect(result.lines[0].words.map(\.text).joined() == result.lines[0].text)
        #expect(result.lines[0].words[1].text == "后")
        #expect(result.hasWordTiming)
    }

    @Test func bilingualLyricsKeepJapaneseOriginalAndSourceAttribution() async throws {
        var source = try LyricsParser.parse("[00:01]君の声が聞こえる\n[00:01]听见你的声音\n[00:02]Music comes alive")
        source.origin = LyricsOrigin(provider: "Test", title: "Test", artist: "Test", pageURL: nil)
        let result = try await TraditionalChineseLyrics.shared.convert(source)
        #expect(result.lines.map(\.text) == ["君の声が聞こえる", "聽見你的聲音", "Music comes alive"])
        #expect(result.origin == source.origin)
        #expect(result.lines.map(\.start) == source.lines.map(\.start))
        #expect(result == (try await TraditionalChineseLyrics.shared.convert(result)))
    }

    @Test func malformedWordFragmentsKeepWholeConvertedLineWithoutInventingTiming() async throws {
        let source = LyricsDocument(lines: [LyricLine(id: 0, start: 2, text: "听见音乐", words: [LyricWord(start: 2, text: "听见")])])
        let result = try await TraditionalChineseLyrics.shared.convert(source)
        #expect(result.lines[0].text == "聽見音樂")
        #expect(result.lines[0].start == 2)
        #expect(result.lines[0].words.isEmpty)
    }
}

@MainActor
struct LibraryModelTests {
    @Test func searchMatchesChineseTitleAndCaseInsensitiveArtist() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        #expect(model.results(for: " 潮汐 ").map(\.id) == ["ocean-1"])
        #expect(model.results(for: "blue hour").map(\.id) == ["ocean-1"])
        #expect(model.results(for: "ＨＯＵＲ 潮汐").map(\.id) == ["ocean-1"])
        #expect(model.results(for: "blue", scope: .title).isEmpty)
        #expect(model.results(for: "blue", scope: .artist).map(\.id) == ["ocean-1"])
        #expect(model.results(for: "水的形狀", scope: .album).map(\.id) == ["ocean-1"])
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

    @Test func waveformDistinguishesEnergyWhenBothSectionsHaveTheSamePeak() async throws {
        let (root, source) = try fixture(seconds: 4)
        defer { try? FileManager.default.removeItem(at: root) }
        var wav = try Data(contentsOf: source).prefix(44)
        var pcm = [Int16]()
        pcm.reserveCapacity(4 * 44100)
        for frame in 0..<(4 * 44100) {
            let sparse = frame < 2 * 44100 && frame % 882 >= 176
            let sample = sparse ? 0 : Int16(22000 * sin(2 * Double.pi * 440 * Double(frame) / 44100))
            pcm.append(sample.littleEndian)
        }
        pcm.withUnsafeBytes { wav.append(contentsOf: $0) }
        try wav.write(to: source)
        let samples = try await Task.detached { try WaveformSamples.read(source) }.value
        let sparseEnergy = samples[4..<44].reduce(0, +) / 40
        let fullEnergy = samples[52..<92].reduce(0, +) / 40
        #expect(sparseEnergy < fullEnergy * 0.75)
        #expect(fullEnergy > 0.9)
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


    @Test func folderScanPairsOnlySameDirectoryLyricsAndSkipsLinksAndHiddenFiles() async throws {
        let (root, source) = try fixture("Song.WAV")
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appendingPathComponent("Disc 2")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let second = nested.appendingPathComponent("Song.wav")
        try FileManager.default.copyItem(at: source, to: second)
        try "[00:00.00]Original lyric".write(to: root.appendingPathComponent("song.LRC"), atomically: true, encoding: .utf8)
        try Data().write(to: root.appendingPathComponent(".hidden.mp3"))
        try Data().write(to: root.appendingPathComponent("readme.txt"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("linked.wav"), withDestinationURL: source)
        let result = try await LocalMusicScanner.scan(root)
        #expect(result.files.count == 2)
        #expect(result.files.first(where: { $0.url == source })?.lyricsURL?.lastPathComponent == "song.LRC")
        #expect(result.files.first(where: { $0.url == second })?.lyricsURL == nil)
        #expect(result.files.contains { $0.relativePath == "Disc 2/Song.wav" })
    }

    @Test func folderImportDeduplicatesOldLibraryAndPreservesLyricsAfterSourceRemoval() async throws {
        let (root, source) = try fixture("Song.wav")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("Import")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let duplicate = folder.appendingPathComponent("Duplicate.wav")
        try FileManager.default.copyItem(at: source, to: duplicate)
        let unique = folder.appendingPathComponent("New.wav")
        var samples = try Data(contentsOf: source)
        samples[44] = 1
        try samples.write(to: unique)
        let lrc = folder.appendingPathComponent("New.lrc")
        try "[00:00.00]<00:00.00>Sing <00:00.50>along\n[00:01.00]Next line".write(to: lrc, atomically: true, encoding: .utf8)
        let libraryRoot = root.appendingPathComponent("Library")
        let model = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        await model.importFiles([source])
        let originalID = try #require(model.tracks.first?.id)
        model.toggleFavorite(try #require(model.tracks.first))
        // Simulate a 0.5.1 index without fingerprint fields.
        let store = MusicLibraryStore(root: libraryRoot)
        var old = try #require(try store.load())
        old.tracks[0].contentFingerprint = nil
        try store.save(old)
        let restored = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        let scan = try await LocalMusicScanner.scan(folder)
        await restored.importScannedFiles(scan.files, from: folder)
        #expect(restored.tracks.count == 2)
        #expect(restored.favorites.contains(originalID))
        #expect(restored.tracks.first?.contentFingerprint != nil)
        #expect(restored.importNotice?.contains("略過 1 首") == true)
        let imported = try #require(restored.tracks.first(where: { $0.originalFilename == "New.wav" }))
        try FileManager.default.removeItem(at: folder)
        let lyrics = try #require(try await restored.loadLyrics(for: imported))
        #expect(lyrics.hasWordTiming)
        #expect(lyrics.activeLine(at: 0.7) == 0)
        #expect(lyrics.activeLine(at: 1.5) == 1)
        let reload = LibraryModel(outputMode: .pcm, storageRoot: libraryRoot)
        #expect(try await reload.loadLyrics(for: imported) == lyrics)
        #expect(reload.results(for: "new.wav", scope: .filename).map(\.id) == [imported.id])
    }

    @Test func identicalFolderCopiesPreferTheOneWithLyrics() async throws {
        let (root, source) = try fixture("A.wav")
        defer { try? FileManager.default.removeItem(at: root) }
        let copy = root.appendingPathComponent("Z.wav")
        try FileManager.default.copyItem(at: source, to: copy)
        let lrc = root.appendingPathComponent("Z.lrc")
        try "[00:00.00]Keep the paired lyrics".write(to: lrc, atomically: true, encoding: .utf8)
        let model = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("Library"))
        await model.importScannedFiles([
            DiscoveredMusic(url: source, relativePath: "A.wav", lyricsURL: nil),
            DiscoveredMusic(url: copy, relativePath: "Z.wav", lyricsURL: lrc)
        ], from: root)
        #expect(model.tracks.count == 1)
        let track = try #require(model.tracks.first)
        #expect(track.originalFilename == "Z.wav")
        #expect(try await model.loadLyrics(for: track)?.lines.first?.text == "Keep the paired lyrics")
    }

    @Test func invalidReplacementKeepsSavedLyricsAndIndexFailureRemovesSidecarCopy() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MusicLibraryStore(root: root.appendingPathComponent("Library"))
        let report = await store.importFiles([source])
        let track = try #require(report.tracks.first)
        let lyricsURL = root.appendingPathComponent("local.lrc")
        try "[00:01.00]Keep this lyric".write(to: lyricsURL, atomically: true, encoding: .utf8)
        let original = try await store.importLyrics(lyricsURL, for: track)
        try "[ar:Metadata only]".write(to: lyricsURL, atomically: true, encoding: .utf8)
        await #expect(throws: LyricsError.self) { try await store.importLyrics(lyricsURL, for: track) }
        #expect(try await store.lyrics(for: track) == original)
        try "[00:01.00]New lyric".write(to: lyricsURL, atomically: true, encoding: .utf8)
        let failingRoot = root.appendingPathComponent("ReadOnlyLibrary")
        let model = LibraryModel(outputMode: .pcm, storageRoot: failingRoot)
        try FileManager.default.createDirectory(at: failingRoot.appendingPathComponent("library.json"), withIntermediateDirectories: true)
        await model.importFiles([source, lyricsURL])
        #expect(model.tracks.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: failingRoot.appendingPathComponent("Lyrics").path).isEmpty)
    }

    @Test func lockArtworkLoadsWithoutAnyArtworkViewAndCannotLeakAcrossTracks() async throws {
        let (root, silent) = try fixture("No cover.wav")
        defer { try? FileManager.default.removeItem(at: root) }
        let flac = try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
        let library = root.appendingPathComponent("Library")
        let model = LibraryModel(outputMode: .pcm, storageRoot: library)
        await model.importFiles([flac, silent])
        let track = try #require(model.tracks.first(where: { $0.format == "FLAC" }))
        let noCover = try #require(model.tracks.first(where: { $0.format == "WAV" }))
        model.select(track)
        model.audio.pause()
        defer { model.audio.stop() }
        // Do not construct TrackArtwork or request a thumbnail here: playback must initiate the read.
        var actual: UIImage?
        for _ in 0..<100 {
            if let url = model.audioURL(for: track), let cached = AlbumArtworkCache.shared.cachedImage(for: url),
               let artwork = model.nowPlaying.information[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork,
               let image = artwork.image(at: CGSize(width: 300, height: 300)), image.pngData() == cached.pngData() {
                actual = image; break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(actual != nil)
        #expect(model.nowPlaying.state?.trackID == track.id)
        model.select(track)
        model.select(noCover)
        model.audio.pause()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.nowPlaying.state?.trackID == noCover.id)
        let artwork = try #require(model.nowPlaying.information[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        #expect(artwork.image(at: CGSize(width: 300, height: 300))?.pngData() != actual?.pngData())
        model.audio.stop()
        #expect(model.nowPlaying.information.isEmpty)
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

@MainActor
struct DSD128DirectTests {
    private func fixture() throws -> URL {
        try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
    }
    private func convert(_ url: URL, chunk: UInt32 = 8192) throws -> Data {
        let decoder = XAMPCoreDSDDecoder()
        try decoder.loadDSD128(url: url)
        #expect(!decoder.usesPCMResampling)
        #expect(decoder.sourceSampleRate == decoder.pcmSampleRate)
        var data = Data()
        while true {
            let part = try decoder.read(frames: chunk)
            if part.isEmpty { return data }
            data.append(part)
        }
    }
    @Test func native96kStays96kAndProduces6144MHzWithValid384kDoP() throws {
        let url = try fixture(), decoder = XAMPCoreDSDDecoder()
        try decoder.loadDSD128(url: url)
        #expect(decoder.sourceSampleRate == 96000)
        #expect(decoder.pcmSampleRate == 96000)
        #expect(decoder.dsdSampleRate == 6144000)
        #expect(decoder.carrierSampleRate == 384000)
        #expect(!decoder.usesPCMResampling)
        let start = Date(), data = try convert(url)
        print("DSD128 direct 96k: \(Date().timeIntervalSince(start))s / 2s source")
        #expect(data.count == 768000 * 8)
        #expect(data == (try convert(url, chunk: 511)))
        #expect(stride(from: 0, to: data.count, by: 8).allSatisfy { i in
            let marker: UInt8 = (i / 8).isMultiple(of: 2) ? 0x05 : 0xfa
            return data[i] == 0 && data[i + 4] == 0 && data[i + 3] == marker && data[i + 7] == marker
        })
        let format = try DoPFormat.inspect(url, mode: .dsd128DirectDoP)
        #expect(format == (try DoPFormat.plan(sourceRate: 96000, mode: .dsd128DirectDoP)))
        #expect(format.carrierRate == 384000 && !format.usesPCMResampling)
    }
    @Test func sourceClockFamilyControlsRatesAndUnsupportedSourcesAreRejected() throws {
        for rate in [44100.0, 88200, 176400, 352800] {
            let format = try DoPFormat.plan(sourceRate: rate, mode: .dsd128DirectDoP)
            #expect(format.pcmRate == rate && format.dsdRate == 5644800 && format.carrierRate == 352800)
        }
        for rate in [48000.0, 96000, 192000, 384000] {
            let format = try DoPFormat.plan(sourceRate: rate, mode: .dsd128DirectDoP)
            #expect(format.pcmRate == rate && format.dsdRate == 6144000 && format.carrierRate == 384000)
        }
        for rate in [0.0, 32000, 96000.5, 132300, .nan, .infinity] {
            #expect(throws: (any Error).self) { try DoPFormat.plan(sourceRate: rate, mode: .dsd128DirectDoP) }
        }
        let url = try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "album-grouping", withExtension: "flac", subdirectory: "Fixtures"))
        #expect(try convert(url).count == 35280 * 8)
    }
    @Test func seekUsesSourceAndCarrierRatesAndFailureClearsOldFormat() throws {
        let decoder = XAMPCoreDSDDecoder()
        try decoder.loadDSD128(url: fixture())
        let initial = try decoder.read(frames: 3001)
        try decoder.seek(to: 0)
        #expect(try decoder.read(frames: 3001) == initial)
        try decoder.seek(to: 1.95)
        let part = try decoder.read(frames: 511)
        try decoder.seek(to: 1.95)
        #expect(try decoder.read(frames: 511) == part)
        var remaining = part.count / 8
        while true {
            let tail = try decoder.read(frames: 8192)
            if tail.isEmpty { break }
            remaining += tail.count / 8
        }
        #expect(abs(remaining - 19200) <= 4)
        #expect(throws: (any Error).self) { try decoder.loadDSD128(url: URL(fileURLWithPath: "/missing.flac")) }
        #expect(decoder.duration == 0 && decoder.carrierSampleRate == 0)
    }
    @Test func directPathBypassesResamplingPreferencesAndRejectsWrongCarrier() throws {
        let settings = ResamplingSettings(engine: .libsamplerate, pcmRate: 44100)
        #expect(settings.targetRate(sourceRate: 96000, mode: .dsd128DirectDoP) == 96000)
        let path = settings.path(source: 96000, output: 384000, mode: .dsd128DirectDoP)
        #expect(path.contains("6.144 MHz") && path.contains("384 kHz") && path.contains("不做 PCM 重採樣"))
        #expect(!path.contains("libsamplerate") && !path.contains("44.1"))
        for rate in [176400.0, 352800, 192000] {
            #expect(DoPRouteRequirements(confirmed: true, isWired: true, channels: 2, sampleRate: rate, volume: 1,
                                        requiredSampleRate: 384000, modeLabel: "DSD128").failure != nil)
        }
        #expect(DoPRouteRequirements(confirmed: true, isWired: true, channels: 2, sampleRate: 384000, volume: 1,
                                    requiredSampleRate: 384000, modeLabel: "DSD128").failure == nil)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback); try session.setActive(true)
        guard session.currentRoute.outputs.allSatisfy({ ![.usbAudio, .headphones, .lineOut].contains($0.portType) }) else { return }
        let player = XAMPCorePlayer()
        #expect(throws: (any Error).self) { try player.loadDSD128(url: fixture()) }
        #expect(!player.isPlaying && player.duration == 0)
    }
    @Test func thirtyKHzContentSurvivesWithoutA44kPCMPrestage() throws {
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let count = 28800
        var wav = Data()
        func ascii(_ text: String) { wav.append(contentsOf: text.utf8) }
        func u16(_ value: UInt16) { var x = value.littleEndian; withUnsafeBytes(of: &x) { wav.append(contentsOf: $0) } }
        func u32(_ value: UInt32) { var x = value.littleEndian; withUnsafeBytes(of: &x) { wav.append(contentsOf: $0) } }
        ascii("RIFF"); u32(UInt32(36 + count * 4)); ascii("WAVEfmt "); u32(16)
        u16(1); u16(2); u32(96000); u32(384000); u16(4); u16(16)
        ascii("data"); u32(UInt32(count * 4))
        for i in 0..<count {
            let sample = UInt16(bitPattern: Int16(8192 * sin(2 * .pi * 30000 * Double(i) / 96000)))
            u16(sample); u16(sample)
        }
        try wav.write(to: url)
        let data = try convert(url)
        try #require(data.count / 8 >= 76800)
        let phase = 2 * Double.pi * 30000 / 6144000
        let cosine = cos(phase), sine = sin(phase)
        var re = 1.0, im = 0.0, sumRe = 0.0, sumIm = 0.0, measured = 0
        // Inspect the real DSD payload after FIR warm-up, never start output.
        for frame in 38400..<76800 {
            for byte in [data[frame * 8 + 2], data[frame * 8 + 1]] {
                for bit in (0..<8).reversed() {
                    let value = (byte >> bit) & 1 == 1 ? 1.0 : -1.0
                    sumRe += value * re; sumIm += value * im
                    let next = re * cosine - im * sine
                    im = re * sine + im * cosine; re = next; measured += 1
                }
            }
        }
        let amplitude = 2 * hypot(sumRe, sumIm) / Double(measured)
        print("Direct DSD128 retained 30kHz amplitude: \(amplitude)")
        #expect(amplitude > 0.04)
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


struct LyricsParserTests {
    @Test func fractionsOffsetsRepeatedLinesAndBackwardSeek() throws {
        let lyrics = try LyricsParser.parse("[ar:Original]\n[00:01.5][00:03.50]Repeat\n[00:02.125]Middle\n[offset:-250]")
        #expect(lyrics.lines.map(\.start) == [1.75, 2.375, 3.75])
        #expect(lyrics.lines.map(\.text) == ["Repeat", "Middle", "Repeat"])
        #expect(lyrics.activeLine(at: 0) == nil)
        #expect(lyrics.activeLine(at: 3.75) == 2)
        #expect(lyrics.activeLine(at: 1.8) == 0)
        #expect(lyrics.activeLine(at: .nan) == nil)
    }

    @Test func enhancedWordsRetainSpacesAndRepeatRelativeTiming() throws {
        let lyrics = try LyricsParser.parse("[00:10.00][00:20.00]<00:10.00>Sing <00:10.50>with <00:11.00>me\n[offset:100]")
        #expect(lyrics.hasWordTiming)
        #expect(lyrics.lines[0].text == "Sing with me")
        #expect(lyrics.lines[0].words.map(\.start) == [9.9, 10.4, 10.9])
        #expect(lyrics.lines[1].words.map(\.start) == [19.9, 20.4, 20.9])
        #expect(lyrics.lines[0].words.map(\.text) == ["Sing ", "with ", "me"])
    }

    @Test func translationsKeepStableOrderAndInstrumentalGapsRemain() throws {
        let lyrics = try LyricsParser.parse("[00:01.00]Original\n[00:01.00]翻譯\n[00:02.00]\n[00:03.00]Next")
        #expect(lyrics.lines.map(\.text) == ["Original", "翻譯", "", "Next"])
        #expect(lyrics.activeLine(at: 1.5) == 1)
        #expect(lyrics.activeLine(at: 2.5) == 2)
    }

    @Test func plainUnicodeLyricsAndUTF16AreSupportedWithoutInventedTiming() throws {
        let text = "第一句\n君と歩く\nThird line"
        let utf16 = try #require(text.data(using: .utf16))
        let lyrics = try LyricsParser.parse(LyricsParser.decode(utf16))
        #expect(!lyrics.isSynced)
        #expect(!lyrics.hasWordTiming)
        #expect(lyrics.lines.count == 3)
        #expect(lyrics.activeLine(at: 100) == nil)
        #expect(throws: LyricsError.self) { try LyricsParser.parse("[ar:metadata]\n[00:90.00]invalid") }
        #expect(throws: LyricsError.self) { try LyricsParser.decode(Data(repeating: 65, count: LyricsParser.maximumBytes + 1)) }
    }

    @Test func oldTrackJSONRemainsCompatible() throws {
        let oldJSON = #"{"id":"old","title":"Café","artist":"Björk","album":"ＡＬＢＵＭ","duration":2,"format":"FLAC","artwork":0,"isDemo":false,"localFilename":"old.flac"}"#
        let track = try JSONDecoder().decode(Track.self, from: Data(oldJSON.utf8))
        #expect(track.originalFilename == nil)
        #expect(track.contentFingerprint == nil)
    }
}

@MainActor
struct PlayerArtworkTests {
    @Test func nativeSwitchThumbAndProminentButtonTextRemainVisibleInBothThemes() throws {
        func rgb(_ color: UIColor) -> ArtworkRGB {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            return ArtworkRGB(red: Double(red), green: Double(green), blue: Double(blue))
        }
        func asset(_ name: String, _ traits: UITraitCollection) throws -> ArtworkRGB {
            let color = try #require(UIColor(named: name, in: .main, compatibleWith: traits))
            return rgb(color.resolvedColor(with: traits))
        }
        func contrast(_ first: ArtworkRGB, _ second: ArtworkRGB) -> Double {
            (max(first.luminance, second.luminance) + 0.05) / (min(first.luminance, second.luminance) + 0.05)
        }
        for style: UIUserInterfaceStyle in [.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let track = try asset("SwitchTrack", traits)
            let surface = rgb(UIColor.secondarySystemGroupedBackground.resolvedColor(with: traits))
            #expect(contrast(track, ArtworkRGB(red: 1, green: 1, blue: 1)) >= 3)
            #expect(contrast(track, surface) >= 3)
            #expect(try contrast(asset("AccentColor", traits), asset("OnAccent", traits)) >= 4.5)
        }
    }

    @Test func paletteExtractsTheActualDominantColorAndBoundsThemeBrightness() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            UIColor.orange.setFill(); context.fill(CGRect(x: 32, y: 0, width: 8, height: 40))
        }
        let cgImage = try #require(image.cgImage)
        let palette = try #require(ArtworkPalette.extract(from: cgImage))
        #expect(palette.primary.blue > 0.9)
        #expect(palette.primary.red < 0.1)
        #expect(palette.secondary.red > 0.8)
        for rgb in [palette.primary, palette.secondary, ArtworkRGB(red: 0, green: 0, blue: 0), ArtworkRGB(red: 1, green: 1, blue: 1)] {
            #expect(abs(rgb.toned(to: 0.075).luminance - 0.075) < 0.000_1)
            #expect(abs(rgb.toned(to: 0.86).luminance - 0.86) < 0.000_1)
        }
    }

    @Test func nowPlayingArtworkIsClearedAndNeverReusesAnotherTracksImage() throws {
        func image(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { context in color.setFill(); context.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }
        }
        func state(_ id: String) -> NowPlayingState {
            NowPlayingState(trackID: id, title: id, artist: "Artist", album: "Album", duration: 10, position: 0, isPlaying: false, queueIndex: 0, queueCount: 2)
        }
        let controller = NowPlayingController()
        let red = image(.red), blue = image(.blue)
        controller.update(state("A"), artworkStyle: .forest, artworkImage: red)
        let first = try #require(controller.information[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        #expect(first.image(at: CGSize(width: 10, height: 10))?.pngData() == red.pngData())
        controller.update(state("B"), artworkStyle: .forest)
        let second = try #require(controller.information[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        #expect(second.image(at: CGSize(width: 10, height: 10))?.pngData() != red.pngData())
        controller.update(nil)
        #expect(controller.information.isEmpty)
        controller.update(state("A"), artworkStyle: .forest, artworkImage: blue)
        let last = try #require(controller.information[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        #expect(last.image(at: CGSize(width: 10, height: 10))?.pngData() == blue.pngData())
    }
}

private struct FixtureLyricsTransport: LyricsHTTPTransport {
    let payload: Data
    func data(for request: URLRequest) async throws -> Data { payload }
}

struct OnlineLyricsTests {
    @Test func searchesEncodeReservedCharactersAndOnlyUseHTTPSProviders() throws {
        let service = OnlineLyricsService()
        let request = try service.request("https://music.163.com/api/search/get", ["s": "Ａ歌 & 雨? / Artist + B"])
        let url = try #require(request.url)
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "Ａ歌 & 雨? / Artist + B")
        #expect(request.value(forHTTPHeaderField: "User-Agent")?.contains("XAMP2/") == true)
        #expect(throws: OnlineLyricsError.self) { try service.request("http://music.163.com/api/search/get", [:]) }
        #expect(throws: OnlineLyricsError.self) { try service.request("https://untrusted.example/api", [:]) }
    }

    @Test func candidatesUse64BitIDsAndRealDurationsAndRankClosestVersion() async throws {
        let json = #"{"code":200,"result":{"songs":[{"id":3000000001,"name":"Original","duration":220000,"artists":[{"name":"A"},{"name":"B"}],"album":{"name":"Studio"}},{"id":3000000002,"name":"Radio","duration":185000},{"id":3000000002,"name":"Duplicate"},{"id":"../escape","name":"Invalid"}]}}"#
        let service = OnlineLyricsService(transport: FixtureLyricsTransport(payload: Data(json.utf8)))
        let values = try await service.search(title: "Original", artist: "A", duration: 185, provider: .netease)
        #expect(values.map(\.remoteID) == ["3000000002", "3000000001"])
        #expect(values.last?.artist == "A / B")
        #expect(values.last?.duration == 220)
        #expect(values.last?.pageURL?.absoluteString == "https://music.163.com/song?id=3000000001")
    }

    @Test func neteaseTranslationsRetainOffsetsAndOriginalThenTranslationOrder() throws {
        let payload = #"{"code":200,"lrc":{"lyric":"[offset:100]\n[00:01.00]Original\n[00:02.00]Next"},"tlyric":{"lyric":"[offset:100]\n[00:01.00]翻譯\n[00:02.00]Next"}}"#
        let document = try OnlineLyricsService.parseLyrics(Data(payload.utf8), provider: .netease)
        #expect(document.lines.map(\.text) == ["Original", "翻譯", "Next"])
        #expect(document.lines.map(\.start) == [0.9, 0.9, 1.9])
        #expect(document.lines.map(\.id) == [0, 1, 2])
        #expect(document.activeLine(at: 1) == 1)
    }

    @Test func providerErrorsAndInstrumentalsDoNotBecomeFakeLyrics() throws {
        #expect(throws: OnlineLyricsError.self) { try OnlineLyricsService.parseSearch(Data(#"{"code":301}"#.utf8), provider: .netease) }
        #expect(throws: OnlineLyricsError.self) { try OnlineLyricsService.parseLyrics(Data(#"{"code":200,"nolyric":true}"#.utf8), provider: .netease) }
        #expect(throws: OnlineLyricsError.self) { try OnlineLyricsService.parseLyrics(Data(#"{"instrumental":true,"plainLyrics":"Instrumental"}"#.utf8), provider: .lrclib) }
        #expect(throws: OnlineLyricsError.self) { try OnlineLyricsService.parseLyrics(Data("<html>Blocked</html>".utf8), provider: .netease) }
        #expect(throws: OnlineLyricsError.self) { try OnlineLyricsService.parseSearch(Data(repeating: 65, count: LyricsParser.maximumBytes + 1), provider: .lrclib) }
        let plain = try OnlineLyricsService.parseLyrics(Data(#"{"instrumental":false,"syncedLyrics":null,"plainLyrics":"Original test text"}"#.utf8), provider: .lrclib)
        #expect(!plain.isSynced)
    }

    @Test func kugouContainerAndRelativeWordTimesMatchDesktopFormat() throws {
        let text = "[offset:100]\n[1000,3000]<0,800,0>原創<800,900,0>測試\n[5000,1000]<0,1000,0>結束"
        let raw = [UInt8](text.utf8)
        var compressed = [UInt8](repeating: 0, count: Int(compressBound(uLong(raw.count))))
        var size = uLongf(compressed.count)
        #expect(compress(&compressed, &size, raw, uLong(raw.count)) == Z_OK)
        let key: [UInt8] = [0x40, 0x47, 0x61, 0x77, 0x5E, 0x32, 0x74, 0x47, 0x51, 0x36, 0x31, 0x2D, 0xCE, 0xD2, 0x6E, 0x69]
        var bytes = Data([0x6B, 0x72, 0x63, 0x31])
        bytes.append(contentsOf: compressed.prefix(Int(size)).enumerated().map { $0.element ^ key[$0.offset % 16] })
        let document = try KugouLyricsParser.decode(bytes)
        #expect(document.hasWordTiming)
        #expect(document.lines[0].text == "原創測試")
        #expect(document.lines[0].start == 0.9)
        #expect(document.lines[0].words.count == 2)
        #expect(abs(document.lines[0].words[0].start - 0.9) < 0.000_001)
        #expect(abs(document.lines[0].words[1].start - 1.7) < 0.000_001)
        #expect(throws: OnlineLyricsError.self) { try KugouLyricsParser.decode(Data("bad container".utf8)) }
        bytes[4] ^= 0xFF
        #expect(throws: OnlineLyricsError.self) { try KugouLyricsParser.decode(bytes) }
    }

    @Test func kugouTranslationRowsPreserveEachOriginalTimestamp() throws {
        let payload = #"{"content":[{"type":1,"lyricContent":[["translation one"],["translation two"]]}]}"#
        let encoded = Data(payload.utf8).base64EncodedString()
        let document = try KugouLyricsParser.parse("[language:\(encoded)]\n[1000,1000]<0,1000,0>one\n[3000,1000]<0,1000,0>two")
        #expect(document.lines.map(\.text) == ["one", "translation one", "two", "translation two"])
        #expect(document.lines.map(\.start) == [1, 1, 3, 3])
    }

    @Test func serverRetryAfterBlocksOnlyThatProvider() async throws {
        let limiter = LyricsRateLimit()
        let now = Date(timeIntervalSince1970: 1000)
        await limiter.record(host: "lrclib.net", retryAfter: "120", fallback: 60, now: now)
        await #expect(throws: OnlineLyricsError.self) { try await limiter.check(host: "lrclib.net", now: now.addingTimeInterval(119)) }
        try await limiter.check(host: "music.163.com", now: now)
        try await limiter.check(host: "lrclib.net", now: now.addingTimeInterval(145))
    }

    @Test func provenanceAndAppliedLyricsPersistWithoutNetworkingAndOldCachesStillLoad() async throws {
        let root = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MusicLibraryStore(root: root)
        let track = Track(id: "test", title: "Test", artist: "Original", album: "Album", duration: 10, format: "WAV", artwork: .forest)
        var document = try LyricsParser.parse("[00:01.00]Original fixture")
        document.origin = LyricsOrigin(provider: "LRCLIB", title: "Test", artist: "Original", pageURL: URL(string: "https://lrclib.net/api/get/123"))
        try await store.saveLyrics(document, for: track)
        #expect(try await store.lyrics(for: track) == document)
        await #expect(throws: LyricsError.self) { try await store.saveLyrics(LyricsDocument(lines: []), for: track) }
        #expect(try await store.lyrics(for: track) == document)
        let old = Data(#"{"lines":[{"id":0,"start":1,"text":"old","words":[]}]}"#.utf8)
        #expect(try JSONDecoder().decode(LyricsDocument.self, from: old).origin == nil)
    }
}

@MainActor @Suite(.serialized)
struct ResamplingIntegrationTests {
    private func fixture() throws -> URL {
        try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "tagged-24bit-96k", withExtension: "flac", subdirectory: "Fixtures"))
    }
    private func options(_ engine: Int, quality: Int = 2) -> XAMPResamplerOptions {
        let value = XAMPResamplerOptions(); value.engine = engine; value.quality = quality
        return value
    }
    private func pcm(_ url: URL, rate: Double, engine: Int, chunk: UInt32, quality: Int = 2) throws -> Data {
        let decoder = XAMPCoreDecoder()
        try decoder.load(url: url, sampleRate: rate, resampler: options(engine, quality: quality))
        var result = Data()
        for _ in 0..<20000 {
            let data = try decoder.read(frames: chunk)
            if data.isEmpty { return result }
            result.append(data)
        }
        Issue.record("Decoder failed to reach EOF"); return result
    }
    @Test(arguments: [1, 2, 3]) func enginesPreserveDurationStereoAndCallerChunking(engine: Int) throws {
        for rate in [44_100.0, 48_000, 192_000] {
            let whole = try pcm(fixture(), rate: rate, engine: engine, chunk: 8192)
            #expect(abs(whole.count / 8 - Int(2 * rate)) <= 1)
            #expect(whole == (try pcm(fixture(), rate: rate, engine: engine, chunk: 511)))
            let values = whole.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            #expect(values.allSatisfy { $0.isFinite && abs($0) < 1 })
            #expect((values.map(abs).max() ?? 0) > 0.08)
            #expect(stride(from: 0, to: values.count, by: 2).allSatisfy { abs(values[$0] - values[$0 + 1]) < 0.00001 })
        }
    }
    @Test(arguments: [1, 2, 3]) func seekResetAndEqualRateBypass(engine: Int) throws {
        let decoder = XAMPCoreDecoder()
        try decoder.load(url: fixture(), sampleRate: 44_100, resampler: options(engine))
        let first = try decoder.read(frames: 1024)
        try decoder.seek(to: 0)
        #expect(first == (try decoder.read(frames: 1024)))
        try decoder.seek(to: 1.75)
        var remaining = 0
        for _ in 0..<100 {
            let data = try decoder.read(frames: 8192)
            remaining += data.count / 8
            if data.isEmpty { break }
        }
        #expect(abs(remaining - 11025) <= 1)
        #expect(try pcm(fixture(), rate: 96000, engine: engine, chunk: 8192) == pcm(fixture(), rate: 96000, engine: 0, chunk: 8192))
    }
    @Test(arguments: [1, 2, 3]) func allQualityLevelsAndAntiAliasing(engine: Int) throws {
        // Two distinct channels: retain a 1 kHz tone and reject a 30 kHz tone
        // when converting 96 -> 48 kHz (a naive decimator aliases it to 18 kHz).
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
        let count = 96_000
        text("RIFF"); u32(UInt32(36 + count * 4)); text("WAVEfmt "); u32(16); u16(1); u16(2)
        u32(96000); u32(384000); u16(4); u16(16); text("data"); u32(UInt32(count * 4))
        for i in 0..<count {
            for hz in [1000.0, 30000.0] {
                u16(UInt16(bitPattern: Int16(12000 * sin(2 * .pi * hz * Double(i) / 96000))))
            }
        }
        try data.write(to: url)
        for quality in 0...2 {
            let output = try pcm(url, rate: 48000, engine: engine, chunk: 4096, quality: quality)
            #expect(abs(output.count / 8 - 48000) <= 1)
            let samples = output.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            var left = 0.0, right = 0.0
            for frame in 2000..<min(46000, samples.count / 2) {
                left += Double(samples[frame * 2] * samples[frame * 2]); right += Double(samples[frame * 2 + 1] * samples[frame * 2 + 1])
            }
            #expect(left > 1000)
            #expect(right / left < 0.00001)
        }
    }
    @Test(arguments: [1, 2, 3]) func selectedEngineFeedsDSDWithoutChangingDoPCarrier(engine: Int) throws {
        func convert(_ chunk: UInt32) throws -> Data {
            let decoder = XAMPCoreDSDDecoder()
            try decoder.load(url: fixture(), resampler: options(engine))
            var result = Data()
            for _ in 0..<2000 {
                let part = try decoder.read(frames: chunk)
                if part.isEmpty { return result }
                result.append(part)
            }
            Issue.record("DSD failed to reach EOF"); return result
        }
        let start = Date()
        let data = try convert(8192)
        print("Resampler \(engine) + DSD64: \(Date().timeIntervalSince(start))s / 2s source")
        #expect(data.count == 352800 * 8)
        #expect(data == (try convert(511)))
        let validMarkers = stride(from: 0, to: data.count, by: 8).allSatisfy { i -> Bool in
            let marker: UInt8 = (i / 8).isMultiple(of: 2) ? 0x05 : 0xfa
            return data[i] == 0 && data[i + 4] == 0 && data[i + 3] == marker && data[i + 7] == marker
        }
        #expect(validMarkers)
    }
    @Test func soxrMinimumPhaseChangesFilterWithoutChangingLength() throws {
        let linear = try pcm(fixture(), rate: 44100, engine: 1, chunk: 8192)
        let decoder = XAMPCoreDecoder()
        let minimum = options(1); minimum.minimumPhase = true
        try decoder.load(url: fixture(), sampleRate: 44100, resampler: minimum)
        var output = Data()
        while true {
            let part = try decoder.read(frames: 8192)
            if part.isEmpty { break }
            output.append(part)
        }
        #expect(output.count == linear.count)
        #expect(output != linear)
        let values = output.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        #expect(values.allSatisfy { $0.isFinite && abs($0) < 1 })
    }
    @Test func bridgeRejectsInvalidOptions() throws {
        let bad = options(99)
        #expect(throws: (any Error).self) { try XAMPCoreDecoder().load(url: fixture(), sampleRate: 96000, resampler: bad) }
        bad.engine = 1; bad.quality = -1
        #expect(throws: (any Error).self) { try XAMPCoreDSDDecoder().load(url: fixture(), resampler: bad) }
    }
}

@MainActor
struct ResamplingSettingsTests {
    @Test func preferencesValidateAndDSDLinksWithoutOverwritingPCMChoice() throws {
        let name = "XAMP-resampling-test-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(ResamplingSettings(defaults: defaults) == ResamplingSettings())
        defaults.set(99, forKey: ResamplingSettings.engineKey)
        defaults.set(-5, forKey: ResamplingSettings.qualityKey)
        defaults.set(12345, forKey: ResamplingSettings.rateKey)
        #expect(ResamplingSettings(defaults: defaults) == ResamplingSettings())
        defaults.set(2, forKey: ResamplingSettings.engineKey)
        defaults.set(1, forKey: ResamplingSettings.qualityKey)
        defaults.set(192000, forKey: ResamplingSettings.rateKey)
        let settings = ResamplingSettings(defaults: defaults)
        #expect(settings.engine == .r8brain && settings.quality == .balanced)
        #expect(settings.targetRate(sourceRate: 96000, mode: .pcm) == 192000)
        #expect(settings.targetRate(sourceRate: 96000, mode: .dsd64DoP) == 44100)
        #expect(settings.pcmRate == 192000)
        #expect(ResamplingSettings().targetRate(sourceRate: 96000, mode: .pcm) == 96000)
        #expect(settings.path(source: 96000, output: 176400, mode: .dsd64DoP).contains("r8brain → 44.1 kHz"))
        #expect(settings.path(source: 48000, output: 48000, mode: .pcm).contains("不重採樣"))
    }
    @Test func swipeDirectionAndGestureExclusions() {
        #expect(PlayerPageSwipe.destination(showingLyrics: false, translation: CGSize(width: 120, height: 4), startX: 50) == true)
        #expect(PlayerPageSwipe.destination(showingLyrics: true, translation: CGSize(width: -120, height: 4), startX: 200) == false)
        #expect(PlayerPageSwipe.destination(showingLyrics: false, translation: CGSize(width: -120, height: 4), startX: 200) == nil)
        #expect(PlayerPageSwipe.destination(showingLyrics: true, translation: CGSize(width: 120, height: 4), startX: 50) == nil)
        #expect(PlayerPageSwipe.destination(showingLyrics: false, translation: CGSize(width: 120, height: 4), startX: 10) == nil)
        #expect(PlayerPageSwipe.destination(showingLyrics: true, translation: CGSize(width: -40, height: 120), startX: 200) == nil)
        #expect(PlayerPageSwipe.destination(showingLyrics: false, translation: CGSize(width: 10, height: 0), startX: 200) == nil)
    }
}


struct AdaptiveMusicLayoutTests {
    @Test func windowWidthDeterminesColumnsInsteadOfDeviceOrientation() {
        // A tall, large window can fit two columns; a short narrow window cannot.
        let largePortrait = AdaptiveMusicLayout(size: CGSize(width: 820, height: 1100), accessibilityText: false)
        #expect(largePortrait.usesPlayerColumns)
        #expect(largePortrait.usesNavigationRail)
        let narrowLandscape = AdaptiveMusicLayout(size: CGSize(width: 500, height: 300), accessibilityText: false)
        #expect(!narrowLandscape.usesPlayerColumns)
        #expect(!narrowLandscape.usesNavigationRail)
        #expect(narrowLandscape.compactNavigation)
        // A narrow iPad window keeps the readable vertical player; a short
        // phone landscape window can still put the cover beside its controls.
        #expect(!AdaptiveMusicLayout(size: CGSize(width: 626, height: 780), accessibilityText: false).usesPlayerColumns)
        #expect(AdaptiveMusicLayout(size: CGSize(width: 678, height: 320), accessibilityText: false).usesPlayerColumns)
    }
    @Test func resizingAcrossWideAndCompactWindowsKeepsArtworkInsideAvailableSpace() {
        // Layout probes only, not a claim that these are native Duo logical sizes.
        for size in [CGSize(width: 375, height: 480), CGSize(width: 466, height: 570),
                     CGSize(width: 678, height: 320), CGSize(width: 626, height: 780),
                     CGSize(width: 802, height: 530), CGSize(width: 1100, height: 900)] {
            let layout = AdaptiveMusicLayout(size: size, accessibilityText: false)
            if layout.usesPlayerColumns {
                #expect(layout.sideArtworkSize <= size.height - 80)
                #expect(layout.sideArtworkSize + 64 + 240 <= size.width)
            }
        }
        let accessible = AdaptiveMusicLayout(size: CGSize(width: 890, height: 626), accessibilityText: true)
        #expect(!accessible.usesPlayerColumns)
        #expect(!accessible.usesLyricsColumns)
    }
    @Test func tabletArtworkAndLyricsControlsFitBothOrientationsAndResizedWindows() {
        for size in [CGSize(width: 1366, height: 960), CGSize(width: 1024, height: 1290),
                     CGSize(width: 820, height: 1100), CGSize(width: 760, height: 560)] {
            let layout = AdaptiveMusicLayout(size: size, accessibilityText: false)
            #expect(layout.usesLyricsColumns)
            #expect(layout.sideArtworkSize + layout.playerDetailsWidth + layout.playerColumnSpacing <= layout.playerContentWidth)
            #expect(layout.playerDetailsWidth >= 240)
            #expect(layout.lyricsArtworkSize <= layout.lyricsPlayerWidth)
            // Leave room for metadata, seek and transport below the cover,
            // plus the header and safe vertical insets.
            #expect(layout.lyricsArtworkSize + 360 <= size.height)
            #expect(layout.playerContentWidth - layout.lyricsPlayerWidth - layout.playerColumnSpacing >= 320)
        }
        let fullTablet = AdaptiveMusicLayout(size: CGSize(width: 1366, height: 960), accessibilityText: false)
        #expect(fullTablet.sideArtworkSize > 500)
        #expect(!AdaptiveMusicLayout(size: CGSize(width: 740, height: 1000), accessibilityText: false).usesLyricsColumns)
    }
}


private actor WordPreferenceTransport: LyricsHTTPTransport {
    var calls: [URL] = []
    var limitNewEndpoint = false
    var newEndpointUnavailable = false
    func setUnavailable() { newEndpointUnavailable = true }
    func setRateLimit() { limitNewEndpoint = true }
    func data(for request: URLRequest) async throws -> Data {
        let url = request.url!
        calls.append(url)
        if url.host == "lyrics.kugou.com" { throw OnlineLyricsError.unavailable }
        if url.path.contains("search") {
            return Data(#"{"code":200,"result":{"songs":[{"id":1,"name":"Test","duration":10000},{"id":2,"name":"Test","duration":10000},{"id":3,"name":"Test","duration":10000}]}}"#.utf8)
        }
        if limitNewEndpoint && url.path.hasSuffix("/v1") { throw OnlineLyricsError.rateLimited }
        if newEndpointUnavailable && url.path.hasSuffix("/v1") { throw OnlineLyricsError.unavailable }
        let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value
        if id == "2" { return Data(#"{"code":200,"yrc":{"lyric":"[1000,2000](1000,1000,0)原創(2000,1000,0)測試"},"lrc":{"lyric":"[00:01]Fallback"}}"#.utf8) }
        return Data(#"{"code":200,"lrc":{"lyric":"[00:01]Original test line"}}"#.utf8)
    }
    func requestedURLs() -> [URL] { calls }
}

@MainActor
struct ImmersivePlayerAndWordLyricsTests {
    @Test func collapsingPlayerRestoresOriginAndNavigationWithoutChangingTrackOrQueue() {
        let model = LibraryModel(outputMode: .pcm, useDemo: true)
        model.selectedTab = .search
        let track = model.currentID, queue = model.queue
        model.presentPlayer()
        #expect(model.isPlayerVisible)
        model.collapsePlayer()
        #expect(!model.isPlayerVisible && model.selectedTab == .search)
        model.selectedTab = .settings
        model.selectedTab = .home
        #expect(model.isPlayerVisible && model.playerReturnTab == .settings)
        model.collapsePlayer()
        #expect(model.selectedTab == .settings && !model.isPlayerVisible)
        #expect(model.currentID == track && model.queue == queue)
        model.collapsePlayer()
        #expect(model.selectedTab == .settings)
        #expect(PlayerPageSwipe.shouldCollapse(translation: CGSize(width: 10, height: 120)))
        #expect(!PlayerPageSwipe.shouldCollapse(translation: CGSize(width: 120, height: 10)))
        #expect(!PlayerPageSwipe.shouldCollapse(translation: CGSize(width: 0, height: -120)))
    }
    @Test func yrcUsesAbsoluteWordTimesAndPrefersWordsOverLineFallback() throws {
        let text = #"{"t":0,"c":[{"tx":"ignored metadata"}]}"# + "\n[12000,3000](12000,1000,0)原創(13000,2000,0)歌詞"
        let doc = try NeteaseWordLyricsParser.parse(text)
        #expect(doc.lines[0].start == 12)
        #expect(doc.lines[0].words.map(\.start) == [12, 13])
        #expect(doc.lines[0].text == "原創歌詞")
        let payload = #"{"code":200,"yrc":{"lyric":"[1000,2000](1000,1000,0)one (2000,1000,0)two"},"lrc":{"lyric":"[00:01]Old fallback"},"ytlrc":{"lyric":"[00:01]原創翻譯"}}"#
        let parsed = try OnlineLyricsService.parseLyrics(Data(payload.utf8), provider: .netease)
        #expect(parsed.hasWordTiming)
        #expect(parsed.lines.map(\.text) == ["one two", "原創翻譯"])
        #expect(parsed.lines[0].words.map(\.start) == [1, 2])
        let malformed = #"{"code":200,"yrc":{"lyric":"[1000,2000](2000,1,0)a(1000,1,0)b"},"lrc":{"lyric":"[00:01]Usable fallback"}}"#
        let fallback = try OnlineLyricsService.parseLyrics(Data(malformed.utf8), provider: .netease)
        #expect(!fallback.hasWordTiming && fallback.lines[0].text == "Usable fallback")
        #expect(throws: OnlineLyricsError.self) { try NeteaseWordLyricsParser.parse("not yrc") }
    }
    @Test func searchChecksBoundedCandidatesPrefersVerifiedWordsAndReusesPreview() async throws {
        let transport = WordPreferenceTransport()
        let service = OnlineLyricsService(transport: transport)
        let results = try await service.searchPreferWords(title: "Test", artist: "A", duration: 10, provider: nil)
        #expect(results.map(\.remoteID) == ["2", "1", "3"])
        #expect(results.map(\.timing) == [.word, .line, .unknown])
        let before = await transport.requestedURLs().count
        let document = try await service.fetch(results[0])
        #expect(document.hasWordTiming)
        #expect(await transport.requestedURLs().count == before)
        let probes = await transport.requestedURLs().filter { $0.path.contains("lyric/v1") }
        #expect(probes.count == 2)
        let params = URLComponents(url: probes[0], resolvingAgainstBaseURL: false)?.queryItems
        #expect(params?.contains { $0.name == "yv" && $0.value == "0" } == true)
    }
    @Test func wordPriorityDoesNotPromoteAnUnrelatedDurationAndRateLimitDoesNotRetryLegacy() async throws {
        var words = OnlineLyricsCandidate(provider: .netease, remoteID: "1", title: "Test", artist: "A", album: "", duration: 250)
        words.timing = .word
        var close = OnlineLyricsCandidate(provider: .netease, remoteID: "2", title: "Test", artist: "A", album: "", duration: 180)
        close.timing = .line
        #expect(OnlineLyricsService.rank([words, close], duration: 180).first?.remoteID == "2")
        let transport = WordPreferenceTransport(); await transport.setRateLimit()
        let service = OnlineLyricsService(transport: transport)
        await #expect(throws: OnlineLyricsError.self) { try await service.fetch(words) }
        #expect(await transport.requestedURLs().count == 1)
    }
    @Test func unavailableWordEndpointFallsBackAndCancelledFetchStartsNoRequests() async throws {
        let candidate = OnlineLyricsCandidate(provider: .netease, remoteID: "1", title: "Test", artist: "A", album: "", duration: 10)
        let transport = WordPreferenceTransport(); await transport.setUnavailable()
        let service = OnlineLyricsService(transport: transport)
        let doc = try await service.fetch(candidate)
        #expect(doc.isSynced && !doc.hasWordTiming)
        let requests = await transport.requestedURLs()
        #expect(requests.map(\.path) == ["/api/song/lyric/v1", "/api/song/lyric"])
        let cancelledTransport = WordPreferenceTransport()
        let cancelledService = OnlineLyricsService(transport: cancelledTransport)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await cancelledService.fetch(candidate)
        }
        do { _ = try await task.value; Issue.record("Cancelled fetch succeeded") }
        catch { #expect(error is CancellationError) }
        #expect(await cancelledTransport.requestedURLs().isEmpty)
    }
    @Test func lyricHighlightIsColoredAndReadableAgainstBothPlayerThemes() throws {
        for style: UIUserInterfaceStyle in [.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let color = try #require(UIColor(named: "LyricHighlight", in: .main, compatibleWith: traits)).resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            let rgb = ArtworkRGB(red: Double(r), green: Double(g), blue: Double(b))
            #expect(abs(r - g) > 0.1 || abs(g - b) > 0.1)
            let background = style == .dark ? 0.10 : 0.75
            let contrast = (max(rgb.luminance, background) + 0.05) / (min(rgb.luminance, background) + 0.05)
            #expect(contrast >= 4.5)
        }
    }
}

@MainActor
struct KaraokeIntegrationTests {
    @Test func bundledMeCabPreservesUnicodeAndTrimsOkurigana() throws {
        let url = try #require(Bundle.main.url(forResource: "MeCab", withExtension: nil))
        let reader = try XAMPFurigana(dictionaryURL: url)
        let text = " 👩‍🚀 君と夢を見る！\n日本語　𠮷野 ABC"
        let parts = try reader.convert(text)
        #expect(parts.map(\.text).joined() == text)
        #expect(parts.contains { $0.text == "夢" && $0.reading == "ゆめ" })
        #expect(parts.contains { $0.text == "見" && $0.reading == "み" })
        #expect(parts.contains { $0.text == "る" && $0.reading.isEmpty })
        #expect(parts.contains { $0.text == "日本語" && $0.reading == "にほんご" })
        #expect(parts.filter { !$0.reading.isEmpty }.allSatisfy { !$0.reading.unicodeScalars.contains { (0x30a1...0x30f6).contains($0.value) } })
        #expect(try reader.convert("").isEmpty)
        #expect(throws: (any Error).self) { try XAMPFurigana(dictionaryURL: URL(fileURLWithPath: "/missing-xamp-dictionary")) }
    }

    @Test func japaneseReadingsUseUTF16RangesAndLeaveOtherLanguagesUntouched() async throws {
        let text = "👩‍🚀 夢を見る"
        let ruby = try await JapaneseFurigana.shared.annotations(for: text)
        let dream = try #require(ruby.first { $0.reading == "ゆめ" })
        #expect(dream.location == "👩‍🚀 ".utf16.count)
        #expect((text as NSString).substring(with: dream.range) == "夢")
        let document = try LyricsParser.parse("[00:01]<00:01>夢を<00:02>見る\n[00:04]我想陪你走過每一個美好的明天\n[00:06]Hello world\n[00:08]노래를 부르다")
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(document)
        let result = try await JapaneseFurigana.shared.display(document)
        #expect(result[0]?.isEmpty == false)
        #expect(result[1] == nil && result[2] == nil && result[3] == nil)
        #expect(try encoder.encode(document) == before)
    }

    @Test func stageNeverSplitsAReadingAcrossTwoSingingLanes() async throws {
        let text = "君と日本語を歌う"
        let words = text.enumerated().map { LyricWord(start: Double($0.offset), text: String($0.element), end: Double($0.offset) + 0.8) }
        let line = LyricLine(id: 0, start: 0, text: text, words: words, end: 12)
        let annotations = try await JapaneseFurigana.shared.annotations(for: text)
        let stage = KaraokeStageTimeline(document: LyricsDocument(lines: [line]), maximumUnits: 4, annotations: [0: annotations])
        #expect(stage.cues.map(\.line.text).joined() == text)
        #expect(stage.cues.flatMap(\.line.words) == words)
        var offset = 0
        var restored: [LyricRuby] = []
        for cue in stage.cues {
            restored += cue.ruby.map { LyricRuby(location: offset + $0.location, length: $0.length, reading: $0.reading) }
            #expect(cue.ruby.allSatisfy { $0.end <= cue.line.text.utf16.count })
            offset += cue.line.text.utf16.count
        }
        #expect(restored == annotations)
        #expect(stage.cues.contains { $0.line.text.contains("日本語") })
        let phrase = "明日へ歩き出そう"
        let timed = phrase.enumerated().map { LyricWord(start: Double($0.offset), text: String($0.element), end: Double($0.offset) + 0.8) }
        let narrow = KaraokeStageTimeline(document: LyricsDocument(lines: [
            LyricLine(id: 0, start: 0, text: phrase, words: timed)
        ]), maximumUnits: 7.5)
        #expect(narrow.cues.count == 1 && narrow.cues[0].line.text == phrase)
    }

    @Test func nativeRubyAddsSpaceAboveKanjiAndSweepsWithoutChangingLayout() async throws {
        let text = "夢を見る"
        let line = LyricLine(id: 0, start: 0, text: text, words: [
            LyricWord(start: 0, text: "夢", end: 2), LyricWord(start: 2, text: "を", end: 2.5), LyricWord(start: 2.5, text: "見る", end: 4)
        ], end: 4)
        let ruby = try await JapaneseFurigana.shared.annotations(for: text)
        let view = KaraokeRubyView()
        view.configure(line: line, ruby: [], nextStart: nil, fontSize: 44, current: true, trailing: false)
        let plainSize = view.fittingSize(width: 400)
        view.configure(line: line, ruby: ruby, nextStart: nil, fontSize: 44, current: true, trailing: false)
        let size = view.fittingSize(width: 400)
        #expect(size.height > plainSize.height + 10)
        view.frame = CGRect(origin: .zero, size: size); view.layoutIfNeeded()
        func coloredPixels(_ time: Double) throws -> Int {
            view.time = time; view.layer.displayIfNeeded()
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { view.layer.render(in: $0.cgContext) }
            let cg = try #require(image.cgImage)
            var data = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let context = try #require(CGContext(data: &data, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            var count = 0
            for i in stride(from: 0, to: data.count, by: 4) {
                let blue = Int(data[i + 2]), green = Int(data[i + 1])
                if data[i + 3] > 100 && blue - green > 20 && data[i] > 150 { count += 1 }
            }
            return count
        }
        let zero = try coloredPixels(0), half = try coloredPixels(1), full = try coloredPixels(4)
        print("Ruby layout: plain=\(plainSize.height) ruby=\(size.height); sung pixels=\(zero)/\(half)/\(full)")
        #expect(zero == 0 && half > 20 && full > half)
        #expect(view.fittingSize(width: 400) == size)
    }

    @Test func stageLanesAlternateAndSeekWithoutMovingTheCurrentSentence() throws {
        let lyrics = try LyricsParser.parse("[00:02]第一句\n[00:05]第二句\n[00:08]第三句\n[00:11]第四句")
        let stage = KaraokeStageTimeline(document: lyrics, maximumUnits: 12)
        #expect(stage.lanes(at: 0).map { $0?.line.text } == ["第一句", "第二句"])
        #expect(stage.activeIndex(at: 1) == nil)
        #expect(stage.lanes(at: 5).map { $0?.line.text } == ["第三句", "第二句"])
        #expect(stage.lanes(at: 8).map { $0?.line.text } == ["第三句", "第四句"])
        #expect(stage.lanes(at: 50).map { $0?.line.text } == [nil, "第四句"])
        #expect(stage.lanes(at: 2).map { $0?.line.text } == ["第一句", "第二句"])
        #expect(stage.activeIndex(at: .nan) == nil)
        #expect(KaraokeStageTimeline(document: LyricsDocument(lines: []), maximumUnits: 1).lanes(at: 0).allSatisfy { $0 == nil })
    }

    @Test func stagePhrasesUseRealBoundariesAndPreferTimedOriginalOverTranslation() throws {
        let text = "前方有你我就勇敢向前走"
        let words = text.enumerated().map { LyricWord(start: Double($0.offset) + 2, text: String($0.element), end: Double($0.offset) + 2.8) }
        let source = LyricLine(id: 1, start: 2, text: text, words: words, end: 16)
        let translation = LyricLine(id: 0, start: 2, text: "Translation", words: [])
        let stage = KaraokeStageTimeline(document: LyricsDocument(lines: [translation, source]), maximumUnits: 4)
        #expect(stage.cues.count == 3)
        #expect(stage.cues.map(\.line.text).joined() == text)
        #expect(stage.cues.flatMap(\.line.words) == words)
        #expect(stage.cues.map(\.start) == [2, 6, 10])
        #expect(stage.cues[0].nextStart == 6)
        #expect(stage.cues[0].line.wordEnd(at: 3, nextLineStart: 6) == 5.8)
        #expect(stage.activeIndex(at: 7) == 1)
        let whole = KaraokeStageTimeline(document: LyricsDocument(lines: [source]), maximumUnits: 100)
        #expect(whole.cues.count == 1 && whole.cues[0].line.words == words)
    }

    @Test func stageDoesNotManufactureWordTimingAndCountsOnlyKnownGaps() throws {
        let long = String(repeating: "沒有逐字時間的長歌詞", count: 5)
        let doc = LyricsDocument(lines: [
            LyricLine(id: 0, start: 5, text: long, words: [], end: 8),
            LyricLine(id: 1, start: 9, text: "", words: []),
            LyricLine(id: 2, start: 15, text: "下一句", words: [], end: 18)
        ])
        let stage = KaraokeStageTimeline(document: doc, maximumUnits: 4)
        #expect(stage.cues.count == 2 && stage.cues[0].line.text == long)
        #expect(stage.cues.allSatisfy { $0.line.words.isEmpty })
        #expect(stage.leadIn(at: 1)?.seconds == 4)
        #expect(stage.leadIn(at: 1)?.interlude == false)
        #expect(stage.leadIn(at: 7) == nil)
        #expect(stage.leadIn(at: 9)?.seconds == 6)
        #expect(stage.leadIn(at: 9)?.interlude == true)
        #expect(stage.leadIn(at: 15) == nil)
        let plain = KaraokeStageTimeline(document: try LyricsParser.parse("純文字\n沒有時間"), maximumUnits: 4)
        #expect(plain.cues.isEmpty)
    }

    @Test func overlappingStagePhrasesRemainChronological() {
        let words = (0..<12).map { LyricWord(start: Double($0), text: "歌", end: Double($0) + 0.9) }
        let doc = LyricsDocument(lines: [
            LyricLine(id: 0, start: 0, text: words.map(\.text).joined(), words: words),
            LyricLine(id: 1, start: 6, text: "重疊句", words: [])
        ])
        let stage = KaraokeStageTimeline(document: doc, maximumUnits: 4)
        #expect(stage.cues.map(\.start) == [0, 4, 6, 8])
        #expect(stage.activeIndex(at: 7) == 2)
        #expect(stage.cues.map(\.id) == Array(stage.cues.indices))
    }

    private func directory() throws -> URL {
        let url = URL.temporaryDirectory.appendingPathComponent("XampKaraoke-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func writeTone(_ url: URL, frames: Int, amplitude: Float = 0.2, frequency: Double = 0.071) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        for c in 0..<2 { for i in 0..<frames { buffer.floatChannelData![c][i] = amplitude * Float(sin(Double(i) * frequency + Double(c) * 0.2)) } }
        try file.write(from: buffer)
    }

    @Test func yrcKrcDurationsOldCachesAndTraditionalConversionPreserveSweepTiming() async throws {
        let yrc = try NeteaseWordLyricsParser.parse("[1000,3000](1000,1000,0)听(2300,1200,0)见")
        #expect(yrc.lines[0].end == 4)
        #expect(yrc.lines[0].words.map(\.end) == [2, 3.5])
        let krc = try KugouLyricsParser.parse("[1000,3000]<0,1000,0>听<1300,1200,0>见\n[offset:100]")
        #expect(abs(try #require(krc.lines[0].words[1].end) - 3.4) < 0.000001)
        let traditional = try await TraditionalChineseLyrics.shared.convert(yrc)
        #expect(traditional.lines[0].text == "聽見")
        #expect(traditional.lines[0].words.map(\.end) == [2, 3.5])
        let old = try JSONDecoder().decode(LyricsDocument.self, from: Data(#"{"lines":[{"id":0,"start":1,"text":"Hi","words":[{"start":1,"text":"Hi"}]}]}"#.utf8))
        #expect(old.lines[0].words[0].end == nil)
        #expect(old.lines[0].wordEnd(at: 0, nextLineStart: 3) == 3)
        #expect(try JSONDecoder().decode(LyricsDocument.self, from: JSONEncoder().encode(yrc)) == yrc)
        #expect(KaraokeClock.fraction(at: 1.5, start: 1, end: 2) == 0.5)
        #expect(KaraokeClock.fraction(at: 2.2, start: 1, end: 2) == 1)
        #expect(KaraokeClock.fraction(at: 0.8, start: 1, end: 2) == 0)
        #expect(KaraokeClock.fraction(at: .nan, start: 1, end: 2) == 0)
        #expect(KaraokeClock.presentationTime(position: 10, sampledAt: 100, now: 100.05, playing: false, duration: 20) == 10)
        #expect(abs(KaraokeClock.presentationTime(position: 10, sampledAt: 100, now: 101, playing: true, duration: 20) - 10.15) < 0.000001)
    }

    @Test func localPlayerAndLibrarySwitchModesPreservePositionAndRemoteControls() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Karaoke.wav")
        try writeTone(source, frames: 22050, amplitude: 0.1)
        let original = try Data(contentsOf: source)
        let library = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("library"))
        await library.importFiles([source])
        let track = try #require(library.tracks.first)
        library.select(track)
        library.audio.pause(); library.seek(0.125)
        await library.prepareKaraoke()
        if library.karaoke.stems == nil { print("Karaoke preparation failure: \(library.karaoke.failure ?? "cancelled")") }
        let stems = try #require(library.karaoke.stems)
        defer { library.audio.stop() }
        #expect(library.karaoke.enabled && library.audio.isKaraokeActive)
        #expect(!library.isPlaying && abs(library.progress - 0.125) < 0.002)
        #expect(library.audio.activeOutputMode == .pcm)
        #expect(library.handleRemoteCommand(.play))
        #expect(library.isPlaying)
        #expect(library.handleRemoteCommand(.pause))
        #expect(!library.isPlaying)
        #expect(library.handleRemoteCommand(.seek(0.25)))
        #expect(abs(library.progress - 0.25) < 0.002)
        library.setKaraokeVocalLevel(0)
        #expect(library.karaoke.vocalLevel == 0)
        library.setKaraokeEnabled(false)
        #expect(!library.audio.isKaraokeActive && !library.isPlaying)
        #expect(abs(library.progress - 0.25) < 0.002)
        #expect(try Data(contentsOf: source) == original)
        // A selected DSD preference cannot send mixed PCM as DoP.
        let audio = LocalAudioPlayer(outputMode: .dsd128DirectDoP)
        try audio.load(source, karaoke: stems, vocalLevel: 0)
        #expect(audio.activeOutputMode == .pcm && audio.isKaraokeActive)
        audio.stop(); library.audio.stop()
        try await KaraokePreparation.shared.remove(stems)
    }

    @Test func rehearsalAndReturningToLyricsPreserveTransportWithoutOpeningMicrophone() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Practice.wav")
        try writeTone(source, frames: 88200, amplitude: 0.1)
        let library = LibraryModel(outputMode: .pcm, storageRoot: root.appendingPathComponent("library"))
        await library.importFiles([source])
        let track = try #require(library.tracks.first)
        library.select(track); library.audio.pause(); library.seek(0.25)
        let permission = AVAudioApplication.shared.recordPermission
        await library.beginRehearsal()
        let stems = try #require(library.karaoke.stems)
        defer { library.audio.stop() }
        #expect(library.isPlaying && library.audio.isKaraokeActive && !library.audio.isRecording)
        #expect(AVAudioApplication.shared.recordPermission == permission)
        library.audio.pause(); library.seek(0.5)
        library.leaveSingingMode(restoringKaraoke: false, trackID: track.id)
        #expect(!library.karaoke.enabled && !library.audio.isKaraokeActive && !library.isPlaying)
        #expect(abs(library.progress - 0.5) < 0.002)
        await library.beginRehearsal()
        let position = library.progress
        library.leaveSingingMode(restoringKaraoke: false, trackID: track.id)
        #expect(library.isPlaying && !library.audio.isKaraokeActive && !library.audio.isRecording)
        #expect(abs(library.progress - position) < 0.02)
        library.audio.pause()
        let cancelled = Task { await library.beginRehearsal() }; cancelled.cancel(); await cancelled.value
        #expect(!library.karaoke.enabled && !library.isPlaying)
        #expect(AVAudioApplication.shared.recordPermission == permission)
        library.audio.stop(); try await KaraokePreparation.shared.remove(stems)
    }

    @Test func nativeRendererSweepsAcrossWrappedWordInsteadOfRecoloringWholeWord() throws {
        func pixels(_ time: Double) throws -> [(Int, Int)] {
            let text = Text("歌詞同步").customAttribute(KaraokeWordAttribute(id: 0, start: 0, end: 1))
                .font(.system(size: 48)).foregroundStyle(.white)
                .textRenderer(KaraokeTextRenderer(time: time, glow: false, unsung: .white, sung: .red))
                .frame(width: 110, height: 180)
            let image = try #require(ImageRenderer(content: text).cgImage)
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return stride(from: 0, to: bytes.count, by: 4).compactMap { i in
                bytes[i] > 160 && Int(bytes[i]) > Int(bytes[i + 1]) + 80 && Int(bytes[i]) > Int(bytes[i + 2]) + 80 ? ((i / 4) % image.width, (i / 4) / image.width) : nil
            }
        }
        let initial = try pixels(0), half = try pixels(0.5), full = try pixels(1)
        #expect(initial.isEmpty)
        #expect(full.count > 300)
        #expect(Double(half.count) > Double(full.count) * 0.25 && Double(half.count) < Double(full.count) * 0.75)
        let halfHeight = (half.map(\.1).max() ?? 0) - (half.map(\.1).min() ?? 0)
        let fullHeight = (full.map(\.1).max() ?? 0) - (full.map(\.1).min() ?? 0)
        #expect(fullHeight > halfHeight + 20)
    }

    @Test func coreMLAndAccelerateVocalsMatchIndependentPyTorchGolden() throws {
        struct Golden: Decodable {
            let indices: [Int]; let vocals: [[Float]]; let rms: [Float]
            let spectralIndices: [Int]; let inputFirst: [[Float]]
            let stftReal: [[Float]]; let stftImag: [[Float]]
            let roundtrip: [[Float]]
        }
        let url = try #require(Bundle(for: CoreFixtureBundle.self).url(forResource: "karaoke-golden", withExtension: "json", subdirectory: "Fixtures"))
        let expected = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
        var seed: UInt32 = 57
        var input: [[Float]] = []
        for channel in 0..<2 {
            var values = [Float](repeating: 0, count: StemDSP.segmentSamples)
            for i in values.indices {
                seed = 1664525 &* seed &+ 1013904223
                let noise = Float((seed >> 8) & 65535) / 65535 - 0.5
                values[i] = noise * 0.2 + Float(0.15 * sin(Double(i) * (0.0628 + Double(channel) * 0.004)))
            }
            input.append(values)
        }
        for c in 0..<2 {
            #expect(zip(input[c].prefix(10), expected.inputFirst[c]).allSatisfy { abs($0 - $1) < 0.000001 })
            let fft = StemDSP.stft(input[c])
            let reError = expected.spectralIndices.enumerated().map { abs(fft.re[$0.element] - expected.stftReal[c][$0.offset]) }.max() ?? 0
            let imError = expected.spectralIndices.enumerated().map { abs(fft.im[$0.element] - expected.stftImag[c][$0.offset]) }.max() ?? 0
            print("Karaoke FFT ch\(c): re=\(reError) im=\(imError)")
            #expect(reError < 0.00001 && imError < 0.00001)
            let reconstructed = StemDSP.istft(re: fft.re, im: fft.im)
            let inverseError = expected.indices.enumerated().map { abs(reconstructed[$0.element] - expected.roundtrip[c][$0.offset]) }.max() ?? 0
            print("Karaoke inverse FFT ch\(c): max=\(inverseError)")
            #expect(inverseError < 0.00001)
        }
        let separator = try KaraokeSeparator()
        let started = Date()
        let result = try separator.vocals(left: input[0], right: input[1])
        for channel in 0..<2 {
            let errors = expected.indices.enumerated().map { abs(result[channel][$0.element] - expected.vocals[channel][$0.offset]) }
            let mae = errors.reduce(0, +) / Float(errors.count)
            let rms = sqrt(result[channel].reduce(0.0) { $0 + Double($1) * Double($1) } / Double(result[channel].count))
            print("Karaoke golden ch\(channel): MAE=\(mae), RMS=\(rms), expected=\(expected.rms[channel])")
            #expect(mae < 0.0008)
            #expect(abs(rms - Double(expected.rms[channel])) < Double(expected.rms[channel]) * 0.10)
        }
        print("Karaoke Core ML segment wall time: \(Date().timeIntervalSince(started))s")
    }

    @Test func realModelPreparationOverlapCacheCancellationAndSourcePreservation() async throws {
        let root = try directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Synthetic.wav")
        try writeTone(source, frames: 355000)
        let before = try Data(contentsOf: source)
        let service = KaraokePreparation(root: root.appendingPathComponent("cache"))
        let stems = try await service.prepare(source) { _ in }
        #expect(stems.frames == 355000)
        let vocal = try AVAudioFile(forReading: stems.vocals), backing = try AVAudioFile(forReading: stems.backing), original = try AVAudioFile(forReading: source)
        var energy = 0.0, maxError: Float = 0
        for position in stride(from: Int64(0), to: stems.frames, by: 4096) {
            let count = AVAudioFrameCount(min(4096, stems.frames - position))
            func read(_ file: AVAudioFile) throws -> AVAudioPCMBuffer {
                let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count)!
                file.framePosition = position; try file.read(into: b, frameCount: count)
                #expect(b.frameLength == count); return b
            }
            let v = try read(vocal), b = try read(backing), o = try read(original)
            for c in 0..<2 { for i in 0..<Int(count) {
                maxError = max(maxError, abs(v.floatChannelData![c][i] + b.floatChannelData![c][i] - o.floatChannelData![c][i]))
                energy += Double(v.floatChannelData![c][i]) * Double(v.floatChannelData![c][i])
            } }
        }
        #expect(maxError < 0.000001)
        #expect(energy > 0.000001)
        #expect(try Data(contentsOf: source) == before)
        let cached = try await service.prepare(source) { _ in }
        #expect(cached == stems)
        let pending = root.appendingPathComponent("cache/pending-test")
        try FileManager.default.createDirectory(at: pending, withIntermediateDirectories: true)
        let other = root.appendingPathComponent("Cancel.wav"); try writeTone(other, frames: 22050, amplitude: 0.1)
        let task = Task {
            try await service.prepare(other) { value in
                if value >= 0.16 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do { _ = try await task.value; Issue.record("Cancelled separation produced a ready cache") }
        catch is CancellationError { }
        #expect(!FileManager.default.fileExists(atPath: pending.path))
        let entries = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("cache"), includingPropertiesForKeys: nil)
        #expect(!entries.contains { $0.lastPathComponent.hasPrefix("pending-") })
        #expect(try Data(contentsOf: source) == before)
    }

    @Test func syntheticMicrophoneTapRecordsEvenWhenMonitoringIsOff() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        try writeTone(root.appendingPathComponent("backing.caf"), frames: 176400, amplitude: 0.1, frequency: 0.04)
        try writeTone(root.appendingPathComponent("vocals.caf"), frames: 176400, amplitude: 0.2, frequency: 0.08)
        let mic = root.appendingPathComponent("input.caf")
        try writeTone(mic, frames: 176400, amplitude: 0.4, frequency: 0.11)
        let stems = KaraokeStems(directory: root, frames: 176400, gain: 1)
        let context = SingingContext(title: "Synthetic singing", artist: "Test", workDirectory: root.appendingPathComponent("work"))
        let player = try KaraokePlayback(stems: stems, vocalLevel: 0, manualRendering: true, singing: context, syntheticInput: mic)
        defer { player.stop() }
        try player.play()
        var offset = 0, maxError: Float = 0
        for _ in 0..<30 {
            let buffer = try player.renderOffline(frames: 4096)
            for c in 0..<2 { for i in 0..<Int(buffer.frameLength) where offset + i > 4410 {
                let expected = Float(0.1 * sin(Double(offset + i) * 0.04 + Double(c) * 0.2))
                maxError = max(maxError, abs(buffer.floatChannelData![c][i] - expected))
            } }
            offset += Int(buffer.frameLength)
            await Task.yield()
        }
        try await Task.sleep(for: .milliseconds(150))
        #expect(!player.monitoring && maxError < 0.00005)
        let finished = try player.finishTake(endingAt: Double(offset) / 44100)
        let take = try #require(finished)
        #expect(take.duration > 2 && abs(take.microphoneOffset) < 0.2)
        #expect(!player.hasCapture)
        let file = try AVAudioFile(forReading: take.microphone)
        #expect(file.length >= 44100)
        let samples = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44100)!
        try file.read(into: samples)
        let rms = sqrt((0..<Int(samples.frameLength)).reduce(0.0) { $0 + pow(Double(samples.floatChannelData![0][$1]), 2) } / Double(samples.frameLength))
        #expect(rms > 0.15)
        print("Singing capture: \(file.length) frames, offset \(take.microphoneOffset), RMS \(rms), monitor leakage \(maxError)")
    }

    @Test func singingMixAlignsPreRollAndLateInputWithoutClippingOriginalFiles() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        try writeTone(root.appendingPathComponent("backing.caf"), frames: 132300, amplitude: 0.1, frequency: 0.04)
        try writeTone(root.appendingPathComponent("vocals.caf"), frames: 132300, amplitude: 0.2, frequency: 0.08)
        let mic = root.appendingPathComponent("mic.caf")
        try writeTone(mic, frames: 88200, amplitude: 0.3, frequency: 0.11)
        let before = try Data(contentsOf: mic)
        for offset in [-441, 441] {
            let take = SingingTake(id: UUID(), title: "Test", artist: "Test", date: Date(),
                stems: KaraokeStems(directory: root, frames: 132300, gain: 0.5), microphone: mic,
                microphoneOffset: Double(offset) / 44100, songStart: 0.5, duration: 1.5, originalVocalLevel: 0.25)
            let url = root.appendingPathComponent("mix-\(offset).caf")
            let peak = try await SingingExporter.shared.renderMix(take, to: url)
            let file = try AVAudioFile(forReading: url)
            #expect(file.length == 66150 && peak > 0.2)
            let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 66150)!
            try file.read(into: b)
            var maxError: Float = 0
            for c in 0..<2 { for i in 0..<Int(b.frameLength) {
                let f = Double(i + 22050), p = Double(c) * 0.2
                let backing = Float(0.1 * sin(f * 0.04 + p)), vocal = Float(0.2 * sin(f * 0.08 + p))
                let voice: Float = i - offset >= 0 ? Float(0.3 * sin(Double(i - offset) * 0.11 + p)) : 0
                maxError = max(maxError, abs(b.floatChannelData![c][i] - (0.5 * (backing + 0.25 * vocal) + voice)))
            } }
            #expect(maxError < 0.000001)
        }
        #expect(try Data(contentsOf: mic) == before)
    }

    @Test func singingAACSaveRetryAndLibraryPersistencePreserveTake() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        try writeTone(root.appendingPathComponent("backing.caf"), frames: 88200, amplitude: 1.2)
        try writeTone(root.appendingPathComponent("vocals.caf"), frames: 88200, amplitude: 0.8)
        let work = root.appendingPathComponent("work"); try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let mic = work.appendingPathComponent("microphone.caf"); try writeTone(mic, frames: 88200, amplitude: 0.7)
        let take = SingingTake(id: UUID(), title: "歌唱測試", artist: "Test", date: Date(),
            stems: KaraokeStems(directory: root, frames: 88200, gain: 1), microphone: mic,
            microphoneOffset: 0, songStart: 0, duration: 2, originalVocalLevel: 1)
        let blocked = root.appendingPathComponent("blocked"); try Data([1]).write(to: blocked)
        do { _ = try await SingingExporter.shared.save(take, to: blocked); Issue.record("Save should fail") }
        catch { #expect(FileManager.default.fileExists(atPath: mic.path)) }
        let output = root.appendingPathComponent("Recordings")
        let saved = try await SingingExporter.shared.save(take, to: output)
        #expect(!FileManager.default.fileExists(atPath: work.path))
        let library = SingingRecordings(directory: output)
        #expect(library.items == [saved])
        let file = try AVAudioFile(forReading: library.audioURL(saved))
        #expect(abs(Double(file.length) / file.processingFormat.sampleRate - 2) < 0.1)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let peak = (0..<Int(buffer.frameLength)).map { abs(buffer.floatChannelData![0][$0]) }.max() ?? 0
        #expect(peak > 0.7 && peak < 1.1)
        #expect(SingingRoute.permitsMonitoring([.headphones]))
        #expect(!SingingRoute.permitsMonitoring([.builtInSpeaker]))
        #expect(!SingingRoute.permitsMonitoring([.headphones, .builtInSpeaker]))
        #expect(!SingingRoute.permitsMonitoring([]))
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") as? String != nil)
        let again = SingingRecordings(directory: output)
        #expect(again.items == library.items)
        #expect(library.audioURL(saved).lastPathComponent.hasPrefix("歌唱測試-"))
        let unusual = SingingRecording(id: UUID(), title: "../../bad/\\name\n", artist: "", date: Date(), duration: 1)
        #expect(!unusual.audioFilename.contains("/") && !unusual.audioFilename.contains("\\"))
        #expect(unusual.audioFilename.utf8.count < 255)
    }

    @Test func appleMixGraphChangesVocalLevelWithoutSeekOrPhaseShift() throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        try writeTone(root.appendingPathComponent("backing.caf"), frames: 44100, amplitude: 0.15, frequency: 0.04)
        try writeTone(root.appendingPathComponent("vocals.caf"), frames: 44100, amplitude: 0.10, frequency: 0.08)
        let stems = KaraokeStems(directory: root, frames: 44100, gain: 1)
        for level: Float in [0, 0.5, 1] {
            let player = try KaraokePlayback(stems: stems, vocalLevel: level, manualRendering: true)
            defer { player.stop() }
            try player.play()
            var offset = 0, maxError: Float = 0
            for _ in 0..<5 {
                let buffer = try player.renderOffline(frames: 4096)
                for c in 0..<2 { for i in 0..<Int(buffer.frameLength) where offset + i > 4410 {
                    let frame = Double(offset + i)
                    let expected = Float(0.15 * sin(frame * 0.04 + Double(c) * 0.2)) + level * Float(0.1 * sin(frame * 0.08 + Double(c) * 0.2))
                    maxError = max(maxError, abs(buffer.floatChannelData![c][i] - expected))
                } }
                offset += Int(buffer.frameLength)
            }
            print("Karaoke mix level \(level): max error \(maxError)")
            #expect(maxError < 0.00005)
            let position = player.position
            player.vocalLevel = 0.25
            #expect(abs(player.position - position) < 0.02)
            player.pause(); try player.seek(0.5)
            #expect(abs(player.position - 0.5) < 0.001)
        }
    }
}

}
