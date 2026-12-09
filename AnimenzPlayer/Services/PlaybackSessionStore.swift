import Combine

enum LectureListeningStatus: String, Codable {
    case unplayed
    case inProgress
    case finished
}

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

    var lectureStatusChanges: AnyPublisher<Void, Never> {
        persistence.$state
            .map(\.lectureStatuses)
            .removeDuplicates()
            .dropFirst()
            .map { _ in () }
            .eraseToAnyPublisher()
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

    func restoration(in tracks: [Track], lectureCourses: [LibraryStore.Course] = []) -> Restoration {
        let state = persistence.state
        let lastTrack = state.lastTrack?.resolve(in: tracks + lectureCourses.flatMap(\.tracks))
        let scope: PlaybackScope
        if let courseID = lastTrack?.courseID, let course = lectureCourses.first(where: { $0.id == courseID }) {
            scope = .course(id: course.id, title: course.title)
        } else if let query = state.lastScopeQuery {
            let results = SearchEngine.rank(query, in: tracks)
            scope = results.isEmpty ? .all : .search(query: query, results: results)
        } else {
            scope = .all
        }

        return Restoration(
            isShuffled: state.isShuffled,
            repeatMode: state.repeatMode,
            scope: scope,
            lastTrack: lastTrack,
            lastPosition: state.lastPosition
        )
    }

    func saveShuffle(_ isShuffled: Bool) {
        persistence.update { $0.isShuffled = isShuffled }
    }

    func saveRepeatMode(_ repeatMode: RepeatMode) {
        persistence.update { $0.repeatMode = repeatMode }
    }

    func position(for track: Track) -> Double {
        persistence.state.trackPositions[track.savedReference] ?? 0
    }

    func lectureStatus(for track: Track) -> LectureListeningStatus {
        guard track.courseID != nil else { return .unplayed }
        return persistence.state.lectureStatuses?[track.savedReference]
            ?? (position(for: track) > 0 ? .inProgress : .unplayed)
    }

    func savePositionIfDue(_ time: Double, for track: Track) {
        let state = persistence.state
        let firstLectureProgress = track.courseID != nil && time > 0 && state.lectureStatuses?[track.savedReference] == nil
        if !firstLectureProgress, let saved = state.trackPositions[track.savedReference],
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
            let hadProgress = $0.trackPositions[reference, default: 0] > 0
            $0.lastTrack = reference
            $0.trackPositions[reference] = position
            if track.courseID != nil, position > 0 || hadProgress, $0.lectureStatuses?[reference] == nil {
                var statuses = $0.lectureStatuses ?? [:]
                statuses[reference] = .inProgress
                $0.lectureStatuses = statuses
            }
        }
    }

    func finishLecture(_ track: Track) {
        guard track.courseID != nil else { return }
        let reference = track.savedReference
        persistence.update {
            $0.lastTrack = reference
            $0.trackPositions[reference] = 0
            var statuses = $0.lectureStatuses ?? [:]
            statuses[reference] = .finished
            $0.lectureStatuses = statuses
        }
    }

    func flush(track: Track?, position: Double) {
        if let track { saveTrack(track, position: position) }
        persistence.flush()
    }
}
