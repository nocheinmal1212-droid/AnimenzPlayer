import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class TransferMediaPullTests: XCTestCase {
    func testPullPreservesMusicArtworkAndCourseOrderAndSkipsExistingItems() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let courseID = UUID()
        let music = try fixture.source(1, title: "Prelude", artwork: true)
        let later = try fixture.source(
            2, title: "A Later Lesson", course: .init(id: courseID, title: "Physics", position: 2))
        let earlier = try fixture.source(
            3, title: "First Lesson", course: .init(id: courseID, title: "Physics", position: 1))
        let sources = [music, later, earlier]
        let page = sources.map(\.descriptor.id)
        let transport = FixtureTransport(sources: sources, pages: [page, page])
        let pull = transport.pull(into: fixture.phone)
        let observer = InstallObserver()

        try await pull.run { observer.didInstall() }

        let snapshot = try fixture.phone.scan()
        let track = try XCTUnwrap(snapshot.music.first)
        XCTAssertEqual(track.id, music.descriptor.id)
        XCTAssertEqual(track.title, "Prelude")
        XCTAssertEqual(try Data(contentsOf: track.audioURL), Fixture.audio)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(track.artworkURL)), Fixture.artwork)
        XCTAssertEqual(snapshot.courses.map(\.id), [courseID])
        XCTAssertEqual(snapshot.courses.first?.title, "Physics")
        XCTAssertEqual(snapshot.courses.first?.items.map(\.id), [earlier.descriptor.id, later.descriptor.id])
        XCTAssertEqual(observer.count, 3)
        let initialEvents = await transport.events
        XCTAssertEqual(
            initialEvents,
            [
                .catalog(after: nil), .descriptor(music.descriptor.id),
                .download(music.descriptor.id, artwork: false), .download(music.descriptor.id, artwork: true),
                .descriptor(later.descriptor.id), .download(later.descriptor.id, artwork: false),
                .descriptor(earlier.descriptor.id), .download(earlier.descriptor.id, artwork: false),
            ])

        try await pull.run { observer.didInstall() }

        let retryEvents = await transport.events
        XCTAssertEqual(retryEvents, initialEvents + [.catalog(after: nil)])
        XCTAssertEqual(observer.count, 3)
        XCTAssertEqual(try fixture.installedPackageNames(), Set(page.map(RuntimeLibrary.packageName(for:))))
    }

    func testInterruptedArtworkLeavesCompletedLessonAndRetryFetchesOnlyMissingLesson() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let courseID = UUID()
        let first = try fixture.source(1, course: .init(id: courseID, title: "Physics", position: 1))
        let second = try fixture.source(2, course: .init(id: courseID, title: "Physics", position: 2), artwork: true)
        let page = [first.descriptor.id, second.descriptor.id]
        let transport = FixtureTransport(sources: [first, second], pages: [page, page], interruptArtwork: second.descriptor.id)
        let pull = transport.pull(into: fixture.phone)
        let observer = InstallObserver()

        do {
            try await pull.run { observer.didInstall() }
            XCTFail("The artwork download should fail")
        } catch {
            XCTAssertEqual(error as? FixtureError, .interrupted)
        }
        XCTAssertEqual(observer.count, 1)
        XCTAssertEqual(try fixture.phone.scan().courses.first?.items.map(\.id), [first.descriptor.id])
        XCTAssertEqual(try fixture.installedPackageNames(), [RuntimeLibrary.packageName(for: first.descriptor.id)])
        let interruptedEvents = await transport.events

        try await pull.run { observer.didInstall() }

        XCTAssertEqual(observer.count, 2)
        XCTAssertEqual(try fixture.phone.scan().courses.first?.items.map(\.id), page)
        XCTAssertEqual(try fixture.installedPackageNames(), Set(page.map(RuntimeLibrary.packageName(for:))))
        let retryEvents = await transport.events
        XCTAssertEqual(
            retryEvents,
            interruptedEvents + [
                .catalog(after: nil), .descriptor(second.descriptor.id),
                .download(second.descriptor.id, artwork: false), .download(second.descriptor.id, artwork: true),
            ])
    }

    func testCancellationAfterDownloadCleansStageWithoutPublishing() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let item = try fixture.source(1).descriptor
        let waiting = AsyncStream<Void>.makeStream()
        let finished = AsyncStream<Void>.makeStream()
        let pull = TransferMediaPull(
            library: fixture.phone,
            catalog: { _ in [item.id] },
            descriptor: { _ in item },
            download: { _, _, destination, _ in
                try Fixture.audio.write(to: destination)
                waiting.continuation.yield(())
                for await _ in finished.stream { break }
            }
        )
        let observer = InstallObserver()
        let task = Task {
            defer { waiting.continuation.finish() }
            try await pull.run { observer.didInstall() }
        }
        var progress = waiting.stream.makeAsyncIterator()
        let downloadStarted: Void? = await progress.next()
        XCTAssertNotNil(downloadStarted)
        task.cancel()
        finished.continuation.finish()
        do {
            try await task.value
            XCTFail("Cancellation should prevent publishing the completed download")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
        XCTAssertEqual(observer.count, 0)
        XCTAssertTrue(try fixture.phone.scan().music.isEmpty)
        XCTAssertTrue(try fixture.installedPackageNames().isEmpty)
    }

    func testUnavailableItemLeavesLaterItemsPlayableAndReportsAnIncompletePull() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.source(1).descriptor
        let second = try fixture.source(2).descriptor
        let pull = TransferMediaPull(
            library: fixture.phone,
            catalog: { _ in [first.id, second.id] },
            descriptor: { $0 == first.id ? first : second },
            download: { id, _, destination, _ in
                if id == first.id { throw TransferMediaProtocol.Failure.itemUnavailable }
                try Fixture.audio.write(to: destination)
            }
        )
        let observer = InstallObserver()

        do {
            try await pull.run { observer.didInstall() }
            XCTFail("The unavailable item must leave the pull incomplete")
        } catch {
            XCTAssertEqual(error as? TransferMediaPull.PullError, .incomplete)
        }
        XCTAssertEqual(observer.count, 1)
        XCTAssertEqual(try fixture.phone.scan().music.map(\.id), [second.id])
        XCTAssertEqual(try fixture.installedPackageNames(), [RuntimeLibrary.packageName(for: second.id)])
    }

    func testRejectsMalformedIDsAndChecksCursorAcrossPages() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let limit = TransferMediaProtocol.pageSize
        let ids = (1...limit + 1).map(Fixture.id)
        for page in [ids, [ids[1], ids[0]], [ids[0], ids[0]]] {
            let transport = FixtureTransport(sources: [], pages: [page])
            await assertInvalidCatalog(transport.pull(into: fixture.phone))
            let events = await transport.events
            XCTAssertEqual(events, [.catalog(after: nil)])
        }

        let fullPage = Array(ids.prefix(limit))
        let missing = try fixture.source(limit + 1)
        for id in fullPage {
            try fixture.phone.install(id: id, manifest: missing.descriptor.manifest, audioURL: missing.audioURL, artworkURL: nil)
        }
        let transport = FixtureTransport(
            sources: [missing], pages: [fullPage, [try XCTUnwrap(fullPage.last)], fullPage, [missing.descriptor.id]])
        let pull = transport.pull(into: fixture.phone)

        await assertInvalidCatalog(pull)
        let observer = InstallObserver()
        try await pull.run { observer.didInstall() }

        let events = await transport.events
        XCTAssertEqual(
            events,
            [
                .catalog(after: nil), .catalog(after: fullPage.last), .catalog(after: nil), .catalog(after: fullPage.last),
                .descriptor(missing.descriptor.id), .download(missing.descriptor.id, artwork: false),
            ])
        XCTAssertEqual(observer.count, 1)
        XCTAssertEqual(try fixture.phone.scan().music.count, ids.count)
    }

    func testRejectsMismatchedOrInvalidDescriptorBeforeDownloading() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.source(1).descriptor
        let mismatchedID = RuntimeLibrary.TransferDescriptor(
            version: source.version, id: Fixture.id(2), manifest: source.manifest, audio: source.audio, artwork: nil)
        let invalidVersion = RuntimeLibrary.TransferDescriptor(
            version: source.version + 1, id: source.id, manifest: source.manifest, audio: source.audio, artwork: nil)

        for item in [mismatchedID, invalidVersion] {
            let pull = TransferMediaPull(
                library: fixture.phone,
                catalog: { _ in [source.id] },
                descriptor: { _ in item },
                download: { _, _, _, _ in throw FixtureError.unexpectedRequest }
            )
            do {
                try await pull.run { XCTFail("Invalid descriptors must never publish") }
                XCTFail("Invalid descriptors must fail before downloading")
            } catch {
                XCTAssertEqual(error as? RuntimeLibrary.TransferError, .invalidDescriptor)
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.phone.root.path))
    }

    private func assertInvalidCatalog(_ pull: TransferMediaPull) async {
        do {
            try await pull.run { XCTFail("Malformed catalog pages must not publish") }
            XCTFail("Expected an invalid catalog error")
        } catch {
            XCTAssertEqual(error as? TransferMediaPull.PullError, .invalidCatalog)
        }
    }
}

