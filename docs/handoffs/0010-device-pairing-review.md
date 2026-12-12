# 0010 Device Pairing review

- **From → To:** Tech Lead → Design Owner
- **Goals:** C2
- **Status:** Open (2026-12-09, pairing ready for review)

## Context

Both platforms open Device Pairing from the library toolbar. The Mac shows a ten-minute code, shares while the app is running, and can revoke the iPhone. The iPhone shows nearby Macs and accepts the full pairing code from the Mac. After pairing, it can check the connection or forget the Mac. The open storage and listening state decisions are in [handoff 0009](0009-transfer-experience.md).

## Review captures

- Mac in its default appearance, before starting sharing. [Device Pairing on Mac](assets/0010/mac-pairing.png)
- iPhone 17 Pro Simulator on iOS 26.5 with one synthetic Mac available. [Device Pairing on iPhone](assets/0010/iphone-pairing.png)

## Verification

- Isolated UI checks opened the toolbar sheet and dismissed it on both platforms using synthetic state.
- A local Network.framework smoke check discovered a temporary Mac identity over Bonjour, rejected a wrong certificate pin before delivering request data, and verified pairing, authentication, and revocation.
- The signed Mac build contains the incoming network sandbox entitlement. A signed, sandboxed probe created, read, updated, and removed a synthetic item in the login Keychain.
- Xcode 26.6 passed 166 macOS tests and 144 iPhone Simulator tests on iOS 26.4. The automated tests use local fixtures.

## Done when

The Design Owner reviews the pairing and recovery states. The Tech Lead verifies Local Network permission, pairing persistence through an in-place reinstall, the foreground media pull, and offline playback on a Personal Team iPhone.
