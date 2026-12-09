# 0002 Baseline screenshots

- **From → To:** Tech Lead → Design Owner
- **Goals:** U1
- **Status:** Answered (2026-12-08, baseline captured for design review)

## Context

This is the interface at `899dd76`, before the Phase 1 changes. The captures came from an iPhone 17 Pro Max Simulator on iOS 26.5 in light appearance and a Mac window on macOS 26.7.3 in dark appearance. Both builds used the same 12 synthetic tracks with artwork in an isolated app. The PNGs have a longest edge of 1,600 pixels.

| State | iPhone Simulator | Mac |
| --- | --- | --- |
| Library before playback | [iPhone](assets/0002/iphone-01-library.png) | [Mac](assets/0002/mac-01-library.png) |
| Library during playback | [iPhone](assets/0002/iphone-02-playing.png) | [Mac](assets/0002/mac-02-playing.png) |
| Active `AOT` playback scope | [iPhone](assets/0002/iphone-03-search-scope.png) | [Mac](assets/0002/mac-03-search-scope.png) |
| Empty search results | [iPhone](assets/0002/iphone-04-empty-search.png) | [Mac](assets/0002/mac-04-empty-search.png) |
| Sleep Timer sheet | [iPhone](assets/0002/iphone-05-sleep-timer.png) | [Mac](assets/0002/mac-05-sleep-timer.png) |

## Observations for U1

- At the captured sizes, starting playback reduced the fully visible library rows to about four on each platform. On iPhone, the keyboard and player bar together left one scoped row visible. They also obscured the empty-search message during playback, so the linked empty-search capture shows the idle library.
- In the active `AOT` scope, the iPhone search list stayed white and the player bar used the artwork’s colors. On Mac, the tint extended behind the results and the player bar.
- Both platforms expose Sleep Timer through the Repeat control’s context menu. It took a long press on iPhone and a right-click on Mac.

## Done when

The five states on each platform are available to the Design Owner for the U1 audit.
