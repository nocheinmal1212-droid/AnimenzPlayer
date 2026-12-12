import SwiftUI

struct PlayerBarView: View {
    @EnvironmentObject var player: PlayerViewModel
    @ObservedObject var sleepTimer: SleepTimer
    @State private var artwork: PlatformImage?
    @State private var showSleepTimerSheet = false
    @State private var showSkipIntervals = false

    var body: some View {
        VStack(spacing: 14) {
            ArtworkView(image: artwork, size: 160, placeholderSymbol: player.isPlayingLecture ? "book.closed" : "music.note")
                .shadow(color: .black.opacity(0.3), radius: 18, y: 8)

            nowPlayingTitle
            sleepTimerStrip
            progressSlider
            if player.isPlayingLecture {
                lectureControls
            } else {
                musicControls
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background(artworkBackground)
        .clipped()
        #if os(iOS)
        .background(.regularMaterial, ignoresSafeAreaEdges: .bottom)
        #else
        .background(.regularMaterial, ignoresSafeAreaEdges: [])
        #endif
        .overlay(alignment: .top) { topDivider }  // hairline separator from the list
        .task(id: player.currentTrack?.id) {
            await loadArtwork()
        }
        .sheet(isPresented: $showSleepTimerSheet) {
            SleepTimerSheet()
                .environmentObject(player)
        }
        .sheet(isPresented: $showSkipIntervals) {
            NavigationStack {
                Form {
                    LectureSkipOptions(player: player)
                }
                .navigationTitle("Skip Intervals")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showSkipIntervals = false }
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 320, minHeight: 175)
            #endif
        }
    }

    // MARK: - Background

    /// Size the blurred artwork to the player so the image's natural size
    /// cannot affect the layout of the footer or list.
    private var artworkBackground: some View {
        GeometryReader { geo in
            if let artwork {
                Image(platformImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .blur(radius: 48)
                    .saturation(1.4)
                    .opacity(0.35)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.5), value: artwork != nil)
        .allowsHitTesting(false)
    }

    private var topDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
            .allowsHitTesting(false)
    }

    // MARK: - Subviews

    /// Title + "Now playing" caption, with a heart to the right that toggles
    /// favorite. Symmetric spacer on the left keeps the title optically centered.
    private var nowPlayingTitle: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 28, height: 28)

