# Architecture

This guide describes the current implementation. The app is a SwiftUI interface around a main-actor coordinator and narrowly scoped collaborators.

## Components

| Component | Responsibility |
| --- | --- |
| `AnimenzPlayerApp` | App lifetime, app-owned storage configuration, coordinator injection, macOS commands and diagnostics startup, and iOS release Settings refresh |
| `PlayerViewModel` | User and system intents, queue/scope coordination, async load cancellation, and published UI state |
| `PlaybackProgressModel` | Separately observed playback progress, so frequent engine ticks do not invalidate every coordinator observer |
| `LibraryStore` | Bundled migration at startup and publication of Music and ordered Lecture courses in one snapshot after catalog changes |
| `RuntimeLibrary` | Validation, installation, removal, discovery, and transfer of item packages in app-owned storage |
| `BundledMusicMigration` | One-time copy of bundled Music and artwork into runtime item packages |
| `TransferPairing` | Sharing, discovery, foreground pull, and Device Pairing intents and lifetimes |
| `TransferDiscovery` / `TransferListener` / `TransferConnection` | Bonjour discovery and advertising, pinned TLS, and bounded requests and file streams |
| `TransferIdentity` / `TransferKeychain` | Mac TLS identity generation and device-local storage of the identity and pairing credentials |
| `TransferPairingProtocol` | Versioned pairing requests, time-limited invitations, credential issuance, and authentication |
| `TransferMediaProtocol` / `TransferMediaServer` / `TransferMediaClient` | Authenticated catalog pages, transfer descriptors, and media requests |
| `TransferMediaPull` | Foreground pull ordering, cancellation, staging, duplicate checks, and installation |
| `Track` / `ShowCatalog` | Playback item metadata, course identity, and Music show membership, names, aliases, and acronyms |
| `SearchEngine` | Pure ranking over a supplied track list |
| `PlaybackScope` / `PlayQueue` | Scope value/snapshot and ordered traversal, shuffle, previous/next, repeat-aware completion |
| `PlaybackEngine` / `AVPlayerEngine` | Playback interface and AVPlayer implementation, load/seek generations, pitch-preserving rate changes, time and state observation |
| `PlaybackRecovery` / `PlaybackActivity` | Bounded retry policy, playback intent, sleep suspension, and paired macOS idle-sleep activity |
| `PersistenceStore` | Versioned playback state, per-item positions, lecture status, migration from previous formats, and debounced writes |
| `SavedTrackReference` | Persistent identity for bundled and runtime tracks across library locations |
| `PlaybackSessionStore` | Session restoration, playback preferences, per-item positions, and lecture progress transitions |
| `LecturePlaybackSpeed` / `LecturePlaybackPreferences` | Accepted speed steps, device-local speed defaults and course overrides, and independent skip intervals |
| `LibraryListeningState` | Music favorites, recent-play ordering, and lookup in the current library |
| `NowPlayingController` | Throttled system playback state, metadata and artwork refresh, remote commands, and iOS interruption callbacks |
| `SleepTimer` / `Haptics` | Timer expiration and iOS feedback |
| `ArtworkCache` | Sidecar/embedded artwork, ImageIO downsampling, and a byte-cost-limited cache |
| `PlaybackDiagnostics` | Bounded, rotating local event storage and export |
| `PlayerDiagnosticsContext` | Coordinator event fields and playback error categories |
| `PlayerStateDiagnostics` / `MacPlaybackDiagnostics` | Passive AVPlayer observations, macOS system events, and export UI |
| `ReleaseInformation` / `ReleaseSettings` | Bundle version, commit, embedded profile expiry, and publication to the iPhone Settings app |
| `ReleaseExpiryReminder` | Timing, local-day dismissal, and deadline formatting for the iPhone reminder |

Views observe `PlayerViewModel` for coarse state. `ScrubberSlider` observes `PlaybackProgressModel` directly; other surfaces also observe their own collaborators where needed. Engine progress arrives at approximately 4 Hz. The Now Playing controller throttles time-only updates to 1 Hz and immediately publishes play, pause, and rate changes.

While a lecture is loaded, the player and the Mac Playback menu offer separate backward and forward skip intervals. Both default to 15 seconds. Changes apply immediately to the app and Now Playing. The coordinator applies an explicit system skip event's interval within the lecture's time bounds. Track-only remote events use the selected intervals for lectures and navigate the queue for Music. The named Previous Lecture and Next Lecture actions navigate the course.

