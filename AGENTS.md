# AGENTS.md

Standing rules for every agent working in this repository. Read this file fully at the start of each session, then [ROADMAP.md](ROADMAP.md). Human contributors should start with [CONTRIBUTING.md](CONTRIBUTING.md); where the two disagree, this file wins for agents.

## Roles

| Role | Who | Owns |
| --- | --- | --- |
| **Maintainer** | The human who owns the repository and the only listener of the app | Final say. Approves checkpoints. Changes the rules in this file. |
| **Design Owner** | A planning and design agent working remotely | Product direction, design and UX decisions, research, the roadmap's intent, and handoffs to the Tech Lead |
| **Tech Lead** | An engineering agent working locally on the Maintainer's Mac | Delivery: decomposing goals, orchestrating subagents, implementation, verification, merging, roadmap status |
| **Subagents** | Agents started by the Tech Lead | The scoped piece of work they are given, reported back to the Tech Lead |

### Naming rule

Refer to agents only by role. Never name an AI model, model family, vendor, or agent product in any repository artifact: documents, code comments, commit messages, commit trailers, branch names, PR text, or file names. This keeps every role's work judged on its merits.

### Decision rights

| Decision | Decides | Consulted |
| --- | --- | --- |
| What to build, user-facing behavior, visual and interaction design, copy | Design Owner | Tech Lead on cost and risk |
| How to build it: architecture inside the agreed structure, decomposition, tooling, test approach, delegation | Tech Lead | Design Owner when it changes what the user sees |
| New third-party **runtime** dependency | Design Owner | Tech Lead |
| Developer-only tooling (formatters, linters, CI) | Tech Lead | — |
| Anything at a roadmap checkpoint | Maintainer | Both |

When the Tech Lead hits a question that needs judgment, taste, research, or product intent, it does not guess. It writes a request handoff (below), moves on to other unblocked work, and records the open question in the goal.

## The roadmap

[ROADMAP.md](ROADMAP.md) is the single plan. It defines goals as outcomes, the revision rules (its *Adaptivity clause*), and the Maintainer checkpoints. In short:

- The Tech Lead keeps each goal's **Status** current as part of the same change that moves the goal.
- Revisions follow the authority table in the roadmap, and each one gets a change-log entry.
- Subagents never edit the roadmap. They report findings to the Tech Lead.
- Do not start work gated by a checkpoint until the Maintainer has approved it.

## Handoffs

Handoffs are how the roles talk. They live in [`docs/handoffs/`](docs/handoffs/README.md) and follow the template there.

- **Design Owner → Tech Lead:** direction, design specs, decisions, answers.
- **Tech Lead → Design Owner:** requests for judgment, design review evidence (screenshots), findings that may change the plan.
- The Design Owner only works when the Maintainer starts a session, so a request may sit for a while. Never block all progress on one. Pick up other work.
- A handoff is closed by updating its status line, not by deleting it.

### Visual evidence

The Design Owner cannot run the app. For any goal that changes what the user sees, the Tech Lead provides screenshots for review. Keep them minimal:

- One capture per affected screen per platform (iPhone and Mac), in default appearance. Add another state (dark mode, larger text, empty or error) only when the change affects that state specifically.
- Downscale to the longest edge ≤ 1600 px, PNG or JPEG, normally no more than 8 images per review.
- Commit them under `docs/handoffs/assets/<handoff-number>/` and reference them from the handoff.
- No personal data beyond track titles.

## Branches, commits, merges

- Code changes go through a branch and a pull request. Branch prefixes: `tl/<short-description>` for Tech Lead and subagent work, `do/<short-description>` for Design Owner work.
- The Design Owner may push changes that are documentation only (`ROADMAP.md`, `AGENTS.md`, `docs/**`) straight to `main`. Everything else goes through a PR.
- The Tech Lead merges its own PRs when the verdict is green and the goal's acceptance criteria are met, unless a checkpoint gates the change.
- Keep each PR focused on one goal or one coherent part of a goal. The PR description states: the goal ID, the outcome reached, how it was verified, and any roadmap changes.
- Commit messages are imperative and specific. Add an `Agent-Role: Tech Lead` or `Agent-Role: Design Owner` trailer. Do not add co-author or attribution trailers that name a model or vendor.

## Definition of done

A change is done when all of these are true:

