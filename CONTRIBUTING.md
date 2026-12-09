# Contributing

Start with the [README](README.md) for requirements and music setup, then read the [architecture guide](docs/architecture.md) before changing playback or state handling.

## Workflow

Most work in this repository is done by agents. Their roles, branch conventions, and definition of done are in [AGENTS.md](AGENTS.md), and the plan they work from is [ROADMAP.md](ROADMAP.md). Human contributors should follow the same conventions where they apply.

Keep each change focused and reviewable. Branch from the current main branch. Coordinate changes to shared files such as `PlayerViewModel`, `ContentView`, and `PlayerBarView` when other work is in progress.

Describe the concrete problem, resulting behavior, and validation in the change description, and name the roadmap goal it serves, if any.

Keep queue decisions in `PlayQueue`, playback and recovery in the engine collaborators, and intent coordination in `PlayerViewModel`. Views should invoke the coordinator rather than control `AVPlayer` directly. Protocol changes must update the real engine and test mocks together. Changes to serialized state require explicit consideration of decoding existing files; default property values alone do not establish backward compatibility.

The project uses filesystem-synchronized app and test folders. New Swift files belong in the appropriate folder. Keep repository documentation outside the app folder and out of Copy Bundle Resources. Local music, asset catalogs, Xcode user preferences, and build output should not be committed.

## Running tests

The shared `AnimenzPlayer` scheme runs the `AnimenzPlayerTests` target. Select **My Mac** or a supported iOS Simulator, then press **⌘U** or choose **Product → Test**. Individual cases can be run from their gutter icons.

From a fresh clone, run both suites from the repository root:

```sh
xcodebuild -project AnimenzPlayer.xcodeproj \
  -scheme AnimenzPlayer -destination 'platform=macOS' \
  DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- test

xcodebuild -project AnimenzPlayer.xcodeproj \
  -scheme AnimenzPlayer -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' \
  DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- test
```

Use full Xcode as the active developer directory. If your system selects Command Line Tools, set `DEVELOPER_DIR` to your Xcode app's `Contents/Developer` directory for the command. Install an iOS 26.2 or newer simulator runtime and use `xcrun simctl list devices available` to pick an installed iPhone model and OS if the example destination is unavailable. My Mac and iOS Simulator use local signing. Physical-device builds require your own signing configuration.

Coverage includes queue and repeat semantics, coordinator intents, search and show derivation, scope behavior, sleep timers, recovery and cancellation, diagnostics retention/export, and player-state instrumentation. Most coordinator tests use `MockPlaybackEngine`; engine and instrumentation tests also exercise AVPlayer. Titles used by search fixtures are written directly into the test code and are drawn from [`music_list.txt`](AnimenzPlayer/music_list.txt). Tests do not require your personal music library.

Run the relevant existing suites for behavior changes and the complete suite for shared playback/state changes. Update assertions when intended behavior changes, and add regression coverage for substantive bug fixes. Prose-only edits need link and factual checks; resource or scheme changes also need a build and resource inspection.

## Swift style

Run `./scripts/swift-style.sh format` to format and lint the app and test sources. Run `./scripts/swift-style.sh check` to check without editing. Both commands use the formatter bundled with the selected Xcode.

The project uses four-space indentation and a 140-column wrap target. The linter checks for lower camel case in value names, capitalized type names, and statements separated by line breaks.

## Pull request checks

The Verify workflow runs the Swift style check and both test suites on `macos-26` using Xcode 26.6 and the minimum supported iOS 26.2 simulator. The commands above use ad hoc signing for the test builds, so the runner needs no Personal Team certificate. The result appears under **Checks** on the pull request.

## Manual checks

SwiftUI layout and system integration need runtime checks when affected:

- Search for `AOT`, select a result, and confirm skips remain in scope. Clear the query, then clear the scope chip and confirm the distinction.
- Search for a query with no results, then edit it back. The search field and filter picker should remain usable.
- Exercise the player bar, scrubber, and scope chip on macOS and an iOS destination. Check window chrome, safe-area placement, and hit-testing.
- Check shortcuts with the list and search field focused, and system media commands when those paths change.
- For background-audio changes, test on an iOS device with the screen locked. For macOS recovery changes, check pause cancellation and sleep/wake.
- For diagnostics changes, export through **Playback → Export Debug Log…**, including canceling the save dialog.

For build and setup problems, see [Troubleshooting](docs/troubleshooting.md).