private enum FixtureError: Error, Equatable {
    case interrupted
    case unexpectedRequest
}

@MainActor
private final class InstallObserver {
    private(set) var count = 0
    func didInstall() { count += 1 }
}

private struct Fixture {
    static let audio = Data([1, 2, 3])
    static let artwork = Data([4, 5])

    let phone: RuntimeLibrary
    private let directory: URL
    private let mac: RuntimeLibrary

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        mac = RuntimeLibrary(root: directory.appendingPathComponent("Mac", isDirectory: true))
        phone = RuntimeLibrary(root: directory.appendingPathComponent("iPhone", isDirectory: true))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.audio.write(to: directory.appendingPathComponent("audio.m4a"))
        try Self.artwork.write(to: directory.appendingPathComponent("cover.jpg"))
    }

    static func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", number))!
    }

    func source(_ number: Int, title: String = "An item", course: RuntimeLibrary.CourseMembership? = nil, artwork: Bool = false) throws
        -> RuntimeLibrary.TransferSource
    {
        let manifest = RuntimeLibrary.Manifest(
            version: 1, collection: course == nil ? .music : .lectures, title: title,
            audio: "audio.m4a", artwork: artwork ? "cover.jpg" : nil, course: course, bundledFilename: nil
        )
        let id = Self.id(number)
        try mac.install(
            id: id, manifest: manifest, audioURL: directory.appendingPathComponent(manifest.audio),
            artworkURL: manifest.artwork.map { directory.appendingPathComponent($0) }
        )
        return try mac.exportForTransfer(id: id)
    }

    func installedPackageNames() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: phone.root.path))
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }
}

