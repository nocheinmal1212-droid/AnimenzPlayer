# Roadmap

This document is addressed to the **Tech Lead**. It says *what* the project must achieve and *why*. It does not say *how*: breaking goals into work, choosing approaches, and assigning subagents is the Tech Lead's job. Read [AGENTS.md](AGENTS.md) first for roles, rules, and project facts.

The roadmap is a living plan. Near-term goals are concrete; later goals are deliberately provisional and will be sharpened as the work teaches us more.

## Product north star

Animenz Player is a **personal** music player for the Maintainer's own library of Animenz piano arrangements, on **iPhone and Mac**. It should feel like a native, carefully made app on each platform. It should be reliable enough to stay out of the way, and easy and safe to keep improving.

### Principles

Use these to settle judgment calls the goals do not cover.

1. **Personal first.** One listener, their devices, their library. No accounts, analytics, store compliance, or multi-user concerns.
2. **Native on each platform.** iOS and macOS are both first-class. Each follows its own platform conventions rather than sharing one compromise layout.
3. **The music comes first.** The interface supports listening and finding music, and otherwise stays quiet.
4. **Playback is sacred.** No change may make playback, resume, or recovery less reliable. When in doubt, protect playback.
5. **Leave it easier.** Every change leaves the codebase and docs at least as easy to understand, change, and verify as it found them.

### Non-goals

