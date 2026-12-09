import CryptoKit
import Foundation

/// Copies legacy music into an explicitly supplied app-owned library. Callers supply
/// the bundled snapshot so a build with no bundled music cannot mark the import complete.
@MainActor
struct BundledMusicMigration {
    enum Outcome: Equatable {
        case noSource
        case completed
        case alreadyCompleted
    }

    enum MigrationError: Error, Equatable {
        case invalidDestination
        case invalidSource
        case ambiguousSource
        case conflictingPackage
        case incompleteCopy
        case invalidCompletionRecord
    }

    private struct Candidate {
        let id: UUID
        let filename: String
        let track: Track
    }

    private static let completionFilename = ".bundled-music-migration-complete"
    private static let completionRecord = Data("1\n".utf8)
    private static let stagingDirectoryName = ".bundled-music-migration-staging"

    let root: URL
    private let fileManager = FileManager.default

    func run(tracks bundledTracks: @autoclosure () -> [Track]) throws -> Outcome {
        guard root.isFileURL, root.path == root.standardizedFileURL.path else { throw MigrationError.invalidDestination }
        if let type = try fileType(at: root), type != .typeDirectory {
            throw MigrationError.invalidDestination
        }

        let completion = root.appendingPathComponent(Self.completionFilename, isDirectory: false)
        if let type = try fileType(at: completion) {
            guard type == .typeRegular, try Data(contentsOf: completion) == Self.completionRecord else {
                throw MigrationError.invalidCompletionRecord
            }
            return .alreadyCompleted
        }
        let tracks = bundledTracks()
        guard !tracks.isEmpty else { return .noSource }

        let candidates = try prepare(tracks)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let library = RuntimeLibrary(root: root)
        let idsByFilename = Dictionary(uniqueKeysWithValues: candidates.map { ($0.filename, $0.id) })
        for item in try library.scan().music {
            if let filename = item.bundledFilename, let expectedID = idsByFilename[filename], item.id != expectedID {
                throw MigrationError.conflictingPackage
            }
        }

        // The main actor serializes migrations in the app process. The fixed hidden
        // directory lets the next launch remove an interrupted copy before retrying.
        let staging = root.appendingPathComponent(Self.stagingDirectoryName, isDirectory: true)
        if let type = try fileType(at: staging) {
            guard type == .typeDirectory else { throw MigrationError.invalidDestination }
            try fileManager.removeItem(at: staging)
        }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: staging) }

        for candidate in candidates {
            try publish(candidate, from: staging, into: library)
        }

        let pendingRecord = staging.appendingPathComponent(Self.completionFilename, isDirectory: false)
        try Self.completionRecord.write(to: pendingRecord)
        try fileManager.moveItem(at: pendingRecord, to: completion)
        return .completed
    }

    private func prepare(_ tracks: [Track]) throws -> [Candidate] {
        let destinationParent = try existingDestinationAncestor()
        var checkedBundles: Set<URL> = []
        var filenames: Set<String> = []
        var ids: Set<UUID> = []
        return try tracks.map { track in
            let audio = track.url.standardizedFileURL
            guard track.url.isFileURL, track.url.path == audio.path,
                case .bundled(let filename) = track.savedReference,
                SavedTrackReference(url: audio) == track.savedReference,
                try fileType(at: audio) == .typeRegular
            else { throw MigrationError.invalidSource }

            let bundle = try sourceBundle(containing: audio)
            if checkedBundles.insert(bundle).inserted {
                var relationship: FileManager.URLRelationship = .other
                try fileManager.getRelationship(&relationship, ofDirectoryAt: bundle, toItemAt: destinationParent)
                guard relationship == .other else { throw MigrationError.invalidDestination }
            }

            if let artwork = track.artworkURL {
                guard artwork.isFileURL, artwork.path == artwork.standardizedFileURL.path,
                    artwork.standardizedFileURL.deletingPathExtension() == audio.deletingPathExtension(),
                    try fileType(at: artwork) == .typeRegular
                else { throw MigrationError.invalidSource }
            }

            let id = Self.packageID(for: filename)
            guard filenames.insert(filename).inserted, ids.insert(id).inserted else {
                throw MigrationError.ambiguousSource
            }
            return Candidate(id: id, filename: filename, track: track)
        }
    }

    private func existingDestinationAncestor() throws -> URL {
        var ancestor = root
        while try fileType(at: ancestor) == nil {
            ancestor.deleteLastPathComponent()
        }
        // Foundation doesn't resolve symlinks in intermediate directories when
        // the final path is absent, so resolve the nearest existing directory.
        let resolved = ancestor.resolvingSymlinksInPath()
        guard try fileType(at: resolved) == .typeDirectory else { throw MigrationError.invalidDestination }
        return resolved
    }

    private func sourceBundle(containing audio: URL) throws -> URL {
        var directory = audio.deletingLastPathComponent()
        while directory.path != "/" {
            guard try fileType(at: directory) == .typeDirectory else { throw MigrationError.invalidSource }
            if directory.lastPathComponent.hasSuffix(".app") { return directory }
            directory.deleteLastPathComponent()
        }
        throw MigrationError.invalidSource
    }

    private func publish(_ candidate: Candidate, from staging: URL, into library: RuntimeLibrary) throws {
        let packageName = RuntimeLibrary.packageName(for: candidate.id)
        let destination = library.root.appendingPathComponent(packageName, isDirectory: true)
        if try fileType(at: destination) != nil {
            guard matches(library.item(id: candidate.id), candidate: candidate) else {
                throw MigrationError.conflictingPackage
            }
            return
        }

        let track = candidate.track
        let manifest = RuntimeLibrary.Manifest(
            version: 1,
            collection: .music,
            title: track.title,
            audio: candidate.filename,
            artwork: track.artworkURL?.lastPathComponent,
            course: nil,
            bundledFilename: candidate.filename
        )
        guard manifest.isValid else { throw MigrationError.invalidSource }
        let package = staging.appendingPathComponent(packageName, isDirectory: true)
        try fileManager.createDirectory(at: package, withIntermediateDirectories: false)
        try fileManager.copyItem(at: track.url, to: package.appendingPathComponent(manifest.audio, isDirectory: false))
        if let artwork = track.artworkURL, let name = manifest.artwork {
            try fileManager.copyItem(at: artwork, to: package.appendingPathComponent(name, isDirectory: false))
        }
        let manifestURL = package.appendingPathComponent(RuntimeLibrary.manifestFilename, isDirectory: false)
        try JSONEncoder().encode(manifest).write(to: manifestURL)

        guard matches(RuntimeLibrary(root: staging).item(id: candidate.id), candidate: candidate) else {
            throw MigrationError.incompleteCopy
        }
        // Both directories are in the same library, so the complete package can be
        // moved into view without ever publishing partial media or replacing a package.
        try fileManager.moveItem(at: package, to: destination)
    }

    private func matches(_ item: RuntimeLibrary.Item?, candidate: Candidate) -> Bool {
        guard let item, item.bundledFilename == candidate.filename, item.title == candidate.track.title,
            item.audioURL.lastPathComponent == candidate.filename,
            fileManager.contentsEqual(atPath: item.audioURL.path, andPath: candidate.track.url.path)
        else { return false }

        switch (item.artworkURL, candidate.track.artworkURL) {
        case (nil, nil):
            return true
        case (let copied?, let source?):
            return copied.lastPathComponent == source.lastPathComponent
                && fileManager.contentsEqual(atPath: copied.path, andPath: source.path)
        default:
            return false
        }
    }

    private func fileType(at url: URL) throws -> FileAttributeType? {
        do {
            return try fileManager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private static func packageID(for filename: String) -> UUID {
        // Version 8 UUID with a library-specific prefix and a normalized legacy key.
        // Keep this derivation stable so a restarted import finds its existing copies.
        let key = "AnimenzPlayer.bundled-music:" + filename.precomposedStringWithCanonicalMapping
        var bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }
}
