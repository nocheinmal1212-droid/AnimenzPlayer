import Combine

/// Maps queue and playback state to the existing on-disk preferences.
@MainActor
final class PlaybackSessionStore {
    struct Restoration {
        let isShuffled: Bool
        let repeatMode: RepeatMode
        let scope: PlaybackScope
        let lastTrack: Track?
        let lastPosition: Double
    }

    private let persistence: PersistenceStore
    private var scopeObservation: AnyCancellable?

    init(persistence: PersistenceStore) {
        self.persistence = persistence
    }

    func observeScope(_ scopes: Published<PlaybackScope>.Publisher) {
        scopeObservation = scopes.dropFirst().sink { [weak self] scope in
            let query: String?
            if case .search(let searchQuery, _) = scope {
                query = searchQuery
            } else {
                query = nil
            }
            self?.persistence.update { $0.lastScopeQuery = query }
        }
    }

    func restoration(in tracks: [Track]) -> Restoration {
        let state = persistence.state
        let scope: PlaybackScope
        if let query = state.lastScopeQuery {
            let results = SearchEngine.rank(query, in: tracks)
            scope = results.isEmpty ? .all : .search(query: query, results: results)
        } else {
            scope = .all
        }

        return Restoration(
            isShuffled: state.isShuffled,
            repeatMode: state.repeatMode,
            scope: scope,
            lastTrack: state.lastTrack?.resolve(in: tracks),
            lastPosition: state.lastPosition
        )
    }

    func saveShuffle(_ isShuffled: Bool) {
        persistence.update { $0.isShuffled = isShuffled }
    }

    func saveRepeatMode(_ repeatMode: RepeatMode) {
        persistence.update { $0.repeatMode = repeatMode }
    }

    func savePositionIfDue(_ time: Double, for track: Track) {
        if let saved = persistence.state.trackPositions[track.savedReference],
            (saved / 5).rounded(.down) == (time / 5).rounded(.down)
        {
            return
        }
        saveTrack(track, position: time)
    }

    func saveTrack(_ track: Track, position: Double) {
        guard position.isFinite, position >= 0 else { return }
        let reference = track.savedReference
        persistence.update {
            $0.lastTrack = reference
            $0.trackPositions[reference] = position
        }
    }

    func flush(track: Track?, position: Double) {
        if let track { saveTrack(track, position: position) }
        persistence.flush()
    }
}
