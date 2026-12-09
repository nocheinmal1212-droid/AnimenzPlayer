import Combine
import Foundation

/// Owns favorites and recent plays and resolves them against the current library.
@MainActor
final class LibraryListeningState: ObservableObject {
    @Published private(set) var favorites: Set<URL>
    @Published private(set) var recentlyPlayed: [URL]

    private let persistence: PersistenceStore
    private let recentLimit = 50

    init(persistence: PersistenceStore) {
        self.persistence = persistence
        self.favorites = persistence.state.favorites
        self.recentlyPlayed = persistence.state.recentlyPlayed
    }

    func toggleFavorite(_ track: Track) -> Bool {
        let added = !favorites.contains(track.url)
        if added {
            favorites.insert(track.url)
        } else {
            favorites.remove(track.url)
        }
        let snapshot = favorites
        persistence.update { $0.favorites = snapshot }
        return added
    }

    func recordPlay(_ track: Track) {
        var list = recentlyPlayed
        list.removeAll { $0 == track.url }
        list.insert(track.url, at: 0)
        recentlyPlayed = Array(list.prefix(recentLimit))
        let snapshot = recentlyPlayed
        persistence.update { $0.recentlyPlayed = snapshot }
    }

    func favoriteTracks(in tracks: [Track]) -> [Track] {
        tracks.filter { favorites.contains($0.url) }
    }

    func recentlyPlayedTracks(in tracks: [Track]) -> [Track] {
        let byURL = Dictionary(uniqueKeysWithValues: tracks.map { ($0.url, $0) })
        return recentlyPlayed.compactMap { byURL[$0] }
    }
}
