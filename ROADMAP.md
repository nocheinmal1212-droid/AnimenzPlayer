# Roadmap

This document is addressed to the **Tech Lead**. It says *what* the project must achieve and *why*. It does not say *how*: breaking goals into work, choosing approaches, and assigning subagents is the Tech Lead's job. Read [AGENTS.md](AGENTS.md) first for roles, rules, and project facts.

The roadmap is a living plan. Near-term goals are concrete; later goals are deliberately provisional and will be sharpened as the work teaches us more.

## Product north star

The app is a **personal audio player** on **iPhone and Mac** for two kinds of listening that sit side by side:

- **Music:** the Maintainer's Animenz piano library, browsed by show, played with shuffle and repeat.
- **Lectures:** long spoken audio such as university courses, downloaded from YouTube in the Mac app, organized by course, and played with fine control over position and speed.

The app should feel native and carefully made on each platform, be reliable enough to stay out of the way, and be easy and safe to keep improving. It is currently named Animenz Player; goal C5 gives it a name that fits what it has become.

### Principles

Use these to settle judgment calls the goals do not cover.

1. **Personal first.** One listener, their devices, their library. The app is never distributed. No accounts, analytics, store compliance, or multi-user concerns.
2. **Two parallel collections, one player.** Music and Lectures each behave in the way that suits them. Shared machinery (playback, the library on disk, persistence) is built once. Neither collection's needs should make the other worse.
3. **Native on each platform.** iOS and macOS are both first-class and follow their own conventions. Their roles differ: the Mac downloads and manages, and both listen.
4. **Playback is sacred.** No change may make playback, resume, or recovery less reliable. Downloading problems never affect playing what is already in the library.
5. **Leave it easier.** Every change leaves the codebase and docs at least as easy to understand, change, and verify as it found them.

### Non-goals (for now)

- visionOS or any platform other than iOS and macOS.
- Downloading on the iPhone.
- Sources other than YouTube.
- Video playback. The app keeps audio only.
- Streaming playback. Everything plays from local files.
- App Store distribution, sharing, or multiple users.
- Transcription as a committed goal (it is a candidate under N1).
- Third-party runtime dependencies beyond the downloader approved in C3, unless the Design Owner approves.

## How this roadmap works

### Goal format

Each goal is an outcome: a state of the product or repository that can be observed when it is true. Goals contain:

| Field | Meaning |
| --- | --- |
| **ID** | Stable identifier. Never reused, even if the goal is superseded. |
| **Outcome** | The target state, in one or two sentences. |
| **Why** | The reason it matters. Use this to make trade-offs. |
| **Done when** | Observable acceptance criteria. Provisional goals list **Open questions** instead. |
| **Depends on** | Goals that must reach *Done* first. Goals without dependencies may run in parallel. |
| **Lead** | The role accountable for the outcome: **Tech Lead** (delivery) or **Design Owner** (direction, research, design). |
| **Status** | One of the statuses below. |

Statuses: `Provisional` (direction only, not yet ready) · `Ready` · `In progress` · `Awaiting Maintainer` (at a checkpoint) · `Blocked` (state the blocker) · `Done` · `Superseded` (state the replacement).

Phases are ordered, but goals inside a phase are not. A later phase's goal may start early if its dependencies and checkpoints allow it and it does not collide with in-flight work.

### Adaptivity clause

**The working agents are explicitly permitted to change this roadmap's future goals based on what they observe while working.** This plan is a starting hypothesis, not a contract. When evidence shows a goal is wrong, redundant, mis-sized, mis-ordered, or missing, the plan should change. Leaving a goal unchanged after evidence shows it is wrong is a failure of ownership.

Authority to revise is divided as follows:

| Change | Who may make it |
| --- | --- |
| Reorder, split, merge, or re-sequence goals; refine acceptance criteria; promote `Provisional` → `Ready` where the product intent is already settled | **Tech Lead** |
| Add or remove goals; change a goal's outcome or the product intent behind it; change the north star, principles, or non-goals | **Design Owner** (and the Tech Lead may request it via a handoff) |
| Propose any change | **Subagents**, through the Tech Lead only. Subagents never edit this file. |
| Change checkpoints or the revision rules themselves | **Maintainer** only |

