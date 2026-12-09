import Combine
import Foundation

/// Owns favorites and recent plays and resolves them against the current library.
@MainActor
final class LibraryListeningState: ObservableObject {
    @Published private var favorites: Set<SavedTrackReference>
    @Published private var recentlyPlayed: [SavedTrackReference]

    private let persistence: PersistenceStore
    private let recentLimit = 50

    init(persistence: PersistenceStore) {
        self.persistence = persistence
        self.favorites = persistence.state.favorites
        self.recentlyPlayed = persistence.state.recentlyPlayed
    }

    func toggleFavorite(_ track: Track) -> Bool {
        let reference = track.savedReference
        let added = !favorites.contains(reference)
        if added {
            favorites.insert(reference)
        } else {
            favorites.remove(reference)
        }
        let snapshot = favorites
        persistence.update { $0.favorites = snapshot }
        return added
    }

    func recordPlay(_ track: Track) {
        var list = recentlyPlayed
        let reference = track.savedReference
        list.removeAll { $0 == reference }
        list.insert(reference, at: 0)
        recentlyPlayed = Array(list.prefix(recentLimit))
        let snapshot = recentlyPlayed
        persistence.update { $0.recentlyPlayed = snapshot }
    }

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains(track.savedReference)
    }

    func favoriteTracks(in tracks: [Track]) -> [Track] {
        tracks.filter(isFavorite)
    }

    func recentlyPlayedTracks(in tracks: [Track]) -> [Track] {
        let byReference = Dictionary(grouping: tracks, by: \.savedReference)
        return recentlyPlayed.compactMap { reference in
            guard let matches = byReference[reference], matches.count == 1 else { return nil }
            return matches.first
        }
    }
}
