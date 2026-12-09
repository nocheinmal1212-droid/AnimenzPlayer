# Architecture

This guide describes the current implementation. The app is a SwiftUI interface around a main-actor coordinator and narrowly scoped collaborators.

## Components

| Component | Responsibility |
| --- | --- |
| `AnimenzPlayerApp` | App lifetime, coordinator injection, macOS commands and diagnostics startup, and iOS release Settings refresh |
| `PlayerViewModel` | User and system intents, queue/scope coordination, async load cancellation, and published UI state |
| `PlaybackProgressModel` | Separately observed playback progress, so frequent engine ticks do not invalidate every coordinator observer |
| `LibraryStore` | Music discovery, track ordering, and publication of a new snapshot on reload |
| `RuntimeLibrary` | Read-only discovery of Music items and ordered Lecture courses from a supplied folder |
| `BundledMusicMigration` | One-time copy of bundled Music and artwork into runtime item packages |
| `Track` / `ShowCatalog` | Bundled and runtime Music metadata, computed show membership, canonical names, aliases, and acronyms |
| `SearchEngine` | Pure ranking over a supplied track list |
| `PlaybackScope` / `PlayQueue` | Scope value/snapshot and ordered traversal, shuffle, previous/next, repeat-aware completion |
| `PlaybackEngine` / `AVPlayerEngine` | Playback interface and AVPlayer implementation, load/seek generations, time and state observation |
| `PlaybackRecovery` / `PlaybackActivity` | Bounded retry policy, playback intent, sleep suspension, and paired macOS idle-sleep activity |
| `PersistenceStore` | Versioned playback state, per-item positions, migration from previous formats, and debounced writes |
| `SavedTrackReference` | Persistent identity for bundled and runtime tracks across library locations |
| `PlaybackSessionStore` | Session restoration, playback preference updates, and per-track position recording |
| `LibraryListeningState` | Favorites, recent-play ordering, and lookup in the current library |
| `NowPlayingController` | Throttled system playback state, metadata and artwork refresh, remote commands, and iOS interruption callbacks |
| `SleepTimer` / `Haptics` | Timer expiration and iOS feedback |
| `ArtworkCache` | Sidecar/embedded artwork, ImageIO downsampling, and a byte-cost-limited cache |
| `PlaybackDiagnostics` | Bounded, rotating local event storage and export |
| `PlayerDiagnosticsContext` | Coordinator event fields and playback error categories |
| `PlayerStateDiagnostics` / `MacPlaybackDiagnostics` | Passive AVPlayer observations, macOS system events, and export UI |
| `ReleaseInformation` / `ReleaseSettings` | Bundle version, commit, embedded profile expiry, and publication to the iPhone Settings app |
| `ReleaseExpiryReminder` | Timing, local-day dismissal, and deadline formatting for the iPhone reminder |

Views observe `PlayerViewModel` for coarse state. `ScrubberSlider` observes `PlaybackProgressModel` directly; other surfaces also observe their own collaborators where needed. Engine progress arrives at approximately 4 Hz. The Now Playing controller throttles time and transport state to 1 Hz and refreshes artwork when the track changes.

`PlayQueue` is a value type. Shuffle permutes ordered indices rather than changing the library. The queue receives a scope's tracks and does not interpret search queries. `PlaybackEngine` is a protocol so coordinator tests can use `MockPlaybackEngine` without decoding audio.

## Runtime library discovery

The C1 catalog reads item directories from a caller-supplied root. Each directory uses the item's UUID as its name and contains a version 1 `item.json`, the audio file, and optional artwork. The manifest provides the title and collection. For Lectures it also provides the course UUID, title, and position. Item identity is independent of the catalog's location. Lecture items with the same course UUID are grouped and ordered by position.

Audio and artwork paths in the manifest are filenames within the item directory. Scans skip hidden entries, invalid manifests, and items without regular audio files of a supported type. Migrated Music items carry their original bundled filename so saved favorites, history, and resume references resolve to the copies. New items use their UUIDs for saved references.

`LibraryStore` can load Music from a supplied runtime catalog. A reload publishes a fresh track list after a successful scan. The coordinator re-ranks search and refreshes the playback scope from that snapshot. Bundled Music remains the source used by the app's default configuration while runtime library integration is underway.

## Search and scope

