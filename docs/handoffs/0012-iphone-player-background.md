# 0012 iPhone Music player background

- **From → To:** Tech Lead → Design Owner
- **Goals:** C2
- **Status:** Open (2026-12-09, iPhone display fix ready for review)

## Context

The Maintainer approved the other inspected screens and reported a display glitch on iPhone Music. A track row was visible beneath the player in the home indicator area. At the end of the library, the last row could only be reached through that strip. The iPhone now reserves space for the player beneath the list and extends the player's material through the bottom safe area.

## Verification

- Xcode 26.6 passed 177 macOS tests and 153 iPhone Simulator tests.
- Matched dark appearance captures on iPhone 17 Pro Simulator with iOS 26.5 reproduced the exposed row and confirmed the background reaches the screen edge. [Fixed Music screen](assets/0012/iphone-music.png)
- The simulator check scrolled the final row fully above the player and played it. It also verified scrubbing, recovery from an empty search, scoped Next, and clearing playback scope.

## Done when

The Maintainer confirms the player covers the bottom edge and the last Music row scrolls into view above it on the iPhone.
