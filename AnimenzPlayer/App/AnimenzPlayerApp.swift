import SwiftUI

#if os(macOS)
import AppKit
#endif

@main
struct AnimenzPlayerApp: App {
    @StateObject private var player = PlayerViewModel()

    #if os(macOS)
    init() { MacPlaybackDiagnostics.shared.start() }
    #elseif os(iOS)
    init() { ReleaseSettings.refresh() }
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                #if os(macOS)
            .frame(minWidth: 500, minHeight: 600)
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            ReleaseAboutCommands()
            PlaybackCommands(player: player)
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

            Button("Next Track") { player.next(source: "menu_or_keyboard") }
                .keyboardShortcut(.rightArrow, modifiers: [.option, .command])

            Button("Previous Track") { player.previous(source: "menu_or_keyboard") }
                .keyboardShortcut(.leftArrow, modifiers: [.option, .command])

            Divider()

            Button("Shuffle") { player.isShuffled.toggle() }
                .keyboardShortcut("s", modifiers: [.command, .shift])

            Button("Cycle Repeat Mode") { player.cycleRepeatMode() }
                .keyboardShortcut("r", modifiers: [.command, .shift])

            Divider()

            Button(favoriteTitle) {
                if let track = player.currentTrack {
                    player.toggleFavorite(track)
                }
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .disabled(player.currentTrack == nil)

            Divider()

            Button("Export Debug Log…") { player.exportDebugLog() }
                .disabled(diagnostics.isExporting)
        }
    }
}

#endif
