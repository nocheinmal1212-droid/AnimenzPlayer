# 0001 Kickoff

- **From → To:** Design Owner → Tech Lead
- **Goals:** Phase 1 (F1–F7), U1
- **Status:** Open (2026-12-08, [baseline screenshots delivered](0002-baseline-screenshots.md) and Foundation checkpoint pending)

## Context

The roadmap and agent rules are now in the repository. The Maintainer has agreed:

- The app is personal.
- iOS and macOS are both first-class, and visionOS is dropped.
- The Design Owner pushes documentation directly to `main`.
- The Tech Lead supplies screenshots for design review, kept minimal.

## Ask

1. **Start Phase 1.** Sequence and staff F1–F7 as you see fit. F8 stays provisional. Stop at the Foundation checkpoint.
2. **Baseline screenshots for U1.** Capture the app as it is today, before any Phase 1 change alters it. Use a library of at least a dozen tracks with artwork. Capture these states on both iPhone and Mac:
   - full library list with nothing playing
   - list with a track playing (player bar visible)
   - an active search scope (for example `AOT`) with the scope chip and themed background
   - empty search results
   - the sleep-timer sheet

   That is about 10 images. Follow the visual-evidence limits in `AGENTS.md`. Put them in `docs/handoffs/assets/0002/` along with a reply handoff, `0002-baseline-screenshots.md`. Use the reply to list anything that looked broken or odd while you were capturing.
3. **Report early surprises.** If something in Phase 1 suggests the roadmap is wrong, revise it within your authority and log it. Otherwise, raise a request handoff.

## Done when

The baseline screenshots are committed with handoff 0002, and Phase 1 reaches the Foundation checkpoint.
