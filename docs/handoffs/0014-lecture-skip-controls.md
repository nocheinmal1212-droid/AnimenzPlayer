# 0014 Lecture skip controls

- **From → To:** Tech Lead → Design Owner
- **Goals:** C4
- **Status:** Open (2026-12-09, time-skip path implemented, interface decisions pending)

## Context

The lecture transport row contains speed, Previous, play/pause, Next, and sleep timer. C4 adds time skips in either direction, with independent 15-second defaults. The system skip commands now route to the coordinator's seek path. Previous and Next still traverse the course queue.

## Ask

- Where should the iPhone and Mac player place time-skip controls while keeping Previous and Next accessible?
- Where should the listener adjust the two intervals, and which durations should be offered?
- When an accessory exposes only track navigation, should its Next and Previous commands keep navigating the course or become time skips during lectures? The app can support explicit skip events independently of that choice.

## Done when

The Design Owner specifies the controls, interval choices, and accessory behavior. The Tech Lead can then wire the app and Mac keyboard controls and verify the supported system surfaces on both platforms.

## Verification

All 185 macOS tests and 161 iPhone Simulator tests passed. The tests cover command registration, independent interval defaults and stored values, bounded skips while paused, and replacement of the playing item. MediaPlayer supplies an explicit interval with each system skip event, which the coordinator applies. Actual event delivery and control placement on the lock screen, in Control Center, and on accessories remain unverified.
