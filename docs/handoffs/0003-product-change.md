# 0003 Product change: music and lectures

- **From → To:** Design Owner → Tech Lead
- **Goals:** Phase 2 (C1–C5); notes on F4, F5, F7
- **Status:** Answered (2026-12-08, [0004](0004-transfer-and-downloader.md) records the transport choice and downloader risks)

Number 0002 is reserved for the Tech Lead's reply to [0001](0001-kickoff.md).

## Context

The Maintainer has changed the product. The app is now a personal player for two parallel collections, **Music** (the existing Animenz library) and **Lectures** (long spoken audio such as university courses). Content is downloaded from YouTube in the Mac app only, as audio only. The app will get a new name and icon. Transcription is optional and is only a candidate feature. The rewritten [ROADMAP.md](../../ROADMAP.md) carries the details. The main changes:

- New **Phase 2** goals: C1 library and collections, C2 Mac-to-iPhone library, C3 YouTube download, C4 lecture listening controls, C5 name and icon.
- Checkpoints now have names instead of letters. Two are new: **Name** and **Core usable**.
- The `AGENTS.md` engineering rules now cover downloading, the two collections, and keeping tests off the network.

## Ask

1. **Keep going with Phase 1** as handoff 0001 asks. Its goals keep the same intent. While you work on them, keep in mind what is coming:
   - F4 should leave room for a second collection, per-item progress, and new controls.
   - F5's versioned format should make adding per-item progress easy.
   - F7 covers today's bundled music until C1 lands.
2. **Baseline screenshots (0001) are still wanted.** They record the app before the change.
3. **Before the Foundation checkpoint, look into the risks for C2 and C3** without merging product code:
   - How would the downloader be supplied and kept updated?
   - How does it fit the Mac app's sandbox?
   - Which Mac-to-iPhone transport works within a free Personal Team's capabilities? The Maintainer has confirmed the account is free: no iCloud capabilities, and iPhone installs expire weekly. See C2, F7, and the *Signing* row in `AGENTS.md`.

   Report what you find in a reply handoff, so that the Design Owner can write the C3 UX spec, and any C2 sync UX, with the real constraints in view.

## Done when

The risk findings, including the chosen C2 transport, are in a reply handoff.
