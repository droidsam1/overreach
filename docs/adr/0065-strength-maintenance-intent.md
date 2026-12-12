# 0065 — Explicit strength-maintenance intent

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

Growth-oriented volume assessments can make a deliberately smaller strength dose look like failed hypertrophy
training. Athletes with a running priority or a busy period may prefer to keep familiar strength work while
reducing its time or fatigue cost. Existing training focus, specialization exceptions and temporary routine
variants do not express a multi-week, athlete-chosen maintenance goal. Evidence supports the principle that
reduced training can retain some strength and muscle outcomes, but it does not establish a universal minimum
dose or guarantee retention. See `strength-maintenance-intent` in the evidence register.

The feature must distinguish intentional volume reduction from missing exercise mappings or incomplete history.
It also must not conflate planned maintenance with a recovery deload, illness, or return after a break.

## Decision

### Intent and stored data

Add an optional `strengthMaintenance` value to `AthleteProfile`, decoded as absent for older stored profiles and
backups (ADR-0018). The value contains:

- user-selected start, end and review dates; all are user choices, with start ≤ review ≤ end;
- a user-selected priority (running, busy schedule, or strength retention), which describes
  the athlete's current trade-off and does not change recommendation rules by itself;
- selected exercise IDs, with muscle groups derived from mapped exercises for balance assessments;
- a working-set dose for each selected routine/exercise occurrence, between one set and its reviewed planned
  count. Excluding an exercise removes it from the maintenance scope; it remains in the normal routine at its
  regular planned count. No dose changes load, effort, assistance or frequency.

The intent is active only inside its inclusive date range and declared exercise scope. It expires on its end date
unless the athlete edits it. Review date is a user-selected review point shown as due context, not a notification,
automatic extension or diagnosis. Invalid date ordering, duplicate routine/exercise rows, an empty dose list, or
a dose outside one-to-original planned sets makes the intent invalid. Planned exercise substitutions continue
to use existing routine-variant rules (ADR-0064); this intent does not mutate the base routine.

This is not a deload: it is not triggered by fatigue and does not impose a recovery week. It is not an illness or
symptom accommodation, return-from-break ramp, or automatic reduction. Those existing flows and their caps take
precedence. User intent cannot authorize a session when readiness or symptom rules advise against it.

### Rule and composition boundaries

- **Domain:** `StrengthMaintenanceIntent` is an optional `AthleteProfile` field with tolerant decoding under
  ADR-0018. Backup format 5 carries the optional overlay; older profiles and backups decode with no intent.
  The intent and dose round-trip through the current backup codec.
- **Analytics:** pure `StrengthMaintenance.preview` resolves planned set counts from routine prescriptions and
  progression settings for selected exercises, then returns `Preview(doses, reasons)` with an editable half-set
  example (round up, at least one, capped at the original planned count). The `.roundedUpHalf` reason carries
  the heuristic `EvidenceReference`. It returns dose rows by routine and exercise, not a weekly projection or
  an adequacy claim. Weekly projection is composed by TrainingServices. No logged history is required when
  planned counts resolve; show the values
  as planned work, not observed work or proven maintenance. If the planned count cannot be resolved from a
  routine prescription or explicit progression setting, do not infer one from missing data or show a calculated
  half dose. Keep familiar, tolerable loads and effort; never increase load, RPE or proximity to failure to
  replace sets. Frequency stays unchanged.
- **TrainingServices:** `MaintenancePlanning.snapshot()` reads profile, routines, exercises and progression
  settings once. Its immutable `Snapshot` resolves doses, mapped muscle coverage and a selected-exercise weekly
  projection. When dated strength assignments exist, project the actual first seven days, including the dose
  ending on the intent end date; otherwise use the declared active block's full-week rotation average. If neither
  source establishes a schedule, the projection is unavailable rather than assuming a frequency. On confirm,
  read a fresh snapshot and require it to equal the preview snapshot and the saved intent to remain unchanged;
  otherwise reject as stale and ask for reload.
  This service does not compose readiness or symptom results. Existing recovery and symptom decisions remain
  authoritative in their current paths.
