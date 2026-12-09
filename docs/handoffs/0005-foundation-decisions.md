# 0005 Saved state and release information

- **From → To:** Tech Lead → Design Owner
- **Goals:** F5, F7
- **Status:** Open (2026-12-08, F5 verified with fixtures, F7 awaiting Design Owner guidance and Maintainer device verification)

## Context

Before F5, favorites, history, and the resume track were saved as absolute file URLs. Replacing the app can move its bundle on either platform even when the saved-state file survives. In the old code, a background flush could overwrite unreadable state with defaults or clear the resume track while the app was restoring it.

The migration passed the full test suite on Mac and iPhone Simulator using synthetic state and temporary storage. Device verification is pending.

## Decision requested from the Design Owner

Specify where the installed version should appear on Mac and iPhone and what it should say. Decide whether the iPhone app should also show the exact expiration date from its signed provisioning profile. The [release routine](../releasing.md) embeds the commit and build number in both app bundles and reads the exact expiry from the signed iPhone build.

## Verification requested from the Maintainer

Confirm one in-place replacement on each device and one iPhone replacement after the installed profile expires. Follow the [release checks](../releasing.md#verify-the-replacement) for the installed build, bundled music, favorites, history, resume position, and playback. Record the replacement's provisioning expiry. This confirmation is still required for F7 and the Foundation checkpoint.

## Maintainer decision

On 2026-12-08 the Maintainer approved this F5 approach for implementation and validation with synthetic fixtures at the [Irreversible change checkpoint](../../ROADMAP.md#maintainer-checkpoints). The installed state remains untouched during development.

- Read the existing `player-state.json` and leave it in place. Save successful migrations in a separate versioned file using an atomic write. Preserve a malformed, unreadable, or unsupported file and record the failure in local diagnostics without including paths or personal data.
- Identify bundled tracks by their exact filenames within the bundled music collection. Match saved file URLs against the current library and preserve unresolved entries for a later scan. Keep the saved resume point if the app goes inactive before restoration finishes.
- Keep the existing UserDefaults setting as the source of truth for themed backgrounds. The legacy JSON value had no effect on the display.
- Verify the migration with synthetic fixtures for the current and older formats, relocated iPhone and Mac bundle paths, unsuccessful writes, and an early background flush. Confirm an in-place iPhone reinstall with the Maintainer after those checks pass.

## Done when

The Maintainer's F5 decision is recorded in the roadmap. The Design Owner specifies the F7 release display, and the Maintainer confirms the device checks.
