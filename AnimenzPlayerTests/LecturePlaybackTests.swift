import Foundation
import MediaPlayer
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

    func testLectureSpeedAppliesCourseOverridesAndResetsForMusic() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        let otherID = UUID()
        try fixture.installLecture("Other Lecture", position: 1, courseID: otherID)
        let otherCourse = try XCTUnwrap(fixture.library.courses.first { $0.id == otherID })
        let other = try XCTUnwrap(otherCourse.tracks.first)
        let musicID = UUID()
        try fixture.library.install(
            id: musicID,
            manifest: .init(
                version: 1, collection: .music, title: "Music", audio: "audio.m4a", artwork: nil, course: nil, bundledFilename: nil),
            audioURL: fixture.media
        )
        let music = try XCTUnwrap(fixture.library.tracks.first)
        let (player, engine) = makePlayer(fixture)

        player.setLectureDefaultSpeed(1.2)
        player.playLecture(course.tracks[0], in: course)
        await player.playbackTask?.value
        XCTAssertEqual(player.playbackRate, 1.2)
        XCTAssertEqual(engine.playbackRates, [1.2])

        player.togglePlayPause()
        let playCount = engine.playCallCount
        player.setCurrentLectureSpeedOverride(Double(Float(1.4)))
        player.setCurrentLectureSpeedOverride(1.45)
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(engine.playCallCount, playCount)
        XCTAssertEqual(player.currentLectureSpeedOverride, 1.4)
        XCTAssertEqual(engine.playbackRates.last, 1.4)

        player.setLectureDefaultSpeed(1.6)
        XCTAssertEqual(player.playbackRate, 1.4)
        player.next()
        await player.playbackTask?.value
        XCTAssertEqual(player.playbackRate, 1.4)
        player.setCurrentLectureSpeedOverride(nil)
        XCTAssertEqual(player.playbackRate, 1.6)
        player.setCurrentLectureSpeedOverride(1.4)

        player.playLecture(other, in: otherCourse)
        await player.playbackTask?.value
        XCTAssertNil(player.currentLectureSpeedOverride)
        XCTAssertEqual(player.playbackRate, 1.6)

        player.play(music)
        await player.playbackTask?.value
        XCTAssertEqual(player.playbackRate, 1.0)
        XCTAssertEqual(engine.playbackRates, [1.2, 1.4, 1.6, 1.4, 1.6, 1.0])
    }

    func testLectureSpeedPreferencesAndPausedRateSurviveRelaunch() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let suite = "lecture-speed-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let course = try installCourse(in: fixture)
        let first = try XCTUnwrap(course.tracks.first)
        let (player, _) = makePlayer(fixture, lectureDefaults: defaults)

        XCTAssertEqual(player.lectureDefaultSpeed, 1.0)
        player.setLectureDefaultSpeed(3.0)
        player.setLectureDefaultSpeed(Double.infinity)
        player.playLecture(first, in: course)
        await player.playbackTask?.value
        player.setCurrentLectureSpeedOverride(0.5)
        player.flushPendingState()

        let reopenedDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let (restored, restoredEngine) = makePlayer(fixture, lectureDefaults: reopenedDefaults)
        await restored.playbackTask?.value
        XCTAssertEqual(restored.currentTrack, first)
        XCTAssertEqual(restored.lectureDefaultSpeed, 3.0)
        XCTAssertEqual(restored.currentLectureSpeedOverride, 0.5)
        XCTAssertEqual(restored.playbackRate, 0.5)
        XCTAssertEqual(restoredEngine.playbackRates, [0.5])
        XCTAssertEqual(restoredEngine.playCallCount, 0)
        restored.setCurrentLectureSpeedOverride(nil)
        XCTAssertEqual(restoredEngine.playbackRates.last, 3.0)

        let (reopened, _) = makePlayer(fixture, lectureDefaults: defaults)
        await reopened.playbackTask?.value
        XCTAssertNil(reopened.currentLectureSpeedOverride)
        XCTAssertEqual(reopened.playbackRate, 3.0)
    }

    func testLectureSkipIntervalsUseIndependentDevicePreferencesAndDefaults() throws {
        let suite = "lecture-skip-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var initial = LecturePlaybackPreferences(defaults: defaults)
        XCTAssertEqual(initial.skipBackward, 15)
        XCTAssertEqual(initial.skipForward, 15)

        initial.setSkipInterval(10, for: .backward)
        initial.setSkipInterval(30, for: .forward)
        let reopened = LecturePlaybackPreferences(defaults: UserDefaults(suiteName: suite))
        XCTAssertEqual(reopened.skipBackward, 10)
        XCTAssertEqual(reopened.skipForward, 30)

        defaults.set(-1.0, forKey: "lectureSkipBackwardSeconds")
        let invalid = LecturePlaybackPreferences(defaults: defaults)
        XCTAssertEqual(invalid.skipBackward, 15)
        XCTAssertEqual(invalid.skipForward, 30)
    }

    func testTrackCommandsUseLectureIntervalsAndExplicitNavigationChangesLectures() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        let nowPlaying = NowPlayingController()
        let (player, engine) = makePlayer(fixture, nowPlaying: nowPlaying)
        player.playLecture(course.tracks[1], in: course)
        await player.playbackTask?.value
        player.togglePlayPause()

        player.setLectureSkipInterval(10, for: .backward)
        player.setLectureSkipInterval(30, for: .forward)
        player.setLectureSkipInterval(12, for: .forward)
        let commands = MPRemoteCommandCenter.shared()
        XCTAssertEqual(commands.skipBackwardCommand.preferredIntervals, [10])
        XCTAssertEqual(commands.skipForwardCommand.preferredIntervals, [30])

        engine.simulateTimeTick(20)
        let backward = expectation(description: "accessory Previous seeks backward")
        engine.onSeek = { backward.fulfill() }
        nowPlaying.onCommand?(.previous)
        await fulfillment(of: [backward], timeout: 2)

        let forward = expectation(description: "accessory Next seeks forward")
        engine.onSeek = { forward.fulfill() }
        nowPlaying.onCommand?(.next)
        await fulfillment(of: [forward], timeout: 2)

        let inApp = expectation(description: "on-screen skip uses the same interval")
        engine.onSeek = { inApp.fulfill() }
        player.skipLecture(.backward)
        await fulfillment(of: [inApp], timeout: 2)
        XCTAssertEqual(engine.seekTargets, [10, 40, 30])
        XCTAssertEqual(player.currentTrack, course.tracks[1])
        XCTAssertFalse(player.isPlaying)

        engine.onSeek = nil
        player.previous()
        await player.playbackTask?.value
        XCTAssertEqual(player.currentTrack, course.tracks[0])
        player.next()
        await player.playbackTask?.value
        XCTAssertEqual(player.currentTrack, course.tracks[1])
    }

    func testRemoteLectureSkipsClampWhilePaused() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        let nowPlaying = NowPlayingController()
        let (player, engine) = makePlayer(fixture, nowPlaying: nowPlaying)
        let commands = MPRemoteCommandCenter.shared()
        XCTAssertFalse(commands.skipBackwardCommand.isEnabled)
        XCTAssertFalse(commands.skipForwardCommand.isEnabled)

        player.playLecture(course.tracks[0], in: course)
        await player.playbackTask?.value
        XCTAssertTrue(commands.skipBackwardCommand.isEnabled)
        XCTAssertTrue(commands.skipForwardCommand.isEnabled)
        XCTAssertEqual(commands.skipBackwardCommand.preferredIntervals, [15])
        XCTAssertEqual(commands.skipForwardCommand.preferredIntervals, [15])
        player.togglePlayPause()
        engine.resetPlayCallCount()

        engine.simulateTimeTick(8)
        let backward = expectation(description: "skip back to the start")
        engine.onSeek = { backward.fulfill() }
        nowPlaying.onCommand?(.skipLecture(.backward, seconds: 15))
        await fulfillment(of: [backward], timeout: 2)

        engine.simulateTimeTick(engine.duration - 10)
        let forward = expectation(description: "skip forward to the end")
        engine.onSeek = { forward.fulfill() }
        nowPlaying.onCommand?(.skipLecture(.forward, seconds: 30))
        await fulfillment(of: [forward], timeout: 2)

        XCTAssertEqual(engine.seekTargets, [0, engine.duration])
        XCTAssertEqual(player.currentTrack, course.tracks[0])
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(engine.playCallCount, 0)
    }

    func testRemoteLectureSkipCannotReachReplacementTrack() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let course = try installCourse(in: fixture)
        try fixture.library.install(
            id: UUID(),
            manifest: .init(
                version: 1, collection: .music, title: "Music", audio: "audio.m4a", artwork: nil, course: nil, bundledFilename: nil),
            audioURL: fixture.media
        )
        let music = try XCTUnwrap(fixture.library.tracks.first)
        let nowPlaying = NowPlayingController()
        let (player, engine) = makePlayer(fixture, nowPlaying: nowPlaying)
        player.playLecture(course.tracks[0], in: course)
        await player.playbackTask?.value
        engine.simulateTimeTick(20)

        nowPlaying.onCommand?(.skipLecture(.forward, seconds: 30))
        XCTAssertEqual(player.progress, 50)
        player.play(music)
        nowPlaying.onCommand?(.skipLecture(.forward, seconds: 30))
        await player.playbackTask?.value

        nowPlaying.onCommand?(.skipLecture(.forward, seconds: 30))
        let commands = MPRemoteCommandCenter.shared()
        XCTAssertFalse(commands.skipBackwardCommand.isEnabled)
        XCTAssertFalse(commands.skipForwardCommand.isEnabled)
        XCTAssertTrue(commands.nextTrackCommand.isEnabled)
        XCTAssertTrue(commands.previousTrackCommand.isEnabled)
        XCTAssertEqual(player.currentTrack, music)
        XCTAssertEqual(player.progress, 0)
        XCTAssertTrue(engine.seekTargets.isEmpty)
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

    private func makePlayer(
        _ fixture: Fixture,
        lectureDefaults: UserDefaults? = nil,
        nowPlaying: NowPlayingController? = nil
    ) -> (PlayerViewModel, MockPlaybackEngine) {
        let engine = MockPlaybackEngine()
        let persistence = PersistenceStore(fileURL: fixture.state)
        return (
            PlayerViewModel(
                library: fixture.library,
                engine: engine,
                persistence: persistence,
                nowPlaying: nowPlaying ?? NowPlayingController(),
                sleepTimer: SleepTimer(),
                lectureDefaults: lectureDefaults
            ),
            engine
        )
    }
}