            VStack(spacing: 3) {
                Text(player.currentTrack?.title ?? "")
                    .font(.headline)
                    .lineLimit(1)
                Text(player.isPlaying ? "Now playing" : "Paused")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.5)
            }
            .frame(maxWidth: .infinity)

            if !player.isPlayingLecture, let track = player.currentTrack {
                Button {
                    player.toggleFavorite(track)
                } label: {
                    Image(systemName: player.isFavorite(track) ? "heart.fill" : "heart")
                        .foregroundStyle(
                            player.isFavorite(track)
                                ? Color.pink
                                : Color.primary.opacity(0.75)
                        )
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    player.isFavorite(track) ? "Remove from favorites" : "Add to favorites"
                )
            } else {
                Color.clear.frame(width: 28, height: 28)
            }
        }
    }

    /// Compact countdown strip shown only when a sleep timer is active.
    @ViewBuilder
    private var sleepTimerStrip: some View {
        if sleepTimer.mode != nil {
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption)

                Text(sleepTimerLabel)
                    .font(.caption.monospacedDigit())

                Spacer()

                Button {
                    player.cancelSleepTimer()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel sleep timer")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.08))
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var sleepTimerLabel: String {
        guard let mode = sleepTimer.mode else { return "" }
        switch mode {
        case .endOfTrack:
            return "Until end of track"
        case .duration:
            let r = max(0, Int(sleepTimer.remaining))
            let m = r / 60
            let s = r % 60
            return String(format: "Sleep in %d:%02d", m, s)
        }
    }

    @ViewBuilder
    private var progressSlider: some View {
        if player.duration > 0 {
            ScrubberSlider(
                progressModel: player.progressModel,
                duration: player.duration,
                onCommit: { player.seek(to: $0) }
            )
        }
    }

    private var musicControls: some View {
        HStack(spacing: 0) {
            shuffleButton.frame(maxWidth: .infinity)
            trackButton("Previous track", symbol: "backward.fill") { player.previous() }
                .frame(maxWidth: .infinity)
            playPauseButton.frame(maxWidth: .infinity)
            trackButton("Next track", symbol: "forward.fill") { player.next() }
                .frame(maxWidth: .infinity)
            repeatButton.frame(maxWidth: .infinity)
        }
        .font(.title2)
    }

    private var lectureControls: some View {
        ViewThatFits(in: .horizontal) {
            #if os(macOS)
            HStack(spacing: 6) {
                lectureSpeedMenu.frame(minWidth: 44, maxWidth: .infinity)
                trackButton("Previous Lecture", symbol: "backward.fill") { player.previous() }
                    .frame(minWidth: 44, maxWidth: .infinity)
                lectureTransport
                trackButton("Next Lecture", symbol: "forward.fill") { player.next() }
                    .frame(minWidth: 44, maxWidth: .infinity)
                Button {
                    showSleepTimerSheet = true
                } label: {
                    Image(systemName: timerSymbol)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sleep Timer")
                .frame(minWidth: 44, maxWidth: .infinity)
            }
            #endif

            HStack(spacing: 0) {
                lectureSpeedMenu.frame(minWidth: 44, maxWidth: .infinity)
                lectureTransport
                lectureMoreMenu.frame(minWidth: 44, maxWidth: .infinity)
            }

            VStack(spacing: 2) {
                lectureTransport
                HStack {
                    lectureSpeedMenu
                    lectureMoreMenu
                }
            }
        }
        .font(.title2)
    }

    private var lectureTransport: some View {
        HStack(spacing: 0) {
            skipButton(.backward)
            playPauseButton.frame(maxWidth: .infinity)
            skipButton(.forward)
        }
    }

    private var playPauseButton: some View {
        Button {
            player.togglePlayPause()
        } label: {
            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                .font(.system(size: 48))
                .symbolRenderingMode(.hierarchical)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }

    private func trackButton(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.play(.impactSoft)
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: player.isPlayingLecture ? 44 : nil, minHeight: player.isPlayingLecture ? 44 : nil)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    private func skipButton(_ direction: LectureSkipDirection) -> some View {
        let seconds = player.lectureSkipInterval(direction)
        let isBackward = direction == .backward
        return Button {
            player.skipLecture(direction)
            Haptics.play(.impactSoft)
        } label: {
            VStack(spacing: 1) {
                Image(systemName: isBackward ? "gobackward" : "goforward")
                Text(seconds, format: .number)
                    .font(.caption2.monospacedDigit())
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isBackward ? Text("Skip back \(seconds) seconds") : Text("Skip forward \(seconds) seconds"))
        .disabled(!player.canSkipLecture)
        .frame(maxWidth: .infinity)
    }

    private var timerSymbol: String {
        sleepTimer.mode == nil ? "moon" : "moon.zzz.fill"
    }

    private var lectureMoreMenu: some View {
        Menu {
            Button("Previous Lecture") { player.previous() }
            Button("Next Lecture") { player.next() }
            Button("Sleep Timer", systemImage: timerSymbol) { showSleepTimerSheet = true }
            Button("Skip Intervals") { showSkipIntervals = true }
        } label: {
            Image(systemName: sleepTimer.mode == nil ? "ellipsis.circle" : "moon.zzz.fill")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .accessibilityLabel("More")
        .accessibilityValue(sleepTimer.mode == nil ? Text("") : Text("Sleep timer active"))
    }

    private var lectureSpeedMenu: some View {
        let rate = LecturePlaybackSpeed.label(for: player.playbackRate)
        return Menu {
            LectureSpeedOptions(player: player)
        } label: {
            Text(verbatim: rate)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .accessibilityLabel("Playback Speed")
        .accessibilityValue(Text(verbatim: rate))
        .accessibilityIdentifier("lecturePlaybackSpeed")
        .help("Playback Speed")
    }

    private var shuffleButton: some View {
        Button {
            player.isShuffled.toggle()
        } label: {
            Image(systemName: "shuffle")
                .foregroundStyle(player.isShuffled ? Color.accentColor : Color.primary.opacity(0.75))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isShuffled ? "Shuffle on" : "Shuffle off")
    }

    private var repeatButton: some View {
        Button {
            player.cycleRepeatMode()
            Haptics.play(.selection)
        } label: {
            Image(systemName: player.repeatMode.systemImageName)
                .foregroundStyle(player.repeatMode.isActive ? Color.accentColor : Color.primary.opacity(0.75))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Repeat mode: \(player.repeatMode.rawValue)")
        .contextMenu {
            Button("Off") { player.repeatMode = .off }
            Button("Repeat All") { player.repeatMode = .all }
            Button("Repeat One") { player.repeatMode = .one }
            Divider()
            Button("Sleep Timer…") { showSleepTimerSheet = true }
        }
    }

    // MARK: - Loading

    @MainActor
    private func loadArtwork() async {
        artwork = nil
        guard let track = player.currentTrack else { return }
        let loaded = await ArtworkCache.image(for: track, size: .full)
        // Guard against a race where the user skipped to another track while loading.
        guard player.currentTrack?.id == track.id else { return }
        artwork = loaded
    }

    // MARK: - Helpers

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

#Preview {
    let player = PlayerViewModel(
        library: LibraryStore(autoload: false),
        engine: AVPlayerEngine(),
        persistence: PersistenceStore(fileURL: nil)
    )
    PlayerBarView(sleepTimer: player.sleepTimer)
        .environmentObject(player)
}
