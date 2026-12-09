import Combine
import Foundation
import OSLog

/// Persistent playback state. Pass a nil file URL for an in-memory store.
@MainActor
final class PersistenceStore: ObservableObject {
    struct State: Codable, Equatable {
        var lastTrack: SavedTrackReference?
        var trackPositions: [SavedTrackReference: Double] = [:]
        var lectureStatuses: [SavedTrackReference: LectureListeningStatus]?
        var isShuffled = false
        var repeatMode: RepeatMode = .off
        var favorites: Set<SavedTrackReference> = []
        var recentlyPlayed: [SavedTrackReference] = []
        var lastScopeQuery: String?

        var lastPosition: Double {
            lastTrack.flatMap { trackPositions[$0] } ?? 0
        }
    }

    private struct Version: Decodable {
        let version: Int
    }

    private struct VersionedState: Codable {
        let version: Int
        let state: State
    }

    private struct Version1Envelope: Decodable {
        let state: Version1State
    }

    private struct Version1State: Decodable {
        let lastTrack: SavedTrackReference?
        let lastPosition: Double
        let isShuffled: Bool
        let repeatMode: RepeatMode
        let favorites: Set<SavedTrackReference>
        let recentlyPlayed: [SavedTrackReference]
        let lastScopeQuery: String?

        var upgraded: State {
            var positions: [SavedTrackReference: Double] = [:]
            if let lastTrack, lastPosition.isFinite, lastPosition >= 0 {
                positions[lastTrack] = lastPosition
            }
            return State(
                lastTrack: lastTrack,
                trackPositions: positions,
                isShuffled: isShuffled,
                repeatMode: repeatMode,
                favorites: favorites,
                recentlyPlayed: recentlyPlayed,
                lastScopeQuery: lastScopeQuery
            )
        }
    }

    private struct LegacyState: Decodable {
        let state: Version1State

        private enum CodingKeys: String, CodingKey {
            case lastTrackURL, lastPosition, isShuffled, repeatMode, favorites, recentlyPlayed, lastScopeQuery
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let lastTrackURL = try container.decodeIfPresent(URL.self, forKey: .lastTrackURL)
            let lastPosition = try container.decode(Double.self, forKey: .lastPosition)
            let isShuffled = try container.decode(Bool.self, forKey: .isShuffled)
            let repeatMode: RepeatMode
            let favorites: [URL]
            let recentlyPlayed: [URL]
            // These three fields were introduced together. Earlier files omit all three.
            if container.contains(.repeatMode) || container.contains(.favorites) || container.contains(.recentlyPlayed) {
                repeatMode = try container.decode(RepeatMode.self, forKey: .repeatMode)
                favorites = try container.decode([URL].self, forKey: .favorites)
                recentlyPlayed = try container.decode([URL].self, forKey: .recentlyPlayed)
            } else {
                repeatMode = .off
                favorites = []
                recentlyPlayed = []
            }
            var seenRecentTracks: Set<SavedTrackReference> = []
            let recentTracks = recentlyPlayed.map(SavedTrackReference.init(url:)).filter { seenRecentTracks.insert($0).inserted }
            state = Version1State(
                lastTrack: lastTrackURL.map(SavedTrackReference.init(url:)),
                lastPosition: lastPosition,
                isShuffled: isShuffled,
                repeatMode: repeatMode,
                favorites: Set(favorites.map(SavedTrackReference.init(url:))),
                recentlyPlayed: recentTracks,
                lastScopeQuery: try container.decodeIfPresent(String.self, forKey: .lastScopeQuery)
            )
        }
    }

    private enum LoadError: Error {
        case unsupportedVersion
    }

