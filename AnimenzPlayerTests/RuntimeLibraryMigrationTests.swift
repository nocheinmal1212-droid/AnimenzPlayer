import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class RuntimeLibraryMigrationTests: XCTestCase {
    func testCopiedMusicRetainsVersionOneListeningState() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = directory.appendingPathComponent("Moved.app/Contents/Resources/Music", isDirectory: true)
        let root = directory.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = source.appendingPathComponent("001 - Prelude.m4a")
        let second = source.appendingPathComponent("002 - Coda.m4a")
        let media = Data("synthetic audio".utf8)
        try media.write(to: first)
        try media.write(to: second)

        let originalState = Data(
            #"""
            {"version":1,"state":{
                "lastTrack":{"bundled":{"filename":"001 - Prelude.m4a"}},"lastPosition":83.5,
                "isShuffled":false,"repeatMode":"one",
                "favorites":[{"bundled":{"filename":"001 - Prelude.m4a"}},{"bundled":{"filename":"Missing.m4a"}}],
                "recentlyPlayed":[{"bundled":{"filename":"002 - Coda.m4a"}},{"bundled":{"filename":"001 - Prelude.m4a"}}],
                "lastScopeQuery":"prelude"
            }}
            """#.utf8
        )
        let versionOneURL = directory.appendingPathComponent("player-state.versioned.json")
        let legacyURL = directory.appendingPathComponent("player-state.json")
        try originalState.write(to: versionOneURL)

        let library = LibraryStore(libraryRoot: root) { [Track(url: second), Track(url: first)] }
        let copiedPrelude = try XCTUnwrap(library.tracks.first)
        XCTAssertEqual(library.tracks.map(\.title), ["Prelude", "Coda"])
        XCTAssertNotEqual(copiedPrelude.url, first)
        XCTAssertEqual(try Data(contentsOf: copiedPrelude.url), media)

        let engine = MockPlaybackEngine()
        let persistence = PersistenceStore(fileURL: legacyURL)
        let player = PlayerViewModel(library: library, engine: engine, persistence: persistence)
        await player.playbackTask?.value

        XCTAssertEqual(player.currentTrack, copiedPrelude)
        XCTAssertEqual(player.currentScope, .search(query: "prelude", results: [copiedPrelude]))
        XCTAssertEqual(player.repeatMode, .one)
        XCTAssertEqual(player.favoriteTracks, [copiedPrelude])
        XCTAssertEqual(player.recentlyPlayedTracks.map(\.title), ["Coda", "Prelude"])
        XCTAssertTrue(persistence.state.favorites.contains(.bundled(filename: "Missing.m4a")))
        XCTAssertEqual(engine.loadedURLs, [copiedPrelude.url])
        XCTAssertEqual(engine.seekTargets, [83.5])
        XCTAssertEqual(engine.playCallCount, 0)

        player.flushPendingState()
        XCTAssertEqual(try Data(contentsOf: versionOneURL), originalState)
        XCTAssertEqual(PersistenceStore(fileURL: legacyURL).state, persistence.state)
    }

    func testInterruptedStartupKeepsBundledMusicAndExistingRuntimeLectures() async throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let bundle = directory.appendingPathComponent("Player.app/Music", isDirectory: true)
        let root = directory.appendingPathComponent("Library", isDirectory: true)
        try files.createDirectory(at: bundle, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: directory) }

        let first = Track(url: bundle.appendingPathComponent("001 - Prelude.m4a"))
        let second = Track(url: bundle.appendingPathComponent("002 - Coda.m4a"))
        try Data([0]).write(to: first.url)
        try Data([1]).write(to: second.url)

        let reference = directory.appendingPathComponent("Reference", isDirectory: true)
        _ = try BundledMusicMigration(root: reference).run(tracks: [second])
        let secondID = try XCTUnwrap(RuntimeLibrary(root: reference).scan().music.first?.id)

        let runtime = RuntimeLibrary(root: root)
        let lectureID = UUID()
        let course = RuntimeLibrary.CourseMembership(id: UUID(), title: "A Course", position: 1)
        let lecture = RuntimeLibrary.Manifest(
            version: 1, collection: .lectures, title: "A Lecture", audio: "lecture.m4a",
            artwork: nil, course: course, bundledFilename: nil
        )
        try runtime.install(id: lectureID, manifest: lecture, audioURL: first.url, artworkURL: nil)
        let conflict = root.appendingPathComponent(RuntimeLibrary.packageName(for: secondID))
        try Data([2]).write(to: conflict)

        let library = LibraryStore(libraryRoot: root) { [first, second] }
        let copied = try XCTUnwrap(runtime.scan().music.first)
        XCTAssertEqual(copied.bundledFilename, first.url.lastPathComponent)
        XCTAssertEqual(library.tracks, [first, second])
        XCTAssertEqual(library.courses.first?.tracks.first?.savedReference, .runtime(id: lectureID))
        XCTAssertThrowsError(try library.remove(id: copied.id)) {
            XCTAssertEqual($0 as? LibraryStore.MutationError, .bundledMigrationPending)
        }

        try files.removeItem(at: conflict)
        library.reload()
        XCTAssertEqual(library.tracks, [first, second])
        let reopened = LibraryStore(libraryRoot: root) { [first, second] }
        XCTAssertEqual(reopened.tracks.map(\.savedReference), [first.savedReference, second.savedReference])
        XCTAssertEqual(reopened.tracks.first?.url, copied.audioURL)
        XCTAssertEqual(reopened.courses, library.courses)

        try reopened.remove(id: copied.id)
        let afterRemoval = LibraryStore(libraryRoot: root) {
            XCTFail("Completed migration should not scan the bundle again")
            return [first, second]
        }
        XCTAssertEqual(afterRemoval.tracks.map(\.savedReference), [second.savedReference])
        XCTAssertEqual(try Data(contentsOf: first.url), Data([0]))
    }
}