- **Assessment:** plan and historical `MuscleBalance` findings apply the stored overlay only to selected
  exercises and their mapped muscle groups. Applicable low-volume and lagging-muscle findings narrow only when
  all contributing exercises are in scope; `FocusBalance` also narrows its legacy low-volume finding for a
  nonzero scoped dose with known history. Other focus findings are unchanged. Unknown or unmapped work prevents
  unsupported balance conclusions; it is not treated as intentional. High-volume, balance, symptom, readiness
  and other unrelated findings remain.
  In a workout, the intent caps working set count after other prescription resolution, never raises effort or
  load, and does not rewrite routines or completed sessions. Its logger reason explains that the athlete's
  chosen maintenance dose caps working sets while familiar loading and recovery limits remain in effect; it
  does not describe the cap as a consequence of the after-run adjustment.
- **Presentation:** the separate Plan editor shows before/after sets for selected routine/exercise rows and the
  selected-exercises-per-week projection when schedule data permits, labelled either "First seven days of dated
  sessions" or "Full-week rotation average" as applicable. The user can set counts from one through
  the planned count or exclude a row from maintenance (leaving its routine unchanged). Confirm persists the
  optional intent in the profile. Undo is available in that editor session and restores the previous intent;
  no routine or week-adjustment write is involved. Stale snapshot or intent changes require reloading preview.
  Today's Why context identifies active dates and priority and says the reduced set dose does not override
  readiness or symptom limits; a due review date is context, not a notification. Views do not call Analytics
  directly (ADR-0014).

### Evaluation and boundaries

Within an active intent's declared scope, an intentionally lower planned set count is not by itself evidence of
failed hypertrophy progression or a stalled growth block. Keep balance findings for mapped muscles, symptom and
readiness findings, exercise execution, and findings outside scope. Do not equate missing history, unknown
exercise-to-muscle mapping, or incomplete plan data with an intentional reduction; label those as unknown and
avoid unsupported conclusions. Any growth-oriented assessment suppressed or narrowed must say that the intent
explains the planned dose, not that it proves the dose maintains size or strength.

Compare observed performance descriptively when comparable history exists. e1RM may describe strength
performance only; it is not a measure of muscle size and a change cannot prove retention or loss of size. Do not
derive an age-only formula, claim hybrid athletes retain a specific amount, or state that losses begin after a
fixed number of days. Re-entry to growth is an explicit athlete choice; ending intent simply restores normal
growth-oriented assessments and does not automatically ramp sets or rewrite prior sessions.

### Examples

- **Running-priority athlete:** selects a date-bounded running priority and mapped lower-body exercises. The
  preview may offer the editable half-set heuristic, preserves familiar loads and chosen frequency, and shows
  total strength sets alongside the running plan. Any readiness or symptom cap still wins.
- **Busy week:** chooses a short end date and busy-schedule priority, sets one exercise to a custom count, and
  excludes another from maintenance. The excluded exercise stays in its base routine at its normal count;
  normal assessment returns after expiry.
- **Older athlete:** may choose more work or keep the current dose. Age alone does not choose a larger dose or
  activate a formula; evidence suggests age and outcome matter, but the app cannot determine an individual's
  required maintenance dose.
- **Unknown history:** logged sessions are not required to preview a resolved planned prescription. Label
  before/after values and weekly projections as planned, never observed results. If the planned count itself
  cannot be resolved from a routine prescription or explicit progression setting, show the missing input and
  do not generate a “half dose”. A manually entered count remains an explicit plan choice, not a guarantee.

### AI Exchange

No AI Exchange or import wire change is part of this decision. The existing contract remains compatible, and the
app must not claim that imported AI plans understand, preserve or set maintenance intent. If a later change adds
this capability to shared messages, update the versioned schema, template and importer together under ADR-0017.

## Consequences

Athletes can deliberately choose a lower strength dose without changing their base routine or being told that
the lower volume is failed growth training. Reasons and evidence remain visible, and the same intent semantics
can be shared by Plan and Today through TrainingServices.

The half-set example is a product heuristic rather than a minimum effective dose. A preview describes planned
work, not its biological effect. Individual retention, particularly muscle size in older or hybrid athletes,
cannot be inferred from the available app data. Tests should cover persistence/backup round-trip, dose preview,
profile-only confirmation and editor-session undo, stale-snapshot rejection, unknown planned counts and
intent-aware findings.
