# Repeatable iPhone visual baseline

Tracking: [#635](https://github.com/droidsam1/overreach/issues/635), following the
[palette audit](ui-consistency-audit.md) and [iPhone task review](iphone-ux.md#repeatable-beforeafter-check).

## Capture

Run the **Visual baseline** workflow on the branch under review. It runs the real app twice per device:
light and dark, English / `en_US`, iPhone 16 at Large text and iPhone SE (3rd generation) at Accessibility XXXL.
It uses Xcode 16.4 on macOS 15, with the matching iOS 18.5 simulator runtime. A missing simulator fails
explicitly; it never silently substitutes a larger phone.

Before this workflow is available on main, use **UI diagnostics**, with the branch selected:

```sh
gh workflow run ui-diagnostics.yml --ref <branch> \
  -f ui_test=OverreachUITests/VisualBaselineUITests/testStandardBaseline -f simulator='iPhone 16'
gh workflow run ui-diagnostics.yml --ref <branch> \
  -f ui_test=OverreachUITests/VisualBaselineUITests/testAccessibilityBaseline \
  -f simulator='iPhone SE (3rd generation)'
```

On a Mac, generate the project with XcodeGen, then run the same test through `scripts/test-ui.sh`.
Set `UI_SIMULATOR_NAME` for the compact pass. The helper matches the selected Xcode's simulator SDK version;
`UI_SIMULATOR_RUNTIME` can explicitly select another installed runtime. Start with a clean result destination.
The default behavioral UI suite skips this capture class; select it explicitly to generate the baseline.
For logger-only changes, select `testTrainStandardBaseline` or `testTrainAccessibilityBaseline` through
the same diagnostics workflow. These run the identical Train and completed-Today paths without the other flows.
`testAccessibilityDetailsBaseline` replays Recovery and Garmin at accessibility text size after framing changes.

Download the workflow artifacts. `captures/manifest.json` maps attachment labels to exported image files;
the `.xcresult` retains named screenshots and per-capture text metadata even when tests pass.
`ui-environment.txt` records the commit, Xcode build, simulator inventory and selected UDID/runtime.
Each screenshot's companion metadata records appearance, text size, locale, viewport, fixture arguments
and timestamp. The status bar is normalized to 9:41, full Wi-Fi and battery.
Keep artifacts with their run URL and SHA when comparing builds: GitHub artifacts expire.

## Fixtures and coverage

`-ui-testing` resets isolated defaults and uses in-memory repositories without network, credentials,
Health authorization or a persistent workout draft. `-ui-testing-baseline` adds a 50 kg × 8 bench session,
two 5 km Garmin runs and 90 days of HRV, resting HR and sleep. Values and day offsets are deterministic;
the calendar date remains the run date because production models query today. Compare equivalent relative
days, and account for date labels, weekday/week boundaries and the live rest countdown in image reviews.
This is a review baseline, not a pixel-difference threshold test.

`-ui-testing-plan` reuses the existing block/goal fixture. Separate tests opt into onboarding, release notes,
a synthetic AI import, a delayed source (60 seconds) and a failed source. These flags require `-ui-testing`.
The import opens the normal validation preview; it does not bypass the importer or send data to an AI.

| Flow | Capture labels (each appearance and text pass) |
| --- | --- |
| Today | `today-limited`, `today-recommendation`, `today-completed` |
| Train | `train-start`, `train-live`, `train-rest`, `train-finish` |
| History | `history-empty`, `history-list`, `history-detail`, `history-day` |
| Plan | `plan-root`, `plan-calendar`, `plan-edit` |
| Recovery | `recovery-empty`, `recovery-root`, `recovery-reading`, `recovery-source`, `recovery-chart`, `recovery-retry`, `recovery-loading` |
| Other | `settings`, `exercises`, `garmin-welcome`, `garmin-create-key`, `onboarding`, `whats-new`, `assistant`, `assistant-preview`, `assistant-import` |

The compact pass also saves `garmin-key-instructions` after scrolling to the first numbered instruction.

The History day capture selects today, which is empty until a workout is logged. The populated activity
detail is captured separately. Reading/source captures cover the first recovery metric, and the chart
capture covers the beginning of the Trends region. These are viewport captures, not full-page exports.

Missing states: all onboarding pages after the first; Garmin browser/key validation and connected/error
states; Assistant import confirmation/result; Today loading/source retry; Train save/draft failure;
History filtered-empty/retry; Plan empty/retry; Recovery per-metric missing data and 90-day selection.
No production data or live service is needed to reproduce the included states. Each flow starts afresh.
A missing state fails the run and records a labeled diagnostic, then the remaining flows continue.
Inspect the result bundle and do not treat absent labels as reviewed.

## Review record

Initial rendered findings are tracked in [#653](https://github.com/droidsam1/overreach/pull/653):
[secondary text contrast](https://github.com/droidsam1/overreach/issues/666),
[Today action below the first viewport](https://github.com/droidsam1/overreach/issues/670), and
[blank Recovery loading state](https://github.com/droidsam1/overreach/issues/671), and
[truncated Garmin accessibility actions](https://github.com/droidsam1/overreach/issues/672). Each issue links its
capture label, run, commit and display configuration. For subsequent passes, record
the run URL, SHA, screenshot label and observation beside each finding. Compare page/surface separation,
primary and secondary text, brand/action roles, caution/critical/done tones and activity colors in both
appearances. Check text wrapping, clipped labels, fixed buttons covering content, chart labels and 44 pt
targets in the compact accessibility pass. Link concrete regressions to
[#247](https://github.com/droidsam1/overreach/issues/247); a screenshot alone does not establish a contrast ratio.

VoiceOver order, unaided completion time, wrong turns, one-handed use and real-device observations remain
manual: record them in [#21](https://github.com/droidsam1/overreach/issues/21) using its task protocol.
Screenshots and XCTest navigation do not count as VoiceOver or human usability results.
Keep the targeted checks in [#384](https://github.com/droidsam1/overreach/issues/384) and
[#537](https://github.com/droidsam1/overreach/issues/537) separate.
