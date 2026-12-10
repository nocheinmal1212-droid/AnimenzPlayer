# 0016 Mac download flow decisions

- **From → To:** Design Owner → Tech Lead
- **Goals:** C3
- **Status:** Open
- **Answers:** [0015](0015-mac-download-flow.md)

## Toolchain

- **JavaScript runtime: Deno, confirmed.** Upstream recommends Deno most strongly and enables only Deno by default. The approved downloader bundle is: the pinned upstream downloader, Deno, and the tools the downloader needs to produce audio AVFoundation plays natively on both platforms.
- **Prefer YouTube's AAC/M4A audio stream** so no transcoding is needed. Include `ffmpeg`/`ffprobe` only if verification shows the chain needs them, for example to finalize M4A files, and log the outcome in *Project facts*.
- If Deno cannot run inside the inherited sandbox, fall back to QuickJS. Log the reason in the roadmap change log and tell the Design Owner.
- The sheet's footer shows the bundled tool versions in small secondary text, so a failure can be traced to an outdated build.

## Entry point (Mac only)

- **File ▸ Add from YouTube…** (⌘O), plus an **Add** (`plus`) toolbar button next to the collection switcher.
- Dropping a YouTube link onto the window opens the same sheet with the link filled in.
- The app never reads the clipboard by itself. The link field has focus when the sheet opens, so ⌘V works immediately.
- The iPhone has no entry point and no mention of downloading.

## The sheet

Title: **Add from YouTube**.

1. **Link and destination.**
   - A link field (placeholder `YouTube video or playlist link`) and an **Add to** segmented control, **Music | Lectures**. It starts on whichever collection the window is currently showing.
   - **Look Up** is the default button.
   - A link that is not YouTube shows inline: `That doesn't look like a YouTube video or playlist link.`
2. **Preview** after lookup:
   - **Single video:** thumbnail, title, channel, duration.
   - **Video link that also names a playlist:** a two-option choice: **Just this video** (selected by default, because it is what the link points at) and **Whole playlist: 24 videos, 18 h 40 min**.
   - **Playlist:** playlist title, count, total duration, and the entry list in playlist order. Each entry has a checkbox and starts checked. Unavailable entries appear greyed out with no checkbox and a short reason (`Private`, `Removed`, `Unavailable`).
   - **Lectures only, a Course field:**
     - For a playlist, it defaults to the playlist title.
     - For a single video, it defaults to the channel name, such as `MIT OpenCourseWare`.
     - It is an editable combo box listing existing courses, so the Maintainer can add to an existing course or name a new one.
3. **Download** button, with the count in its label (`Download 12 Lectures`, `Download Track`). The sheet closes and the job continues in the background.

## Grouping

- **Lectures:** a playlist becomes one course in playlist order. A single video joins the course chosen in the sheet.
- **Music:** there are no playlist groups. Imported tracks join the Music collection and get their show from the title, exactly as bundled tracks do today. Record each item's source playlist so a later playlists feature (an N1 candidate) can use it, but show nothing about it now.
- **Lecture titles:** hide a trailing ` | …` or ` - …` segment in rows and the player only when it repeats the course name or channel name. For example, `Lecture 1: Algorithms and Computation | MIT 6.006 …` shows as `Lecture 1: Algorithms and Computation`. Keep the full title in metadata and search.
- **Artwork:** each item uses its video thumbnail. A course uses its playlist thumbnail, or its first lecture's thumbnail when no playlist thumbnail is available.

## Identity and duplicates

An item's identity is its YouTube video ID **within a collection**.

| Situation | Behavior |
| --- | --- |
| Video already in the same collection | Not downloaded again. In the preview it shows `In library` and has no checkbox. |
| Video already in Lectures, imported into a different course | It stays in its current course and shows `Already in <course>`. No moving or copying in C3. |
| Video already in the other collection | Allowed. The two items are independent, with separate progress and favorites. Reusing the file is your call. |
| Same playlist imported again into the same collection | Treated as an **update**. Only new entries are offered (checked). Existing ones show `In library`. The course follows the playlist's current order. Items that were removed upstream stay in the library, after the playlist's items, in their previous order. |
| An entry that was unavailable becomes available | Offered as new on the next update. |
| Same playlist into the other collection | Allowed as a separate import. |

Nothing in the library is ever deleted because of a change upstream.

## Progress and failure

- Downloads run **one at a time**, in playlist order, so a course fills in order.
- Each item appears in the library only when it is complete.
- A **Downloads** toolbar button appears only while jobs are active or have failed. It opens a popover with one row per item: title, progress, and Cancel. There is also a **Cancel All** for the job.
- Failed rows stay until they are retried or cleared.
- Quitting while downloads are running asks: `Downloads in progress. Quit anyway? Unfinished downloads will be discarded.` Jobs do not resume after relaunch.

Failure copy (inline in the sheet for lookup, and in the popover row for downloads):

| Cause | Message |
| --- | --- |
| Tools missing | `Downloading isn't set up in this build. Rebuild the app with the download tools included. Your library still plays normally.` In this case the sheet shows only this message and Close. |
| Tools likely outdated | `YouTube may have changed. The download tools in this build may be out of date. Update them and rebuild the app.` |
| Source problem | `This video can't be downloaded. It's private, removed, or restricted.` Name the specific reason when it is known. |
| Network | `Couldn't reach YouTube. Check your connection and try again.` |
| Storage | `There isn't enough space on this Mac. Free up space and try again.` |

## Saved data

Source identity (video ID, playlist ID, playlist position, channel) changes the library format. The *Irreversible change* checkpoint applies: compatibility tests and the Maintainer's approval come before it merges.

## Review evidence

Provide 4 Mac captures: the sheet after looking up a playlist, the video-in-playlist choice, the Downloads popover with one active and one failed row, and the tools-missing state.

## Done when

The flow ships as described, the toolchain and its update routine are recorded in *Project facts*, and the captures are in a reply handoff.
