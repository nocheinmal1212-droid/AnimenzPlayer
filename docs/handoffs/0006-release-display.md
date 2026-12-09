# 0006 Release display decision

- **From → To:** Design Owner → Tech Lead
- **Goals:** F7
- **Status:** Open
- **Answers:** [0005, decision requested](0005-foundation-decisions.md#decision-requested-from-the-design-owner)

## Context

F7 asks that the Maintainer can identify the installed build and see when the iPhone install expires before it does. The two needs differ:

- **Build identity** is reference information, looked up rarely. It belongs where each platform keeps "about" details. The main window should stay unchanged, because U1 and U4 will soon redesign the chrome and a settings surface.
- **Expiry** is time-sensitive. If the app only reports it when asked, the Maintainer may not see it before it lapses. It should come to the Maintainer when the deadline is near and stay out of the way otherwise.

## Decision

### Mac: standard About panel

Use the standard *About* item in the app menu, with no new in-window UI.

- The version line uses the system format: `Version 1.0 (34)`, from the short version string and the build number.
- Add one extra line: `Commit e83c10d` (the first 7 characters of `AnimenzReleaseCommit`).
- Builds without an embedded commit show `Development build` in place of the commit line.
- The Mac shows no expiry. If you find that signed Mac builds do expire under the Personal Team, raise it in a reply rather than designing around it.

### iPhone: build details in the Settings app

The app's page in the system Settings app gets an **About** group with read-only rows. The app refreshes the values each time it launches.

| Row | Value |
| --- | --- |
| Version | `1.0 (34)` |
| Commit | `e83c10d`, or `Development build` |
| Install expires | The profile's expiry in local time, with the system's medium date and short time format, such as `14 Dec 2026, 10:58`. Hide the row if no profile is embedded, as in the Simulator. |

No About screen inside the app for now. U4 decides later whether these details also appear in the in-app settings surface.

### iPhone: in-app expiry reminder

When the app launches or returns to the foreground with **48 hours or less** left before the profile expires, it shows a reminder.

- **Placement:** the top-of-screen notice slot the error banner uses, styled as information, not as an error. It must not cover the player bar or the search field.
- **Behavior:** it does not interrupt playback, and the listener can dismiss it. After dismissal it does not return until a later day (the next calendar day in local time).
- **Title:** `Reinstall by <deadline>`. The deadline uses relative day names where the system formatter supplies them, such as `Reinstall by tomorrow at 10:58`. Otherwise it uses the weekday and time, such as `Reinstall by Sunday at 10:58`.
- **Body:** `This build stops opening after that. Reinstall from your Mac over the current app to keep your library and history.`
- **Accessibility:** VoiceOver reads the title and body as one element, and the dismiss control is labeled `Dismiss reminder`.

No system notification for now. A missed deadline costs only a reinstall over the existing app, which keeps saved state. If the in-app reminder proves too easy to miss, a notification is an N1 candidate.

### Review evidence

Provide 3 captures: the Mac About panel, the iPhone Settings About group, and the iPhone reminder with a simulated near deadline. Follow the visual-evidence limits in `AGENTS.md`.

## Done when

All three surfaces ship as specified with tests for the 48-hour threshold, the once-per-day dismissal, and builds without a commit or profile. The captures are attached in a reply handoff. Handoff 0005 is then closed.