`PlayQueue` is a value type. Shuffle permutes ordered indices rather than changing the library. The queue receives a scope's tracks and does not interpret search queries. `PlaybackEngine` is a protocol so coordinator tests can use `MockPlaybackEngine` without decoding audio.

## Runtime library discovery

The catalog stores item directories in `Library/` beside the playback state file in the app's Application Support directory. Each item directory uses its lowercase UUID as its name and contains a version 1 `item.json`, audio, and optional artwork. The manifest provides the title and collection, plus a course UUID, title, and position for Lectures. Items with the same course UUID are grouped and ordered by position.

Audio and artwork paths in the manifest are filenames within the item directory. Scans skip hidden entries, invalid manifests, and items without regular audio files of a supported type. Migrated Music items carry their original bundled filename so saved favorites, history, and resume references resolve to the copies. New items use their UUIDs for saved references.

`LibraryStore` attempts the one-time bundled Music copy before restoring playback. A failed migration keeps bundled Music available for that launch and retries next launch. The store publishes Music and Lectures together after a successful scan. The coordinator refreshes its active queue from that snapshot.

Both app targets can include a `lectures` resource directory using the same item package format. The catalog combines its lecture packages with those in Application Support, taking the Application Support item when UUIDs match. Playback reads the bundled items in place. Keep item UUIDs fixed across builds because saved positions and listening status use them. Device transfer reads packages from Application Support.

An app workflow passes prepared media to `LibraryStore.install` with its manifest and UUID. The catalog validates a staged copy, then publishes it in one move. An existing item with the same UUID stays intact. Removal hides the package in one move before deleting its files. Both operations refresh the visible snapshot on success. Startup removes staging directories left by exited processes. Bundled copies can be removed once migration completes.

The transfer descriptor carries a runtime item's UUID, its existing manifest, and the byte count and SHA-256 digest of each media file. This preserves lecture course identity and position across copies. Only items added at runtime are eligible for export. The receiver checks the staged bytes before publishing the package. An identical retry succeeds using the installed copy. A conflict keeps the installed package intact.

## Device pairing

The iPhone browses for the Mac's Bonjour service in Device Pairing and automatically on foreground entry when paired. The Mac starts sharing when asked and resumes on app launch if a phone is paired. Both bundles declare the service and the local network usage description. The Mac app sandbox grants incoming network connections.

At setup, the Mac generates a P-256 TLS identity for this app. The invitation contains the full SHA-256 pin of the Mac certificate and a random secret valid for ten minutes. The iPhone receives the invitation out of band and checks the exact certificate in the TLS 1.3 handshake before sending the secret. The Mac issues a separate random credential to one phone. The signed Mac build uses its login Keychain for the identity and credential. The iPhone stores its pairing in its app's device-only Keychain. The same in-session attempt can retry an interrupted reply during the invitation's lifetime. The Mac can revoke the credential independently.

