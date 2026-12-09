import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class BundledMusicMigrationTests: XCTestCase {
    func testCopiesAudioAndArtworkWithSavedOriginAndStableID() async throws {
        try withFixture { directory, root in
            let filename = "014 - Sample Piece [video].m4a"
            let iphoneTrack = try makeTrack(filename, in: directory.appendingPathComponent("Old.app/Music"), artwork: true)
            let macTrack = try makeTrack(filename, in: directory.appendingPathComponent("New.app/Contents/Resources"), artwork: true)

            XCTAssertEqual(try BundledMusicMigration(root: root).run(tracks: [iphoneTrack]), .completed)
            let original = try XCTUnwrap(RuntimeLibrary(root: root).scan().music.first)
            XCTAssertEqual(original.title, "Sample Piece")
            XCTAssertEqual(original.bundledFilename, filename)
            XCTAssertEqual(original.audioURL.lastPathComponent, filename)
            XCTAssertEqual(original.artworkURL?.lastPathComponent, "014 - Sample Piece [video].jpg")
            XCTAssertEqual(try Data(contentsOf: original.audioURL), Data([0, 1, 2]))
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(original.artworkURL)), Data([3, 4, 5]))
            XCTAssertEqual(try Data(contentsOf: iphoneTrack.url), Data([0, 1, 2]))
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(iphoneTrack.artworkURL)), Data([3, 4, 5]))

            let secondRoot = directory.appendingPathComponent("Relocated Library", isDirectory: true)
            XCTAssertEqual(try BundledMusicMigration(root: secondRoot).run(tracks: [macTrack]), .completed)
            let relocated = try XCTUnwrap(RuntimeLibrary(root: secondRoot).scan().music.first)
            XCTAssertEqual(relocated.id, original.id)
            XCTAssertEqual(relocated.bundledFilename, original.bundledFilename)
            XCTAssertNotEqual(relocated.audioURL, original.audioURL)
        }
    }

    func testRetriesPartialPublishWithoutReplacingExistingPackages() async throws {
        try withFixture { directory, root in
            let bundle = directory.appendingPathComponent("Music.app/Music")
            let first = try makeTrack("001 - First.m4a", in: bundle)
            let second = try makeTrack("002 - Second.m4a", in: bundle)
            let referenceRoot = directory.appendingPathComponent("Reference Library", isDirectory: true)
            XCTAssertEqual(try BundledMusicMigration(root: referenceRoot).run(tracks: [second]), .completed)
            let referenceItem = try XCTUnwrap(RuntimeLibrary(root: referenceRoot).scan().music.first)

            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            let occupied = root.appendingPathComponent(RuntimeLibrary.packageName(for: referenceItem.id))
            let unrelated = Data("another item".utf8)
            try unrelated.write(to: occupied)
            let library = RuntimeLibrary(root: root)
            let migration = BundledMusicMigration(root: root)

            XCTAssertThrowsError(try migration.run(tracks: [first, second])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .conflictingPackage)
            }
            XCTAssertEqual(try Data(contentsOf: occupied), unrelated)
            let published = try XCTUnwrap(library.scan().music.first)
            XCTAssertEqual(published.bundledFilename, first.url.lastPathComponent)
            let staging = root.appendingPathComponent(".bundled-music-migration-staging", isDirectory: true)
            XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))

            try FileManager.default.removeItem(at: occupied)
            try unrelated.write(to: published.audioURL)
            XCTAssertThrowsError(try migration.run(tracks: [first, second])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .conflictingPackage)
            }
            XCTAssertEqual(try Data(contentsOf: published.audioURL), unrelated)
            XCTAssertEqual(try library.scan().music, [published])
            try Data(contentsOf: first.url).write(to: published.audioURL)

            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
            try Data([0]).write(to: staging.appendingPathComponent("interrupted-copy"))

            XCTAssertEqual(try migration.run(tracks: [first, second]), .completed)
            XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
            let items = try library.scan().music
            XCTAssertEqual(items.count, 2)
            XCTAssertEqual(items.first, published)
            XCTAssertEqual(items.last?.id, referenceItem.id)
        }
    }

    func testEmptyBundleCanRetryAndCompletedImportDoesNotRestoreRemovedItems() async throws {
        try withFixture { directory, root in
            let track = try makeTrack("001 - Sample.m4a", in: directory.appendingPathComponent("Music.app"))
            let migration = BundledMusicMigration(root: root)

            XCTAssertEqual(try migration.run(tracks: []), .noSource)
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
            XCTAssertEqual(try migration.run(tracks: [track]), .completed)
            let library = RuntimeLibrary(root: root)
            let item = try XCTUnwrap(library.scan().music.first)
            try FileManager.default.removeItem(at: item.audioURL.deletingLastPathComponent())

            XCTAssertEqual(try BundledMusicMigration(root: root).run(tracks: [track]), .alreadyCompleted)
            XCTAssertTrue(try library.scan().music.isEmpty)
            XCTAssertEqual(try Data(contentsOf: track.url), Data([0, 1, 2]))
        }
    }

    func testRejectsMissingAndAmbiguousSourcesBeforePublishing() async throws {
        try withFixture { directory, root in
            let filename = "001 - Sample.m4a"
            let first = try makeTrack(filename, in: directory.appendingPathComponent("Old.app"))
            let second = try makeTrack(filename, in: directory.appendingPathComponent("New.app/Music"))
            let migration = BundledMusicMigration(root: root)

            XCTAssertThrowsError(try migration.run(tracks: [first, second])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .ambiguousSource)
            }
            try FileManager.default.removeItem(at: second.url)
            XCTAssertThrowsError(try migration.run(tracks: [first, second])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidSource)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        }
    }

    func testRejectsSymbolicLinkSourcesAndDestinations() async throws {
        try withFixture { directory, root in
            let bundle = directory.appendingPathComponent("Music.app", isDirectory: true)
            let track = try makeTrack("001 - Sample.m4a", in: bundle)
            let linkedAudio = bundle.appendingPathComponent("002 - Linked.m4a")
            try FileManager.default.createSymbolicLink(at: linkedAudio, withDestinationURL: track.url)

            XCTAssertThrowsError(try BundledMusicMigration(root: root).run(tracks: [Track(url: linkedAudio)])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidSource)
            }

            let anotherDirectory = directory.appendingPathComponent("Other Directory", isDirectory: true)
            try FileManager.default.createDirectory(at: anotherDirectory, withIntermediateDirectories: false)
            try FileManager.default.createSymbolicLink(at: root, withDestinationURL: anotherDirectory)
            XCTAssertThrowsError(try BundledMusicMigration(root: root).run(tracks: [track])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidDestination)
            }
            XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: anotherDirectory.path).isEmpty)

            let destinationInsideBundle = bundle.appendingPathComponent("Library", isDirectory: true)
            XCTAssertThrowsError(try BundledMusicMigration(root: destinationInsideBundle).run(tracks: [track])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidDestination)
            }
            let bundleAlias = directory.appendingPathComponent("Bundle Alias", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: bundleAlias, withDestinationURL: bundle)
            let destinationThroughAlias = bundleAlias.appendingPathComponent("Library", isDirectory: true)
            XCTAssertThrowsError(try BundledMusicMigration(root: destinationThroughAlias).run(tracks: [track])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidDestination)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: destinationInsideBundle.path))
        }
    }

    func testPreservesInvalidCompletionRecord() async throws {
        try withFixture { directory, root in
            let track = try makeTrack("001 - Sample.m4a", in: directory.appendingPathComponent("Music.app"))
            let migration = BundledMusicMigration(root: root)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            let recordURL = root.appendingPathComponent(".bundled-music-migration-complete")
            let unknownRecord = Data("9\n".utf8)
            try unknownRecord.write(to: recordURL)

            XCTAssertThrowsError(try migration.run(tracks: [track])) {
                XCTAssertEqual($0 as? BundledMusicMigration.MigrationError, .invalidCompletionRecord)
            }
            XCTAssertEqual(try Data(contentsOf: recordURL), unknownRecord)
            XCTAssertTrue(try RuntimeLibrary(root: root).scan().music.isEmpty)
        }
    }

    private func withFixture(_ body: (URL, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory, directory.appendingPathComponent("Library", isDirectory: true))
    }

    private func makeTrack(_ filename: String, in directory: URL, artwork: Bool = false) throws -> Track {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let audio = directory.appendingPathComponent(filename)
        try Data([0, 1, 2]).write(to: audio)
        if artwork {
            try Data([3, 4, 5]).write(to: audio.deletingPathExtension().appendingPathExtension("jpg"))
        }
        return Track(url: audio)
    }
}
