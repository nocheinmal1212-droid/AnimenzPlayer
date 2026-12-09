import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class LibraryTransferTests: XCTestCase {
    private let audio = Data([1, 2, 3, 4])
    private let artwork = Data([5, 6, 7])

    func testDescriptorRoundTripPreservesMusicArtworkAndLectureOrder() async throws {
        try withLibraries { mac, phone, directory in
            let courseID = UUID()
            let later = RuntimeLibrary.CourseMembership(id: courseID, title: "Physics", position: 9)
            let earlier = RuntimeLibrary.CourseMembership(id: courseID, title: "Physics", position: 3)
            let musicID = try install("Piano", in: mac, from: directory)
            let laterID = try install("A Later Lecture", in: mac, from: directory, course: later)
            let earlierID = try install("Z First Lecture", in: mac, from: directory, course: earlier)

            let items: [(UUID, Int?)] = [(musicID, nil), (laterID, later.position), (earlierID, earlier.position)]
            for (id, position) in items {
                let source = try mac.exportForTransfer(id: id)
                let encoded = try JSONEncoder().encode(source.descriptor)
                let decoded = try JSONDecoder().decode(RuntimeLibrary.TransferDescriptor.self, from: encoded)
                XCTAssertEqual(decoded.id, id)
                XCTAssertEqual(decoded.manifest.course?.position, position)
                XCTAssertEqual(
                    try phone.receiveTransfer(decoded, audioURL: source.audioURL, artworkURL: source.artworkURL),
                    .installed
                )
            }

            let snapshot = try phone.scan()
            XCTAssertEqual(snapshot.music.map(\.id), [musicID])
            let music = try XCTUnwrap(snapshot.music.first)
            XCTAssertEqual(music.title, "Piano")
            XCTAssertEqual(try Data(contentsOf: music.audioURL), audio)
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(music.artworkURL)), artwork)
            XCTAssertEqual(snapshot.courses.map(\.id), [courseID])
            XCTAssertEqual(snapshot.courses.first?.title, "Physics")
            XCTAssertEqual(snapshot.courses.first?.items.map(\.id), [earlierID, laterID])
        }
    }

    func testRetrySkipsSourceReadsAndPreservesInstalledItem() async throws {
        try withLibraries { mac, phone, directory in
            let id = try install("Original", in: mac, from: directory)
            let source = try mac.exportForTransfer(id: id)
            XCTAssertEqual(
                try phone.receiveTransfer(source.descriptor, audioURL: source.audioURL, artworkURL: source.artworkURL),
                .installed
            )
            let installed = try XCTUnwrap(phone.item(id: id))
            try mac.remove(id: id)

            XCTAssertEqual(
                try phone.receiveTransfer(source.descriptor, audioURL: source.audioURL, artworkURL: source.artworkURL),
                .alreadyPresent
            )

            try Data(repeating: 0, count: audio.count).write(to: directory.appendingPathComponent("audio.m4a"))
            _ = try install("Original", id: id, in: mac, from: directory)
            let conflict = try mac.exportForTransfer(id: id)
            XCTAssertThrowsError(
                try phone.receiveTransfer(conflict.descriptor, audioURL: conflict.audioURL, artworkURL: conflict.artworkURL)
            ) {
                XCTAssertEqual($0 as? RuntimeLibrary.MutationError, .itemAlreadyExists)
            }

            XCTAssertEqual(try phone.scan().music, [installed])
            XCTAssertEqual(try Data(contentsOf: installed.audioURL), audio)
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(installed.artworkURL)), artwork)
        }
    }

    func testDamagedMediaNeverPublishesAndCanBeRetried() async throws {
        try withLibraries { mac, phone, directory in
            let id = try install("Piano", in: mac, from: directory)
            let source = try mac.exportForTransfer(id: id)
            let damagedAudio = directory.appendingPathComponent("damaged.m4a")
            let damagedArtwork = directory.appendingPathComponent("damaged.jpg")
            @MainActor func assertRejected(audioURL: URL, artworkURL: URL?) throws {
                XCTAssertThrowsError(try phone.receiveTransfer(source.descriptor, audioURL: audioURL, artworkURL: artworkURL)) {
                    XCTAssertEqual($0 as? RuntimeLibrary.TransferError, .damagedMedia)
                }
                XCTAssertTrue(try phone.scan().music.isEmpty)
            }

            try Data(audio.dropLast()).write(to: damagedAudio)
            try assertRejected(audioURL: damagedAudio, artworkURL: source.artworkURL)
            try Data(repeating: 0, count: audio.count).write(to: damagedAudio)
            try assertRejected(audioURL: damagedAudio, artworkURL: source.artworkURL)
            try Data(repeating: 0, count: artwork.count).write(to: damagedArtwork)
            try assertRejected(audioURL: source.audioURL, artworkURL: damagedArtwork)

            XCTAssertEqual(
                try phone.receiveTransfer(source.descriptor, audioURL: source.audioURL, artworkURL: source.artworkURL),
                .installed
            )
            XCTAssertEqual(try phone.scan().music.map(\.id), [id])
        }
    }

    func testBundledAndUnknownItemsAreUnavailableForTransfer() async throws {
        try withLibraries { mac, _, directory in
            let bundle = directory.appendingPathComponent("Legacy.app", isDirectory: true)
            try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: false)
            let bundled = bundle.appendingPathComponent("001 - Prelude.m4a")
            try audio.write(to: bundled)
            _ = try BundledMusicMigration(root: mac.root).run(tracks: [Track(url: bundled)])
            let migrated = try XCTUnwrap(mac.scan().music.first)

            for id in [migrated.id, UUID()] {
                XCTAssertThrowsError(try mac.exportForTransfer(id: id)) {
                    XCTAssertEqual($0 as? RuntimeLibrary.TransferError, .unavailableItem)
                }
            }
        }
    }

    func testUnsupportedDescriptorAndNonRegularSourceLeaveNoItem() async throws {
        try withLibraries { mac, phone, directory in
            let id = try install("Piano", in: mac, from: directory)
            let source = try mac.exportForTransfer(id: id)
            let descriptor = source.descriptor
            let unsupported = RuntimeLibrary.TransferDescriptor(
                version: descriptor.version + 1, id: id, manifest: descriptor.manifest,
                audio: descriptor.audio, artwork: descriptor.artwork
            )
            XCTAssertThrowsError(try phone.receiveTransfer(unsupported, audioURL: source.audioURL, artworkURL: source.artworkURL)) {
                XCTAssertEqual($0 as? RuntimeLibrary.TransferError, .invalidDescriptor)
            }

            let symlink = directory.appendingPathComponent("linked.m4a")
            try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: source.audioURL)
            for invalidSource in [directory, symlink] {
                XCTAssertThrowsError(try phone.receiveTransfer(descriptor, audioURL: invalidSource, artworkURL: source.artworkURL)) {
                    XCTAssertEqual($0 as? RuntimeLibrary.MutationError, .invalidPackage)
                }
            }
            XCTAssertNil(phone.item(id: id))
        }
    }

    private func withLibraries(_ body: (RuntimeLibrary, RuntimeLibrary, URL) throws -> Void) throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: directory) }
        try audio.write(to: directory.appendingPathComponent("audio.m4a"))
        try artwork.write(to: directory.appendingPathComponent("cover.jpg"))
        let mac = RuntimeLibrary(root: directory.appendingPathComponent("Mac", isDirectory: true))
        let phone = RuntimeLibrary(root: directory.appendingPathComponent("Phone", isDirectory: true))
        try body(mac, phone, directory)
    }

    private func install(
        _ title: String, id: UUID = UUID(), in library: RuntimeLibrary, from directory: URL,
        course: RuntimeLibrary.CourseMembership? = nil
    ) throws -> UUID {
        let audioURL = directory.appendingPathComponent("audio.m4a")
        let artworkURL = course == nil ? directory.appendingPathComponent("cover.jpg") : nil
        let manifest = RuntimeLibrary.Manifest(
            version: 1, collection: course == nil ? .music : .lectures, title: title,
            audio: audioURL.lastPathComponent, artwork: artworkURL?.lastPathComponent, course: course, bundledFilename: nil
        )
        try library.install(id: id, manifest: manifest, audioURL: audioURL, artworkURL: artworkURL)
        return id
    }
}
