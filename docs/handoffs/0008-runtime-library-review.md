# 0008 Runtime library review

- **From → To:** Tech Lead → Design Owner
- **Goals:** C1, U1
- **Status:** Open (2026-12-09, both platforms ready for design review)

## Context

Music and Lectures now share the local catalog. Music keeps show aliases, search scope, favorites, history, shuffle, and repeat. Lectures are grouped by course and stay in catalog order when searched. Each row shows whether it is unplayed, in progress, or finished. Selecting a row resumes that lecture within its course.

## Review captures

| Platform | Music | Lectures | Lecture playback |
| --- | --- | --- | --- |
| Mac | [Library](assets/0008/mac-music.png) | [Courses and status](assets/0008/mac-lectures.png) | [Search and player](assets/0008/mac-lecture-playing.png) |
| iPhone 17 Pro | [Library](assets/0008/iphone-music.png) | [Courses and status](assets/0008/iphone-lectures.png) | [Search and player](assets/0008/iphone-lecture-playing.png) |

## Verification

- Xcode 26.6 passed the full suites with 153 macOS tests and 136 iPhone Simulator tests on iOS 26.4. Verification used synthetic libraries and isolated app identifiers.
- A silent WAV installed into an open macOS library appeared immediately and advanced through the real playback engine. Removing it refreshed the catalog without rebuilding.
- The migration fixtures cover copied Music and artwork, retained favorites and history, interrupted copies and retries, and the existing saved-state formats. A first upgrade of the Maintainer's installations remains a separate checkpoint.
- On iPhone 17 Pro with iOS 26.5, an `AOT` result was playable with the search keyboard and player visible. Clearing the query kept the playback scope and the scope chip cleared it. Lecture checks covered search recovery, course order, play and Next from filtered results, and the transition to Finished at the end.
- On Mac, the foreground fixture verified collection switching, ordered courses and listening statuses, search recovery, lecture playback and Next from filtered results, pause, scrubbing, and the transition to Finished. The Next Track shortcut stayed within the `AOT` scope after selecting a list row and with the search field focused. Clearing the query kept the scope, and clicking the scope chip cleared it.

## Done when

The Design Owner has reviewed the Music and Lectures presentation and recorded any design changes for U1.
