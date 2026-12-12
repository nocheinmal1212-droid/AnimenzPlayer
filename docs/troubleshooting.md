# Troubleshooting

See the [README](../README.md) for normal setup and [Contributing](../CONTRIBUTING.md#running-tests) for running the existing test target.

## macOS: playback recovery and sleep

Playback failures, including failed-to-finish notifications whose item status stays
“ready,” trigger bounded recovery while playback is still requested. There are
at most three attempts per Play request or track, with 1-, 2-, and 4-second delays
and an 8-second progress timeout for each attempt. The first attempt reuses a ready
player; subsequent attempts rebuild the player and restore the track position.
Actual media-time advancement confirms recovery. Exhaustion stops retrying and
shows the playback error; pressing Play starts a fresh attempt budget.

System sleep suspends playback and retries. Waking resumes recovery only when
playback is still requested. Pause (including media controls and sleep-timer
expiration), Stop, or selecting another track invalidates pending retries and seek
completions. A pending track load cannot override a later Pause. The Pause control
remains available during recovery.

A paired macOS activity assertion prevents idle system sleep while playing or
attempting recovery. It is released on pause, system sleep, retry backoff, exhaustion,
and teardown. Display sleep and explicit system sleep remain available. Recovery
and assertion changes are included in exported diagnostics.

## macOS: export playback diagnostics

The macOS app records playback diagnostics automatically in both Debug and Release builds.
If playback starts pausing or restarting unexpectedly, note the approximate time and choose
**Playback → Export Debug Log…**. Save the text file and include it with the bug report.
You can restart the app first if necessary: export includes retained events from earlier launches.
Canceling the save panel leaves the logs untouched, and exporting does not stop playback.

The log records interface/menu/media-control commands, automatic queue advancement,
sleep-timer actions, load and seek requests, actual player state, waiting reasons,
playback errors, macOS sleep/wake, and default audio-output changes. A small status
sample runs every 15 seconds while playback is requested; it reports lack of progress
without trying to restart audio. Timestamps, process-uptime values, session IDs, and
request IDs make it possible to distinguish app commands from player state changes.

Logs stay on the device in the app's Application Support directory under
`<bundle-id>/PlaybackDiagnostics/`. A sandboxed build normally places this inside
`~/Library/Containers/<bundle-id>/Data/Library/Application Support/`.
Three rotating files retain up to approximately 6 MiB total; oldest events are replaced
when the limit is reached. Disk writes run on a utility queue, with a bounded pending
event count. Export reports write failures, and subsequent accepted events report
any events dropped during a logging backlog. Logging continues after export.

Exports contain hashed track filenames, not track titles, full file paths, artwork,
or audio. Error logging keeps domains/codes rather than raw error descriptions.
Nothing is uploaded automatically. The instrumentation is passive and does not
change playback or implement automatic recovery.

## No tracks at launch

The runtime catalog lives in `Library/` beside `player-state.v2.json` in the app's Application Support directory. Each complete item package contains its media and manifest. The app skips incomplete or invalid packages. A fresh install can seed Music from the first migration-capable build. The local Music source is excluded from Git and should be included in that build for an existing installation.

If Music is missing during the first migration, inspect `Contents/Resources` inside the Mac app or the iOS app bundle. The audio belongs directly inside a bundled `Music` directory or at the resource root. Confirm the first migration build includes the supported files. If a copy fails, the app can still play bundled tracks and retries migration the next time it opens. See [Bundled Music migration](../README.md#bundled-music-migration).

If a bundled course is missing, check for `Contents/Resources/lectures` in the Mac app or `lectures` at the root of the iOS app bundle. Each lecture needs an item manifest and its audio file inside a lowercase UUID directory. Rebuild with the local `AnimenzPlayer/lectures/` folder present. See [Library package format](architecture.md#runtime-library-discovery).

## An unexpected lecture speed

Open the speed control and check **This Course**. A course override takes precedence over **Default Speed**. Choose **Use Default** to follow the global setting. Check the speed separately on each device because the preferences are stored locally.

## Missing asset catalog

`AnimenzPlayer/Assets.xcassets/` is also excluded from Git. If Xcode reports missing AppIcon or AccentColor assets, create a local catalog in that location with the corresponding sets. Keep personal assets out of the cleanup change.

## iOS background audio

The checked-in `AnimenzPlayer/Info.plist` already contains `UIBackgroundModes = [audio]`, and the project uses that plist. If background playback fails after changing project settings, verify the built plist and the target's **Audio, AirPlay, and Picture in Picture** background mode. The engine configures `.playback` on the iOS audio session.

## Device pairing

Keep the Mac app open and sharing, with both devices awake on the same local network. On iPhone, check Local Network access in **Settings → Privacy & Security → Local Network**. On Mac, check **System Settings → Privacy & Security → Local Network**. Reopen Device Pairing after allowing access. Some guest and public networks keep devices isolated from one another.

If the code expired, generate a fresh pairing code. If the Mac has revoked the pairing, choose **Forget Mac** on the iPhone and pair again. If a development build reports a Keychain error, check the app is signed with the existing development identity and unlock Keychain if prompted.

If library transfer stops, check the Mac is still awake and sharing and the iPhone has space for the next item. Bring the app to the foreground or choose **Retry Transfer** in **Device Pairing**. Items already copied are available while you retry.

## XCTest build errors

For `Unable to find module dependency: 'XCTest'`, confirm test files belong only to `AnimenzPlayerTests`, not the app target. The checked-in test target already configures its Test Host and Bundle Loader; avoid creating a second target.

For an unresolved `@testable import AnimenzPlayer`, verify Debug **Enable Testability**, then clean the build folder and rebuild.

If `xcodebuild` reports that the active developer directory is Command Line Tools, use full Xcode. A per-command `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` override works when Xcode is installed at that path.

## Search and scope

Alias matching depends on each track's derived show. If `AOT` does not find a track, check its parsed title and the known names in `ShowCatalog`; literal title substring search remains available. Aliases inside multi-word queries are not expanded.

The scope chip resolves aliases through `ShowCatalog`. Queries that are not recognized aliases appear as quoted raw text. Clearing the search field intentionally leaves the scope unchanged; press X on the scope chip to return playback to the full library.

Ambient artwork follows the active search scope and its `themedBackgroundsEnabled` UserDefaults preference.

## Saved position or preferences are lost

State lives at Application Support / `<bundle-id>` / `player-state.v2.json`, using the sandboxed container where applicable. On macOS a sandboxed build normally uses `~/Library/Containers/<bundle-id>/Data/Library/Application Support/` as its base. Migration reads and retains the earlier `player-state.versioned.json` and `player-state.json` files.

If preferences or resume state look reset, inspect local diagnostics for a saved-state read failure. The app preserves unreadable, malformed, and unsupported files and keeps changes in memory for that session. Copy the state files before investigating. A forced termination can lose recent progress since the last flush.
