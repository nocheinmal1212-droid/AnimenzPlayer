import Foundation

struct Track: Identifiable, Hashable {
    let id: URL
    let url: URL
    let savedReference: SavedTrackReference
    let title: String
    let index: Int
    let artworkURL: URL?
    let courseID: UUID?

    init(url: URL) {
        self.id = url
        self.url = url
        self.savedReference = SavedTrackReference(url: url)
        let metadata = Self.metadata(for: url.lastPathComponent)
        self.index = metadata.index
        self.title = metadata.title
        self.courseID = nil

        // Look for a sidecar thumbnail with the same base filename.
        // yt-dlp's --write-thumbnail writes e.g. "001 - Title [id].jpg"
        self.artworkURL = Self.findArtwork(for: url)
    }

    init(runtimeItem item: RuntimeLibrary.Item, courseID: UUID? = nil) {
        self.id = item.audioURL
        self.url = item.audioURL
        self.title = item.title
        self.artworkURL = item.artworkURL
        self.courseID = courseID
        if let filename = item.bundledFilename {
            self.index = Self.metadata(for: filename).index
            self.savedReference = .bundled(filename: filename)
        } else {
            self.index = Int.max
            self.savedReference = .runtime(id: item.id)
        }
    }

    private static func metadata(for filename: String) -> (index: Int, title: String) {
        var filename = (filename as NSString).deletingPathExtension

        // yt-dlp appends a " [videoid]" suffix — strip it for display
        if let bracket = filename.range(of: " [", options: .backwards),
            filename.hasSuffix("]")
        {
            filename = String(filename[..<bracket.lowerBound])
        }

        // Expect "NNN - Title" format from yt-dlp's playlist_index template
        var parsedIndex = Int.max
        var parsedTitle = filename
        if let dashRange = filename.range(of: " - "),
            let idx = Int(
                filename[..<dashRange.lowerBound]
                    .trimmingCharacters(in: .whitespaces)
            )
        {
            parsedIndex = idx
            parsedTitle = String(filename[dashRange.upperBound...])
        }
        return (parsedIndex, parsedTitle)
    }

    // MARK: - Show derivation

    /// The anime / movie / game this track is from, derived from the title.
    /// Returns nil if the title doesn't mention any known show.
    ///
    /// Computed rather than stored so adding a new show to `ShowCatalog`
    /// doesn't require any migration: existing `Track` values will start
    /// reporting the new derivation on their next access.
    var show: String? {
        ShowCatalog.derivedShow(from: title)
    }

    private static func findArtwork(for audioURL: URL) -> URL? {
        let fm = FileManager.default
        let base = audioURL.deletingPathExtension()
        let extensions = ["jpg", "jpeg", "png", "webp"]
        for ext in extensions {
            let candidate = base.appendingPathExtension(ext)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    // Identity is the file URL. Manual conformance keeps two Tracks equal
    // even if, say, artwork gets discovered on a later scan.
    static func == (lhs: Track, rhs: Track) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
