import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class LecturePlaybackTests: XCTestCase {
    func testLectureQueueUsesCourseOrderWithMusicPreferencesEnabled() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        try fixture.installLecture("Different Course", position: 1, courseID: UUID())
        let (player, engine) = makePlayer(fixture)
        player.isShuffled = true
        player.repeatMode = .one

        player.playLecture(course.tracks[0], in: course)
        await player.playbackTask?.value
        engine.simulateFinish()
        await player.playbackTask?.value

        XCTAssertEqual(engine.loadedURLs, course.tracks.map(\.url))
        XCTAssertEqual(player.currentTrack, course.tracks[1])
        XCTAssertEqual(player.lectureStatus(for: course.tracks[0]), .finished)
        XCTAssertTrue(player.recentlyPlayedTracks.isEmpty)

        engine.simulateFinish()
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(engine.loadedURLs, course.tracks.map(\.url))
        XCTAssertTrue(player.isShuffled)
        XCTAssertEqual(player.repeatMode, .one)
    }

    func testLectureResumesAfterSwitchingTracksAndRelaunch() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        let (player, engine) = makePlayer(fixture)
        let first = course.tracks[0]
        player.playLecture(first, in: course)
        await player.playbackTask?.value
        engine.simulateTimeTick(0.5)
        XCTAssertEqual(player.lectureStatus(for: first), .inProgress)
        engine.simulateTimeTick(18)

        player.next()
        await player.playbackTask?.value
        player.playLecture(first, in: course)
        await player.playbackTask?.value
        player.flushPendingState()
        XCTAssertEqual(engine.seekTargets, [18])

        let (restored, restoredEngine) = makePlayer(fixture)
        await restored.playbackTask?.value
        XCTAssertEqual(restored.currentScope, .course(id: course.id, title: course.title))
        XCTAssertEqual(restored.currentTrack, first)
        XCTAssertEqual(restoredEngine.seekTargets, [18])
        XCTAssertFalse(restored.isPlaying)
        XCTAssertEqual(restored.lectureStatus(for: first), .inProgress)
    }

    func testFinishingLectureKeepsReplayPositionAtStartAcrossFlush() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        let last = course.tracks[1]
        let (player, engine) = makePlayer(fixture)
        player.playLecture(last, in: course)
        await player.playbackTask?.value
        engine.simulateTimeTick(engine.duration)
        engine.simulateFinish()
        engine.simulateTimeTick(engine.duration)
        player.flushPendingState()

        let (restored, restoredEngine) = makePlayer(fixture)
        await restored.playbackTask?.value
        XCTAssertEqual(restored.lectureStatus(for: last), .finished)
        XCTAssertEqual(restoredEngine.seekTargets, [0])

        player.togglePlayPause()
        await player.playbackTask?.value
        XCTAssertEqual(engine.loadedURLs, [last.url, last.url])
        XCTAssertEqual(player.progress, 0)
        XCTAssertEqual(player.lectureStatus(for: last), .finished)
    }

    private struct Fixture {
        let directory: URL
        let state: URL
        let library: LibraryStore
        let media: URL

        @MainActor
        func installLecture(_ title: String, position: Int, courseID: UUID) throws {
            try library.install(
                id: UUID(),
                manifest: RuntimeLibrary.Manifest(
                    version: 1,
                    collection: .lectures,
                    title: title,
                    audio: "audio.m4a",
                    artwork: nil,
                    course: .init(id: courseID, title: "Test Course", position: position),
                    bundledFilename: nil
                ),
                audioURL: media
            )
        }
    }

    private func makeFixture() throws -> Fixture {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let media = directory.appendingPathComponent("fixture.m4a")
        try Data([0]).write(to: media)
        return Fixture(
            directory: directory,
            state: directory.appendingPathComponent("player-state.json"),
            library: LibraryStore(runtimeLibrary: RuntimeLibrary(root: directory.appendingPathComponent("Library"))),
            media: media
        )
    }

    private func installCourse(in fixture: Fixture) throws -> LibraryStore.Course {
        let id = UUID()
        try fixture.installLecture("Zebra", position: 1, courseID: id)
        try fixture.installLecture("Apple", position: 2, courseID: id)
        return try XCTUnwrap(fixture.library.courses.first)
    }

    private func makePlayer(_ fixture: Fixture) -> (PlayerViewModel, MockPlaybackEngine) {
        let engine = MockPlaybackEngine()
        let persistence = PersistenceStore(fileURL: fixture.state)
        return (PlayerViewModel(library: fixture.library, engine: engine, persistence: persistence), engine)
    }
}
