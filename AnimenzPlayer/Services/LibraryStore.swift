import Foundation
import Combine

/// Publishes the Music and Lectures collections from app-owned storage and the app bundle.
@MainActor
final class LibraryStore: ObservableObject {
    struct Course: Identifiable, Equatable {
        let id: UUID
        let title: String
        let tracks: [Track]
    }

    struct Snapshot {
        let music: [Track]
        let courses: [Course]
    }

    enum MutationError: Error, Equatable {
        case storageUnavailable
        case bundledMigrationPending
    }

    @Published private(set) var snapshot = Snapshot(music: [], courses: [])
    var tracks: [Track] { snapshot.music }
    var courses: [Course] { snapshot.courses }

    private let fileManager: FileManager
    let runtimeLibrary: RuntimeLibrary?
    private let bundledLectures: RuntimeLibrary?
    private let bundledTracksOverride: (() -> [Track])?
    private lazy var bundledTracks = bundledTracksOverride?() ?? discoverBundledTracks()
    private var bundledMigrationPending = false
    private let audioExtensions: Set<String> = [
        "m4a", "mp3", "aac", "wav", "flac", "aiff", "caf",
    ]

    init(autoload: Bool = true, fileManager: FileManager = .default, runtimeLibrary: RuntimeLibrary? = nil) {
        self.fileManager = fileManager
        self.runtimeLibrary = runtimeLibrary
        self.bundledLectures = nil
        self.bundledTracksOverride = nil
        if autoload { reload() }
    }

    /// Complete migration before exposing runtime copies to playback restoration.
    init(libraryRoot: URL?, bundledLecturesRoot: URL? = nil, bundledTracks: (() -> [Track])? = nil) {
        fileManager = .default
        runtimeLibrary = libraryRoot.map { RuntimeLibrary(root: $0) }
        bundledLectures = bundledLecturesRoot.map { RuntimeLibrary(root: $0) }
        bundledTracksOverride = bundledTracks
        if let runtimeLibrary {
            do {
                try runtimeLibrary.discardAbandonedStaging()
            } catch {
                PlaybackDiagnostics.record("library.staging_cleanup_failed", PlaybackDiagnostics.errorFields(error))
            }
            do {
                _ = try BundledMusicMigration(root: runtimeLibrary.root).run(tracks: self.bundledTracks)
            } catch {
                // Retry the copy on the next launch, before restoring playback.
                bundledMigrationPending = true
                PlaybackDiagnostics.record("library.migration_failed", PlaybackDiagnostics.errorFields(error))
            }
        }
        reload()
    }

    /// Publish both collections together after scanning. Keep bundled Music
    /// playable if the first copy is interrupted or the app runs out of storage.
    func reload() {
        guard let runtimeLibrary else {
            snapshot = Snapshot(music: bundledTracks, courses: bundledCourses())
            return
        }
        let fallback = bundledMigrationPending ? bundledTracks : []
        do {
            let catalog = try runtimeLibrary.scan(including: bundledLectures)
            snapshot = Snapshot(
                music: musicTracks(catalog.music.map { Track(runtimeItem: $0) }, preferring: fallback),
                courses: lectureCourses(catalog.courses)
            )
        } catch {
            let courses = snapshot.courses.isEmpty ? bundledCourses() : snapshot.courses
            if !fallback.isEmpty || courses != snapshot.courses {
                snapshot = Snapshot(music: musicTracks(snapshot.music, preferring: fallback), courses: courses)
            }
            PlaybackDiagnostics.record("library.scan_failed", PlaybackDiagnostics.errorFields(error))
        }
    }

    /// Add prepared media from an app workflow and immediately refresh the library.
    func install(id: UUID, manifest: RuntimeLibrary.Manifest, audioURL: URL, artworkURL: URL? = nil) throws {
        guard let runtimeLibrary else { throw MutationError.storageUnavailable }
        try runtimeLibrary.install(id: id, manifest: manifest, audioURL: audioURL, artworkURL: artworkURL)
        reload()
    }

    func remove(id: UUID) throws {
        guard let runtimeLibrary else { throw MutationError.storageUnavailable }
        if bundledMigrationPending, runtimeLibrary.item(id: id)?.bundledFilename != nil {
            // A retry would otherwise re-import this item from the bundle.
            throw MutationError.bundledMigrationPending
        }
        try runtimeLibrary.remove(id: id)
        reload()
    }

    /// For tests: inject a known list without touching the filesystem.
    func setTracks(_ tracks: [Track]) {
        snapshot = Snapshot(music: tracks, courses: snapshot.courses)
    }

    // MARK: - Private

    private func bundledCourses() -> [Course] {
        do {
            return lectureCourses(try bundledLectures?.scan().courses ?? [])
        } catch {
            PlaybackDiagnostics.record("library.bundled_lectures_scan_failed", PlaybackDiagnostics.errorFields(error))
            return []
        }
    }

    private func lectureCourses(_ courses: [RuntimeLibrary.Course]) -> [Course] {
        courses.map { course in
            Course(
                id: course.id,
                title: course.title,
                tracks: course.items.map { Track(runtimeItem: $0, courseID: course.id) }
            )
        }
    }

    private func musicTracks(_ runtimeTracks: [Track], preferring bundledTracks: [Track]) -> [Track] {
        let bundledReferences = Set(bundledTracks.map(\.savedReference))
        return (bundledTracks + runtimeTracks.filter { !bundledReferences.contains($0.savedReference) })
            .sorted { $0.index < $1.index }
    }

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
