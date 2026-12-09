import Foundation
import Combine

/// Routes user and system intents to the queue and playback engine, and
/// publishes the resulting state for SwiftUI.
@MainActor
final class PlayerViewModel: ObservableObject {
    // MARK: - UI state

    @Published private(set) var currentTrack: Track?
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var duration: Double = 0
    @Published var currentError: PlayerError?

    @Published var isShuffled: Bool = false {
        didSet {
            guard isShuffled != queue.isShuffled else { return }
            queue.setShuffled(isShuffled)
            session.saveShuffle(isShuffled)
        }
    }

    var tracks: [Track] { library.tracks }

    /// Playback progress carrier. Kept on a dedicated observable so 4 Hz
    /// engine ticks don't invalidate every view that observes `self`.
    /// See `PlaybackProgressModel` for rationale.
    let progressModel = PlaybackProgressModel()

    /// Forwarder for existing call sites (tests, persistence,
    /// `previous()`'s "restart if >3s in" check). Writes must go through
    /// `progressModel.progress` directly so SwiftUI subscribes correctly.
    var progress: Double {
        get { progressModel.progress }
        set { progressModel.progress = newValue }
    }

    // MARK: - Preferences and history

    /// Repeat mode. Persisted.
    @Published var repeatMode: RepeatMode = .off {
        didSet {
            guard oldValue != repeatMode else { return }
            session.saveRepeatMode(repeatMode)
        }
    }

    var favorites: Set<URL> { Set(favoriteTracks.map(\.url)) }
    var recentlyPlayed: [URL] { recentlyPlayedTracks.map(\.url) }

    /// Exposed so views can observe the countdown / start / stop.
    let sleepTimer: SleepTimer

    // MARK: - Playback scope

    /// What subset of the library playback is currently traversing. Default
    /// is `.all`. Changed by `play(_:inScope:)` (set) and `clearScope()`
    /// (reset). Persisted to disk as `lastScopeQuery` — only `.search` is
    /// serialized because the others are re-derivable.
    @Published private(set) var currentScope: PlaybackScope = .all

    // MARK: - Collaborators

    private let library: LibraryStore
    private let engine: PlaybackEngine
    private let session: PlaybackSessionStore
    private let listeningState: LibraryListeningState
    private let nowPlaying: NowPlayingController
    private var queue = PlayQueue()

    private var cancellables: Set<AnyCancellable> = []
    private(set) var playbackTask: Task<Void, Never>?
    private var playbackRequest = 0
    private var shouldAutoplay = false

    // MARK: - Init

    /// Designated initializer. Takes every collaborator explicitly — no
    /// default values, because default-argument expressions are evaluated in
    /// a synchronous nonisolated context and would refuse to call the
    /// `@MainActor`-isolated inits of the stores.
    init(
        library: LibraryStore,
        engine: PlaybackEngine,
        persistence: PersistenceStore,
        nowPlaying: NowPlayingController,
        sleepTimer: SleepTimer
    ) {
        self.library = library
        self.engine = engine
        self.session = PlaybackSessionStore(persistence: persistence)
        self.listeningState = LibraryListeningState(persistence: persistence)
        self.nowPlaying = nowPlaying
        self.sleepTimer = sleepTimer

        bindEngine()
        bindLibrary()
        bindSystemIntents()
        nowPlaying.observePlayback(
            track: $currentTrack,
            isPlaying: $isPlaying,
            progress: progressModel.$progress,
            currentMetadata: { [weak self] in
                guard let self else { return nil }
                return (self.currentTrack?.id, self.duration)
            }
        )
        session.observeScope($currentScope)
        observeLibraryReloads()
        restorePlayback()
    }

    /// Convenience initializer for the standard runtime configuration. The
    /// body runs in `@MainActor` context, so it *can* construct the
    /// main-actor-isolated stores — which is what lets us avoid the
    /// default-argument problem above.
    convenience init() {
        self.init(
            library: LibraryStore(),
            engine: AVPlayerEngine(),
            persistence: PersistenceStore(),
            nowPlaying: NowPlayingController(),
            sleepTimer: SleepTimer()
        )
    }

    /// Convenience init for call sites
    /// (previews, tests) that do not need system integration collaborators
    /// continue to compile. New code should use the designated init.
    convenience init(
        library: LibraryStore,
        engine: PlaybackEngine,
        persistence: PersistenceStore
    ) {
        self.init(
            library: library,
            engine: engine,
            persistence: persistence,
            nowPlaying: NowPlayingController(),
            sleepTimer: SleepTimer()
        )
    }