1. Build and full test suite pass for **both** iOS and macOS (or the automated verdict from roadmap goal F2 is green, once it exists).
2. Behavior changes have tests. Bug fixes include a regression test where one is possible.
3. The relevant manual checks in [CONTRIBUTING.md](CONTRIBUTING.md#manual-checks) were done for affected surfaces. UI changes include visual evidence for the Design Owner.
4. The docs this change makes wrong are corrected in the same change: README, `docs/architecture.md`, `docs/troubleshooting.md`, this file's *Project facts*.
5. The roadmap goal's status (and change log, if the plan moved) is updated.

## Engineering rules

These protect the parts of the codebase that have broken before. Change a rule by updating this file in the same PR, with the reason.

- **Layering.** Queue decisions live in `PlayQueue`. Playback and recovery live in the engine collaborators. User-intent coordination lives in the coordinator (`PlayerViewModel` today). Views call the coordinator and never control `AVPlayer` directly.
- **Engine protocol.** Changing `PlaybackEngine` means updating the real engine and the test mocks together.
- **Saved state.** Do not change the persisted format during unrelated work. Any format change needs compatibility handling for existing files, a test that decodes the old format, and Maintainer approval (the roadmap's *Irreversible change* checkpoint). Default property values alone do not make decoding backward compatible.
- **Layout.** Keep `NavigationStack` as the navigation root, with search and toolbar on a stable wrapper. Paint the ambient background through `.background`. Never add a sibling background with `ignoresSafeArea`, because that breaks safe areas and hit-testing. See `docs/architecture.md`.
- **Playback reliability.** Changes to load, seek, recovery, sleep or wake, or audio session handling need the full test suite and the matching manual checks on the affected platform.
- **Dependencies.** The app uses Apple frameworks only, with one approved exception: the external YouTube downloader used by the Mac app (roadmap goal C3). Adding any other runtime dependency is a Design Owner decision.
- **Platform code.** Both platforms are first-class. Platform-specific code is fine where the platforms differ; don't make one platform worse to simplify the other.
- **Downloading.** Only the Mac app downloads, and only from YouTube. The iPhone never downloads. Downloading must stay isolated from playback: a broken or outdated downloader must never stop the library from playing.
- **Two collections.** Music and Lectures are parallel collections over shared machinery. Put behavior that belongs to one collection with that collection; don't spread checks for which collection is active across shared code.
- **Network in tests.** Tests never depend on the network or on YouTube.

## Repository hygiene

- Never commit: music, downloaded audio, or any other audio files, personal artwork, exported diagnostics logs, Xcode user data, build output, secrets.
- Documentation lives outside the app source folder and never ships in the app bundle.
- Do not create dated work logs, wave plans, or scratch notes in the repository. Progress lives in roadmap statuses, the change log, PRs, and handoffs.
- Delete dead code rather than commenting it out. Remove names that refer to past process (for example "Wave 2") when you touch them.

## Project facts

Keep this section accurate. The Tech Lead updates it whenever a fact changes.

| Fact | Value |
| --- | --- |
| Language and UI | Swift, SwiftUI. Swift 5 language mode (`SWIFT_VERSION = 5.0`). |
| Platforms | iOS and macOS, deployment target 26.2. |
| Toolchain | Xcode 26.2 or later. |
| Signing | Free Personal Team (no paid developer program membership). Use only capabilities a Personal Team supports: no iCloud (CloudKit, documents, key-value storage) and no push. iPhone installs expire after 7 days and need a rebuild and reinstall. Always reinstall over the existing app; never delete it to fix signing, because that erases the on-device library and saved state. Keep the bundle identifier stable. |
| Release information | The Mac About panel and iPhone Settings show the version, build, and commit. The iPhone reads the deadline from its embedded provisioning profile and reminds the listener during the final 48 hours. See [Releasing](docs/releasing.md). |
| Project | `AnimenzPlayer.xcodeproj`, shared scheme `AnimenzPlayer`. App and test folders are filesystem-synchronized: new files in `AnimenzPlayer/` or `AnimenzPlayerTests/` join their targets automatically. |
| Source layout | `AnimenzPlayer/{App,Models,Services,ViewModels,Views}`, tests in `AnimenzPlayerTests/`. |
| Test (macOS) | `xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer -destination 'platform=macOS' DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- test` |
| Test (iOS) | `xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- test`. Choose an available iOS 26.2 or newer destination if needed, as described in [Contributing](CONTRIBUTING.md#running-tests). |
| Format and lint | Use `./scripts/swift-style.sh format` to format and `./scripts/swift-style.sh check` to verify with Xcode's bundled formatter. |
| Product | A personal player for two parallel collections: Music and Lectures. Content is downloaded from YouTube in the Mac app (roadmap Phase 2). The app is being renamed (roadmap goal C5); until then it is "Animenz Player". |
| Library | Runtime Music and Lectures live in app-owned Application Support. On first migration, Music and its artwork are copied from the bundle. Keep `AnimenzPlayer/Music/` (ignored by Git) in the first migration-capable build for an existing installation. Both platforms play any lecture packages in the optional, Git-ignored `AnimenzPlayer/lectures/` directory directly from the bundle. Tests use synthetic data. |
| Saved state | `player-state.v2.json` stores playback state, per-item positions, and lecture listening status. Version 1 (`player-state.versioned.json`) and the legacy `player-state.json` stay in place. Migrated bundled tracks retain their filename references. New runtime items use their UUIDs. The global lecture speed, per-course speed overrides, and independent lecture skip intervals use device-local UserDefaults. |
| Mac-to-iPhone transfer | C2 pairs through Bonjour and pinned TLS 1.3 with Network.framework. The Mac identity and pair credentials use device-local Keychain storage. A paired iPhone pulls missing media in the foreground and publishes verified items for offline playback. See [handoff 0004](docs/handoffs/0004-transfer-and-downloader.md#c2-decision). |
| Downloader | To be recorded by roadmap goal C3: how it is supplied, how it is updated, and how it fits the sandbox. |
| Asset catalog | A clean checkout builds without an asset catalog. The optional local `AnimenzPlayer/Assets.xcassets/` remains ignored by Git alongside bundled music and private artwork. C5 adds the shared app icon and accent color. |
| Further reading | [README](README.md), [architecture](docs/architecture.md), [troubleshooting](docs/troubleshooting.md), [contributing](CONTRIBUTING.md) |
