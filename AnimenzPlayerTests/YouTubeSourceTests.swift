#if os(macOS)
import XCTest
@testable import AnimenzPlayer

final class YouTubeSourceTests: XCTestCase {
    private let videoID = "A1b2C3d4E_0"
    private let playlistID = "PL_Fixture-0123456789"

    func testWatchLinkExposesVideoAndPlaylistSeparately() throws {
        let source = try YouTubeSource(
            " https://www.youtube.com/watch?list=\(playlistID)&v=\(videoID)&t=25#ignored\n"
        )

        XCTAssertEqual(source.videoID, videoID)
        XCTAssertEqual(source.playlistID, playlistID)
        XCTAssertEqual(source.videoURL?.absoluteString, "https://www.youtube.com/watch?v=\(videoID)")
        XCTAssertEqual(source.playlistURL?.absoluteString, "https://www.youtube.com/playlist?list=\(playlistID)")
    }

    func testPlaylistLinkExposesOnlyPlaylist() throws {
        let source = try YouTubeSource("https://youtube.com/playlist?si=fixture&list=\(playlistID)")

        XCTAssertNil(source.videoID)
        XCTAssertNil(source.videoURL)
        XCTAssertEqual(source.playlistID, playlistID)
        XCTAssertEqual(source.playlistURL?.absoluteString, "https://www.youtube.com/playlist?list=\(playlistID)")
    }

    func testNormalizesSupportedVideoLinkForms() throws {
        let links = [
            "HTTPS://YOUTUBE.COM:443/watch?v=\(videoID)",
            "https://m.youtube.com/watch?v=\(videoID)",
            "https://music.youtube.com/watch?v=\(videoID)",
            "https://youtu.be/\(videoID)?si=fixture",
            "https://www.youtube.com/shorts/\(videoID)",
            "https://www.youtube.com/live/\(videoID)",
        ]

        for link in links {
            let source = try YouTubeSource(link)
            XCTAssertEqual(source.videoID, videoID, link)
            XCTAssertEqual(source.videoURL?.absoluteString, "https://www.youtube.com/watch?v=\(videoID)", link)
            XCTAssertNil(source.playlistURL, link)
        }

        let sharedPlaylistVideo = try YouTubeSource("https://youtu.be/\(videoID)?list=\(playlistID)")
        XCTAssertEqual(sharedPlaylistVideo.playlistID, playlistID)
    }

    func testRejectsUntrustedAuthoritiesAndUnsupportedSchemes() {
        let links = [
            "http://www.youtube.com/watch?v=\(videoID)",
            "//www.youtube.com/watch?v=\(videoID)",
            "https://www.youtube.com.example.invalid/watch?v=\(videoID)",
            "https://youtube.com@elsewhere.invalid/watch?v=\(videoID)",
            "https://elsewhere.invalid@youtube.com/watch?v=\(videoID)",
            "https://youtube.com:444/watch?v=\(videoID)",
            "https://%79outube.com/watch?v=\(videoID)",
        ]

        for link in links {
            XCTAssertThrowsError(try YouTubeSource(link), link)
        }
    }

    func testRejectsMalformedAndAmbiguousIDs() {
        let links = [
            "https://youtube.com/watch?list=\(playlistID)",
            "https://youtube.com/watch?v&list=\(playlistID)",
            "https://youtube.com/watch?v=short",
            "https://youtube.com/watch?v=A1b2C3d4E%2F0",
            "https://youtube.com/watch?v=\(videoID)&%76=\(videoID)",
            "https://youtube.com/watch?v=\(videoID)&list=",
            "https://youtube.com/watch?v=\(videoID)&list=PL%2Bfixture",
            "https://youtube.com/playlist?",
            "https://youtube.com/playlist?list=\(playlistID)&list=\(playlistID)",
            "https://youtube.com/playlist?list=\(playlistID)&v=\(videoID)",
            "https://youtu.be/\(videoID)?v=\(videoID)",
            "https://youtu.be/\(videoID)/other",
            "https://youtube.com/shorts/\(videoID)?v=\(videoID)",
            "https://youtube.com/embed/\(videoID)",
        ]

        for link in links {
            XCTAssertThrowsError(try YouTubeSource(link), link)
        }
    }
}
#endif