A goal that is `In progress` may be narrowed or clarified, but its intent stays fixed. If its intent proves wrong, mark it `Superseded`, give the reason, and open a replacement goal with a new ID.

Every revision gets one entry in the [change log](#change-log): date, role, what changed, why, and the evidence (a test result, a measurement, a screenshot, a finding). The log is append-only. The Tech Lead summarizes revisions to the Maintainer at each checkpoint.

### Maintainer checkpoints

The agents work autonomously except at these checkpoints. At a checkpoint the lead role sets the goal to `Awaiting Maintainer`, summarizes what is ready for review and what changed in the roadmap since the last checkpoint, and does not start the **gated** work until the Maintainer approves. Work that is not gated may continue. Record each approval in the change log.

| Checkpoint | Triggered by | Gates |
| --- | --- | --- |
| **Foundation** | All Phase 1 goals `Done` or explicitly deferred | Merging Phase 2 and 3 implementation. Investigation and prototypes that are not merged may run before it. |
| **Name** | C5 proposals ready | Delivery of the new name and icon |
| **Design direction** | U1 ready for review | U2 onward |
| **Core usable** | C1–C4 `Done`: the Maintainer downloads on the Mac and listens on both devices | Phase 3 implementation and Phase 4 |
| **Feature shortlist** | N1 ready for review | Every Phase 4 feature goal |
| **Irreversible change** (standing) | Any change that could lose or corrupt saved state (favorites, history, positions, library contents), or that touches files outside the app's own storage | That change only |

---

## Phase 0: Operating model

### P0.1 Roles, rules, and roadmap exist in the repository

- **Outcome:** Any agent can join a session cold and learn its role, the repository rules, and the plan from the repository alone.
- **Why:** The work is spread across agents with no shared memory. The repository must be that memory.
- **Done when:** `AGENTS.md`, this roadmap, and the handoff folder exist; human-facing docs link to them; no repository document names an AI model or vendor.
- **Lead:** Design Owner · **Status:** Done

---

## Phase 1: Foundation and discipline

Make the repository a place where change is cheap, safe, and checkable. This phase changes no intended user-visible behavior. The product change in Phase 2 adds a larger data model and a new subsystem, so this phase matters more than before.

### F1 A fresh clone builds and tests on both platforms

- **Outcome:** On a Mac with the documented Xcode version, a fresh clone builds the app for macOS and the iOS Simulator and runs the full test suite. It needs only documented commands and does not depend on any one machine's local Xcode state.
- **Why:** Every later goal relies on a build-and-test signal that the Tech Lead and subagents can get without guesswork.
- **Done when:**
  - The documented commands succeed from a clean clone, for both platforms, with no music folder present.
  - Everything needed to build is versioned or generated, and anything personal stays out of the repository. That boundary (music, downloaded audio, private artwork) is written down in `AGENTS.md`.
  - The exact commands are recorded under *Project facts* in `AGENTS.md`.
- **Depends on:** —
- **Lead:** Tech Lead · **Status:** Done (clean source export, Xcode 26.6, 106 macOS tests and 87 iPhone Simulator tests passed)

### F2 Every change gets an automatic pass/fail verdict

- **Outcome:** Before merge, each change gets an automatic verdict covering build (both platforms), tests, and the style checks from F3. The verdict is visible on the change itself.
- **Why:** Agents need a reliable verdict that does not depend on someone remembering to run something.
- **Done when:** A deliberately broken build or failing test on a branch shows up as a failure before merge, and a clean change shows up as passing. If hosted automation proves impractical, an equivalent local gate is documented and enforced, and the change log records why.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Done (the [clean hosted run](https://github.com/nocheinmal1212-droid/AnimenzPlayer/actions/runs/48205383649) passed on macOS and iOS 26.2, and the [intentional test failure](https://github.com/nocheinmal1212-droid/AnimenzPlayer/pull/4) appeared on its PR)

### F3 Code style is enforced by tools, not by review

- **Outcome:** Formatting and a small agreed set of lint rules are applied mechanically and consistently across the codebase.
- **Why:** Review attention should go to behavior and design, not whitespace. Consistent code also helps subagents match local conventions.
- **Done when:** One documented command formats and checks the whole project. The existing code passes. F2 runs the check.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Done (the documented style check passed both locally and in the hosted Verify workflow)

### F4 Each responsibility has one clear home

- **Outcome:** The playback coordinator does only intent coordination. Other concerns it carries today (persistence wiring, history and favorites bookkeeping, diagnostics context, now-playing refresh, and others the Tech Lead finds) each live in a component named for its job. Names left over from the old process, such as "Wave 2" and "Wave 3" bindings, are gone.
- **Why:** The coordinator is the largest file and the place where parallel work collides. Phase 2 adds a second collection, per-item progress, and new controls, and all of them touch it.
- **Done when:**
  - No intended behavior changes: the full test suite passes and the manual checks in `CONTRIBUTING.md` that touch playback, scope, and layout still pass.
  - The component table in `docs/architecture.md` matches the code one-to-one.
  - New responsibilities can be added without editing the coordinator unless they introduce a new user intent.
- **Depends on:** F1 (F2 strongly recommended first)
- **Lead:** Tech Lead · **Status:** Done (108 macOS and 89 iPhone Simulator tests passed, playback and scope checked on both platforms)

### F5 Saved state can evolve without loss

- **Outcome:** The app's saved state (favorites, history, last track and position, settings) has an explicit, versioned format. Newer builds read older saved files without losing data. There is exactly one source of truth for each preference, and today's duplicated themed-background flag is resolved.
- **Why:** Phase 2 adds per-item progress, a second collection, and listening settings. Today a decoding failure silently resets the listener's favorites and history.
- **Done when:**
  - Tests decode a fixture of the current on-disk format and keep its data.
  - A future format change has a documented, tested path.
  - A decoding failure is visible in diagnostics instead of silently wiping data.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Done (approved fixture-based migration, 116 macOS and 97 iPhone Simulator tests passed)

### F6 Supported platforms match intent

- **Outcome:** The project builds only for iOS and macOS. The visionOS configuration is removed, and docs describe the supported platforms accurately.
- **Why:** Unsupported targets add build and review surface for nothing.
- **Done when:** Build settings list only iOS and macOS destinations, and README and AGENTS facts agree.
- **Depends on:** —
- **Lead:** Tech Lead · **Status:** Done (Xcode destinations and both test suites verified)

### F7 A new build reaches the Maintainer's devices by one routine

- **Outcome:** Putting the current main branch onto the Maintainer's iPhone and Mac is a short documented routine with clear versioning. On the iPhone, the weekly reinstall that free signing forces is routine, and it never loses the library or saved state.
- **Why:** For a personal app, "shipped" means "on my devices." With a free Personal Team, the iPhone app stops opening 7 days after each install, so reinstalling is a weekly chore that must be painless and safe. Once lectures are stored on the iPhone, losing them to a botched reinstall would be costly.
- **Done when:**
  - The routine is documented, and the Maintainer confirms it works once on each platform.
  - The installed build shows a version that can be traced to a commit.
  - Reinstalling over an expired iPhone build keeps the library and saved state.
  - The Maintainer can see when the current iPhone install will expire before it does.
  - Until C1 lands, the routine also covers today's bundled music.
- **Depends on:** F1 for the release routine, F5 for preservation checks on the Maintainer's devices.
- **Lead:** Tech Lead · **Status:** Done. The [release routine](docs/releasing.md) embeds the commit and build number. Both signed bundles were verified with the actual music library. The [device checks passed by Maintainer waiver](docs/handoffs/0005-foundation-decisions.md#f7-device-verification-waiver). The [release display](docs/handoffs/0007-release-display-review.md) was verified on Mac and in the iPhone Simulator, and a signed iPhone build contained the expiry row and its provisioning profile.

### F8 The compiler checks concurrency safety

- **Outcome:** Data-race safety is enforced by the compiler rather than by convention.
- **Why:** Playback, recovery, persistence, diagnostics, and soon downloading all cross threads, and recovery bugs have been the most costly so far.
- **Open questions:** What does it cost to adopt stricter checking or a newer language mode? Is it worth doing in one step or incrementally? The Tech Lead may defer this goal with a logged rationale.
- **Depends on:** F4
- **Lead:** Tech Lead · **Status:** Provisional (deferred from Foundation)

**Foundation checkpoint: Approved on 2026-12-08.** F1–F7 are complete and F8 is deferred. This approval clears the Foundation merge gate. Later work follows its goal dependencies and the other checkpoints.

---

## Phase 2: The product change

Turn the app from a player for a bundled music library into a player for two parallel collections, fed by downloads made on the Mac. Where a goal has user-facing surfaces, the Design Owner supplies the intended experience by handoff, and it follows U1 when U1 exists. Without a spec, build with plain platform conventions; Phase 3 refines them.

### C1 One library, two parallel collections

- **Outcome:** The library holds two parallel collections, **Music** and **Lectures**.
  - Music is organized by show, as today. The anime search aliases, scopes, shuffle, and repeat keep working within it.
  - Lectures are organized by course, in the course's intended order.
  - Items live on disk and can be added and removed while the app runs, without rebuilding.
  - Every item remembers its own playback position. Lectures also show whether each one is unplayed, in progress, or finished.
- **Why:** Everything else in this phase rests on the content model. Parallel collections let each kind of listening behave correctly without compromising the other.
- **Done when:**
  - An item added at runtime on the Mac appears and plays without a rebuild.
  - Per-item positions survive a relaunch.
  - The Maintainer's existing music library, favorites, and history from the current build carry over intact, proven with a fixture test.
  - Existing music behavior tests pass unchanged or are deliberately updated.
- **Depends on:** F4, F5
- **Lead:** Tech Lead · **Status:** Done. A runtime-installed fixture played on Mac without rebuilding. Migration and per-item resume passed both platform suites. [Handoff 0008](docs/handoffs/0008-runtime-library-review.md) records the Mac and iPhone interaction checks and screenshots.

#### C1 migration checkpoint

The Maintainer approved implementation and verification with synthetic fixtures on 2026-12-08. The first migration-capable release needs to retain bundled Music so it can copy the tracks and artwork into app-owned storage after an in-place upgrade. Keep each track's exact bundled filename reference so favorites, recent history, and the resume track still resolve. Publish only complete copies, retain source files, and make interrupted copies safe to retry without duplicating tracks or restoring tracks the listener later removes.

Carry the saved resume position into per-item progress and preserve the previous state files. Fixture checks cover legacy and version 1 data, relocated app bundles, unresolved references, interrupted copies and writes, retries, and removal after migration. Approval for this work covers temporary fixture storage. An upgrade on the Maintainer's devices remains a separate step.

### C2 The iPhone sees what the Mac downloaded

- **Outcome:** Audio downloaded on the Mac appears in the iPhone's library with its metadata, artwork, and course grouping, without manual copying. Once it is on the iPhone, it plays offline.
- **Why:** Downloads happen only on the Mac, but much of the listening, lectures especially, happens on the iPhone.
- **Done when:** A newly downloaded lecture course and a newly downloaded music track both become playable on the iPhone without a cable or a manual Files step.
- **Constraint:** The Maintainer signs with a free Personal Team, so the transport must use only capabilities a Personal Team supports. That rules out iCloud capabilities (CloudKit, iCloud documents, iCloud key-value storage). The Tech Lead chooses the transport within this limit and records the choice in *Project facts*.
- **Open questions:**
  - Do positions and favorites also follow between devices now, or only the files? Following state is also a Phase 4 candidate, and it would have to use the same transport.
  - How does the iPhone manage storage for large courses?
- **Depends on:** C1
- **Lead:** Tech Lead · **Status:** In progress. The foreground pull is implemented and verified with synthetic Music and Lectures. The Maintainer approved the other inspected screens and reported a Music display glitch on iPhone. Final verification with downloads from the Mac app also needs C3. [Handoff 0009](docs/handoffs/0009-transfer-experience.md) tracks the open experience decisions. [Handoff 0011](docs/handoffs/0011-foreground-transfer-review.md) records device installation and remaining checks. [Handoff 0012](docs/handoffs/0012-iphone-player-background.md) covers the display fix.

### C3 Download from YouTube in the Mac app

- **Outcome:** In the Mac app, the Maintainer pastes a YouTube video or playlist link, chooses Music or Lectures, and gets audio-only items in that collection. Items carry title, channel, and artwork. A playlist becomes a course (or a group of music) in playlist order. Progress is visible, downloads can be cancelled, failures explain themselves in plain language, and something already in the library is not downloaded twice.
- **Why:** This is how content enters the app from now on.
- **Constraints:**
  - YouTube only. Mac only.
  - An external downloader tool on the Mac is pre-approved as a runtime dependency.
  - YouTube changes regularly break downloaders, so keeping the tool current must be routine.
  - A broken downloader must never affect playing what is already in the library.
- **Done when:**
  - Single-video and playlist links both work end to end, into each collection.
  - Cancelling or failing leaves no half-finished items in the library.
  - Updating the downloader is a documented, short routine, and the app tells the Maintainer when the downloader is the likely cause of a failure.
  - Tests cover the flow without touching the network.
- **Open questions:** How the tool is supplied and how this fits the Mac app's sandboxing. The Tech Lead decides and records the decision in *Project facts*.
- **Depends on:** C1
- **Lead:** Tech Lead (the Design Owner supplies the flow's UX by handoff) · **Status:** Ready

### C4 Listening controls fit long audio

- **Outcome:** Lectures get controls made for long listening:
  - **Skip:** back and forward by adjustable intervals, set independently, both 15 seconds by default.
  - **Speed:** 0.5× to 3× in 0.1× steps with natural pitch. One global speed that each course can override.
  - **Everywhere:** the same skip and speed work from the app, the lock screen and Control Center, headphones, and the Mac's keyboard and media keys.
  - **Resume and continue:** lectures resume where they left off, and finishing one can continue to the next in its course.
- **Why:** Precise position and speed control is the main reason to listen to lectures here rather than elsewhere.
- **Done when:**
  - Every control path is verified on each platform.
  - Intervals, global speed, and per-course overrides persist across relaunch.
  - The interval and speed logic has tests.
- **Note:** Whether Music also shows skip and speed controls is a U1 decision. Until then they are hidden for Music.
- **Depends on:** C1, F4
- **Lead:** Tech Lead · **Status:** In progress. The lecture speed picker, device default, course overrides, and system rate command are implemented. The system time-skip path accepts independent 15-second defaults. The in-app skip controls, interval settings, Mac keyboard access, and verification on physical system control surfaces remain. [Handoff 0013](docs/handoffs/0013-lecture-speed-review.md) covers speed. [Handoff 0014](docs/handoffs/0014-lecture-skip-controls.md) requests the skip control decisions.

### C5 A name and icon that fit the app

- **Outcome:** The app has a new name and icon, chosen by the Maintainer from Design Owner proposals. They appear consistently on both platforms, in the system Now Playing surfaces, and in the Mac menu bar, together with an intentional accent color. The internal app identifier does not change, so saved data stays where it is.
- **Why:** The app is no longer only an Animenz music player, and today a fresh build has no icon at all because the asset catalog is not versioned.
- **Done when:**
  - The Maintainer picks a name and icon direction at the *Name* checkpoint.
  - The name and icon ship on both platforms, and saved data is intact after updating.
  - Repository docs use the new name. Renaming the GitHub repository is the Maintainer's call.
- **Depends on:** — for proposals; F1 for delivery
- **Lead:** Design Owner (proposals, icon direction) → Tech Lead (delivery) · **Status:** Ready

---

## Phase 3: Interface and experience

Make the app feel deliberate and native for both collections on both platforms. The Design Owner sets direction (U1). Later goals stay provisional until the *Design direction* checkpoint and will be refined from U1's findings.

### U1 A documented design direction, grounded in the current app

- **Outcome:** An audit of the current interface on iPhone and Mac, plus a design direction the Maintainer has approved. It covers:
  - the layout model per platform
  - how the two collections sit side by side
  - the Mac download flow
  - lecture listening controls
  - visual language and motion
  - a small set of design tokens and principles

  C3 and C4 get UX specs by handoff, and U2–U5 are written to this direction.
- **Why:** Without a shared direction, UI work turns into one-off tweaks. Visual decisions belong to the Design Owner.
- **Done when:** The direction document lives under `docs/design/`. UX handoffs for C3 and C4 are written. U2–U5 are revised to match. The *Design direction* checkpoint is passed.
- **Depends on:** The Tech Lead's baseline screenshots (handoff 0001). It may run in parallel with Phases 1 and 2.
- **Lead:** Design Owner · **Status:** Ready

### U2 Browsing and listening don't compete for space

- **Outcome:** On each platform the now-playing experience has a compact state that leaves the library usable and an expanded state that gives the audio focus. The expanded state differs by collection: music gets artwork and transport, lectures get position, skip, and speed.
- **Why:** Today one fixed-size player panel with large artwork takes a large share of the screen, especially on iPhone.
- **Open questions:** Settled by U1.
- **Depends on:** U1, C4
- **Lead:** Tech Lead · **Status:** Provisional

### U3 Each collection is navigable the way the listener thinks about it

- **Outcome:** Music can be browsed by show and other groupings the show catalog already knows. Lectures can be browsed by course, with progress visible at a glance. Moving between collections is quick, and navigation stays fast at the library's real size.
- **Why:** The app already derives shows, aliases, and acronyms, but only search exposes them. Courses with dozens of hour-long lectures need progress at a glance.
- **Open questions:** Which groupings matter for music (show, OP/ED/OST/medley, recently added)? How does search behave across collections? How does browsing interact with playback scope?
- **Depends on:** U1, C1
- **Lead:** Tech Lead · **Status:** Provisional

### U4 Preferences are visible and in one place

- **Outcome:** Every user-facing preference is reachable from a settings surface that follows each platform's conventions. That includes skip intervals, default speed, and the currently hidden themed-background toggle.
- **Why:** Hidden preferences are effectively broken features.
- **Depends on:** U1, F5, C4
- **Lead:** Tech Lead · **Status:** Provisional

### U5 Accessibility and fit-and-finish baseline

- **Outcome:** The app is fully usable with VoiceOver, larger text sizes (Dynamic Type), Reduce Motion, keyboard-only use on Mac, and both light and dark appearance. Empty, loading, downloading, and error states are consistent with the design direction.
- **Why:** Polish is mostly the sum of these details, and they are easiest to keep once they are first established.
- **Open questions:** The audit checklist and pass bar come from U1.
- **Depends on:** U1
- **Lead:** Tech Lead · **Status:** Provisional

### U6 The app has an identity

- **Status:** Superseded by C5, which now covers name, icon, and accent color.

---

## Phase 4: Features

Make the app more useful for its one listener. Nothing in this phase is committed until the *Feature shortlist* checkpoint.

### N1 An approved, researched feature shortlist

- **Outcome:** The Maintainer has approved a prioritized shortlist of features. Each feature has its rationale, expected value, rough cost, risks to playback reliability, and the state it adds. Approved items become N-goals in this phase.
- **Why:** Features should earn their place against the north star, not accumulate.
- **Done when:** The shortlist is under `docs/design/` and the *Feature shortlist* checkpoint is passed.
- **Depends on:** — (research may start now; delivery waits for the *Core usable* checkpoint)
- **Lead:** Design Owner · **Status:** Ready

#### Candidate pool (non-binding input to N1)

These are hypotheses for N1 to evaluate, not commitments. N1 may drop, merge, or add to them freely.

- **Captions and transcripts.** Fetch captions published with a video for follow-along text and search inside a lecture. Speech-to-text only where no captions exist.
- **Bookmarks and notes.** Mark a moment in a lecture, add a note, and jump back to it later.
- **Chapters.** Jump between chapters when the source video defines them.
- **State follows the listener.** Positions, finished status, and favorites match on iPhone and Mac (if C2 does not already cover it). iCloud is unavailable with free signing, so this would use C2's transport.
- **Follow a playlist.** The Mac picks up new videos added to a followed course playlist.
- **Storage management.** See space used, remove finished lectures, and choose what the iPhone keeps.
- **Clearer speech.** Trim silences and boost voices for lectures.
- **System integration.** Widgets, a Mac menu-bar mini player, and Shortcuts or voice actions ("resume my lecture", "play AOT").
- **Link back to the source.** Open the original video for an item.
- **Listening insights.** Time spent per course, and music play counts or "rediscover" suggestions.
- **Music playback refinements.** Gapless transitions and loudness consistency. Measure their value before proposing them.

### N2+ Approved features

- **Outcome:** Defined after the *Feature shortlist* checkpoint, one goal per approved feature, in the format above.
- **Lead:** Tech Lead · **Status:** Provisional

---

## Phase 5: Sustain (provisional)

Direction only. These will be shaped once the earlier phases show what upkeep actually costs.

- **S1 Performance holds as the library grows.** Launch, search, scrolling, and artwork stay responsive with a much larger music library and hundreds of hours of lectures, measured rather than assumed.
- **S2 Downloading stays healthy.** When YouTube changes break downloading, the problem is noticed quickly and the fix is routine.
- **S3 Docs stay true.** Architecture, troubleshooting, and agent docs match the code at every checkpoint without a cleanup pass.
- **S4 Platform upgrades are routine.** Moving to a new Xcode or OS release is a documented, low-drama step.

---

## Change log

Append-only. Newest entry last. Format: `YYYY-MM-DD · Role · Change · Why / evidence`.

- 2026-12-08 · Design Owner · Created roadmap (Phases 0–4) and marked P0.1 Done. · Initial plan, agreed with the Maintainer: personal app, iOS and macOS first-class, visionOS dropped, default revision and checkpoint rules.
- 2026-12-08 · Design Owner · Product change. Added Phase 2 (C1–C5: two parallel collections, Mac-to-iPhone library, YouTube download in the Mac app, lecture listening controls, new name and icon). Renumbered features to Phase 4 and sustain to Phase 5. Rewrote the north star, principles, and non-goals. Named checkpoints instead of lettering them, and added the *Name* and *Core usable* checkpoints. Superseded U6 with C5. Updated U1–U5 and the candidate pool for lectures. Added lecture context to F4, F5, and F7 without changing their intent. · Maintainer decision: the app becomes a personal player for music plus downloaded lectures (for example MIT OpenCourseWare). Music stays. Downloading happens in the Mac app only, from YouTube only, audio only. Transcription is optional.
- 2026-12-08 · Design Owner · Added free-signing constraints: F7 now covers the weekly iPhone reinstall, keeping data intact, and seeing when the install expires. C2 is limited to Personal Team capabilities (no iCloud) and promoted to Ready, since its transport question is answered. Updated the state-sync candidate. · The Maintainer uses a free Apple developer account (Personal Team). Apple's terms for it: iOS provisioning expires after 7 days, at most 3 apps per device, and no iCloud or push capabilities.
- 2026-12-08 · Tech Lead · Recorded the Maintainer's Irreversible change approval for F5 implementation with synthetic fixtures. F7 device verification follows F5. · Existing favorites, history, and resume records store absolute paths and can become unresolved when an app replacement moves the bundled files. The approved design keeps the original file intact and stages new state separately. See [handoff 0005](docs/handoffs/0005-foundation-decisions.md).
- 2026-12-08 · Tech Lead · Deferred F8 from Foundation and retained its provisional status. · Handoff 0001 leaves compiler concurrency adoption provisional. Xcode 26.6 reports Swift 6 isolation warnings in the existing app and test sources, and the Foundation work retains Swift 5 language mode.
- 2026-12-08 · Tech Lead · Recorded the Maintainer's waiver of F7's Mac and iPhone in-place upgrade checks, including the iPhone reinstall after expiration. The checks count as passed for F7. · Both signed builds were verified with the actual library. The skipped device checks leave saved-state preservation on the Maintainer's installations unverified. See [handoff 0005](docs/handoffs/0005-foundation-decisions.md#f7-device-verification-waiver).
- 2026-12-08 · Tech Lead · Completed F7 and reached the Foundation checkpoint. · [Handoff 0007](docs/handoffs/0007-release-display-review.md) records the Mac and iPhone captures, signed iPhone bundle inspection, and both full test suites. The device-upgrade waiver carries forward.
- 2026-12-08 · Tech Lead · Recorded the Maintainer's approval of the Foundation checkpoint. · F1–F7 were complete and F8 was deferred. The approval clears the Foundation merge gate. C1 is the next library goal, with existing-data migration subject to the Irreversible change checkpoint.
- 2026-12-08 · Tech Lead · Recorded the Maintainer's Irreversible change approval for C1 implementation and verification with synthetic fixtures. · The [C1 migration checkpoint](#c1-migration-checkpoint) describes source and saved-state preservation. An upgrade on the Maintainer's devices remains a separate step.
- 2026-12-09 · Tech Lead · Completed C1 verification with synthetic fixtures. · Foreground Mac checks passed for collection switching, lecture playback, scrubbing, and Music search scope and shortcuts. The Mac and iPhone review captures are in [handoff 0008](docs/handoffs/0008-runtime-library-review.md).
- 2026-12-09 · Tech Lead · Started C2 with the local transfer package. · Synthetic libraries exercise metadata and artwork transfer, course order, retries, and rejection of damaged files before publication. [Handoff 0009](docs/handoffs/0009-transfer-experience.md) requests the remaining product decisions.
- 2026-12-09 · Tech Lead · Added C2 discovery and authenticated pairing. · The local smoke check verified Bonjour discovery, rejection of a different certificate pin before request delivery, pairing, authentication, and revocation. Foreground media transfer and physical iPhone verification remain part of C2.
- 2026-12-09 · Tech Lead · Implemented the C2 foreground media pull and reached the device verification checkpoint. · The local smoke transferred synthetic Music, an ordered lecture course, and artwork over the authenticated connection. The copied audio opened with sharing stopped. The Maintainer's in-place upgrade requires separate approval. See [handoff 0011](docs/handoffs/0011-foreground-transfer-review.md).
- 2026-12-09 · Tech Lead · Recorded the Maintainer's approval of the first in-place upgrade and launch on Mac and iPhone for inspection. · The older Mac app was still writing the legacy state after version 1 had been created. First migration into version 2 uses that newer legacy save and retains both source files.
- 2026-12-09 · Tech Lead · Started C4 and recorded the Maintainer's approval of 0.1× lecture speed steps. · The resulting range includes 1.4×. Both platform suites passed with coverage for course overrides, relaunch, and paused speed changes.
- 2026-12-09 · Tech Lead · Fixed the iPhone Music display glitch reported during C2 inspection. · Matched simulator captures show the player background covering the bottom safe area where a track row used to appear. See [handoff 0012](docs/handoffs/0012-iphone-player-background.md).
