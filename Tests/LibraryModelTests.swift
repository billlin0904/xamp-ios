import Testing
@testable import XampIOS

@MainActor
struct LibraryModelTests {
    @Test func searchMatchesChineseTitleAndCaseInsensitiveArtist() {
        let model = LibraryModel()
        #expect(model.results(for: " 潮汐 ").map(\.id) == ["ocean-1"])
        #expect(model.results(for: "blue hour").map(\.id) == ["ocean-1"])
        #expect(model.results(for: " \n ").isEmpty)
    }

    @Test func skipWrapsAndResetsProgress() {
        let model = LibraryModel()
        model.skip(-1)
        #expect(model.currentID == model.queue.last)
        #expect(model.progress == 0)
        model.skip(1)
        #expect(model.currentID == model.queue.first)
    }

    @Test func playlistNamesAreTrimmedAndEmptyNamesRejected() {
        let model = LibraryModel()
        let count = model.playlists.count
        model.addPlaylist(" \n ")
        #expect(model.playlists.count == count)
        model.addPlaylist("  我的清單  ")
        #expect(model.playlists.last?.title == "我的清單")
    }

    @Test func addingSameTrackToPlaylistDoesNotDuplicateIt() {
        let model = LibraryModel()
        model.addPlaylist("測試")
        let id = model.playlists.last!.id
        let track = model.tracks[0]
        model.add(track, to: id)
        model.add(track, to: id)
        #expect(model.playlists.last?.trackIDs == [track.id])
    }

    @Test func playNextInsertsDirectlyAfterCurrentItem() {
        let model = LibraryModel()
        let item = model.tracks.last!
        model.playNext(item)
        #expect(model.queue[1] == item.id)
        #expect(model.currentID == model.queue[0])
    }

    @Test func favoriteCanBeAddedAndRemoved() {
        let model = LibraryModel()
        let item = model.tracks[0]
        model.toggleFavorite(item)
        #expect(model.favorites.contains(item.id))
        model.toggleFavorite(item)
        #expect(!model.favorites.contains(item.id))
    }

    @Test func resetRestoresDemoAndPausesPreview() {
        let model = LibraryModel()
        model.addPlaylist("臨時")
        model.isPlaying = true
        model.resetDemo()
        #expect(model.playlists.count == DemoLibrary.playlists.count)
        #expect(!model.isPlaying)
        #expect(model.queue == DemoLibrary.tracks.map(\.id))
    }
}
