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

## S1. Who can track

`showsCycleTracking` is `sex != .male`. Only choosing male turns tracking off; "prefer not to say" (`.unspecified`)
and not set keep the option. The Today profile question stays limited to `sex == nil`.

## S2. Log types (`Domain/CycleLog.swift`)

```swift
public enum LoggedFlow: String, Codable, Sendable, CaseIterable { case none, unspecified, light, medium, heavy }
public enum LHTestResult: String, Codable, Sendable { case positive, negative }

public struct CycleDayLog: Hashable, Codable, Sendable {
    public var day: CalendarDay
    public var flow: LoggedFlow?          // nil: not answered
    public var isPeriodStart: Bool
    public var symptoms: CycleSymptoms?   // each 0...3
    public var lhTest: LHTestResult?
}

public protocol CycleLogRepository: Sendable {
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog]
    func save(_ log: CycleDayLog) async throws          // replaces the log of that day
    func deleteCycleLog(on day: CalendarDay) async throws
    func deleteAllCycleLogs() async throws
}
```

Merge, `CycleLogMerge.events(health: [MenstrualEvent], logs: [CycleDayLog]) -> [MenstrualEvent]`, sorted by day:

- `flow == .none`: no event that day, even if Health has one.
- Any other `flow`: one manual event replaces Health's (`unspecified`, `light`, `medium`, `heavy` map to
  `MenstrualFlow`); `isCycleStart = isPeriodStart`.
- `flow == nil`: keep Health's event; `isPeriodStart` alone creates an `unspecified` manual event.

`LoggedCycleSource: CycleSource` wraps an optional Health `CycleSource` and the repository and returns the merge.
A Health failure still returns the manual events. Nothing is written to Health.

## S3. Storage and backup

`CycleLogRecord(dayKey: String, payload: Data)` in SwiftData, following `CheckInRecord`; `InMemoryStore` too.
`BackupDocument.cycleLogs: [CycleDayLog]?`, format version +1 with a migration step (ADR-0018). Restore saves the
logs in the file and never deletes others; a file without the field changes nothing. Automatic and device backups
include them.

## S4. Modes and pauses

`CycleTrackingMode` adds `pregnancy` and `postpartum` (postpartum covers breastfeeding). Predictions, phases, fertile window and regularity
exist only in `naturalCycle`. `AthleteProfile.cyclePausedUntil: CalendarDay?` is set to the day natural cycle is
chosen again after any other non-off mode; cycles starting before it are ignored for prediction, regularity and
patterns, and the gap is not a cycle.

## S5. Cycles and next period (`cycle-prediction-interval`)

Cycle starts: `CyclePhaseEstimator.cycleStarts`. A complete length is the days between two starts.

- **Probably missed log:** length > median of the *other* lengths + 15, or ≥ 1.8 × that median (heuristic). Needs
  two or more lengths. Return it as a question; until answered, leave it out of the estimate and keep it in the log.
- **Range:** n = up to 6 latest lengths, m their median (may be x.5). `s² = (3·σ0² + Σ(L−m)²) / (n+2)`, σ0 = 4
  at ages 26–41, else 5 (also unknown age). `half = t(n+2) · s · √(1 + 1/n)`, with t one-sided 0.90:
  n=1…6 → 1.638, 1.533, 1.476, 1.440, 1.415, 1.397. Days after the last start: `floor(m−half) ... ceil(m+half)`.
  Priors and width are heuristic.
- **No range:** no complete length, age ≥ 50, or mode not `naturalCycle`.
- **Late:** today is after the upper day. Show "late", offer to log, add the pregnancy-test line, give no new date.

| Lengths (oldest first) | Age | Range (days) | Widened |
| --- | --- | --- | --- |
| 28 | 30 | 18–38 | 14–42 |
| 28, 30, 29 | 30 | 23–35 | 20–38 |
| 26, 35, 29, 31, 28, 33 | 22 | 23–37 | 20–40 |

**Scoring and widening.** No stored predictions: recompute walk-forward from the log, each cycle predicted from the
ones before it. A hit is a real length inside the **unwidened** range. From 12 scored: if ≤ 6 of the last 12 hit,
multiply `half` by 1.5 until ≥ 8 of the last 12 hit. This recomputation replaces a stored range.

## S6. Predictive model (`cycle-prediction-model`)

Elapsed-day update: take the S5 baseline as a discrete distribution over whole lengths (Student t, n+2 degrees of
freedom, location m, scale `s·√(1+1/n)`, mass of `[d−0.5, d+0.5]`, d = 10…90, renormalised). While no period has
started on cycle day k, set lengths < k to zero and renormalise. Shown range: the 10th to 90th percentile.
It ships only through the replay of ADR-0078's update. The full grid model has no fixed priors yet: its task must
propose them with sources and is not for a small model.

## S7. Luteal boundary and fertile window

LH boundary (`cycle-retrospective-ovulation`): first positive of the cycle + 2 days. Next period: test + 10…17
days (13.4 ± 1.2816·2.4) until 3 personal luteal lengths (next start − first positive) exist; then S5 applied to
those lengths with σ0 = 2.4. Text: "luteal phase probably since about <date>".

Fertile window (`cycle-fertile-window`), only from a positive LH test (P = first positive of the cycle):

