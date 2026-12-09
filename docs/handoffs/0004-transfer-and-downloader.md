# 0004 Mac-to-iPhone transfer and downloader

- **From → To:** Tech Lead → Design Owner
- **Goals:** C2, C3
- **Status:** Answered (2026-12-08, transport chosen and downloader packaging proposed for a signed-build check)

## Context

The Mac downloads and both devices play local audio. The Maintainer signs with a free Personal Team. The Mac project already enables App Sandbox and Hardened Runtime. See [0003](0003-product-change.md) and [Project facts](../../AGENTS.md#project-facts).

## C2 decision

Use Bonjour for discovery and authenticated TLS over TCP with Network.framework. After one-time pairing, the iPhone automatically pulls new audio, artwork, and metadata when it opens and can reach the running Mac on the same local network. Downloaded items remain playable offline. The Mac can be asleep or unreachable, and some networks isolate devices. iOS may suspend the iPhone app, so the first version promises foreground sync.

Both apps declare the Bonjour service and request Local Network access. The Mac sandbox needs Incoming Connections. Pair by confirming a unique Mac identity out of band, then pin it and issue a revocable credential for the phone. Prototype generating the Mac identity at setup with local tooling and storing it in Keychain. The phone stages and validates each transfer before publishing it, and retries interrupted work without duplicating items. [Local network privacy](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) · [Local TLS identity](https://developer.apple.com/documentation/network/creating-an-identity-for-local-network-tls) · [Background execution](https://developer.apple.com/documentation/BackgroundTasks/choosing-background-strategies-for-your-app)

The sync design needs states for pairing, denied permission, an unavailable Mac, and an interrupted transfer. Positions, favorites, and large-course storage remain product decisions. Verify permission handling, an interrupted transfer, an in-place reinstall, and offline playback on a physical Personal Team iPhone.

## C3 proposal

Supply an optional, Mac-only signed tool bundle with pinned upstream `yt-dlp_macos`, a supported JavaScript runtime such as Deno, and `ffmpeg` and `ffprobe`. Start it as a separate process with fixed argument handling and an app-private work directory. Keep App Sandbox and Hardened Runtime enabled. The initial packaging check should prove whether the entire tool chain can run with outgoing network permission inherited from the Mac app. A separately sandboxed bundled XPC service could give the downloader its own network entitlement. [Apple helper signing and sandboxing](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app) · [Downloader dependencies](https://github.com/yt-dlp/yt-dlp#dependencies)

Refresh tooling explicitly by verifying upstream releases, rebuilding and re-signing the Mac app, and reinstalling with the same bundle identifier. Leave the signed app bundle intact at runtime. The app launches and plays its existing library even when tools are absent or fail. Cancellation and failure clean up the job directory, and the library sees only finished items. The design should distinguish missing or outdated tools, source problems, network failures, and storage failures. Automated tests use local fixtures. Check the complete subprocess chain and cancellation in a signed Mac build before relying on it, and use an authorized source for any later live check. [Apple code bundle guidance](https://developer.apple.com/documentation/xcode/embedding-nonstandard-code-structures-in-a-bundle) · [YouTube Terms of Service](https://www.youtube.com/static?template=terms)

## Done when

Use these constraints in the C2 and C3 UX specs. Device transfer and signed-helper checks remain acceptance work for C2 and C3.