    private static let currentVersion = 2
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "AnimenzPlayer",
        category: "persistence"
    )

    @Published private(set) var state: State

    private let versionedURL: URL?
    private let debouncer: Debouncer
    private var needsWrite = false

    /// The file URL identifies the legacy file. Both versioned files are its siblings.
    init(fileURL: URL? = PersistenceStore.defaultFileURL(), debounce: TimeInterval = 0.5) {
        debouncer = Debouncer(interval: debounce)
        guard let fileURL else {
            state = State()
            versionedURL = nil
            return
        }

        let base = fileURL.deletingPathExtension()
        let target = base.appendingPathExtension("v2.json")
        let version1 = base.appendingPathExtension("versioned.json")
        let decoder = JSONDecoder()
        do {
            if let data = try Self.readIfPresent(target) {
                guard try decoder.decode(Version.self, from: data).version == Self.currentVersion else {
                    throw LoadError.unsupportedVersion
                }
                state = try decoder.decode(VersionedState.self, from: data).state
            } else if let data = try Self.readIfPresent(version1),
                try !Self.wasWrittenLater(fileURL, than: version1)
            {
                guard try decoder.decode(Version.self, from: data).version == 1 else {
                    throw LoadError.unsupportedVersion
                }
                state = try decoder.decode(Version1Envelope.self, from: data).state.upgraded
                needsWrite = true
            } else if let data = try Self.readIfPresent(fileURL) {
                state = try decoder.decode(LegacyState.self, from: data).state.upgraded
                needsWrite = true
            } else {
                state = State()
            }
            versionedURL = target
        } catch {
            Self.reportFailure("load", error)
            state = State()
            versionedURL = nil
        }
    }

    /// Mutates state and schedules a debounced write.
    func update(_ transform: (inout State) -> Void) {
        var updated = state
        transform(&updated)
        guard updated != state else { return }
        state = updated
        needsWrite = true
        debouncer.schedule { [weak self] in
            self?.writeNow()
        }
    }

    /// Flush pending writes immediately when the app goes inactive.
    func flush() {
        debouncer.cancel()
        writeNow()
    }

    nonisolated static func defaultFileURL() -> URL? {
        let fm = FileManager.default
        guard
            let base = try? fm.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        else { return nil }

        let bundleID = Bundle.main.bundleIdentifier ?? "AnimenzPlayer"
        let directory = base.appendingPathComponent(bundleID, isDirectory: true)
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("player-state.json")
    }

    private func writeNow() {
        guard needsWrite, let versionedURL else { return }
        do {
            let payload = VersionedState(version: Self.currentVersion, state: state)
            let data = try JSONEncoder().encode(payload)
            try data.write(to: versionedURL, options: .atomic)
            needsWrite = false
        } catch {
            Self.reportFailure("write", error)
        }
    }

    private static func readIfPresent(_ url: URL) throws -> Data? {
        guard try attributesIfPresent(url) != nil else { return nil }
        // Detect a broken symlink or a file that disappeared after inspection as a
        // read failure, so a damaged or changing path cannot be replaced silently.
        return try Data(contentsOf: url)
    }

    private static func wasWrittenLater(_ url: URL, than versionedURL: URL) throws -> Bool {
        // An older build can still write its legacy file after another build has
        // created version 1. Only resolve that ordering before version 2 exists.
        guard let legacy = try attributesIfPresent(url)?[.modificationDate] as? Date,
            let versioned = try attributesIfPresent(versionedURL)?[.modificationDate] as? Date
        else { return false }
        return legacy > versioned
    }

    private static func attributesIfPresent(_ url: URL) throws -> [FileAttributeKey: Any]? {
        do {
            return try FileManager.default.attributesOfItem(atPath: url.path)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private static func reportFailure(_ operation: String, _ error: Error) {
        let details = error as NSError
        logger.error(
            "Saved state \(operation, privacy: .public) failed (\(details.domain, privacy: .public) \(details.code, privacy: .public))"
        )
        PlaybackDiagnostics.record("persistence.\(operation)_failed", PlaybackDiagnostics.errorFields(error))
    }
}

/// Coalesces successive writes on the main actor.
final class Debouncer {
    private let interval: TimeInterval
    private var workItem: DispatchWorkItem?

    init(interval: TimeInterval) {
        self.interval = interval
    }

    func schedule(_ action: @escaping () -> Void) {
        workItem?.cancel()
        let item = DispatchWorkItem(block: action)
        workItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + interval, execute: item)
    }

    func cancel() {
        workItem?.cancel()
        workItem = nil
    }
}