`ContentView` applies the All/Favorites/Recent filter, then calls `SearchEngine.rank`. A track selection sends both the selected track and a scope to the coordinator. A nonempty search takes precedence over the list filter and captures the displayed results.

Search uses alias matches, title/show substrings, short letter acronyms, and token matching, with descending scores and track index as the tiebreaker. An empty query passes through its input. Tokens are matched literally; individual tokens are not alias-expanded. Show derivation is computed from titles, so catalog updates apply to existing tracks without storing new metadata.

A search scope contains its query and a snapshot of results. Clearing search or changing a list filter changes browsing without changing playback. Clearing the scope rebuilds the full-library queue while preserving the current track. Favorites and Recent scopes derive their tracks from coordinator state. Library reloads reapply the scope and filter out missing tracks.

Only the search query is persisted for scope restoration. On launch it is re-ranked against the current library; an empty result falls back to All. Favorites and Recent scopes themselves are not restored, although favorites and history are saved.

`AmbientBackground` resolves the active search scope to a show and selects representative library artwork. Its preference is stored in UserDefaults through `@AppStorage("themedBackgroundsEnabled")` and defaults to true.

## State and playback lifetime

The coordinator and mutable playback collaborators use main-actor isolation. Load generations and playback intent prevent older asynchronous operations from overriding a newer selection or Pause. Natural completion consults repeat mode, with end-of-track sleep-timer expiration taking precedence.

`PersistenceStore` saves `player-state.v2.json` under Application Support and the bundle identifier. State includes each tracked item's position, the last track, shuffle, repeat, favorites, recent history, and the scope query. Missing tracks stay in saved state. Writes are debounced by 500 ms. `PlaybackSessionStore` throttles progress persistence to roughly five-second buckets and records the outgoing position when switching tracks. Inactive or background transitions flush pending state, including while a track is still being restored. Restoration starts paused.

If version 2 has yet to be written, the store reads `player-state.versioned.json` (version 1) or the original `player-state.json`, in that order. The saved resume point seeds the last track's per-item position. Both prior files stay in place. The versioned file wraps the state in a `version` and `state` envelope. Future formats should decode each known version into the current state, with fixtures for each version and tests for failed writes. If a file is unreadable, malformed, or from an unsupported version, the store logs a local diagnostic and keeps changes in memory for that session. Atomic writes preserve existing disk contents if a write fails.

## Recovery and diagnostics

`AVPlayerEngine` uses `PlaybackRecovery` to track requested playback separately from reported AVPlayer state. Failure can schedule up to three attempts with 1-, 2-, and 4-second delays and an 8-second progress timeout per attempt. The first attempt can reuse a ready player; later attempts rebuild and restore position. Advancing media time confirms recovery.

Pause, Stop, and replacement loads invalidate pending retries/seeks. System sleep suspends recovery; waking resumes only if playback is still requested. `PlaybackActivity` pairs the macOS idle-sleep assertion with active playback/attempts, releasing it during pause, sleep, retry backoff, exhaustion, and teardown.

Diagnostics observe playback and system state without driving recovery. Disk writes use a private utility queue with bounded backlog and rotating files. Export is user-initiated and does not stop playback. See [Troubleshooting](troubleshooting.md) for retention, privacy, and recovery details.

## Artwork and layout constraints

Artwork loads sidecars first, then embedded metadata. ImageIO downsamples during decoding. Cache keys include track URL and rendering size; thumbnail and player images have 160 px and 600 px limits, respectively, with a 64 MiB cost limit.

`ContentView` keeps `NavigationStack` as its navigation root. Search and toolbar modifiers attach to a stable wrapper inside the stack, so list/empty-state swaps do not tear down the search host. The ambient artwork paints through `.background`; the scope chip and player bar use a bottom safe-area inset. Preserve this relationship when editing layout: a sibling background with `ignoresSafeArea` can change safe-area propagation and hit-testing.

On iPhone, notices take space above the library in the navigation content. Playback errors take priority over the install expiry reminder. The reminder pauses while search is active so the keyboard, results, and player controls remain usable together.

macOS menu command buttons remain in the command tree, using disabled states where appropriate. Their shortcuts avoid common text-navigation bindings. The [manual checks](../CONTRIBUTING.md#manual-checks) cover behavior that logic tests do not render.
