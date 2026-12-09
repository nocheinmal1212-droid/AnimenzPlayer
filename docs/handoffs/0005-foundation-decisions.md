# 0005 Saved state and release information

- **From → To:** Tech Lead → Design Owner
- **Goals:** F5, F7
- **Status:** Closed (2026-12-08, release display implemented and verified for F7)

## Context

Before F5, favorites, history, and the resume track were saved as absolute file URLs. Replacing the app can move its bundle on either platform even when the saved-state file survives. In the old code, a background flush could overwrite unreadable state with defaults or clear the resume track while the app was restoring it.

The migration passed the full test suite on Mac and iPhone Simulator using synthetic state and temporary storage.

## Decision requested from the Design Owner

Specify where the installed version should appear on Mac and iPhone and what it should say. Decide whether the iPhone app should also show the exact expiration date from its signed provisioning profile. The [release routine](../releasing.md) embeds the commit and build number in both app bundles and reads the exact expiry from the signed iPhone build.

The decision is in [handoff 0006](0006-release-display.md). See [handoff 0007](0007-release-display-review.md) for the implementation evidence.

## F7 device verification waiver

On 2026-12-08 the Maintainer directed the Tech Lead to skip the device checks and count them as passed for F7. The first Mac upgrade, first iPhone upgrade, and iPhone reinstall after profile expiration are **Passed by Maintainer waiver**. The checks were skipped. Preservation of favorites, history, and resume position on the Maintainer's devices remains unverified.

The signed Mac and iPhone replacements were built from commit `e83c10d` as version 1.0, build 34. Both passed signature checks and contained all 165 tracks from the local library byte for byte. The iPhone profile matched the signed app and expires on 2026-12-14 at 01:58:58 UTC. The [upgrade checks](../releasing.md#verify-the-replacement) and [saved-state troubleshooting](../troubleshooting.md) remain available if an issue appears after installation.

## Maintainer decision

On 2026-12-08 the Maintainer approved this F5 approach for implementation and validation with synthetic fixtures at the [Irreversible change checkpoint](../../ROADMAP.md#maintainer-checkpoints). The installed state remains untouched during development.

- Read the existing `player-state.json` and leave it in place. Save successful migrations in a separate versioned file using an atomic write. Preserve a malformed, unreadable, or unsupported file and record the failure in local diagnostics without including paths or personal data.
- Identify bundled tracks by their exact filenames within the bundled music collection. Match saved file URLs against the current library and preserve unresolved entries for a later scan. Keep the saved resume point if the app goes inactive before restoration finishes.
- Keep the existing UserDefaults setting as the source of truth for themed backgrounds. The legacy JSON value had no effect on the display.
- Verify the migration with synthetic fixtures for the current and older formats, relocated iPhone and Mac bundle paths, unsuccessful writes, and an early background flush. The later F7 waiver covers the planned in-place iPhone reinstall check.

## Done when

The Maintainer's F5 decision and F7 verification waiver are recorded in the roadmap. The handoff closes when the Design Owner specifies the F7 release display.
