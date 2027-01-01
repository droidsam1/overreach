# Cycle tracking: implementation specification

Exact types, rules and test values for the tasks under [#1102](https://github.com/droidsam1/overreach/issues/1102).
Decisions: ADR-0078 (log, prediction, regularity) and ADR-0079 (insights and advice). Screens:
[cycle-tracking-ux.md](cycle-tracking-ux.md). Evidence: the "Menstrual cycle" section of
[evidence.md](../evidence.md); the keys below are its entries.

## Working a task

- One issue is one PR. Read its spec section here and only the CODING_STANDARDS.md sections for what you touch.
- Names below are the contract between tasks. Do not rename them.
- A value marked **heuristic** has no study behind it: keep it a named constant and say so in its doc comment.
- If a value or rule you need is missing, stop and ask in the issue. Do not invent thresholds or health advice.
- New behaviour goes in new files. All new text needs es and gl (`scripts/add-strings.py`).
- Rules are pure functions in `Analytics` with Swift Testing tests in `AnalyticsTests`.

## S1. Who can track, and age

`showsCycleTracking` is `sex != .male`. Only choosing male turns tracking off; "prefer not to say" (`.unspecified`)
and not set keep the option. The Today profile question stays limited to `sex == nil`.

Training profile gets a **birth year** field (`AthleteProfile.birthYear`, nothing sets it today), optional, shown
when the option is shown. Two ages (ADR-0078 §5): limits of **age 50** use `current year − birthYear`; every other
age rule uses `current year − birthYear − 1`, so nobody under 18 counts as 18. In 2026: born 2008 is under 18, born
2007 is not; born 1976 counts as 50, born 1977 does not. Unknown age follows each rule's "unknown" case.

## S2. Log types (`Domain/CycleLog.swift`)

```swift
public enum LoggedFlow: String, Codable, Sendable, CaseIterable {
    case noFlow, spotting, unspecified, light, medium, heavy     // never name a case `none`
}
public enum LongCycleAnswer: String, Codable, Sendable { case realCycle, missedLog }
public enum BleedingSign: String, Codable, Sendable, CaseIterable {
    case soakingHourly, faintOrDizzy, largeClots, doubleProtection, changingEvery2h, flooding, stopsActivities
}
public enum LHTestResult: String, Codable, Sendable { case positive, negative }

public struct CycleDayLog: Hashable, Codable, Sendable {
    public var day: CalendarDay
    public var flow: LoggedFlow?          // nil: not answered
    public var isPeriodStart: Bool
    public var symptoms: CycleSymptoms?   // each 0...3
    public var lhTest: LHTestResult?
    public var bleedingSigns: Set<BleedingSign>?
    public var note: String?
    public var longCycle: LongCycleAnswer?  // on the start day that closes a long cycle
    public var sessionOption: CycleSessionOption?  // chosen on Today, S9
}
public enum CycleSessionOption: String, Codable, Sendable { case keep, byEffort, fewerSets, easyRun, rest }

public protocol CycleLogRepository: Sendable {
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog]
    func save(_ log: CycleDayLog) async throws          // replaces the log of that day
    func deleteCycleLog(on day: CalendarDay) async throws
    func deleteAllCycleLogs() async throws
}
```

Merge, `CycleLogMerge.events(health: [MenstrualEvent], logs: [CycleDayLog]) -> [MenstrualEvent]`, sorted by day:

- `noFlow` or `spotting`: no event that day, even if Health has one. Spotting never starts a cycle.
- `unspecified`, `light`, `medium`, `heavy`: one manual event replaces Health's (same names in `MenstrualFlow`);
  `isCycleStart = isPeriodStart`.
- `flow == nil`: keep Health's event, setting its `isCycleStart` when `isPeriodStart`; with no Health event,
  `isPeriodStart` creates an `unspecified` manual event.

`LoggedCycleSource: CycleSource` wraps an optional Health `CycleSource` and the repository and returns the merge.
Nothing is written to Health.

A Health failure still returns the manual events, but `CycleSource.cycleReading` says whether they are the whole
picture (`CycleReading.isComplete`):

- Health **unavailable on this install** (no Health data, restricted, or a signature without the HealthKit
  entitlement): the source throws `CycleSourceUnavailable`. The log is the whole picture and is used normally.
- A **failed read** (any other error): `isComplete` is false. Nothing is concluded from absence: no phase, no next
  period or late state, no regularity, no fertile window, and no referral that depends on bleeding being missing or
  on where a cycle started. Referrals about something logged still show.

## S3. Storage and backup

`CycleLogRecord(dayKey: String, payload: Data)` in SwiftData, following `CheckInRecord`; `InMemoryStore` too.
`BackupDocument.cycleLogs: [CycleDayLog]?`, format version +1 with a migration step (ADR-0018). Restore saves the
logs in the file and never deletes others; a file without the field changes nothing. Automatic and device backups
include them.

The log screen offers "delete all cycle data" with a confirmation (`deleteAllCycleLogs`).

## S4. Modes and pauses

`CycleTrackingMode` adds `pregnancy` and `postpartum` (postpartum covers breastfeeding). Predictions, phases, fertile window and regularity
and patterns exist only in `naturalCycle`. `fuellingContext.pregnancyOrBreastfeeding == true` counts as paused,
whatever the mode (the S8 notes read it only in `naturalCycle`). The profile gets `cyclePausePending: Bool` and `cyclePausedUntil: CalendarDay?`. The flag is set
when that toggle is on, or when the stored mode is (or becomes) pregnancy, postpartum, hormonal contraception or
menopause. When the athlete next has natural cycle with the toggle off (even after passing through `off`), store
today in `cyclePausedUntil` and clear the flag. After hormonal contraception, a supplied stop day replaces today,
provided it is no later than today and no earlier than the previous pause boundary. Store it separately as
`contraceptionStopDay`. The episode under way on that day or starting within the next seven days cannot start a cycle.
Flow days with at most one intervening day belong to the same episode. These are heuristics; all bleeding remains
visible and available to referral checks. When the method is unknown this can exclude one real period. Choosing pregnancy or postpartum, or turning the toggle on, also
clears `noPeriodForAYear`. A toggle left on (it is only shown in natural cycle) does not clear an answer given later. Every consumer of cycle events (estimator, phase baselines,
prediction, regularity, LH and fertile window, referrals, patterns) first drops events before that day; the gap is
not a cycle.

The flag and date are set by one function, `AthleteProfile.applyCyclePause(today:)` (new file in `Domain`), that
every writer of the mode or the toggle calls inside its update, before and after its change, including
`BodyMassSettingsModel.updateContext`, which writes the toggle.

## S5. Cycles and next period (`cycle-prediction-interval`)

Cycle starts: `CyclePhaseEstimator.cycleStarts`. A complete length is the days between two starts.

- **Probably missed log:** length > median of the *other* lengths + 15, or ≥ 1.8 × that median (heuristic). Needs
  two or more lengths; "other" means the rest of the latest 6. Ask on the cycle screen "Did you miss logging a period?" and store the answer in `longCycle`.
  Unanswered or `missedLog`: leave that length out of the estimate and regularity, keeping it in the log. Only
  `missedLog` is also left out of the fertile-window check (S7): an unanswered long length still blocks the window.
  `realCycle`: use it everywhere.
- **Range:** n = up to 6 latest lengths, m their median (may be x.5). `s² = (3·σ0² + Σ(L−m)²) / (n+2)`, σ0 = 4
  at ages 26–41, else 5 (also unknown age). `half = t(n+2) · s · √(1 + 1/n)`, with t one-sided 0.90:
  n=1…6 → 1.638, 1.533, 1.476, 1.440, 1.415, 1.397. Days after the last start: `floor(m−half) ... ceil(m+half)`.
  Priors and width are heuristic.
- **No range:** no complete length, age ≥ 50, or mode not `naturalCycle`.
- **Late:** today is after the upper day. Show "Your period is later than the estimate", a button "Log period" and
  "If you could be pregnant, consider a test. Seek care now for severe abdominal pain, fainting or severe dizziness,
  or pain at the tip of the shoulder.", with no new date.

| Lengths (oldest first) | Age | Range (days) | Widened |
| --- | --- | --- | --- |
| 28 | 30 | 18–38 | 14–42 |
| 28, 30, 29 | 30 | 23–35 | 20–38 |
| 26, 35, 29, 31, 28, 33 | 22 | 23–37 | 20–40 |

**Scoring and widening.** No stored predictions: recompute walk-forward from the log, each cycle predicted from the
ones before it. Scored cycles are every complete length with at least one earlier length, missed logs excluded. A
hit is a real length inside the **unwidened** range. Replay in order, starting not widened: from 12 scored, turn
widening on when ≤ 6 of the last 12 hit and off when ≥ 8 do; in between keep the state. Widened means `half × 1.5`,
once, never compounded. ADR-0078 says the day-one range is kept; recomputing differs only if past days are edited.

## S6. Predictive model (`cycle-prediction-model`)

Elapsed-day update: take the S5 baseline as a discrete distribution over whole lengths (Student t, n+2 degrees of
freedom, location m, scale `s·√(1+1/n)`, mass of `[d−0.5, d+0.5]`, d = 10…90, renormalised). While no period has
started on cycle day k, set lengths < k to zero and renormalise. Shown range: the 10th to 90th percentile.
Once today passes the upper day computed on cycle day 1, or k ≥ 90, apply S5 "Late" and show no new date. S5
widening applies to this model too.
It goes on screen only after it passes the replay of ADR-0078's update, which
includes the owner running the Creighton corpus locally (downloading it needs the owner's permission). It did not
pass on 2027-01-01: [results and next steps](cycle-prediction-validation.md). The full grid model has no fixed priors
yet: its task must propose them with sources and is not for a small model.

## S7. Luteal boundary and fertile window

LH boundary (`cycle-retrospective-ovulation`), only in `naturalCycle` and not paused: B = first positive P of the
cycle + 2 days. In the estimator, days from B are `luteal` (`lateLuteal` within 5 days of the predicted start) and
earlier non-menstrual days `follicular`. Age and history do not block the boundary. Text, from P+3 only: "luteal
phase probably since about <B>". Next period from the test: P + 10…17 days (13.4 ± 1.2816·2.4) until 3 personal
luteal lengths (next start − P) exist; then S5 applied to them with σ0 = 2.4. No date before the first complete
cycle or from age 50.

Fertile window (`cycle-fertile-window`), only from a positive LH test (P = first positive of the cycle):

- While today ≤ P+2: "likely fertile" P…P+2. Later: "may have been fertile" P−5…P+2.
- None if: age unknown, < 18 or ≥ 50; no complete cycle; any of the last 6 lengths outside 21–42, counting every
  length except those answered `missedLog`; positives on more than 3 days of the cycle, or a positive after a
  negative that followed a positive; mode not `naturalCycle` or paused.
  In the last two LH cases (more than 3 days, positive after negative) move no boundary and show the PCOS and perimenopause note.
- Always with: estimate, not medical advice, not contraception; other days, before or after, may also be fertile; days
  outside are not safe. Never "safe days", never from dates or temperature.

Temperature (`cycle-retrospective-ovulation`, heuristic): rise on the first of 3 consecutive nights each above the
maximum of the previous 6 valid nights. Fever or illness days and missing nights give no signal. It only moves the
boundary, and only if a replay shows next-period absolute error is not worse with it. No rule yet turns a rise date
into a next-period date, so the replay task is blocked until one is chosen with a source.

## S8. Regularity and referrals (`cycle-regularity`)

Needs 3 usable lengths (latest 6). Regular when every length is 24–38, max−min ≤ 9 (ages 18–25, 42–45, unknown)
or ≤ 7 (26–41), and no bleeding lasted over 8 days. No label under 18, over 45, or outside `naturalCycle`.
Result: `regular`, `irregular(reasons)`, `notEnoughData`, `notApplicable`. History says "Irregular cycles" only for
variable lengths; other reasons read "Outside the usual range".

Referral wording names no condition. "Recent" is today or yesterday. Windows are **heuristic**.

**Seek care now**, while true, hides every training suggestion on Today:

- a recent log with `soakingHourly`;
- a recent `faintOrDizzy` with recent heavy bleeding: a `heavy` merged event (Health included), a `heavy` log or
  `soakingHourly`, on either recent day;
- in pregnancy (mode `pregnancy`, or `naturalCycle` with the pregnancy-or-breastfeeding toggle on; elsewhere the
  toggle is not shown, so one left on is ignored): recent
  bleeding (a merged event, Health included, a `spotting` log, or a log with `soakingHourly` or a heavy sign even
  with no flow answer), or a recent `faintOrDizzy` or `stopsActivities`. The toggle cannot tell pregnancy from
  breastfeeding, so it is treated as pregnancy (**heuristic**), and its note adds: "If you are breastfeeding and not
  pregnant, set your situation to Postpartum or breastfeeding."

With tracking off the app reads no cycle data, so none of these notes apply.

**Worth discussing with a doctor** (hides nothing), over the last 90 days unless said:

| Trigger | Predicate | Modes |
| --- | --- | --- |
| Long bleeding | more than 8 consecutive days with a merged event (spotting excluded) | natural |
| Between periods | `spotting` more than 8 days after a start; once the next start is known, not in the 3 days before it (**heuristic**) | natural |
| Between periods, hormonal | spotting in each of the last three 30-day blocks; or in the last 30 days and none in the 180 before, with logs older than 210 days | hormonal |
| After a year without a period | any flow or spotting at least 365 days after the previous recorded bleeding; also any flow or spotting when `noPeriodForAYear` is true, including what was recorded before `cyclePausedUntil` (only for this answer, never for the 365-day gap). In natural cycle not with the toggle on; in menopause the toggle does not block it | natural, menopause |
| Heavy signs | two different of `largeClots`, `doubleProtection`, `changingEvery2h`, `flooding` | every mode but off |
| Pain | `stopsActivities` | every mode but off |
| Short cycles | the two latest usable lengths under 24, age known and ≥ 18 | natural |
| `MenstrualRedFlags` | its reasons, with `coveredFrom` = later of `fuellingContext.cycleRecordsCompleteFrom` and `cyclePausedUntil` (skip if the first is not set) and its `previouslyIrregular` | natural |

Callers pass at least `CycleReferral.requiredHistoryDays` (455) days of bleeding and logs.

`noPeriodForAYear` changes only when the athlete answers again, or is cleared by choosing pregnancy or postpartum
or turning the toggle on (S4).
The training profile keeps asking in a natural cycle while the answer is yes, so she can answer no.

`menopause` also covers perimenopause, so choosing it asks "Was your last period more than 12 months ago?" and
stores `AthleteProfile.noPeriodForAYear: Bool?`.

Hormonal between-period bleeding counts `spotting` only: heavier unscheduled bleeding cannot be told apart from a
withdrawal bleed, so it is not flagged.

Never show "regular" or "normal" beside a referral.

## S9. Today's symptoms (`cycle-symptoms`)

The source is today's `CycleDayLog.symptoms`, in every mode except `off`. `TrainingRecordLoader` reads it (today
`readCycle` returns nil outside `naturalCycle`, so read it separately), `DailyAssessment` passes it on, and
`ReadinessRules.readiness` gets `cycleSymptoms: CycleSymptoms? = nil`.

- Cramps ≥ 2 adds `cycleCramps` and headache ≥ 2 adds `cycleHeadache` (new `ReadinessReason` cases; threshold
  **heuristic**): amber at least. Neither counts towards `redSignals` or is physiological. Either one counts as
  something to judge, so a day with no other data is amber, not `unknown`.
- Fatigue ≥ 2 (**heuristic**) adds `unusualFatigue`, unless low energy or that reason is already there. It counts
  as low energy does (ADR-0020), so with a physiological signal it can make the day red. Bloating changes nothing.
- Warning signs and illness keep precedence. The text names the symptom, never the phase.
- `cycleCramps` and `cycleHeadache` return true in `isPrivateCheckInContext`.
- A missed target on a day whose log meets the threshold does not count towards a stall. Derive it from the logs
  and pass the days to `StallDetection` through every caller: `SessionReview`, and `LiftStatus.assess`/`assessAll`
  in `DailyAssessment`, `PlanAnalysis`, `ContextPackBuilder`, `PerformanceProgress` and `WorkoutModel+Preparation`.
  Cramps, headache or fatigue ≥ 2 meets the threshold. Fatigue's `unusualFatigue` counts as that reason does today.

Options on Today, shown when pain or fatigue changed the advice, stored in today's `CycleDayLog.sessionOption`,
all **heuristic** and chosen by the athlete. Strength day: keep, by effort, fewer sets, rest. Run day: keep, easy
run, rest.

| Option | Effect |
| --- | --- |
| `keep` | Nothing changes |
| `byEffort` | Same exercises and sets; the session shows "by effort, at most RPE 7" instead of target loads |
| `fewerSets` | One planned working set less per exercise at session start, never below 1 |
| `easyRun` | The run is shown as easy, conversational pace, no longer than planned |
| `rest` | Today shows rest; the plan itself is not rewritten |

The flow question is a `TodayPrompt.periodFlow` with answers none, spotting, light, medium, heavy. It shows when
today has no flow answer and either yesterday had bleeding (merged events, any mode but off) or today is inside the
predicted range (natural). It ranks just before `checkIn`. Saving an answer updates the day's log and keeps its
other fields.

## S10. Phase texts (`cycle-guidance-content`)

Show the evidence level beside each. These are the only claims allowed; adversarial review before merge. The
estimated `CyclePhase` selects: `menstrual` Period, `follicular` Before ovulation, `luteal` Early luteal,
`lateLuteal` Days before the period. With `unknown` select none. Around ovulation is only ever picked by hand.

| Phase | Text | Level |
| --- | --- | --- |
| Period | Some people have cramps, tiredness or heavy legs; others notice nothing. Train by how you feel. | limited |
| Before ovulation | On average, strength and endurance differ little or not at all from other phases. | limited |
| Around ovulation | A date estimate cannot tell when ovulation happens. No training change is supported. | limited |
| Early luteal | Temperature and breathing can be a bit higher. The same effort may feel warmer in the heat. | limited |
| Days before the period | Some people notice bloating, mood changes or tiredness. Nothing says you will have a bad day. | limited |

| Outcome row | Text | Level |
| --- | --- | --- |
| Strength | Average differences between phases are trivial and uncertain. | limited |
| Effort | Perceived effort in aerobic exercise shows no difference on average. | limited |
| Running | Heart rate at the same pace can run slightly higher after ovulation; economy findings conflict. | limited |
| Recovery | Resting heart rate rises a little and HRV falls after ovulation for many people. | moderate |

The ovulation text is never tied to the current day.

## S11. Personal patterns (`cycle-personal-patterns`)

| Outcome | Session or day value | m | Role |
| --- | --- | --- | --- |
| Lifting RPE | Per exercise and identical kg with ≥ 3 sessions: mean set RPE minus its overall mean; session = mean | 0.5 | primary |
| Reps | Same grouping, using reps | 1 | secondary |
| Run heart rate | Average HR of runs ≥ 20 min with pace within 10 % of her median; pace is an extra covariate | 3 bpm | primary |
| Resting heart rate | Daily value | 3 bpm | primary |
| Symptom severity | `maxSeverity` of a day with logged symptoms | 1 | primary |
| Sleep | Minutes per night | 30 | secondary |
| HRV | 100 × ln(value), only the `HRVSeriesID` with most days | 10 | secondary |

Secondary outcomes (reps, sleep, HRV) are shown as exploratory and never labelled a difference.

Natural cycle only, not paused. Primary window: the 5 days before the next period against other non-bleeding
days. Exclusions, as in comparable observations: sick days, warning signs, reported pain, travel, unusual stress,
competition days, and a deload for reps. Never pool readings from different devices or protocols (HRV by
`HRVSeriesID`). Cramps and headache from the cycle log are not
"reported pain" and exclude nothing (ADR-0079): the pain exclusion is for injury and running pain. Do **not** apply
its pair matching, 90-day window or same-phase rule.

1. One contrast per complete cycle: mean in window − mean outside, of adjusted values. A cycle without both sides
   is skipped.
   For patterns, an older cycle length is compared with its neighbours in a 6-length window, up to 3 before it and
   the rest after (the missed-log rule of S5).
2. Adjustment before contrasting: least squares of the value, without the window label, on training-block week (or
   whole weeks since the last detected deload, capped at 8), summed session-RPE load of the previous 7 days
   (`Workload`), previous night's sleep (not for sleep), linear day index and, for runs, temperature. Use the residuals. No result if the window label's variance inflation factor on those terms is > 5.
3. σ0 = adjusted session SD ignoring labels × √(1/a + 1/b), a and b the median sessions (or days) per complete cycle
   inside and outside. With n contrasts, mean c̄, squared deviations SS:
   `s² = (3σ0² + SS)/(n+2)`, `V = 1/(1/m² + n/s²)`, `μ = V·n·c̄/s²`.
4. `difference`: |μ| > m and |μ|/√V > 2.69. `noMeaningfulDifference`: Φ((m−μ)/√V) − Φ((−m−μ)/√V) ≥ 0.9. Else
   `cannotTell`.
5. Reviews at 6, 9, 13, 19, 25, 31, … cycles. Show a result only when two consecutive reviews agree.

| Contrasts | σ0 | m | μ | √V | Result |
| --- | --- | --- | --- | --- | --- |
| 1.5, 1.6, 1.4, 1.5, 1.7, 1.3, 1.5, 1.6, 1.4 | 0.8 | 0.5 | 1.386 | 0.138 | difference |
| 0.1, −0.2, 0, 0.1, −0.1, 0.2, −0.1, 0, 0.1, −0.1, 0, 0, 0.1 | 0.4 | 0.5 | 0.008 | 0.056 | noMeaningfulDifference |
| 1.2, −0.8, 0.9, −0.4, 1.5, 0.1 | 1.0 | 0.5 | 0.260 | 0.307 | cannotTell |

Ship gate: synthetic histories with AR(1) noise, gaps, training blocks aligned and not with the cycle, drift, and
shuffled or shifted labels; at most 5 % of no-effect histories show any difference over all primary outcomes and
reviews up to 39 cycles. No result changes a target.

## S12. Practical notes and export

Shown on the cycle screen only (`cycle-practical-notes`, `cycle-luteal-nutrition`):

| Note | Trigger |
| --- | --- |
| "You may run warmer" | `RunHeatContext` gives a tier today and the estimate is `luteal` or `lateLuteal` |
| Race checklist | the training goal's target date or a planned race falls from the first predicted start day to the last one plus her median bleeding length (5 if unknown) − 1 |
| Ask a doctor about a ferritin check | `heavy` flow on 2+ days of the latest period, or `soakingHourly` or a heavy sign in 90 days (**heuristic**) |
| Eat enough in every phase, same protein range all month | on the This phase screen |

No load change, supplement or medicine dose.

Reports and Ask AI include cycle day, window, symptoms and regularity only with the existing opt-in (off). Never
the fertile window or LH tests.
