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

        XCTAssertEqual(try BundledMusicMigration(root: root).run(tracks: [Track(url: second), Track(url: first)]), .completed)
        let library = LibraryStore(runtimeLibrary: RuntimeLibrary(root: root))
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
}
