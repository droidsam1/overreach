# 0072 — Link recommendation exposures to saved workouts

- **Status:** Proposed
- **Date:** 2026-12-19

## Context

The next-set pilot (#520) can summarize automatic changes at the end of a workout. A backup
contains the work performed but cannot tell us which suggestion the athlete saw. Inferring intent
from a load change would mix manual edits with accepted advice. Issue #843 asks for a local
interface that can answer those questions for manual and automatic adjustments separately.

## Decision

Propose an optional `recommendationOutcomes` array on the workout draft and saved strength session.
The first producer (#844) is limited to next-set adjustments. The owner chooses default-on or opt-in
recording in #836 before the producer ships. Enabling automatic adjustments for one workout is a
separate choice. Recording must never change a recommendation or enable automatic changes.

### Version 1 record

| Field | Contract |
| --- | --- |
| `version`, `kind` | Integer 1 and stable string `nextSetAdjustment`. |
| `id`, `sessionID`, `displayedAt` | UUID per exposure, owning workout UUID and first visible presentation time in the backup date format. |
| `mode`, `direction` | Snapshot `manual` or `automatic` and `increase` or `reduction` at presentation. |
| `action` | Pending in a draft. On save use `applied`, `changed`, `dismissed` or `ignored`. |
| `targets` | One entry per affected working set. Keep its stable `setID`, proposed `weightKg`, `reps`, `targetRPE`, `wasApplied`, `wasOverridden`, `wasUndone` and `effortWasEntered`. |

Record a suggestion when its actionable row or automatic adjustment explanation first becomes
visible. Computing a candidate in the background is insufficient. Re-rendering, scrolling back or
resuming the draft reuses its ID. Persist the ID and the target set IDs before suspension. Carry
each draft set ID into its saved `WorkoutSet.id`, or remap the references atomically on save.
A new prescription gets a new ID. Only the last applied target still in force can claim a given
completed set. Mark superseded applications as overridden. Never join by array position or time.

Accepting a suggestion or applying an automatic change sets `wasApplied`. A manual replacement,
changed load, changed target or Undo sets `wasOverridden`. Undo also sets `wasUndone` and returns
the editable prescription to its previous value. Keep the exposure for the denominator. On save,
classify a partially overridden batch as changed, an intact application as applied, an explicit
rejection without application as dismissed and an unanswered suggestion as ignored. Preserve
per-target flags for mixed batches. Do not reuse a default effort as an explicit rating.

### Storage, retention and compatibility

Save outcomes with their owner in the same repository operation. Discarding a draft drops its
records. Deleting a session or clearing history removes the associated records. Removing a saved
set drops its references and prunes empty exposures. An unfinished draft set omitted at save may
leave an unmatched target. Count it as unmatched and never manufacture a completion.

Export the optional data only in the normal personal backup. Restore by session and exposure ID,
replace the session's collection on replacement, and never append duplicates on retry. Restoring
a backup can bring back its own history. Deleting local history cannot erase external copies.
Never place these records in the diagnostics journal, analytics logs, AI context or shared reports.

Under ADR-0018 the additive field leaves the backup format unchanged. Missing or null means
recording history is unknown. An empty array means no recorded exposure in the observed session.
Preserve unknown record versions and kinds as opaque payloads across export and restore and
exclude them from scoring with a count. Reject conflicting duplicate IDs and invalid references
across sessions before writing. A breaking storage change needs a backup migration. Test the frozen
v1 backup, draft resume, mixed batches, Undo, replacement, repeated restore and deletion.

### Replay interface for #845

Read the backup locally through `BackupCodec`. Group by mode and direction. Count distinct exposures
and each action over all exposures. Report overridden targets over all applied targets, including
Undo. Show unmatched targets separately. Read actual reps, effort and load from saved working sets
in the same session. Only count a completion when the applied target remained in force and the
saved load matches it. Follow the effort boundaries in `AdjustmentPilot`.

| Metric | Numerator | Denominator |
| --- | --- | --- |
| Missing rating | No explicit valid RPE in 0 through 10 | Completed adjusted sets |
| Within band | RPE above target minus one and at most target plus one | Explicitly rated completions |
| RPE 10 | RPE equals 10 | Explicitly rated completions |
| Missed reps | Actual reps below target | Adjusted completions with known reps |

For example, one automatic increase affecting three sets with one Undo and two completions gives
one changed exposure and 1/3 overridden targets. If one completion is unrated and the other has
RPE 8 at target 8, missing is 1/2, in band 1/1 and RPE 10 is 0/1. Show an empty denominator as
unavailable. Older backups without records yield no evidence.

## Consequences

Only share aggregate counts. Omit dates, IDs, loads, names and free text. Compare like routines
locally and record missing evidence. Small samples and self-selection limit inference about the
pilot. Other recommendation kinds require a separate decision after reviewing #520.