- While today ≤ P+2: "likely fertile" P…P+2. Later: "may have been fertile" P−5…P+2.
- None if: age unknown or < 18; no complete cycle; any of the last 6 lengths outside 21–42; positives on more
  than 3 days of the cycle, or a positive after a negative that followed a positive; mode not `naturalCycle`.
  In the last two LH cases move no boundary and show the PCOS and perimenopause note.
- Always with: estimate, not medical advice, not contraception; earlier days may also have been fertile; days
  outside are not safe. Never "safe days", never from dates or temperature.

Temperature (`cycle-retrospective-ovulation`, heuristic): rise on the first of 3 consecutive nights each above the
maximum of the previous 6 valid nights. Fever or illness days and missing nights give no signal. It only moves the
boundary, and only if a replay shows next-period absolute error is not worse with it.

## S8. Regularity and referrals (`cycle-regularity`)

Needs 3 complete lengths (latest 6). Regular when every length is 24–38, max−min ≤ 9 (ages 18–25, 42–45, unknown)
or ≤ 7 (26–41), and no bleeding lasted over 8 days. No label under 18, over 45, or outside `naturalCycle`.
Result: `regular`, `irregular(reasons)`, `notEnoughData`, `notApplicable`.

Referral wording names no condition. **Seek care now** (hides training suggestions): soaking a pad or tampon every
hour for several hours; heavy bleeding with fainting or dizziness; bleeding in a recorded pregnancy. **Worth
discussing with a doctor** (hides nothing): `MenstrualRedFlags` reasons; bleeding over 8 days, between periods or
after menopause; two of large clots, double protection, changing every 2 hours or less, flooding; pain that stops
daily activities; from 18, two consecutive cycles under 24 days. Length and duration triggers are off in
hormonal contraception, pregnancy and postpartum. Never show "regular" or "normal" beside a referral.

The heavy-bleeding answers need a field: `CycleDayLog.bleedingSigns: Set<BleedingSign>?` with
`soakingHourly, faintOrDizzy, largeClots, doubleProtection, changingEvery2h, flooding, stopsActivities`.

## S9. Today's symptoms (`cycle-symptoms`)

In any phase, when today's log has cramps ≥ 2 or headache ≥ 2 (heuristic), add the readiness reason
`cycleSymptom(kind)`: amber at least, never red by itself, not a physiological signal. Fatigue ≥ 2 counts as the
existing unusual fatigue and is not counted twice with low energy. Bloating alone changes nothing. Warning signs
and illness keep precedence. The text names the symptom, never the phase. A missed target on such a day does not
count towards a stall. Add the threshold to the `cycle-symptoms` evidence entry.

The flow question is a `TodayPrompt.periodFlow` with answers none, light, medium, heavy. It applies on period days
and inside the predicted range, when today has no flow answer, and ranks just before `checkIn` only then.

## S10. Phase texts (`cycle-guidance-content`)

Show the evidence level beside each. These are the only claims allowed; adversarial review before merge.

| Phase | Text | Level |
| --- | --- | --- |
| Period | Some people have cramps, tiredness or heavy legs; others notice nothing. Train by how you feel. | moderate (symptoms) |
| Before ovulation | On average, strength and endurance differ little or not at all from other phases. | low |
| Around ovulation | A date estimate cannot tell when ovulation happens. No training change is supported. | low |
| Early luteal | Temperature and breathing rate can be a bit higher. The same effort may feel warmer in the heat. | limited |
| Days before the period | Some people notice bloating, mood changes or tiredness. Nothing says you will have a bad day. | limited |

| Outcome row | Text | Level |
| --- | --- | --- |
| Strength | Average differences between phases are trivial and uncertain. | low |
| Effort | Perceived effort in aerobic exercise shows no difference on average. | limited |
| Running | Heart rate at the same pace can run slightly higher after ovulation; economy findings conflict. | limited |
| Recovery | Resting heart rate rises a little and HRV falls after ovulation for many people. | moderate |

The ovulation text is never tied to the current day.

## S11. Personal patterns (`cycle-personal-patterns`)

Outcomes and minimum size m: reps 1, RPE 0.5, running heart rate 3 bpm, resting heart rate 3 bpm, sleep 30 min,
HRV 10 %, symptom severity 1. Primary window: the 5 days before the next period against other non-bleeding days.
Reuse the matching and exclusions of
[comparable observations](readiness-and-hybrid-planning.md#comparable-personal-observations).

1. One contrast per complete cycle: mean in window − mean outside, of adjusted values. A cycle without both sides
   is skipped.
2. Adjustment before contrasting: least squares of the value, without the window label, on training-block week (or
   deload flag), previous 7 days' load, previous night's sleep (not for sleep), linear day index and, for runs,
   temperature. Use the residuals. No result if the window label's variance inflation factor on those terms is > 5.
3. σ0 = adjusted session SD ignoring labels × √(1/a + 1/b), a and b the usual sessions per cycle inside and
   outside. With n contrasts, mean c̄, squared deviations SS:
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

Notes only when relevant (`cycle-practical-notes`, `cycle-luteal-nutrition`): hot day in the likely luteal window
("you may run warmer"); checklist when a race or key session falls in the predicted bleeding range; after logged
heavy bleeding, suggest asking a doctor for a ferritin check; eat enough in every phase, same protein range all
month. No load change, supplement or medicine dose.

Reports and Ask AI include cycle day, window, symptoms and regularity only with the existing opt-in (off). Never
the fertile window or LH tests.
