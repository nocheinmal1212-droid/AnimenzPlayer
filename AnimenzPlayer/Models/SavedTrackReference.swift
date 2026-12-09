import Foundation

/// A durable reference to bundled music, or an exact URL for any other source.
enum SavedTrackReference: Codable, Hashable {
    case bundled(filename: String)
    case url(value: URL)

    init(url: URL) {
        let directory = url.deletingLastPathComponent()
        let components = directory.pathComponents
        let resourcePaths: [[String]] = [[], ["Music"], ["Contents", "Resources"], ["Contents", "Resources", "Music"]]
        let bundledLocation = resourcePaths.contains { path in
            guard components.suffix(path.count).elementsEqual(path) else { return false }
            return components.dropLast(path.count).last?.hasSuffix(".app") == true
        }

        if url.isFileURL, bundledLocation {
            self = .bundled(filename: url.lastPathComponent)
        } else {
            self = .url(value: url)
        }
    }

    func resolve(in tracks: [Track]) -> Track? {
        switch self {
        case .bundled(let filename):
            let matches = tracks.filter { $0.savedReference == .bundled(filename: filename) }
            return matches.count == 1 ? matches.first : nil
        case .url(let url):
            return tracks.first { $0.url == url }
        }
    }
}
