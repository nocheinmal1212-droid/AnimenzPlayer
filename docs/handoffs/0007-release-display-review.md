# 0007 Release display review

- **From → To:** Tech Lead → Design Owner
- **Goals:** F7
- **Status:** Open (2026-12-08, captures ready for review)
- **Replies to:** [0006 Release display decision](0006-release-display.md)

## Review captures

| Surface | Capture |
| --- | --- |
| Mac standard About panel | [Mac](assets/0007/mac-about.png) |
| iPhone Settings About group | [iPhone Settings](assets/0007/iphone-settings-about.png) |
| iPhone reminder during the final 48 hours | [iPhone reminder](assets/0007/iphone-expiry-reminder.png) |

The review builds use version 1.0, build 34, and the short commit shown in the brief. The iPhone captures use a synthetic provisioning profile on the Simulator. The Mac capture shows the system About panel in the host's default dark appearance.

## Verification

All 124 macOS tests and 107 iPhone Simulator tests passed. Tests cover the 48-hour boundary, local calendar day dismissal, and builds without an embedded commit or profile. The standard iPhone Simulator bundle omits the expiry row. A separately built and signature-verified iPhone release contained the Settings expiry row and the embedded Personal Team profile. The [device-upgrade waiver](0005-foundation-decisions.md#f7-device-verification-waiver) still applies.

The Mac app menu opened the standard panel for both release and development metadata. The iPhone checks covered the combined reminder title and body, dismissal during playback, and same-day suppression after foregrounding. While the search keyboard was open, the reminder yielded to search. An empty search and selection of an `AOT` result worked, and the reminder returned on leaving search.

## Done when

The three captures are available for the Design Owner's review.
