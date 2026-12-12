#if os(macOS)
import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class TransferMediaServerTests: XCTestCase {
    private typealias Wire = TransferMediaProtocol

    func testCatalogPagesInUUIDOrderAndOmitsIneligibleItems() async throws {
        try await withFixture { server, directory in
            let count = Wire.pageSize + 2
            let ids = (1...count).map { value in
                UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(value)))
            }
            for id in ids.reversed() {
                try install(id, server: server, directory: directory)
            }

            let bundle = directory.appendingPathComponent("Legacy.app", isDirectory: true)
            try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: false)
            let bundledAudio = bundle.appendingPathComponent("001 - Prelude.m4a")
            try Data([1]).write(to: bundledAudio)
            _ = try BundledMusicMigration(root: server.library.root).run(tracks: [Track(url: bundledAudio)])
            let bundledID = try XCTUnwrap(server.library.scan().music.first { $0.bundledFilename != nil }?.id)
            let emptyID = UUID()
            try install(emptyID, server: server, directory: directory)
            let empty = try XCTUnwrap(server.library.item(id: emptyID))
            try Data().write(to: empty.audioURL)

            let first = try await message(server, action: .catalog)
            XCTAssertEqual(first.status, .ok)
            XCTAssertEqual(first.ids, Array(ids.prefix(Wire.pageSize)))
            let second = try await message(server, action: .catalog, after: first.ids?.last)
            XCTAssertEqual(second.ids, Array(ids.suffix(2)))
            let final = try await message(server, action: .catalog, after: second.ids?.last)
            XCTAssertEqual(final.ids, [])

            let bundled = try await message(server, action: .descriptor, item: bundledID)
            XCTAssertEqual(bundled.status, .unavailable)
            let malformed = try await message(server, action: .catalog, item: ids.first)
            XCTAssertEqual(malformed.status, .rejected)
        }
    }

    func testMediaReplyOwnsAnOpenRegularFileAndRejectsSymlinks() async throws {
        try await withFixture { server, directory in
            let id = UUID()
            try install(id, server: server, directory: directory)

            let descriptor = try await message(server, action: .descriptor, item: id)
            XCTAssertEqual(descriptor.status, .ok)
            XCTAssertEqual(descriptor.descriptor?.audio.byteCount, 3)
            let artwork = try await message(server, action: .artwork, item: id)
            XCTAssertEqual(artwork.status, .unavailable)

            let reply = await server.respond(to: Wire.Request(credential: Data(), action: .audio, item: id))
            guard case .file(let file, let byteCount) = reply else { return XCTFail("Expected an open media file") }
            defer { try? file.close() }
            XCTAssertEqual(byteCount, 3)
            let item = try XCTUnwrap(server.library.item(id: id))
            try FileManager.default.removeItem(at: item.audioURL)
            try FileManager.default.createSymbolicLink(
                at: item.audioURL, withDestinationURL: directory.appendingPathComponent("source.m4a"))
            XCTAssertEqual(try file.readToEnd(), Data([1, 2, 3]))

            let replaced = try await message(server, action: .audio, item: id)
            XCTAssertEqual(replaced.status, .unavailable)
        }
    }

    private func withFixture(_ body: (TransferMediaServer, URL) async throws -> Void) async throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: directory) }
        try Data([1, 2, 3]).write(to: directory.appendingPathComponent("source.m4a"))
        let library = RuntimeLibrary(root: directory.appendingPathComponent("Library", isDirectory: true))
        try await body(TransferMediaServer(library: library), directory)
    }

    private func install(_ id: UUID, server: TransferMediaServer, directory: URL) throws {
        let manifest = RuntimeLibrary.Manifest(
            version: 1, collection: .music, title: "Fixture", audio: "audio.m4a", artwork: nil, course: nil, bundledFilename: nil
        )
        try server.library.install(id: id, manifest: manifest, audioURL: directory.appendingPathComponent("source.m4a"), artworkURL: nil)
    }

    private func message(
        _ server: TransferMediaServer, action: Wire.Request.Action, after: UUID? = nil, item: UUID? = nil
    ) async throws -> Wire.Response {
        let reply = await server.respond(to: Wire.Request(credential: Data(), action: action, after: after, item: item))
        guard case .message(let data) = reply else { throw UnexpectedFileReply() }
        return try JSONDecoder().decode(Wire.Response.self, from: data)
    }

    private struct UnexpectedFileReply: Error {}
}
#endif
