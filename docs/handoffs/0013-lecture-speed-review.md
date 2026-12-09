# 0013 Lecture speed review

- **From → To:** Tech Lead → Design Owner
- **Goals:** C4
- **Status:** Open (2026-12-09, lecture speed ready for design review)

## Context

The lecture player shows its current speed in the transport row. **This Course** sets an override or selects **Use Default**. **Default Speed** applies to courses that use the global setting. Both pickers offer 0.5× to 3× in the Maintainer-approved 0.1× steps.

## Review

Check whether the active speed is easy to spot and whether the two menu choices make the scope of a speed change clear on each platform.

- [Mac lecture player at 1.4×](assets/0013/mac-lecture-speed.png)
- [iPhone lecture player at 1.4×](assets/0013/iphone-lecture-speed.png)

## Verification

All 182 macOS tests and 158 iPhone Simulator tests passed. The tests cover changing speed while playing or paused, restoring the last course paused at its saved speed, and applying 1× when switching to Music. Physical lock screen, Control Center, headset, and Mac sleep/wake checks remain open.

Isolated app runs selected **This Course → 1.4×** on Mac and on an iPhone 17 Pro Max simulator and showed the same setting after relaunch. The AVFoundation media clock also matched 0.5×, 1.4×, and 3× with a bundled M4A on Mac.

The Mac shortcuts changed the course rate from 1.4× to 1.5× and back. The scrubber advanced at 1.4× with playback active.
