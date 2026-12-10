# 0017 Lecture skip decisions

- **From → To:** Design Owner → Tech Lead
- **Goals:** C4
- **Status:** Open
- **Answers:** [0014](0014-lecture-skip-controls.md)

## Principle

While listening to a lecture, the frequent action is moving a little within it. Moving to another lecture is rare, and if it happens by accident it costs a lot of re-orientation. So time skips get the prominent controls and the hardware buttons. Previous and next lecture stay reachable but secondary. Music is unchanged.

## Lecture player (iPhone and Mac)

This layout is interim until U2 redesigns the player. It sets the hierarchy U2 must keep.

- **Primary row**, centered, at the size of today's transport buttons: **Skip Back**, **Play/Pause**, **Skip Forward**. The skip buttons use the numbered symbols for the current intervals (`gobackward.15`, `goforward.30`, and so on).
- **Secondary row** below, at secondary size and color:
  - leading edge: **Speed**, the existing `1.4×` menu
  - center: **Previous Lecture** (`backward.end.fill`) and **Next Lecture** (`forward.end.fill`), side by side
  - trailing edge: **Sleep Timer**
- **Music** keeps its current row: Shuffle, Previous, Play/Pause, Next, Repeat. Music never shows time skips.
- **VoiceOver labels:** `Skip back 15 seconds`, `Skip forward 30 seconds`, `Previous lecture`, `Next lecture`, `Playback speed, 1.4 times`. Labels track the current intervals and speed.

## Behavior

- Skipping back past the start stops at 0:00.
- Skipping forward within the last interval ends the lecture with the normal end behavior: it is marked Finished and playback continues to the next lecture.
- Skipping while paused moves the position and stays paused.

## Intervals

- **Choices:** 5, 10, 15, 30, 45, 60 seconds. Every value has a numbered system symbol.
- **Defaults:** back 15 s and forward 15 s, set independently.
- **iPhone:** a **Lectures** group on the app's page in the Settings app, above **About**, with **Skip Back** and **Skip Forward** pickers.
- **Mac:** the app's **Settings** window (⌘,), with a **Lectures** section containing two pop-up menus. This is the first Mac settings surface; U4 will grow it.
- Changes take effect immediately, without relaunching: button symbols, labels, menu titles, and the intervals shown on system surfaces.

## System surfaces and accessories

- **While a lecture is current:**
  - Lock screen, Control Center, and the Mac's Now Playing show skip back and forward, not previous and next track.
  - Accessories that send only track commands (headphone presses, car controls, Mac keyboard media keys) skip back and forward by the configured intervals.
  - Explicit skip events keep using the interval they carry.
- **While music is current:** everything stays as it is today.
- Previous and next lecture stay available in the app and in the Mac menu, but never from accessories.

## Mac menu and keyboard

In the Playback menu, item titles show the current meaning and interval.

| Current item | ⌥⌘← | ⌥⌘→ | ⇧⌥⌘← | ⇧⌥⌘→ |
| --- | --- | --- | --- | --- |
| Lecture | Skip Back 15 Seconds | Skip Forward 15 Seconds | Previous Lecture | Next Lecture |
| Music | Previous Track | Next Track | (disabled) | (disabled) |

Keep the registration stable, as the existing comment in `AnimenzPlayerApp.swift` requires. Confirm that none of these shortcuts are swallowed by the list or the search field.

## Review evidence

Provide 4 captures: the iPhone and Mac lecture player, the iPhone Settings app Lectures group, and the Mac Settings window. Note in the reply which system-surface and accessory paths were verified on hardware and which remain open.

## Done when

The controls, settings, and command mapping ship as described, with tests for interval choices, boundary skips, and the lecture/music command mapping. The captures are in a reply handoff.