Each pairing connection carries a length-prefixed request and response with limits on frame size, connection lifetime, and concurrent connections. Connection checks verify the Mac pin and the iPhone credential again. [Apple local network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) · [TLS identities in Network.framework](https://developer.apple.com/documentation/network/creating-an-identity-for-local-network-tls)

## Foreground media transfer

After discovering the paired Mac, the iPhone requests its catalog in ordered pages of up to 64 runtime item IDs. Every request uses a certificate-pinned connection and the paired phone credential. The phone skips complete local items and pulls missing items sequentially. It receives each audio or artwork file in bounded chunks, checking the announced length before opening a new staging file.

The catalog installer checks the staged bytes and publishes each complete item before the library refreshes. The UUID identifies an immutable package for the pull. The receiver retains any complete local package with that ID. If an item is unavailable on the Mac, later items can still arrive and the pull reports that some work remains. Backgrounding the app or losing the Mac cancels the active pull. The app removes its staging files and resumes with the remaining items on the next pull.

## Search and scope

`ContentView` applies the Music All/Favorites/Recent filter, then calls `SearchEngine.rank`. A track selection sends both the selected track and a scope to the coordinator. A nonempty Music search takes precedence over the list filter and captures the displayed results. `LectureLibraryView` filters course and lecture titles within the stored order. Selecting a lecture keeps the full course in the queue.

Search uses alias matches, title/show substrings, short letter acronyms, and token matching, with descending scores and track index as the tiebreaker. An empty query passes through its input. Tokens are matched literally; individual tokens are not alias-expanded. Show derivation is computed from titles, so catalog updates apply to existing tracks without storing new metadata.

A search scope contains its query and a snapshot of results. Clearing search or changing a list filter changes browsing without changing playback. Clearing the scope rebuilds the full-library queue while preserving the current track. Favorites and Recent scopes derive their tracks from coordinator state. Library reloads reapply the scope and filter out missing tracks.

On launch, the saved Music search query is re-ranked against the Music collection. An empty result falls back to All. Favorites and Recent scopes reset at launch. A saved lecture restores its course based on the current catalog.

`AmbientBackground` resolves the active search scope to a show and selects representative library artwork. Its preference is stored in UserDefaults through `@AppStorage("themedBackgroundsEnabled")` and defaults to true.

## State and playback lifetime

The coordinator and mutable playback collaborators use main-actor isolation. Load generations and playback intent prevent older asynchronous operations from overriding a newer selection or Pause. Natural completion consults repeat mode, with end-of-track sleep-timer expiration taking precedence.

`PersistenceStore` saves `player-state.v2.json` under Application Support and the bundle identifier. State includes positions, lecture listening status, the last item, Music shuffle, repeat, favorites, recent history, and the Music scope query. Missing items stay in saved state. Writes are debounced by 500 ms. `PlaybackSessionStore` throttles progress persistence to roughly five-second buckets, records the outgoing position on switches, and publishes lecture status when it changes. A natural lecture finish sets its replay position to zero while keeping its finished status. Inactive or background transitions flush pending state. Restoration starts paused.

If version 2 has yet to be written, the store reads `player-state.versioned.json` (version 1) or the original `player-state.json`. When both exist, it uses the legacy file if an older app wrote it more recently. The saved resume point seeds the last track's per-item position. Both prior files stay in place. The versioned file wraps the state in a `version` and `state` envelope. Earlier v2 files can omit lecture status. Future formats should decode each known version into the current state, with fixtures for each version and tests for failed writes. If a file is unreadable, malformed, or from an unsupported version, the store logs a local diagnostic and keeps changes in memory for that session. Atomic writes preserve existing disk contents if a write fails.

## Recovery and diagnostics

`AVPlayerEngine` uses `PlaybackRecovery` to track requested playback separately from reported AVPlayer state. Failure can schedule up to three attempts with 1-, 2-, and 4-second delays and an 8-second progress timeout per attempt. The first attempt can reuse a ready player; later attempts rebuild and restore position. Advancing media time confirms recovery.

Pause, Stop, and replacement loads invalidate pending retries/seeks. System sleep suspends recovery; waking resumes only if playback is still requested. `PlaybackActivity` pairs the macOS idle-sleep assertion with active playback/attempts, releasing it during pause, sleep, retry backoff, exhaustion, and teardown.

Diagnostics observe playback and system state without driving recovery. Disk writes use a private utility queue with bounded backlog and rotating files. Export is user-initiated and does not stop playback. See [Troubleshooting](troubleshooting.md) for retention, privacy, and recovery details.

## Artwork and layout constraints

Artwork loads sidecars first, then embedded metadata. ImageIO downsamples during decoding. Cache keys include track URL and rendering size; thumbnail and player images have 160 px and 600 px limits, respectively, with a 64 MiB cost limit.

`ContentView` keeps `NavigationStack` as its navigation root. Search and toolbar modifiers attach to a stable wrapper inside the stack, so list and empty-state swaps keep the search host. The ambient artwork paints through `.background`. The scope chip and player bar sit below the library in the iPhone content stack, which reserves space for the final list row. The Mac uses a bottom safe-area inset for these controls.

On iPhone, the player background covers the bottom container safe area. The controls stay in the inset above the home indicator. Notices take space above the library in the navigation content. Playback errors take priority over the install expiry reminder. The reminder pauses while search is active so the keyboard, results, and player controls remain usable together.

macOS menu command buttons remain in the command tree, using disabled states where appropriate. Their shortcuts avoid common text-navigation bindings. The [manual checks](../CONTRIBUTING.md#manual-checks) cover behavior that logic tests do not render.
