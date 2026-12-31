# 0073 — Keep recommendation outcomes with the workout

- **Status:** Accepted
- **Date:** 2026-12-24

## Context

The next-set pilot ([#836](https://github.com/droidsam1/overreach/issues/836),
[#520](https://github.com/droidsam1/overreach/issues/520)) needs to know which suggestions were shown and what
the athlete did, with denominators, after the app has closed. The post-workout tally is not saved, covers only
automatic adjustments, and no record says which version of the rule produced a suggestion
([#887](https://github.com/droidsam1/overreach/issues/887)).

The owner decided in #836: local recording is on by default with a Settings switch; automatic adjustment is a
separate preference, off by default, that each new workout inherits and can override for itself.

This ADR is the design. [#891](https://github.com/droidsam1/overreach/issues/891) supplies the rule identity,
[#844](https://github.com/droidsam1/overreach/issues/844) records and
[#845](https://github.com/droidsam1/overreach/issues/845) reports. The first recorded kind is the next-set
adjustment. Other kinds need their own issue.

## Decision

### Store the log inside the workout

`StrengthSession` gains an optional `recommendationLog`. There is no new store, SwiftData model or backup
section, so one save commits the workout and its log, a restore merges them by session ID and deleting a workout
deletes both. Records stay out of the diagnostics journal
([#724](https://github.com/droidsam1/overreach/issues/724)), reports, AI exchange and coaching tools.

```text
RecommendationLog
  version: Int                  record schema, 1
  automaticAtStart: Bool        the automatic preference the workout started with
  records: [RecommendationRecord]

RecommendationRecord            one exposure
  id: UUID                      exposure ID
  kind: String                  "nextSetAdjustment"
  shownAt: Date                 first display, or the automatic execution
  policy: PolicyRevision?       { family: String, revision: Int }; absent = unknown
  entryID: UUID                 ExerciseEntry.id
  sourceSetID: UUID             the completed set that produced it
  base: RecordedExerciseTarget.Set       the prescription it would change
  proposed: RecordedExerciseTarget.Set?  absent for advice without a new target
  sets: [{ setID: UUID, mode: String, wasApplied: Bool, action: String }]
                                the suggested set first, then matching sets
```

- No log means the workout was not recorded. An empty log means it was recorded and had no exposure. Never add
  a log to an older workout.
- `mode` is `automatic` when the app applied the change and `manual` otherwise. `automaticAtStart` groups whole
  workouts; the per-workout switch can change in between, so group outcomes by `mode`.
- `action` is `applied`, `changed`, `dismissed`, `ignored` or `withdrawn` (the app took the suggestion back, so
  the athlete had no response to give). `kind`, `mode` and `action` are strings, so an unrecognized value is
  reported as unknown instead of failing the whole backup.
- Saved sets hold the results (weight, reps, RPE, completion). The log copies none of them. `base` and
  `proposed` are what was shown, which the saved set cannot reconstruct after an edit.

### Capture and resolution

The log lives in the workout draft (ADR-0026) until the workout is saved.

- A manual exposure starts when its row first appears. `nextSetAdjustment(for:)` stays a pure query; the view
  reports the display to the model. An automatic one starts at execution, before any row is drawn.
- A record is withdrawn when its first set is. At most one record per (suggested set, source set) is not. While the proposal is identical,
  redrawing, resuming and acting reuse it and keep its ID and policy, even under a newer installed revision.
- A corrected input that changes an unresolved proposal under the same policy revision updates the record in
  place. Under a different revision, the old record's unresolved sets become `withdrawn` and a new one starts.
- An unresolved suggestion that disappears while its set is pending becomes `withdrawn`: the source set was
  corrected, unticked or removed, or the suggested set was removed. It reopens if the same proposal returns.
  Editing the suggested set is `changed`, and completing it or a later set leaves it to resolve as `ignored`.
- When the app rewrites pending targets (equipment or increment change), unresolved and applied-but-unedited
  sets become `withdrawn`. `dismissed` sets and sets the athlete edited keep the athlete's response.
- A rebuilt applied row never creates a record.
- Applying, including automatically, sets `wasApplied` and `applied`. Applying to matching sets adds them to
  the same record.
- **Keep target** and **Undo** set `dismissed` on that set. `wasApplied` stays true after Undo.
- At save time, resolve what is left. An `applied` set whose weight differs from `proposed`, or whose weight or
  reps the athlete edited before completing it, becomes `changed`. An unresolved set the athlete edited becomes
  `changed`; otherwise `ignored`. `withdrawn` and `dismissed` stay. Reps entered after completion are results,
  not changes.
- A set or exercise removed during the workout keeps its record.
- Discarding a workout, or saving it with no completed set, saves no log. Counts describe saved workouts only.

### Preferences

Both are optional `AthleteProfile` fields: recording (absent means on) and automatic adjustment (absent means
off). The profile also keeps the optional time recording was last turned on.

- A workout's log is kept only while recording is on and was not turned on after the workout started. Capture,
  draft resume and save all check this, so off drops an active or unresumed draft's log, and off then on never
  leaves a partly recorded workout. Saved logs remain.
- A restore keeps the device's profile as today, with one exception: if the device never chose a recording
  value, it takes the backup's, so a reinstall does not turn recording back on.
- A draft saved before this feature resumes without a log.
- The automatic override is already saved in the draft. It does not change the preference.

### Policy identity

`PolicyRevision` names the behavior that made a decision. The next-set family is
`strength.next-set-adjustment`, starting at revision 1. It is independent of the log version, app version,
backup format, evidence keys and exposure ID.

- `IntraSessionAdjustment` defines it once. `Proposal` carries it through `NextSetAdjustment` to the record.
  Manual and automatic modes share it. An applied row rebuilt from the draft has none.
- Whoever changes what the rule outputs bumps the revision in the same PR: thresholds, formulas, precedence,
  eligibility or a fix that changes a result. This covers `Analytics`, `NextSetAdjustment` and the inputs and
  triggers in `WorkoutModel` (`allowsIncrease`, the default increment, reduced days, automatic application).
  Refactors, wording, units, translations and evidence-only edits keep it.
- Known: `{"family": "strength.next-set-adjustment", "revision": 1}` and revision 2 (reps-only suggestions for
  unloaded, band and assisted sets; added bodyweight load adjusted, #1187). Unknown: a record with no `policy` key.
  Unknown stays unknown; never fill it from the installed build.

The addition holds no readiness inputs, health values, notes or journal data.

### Backup, restore, retention and deletion

- #844 raises `BackupDocument.currentFormatVersion` by one with a number-only migration step, so an older app
  refuses the file instead of dropping the logs when it writes its next backup. Every new field is optional
  (ADR-0018). The frozen v1 fixture stays unchanged and decodes with no logs.
- A later change to the log's shape raises both `version` and the backup format.
- A log lasts as long as its workout; there is no separate expiry. Export includes it.
- A restore replaces a session with the backup's copy. If that copy has no log, the device's log is kept
  (ADR-0018: a restore removes nothing).
- Removing an exercise in the History editor removes its records. Other edits keep them.
- Deleting a workout removes the log from the device and from backups written afterwards. Earlier exported or
  dated backup files keep it until they are deleted or pruned.

### Replay

`recommendation-replay` (#845) decodes a backup with `BackupCodec` and reads only `[StrengthSession]`. Group
counts by (`family`, `revision`, `mode`), with unknown policy and unknown values separate, and keep
increases and reductions apart (`proposed` compared with `base`). Label any pooled total. `withdrawn` sets are
left out of every row below and counted on their own.

| Count | Denominator |
| --- | --- |
| Recorded workouts, by `automaticAtStart` | saved workouts read |
| Exposures (records, grouped by their first set) | recorded workouts |
| Each `action`, from the first set only | exposures with a `proposed` target |
| Overrides (`changed` or `dismissed`), per set | sets with `wasApplied` |
| Followed: `wasApplied`, not `dismissed`, completed at the proposed weight | sets with `wasApplied` |
| Within effort band (above target − 1, at most target + 1) | followed sets with an RPE |
| RPE 10 | followed sets with an RPE |
| Missed reps | followed sets with reps |
| Missing rating | followed sets |

Advice without a `proposed` target is counted on its own. A log with a newer `version` is counted as unsupported.
Output holds counts only: no IDs, dates, loads, exercise names or notes.

## Test matrix

All data is synthetic, with a fixed clock.

| Case | Expected, including after export and restore into an empty store | Owner |
| --- | --- | --- |
| Each action, manual and automatic separately | one record, same fields and IDs | #844 |
| Redraw, resume, matching sets, Undo | no duplicate record | #844 |
| Revision 1 shown, resumed under 2, identical proposal acted on; then a new exposure | one record at 1 takes the action, new is 2 | #891, #844 |
| Corrected or unticked source, equipment change | `withdrawn`, outside denominators | #844, #845 |
| Applied to four matching sets, another exposure ignored | actions 1 applied, 1 ignored of 2 | #845 |
| Record without `policy` | stays without it | #844 |
| Recording off, turned off mid-workout or before resume, old draft | no log | #844 |
| Restore of a log-less copy; reinstall with recording off | local log kept; stays off | #844 |
| Frozen v1 and previous-format backups | load with no log; newer format refused | #844 |
| Workout deleted; exercise removed in History | records gone | #844 |
| Two manual revision 1, one manual 2, one automatic 2, one unknown | denominators 2, 1, 1, 1; total 5 | #845 |
| Missing rating, Undo, empty backup, backup without logs, newer log version | counted as above, no identifiers | #845 |

## Consequences

- Recording adds no store or cleanup job, but each exposure makes its session a little larger.
- Discarded workouts are invisible to the pilot, and a single athlete's counts do not show cause.
- Recording another kind of recommendation outside a workout would need a different container.
