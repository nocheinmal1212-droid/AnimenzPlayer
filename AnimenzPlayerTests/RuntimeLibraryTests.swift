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
