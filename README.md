# Animenz Player

A personal SwiftUI audio player for iOS and macOS with two local collections, Music and Lectures. The app uses Apple frameworks only and plays audio stored on the device.

## Requirements

| Setting | Current project configuration |
| --- | --- |
| Xcode | Use Xcode 26.2 or later with SDKs for the configured deployment targets |
| iOS deployment target | 26.2 |
| macOS deployment target | 26.2 |
| Swift language mode | Swift 5 (`SWIFT_VERSION = 5.0`), using Xcode's bundled compiler |

The project was created with Xcode 26.2 and uses filesystem-synchronized source folders. The Swift language mode is separate from the installed compiler version. The app and test targets build for iOS and macOS.

## Build and run

1. Open `AnimenzPlayer.xcodeproj` in Xcode.
2. Select the `AnimenzPlayer` scheme and choose **My Mac** or an iOS Simulator running 26.2 or later.
3. Press **⌘R**. For a physical device, select your development team under **Signing & Capabilities**.

A fresh clone has no audio or asset catalog. Git ignores `AnimenzPlayer/Music/`, `AnimenzPlayer/lectures/`, and `AnimenzPlayer/Assets.xcassets/`. A new installation starts with an empty library unless the build includes local audio. See [Bundled Music migration](#bundled-music-migration) and [Lecture browsing and playback](#lecture-browsing-and-playback).

Background audio is already configured through `UIBackgroundModes = [audio]` in `AnimenzPlayer/Info.plist`. The engine sets the iOS audio session category to `.playback`; no initial capability change is required.

## Features

- Play, pause, and seek. Music supports shuffle and repeat off / all / one.
- Favorites and the 50 most recently played tracks, available through the list filter.
- Lectures grouped into courses, played in course order, with unplayed, in-progress, and finished status.
- Last-played item, per-item positions, lecture status, shuffle, repeat mode, favorites, history, and Music search scope saved across launches.
- Sleep timer for 5, 15, 30, or 60 minutes, or until the current track ends. End-of-track expiration takes precedence over repeat mode.
- System Now Playing information and remote playback commands; iOS interruption handling and haptics.
- Search by title, show name, curated alias, acronym, or out-of-order words.
- Scoped queues and an ambient artwork background for recognized show searches.
- Bounded playback recovery and local diagnostics export on macOS.

## Bundled Music migration

1. Create `AnimenzPlayer/Music/` inside the app source folder. This location is excluded from Git.
2. Add audio files. Supported extensions are `m4a`, `mp3`, `aac`, `wav`, `flac`, `aiff`, and `caf`.
3. Ensure Xcode includes the folder's files in the `AnimenzPlayer` target. If adding an explicit folder reference, preserve the folder name **Music** and its directory structure. Use one membership mechanism for each file.
4. Include the existing library in the first migration-capable build for each installation. On launch the app copies Music and artwork into app-owned storage and retains the original filenames used by favorites, history, and resume.

Migration scans the bundled `Music` directory first, then uses the bundle resource root if that directory is absent. The scan reads only the directory's top level. After migration, the app reads Music from its local runtime library. The runtime library APIs accept prepared items while the app is running.

Filenames such as `001 - Title [videoid].m4a` supply the track number and displayed title. The `yt-dlp` output template `%(playlist_index)03d - %(title)s [%(id)s].%(ext)s` provides the expected numbering. Sidecar JPEG, PNG, or WebP images with the same base filename supply artwork; embedded metadata is the fallback. See [yt-dlp](https://github.com/yt-dlp/yt-dlp) for its tooling documentation.

[`music_list.txt`](AnimenzPlayer/music_list.txt) is a reference catalog that includes the source titles used for search-test fixtures.

## Music search and scoped playback

Aliases are case-insensitive: `AOT` finds Attack on Titan, `JJK` finds Jujutsu Kaisen, and `SAO` finds Sword Art Online. Literal title/show substrings, short letter acronyms, and multi-word token matching are also supported. Multi-word queries do not expand aliases: use `sword alicization` rather than `sao alicization`.

The search box and filter control the visible list. Selecting a track captures the corresponding playback scope:

| Action | Playback scope |
| --- | --- |
| Type a query or change the list filter | Unchanged |
| Select a track from search results | That result set |
| Select a track from Favorites or Recent without a query | That filter's tracks |
| Clear the search text | Unchanged |
| Select a track from All without a query | Full Music library |
| Press X on the scope chip | Full Music library, preserving the current track |

Next, previous, shuffle, and repeat all operate within the active scope. Search scope is restored by re-ranking its saved query against the current library; Favorites and Recent scopes are session-only.

The background follows the **active playback scope**, independently of the current search text. It uses artwork from a representative track when a search scope resolves to a known show. The `themedBackgroundsEnabled` preference is stored in UserDefaults and defaults to on.

## Lecture browsing and playback

Lectures shows courses in the library and keeps each course's item order. Search matches course and lecture titles. Selecting a lecture starts within its course and resumes its saved position. Reaching the end marks it finished and resets its resume position for replay. Music's shuffle, repeat, favorites, and recent history stay with Music.

Open the speed control in the lecture player to choose any rate from 0.5× to 3× in 0.1× steps. **Default Speed** starts at 1× and applies to all courses that use the default. **This Course** sets a course override or returns the course to **Use Default**. Both preferences are saved on the device. The player preserves the speaker's pitch when changing speed.

Local builds for iPhone and Mac can include prepared lecture packages in `AnimenzPlayer/lectures/`. Xcode preserves that directory in the app bundle. The player reads these lectures directly from the bundle alongside courses stored in Application Support. Keep the local folder for future builds and preserve the package UUIDs so listening positions resolve after updates. See [Library package format](docs/architecture.md#runtime-library-discovery).

## Device pairing

1. With both devices on the same local network, open **Device Pairing** from the Mac toolbar and choose **Show Pairing Code**. Allow Local Network access if prompted.
2. Open **Device Pairing** on the iPhone, allow Local Network access, select the Mac, and paste the full code from the Mac. Choose **Pair with Mac** within ten minutes.
3. Use **Check Connection** on the iPhone to verify the saved pairing. On the Mac, **Revoke iPhone** withdraws access. **Forget Mac** clears the iPhone’s saved pairing.

Open the paired iPhone app while the Mac is sharing. The iPhone looks for the Mac and copies missing Music and Lecture items in the foreground. Each complete item becomes playable as it arrives and stays available offline. If a transfer is interrupted, return to the iPhone app when the Mac is available, or choose **Retry Transfer** in **Device Pairing**. See [Device pairing troubleshooting](docs/troubleshooting.md#device-pairing) if the Mac is missing.

## Keyboard shortcuts on macOS

These commands appear in the **Playback** menu.

| Action | Shortcut |
| --- | --- |
| Play / Pause | Space |
| Next track | ⌥⌘ → |
| Previous track | ⌥⌘ ← |
| Increase current course speed by 0.1× | ⌥⌘ ↑ |
| Decrease current course speed by 0.1× | ⌥⌘ ↓ |
| Toggle shuffle | ⇧⌘ S |
| Cycle repeat mode | ⇧⌘ R |
| Toggle favorite | ⇧⌘ L |

The modifier combinations avoid normal text-navigation shortcuts. Space enters text when the search field is focused. Open the sleep timer from the Music repeat button's context menu or the moon button during a lecture. **Playback → Export Debug Log…** saves local diagnostics on macOS.

## Developer documentation

- [Roadmap](ROADMAP.md): the project's goals, phases, and how the plan changes.
- [Agent rules](AGENTS.md): roles, decision rights, branch and handoff conventions, and project facts.
- [Architecture](docs/architecture.md): component responsibilities, playback scope, persistence, recovery, and layout constraints.
- [Contributing](CONTRIBUTING.md): development workflow, tests, and manual checks.
- [Troubleshooting](docs/troubleshooting.md): library setup, build issues, playback recovery, and diagnostics.
- [Releasing](docs/releasing.md): build identification, iPhone provisioning expiry, and in-place updates.

## License

Licensed under the [MIT License](LICENSE).