    // MARK: - Intents

    /// Backward-compatible play entry point. Equivalent to playing within
    /// `.all` scope.
    func play(_ track: Track) {
        play(track, inScope: .all)
    }

    func togglePlayPause(source: String = "interface") {
        logContext("intent.toggle", ["source": source])
        if shouldAutoplay || engine.isPlaying {
            pausePlayback()
        } else {
            requestPlay()
        }
    }

    private func pausePlayback() {
        shouldAutoplay = false
        engine.pause()
        isPlaying = false
    }

    private func requestPlay() {
        shouldAutoplay = true
        if playbackTask != nil {
            isPlaying = true  // The load may finish, but only this intent can start it.
        } else if currentTrack != nil {
            engine.play()
        } else if let first = queue.current ?? tracks.first {
            _ = queue.jump(to: first)
            startPlayback(first)
        } else {
            shouldAutoplay = false
        }
    }

    func next(source: String = "interface") {
        logContext("intent.next", ["source": source])
        guard let track = queue.advance() else { return }
        startPlayback(track)
    }

    func previous(source: String = "interface") {
        logContext("intent.previous", ["source": source])
        // >3s in: restart current track instead of going back — matches
        // iOS Music and the original app's behavior.
        if progress > 3 {
            Task { await engine.seek(to: 0) }
            progressModel.progress = 0
            return
        }
        guard let track = queue.retreat() else { return }
        startPlayback(track)
    }

    func seek(to time: Double, source: String = "interface") {
        logContext("intent.seek", ["source": source, "target": String(time)])
        progressModel.progress = time
        Task { await engine.seek(to: time) }
    }

    // MARK: - Preferences and timer intents

    /// Cycle repeat mode: off → all → one → off.
    func cycleRepeatMode() {
        repeatMode = repeatMode.cycled
    }

    func isFavorite(_ track: Track) -> Bool {
        listeningState.isFavorite(track)
    }

    func toggleFavorite(_ track: Track) {
        if listeningState.toggleFavorite(track) {
            Haptics.play(.success)
        }
    }

    var favoriteTracks: [Track] {
        listeningState.favoriteTracks(in: tracks)
    }

    var recentlyPlayedTracks: [Track] {
        listeningState.recentlyPlayedTracks(in: tracks)
    }

    func startSleepTimer(_ mode: SleepTimer.Mode) {
        logContext("sleep_timer.start", ["mode": String(describing: mode)])
        sleepTimer.start(mode)
    }

    func cancelSleepTimer() {
        logContext("sleep_timer.cancel")
        sleepTimer.stop()
    }

    // MARK: - Scope intents

    /// Play `track`, restricting the queue to `scope`'s tracks. Next /
    /// previous / shuffle / repeat subsequently act within scope.
    ///
    /// If `scope`'s track list is empty or doesn't contain `track`,
    /// surfaces `.noTracksAvailable` and leaves the queue untouched.
    func play(_ track: Track, inScope newScope: PlaybackScope) {
        logContext("intent.select_track", ["source": "interface", "targetTrack": PlaybackDiagnostics.trackID(track.url)])
        let scopeTracks = tracksForScope(newScope)
        guard !scopeTracks.isEmpty, scopeTracks.contains(track) else {
            currentError = .noTracksAvailable
            return
        }
        // `preservingCurrent: false` resets position to 0 and rebuilds the
        // shuffle order for the new list; jump(to:) then lands the play
        // head on the requested track.
        queue.setTracks(scopeTracks, preservingCurrent: false)
        if currentScope != newScope {
            currentScope = newScope
        }
        guard queue.jump(to: track) != nil else {
            currentError = .noTracksAvailable
            return
        }
        startPlayback(track)
    }

    /// Reset scope to `.all`, preserving the currently-playing track.
    /// Called by the ScopeIndicator's "X" button.
    func clearScope() {
        guard currentScope != .all else { return }
        queue.setTracks(tracks, preservingCurrent: true)
        currentScope = .all
    }

    // MARK: - Lifecycle hooks

    /// Call from `ScenePhase == .background` (or app termination on macOS) to
    /// make sure last-position state hits disk before the process is snapshotted.
    func flushPendingState() {
        let track = playbackTask == nil ? currentTrack : nil
        session.flush(track: track, position: progress)
    }

    // MARK: - Engine wiring

