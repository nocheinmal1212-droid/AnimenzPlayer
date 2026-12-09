import Foundation
import Combine

/// Owns the Music tracks available to the player. The default source is the
/// app bundle. A runtime catalog can supply Music from app-owned storage.
@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var tracks: [Track] = []

    private let fileManager: FileManager
    private let runtimeLibrary: RuntimeLibrary?
    private let audioExtensions: Set<String> = [
        "m4a", "mp3", "aac", "wav", "flac", "aiff", "caf",
    ]

    init(autoload: Bool = true, fileManager: FileManager = .default, runtimeLibrary: RuntimeLibrary? = nil) {
        self.fileManager = fileManager
        self.runtimeLibrary = runtimeLibrary
        if autoload { reload() }
    }

    /// Publish a fresh snapshot after a successful scan.
    func reload() {
        guard let runtimeLibrary else {
            tracks = discoverBundledTracks()
            return
        }
        do {
            tracks = try runtimeLibrary.scan().music
                .map(Track.init(runtimeItem:))
                .sorted { $0.index < $1.index }
        } catch {
            PlaybackDiagnostics.record("library.scan_failed", PlaybackDiagnostics.errorFields(error))
        }
    }

    /// For tests: inject a known list without touching the filesystem.
    func setTracks(_ tracks: [Track]) {
        self.tracks = tracks
    }

    // MARK: - Private

    private func discoverBundledTracks() -> [Track] {
        var audioURLs: [URL] = []

        // Preferred: a folder reference called "Music" inside the bundle.
        if let musicURL = Bundle.main.url(forResource: "Music", withExtension: nil),
            let urls = try? fileManager.contentsOfDirectory(
                at: musicURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        {
            audioURLs = urls
        } else if let resourceURL = Bundle.main.resourceURL,
            let urls = try? fileManager.contentsOfDirectory(
                at: resourceURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        {
            // Fallback: flat bundle resources.
            audioURLs = urls
        }

        return
            audioURLs
            .filter { audioExtensions.contains($0.pathExtension.lowercased()) }
            .map(Track.init)
            .sorted { $0.index < $1.index }
    }
}