- visionOS or any platform other than iOS and macOS.
- App Store distribution, monetization, or sharing the library with others.
- Streaming, online catalogs, or accounts.
- Adding third-party runtime dependencies without Design Owner approval (see [AGENTS.md](AGENTS.md#decision-rights)).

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

Phases are ordered, but goals inside a phase are not. A later phase's goal may start early if its dependencies are met and it does not collide with in-flight work.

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
| **A. Foundation complete** | All Phase 1 goals `Done` or explicitly deferred | Phase 2 implementation goals |
| **B. Design direction** | U1 ready for review | U2 onward |
| **C. Feature shortlist** | N1 ready for review | Every Phase 3 feature goal |
| **D. Irreversible change** | Any change that could lose or corrupt saved state (favorites, history, positions), or that touches files outside the repository, such as the Maintainer's music | That change only |

---

## Phase 0: Operating model

### P0.1 Roles, rules, and roadmap exist in the repository

- **Outcome:** Any agent can join a session cold and learn its role, the repository rules, and the plan from the repository alone.
- **Why:** The work is spread across agents with no shared memory. The repository must be that memory.
- **Done when:** `AGENTS.md`, this roadmap, and the handoff folder exist; human-facing docs link to them; no repository document names an AI model or vendor.
- **Lead:** Design Owner · **Status:** Done

---

## Phase 1: Foundation and discipline

Make the repository a place where change is cheap, safe, and checkable. This phase changes no intended user-visible behavior.

### F1 A fresh clone builds and tests on both platforms

- **Outcome:** On a Mac with the documented Xcode version, a fresh clone builds the app for macOS and the iOS Simulator and runs the full test suite. It needs only documented commands and does not depend on any one machine's local Xcode state.
- **Why:** Every later goal relies on a build-and-test signal that the Tech Lead and subagents can get without guesswork.
- **Done when:**
  - The documented commands succeed from a clean clone, for both platforms, with no music folder present.
  - Everything needed to build is versioned or generated, and anything personal stays out of the repository. That boundary (music, any private artwork) is written down in `AGENTS.md`.
  - The exact commands are recorded under *Project facts* in `AGENTS.md`.
- **Depends on:** —
- **Lead:** Tech Lead · **Status:** Ready

### F2 Every change gets an automatic pass/fail verdict

- **Outcome:** Before merge, each change gets an automatic verdict covering build (both platforms), tests, and the style checks from F3. The verdict is visible on the change itself.
- **Why:** Agents need a reliable verdict that does not depend on someone remembering to run something.
- **Done when:** A deliberately broken build or failing test on a branch shows up as a failure before merge, and a clean change shows up as passing. If hosted automation proves impractical, an equivalent local gate is documented and enforced, and the change log records why.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Ready

### F3 Code style is enforced by tools, not by review

- **Outcome:** Formatting and a small agreed set of lint rules are applied mechanically and consistently across the codebase.
- **Why:** Review attention should go to behavior and design, not whitespace. Consistent code also helps subagents match local conventions.
- **Done when:** One documented command formats and checks the whole project. The existing code passes. F2 runs the check.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Ready

### F4 Each responsibility has one clear home

- **Outcome:** The playback coordinator does only intent coordination. Other concerns it carries today (persistence wiring, history and favorites bookkeeping, diagnostics context, now-playing refresh, and others the Tech Lead finds) each live in a component named for its job. Names left over from the old process, such as "Wave 2" and "Wave 3" bindings, are gone.
- **Why:** The coordinator is the largest file and the place where parallel work collides. The UI and feature phases will touch it constantly.
- **Done when:**
  - No intended behavior changes: the full test suite passes and the manual checks in `CONTRIBUTING.md` that touch playback, scope, and layout still pass.
  - The component table in `docs/architecture.md` matches the code one-to-one.
  - New responsibilities can be added without editing the coordinator unless they introduce a new user intent.
- **Depends on:** F1 (F2 strongly recommended first)
- **Lead:** Tech Lead · **Status:** Ready

### F5 Saved state can evolve without loss

- **Outcome:** The app's saved state (favorites, history, last track and position, settings) has an explicit, versioned format. Newer builds read older saved files without losing data. There is exactly one source of truth for each preference, and today's duplicated themed-background flag is resolved.
- **Why:** Phases 2 and 3 will add state such as settings and feature data. Today a decoding failure silently resets the listener's favorites and history.
- **Done when:**
  - Tests decode a fixture of the current on-disk format and keep its data.
  - A future format change has a documented, tested path.
  - A decoding failure is visible in diagnostics instead of silently wiping data.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Ready · **Checkpoint D applies** if the stored format changes.

### F6 Supported platforms match intent

- **Outcome:** The project builds only for iOS and macOS. The visionOS configuration is removed, and docs describe the supported platforms accurately.
- **Why:** Unsupported targets add build and review surface for nothing.
- **Done when:** Build settings list only iOS and macOS destinations, and README and AGENTS facts agree.
- **Depends on:** —
- **Lead:** Tech Lead · **Status:** Ready

### F7 A new build reaches the Maintainer's devices by one routine

- **Outcome:** Putting the current main branch onto the Maintainer's iPhone and Mac, music included, is a short documented routine with clear versioning.
- **Why:** For a personal app, "shipped" means "on my devices." Every feature is worth nothing until it gets there.
- **Done when:** The routine is documented, and the Maintainer confirms it works once on each platform. The installed build shows a version that can be traced to a commit.
- **Depends on:** F1
- **Lead:** Tech Lead · **Status:** Ready

### F8 The compiler checks concurrency safety

- **Outcome:** Data-race safety is enforced by the compiler rather than by convention.
- **Why:** Playback, recovery, persistence, and diagnostics all cross threads, and recovery bugs have been the most costly so far.
- **Open questions:** What does it cost to adopt stricter checking or a newer language mode? Is it worth doing in one step or incrementally? The Tech Lead may defer this goal with a logged rationale.
- **Depends on:** F4
- **Lead:** Tech Lead · **Status:** Provisional

---

## Phase 2: Interface and experience

Make the app feel deliberate and native on both platforms. The Design Owner sets direction (U1); later goals are provisional until Checkpoint B and will be refined from U1's findings.

### U1 A documented design direction, grounded in the current app

- **Outcome:** An audit of the current interface on iPhone and Mac, plus a design direction the Maintainer has approved. The direction covers layout model per platform, visual language, motion, and a small set of design tokens and principles. Later UI goals are written to this direction.
- **Why:** Without a shared direction, UI work turns into one-off tweaks. Visual decisions belong to the Design Owner.
- **Done when:** The direction document lives under `docs/design/`. U2–U6 are revised to match it. Checkpoint B is passed.
- **Depends on:** A baseline set of screenshots from the Tech Lead (see the first handoff). It does not depend on Phase 1 and may run in parallel.
- **Lead:** Design Owner · **Status:** Ready

### U2 Browsing and listening don't compete for space

- **Outcome:** On each platform the now-playing experience has a compact state that leaves the library usable and an expanded state that gives the music focus. Moving between them feels native: a mini player and full player on iPhone, desktop-appropriate structure on Mac.
- **Why:** Today one fixed-size player panel with large artwork takes a large share of the screen, especially on iPhone.
- **Open questions:** Settled by U1.
- **Depends on:** U1, F4
- **Lead:** Tech Lead · **Status:** Provisional

### U3 The library can be navigated the way the listener thinks about it

- **Outcome:** Beyond one numbered list, the listener can browse by show and other groupings the existing show catalog already knows. Navigation stays fast at the library's real size.
- **Why:** The app already derives shows, aliases, and acronyms, but only search exposes them.
- **Open questions:** Which groupings matter (show, type such as OP/ED/OST/medley, recently added)? How does browsing interact with playback scope?
- **Depends on:** U1
- **Lead:** Tech Lead · **Status:** Provisional

### U4 Preferences are visible and in one place

- **Outcome:** Every user-facing preference, including the currently hidden themed-background toggle, is reachable from a settings surface that follows each platform's conventions.
- **Why:** Hidden preferences are effectively broken features.
- **Depends on:** U1, F5
- **Lead:** Tech Lead · **Status:** Provisional

### U5 Accessibility and fit-and-finish baseline

- **Outcome:** The app is fully usable with VoiceOver, Dynamic Type or larger text, Reduce Motion, keyboard-only use on Mac, and both light and dark appearance. Empty, loading, and error states are consistent with the design direction.
- **Why:** Polish is mostly the sum of these details, and they are easiest to keep once they are first established.
- **Open questions:** The audit checklist and pass bar come from U1.
- **Depends on:** U1
- **Lead:** Tech Lead · **Status:** Provisional

### U6 The app has an identity

- **Outcome:** The app icon, accent color, and naming are intentional and consistent across both platforms, the system Now Playing surfaces, and the menu bar.
- **Why:** The repository currently has no asset catalog, so a fresh build has no identity at all.
- **Depends on:** U1, F1
- **Lead:** Design Owner (direction) → Tech Lead (delivery) · **Status:** Provisional

---

## Phase 3: Features

Make the app more useful for its one listener. Nothing in this phase is committed until Checkpoint C.

### N1 An approved, researched feature shortlist

- **Outcome:** The Maintainer has approved a prioritized shortlist of features. Each feature has its rationale, expected value, rough cost, risks to playback reliability, and the state it adds. Approved items become N-goals in this phase.
- **Why:** Features should earn their place against the north star, not accumulate.
- **Done when:** The shortlist is under `docs/design/` and Checkpoint C is passed.
- **Depends on:** — (research may start now; any delivery depends on Phase 1)
- **Lead:** Design Owner · **Status:** Ready

#### Candidate pool (non-binding input to N1)

These are hypotheses for N1 to evaluate, not commitments. N1 may drop, merge, or add to them freely.

- **Add music without rebuilding.** Today the library is bundled at build time, so every new arrangement needs a rebuild. Candidate: a user-chosen folder or import flow on each platform.
- **One library state across iPhone and Mac.** Favorites, history, and possibly playback position follow the listener between devices.
- **User-controlled queue.** "Play next", "add to queue", and a visible up-next list within the existing scope model.
- **Playlists or saved scopes.** Persist a search, show, or hand-picked set as something to return to.
- **System integration.** Widgets, a Mac menu-bar mini player, and voice or Shortcuts actions ("play AOT").
- **Link back to the source.** Filenames already carry the source video ID, so the app could open the original performance.
- **Listening insights.** Play counts and "rediscover" suggestions built on the history the app already keeps.
- **Playback refinements.** Gapless transitions, loudness consistency across recordings. Their value is unproven: measure before proposing.

### N2+ Approved features

- **Outcome:** Defined after Checkpoint C, one goal per approved feature, in the format above.
- **Lead:** Tech Lead · **Status:** Provisional

---

## Phase 4: Sustain (provisional)

Direction only. These will be shaped once Phases 1–3 show what upkeep actually costs.

- **S1 Performance holds as the library grows.** Launch, search, scrolling, and artwork stay responsive at several times today's library size, measured rather than assumed.
- **S2 Docs stay true.** Architecture, troubleshooting, and agent docs match the code at every checkpoint without a cleanup pass.
- **S3 Platform upgrades are routine.** Moving to a new Xcode or OS release is a documented, low-drama step.

---

## Change log

Append-only. Newest entry last. Format: `YYYY-MM-DD · Role · Change · Why / evidence`.

- 2026-12-08 · Design Owner · Created roadmap (Phases 0–4) and marked P0.1 Done. · Initial plan, agreed with the Maintainer: personal app, iOS and macOS first-class, visionOS dropped, default revision and checkpoint rules.