private actor FixtureTransport {
    enum Event: Equatable, Sendable {
        case catalog(after: UUID?)
        case descriptor(UUID)
        case download(UUID, artwork: Bool)
    }

    private let sources: [UUID: RuntimeLibrary.TransferSource]
    private var pages: [[UUID]]
    private var interruptArtwork: UUID?
    private(set) var events: [Event] = []

    init(sources: [RuntimeLibrary.TransferSource], pages: [[UUID]], interruptArtwork: UUID? = nil) {
        self.sources = Dictionary(uniqueKeysWithValues: sources.map { ($0.descriptor.id, $0) })
        self.pages = pages
        self.interruptArtwork = interruptArtwork
    }

    nonisolated func pull(into library: RuntimeLibrary) -> TransferMediaPull {
        TransferMediaPull(
            library: library,
            catalog: { try await self.catalog(after: $0) },
            descriptor: { try await self.descriptor(id: $0) },
            download: { id, artwork, destination, bytes in
                try await self.download(id: id, artwork: artwork, destination: destination, bytes: bytes)
            }
        )
    }

    private func catalog(after cursor: UUID?) throws -> [UUID] {
        events.append(.catalog(after: cursor))
        guard !pages.isEmpty else { throw FixtureError.unexpectedRequest }
        return pages.removeFirst()
    }

    private func descriptor(id: UUID) throws -> RuntimeLibrary.TransferDescriptor {
        events.append(.descriptor(id))
        guard let item = sources[id] else { throw FixtureError.unexpectedRequest }
        return item.descriptor
    }

    private func download(id: UUID, artwork: Bool, destination: URL, bytes: UInt64) throws {
        events.append(.download(id, artwork: artwork))
        guard let item = sources[id],
            let source = artwork ? item.artworkURL : item.audioURL,
            bytes == (artwork ? item.descriptor.artwork?.byteCount : item.descriptor.audio.byteCount),
            !FileManager.default.fileExists(atPath: destination.path)
        else { throw FixtureError.unexpectedRequest }
        if artwork, interruptArtwork == id {
            interruptArtwork = nil
            try Data([0]).write(to: destination)
            throw FixtureError.interrupted
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }
}
