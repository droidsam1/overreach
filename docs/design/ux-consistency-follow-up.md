# UX and UI consistency follow-up

Reviewed 2026-12-12 at `319621b`. This is a static walkthrough of the five tabs and secondary flows,
with contrast calculated from the sRGB asset values. The previous [UI consistency audit](ui-consistency-audit.md)
records the original migration. Its 14 child issues were closed at the time of this review.

## Palette and interface

The design system separates activity (violet strength, blue running, pink walking, teal rest), status
(green positive, amber caution, red critical, neutral) and brand (orange). Shared cards, navigation rows,
status indicators and summary headers carry those roles across the app. Forms remain appropriate for
editing, and dense lists for finding or recording items.

Garmin setup pairs white step numbers with the near-white tint in dark mode. The nominal contrast is
1.10:1 in dark appearance and 17.74:1 in light appearance. Today and Plan also have error copy drawn
in system red, and Recovery uses its own warning and retry layout. The issues below track the concrete
exceptions. The contrast calculation covers the Garmin pairing only.

## Screen walkthrough

| Screen or flow | User task and static finding | Follow-up |
| --- | --- | --- |
| Today, check-in, Why and options | The hero, reasons and next action have distinct roles. The week strip still confuses optional and required work. The run-effort save error uses bare red text. | [#545](https://github.com/droidsam1/overreach/issues/545), [#546](https://github.com/droidsam1/overreach/issues/546), [#634](https://github.com/droidsam1/overreach/issues/634) |
| Train, routines and editor | The next-session hero gives a clear start action. Routine editing uses form controls and labeled options. Verify an empty start and resuming a saved draft. | [#635](https://github.com/droidsam1/overreach/issues/635), [#21](https://github.com/droidsam1/overreach/issues/21) |
| Live workout, rest and finish | Saving and draft recovery have distinct states. Exercise options are labeled and set editing has adaptive layouts. Keyboard reach, one-handed logging and finish feedback need observation. | [#21](https://github.com/droidsam1/overreach/issues/21), [#520](https://github.com/droidsam1/overreach/issues/520) |
| History, search, calendar and session details | Activity colors and symbols support scanning. The month legend names the encodings and the narrow or accessibility layout offers an agenda. Verify filter recovery, source identification and session editing on the real path. | [#635](https://github.com/droidsam1/overreach/issues/635), [#21](https://github.com/droidsam1/overreach/issues/21) |
| Plan, calendar, goal and block | The root separates upcoming sessions from detail routes, but conditional planning prompts can compete with the next action. The same schedule can appear as Calendar and Hybrid calendar. A maintenance edit uses bare red error text. | [#632](https://github.com/droidsam1/overreach/issues/632), [#634](https://github.com/droidsam1/overreach/issues/634), [#384](https://github.com/droidsam1/overreach/issues/384) |
| Recovery, recent load, progress and charts | Summary rows lead to details. Readings expose source and coverage where relevant. Partial source failures use a separate warning and retry layout. Check whether chart summaries convey the trend with VoiceOver. | [#634](https://github.com/droidsam1/overreach/issues/634), [#537](https://github.com/droidsam1/overreach/issues/537) |
| Settings, backup and import, profile, weather and body mass | Native form grouping suits configuration. Verify that import and restore previews make the next step clear, and that the Settings entry remains discoverable from Today. | [#635](https://github.com/droidsam1/overreach/issues/635), [#21](https://github.com/droidsam1/overreach/issues/21) |
| Garmin setup and renewal | The setup is broken into numbered steps. The number foreground and fill have insufficient nominal contrast in dark mode. | [#631](https://github.com/droidsam1/overreach/issues/631) |
| Exercise library, art and editors | The library separates browsing from editing, and decorative art is hidden from VoiceOver. Verify search, the unmapped filter and add/edit with large text. | [#635](https://github.com/droidsam1/overreach/issues/635) |
| Onboarding, tour and What's New | A primary action advances setup, and secondary setup actions are available from the labeled options control. Verify long localized instructions, skip and resume. | [#635](https://github.com/droidsam1/overreach/issues/635) |
| Assistant, report preview and plan import | Import is below report configuration. Preview confirmation is required to reveal sharing actions, and changing options clears that confirmation. | [#633](https://github.com/droidsam1/overreach/issues/633), [#540](https://github.com/droidsam1/overreach/issues/540), [#541](https://github.com/droidsam1/overreach/issues/541) |

## Rendered verification

[#635](https://github.com/droidsam1/overreach/issues/635) tracks the simulator baseline for light and dark
appearance, text size, localization and loading, empty and error states. The [iPhone UX guide](iphone-ux.md)
specifies the task measures for [#21](https://github.com/droidsam1/overreach/issues/21). Screenshots,
VoiceOver traversal, touch targets, task timings and one-handed use remain pending.

