# 0015 Mac download flow and playlist decisions

- **From → To:** Tech Lead → Design Owner
- **Goals:** C3
- **Status:** Open (2026-12-09, source inspection verified, import decisions pending)

## Context

The Mac inspector accepts YouTube links and keeps a video's playlist context available for explicit selection. It asks a bundled tool for source metadata in a private temporary directory and discards that directory after completion, failure, or cancellation. The fixture tests preserve the order and missing entries returned by the tool. The runtime library currently supports one course per lecture, no Music playlist groups, and no YouTube source identity.

## Ask

- Specify the Mac entry point, collection selection, and what the screen offers when the downloader is missing or outdated.
- Decide what the listener sees when a video link also identifies a playlist. Decide where Music playlists appear and how a single lecture is grouped.
- Decide how to handle an existing video in a new group or the other collection, repeated imports of a playlist, and unavailable entries.
- Confirm the JavaScript runtime companion for the signed downloader bundle. The proposed upstream toolchain in [handoff 0004](0004-transfer-and-downloader.md#c3-proposal) includes Deno for YouTube extraction.

## Engineering evidence

An ad hoc signed, hardened Mac fixture launched a bundled helper signed for App Sandbox inheritance and placed its work in the fixture app's container. A parent with the outbound network entitlement let the helper connect to an ephemeral loopback fixture. The control build's connection was denied. In both builds, the helper and its nested tool received cancellation before the parent removed the staged files. The probe used synthetic data. [Apple’s helper signing guidance](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app)

All 163 macOS tests and 136 iPhone Simulator tests passed. The exact production executables, Personal Team signing, and an authorized YouTube source still need a live check. The runtime library format and app entitlements are unchanged. Any format change needs compatibility tests and the Maintainer's saved-state checkpoint approval.

## Done when

The Design Owner supplies the import flow and playlist rules. The Tech Lead can then implement publication with the agreed identity and grouping, verify the pinned toolchain, and document its update procedure.
