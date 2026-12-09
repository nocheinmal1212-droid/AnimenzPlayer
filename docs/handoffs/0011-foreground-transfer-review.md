# 0011 Foreground library transfer review

- **From → To:** Tech Lead → Design Owner
- **Goals:** C2
- **Status:** Open (2026-12-09, fixture transfer verified)

## Context

A paired iPhone connects to the Mac when the app comes to the foreground. It receives missing items sequentially and publishes each complete item to the library. A cancelled or interrupted item can be retried. Installed items keep playing locally. Device Pairing reports progress and lets the listener retry an interruption.

The paired iPhone sheet with a synthetic Mac shows the completed pull. The Mac sharing sheet was captured in the pairing review. [iPhone transfer status](assets/0011/iphone-library-transfer.png) · [Mac pairing review](0010-device-pairing-review.md)

## Verification

- A local authenticated Bonjour pull copied one synthetic Music item and a two-lecture course with artwork. It preserved course order, skipped installed items on a second pull, and opened the copied audio through AVFoundation after the Mac listener stopped. Denied and unavailable media requests left no staged file.
- A simulator UI check opened the pairing sheet, verified the synthetic up-to-date state, and dismissed the sheet.
- Both Personal Team builds succeeded and their bundle signatures verified. The Mac bundle includes the incoming network sandbox entitlement. The iPhone bundle includes its provisioning profile and Bonjour service declaration.
- Xcode 26.6 passed 176 macOS tests and 152 iPhone Simulator tests on iOS 26.4. Offline fixtures cover catalog paging, cancellation and cleanup, interrupted artwork, malformed descriptors, unavailable items, excluded bundled copies, and retry.

## In-place inspection builds

- On December 9, 2026, the Maintainer approved the in-place upgrade on Mac and iPhone. Both installations received version 1.0 build 41 from commit `98a57fd`. The iPhone provisioning profile expires December 13, 2026 at 8:58 p.m. EST.
- The upgraded Mac app opened, and its bundled Music migration completion record is present. Both source state files are still present. The first version 2 migration selects the legacy file written more recently by the previously running app. The regression passed in the full suites of 177 macOS tests and 153 iPhone Simulator tests.
- Build 41 is installed in place on the iPhone. Its legacy saved-state bytes matched the pre-upgrade snapshot after installation. The physical iPhone transfer checks remain open.

## Done when

The Tech Lead verifies permissions, an interrupted pull, pairing through an in-place reinstall, and offline playback on a Personal Team iPhone. Final C2 acceptance uses a Music download and a lecture course from the Mac app once C3 supplies them. The storage and listening-state decisions remain in [handoff 0009](0009-transfer-experience.md).
