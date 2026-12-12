import Combine
import SwiftUI

#if os(macOS)
import AppKit
#endif

@main
struct AnimenzPlayerApp: App {
    @StateObject private var services = Services()
    #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    #endif

    #if os(macOS)
    init() {
        if !Self.isTestHost { MacPlaybackDiagnostics.shared.start() }
    }
    #elseif os(iOS)
    init() {
        if !Self.isTestHost { ReleaseSettings.refresh() }
    }
    #endif

    private static var isTestHost: Bool {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        return environment["ANIMENZ_TEST_HOST"] == "1" || environment["XCTestConfigurationFilePath"] != nil
        #else
        return false
        #endif
    }

    private final class Services: ObservableObject {
        let player: PlayerViewModel
        let transferPairing: TransferPairing

        init() {
            // The test host leaves the actual library alone. Tests supply fixtures.
            let stateURL = AnimenzPlayerApp.isTestHost ? nil : PersistenceStore.defaultFileURL()
            let libraryRoot = stateURL?.deletingLastPathComponent().appendingPathComponent("Library", isDirectory: true)
            let bundledLecturesRoot = Bundle.main.resourceURL?.appendingPathComponent("lectures", isDirectory: true)
            let library =
                AnimenzPlayerApp.isTestHost
                ? LibraryStore(autoload: false)
                : LibraryStore(libraryRoot: libraryRoot, bundledLecturesRoot: bundledLecturesRoot)
            player = PlayerViewModel(
                library: library,
                engine: AVPlayerEngine(),
                persistence: PersistenceStore(fileURL: stateURL),
                lectureDefaults: AnimenzPlayerApp.isTestHost ? nil : .standard
            )
            transferPairing = TransferPairing(library: library)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(services.player)
                .environmentObject(services.transferPairing)
                #if os(macOS)
            .frame(minWidth: 500, minHeight: 600)
            .task {
                if !Self.isTestHost { services.transferPairing.restoreSharing() }
            }
                #elseif os(iOS)
            .onChange(of: scenePhase, initial: true) { _, phase in
                guard !Self.isTestHost else { return }
                if phase == .active { services.transferPairing.setForeground(true) }
                if phase == .background { services.transferPairing.setForeground(false) }
            }
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            ReleaseAboutCommands()
            PlaybackCommands(player: services.player)
        }
        #endif
    }
}

#if os(macOS)

private struct ReleaseAboutCommands: Commands {
    var body: some Commands {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ProcessInfo.processInfo.processName
        CommandGroup(replacing: .appInfo) {
            Button("About \(appName)") {
                let release = ReleaseInformation.current
                let credits = release.commit.map { "Commit \($0)" } ?? release.commitDisplayValue
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = .center
                NSApplication.shared.orderFrontStandardAboutPanel(options: [
                    .credits: NSAttributedString(
                        string: credits,
                        attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: paragraph]
                    )
                ])
            }
        }
    }
}

/// Playback commands for the macOS menu bar.
///
/// Shortcut choices
/// ----------------
/// Several "obvious" shortcuts conflict with standard macOS view behavior
/// and must be avoided:
///
/// - `⌘ ←` / `⌘ →` are intercepted by `List` and text fields for
///   beginning/end-of-line navigation. Picking them for skip silently does
///   nothing when the list has focus.
/// - `⌘ L` is used by many sidebar-driven apps and, more importantly, by
///   `TextField` for "go to end of line"; it gets swallowed by the search
///   box even when the field isn't visually focused.
///
/// The choices below use `⌥⌘` modifiers, which no system view claims:
///
/// | Action              | Shortcut   |
/// | ------------------- | ---------- |
/// | Play / Pause        | Space      |
/// | Next track          | ⌥⌘ →       |
/// | Previous track      | ⌥⌘ ←       |
/// | Faster lecture      | ⌥⌘ ↑       |
/// | Slower lecture      | ⌥⌘ ↓       |
/// | Shuffle             | ⇧⌘ S       |
/// | Cycle repeat mode   | ⇧⌘ R       |
/// | Toggle favorite     | ⇧⌘ L       |
///
/// Buttons are *always* present (disabled when there's no current track)
/// rather than conditionally inserted. SwiftUI re-registers shortcuts
/// whenever the command tree changes; conditional buttons cause the
/// shortcut to flicker off and on and can fail to fire depending on
/// timing. Unconditional + `.disabled` is the reliable pattern.
struct PlaybackCommands: Commands {
    @ObservedObject var player: PlayerViewModel
    @ObservedObject private var diagnostics = MacPlaybackDiagnostics.shared

    private var favoriteTitle: String {
        guard let track = player.currentTrack else {
            return "Add to Favorites"
        }
        return player.isFavorite(track)
            ? "Remove from Favorites"
            : "Add to Favorites"
    }

    var body: some Commands {
        CommandMenu("Playback") {
            Button(player.isPlaying ? "Pause" : "Play") {
                player.togglePlayPause(source: "menu_or_keyboard")
            }
            .keyboardShortcut(.space, modifiers: [])

            Button(player.isPlayingLecture ? "Next Lecture" : "Next Track") { player.next(source: "menu_or_keyboard") }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .command])

            Button(player.isPlayingLecture ? "Previous Lecture" : "Previous Track") { player.previous(source: "menu_or_keyboard") }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .command])

            Button("Skip Back \(player.lectureSkipInterval(.backward)) Seconds") { skipLecture(.backward) }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!player.canSkipLecture)

            Button("Skip Forward \(player.lectureSkipInterval(.forward)) Seconds") { skipLecture(.forward) }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!player.canSkipLecture)

            Menu("Skip Intervals") {
                LectureSkipOptions(player: player)
            }

            Button("Increase Lecture Speed") { player.stepLectureSpeed(by: 1) }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])
                .disabled(!player.isPlayingLecture || player.playbackRate == LecturePlaybackSpeed.options.last)

            Button("Decrease Lecture Speed") { player.stepLectureSpeed(by: -1) }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])
                .disabled(!player.isPlayingLecture || player.playbackRate == LecturePlaybackSpeed.options.first)

            Divider()

            Button("Shuffle") { player.isShuffled.toggle() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(player.isPlayingLecture)

            Button("Cycle Repeat Mode") { player.cycleRepeatMode() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(player.isPlayingLecture)

            Divider()

            Button(favoriteTitle) {
                if let track = player.currentTrack {
                    player.toggleFavorite(track)
                }
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .disabled(player.currentTrack == nil || player.isPlayingLecture)

            Divider()

            Button("Export Debug Log…") { player.exportDebugLog() }
                .disabled(diagnostics.isExporting)
        }
    }

    private func skipLecture(_ direction: LectureSkipDirection) {
        if NSApp.currentEvent?.type == .keyDown, NSApp.keyWindow?.firstResponder is NSTextView { return }
        player.skipLecture(direction, source: "menu_or_keyboard")
    }
}

#endif
