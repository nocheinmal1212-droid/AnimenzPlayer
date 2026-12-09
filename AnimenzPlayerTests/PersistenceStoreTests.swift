import Foundation
import XCTest
@testable import AnimenzPlayer

// Async XCTest entry points avoid the MainActor deallocation crash on iOS 26.2.
// https://github.com/swiftlang/swift/issues/87316
@MainActor
final class PersistenceStoreTests: XCTestCase {
    private let legacyContents = Data(
        #"""
        {
            "lastTrackURL": "file:///private/var/containers/Bundle/Application/OLD/AnimenzPlayer.app/Music/001%20-%20Attack%20on%20Titan.m4a",
            "lastPosition": 83.5,
            "isShuffled": true,
            "repeatMode": "one",
            "favorites": [
                "file:///private/var/containers/Bundle/Application/OLD/AnimenzPlayer.app/Music/001%20-%20Attack%20on%20Titan.m4a",
                "file:///Applications/AnimenzPlayer.app/Contents/Resources/Music/002%20-%20Second.m4a"
            ],
            "recentlyPlayed": [
                "file:///Applications/AnimenzPlayer.app/Contents/Resources/Music/002%20-%20Second.m4a",
                "file:///private/var/containers/Bundle/Application/OLD/AnimenzPlayer.app/Music/001%20-%20Attack%20on%20Titan.m4a",
                "file:///private/var/containers/Bundle/Application/OLDER/AnimenzPlayer.app/Music/001%20-%20Attack%20on%20Titan.m4a"
            ],
            "lastScopeQuery": "AOT",
            "themedBackgroundsEnabled": false
        }
        """#.utf8
    )

    private let first: SavedTrackReference = .bundled(filename: "001 - Attack on Titan.m4a")
    private let second: SavedTrackReference = .bundled(filename: "002 - Second.m4a")

    private func withStateFiles(
        _ verify: (URL, URL) throws -> Void
    ) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try verify(
            directory.appendingPathComponent("player-state.json"),
            directory.appendingPathComponent("player-state.versioned.json")
        )
    }

    func testLegacyMigrationKeepsStateAndOriginalBytes() async throws {
        try withStateFiles { legacy, versioned in
            try legacyContents.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            XCTAssertEqual(store.state.lastTrack, first)
            XCTAssertEqual(store.state.lastPosition, 83.5)
            XCTAssertTrue(store.state.isShuffled)
            XCTAssertEqual(store.state.repeatMode, .one)
            XCTAssertEqual(store.state.favorites, [first, second])
            XCTAssertEqual(store.state.recentlyPlayed, [second, first])
            XCTAssertEqual(store.state.lastScopeQuery, "AOT")

            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: versioned)) as? [String: Any])
            XCTAssertEqual(object["version"] as? Int, 1)
            let state = try XCTUnwrap(object["state"] as? [String: Any])
            XCTAssertNil(state["themedBackgroundsEnabled"])
            XCTAssertEqual(PersistenceStore(fileURL: legacy).state, store.state)
        }
    }

    func testEarlierLegacyFormatSuppliesOnlyMissingFields() async throws {
        try withStateFiles { legacy, _ in
            try Data(#"{"lastPosition":0,"isShuffled":true}"#.utf8).write(to: legacy)
            let state = PersistenceStore(fileURL: legacy).state
            XCTAssertTrue(state.isShuffled)
            XCTAssertNil(state.lastTrack)
            XCTAssertEqual(state.repeatMode, .off)
            XCTAssertTrue(state.favorites.isEmpty)
            XCTAssertTrue(state.recentlyPlayed.isEmpty)
        }
    }

    func testLegacyValuesResolveInMovedBundlesAndKeepMissingItems() async throws {
        try withStateFiles { legacy, _ in
            try legacyContents.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            let iPhoneTrack = Track(
                url: URL(fileURLWithPath: "/new/iPhone/AnimenzPlayer.app/Music/001 - Attack on Titan.m4a")
            )
            let macTrack = Track(url: URL(fileURLWithPath: "/new/Mac/Renamed.app/Contents/Resources/002 - Second.m4a"))
            let listening = LibraryListeningState(persistence: store)
            let session = PlaybackSessionStore(persistence: store)

            XCTAssertEqual(session.restoration(in: [iPhoneTrack]).lastTrack, iPhoneTrack)
            XCTAssertEqual(listening.favoriteTracks(in: [iPhoneTrack]), [iPhoneTrack])
            XCTAssertEqual(listening.recentlyPlayedTracks(in: [iPhoneTrack]), [iPhoneTrack])
            XCTAssertEqual(listening.recentlyPlayedTracks(in: [iPhoneTrack, macTrack]), [macTrack, iPhoneTrack])
            XCTAssertEqual(store.state.recentlyPlayed, [second, first])
            XCTAssertEqual(store.state.favorites, [first, second])
        }
    }

    func testBadLegacyDataRemainsUnchangedAndDoesNotCreateVersionedState() async throws {
        try withStateFiles { legacy, versioned in
            let badLegacy = Data(#"{"lastPosition":4,"isShuffled":false,"favorites":null}"#.utf8)
            try badLegacy.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            store.update { $0.repeatMode = .one }
            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), badLegacy)
            XCTAssertFalse(FileManager.default.fileExists(atPath: versioned.path))
            XCTAssertEqual(store.state.repeatMode, .one)
        }
    }

    func testMalformedAndFutureStateSurviveUpdatesAndFlush() async throws {
        for candidate in [Data("not valid JSON".utf8), Data(#"{"version":99,"state":{"isShuffled":true}}"#.utf8)] {
            try withStateFiles { legacy, versioned in
                try legacyContents.write(to: legacy)
                try candidate.write(to: versioned)
                let store = PersistenceStore(fileURL: legacy)
                store.update { $0.repeatMode = .all }
                store.flush()

                XCTAssertEqual(try Data(contentsOf: versioned), candidate)
                XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            }
        }
    }

    func testFailedMigrationCanBeRetriedWithLegacyFileIntact() async throws {
        try withStateFiles { legacy, versioned in
            try legacyContents.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            try FileManager.default.createDirectory(at: versioned, withIntermediateDirectories: false)

            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            try FileManager.default.removeItem(at: versioned)
            store.flush()
            XCTAssertTrue(FileManager.default.fileExists(atPath: versioned.path))
            XCTAssertEqual(PersistenceStore(fileURL: legacy).state, store.state)
        }
    }
}
