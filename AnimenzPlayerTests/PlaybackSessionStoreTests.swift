import Combine
import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class PlaybackSessionStoreTests: XCTestCase {
    func testLectureStatusPublishesOnFirstProgressAndCompletion() async {
        let lecture = makeLecture()
        let music = Track(url: URL(fileURLWithPath: "/Music/Prelude.m4a"))
        let session = PlaybackSessionStore(persistence: PersistenceStore(fileURL: nil))
        var changes = 0
        let observation = session.lectureStatusChanges.sink { changes += 1 }
        defer { observation.cancel() }

        session.saveTrack(lecture, position: 0)
        XCTAssertEqual(session.lectureStatus(for: lecture), .unplayed)
        XCTAssertEqual(changes, 0)

        session.savePositionIfDue(0.25, for: lecture)
        XCTAssertEqual(session.position(for: lecture), 0.25)
        XCTAssertEqual(session.lectureStatus(for: lecture), .inProgress)
        XCTAssertEqual(changes, 1)

        session.savePositionIfDue(0.5, for: lecture)
        XCTAssertEqual(session.position(for: lecture), 0.25)
        session.savePositionIfDue(6, for: lecture)
        XCTAssertEqual(session.position(for: lecture), 6)
        session.saveTrack(lecture, position: 0)
        XCTAssertEqual(session.lectureStatus(for: lecture), .inProgress)
        XCTAssertEqual(changes, 1)

        session.finishLecture(lecture)
        XCTAssertEqual(session.lectureStatus(for: lecture), .finished)
        XCTAssertEqual(session.position(for: lecture), 0)
        XCTAssertEqual(changes, 2)

        session.saveTrack(lecture, position: 8)
        session.saveTrack(music, position: 12)
        session.finishLecture(music)
        XCTAssertEqual(session.lectureStatus(for: lecture), .finished)
        XCTAssertEqual(session.position(for: lecture), 8)
        XCTAssertEqual(session.lectureStatus(for: music), .unplayed)
        XCTAssertEqual(session.position(for: music), 12)
        XCTAssertEqual(changes, 2)
    }

    func testRestorationReopensTheLectureCourseAndKeepsMusicSearchWithinMusic() async {
        let courseID = UUID()
        let lecture = makeLecture(courseID: courseID)
        let courses = [LibraryStore.Course(id: courseID, title: "Intro course", tracks: [lecture])]
        let music = Track(url: URL(fileURLWithPath: "/Music/Introduction.m4a"))
        let persistence = PersistenceStore(fileURL: nil)
        persistence.update { $0.lastScopeQuery = "Introduction" }
        let session = PlaybackSessionStore(persistence: persistence)

        session.saveTrack(lecture, position: 75)
        let restoredLecture = session.restoration(in: [music], lectureCourses: courses)
        XCTAssertEqual(restoredLecture.lastTrack, lecture)
        XCTAssertEqual(restoredLecture.scope, .course(id: courseID, title: "Intro course"))
        XCTAssertEqual(restoredLecture.lastPosition, 75)

        session.saveTrack(music, position: 12)
        let restoredMusic = session.restoration(in: [music], lectureCourses: courses)
        XCTAssertEqual(restoredMusic.lastTrack, music)
        XCTAssertEqual(restoredMusic.scope, .search(query: "Introduction", results: [music]))
        XCTAssertEqual(restoredMusic.lastPosition, 12)
    }

    func testOldVersionTwoLoadsAndLectureCompletionSurvivesReopening() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let legacyURL = directory.appendingPathComponent("player-state.json")
        let versionTwoURL = directory.appendingPathComponent("player-state.v2.json")
        let lectureID = try XCTUnwrap(UUID(uuidString: "711BBDFB-E1D6-49B4-960F-5A551693BD62"))
        let olderState = Data(
            #"""
            {
                "version": 2,
                "state": {
                    "lastTrack": { "runtime": { "id": "711BBDFB-E1D6-49B4-960F-5A551693BD62" } },
                    "trackPositions": [
                        { "runtime": { "id": "711BBDFB-E1D6-49B4-960F-5A551693BD62" } }, 42.75,
                        { "bundled": { "filename": "Prelude.m4a" } }, 35
                    ],
                    "isShuffled": true,
                    "repeatMode": "one",
                    "favorites": [{ "bundled": { "filename": "Prelude.m4a" } }],
                    "recentlyPlayed": [{ "bundled": { "filename": "Prelude.m4a" } }],
                    "lastScopeQuery": "prelude"
                }
            }
            """#.utf8
        )
        try olderState.write(to: versionTwoURL)

        let lecture = makeLecture(id: lectureID)
        let musicReference = SavedTrackReference.bundled(filename: "Prelude.m4a")
        let persistence = PersistenceStore(fileURL: legacyURL)
        let session = PlaybackSessionStore(persistence: persistence)
        XCTAssertEqual(session.position(for: lecture), 42.75)
        XCTAssertEqual(session.lectureStatus(for: lecture), .inProgress)

        persistence.flush()
        XCTAssertEqual(try Data(contentsOf: versionTwoURL), olderState)
        session.finishLecture(lecture)
        persistence.flush()

        let reopened = PersistenceStore(fileURL: legacyURL)
        let reopenedSession = PlaybackSessionStore(persistence: reopened)
        XCTAssertEqual(reopenedSession.lectureStatus(for: lecture), .finished)
        XCTAssertEqual(reopenedSession.position(for: lecture), 0)
        XCTAssertEqual(reopened.state.lastTrack, lecture.savedReference)
        XCTAssertEqual(reopened.state.trackPositions[musicReference], 35)
        XCTAssertEqual(reopened.state.favorites, [musicReference])
        XCTAssertEqual(reopened.state.recentlyPlayed, [musicReference])
        XCTAssertEqual(reopened.state.lastScopeQuery, "prelude")
        XCTAssertEqual(reopened.state.repeatMode, .one)
        XCTAssertTrue(reopened.state.isShuffled)

        reopenedSession.flush(track: lecture, position: 19.5)
        let replaySession = PlaybackSessionStore(persistence: PersistenceStore(fileURL: legacyURL))
        XCTAssertEqual(replaySession.position(for: lecture), 19.5)
        XCTAssertEqual(replaySession.lectureStatus(for: lecture), .finished)
    }

    private func makeLecture(id: UUID = UUID(), courseID: UUID = UUID()) -> Track {
        Track(
            runtimeItem: RuntimeLibrary.Item(
                id: id,
                title: "Introduction",
                audioURL: URL(fileURLWithPath: "/Lectures/\(id.uuidString).m4a"),
                artworkURL: nil,
                bundledFilename: nil
            ),
            courseID: courseID
        )
    }
}