    private func bindEngine() {
        engine.onTimeChange = { [weak self] time in
            guard let self else { return }
            self.progressModel.progress = time
            guard self.playbackTask == nil, self.currentTrack != nil else { return }
            self.session.savePositionIfDue(time)
        }
        engine.onDurationChange = { [weak self] dur in
            self?.duration = dur
        }
        engine.onPlayingChange = { [weak self] playing in
            guard let self else { return }
            if self.playbackTask == nil { self.shouldAutoplay = playing }
            self.isPlaying = playing || (self.playbackTask != nil && self.shouldAutoplay)
        }
        engine.onFinish = { [weak self] in
            self?.handleTrackFinished()
        }
        engine.onError = { [weak self] err in
            self?.logContext("coordinator.error", PlayerDiagnosticsContext.errorFields(err))
            self?.currentError = err
        }
    }

    private func bindLibrary() {
        listeningState.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // When the library finishes (re-)scanning, refresh the queue while
        // preserving the currently-playing track if it survived the rescan.
        library.$tracks
            .sink { [weak self] tracks in
                self?.queue.setTracks(tracks, preservingCurrent: true)
            }
            .store(in: &cancellables)
    }

    // MARK: - System integration bindings

    private func bindSystemIntents() {
        // Route remote-control events (headphones, lock screen, Control Center,
        // etc.) into the existing intents.
        nowPlaying.onCommand = { [weak self] intent in
            guard let self else { return }
            self.logContext("intent.remote", ["command": String(describing: intent)])
            switch intent {
            case .play: self.requestPlay()
            case .pause: self.pausePlayback()
            case .toggle: self.togglePlayPause(source: "remote")
            case .next: self.next(source: "remote")
            case .previous: self.previous(source: "remote")
            case .seek(let t): self.seek(to: t, source: "remote")
            }
        }

        // Interruption handling (iOS only at runtime; callback fires never on macOS).
        nowPlaying.onInterruption = { [weak self] intent in
            guard let self else { return }
            switch intent {
            case .began:
                // System took the audio focus — pause so we don't try to
                // play silently underneath a phone call.
                self.engine.pause()
            case .endedResume:
                // System says it's OK to resume. Only do so if we were
                // mid-track (avoid a surprise playback start after cold launch).
                if self.currentTrack != nil {
                    self.engine.play()
                }
            case .endedHold:
                break  // User can hit play themselves.
            }
        }

        // When the sleep timer expires, pause playback and notify haptically.
        sleepTimer.onExpire = { [weak self] in
            self?.logContext("sleep_timer.expired")
            self?.pausePlayback()
            Haptics.play(.warning)
        }
    }

