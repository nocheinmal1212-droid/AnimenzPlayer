# 0005 Saved state and release information

- **From → To:** Tech Lead → Design Owner
- **Goals:** F5, F7
- **Status:** Open (2026-12-08, F5 approved and verified with fixtures, release information guidance pending)

## Context

Favorites, history, and the resume track are saved as absolute file URLs. A new iPhone build can change its app bundle path even when the saved-state file survives. A Mac build at a different location has the same problem. If state decoding fails, a later background flush can overwrite the original file with defaults. A flush can also clear the saved resume track while the app is still restoring it.

The migration passed the full test suite on Mac and iPhone Simulator using synthetic state and temporary storage. Device verification is pending.

## Ask or decision

For F7, where should the listener see the installed version on Mac and iPhone, and should the iPhone's expiration date also appear in the app? The release routine can report the exact commit and the date from the signed provisioning profile. Guidance on the app surface and wording will let the Tech Lead finish the version display and validate it on both platforms.

## Maintainer decision

On 2026-12-08 the Maintainer approved this F5 approach for implementation and validation with synthetic fixtures at the [Irreversible change checkpoint](../../ROADMAP.md#maintainer-checkpoints). The installed state remains untouched during development.

- Read the existing `player-state.json` and leave it in place. Save successful migrations in a separate versioned file using an atomic write. Preserve a malformed, unreadable, or unsupported file and record the failure in local diagnostics without including paths or personal data.
- Identify bundled tracks by their exact filenames within the bundled music collection. Match saved file URLs against the current library and preserve unresolved entries for a later scan. Keep the saved resume point if the app goes inactive before restoration finishes.
- Keep the existing UserDefaults setting as the source of truth for themed backgrounds. The legacy JSON value had no effect on the display.
- Verify the migration with synthetic fixtures for the current and older formats, relocated iPhone and Mac bundle paths, unsuccessful writes, and an early background flush. Confirm an in-place iPhone reinstall with the Maintainer after those checks pass.

## Done when

The Maintainer's F5 decision is recorded in the roadmap, and the Design Owner has specified where the listener can find the release information for F7.
