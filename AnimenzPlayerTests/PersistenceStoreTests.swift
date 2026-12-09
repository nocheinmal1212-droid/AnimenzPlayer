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

    private let version1Contents = Data(
        #"""
        {
            "version": 1,
            "state": {
                "lastTrack": { "bundled": { "filename": "002 - Second.m4a" } },
                "lastPosition": 17.25,
                "isShuffled": false,
                "repeatMode": "all",
                "favorites": [{ "bundled": { "filename": "001 - Attack on Titan.m4a" } }],
                "recentlyPlayed": [
                    { "bundled": { "filename": "002 - Second.m4a" } },
                    { "bundled": { "filename": "001 - Attack on Titan.m4a" } }
                ],
                "lastScopeQuery": "Second"
            }
        }
        """#.utf8
    )

    private let first: SavedTrackReference = .bundled(filename: "001 - Attack on Titan.m4a")
    private let second: SavedTrackReference = .bundled(filename: "002 - Second.m4a")

    private func withStateFiles(
        _ verify: (URL, URL, URL) throws -> Void
    ) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try verify(
            directory.appendingPathComponent("player-state.json"),
            directory.appendingPathComponent("player-state.versioned.json"),
            directory.appendingPathComponent("player-state.v2.json")
        )
    }

    func testLegacyMigrationKeepsStateAndOriginalBytes() async throws {
        try withStateFiles { legacy, version1, version2 in
            try legacyContents.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            XCTAssertEqual(store.state.lastTrack, first)
            XCTAssertEqual(store.state.lastPosition, 83.5)
            XCTAssertEqual(store.state.trackPositions, [first: 83.5])
            XCTAssertTrue(store.state.isShuffled)
            XCTAssertEqual(store.state.repeatMode, .one)
            XCTAssertEqual(store.state.favorites, [first, second])
            XCTAssertEqual(store.state.recentlyPlayed, [second, first])
            XCTAssertEqual(store.state.lastScopeQuery, "AOT")

            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            XCTAssertFalse(FileManager.default.fileExists(atPath: version1.path))
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: version2)) as? [String: Any])
            XCTAssertEqual(object["version"] as? Int, 2)
            let state = try XCTUnwrap(object["state"] as? [String: Any])
            XCTAssertNil(state["themedBackgroundsEnabled"])
            XCTAssertEqual(PersistenceStore(fileURL: legacy).state, store.state)
        }
    }

    func testVersion1MigrationKeepsBothPriorFilesAndSeedsTheLastPosition() async throws {
        try withStateFiles { legacy, version1, version2 in
            try legacyContents.write(to: legacy)
            try version1Contents.write(to: version1)

            let store = PersistenceStore(fileURL: legacy)
            XCTAssertEqual(store.state.lastTrack, second)
            XCTAssertEqual(store.state.lastPosition, 17.25)
            XCTAssertEqual(store.state.trackPositions, [second: 17.25])
            XCTAssertFalse(store.state.isShuffled)
            XCTAssertEqual(store.state.repeatMode, .all)
            XCTAssertEqual(store.state.favorites, [first])
            XCTAssertEqual(store.state.recentlyPlayed, [second, first])
            XCTAssertEqual(store.state.lastScopeQuery, "Second")

            let track = Track(url: URL(fileURLWithPath: "/new/iPhone/AnimenzPlayer.app/Music/001 - Attack on Titan.m4a"))
            let session = PlaybackSessionStore(persistence: store)
            session.flush(track: track, position: 47.75)

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            XCTAssertEqual(try Data(contentsOf: version1), version1Contents)
            XCTAssertTrue(FileManager.default.fileExists(atPath: version2.path))
            let reopened = PersistenceStore(fileURL: legacy)
            XCTAssertEqual(reopened.state.lastTrack, first)
            XCTAssertEqual(reopened.state.lastPosition, 47.75)
            XCTAssertEqual(reopened.state.trackPositions, [first: 47.75, second: 17.25])
            XCTAssertEqual(reopened.state, store.state)
        }
    }

    func testFirstVersion2MigrationUsesNewerLegacyStateFromTheRunningOlderBuild() async throws {
        try withStateFiles { legacy, version1, version2 in
            let files = FileManager.default
            try legacyContents.write(to: legacy)
            try version1Contents.write(to: version1)
            try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: version1.path)
            try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: 200)], ofItemAtPath: legacy.path)

            let migrated = PersistenceStore(fileURL: legacy)
            XCTAssertEqual(migrated.state.lastTrack, first)
            XCTAssertEqual(migrated.state.lastPosition, 83.5)
            XCTAssertEqual(migrated.state.favorites, [first, second])
            XCTAssertEqual(migrated.state.recentlyPlayed, [second, first])
            migrated.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            XCTAssertEqual(try Data(contentsOf: version1), version1Contents)
            XCTAssertTrue(files.fileExists(atPath: version2.path))
            let resumed = PersistenceStore(fileURL: legacy)
            resumed.update { $0.trackPositions[first] = 125 }
            resumed.flush()

            try files.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: legacy.path)
            XCTAssertEqual(PersistenceStore(fileURL: legacy).state.lastPosition, 125)
        }
    }

    func testEarlierLegacyFormatSuppliesOnlyMissingFields() async throws {
        try withStateFiles { legacy, _, _ in
            try Data(#"{"lastPosition":0,"isShuffled":true}"#.utf8).write(to: legacy)
            let state = PersistenceStore(fileURL: legacy).state
            XCTAssertTrue(state.isShuffled)
            XCTAssertNil(state.lastTrack)
            XCTAssertTrue(state.trackPositions.isEmpty)
            XCTAssertEqual(state.repeatMode, .off)
            XCTAssertTrue(state.favorites.isEmpty)
            XCTAssertTrue(state.recentlyPlayed.isEmpty)
        }
    }

    func testLegacyValuesResolveInMovedBundlesAndKeepMissingItems() async throws {
        try withStateFiles { legacy, _, _ in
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
        try withStateFiles { legacy, version1, version2 in
            let badLegacy = Data(#"{"lastPosition":4,"isShuffled":false,"favorites":null}"#.utf8)
            try badLegacy.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            store.update { $0.repeatMode = .one }
            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), badLegacy)
            XCTAssertFalse(FileManager.default.fileExists(atPath: version1.path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: version2.path))
            XCTAssertEqual(store.state.repeatMode, .one)
        }
    }

    func testMalformedAndFutureStateArePreservedAtEitherVersionedPath() async throws {
        for candidate in [Data("not valid JSON".utf8), Data(#"{"version":99,"state":{"isShuffled":true}}"#.utf8)] {
            for damageNewest in [false, true] {
                try withStateFiles { legacy, version1, version2 in
                    try legacyContents.write(to: legacy)
                    let prior = damageNewest ? version1Contents : candidate
                    try prior.write(to: version1)
                    if damageNewest { try candidate.write(to: version2) }

                    let store = PersistenceStore(fileURL: legacy)
                    XCTAssertNil(store.state.lastTrack)
                    store.update { $0.repeatMode = .all }
                    store.flush()

                    XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
                    XCTAssertEqual(try Data(contentsOf: version1), prior)
                    if damageNewest {
                        XCTAssertEqual(try Data(contentsOf: version2), candidate)
                    } else {
                        XCTAssertFalse(FileManager.default.fileExists(atPath: version2.path))
                    }
                }
            }
        }
    }

    func testFailedMigrationCanBeRetriedWithLegacyFileIntact() async throws {
        try withStateFiles { legacy, _, version2 in
            try legacyContents.write(to: legacy)
            let store = PersistenceStore(fileURL: legacy)
            try FileManager.default.createDirectory(at: version2, withIntermediateDirectories: false)

            store.flush()

            XCTAssertEqual(try Data(contentsOf: legacy), legacyContents)
            try FileManager.default.removeItem(at: version2)
            store.flush()
            XCTAssertTrue(FileManager.default.fileExists(atPath: version2.path))
            XCTAssertEqual(PersistenceStore(fileURL: legacy).state, store.state)
        }
    }
}