    /// The initial library snapshot is handled by restoration.
    private func observeLibraryReloads() {
        library.$tracks
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                self.reapplyScopeAfterLibraryChange()
            }
            .store(in: &cancellables)
    }

    /// Called when a track finishes naturally. Consults repeat mode and the
    /// sleep timer. Sleep-timer expiration takes precedence — if the user set
    /// "end of track", we don't start the next one even if repeat mode would
    /// normally advance.
    private func handleTrackFinished() {
        logContext("queue.track_finished")
        let wasEndOfTrackTimer: Bool
        if case .endOfTrack = sleepTimer.mode { wasEndOfTrackTimer = true } else { wasEndOfTrackTimer = false }

        // Let the sleep timer fire first (synchronous onExpire → engine.pause).
        sleepTimer.handleTrackFinished()

        if wasEndOfTrackTimer {
            // User explicitly asked to stop at end of track. Respect that
            // instead of advancing per repeat mode.
            return
        }

        let outcome = queue.advanceForFinish(repeatMode: repeatMode)
        switch outcome {
        case .stop:
            logContext("queue.stop_at_end")
            pausePlayback()
        // Leave `currentTrack` where it is so the player bar persists
        // with the "paused at the end" state.
        case .play(let track):
            logContext("queue.autoplay", ["targetTrack": PlaybackDiagnostics.trackID(track.url)])
            startPlayback(track)
        }
    }

    private func restorePlayback() {
        let state = session.restoration(in: tracks)

        // These setters also restore queue shuffle and re-save the same preferences.
        if isShuffled != state.isShuffled {
            isShuffled = state.isShuffled
        }
        if repeatMode != state.repeatMode {
            repeatMode = state.repeatMode
        }
        if case .search(_, let results) = state.scope {
            queue.setTracks(results, preservingCurrent: true)
            currentScope = state.scope
        }

        guard let track = state.lastTrack else { return }

        // Prime the player with the last track at its last position, paused.
        queue.jump(to: track)
        let position = state.lastPosition

        playbackRequest &+= 1
        let revision = playbackRequest
        playbackTask = Task { [weak self, engine] in
            defer { if self?.playbackRequest == revision { self?.playbackTask = nil } }
            let request = UUID().uuidString
            self?.logContext(
                "restore.started",
                ["request": request, "targetTrack": PlaybackDiagnostics.trackID(track.url), "position": String(position)])
            do {
                try await engine.load(url: track.url)
                guard !Task.isCancelled, self?.playbackRequest == revision else { return }
                await engine.seek(to: position)
                guard !Task.isCancelled, self?.playbackRequest == revision else { return }
                await MainActor.run {
                    guard let self else { return }
                    self.currentTrack = track
                    self.progress = position
                    if self.shouldAutoplay { engine.play() }
                    self.logContext("restore.completed", ["request": request])
                }
            } catch {
                self?.logContext("restore.failed", ["request": request].merging(PlaybackDiagnostics.errorFields(error)) { _, new in new })
                // Restore is best-effort. Silent failure is acceptable.
            }
        }
    }

    // MARK: - Scope helpers

    /// Resolve a scope to its ordered list of tracks. Search scopes carry
    /// their own snapshot; the other cases derive from current state.
    private func tracksForScope(_ scope: PlaybackScope) -> [Track] {
        switch scope {
        case .all: return tracks
        case .favorites: return favoriteTracks
        case .recent: return recentlyPlayedTracks
        case .search(_, let results): return results
        }
    }

    /// Rebuilds the queue after a library rescan so playback never points at
    /// stale URLs. For `.search`, re-ranks with the new library; if nothing
    /// matches any more, silently drops back to `.all`.
    private func reapplyScopeAfterLibraryChange() {
        switch currentScope {
        case .all:
            // Handled by the bindLibrary sink; nothing to do.
            return
        case .favorites, .recent:
            queue.setTracks(tracksForScope(currentScope), preservingCurrent: true)
        case .search(let query, _):
            let fresh = SearchEngine.rank(query, in: library.tracks)
            if fresh.isEmpty {
                clearScope()
            } else {
                queue.setTracks(fresh, preservingCurrent: true)
                currentScope = .search(query: query, results: fresh)
            }
        }
    }

    // MARK: - Diagnostics

    private func logContext(_ event: String, _ extra: [String: String] = [:]) {
        PlayerDiagnosticsContext(
            displayedTrack: currentTrack,
            queue: queue,
            repeatMode: repeatMode,
            isShuffled: isShuffled,
            isPlaying: isPlaying,
            position: progress,
            timerMode: sleepTimer.mode
        ).record(event, fields: extra)
    }

    #if os(macOS)
    func exportDebugLog() {
        logContext("export.requested")
        engine.captureDiagnostics()
        MacPlaybackDiagnostics.shared.exportLog()
    }
    #endif

    // MARK: - Playback helper

    private func startPlayback(_ track: Track) {
        playbackRequest &+= 1
        let revision = playbackRequest
        playbackTask?.cancel()
        engine.pause()  // Cancel recovery before the replacement load starts.
        shouldAutoplay = true
        isPlaying = true
        playbackTask = Task { [weak self] in
            await self?.loadAndPlay(track, revision: revision)
        }
    }

    private func loadAndPlay(_ track: Track, revision: Int) async {
        defer { if playbackRequest == revision { playbackTask = nil } }
        guard revision == playbackRequest, !Task.isCancelled else { return }
        let request = UUID().uuidString
        let context = ["request": request, "targetTrack": PlaybackDiagnostics.trackID(track.url), "autoStart": String(shouldAutoplay)]
        logContext("coordinator.load_started", context)
        do {
            try await engine.load(url: track.url)
            guard revision == playbackRequest, !Task.isCancelled else { return }
            logContext("coordinator.load_returned", context)
            if shouldAutoplay { engine.play() }
            currentTrack = track
            progress = 0
            session.saveTrack(track, position: 0)
            listeningState.recordPlay(track)
            logContext("coordinator.load_committed", context)
        } catch is CancellationError {
            logContext("coordinator.load_cancelled", context)
        } catch let error as PlayerError {
            guard revision == playbackRequest else { return }
            shouldAutoplay = false
            isPlaying = false
            logContext("coordinator.load_failed", context.merging(PlayerDiagnosticsContext.errorFields(error)) { _, new in new })
            currentError = error
        } catch {
            guard revision == playbackRequest else { return }
            shouldAutoplay = false
            isPlaying = false
            logContext("coordinator.load_failed", context.merging(PlaybackDiagnostics.errorFields(error)) { _, new in new })
            currentError = .loadFailed(url: track.url, error: error)
        }
    }
}
