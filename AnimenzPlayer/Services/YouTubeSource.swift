#if os(macOS)
import Foundation

/// A supported YouTube link, with an optional playlist context for a video.
nonisolated struct YouTubeSource: Equatable, Sendable {
    enum LinkError: Error {
        case unsupportedLink
    }

    private static let videoHosts = ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"]
    private static let idCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")

    let videoID: String?
    let playlistID: String?

    init(_ input: String) throws {
        let link = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard link.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
            let components = URLComponents(string: link),
            components.scheme?.lowercased() == "https",
            components.user == nil,
            components.password == nil,
            components.port == nil || components.port == 443,
            let host = components.percentEncodedHost?.lowercased(),
            host == "youtu.be" || Self.videoHosts.contains(host)
        else { throw LinkError.unsupportedLink }

        let items = components.queryItems ?? []
        let queryVideoID = try Self.queryValue("v", in: items)
        let playlistID = try Self.queryValue("list", in: items)
        let path = components.percentEncodedPath
        let videoID: String?

        if host == "youtu.be" {
            guard queryVideoID == nil, path.hasPrefix("/") else { throw LinkError.unsupportedLink }
            videoID = String(path.dropFirst())
        } else {
            switch path {
            case "/watch":
                guard let queryVideoID else { throw LinkError.unsupportedLink }
                videoID = queryVideoID
            case "/playlist":
                guard queryVideoID == nil, playlistID != nil else { throw LinkError.unsupportedLink }
                videoID = nil
            default:
                let segments = path.split(separator: "/", omittingEmptySubsequences: false)
                guard queryVideoID == nil, segments.count == 3, segments[0].isEmpty,
                    segments[1] == "shorts" || segments[1] == "live"
                else { throw LinkError.unsupportedLink }
                videoID = String(segments[2])
            }
        }

        if let videoID, videoID.utf8.count != 11 || !Self.isID(videoID) {
            throw LinkError.unsupportedLink
        }
        if let playlistID, !Self.isID(playlistID) {
            throw LinkError.unsupportedLink
        }
        self.videoID = videoID
        self.playlistID = playlistID
    }

    var videoURL: URL? {
        videoID.flatMap { URL(string: "https://www.youtube.com/watch?v=\($0)") }
    }

    var playlistURL: URL? {
        playlistID.flatMap { URL(string: "https://www.youtube.com/playlist?list=\($0)") }
    }

    private static func queryValue(_ name: String, in items: [URLQueryItem]) throws -> String? {
        let matches = items.filter { $0.name == name }
        guard let item = matches.first else { return nil }
        guard matches.count == 1, let value = item.value else { throw LinkError.unsupportedLink }
        return value
    }

    private static func isID(_ value: String) -> Bool {
        !value.isEmpty && value.rangeOfCharacter(from: idCharacters.inverted) == nil
    }
}
#endif
