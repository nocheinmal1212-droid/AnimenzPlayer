import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class RuntimeLibraryTests: XCTestCase {
    func testScanSeparatesCollectionsAndOrdersLecturesByPosition() async throws {
        try withLibraryRoot { root in
            let courseID = UUID()
            let firstID = UUID()
            let secondID = UUID()
            try writePackage(in: root, title: "Music B", fields: ["bundledFilename": "001 - Music B.m4a"])
            try writePackage(in: root, title: "Music A", fields: ["artwork": "cover.jpg"], files: ["audio.m4a", "cover.jpg"])
            try writePackage(in: root, id: secondID, title: "A Later Lecture", course: (courseID, "Physics", 10))
            try writePackage(in: root, id: firstID, title: "The First Lecture", course: (courseID, "Physics", 2))
            try writePackage(in: root, title: "Another Course", course: (UUID(), "Mathematics", 1))

            let snapshot = try RuntimeLibrary(root: root).scan()
            XCTAssertEqual(snapshot.music.map(\.title), ["Music A", "Music B"])
            XCTAssertEqual(snapshot.music.first?.artworkURL?.lastPathComponent, "cover.jpg")
            XCTAssertEqual(snapshot.music.last?.bundledFilename, "001 - Music B.m4a")
            XCTAssertEqual(snapshot.courses.map(\.title), ["Mathematics", "Physics"])
            XCTAssertEqual(snapshot.courses.last?.id, courseID)
            XCTAssertEqual(snapshot.courses.last?.items.map(\.id), [firstID, secondID])
        }
    }

    func testScanReflectsAddedAndRemovedPackages() async throws {
        try withLibraryRoot { root in
            let library = RuntimeLibrary(root: root)
            XCTAssertTrue(try library.scan().music.isEmpty)

            let id = UUID()
            let package = try writePackage(in: root, id: id)
            XCTAssertEqual(try library.scan().music.map(\.id), [id])
            XCTAssertEqual(library.item(id: id)?.id, id)

            try FileManager.default.removeItem(at: package)
            XCTAssertTrue(try library.scan().music.isEmpty)
            XCTAssertNil(library.item(id: id))
        }
    }

    func testStoreCombinesBundledAndRuntimeLecturesInCourseOrder() async throws {
        try withLibraryRoot { root in
            let bundled = root.deletingLastPathComponent().appendingPathComponent("lectures", isDirectory: true)
            try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: false)
            let courseID = UUID()
            let bundledID = UUID()
            let runtimeID = UUID()
            let duplicateID = UUID()
            let package = try writePackage(in: bundled, id: bundledID, title: "First", course: (courseID, "Physics", 2))
            try writePackage(in: bundled, id: duplicateID, title: "Bundle Duplicate", course: (courseID, "Physics", 1))
            try writePackage(in: bundled, title: "Bundled Music")
            try writePackage(in: root, id: runtimeID, title: "Second", course: (courseID, "Physics", 7))
            try writePackage(in: root, id: duplicateID, title: "Third", course: (courseID, "Physics", 10))
            try writePackage(in: root, title: "Runtime Music")

            let library = LibraryStore(libraryRoot: root, bundledLecturesRoot: bundled) { [] }
            let course = try XCTUnwrap(library.courses.first)
            XCTAssertEqual(library.courses.map(\.id), [courseID])
            XCTAssertEqual(course.tracks.map(\.title), ["First", "Second", "Third"])
            XCTAssertEqual(
                course.tracks.map(\.savedReference),
                [.runtime(id: bundledID), .runtime(id: runtimeID), .runtime(id: duplicateID)]
            )
            XCTAssertEqual(course.tracks.first?.url, package.appendingPathComponent("audio.m4a"))
            XCTAssertNil(library.runtimeLibrary?.item(id: bundledID))
            XCTAssertEqual(library.tracks.map(\.title), ["Runtime Music"])
        }
    }

    func testStoreExposesBundledLecturesWhenRuntimeStorageIsUnavailable() async throws {
        try withLibraryRoot { root in
            let bundled = root.deletingLastPathComponent().appendingPathComponent("lectures", isDirectory: true)
            let invalidRoot = root.appendingPathComponent("not-a-directory")
            try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: false)
            try Data([0]).write(to: invalidRoot)
            let lectureID = UUID()
            try writePackage(in: bundled, id: lectureID, title: "First", course: (UUID(), "Physics", 1))

            let runtimeRoots: [URL?] = [nil, invalidRoot]
            for runtimeRoot in runtimeRoots {
                let library = LibraryStore(libraryRoot: runtimeRoot, bundledLecturesRoot: bundled) { [] }
                XCTAssertEqual(library.courses.first?.tracks.map(\.savedReference), [.runtime(id: lectureID)])
                XCTAssertTrue(library.tracks.isEmpty)
            }
        }
    }

    func testInstallAndRemovePublishTheExistingLibraryStoreSnapshot() async throws {
        try withLibraryRoot { root in
            let library = LibraryStore(runtimeLibrary: RuntimeLibrary(root: root))
            let source = root.deletingLastPathComponent().appendingPathComponent("source.m4a")
            let artwork = source.deletingPathExtension().appendingPathExtension("jpg")
            try Data([0]).write(to: source)
            try Data([1]).write(to: artwork)

            let musicID = UUID()
            try library.install(
                id: musicID, manifest: manifest(title: "Piano", artwork: "cover.jpg"), audioURL: source, artworkURL: artwork)
            let track = try XCTUnwrap(library.tracks.first)
            XCTAssertEqual(track.savedReference, .runtime(id: musicID))
            XCTAssertEqual(try Data(contentsOf: track.url), Data([0]))
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(track.artworkURL)), Data([1]))

            let courseID = UUID()
            let firstID = UUID()
            let secondID = UUID()
            let first = RuntimeLibrary.CourseMembership(id: courseID, title: "Course", position: 1)
            let second = RuntimeLibrary.CourseMembership(id: courseID, title: "Course", position: 2)
            try library.install(id: secondID, manifest: manifest(title: "Later", course: second), audioURL: source)
            try library.install(id: firstID, manifest: manifest(title: "Earlier", course: first), audioURL: source)
            XCTAssertEqual(library.courses.first?.tracks.map(\.title), ["Earlier", "Later"])
            XCTAssertEqual(library.courses.first?.tracks.first?.courseID, courseID)
            XCTAssertEqual(library.tracks, [track])

            try library.remove(id: musicID)
            try library.remove(id: musicID)
            try library.remove(id: firstID)
            XCTAssertTrue(library.tracks.isEmpty)
            XCTAssertFalse(FileManager.default.fileExists(atPath: track.url.path))
            XCTAssertEqual(library.courses.first?.tracks.map(\.savedReference), [.runtime(id: secondID)])
            XCTAssertEqual(try Data(contentsOf: source), Data([0]))
            XCTAssertEqual(try Data(contentsOf: artwork), Data([1]))
        }
    }

    func testFailedInstallLeavesNoPartialPackageOrReplacement() async throws {
        try withLibraryRoot { root in
            let library = LibraryStore(runtimeLibrary: RuntimeLibrary(root: root))
            let source = root.deletingLastPathComponent().appendingPathComponent("source.m4a")
            try Data([0]).write(to: source)

            let missingArtwork = source.deletingPathExtension().appendingPathExtension("jpg")
            XCTAssertThrowsError(
                try library.install(
                    id: UUID(), manifest: manifest(title: "Incomplete", artwork: "cover.jpg"), audioURL: source,
                    artworkURL: missingArtwork
                ))
            XCTAssertTrue(library.tracks.isEmpty)
            XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)

            let id = UUID()
            try library.install(id: id, manifest: manifest(title: "Original"), audioURL: source)
            let original = try XCTUnwrap(library.tracks.first)
            try Data([1]).write(to: source)
            XCTAssertThrowsError(try library.install(id: id, manifest: manifest(title: "Replacement"), audioURL: source)) {
                XCTAssertEqual($0 as? RuntimeLibrary.MutationError, .itemAlreadyExists)
            }
            library.reload()
            XCTAssertEqual(library.tracks.map(\.title), ["Original"])
            XCTAssertEqual(try Data(contentsOf: original.url), Data([0]))
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [RuntimeLibrary.packageName(for: id)])
        }
    }

    func testStartupDiscardsOnlyAbandonedWriterStages() async throws {
        try withLibraryRoot { root in
            let files = FileManager.default
            let missingProcessID = Int32.max
            let ownProcessID = ProcessInfo.processInfo.processIdentifier
            func stagePath(owner: Int32) -> URL {
                root.appendingPathComponent(".item-staging-\(owner)-\(UUID().uuidString)")
            }

            let installStage = stagePath(owner: missingProcessID)
            let removeStage = stagePath(owner: missingProcessID)
            let activeStage = stagePath(owner: ownProcessID)
            let unrelatedDirectory = root.appendingPathComponent(".item-staging-\(missingProcessID)-other")
            for directory in [installStage, removeStage, activeStage, unrelatedDirectory] {
                try files.createDirectory(at: directory, withIntermediateDirectories: false)
            }
            try writePackage(in: installStage, files: [])
            try writePackage(in: removeStage)
            let keep = try writePackage(in: root, title: "Visible")
            let regularFile = stagePath(owner: missingProcessID)
            try Data([0]).write(to: regularFile)
            let symlink = stagePath(owner: missingProcessID)
            try files.createSymbolicLink(at: symlink, withDestinationURL: keep)

            let library = LibraryStore(libraryRoot: root) { [] }
            XCTAssertEqual(library.tracks.map(\.title), ["Visible"])
            XCTAssertFalse(files.fileExists(atPath: installStage.path))
            XCTAssertFalse(files.fileExists(atPath: removeStage.path))
            for untouched in [activeStage, unrelatedDirectory, regularFile, symlink, keep] {
                XCTAssertTrue(files.fileExists(atPath: untouched.path))
            }
        }
    }

    func testIdentitiesSurviveRelocationAndIdenticalFilenames() async throws {
        try withLibraryRoot { root in
            let firstID = UUID()
            let secondID = UUID()
            try writePackage(in: root, id: firstID)
            try writePackage(in: root, id: secondID)
            let original = try RuntimeLibrary(root: root).scan().music

            let moved = root.deletingLastPathComponent().appendingPathComponent("Moved", isDirectory: true)
            try FileManager.default.moveItem(at: root, to: moved)
            let relocated = try RuntimeLibrary(root: moved).scan().music

            XCTAssertEqual(Set(relocated.map(\.id)), [firstID, secondID])
            XCTAssertEqual(relocated.map(\.id), original.map(\.id))
            XCTAssertEqual(relocated.map(\.audioURL.lastPathComponent), ["audio.m4a", "audio.m4a"])
            XCTAssertNotEqual(relocated.map(\.audioURL), original.map(\.audioURL))
            XCTAssertTrue(relocated.allSatisfy { FileManager.default.fileExists(atPath: $0.audioURL.path) })
            XCTAssertTrue(try RuntimeLibrary(root: root).scan().music.isEmpty)
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        }
    }

    func testScanIgnoresIncompleteHiddenAndUnsupportedPackages() async throws {
        try withLibraryRoot { root in
            let library = RuntimeLibrary(root: root)
            let incompleteID = UUID()
            let incomplete = try writePackage(in: root, id: incompleteID, files: [])
            let stagedID = UUID()
            let staged = try writePackage(in: root, id: stagedID)
            let staging = root.appendingPathComponent(".staging", isDirectory: true)
            try FileManager.default.moveItem(at: staged, to: staging)
            try writePackage(in: root, fields: ["version": 2])
            try writePackage(in: root, fields: ["collection": "lectures"])
            try writePackage(in: root, course: (UUID(), "Physics", 0))
            try writePackage(in: root, course: (UUID(), "Physics", 1), fields: ["bundledFilename": "audio.m4a"])
            try writePackage(in: root, fields: ["bundledFilename": "../audio.m4a"])
            let corrupt = try writePackage(in: root)
            try Data("bad metadata".utf8).write(to: corrupt.appendingPathComponent("item.json"))

            let empty = try library.scan()
            XCTAssertTrue(empty.music.isEmpty)
            XCTAssertTrue(empty.courses.isEmpty)

            try Data([0]).write(to: incomplete.appendingPathComponent("audio.m4a"))
            try FileManager.default.moveItem(at: staging, to: staged)
            XCTAssertEqual(Set(try library.scan().music.map(\.id)), [incompleteID, stagedID])
        }
    }

    func testScanRejectsPathTraversalSymlinksAndDirectoriesInPlaceOfMedia() async throws {
        try withLibraryRoot { root in
            let outside = root.deletingLastPathComponent()
            let outsideMedia = outside.appendingPathComponent("audio.m4a")
            try Data([0]).write(to: outsideMedia)
            try writePackage(in: root, fields: ["audio": "../../audio.m4a"], files: [])
            try writePackage(in: root, fields: ["audio": outsideMedia.path], files: [])

            let linkedAudioPackage = try writePackage(in: root, files: [])
            try FileManager.default.createSymbolicLink(
                at: linkedAudioPackage.appendingPathComponent("audio.m4a"),
                withDestinationURL: outsideMedia
            )

            let directoryAudioPackage = try writePackage(in: root, files: [])
            try FileManager.default.createDirectory(
                at: directoryAudioPackage.appendingPathComponent("audio.m4a", isDirectory: true),
                withIntermediateDirectories: false
            )

            let linkedPackage = try writePackage(in: outside)
            try FileManager.default.createSymbolicLink(
                at: root.appendingPathComponent(linkedPackage.lastPathComponent),
                withDestinationURL: linkedPackage
            )

            let linkedManifestPackage = try writePackage(in: root)
            let manifestURL = linkedManifestPackage.appendingPathComponent("item.json")
            try FileManager.default.removeItem(at: manifestURL)
            try FileManager.default.createSymbolicLink(
                at: manifestURL,
                withDestinationURL: linkedPackage.appendingPathComponent("item.json")
            )

            let id = UUID()
            try writePackage(in: root, id: id, fields: ["artwork": "../../cover.jpg"])
            try Data([0]).write(to: outside.appendingPathComponent("cover.jpg"))

            let music = try RuntimeLibrary(root: root).scan().music
            XCTAssertEqual(music.map(\.id), [id])
            XCTAssertNil(music.first?.artworkURL)
        }
    }

    private func withLibraryRoot(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let root = directory.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(root)
    }

    private func manifest(title: String, course: RuntimeLibrary.CourseMembership? = nil, artwork: String? = nil) -> RuntimeLibrary.Manifest
    {
        RuntimeLibrary.Manifest(
            version: 1,
            collection: course == nil ? .music : .lectures,
            title: title,
            audio: "audio.m4a",
            artwork: artwork,
            course: course,
            bundledFilename: nil
        )
    }

    @discardableResult
    private func writePackage(
        in root: URL,
        id: UUID = UUID(),
        title: String = "An item",
        course: (id: UUID, title: String, position: Int)? = nil,
        fields: [String: Any] = [:],
        files: [String] = ["audio.m4a"]
    ) throws -> URL {
        let directory = root.appendingPathComponent(id.uuidString.lowercased(), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        var manifest: [String: Any] = [
            "version": 1,
            "title": title,
            "collection": "music",
            "audio": "audio.m4a",
        ]
        if let course {
            manifest["collection"] = "lectures"
            manifest["course"] = ["id": course.id.uuidString, "title": course.title, "position": course.position]
        }
        manifest.merge(fields) { _, override in override }
        try JSONSerialization.data(withJSONObject: manifest).write(to: directory.appendingPathComponent("item.json"))
        for file in files {
            try Data([0]).write(to: directory.appendingPathComponent(file))
        }
        return directory
    }
}
