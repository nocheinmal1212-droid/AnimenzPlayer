/// Captures the coordinator state attached to intent and playback events.
struct PlayerDiagnosticsContext {
    let displayedTrack: Track?
    let queue: PlayQueue
    let repeatMode: RepeatMode
    let isShuffled: Bool
    let isPlaying: Bool
    let position: Double
    let timerMode: SleepTimer.Mode?

    func record(_ event: String, fields: [String: String]) {
        PlaybackDiagnostics.record(
            event,
            [
                "displayedTrack": PlaybackDiagnostics.trackID(displayedTrack?.url),
                "queueTrack": PlaybackDiagnostics.trackID(queue.current?.url),
                "queuePosition": String(queue.position),
                "queueCount": String(queue.count),
                "repeatMode": String(describing: repeatMode),
                "shuffled": String(isShuffled),
                "reportedPlaying": String(isPlaying),
                "position": String(position),
                "sleepTimer": String(describing: timerMode),
            ].merging(fields) { _, eventValue in eventValue })
    }

    static func errorFields(_ error: PlayerError) -> [String: String] {
        let kind: String
        switch error {
        case .loadFailed: kind = "loadFailed"
        case .playbackFailed: kind = "playbackFailed"
        case .noTracksAvailable: kind = "noTracksAvailable"
        }
        return ["type": kind]
    }
}
