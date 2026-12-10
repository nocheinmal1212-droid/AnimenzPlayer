#if os(macOS)
import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class YouTubeInspectionTests: XCTestCase {
    func testInspectVideoUsesCanonicalVideoURLAndPrivateWorkingDirectory() async throws {
        let fixture = try Fixture(
            script: """
                test "$PWD" -ef "$TMPDIR" || exit 70
                test -z "$HOME" || exit 71
                case "$*" in
                    *"--skip-download --no-playlist -- https://www.youtube.com/watch?v=AbCdEf012_-"*) ;;
                    *) exit 72 ;;
                esac
                /bin/cat <<'JSON'
                {"id":"AbCdEf012_-","title":"Fixture Video","channel":"Fixture Channel","thumbnail":"https://example.invalid/art.jpg"}
                JSON
                """)
        defer { fixture.cleanup() }

        let source = try YouTubeSource("https://youtu.be/AbCdEf012_-?list=PLfixture")
        let result = try await fixture.inspector.inspect(source, selecting: .video)

        XCTAssertEqual(result.title, "Fixture Video")
        XCTAssertEqual(result.channel, "Fixture Channel")
        XCTAssertEqual(result.thumbnail?.host, "example.invalid")
        XCTAssertNil(result.entries)
        XCTAssertTrue(try fixture.remainingJobs().isEmpty)
    }

    func testInspectPlaylistPreservesOrderAndUnavailableEntries() async throws {
        let fixture = try Fixture(
            script: """
                case "$*" in
                    *"--yes-playlist --flat-playlist -- https://www.youtube.com/playlist?list=PLfixture"*) ;;
                    *) exit 73 ;;
                esac
                /bin/cat <<'JSON'
                {"id":"PLfixture","title":"Fixture Playlist","entries":[{"id":"ZbCdEf012_-","title":"First"},null,{"id":"AbCdEf012_-"}]}
                JSON
                """)
        defer { fixture.cleanup() }

        let source = try YouTubeSource("https://youtu.be/AbCdEf012_-?list=PLfixture")
        let result = try await fixture.inspector.inspect(source, selecting: .playlist)

        XCTAssertEqual(result.entries?.map { $0?.id }, ["ZbCdEf012_-", nil, "AbCdEf012_-"])
        XCTAssertEqual(result.entries?.map { $0?.title }, ["First", nil, nil])
        XCTAssertTrue(try fixture.remainingJobs().isEmpty)
    }

    func testInspectRejectsMismatchedMetadataAndDiscardsStaging() async throws {
        let fixture = try Fixture(
            script: """
                printf '%s' '{"id":"ZbCdEf012_-","title":"Different video"}'
                """)
        defer { fixture.cleanup() }

        let source = try YouTubeSource("https://youtu.be/AbCdEf012_-")
        do {
            _ = try await fixture.inspector.inspect(source, selecting: .video)
            XCTFail("The response belongs to a different video")
        } catch let error as YouTubeInspector.InspectionError {
            XCTAssertEqual(error, .invalidOutput)
        }
        XCTAssertTrue(try fixture.remainingJobs().isEmpty)
    }

    func testInspectReportsRateLimitAndDiscardsStaging() async throws {
        let fixture = try Fixture(
            script: """
                printf '%s' 'ERROR: HTTP Error 429: Too Many Requests' >&2
                exit 1
                """)
        defer { fixture.cleanup() }

        let source = try YouTubeSource("https://youtu.be/AbCdEf012_-")
        do {
            _ = try await fixture.inspector.inspect(source, selecting: .video)
            XCTFail("Inspection should report the rate limit")
        } catch let error as YouTubeInspector.InspectionError {
            XCTAssertEqual(error, .sourceBlocked)
        }
        XCTAssertTrue(try fixture.remainingJobs().isEmpty)
    }

    func testCancellingAnActiveInspectionDiscardsStaging() async throws {
        let fixture = try Fixture(
            script: """
                : > started
                exec /bin/sleep 15
                """)
        defer { fixture.cleanup() }
        let source = try YouTubeSource("https://youtu.be/AbCdEf012_-")
        let inspection = Task { try await fixture.inspector.inspect(source, selecting: .video) }
        defer { inspection.cancel() }

        var started = false
        for _ in 0..<40 {
            started = try fixture.remainingJobs().contains { directory in
                FileManager.default.fileExists(
                    atPath: fixture.workRoot.appendingPathComponent(directory).appendingPathComponent("started").path)
            }
            if started { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(started, "The child should start before cancellation")
        inspection.cancel()
        do {
            _ = try await inspection.value
            XCTFail("The inspection should be cancelled")
        } catch is CancellationError {
            XCTAssertTrue(try fixture.remainingJobs().isEmpty)
        }
    }

    private struct Fixture {
        let root: URL
        let workRoot: URL
        let inspector: YouTubeInspector

        init(script: String) throws {
            let files = FileManager.default
            root = files.temporaryDirectory.appendingPathComponent("youtube-fixture-\(UUID().uuidString)", isDirectory: true)
            workRoot = root.appendingPathComponent("work", isDirectory: true)
            try files.createDirectory(at: workRoot, withIntermediateDirectories: true)
            let executable = root.appendingPathComponent("yt-dlp")
            try Data("#!/bin/sh\n\(script)\n".utf8).write(to: executable)
            inspector = YouTubeInspector(
                tool: URL(fileURLWithPath: "/bin/sh"),
                toolArguments: [executable.path],
                javaScriptRuntime: URL(fileURLWithPath: "/usr/bin/true"),
                workRoot: workRoot
            )
        }

        func remainingJobs() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: workRoot.path)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: root)
        }
    }
}
#endif
