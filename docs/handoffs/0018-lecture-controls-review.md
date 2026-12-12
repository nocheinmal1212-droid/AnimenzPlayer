# 0018 Lecture controls review

- **From → To:** Tech Lead → Design Owner
- **Goals:** C4
- **Status:** Open (2026-12-12, controls implemented, platform review pending)

## Context

The player follows the loaded item. Lecture time skips flank play/pause, and Music retains track navigation. iPhone groups course navigation, Sleep Timer, and Skip Intervals under More. Mac also offers the expanded controls and Playback menu shortcuts. The two device-local pickers offer 5, 10, 15, 30, 45 and 60 seconds, with 15 seconds as the default. The interval choices apply immediately to app controls and Now Playing.

Track-only remote events skip time during lectures. Explicit system skip events use the event's interval. In-app Previous Lecture and Next Lecture navigate the course independently of the current timestamp.

## Decision requested

When a forward skip reaches the end of a playing lecture, should playback stop on that lecture at the endpoint or continue to the next lecture? Both cannot hold at once. In a standalone Mac AVPlayer probe with four seconds of synthetic audio, seeking exactly to the duration while playing emitted the playback-end notification and left AVPlayer paused. In the app, that notification follows the natural course-advance path. A skip that clamps to the end while paused can keep the current lecture and remain paused.

## Done when

- The Design Owner specifies the playing endpoint behavior. Verify it with real playback and cover the chosen outcome with a regression test.
- Compare the Mac and iPhone controls with the [speed captures](0013-lecture-speed-review.md) and add updated screenshots of the player and interval choices.
- Use unequal intervals, try both ends of a lecture while playing and paused, navigate the course and switch back to Music. On Mac, check the shortcuts with the track list and search field focused and check the narrow layout.
- Check supported commands on the iPhone lock screen, in Control Center, and from a Mac keyboard and an accessory. Record which commands the system exposes and what each delivers.

On this Mac, Xcode requires license acceptance before a local app build or simulator run. The hosted Verify workflow can check style and both automated suites.
