import Foundation
import MediaPlayer
import AVFoundation
import Combine

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

enum LectureSkipDirection: Equatable, Sendable {
    case backward
    case forward
}

/// Intents that a remote control can trigger. Pure enum so the receiver
/// (the view model) doesn't need to import MediaPlayer.
enum NowPlayingIntent: Equatable {
    case play
    case pause
    case toggle
    case next
    case previous
    case seek(Double)
    case skipLecture(LectureSkipDirection, seconds: Double)
    case changePlaybackRate(Double)
}

/// Intents emitted by `AVAudioSession` interruptions on iOS. On macOS
/// these never fire; the type still exists for a unified API.
enum InterruptionIntent: Equatable {
    case began  // lost audio — pause immediately
    case endedResume  // got it back and system says "resume"
    case endedHold  // got it back but system does not want us to resume
}

/// Wraps `MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`, and (on iOS)
/// `AVAudioSession` interruption observation behind a small interface the
/// view model can depend on without pulling in MediaPlayer.
///
/// The controller is passive — it only translates system events into
/// `NowPlayingIntent` / `InterruptionIntent` callbacks and pushes
/// state changes into the system. All decisions about what to *do* stay
/// in the view model.
@MainActor
final class NowPlayingController {
    var onCommand: ((NowPlayingIntent) -> Void)?
    var onInterruption: ((InterruptionIntent) -> Void)?

    private let info = MPNowPlayingInfoCenter.default()
    private let commands = MPRemoteCommandCenter.shared()

    private var observerTokens: [NSObjectProtocol] = []
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var playbackObservations: Set<AnyCancellable> = []
    private var artworkTask: Task<Void, Never>?
    private var isPlaying = false
    private var elapsedTime: Double = 0
    private var playbackRate: Double = 1

    init() {
        registerCommands()
        #if os(iOS)
        observeInterruptions()
        #endif
    }

    deinit {
        artworkTask?.cancel()
        // Detach remote-command targets so they don't retain us after
        // teardown. (`commandTargets` holds the opaque tokens returned by
        // `addTarget`; re-invoking removeTarget on the matching command
        // clears the handler.)
        for (command, token) in commandTargets {
            command.removeTarget(token)
        }
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    // MARK: - Playback state sync

    func observePlayback(
        track: Published<Track?>.Publisher,
        isPlaying: Published<Bool>.Publisher,
        progress: Published<Double>.Publisher,
        playbackRate: Published<Double>.Publisher,
        currentMetadata: @escaping () -> (trackID: Track.ID?, duration: Double)?
    ) {
        // Keep the latest time for immediate play, pause, and rate changes.
        // The engine reports at 4 Hz, so throttle time-only updates.
        progress
            .handleEvents(receiveOutput: { [weak self] time in self?.elapsedTime = time })
            .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in
                guard let self else { return }
                self.publish(self.info.nowPlayingInfo)
            }
            .store(in: &playbackObservations)

        Publishers.CombineLatest(isPlaying.removeDuplicates(), playbackRate.removeDuplicates())
            .sink { [weak self] playing, rate in
                guard let self else { return }
                self.isPlaying = playing
                self.playbackRate = rate
                self.publish(self.info.nowPlayingInfo)
            }
            .store(in: &playbackObservations)

        track.removeDuplicates()
            .sink { [weak self] track in
                guard let self else { return }
                self.artworkTask?.cancel()
                self.artworkTask = Task { [weak self] in
                    guard !Task.isCancelled, let metadata = currentMetadata(), metadata.trackID == track?.id else { return }
                    self?.update(track: track, artwork: nil, duration: metadata.duration)
                    guard let track, let artwork = await ArtworkCache.image(for: track, size: .full),
                        !Task.isCancelled, let metadata = currentMetadata(), metadata.trackID == track.id
                    else { return }
                    self?.update(track: track, artwork: artwork, duration: metadata.duration)
                }
            }
            .store(in: &playbackObservations)
    }

    private func update(track: Track?, artwork: PlatformImage?, duration: Double) {
        guard let track else {
            info.nowPlayingInfo = nil
            info.playbackState = .stopped
            return
        }

        var dict: [String: Any] = [:]
        dict[MPMediaItemPropertyTitle] = track.title
        dict[MPMediaItemPropertyAlbumTitle] = "Animenz"
        dict[MPMediaItemPropertyArtist] = "Animenz"
        dict[MPMediaItemPropertyPlaybackDuration] = duration

        if let artwork {
            // The modern initializer takes a `boundsSize` and a closure that
            // returns an appropriately-sized image. We cheat (and it's the
            // idiomatic cheat) by ignoring `requestedSize` and returning the
            // image we have — the system will scale it.
            let mpArtwork = MPMediaItemArtwork(boundsSize: artwork.size) { _ in
                artwork
            }
            dict[MPMediaItemPropertyArtwork] = mpArtwork
        }

        publish(dict)
    }

