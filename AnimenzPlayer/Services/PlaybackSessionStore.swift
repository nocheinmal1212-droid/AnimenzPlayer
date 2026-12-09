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
    private var positionWriteBucket = -1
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

    func savePositionIfDue(_ time: Double) {
        let bucket = Int(time) / 5
        guard bucket != positionWriteBucket else { return }
        positionWriteBucket = bucket
        persistence.update { $0.lastPosition = time }
    }

    func saveTrack(_ track: Track, position: Double) {
        persistence.update {
            $0.lastTrack = track.savedReference
            $0.lastPosition = position
        }
    }

    func flush(track: Track?, position: Double) {
        if let track { saveTrack(track, position: position) }
        persistence.flush()
    }
}