    private func publish(_ metadata: [String: Any]?) {
        guard var dict = metadata else { return }
        dict[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsedTime
        dict[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? playbackRate : 0
        dict[MPNowPlayingInfoPropertyDefaultPlaybackRate] = playbackRate
        info.nowPlayingInfo = dict
        info.playbackState = isPlaying ? .playing : .paused
    }

    // MARK: - Remote commands

    func updateLectureCommands(enabled: Bool, skipBackward: Double, skipForward: Double) {
        commands.changePlaybackRateCommand.isEnabled = enabled
        commands.skipBackwardCommand.preferredIntervals = [NSNumber(value: skipBackward)]
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: skipForward)]
        commands.skipBackwardCommand.isEnabled = enabled
        commands.skipForwardCommand.isEnabled = enabled
    }

    private func registerCommands() {
        // Toggle, rather than separate play/pause, because our UI is a
        // single toggle button. The sample code Apple ships (and the
        // glucode.com post the search returned) both recommend this for
        // toggle-style UIs — it prevents the system from showing two
        // separate play and pause buttons.
        add(commands.togglePlayPauseCommand) { [weak self] _ in
            self?.onCommand?(.toggle)
            return .success
        }
        add(commands.playCommand) { [weak self] _ in
            self?.onCommand?(.play)
            return .success
        }
        add(commands.pauseCommand) { [weak self] _ in
            self?.onCommand?(.pause)
            return .success
        }
        add(commands.nextTrackCommand) { [weak self] _ in
            self?.onCommand?(.next)
            return .success
        }
        add(commands.previousTrackCommand) { [weak self] _ in
            self?.onCommand?(.previous)
            return .success
        }

        // Enabling this adds the scrubber to Lock Screen / Control Center.
        add(commands.changePlaybackPositionCommand) { [weak self] event in
            guard let ev = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            self?.onCommand?(.seek(ev.positionTime))
            return .success
        }

        addSkipCommand(commands.skipBackwardCommand, direction: .backward)
        addSkipCommand(commands.skipForwardCommand, direction: .forward)

        let rateCommand = commands.changePlaybackRateCommand
        rateCommand.supportedPlaybackRates = LecturePlaybackSpeed.options.map { NSNumber(value: Float($0)) }
        let changePlaybackRate: @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] event in
            guard let event = event as? MPChangePlaybackRateCommandEvent,
                let rate = LecturePlaybackSpeed.validated(Double(event.playbackRate))
            else { return .commandFailed }
            guard event.command.isEnabled else { return .noActionableNowPlayingItem }
            Task { @MainActor [weak self] in
                guard let self, self.commands.changePlaybackRateCommand.isEnabled else { return }
                self.onCommand?(.changePlaybackRate(rate))
            }
            return .success
        }
        add(rateCommand, enabled: false, handler: changePlaybackRate)
    }

    private func addSkipCommand(_ command: MPSkipIntervalCommand, direction: LectureSkipDirection) {
        let handler: @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] event in
            guard let event = event as? MPSkipIntervalCommandEvent, event.interval.isFinite, event.interval > 0 else {
                return .commandFailed
            }
            guard event.command.isEnabled else { return .noActionableNowPlayingItem }
            let seconds = event.interval
            Task { @MainActor [weak self] in
                self?.onCommand?(.skipLecture(direction, seconds: seconds))
            }
            return .success
        }
        add(command, enabled: false, handler: handler)
    }

    private func add(
        _ command: MPRemoteCommand,
        enabled: Bool = true,
        handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus
    ) {
        command.isEnabled = enabled
        let token = command.addTarget(handler: handler)
        commandTargets.append((command, token))
    }

    // MARK: - Interruptions (iOS only)

    #if os(iOS)
    private func observeInterruptions() {
        let token = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.handleInterruption(note)
        }
        observerTokens.append(token)
    }

    private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
            let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeRaw)
        else {
            return
        }

        switch type {
        case .began:
            onInterruption?(.began)
        case .ended:
            // The `shouldResume` option tells us whether the system thinks
            // it's appropriate for us to start playing again. For phone
            // calls this is typically true; for Siri sometimes not.
            let optsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let opts = AVAudioSession.InterruptionOptions(rawValue: optsRaw)
            onInterruption?(opts.contains(.shouldResume) ? .endedResume : .endedHold)
        @unknown default:
            break
        }
    }
    #endif
}
