# Daily recommendations and hybrid planning

Updated 2026-11-20

Today should tell the athlete what to do, which signals matter, and how the suggestion changes the session they intended to do. Hybrid plans should also represent what the athlete wants from running and how it ranks alongside strength work. The [evidence review](../evidence-readiness-and-hybrid.md) records which findings can inform these decisions and which choices need validation as product heuristics.

## Continue from here

Use [Priorities](../priorities.md) to choose the next implementation. [Task 3](#3-ask-a-question-that-changes-the-decision)
has an implemented check-in flow; its wording needs the adversarial evidence review of
[ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md) before release.

## Shipped baseline

- Today has an explainable readiness card and a contextual check-in. The seven-day training and recovery timeline now only feeds the readiness explanation; Today no longer lists it ([ADR-0033](../adr/0033-next-session-from-rotation.md)). `MetricsSource` and `WorkoutRepository` supply the timeline, with `RunDeduplication` and `StrengthActivityMatching` for mirrored workouts. [Timeline PR](https://github.com/droidsam1/overreach/pull/75) · [Explanation PR](https://github.com/droidsam1/overreach/pull/78)
- The readiness result lists every input with its source, status (compared, missing, stale, out of range, building baseline), recent coverage, reference window and outcome. Sleep and daytime HRV readings are separate series, and implausible readings are ignored and counted. [Input audit ADR](../adr/0032-auditable-readiness-inputs.md)
- Plan assigns routines and strength rest days to dates next to runs, and Today compares the assigned routine with a lighter option on amber days. [Dated strength PR](https://github.com/droidsam1/overreach/pull/99)
- Plan stores hybrid running goals, dated runs, races and rest days. A planned run can link explicitly to an imported recording. Today uses recovery, recent runs and the calendar for easy-run advice. Strength currently uses an undated rotation and an optional amber example. [Strength PR](https://github.com/droidsam1/overreach/pull/79) · [Running goal PR](https://github.com/droidsam1/overreach/pull/89) · [Calendar PR](https://github.com/droidsam1/overreach/pull/95)

## What Today should show

Lead with an action, then show the strongest observations and any missing context that affects the decision. Expand **Why this suggestion?** for the series used, dates and coverage, baseline comparison, relevant training and races, and source links near the claim they support. Give the evidence for using a signal and the confidence in today's interpretation their own wording. A research result about HRV-guided endurance training does not establish the cause of an individual reading or validate a specific change to today's routine.

Example in Galician using the screenshot. The valid-night count and today's plan have to come from app data before filling the placeholders.

> **Se te atopas ben, fai a sesión de hoxe máis suave.** A túa VFC leva varios días por debaixo do habitual. Houbo 4 noites baixas entre as {n} noites con datos comparables nos últimos 7 días. O pulso en repouso de hoxe é de 60 lpm, fronte aos 59 de media esta semana. Durmiches 7,6 h.
>
> **Tes algún síntoma novo ou notas máis estrés do habitual?**

The 37 ms and 59 bpm in the screenshot are weekly averages. A personal normal range requires the longer reference window. The screenshot does not establish whether 7.6 hours is usual, whether 4 of 7 nights were actually measured, or whether there was a hard session beforehand. Only show a sentence such as “A baixada comezou despois das series do martes” when timestamps and coverage support that ordering. A temporal match can make recent exertion a plausible contributor.

| Day and intent | Example output when easy exercise is appropriate |
| --- | --- |
| Intervals scheduled today | “Tiñas 6 × 800 m. Cambia as series por 25 min de trote a un ritmo ao que poidas falar en frases completas.” Offer a separate move-session action that checks nearby hard days. |
| Strength scheduled today | “Tiñas 4 × 6 de sentadilla. Fai 2 × 6 cun peso co que poderías facer polo menos 4 repeticións máis.” Use the actual routine and recent comparable work to show load when supported. |
| No session today, athlete taps **I want to train** | “O seguinte son series o xoves. Se queres correr hoxe, fai 20 min de trote cómodo.” If the next item is a race, preserve its preparation and offer only a compatible optional session. |
| Explicit rest or no useful plan | Identify planned rest explicitly. If an optional session fits, use a familiar easy option based on history and the athlete's chosen modality. With sparse history, offer an effort cue and let the athlete choose duration within familiar limits. |
| Race today, or safety-relevant symptoms | Show a separate race decision. With symptoms that change exercise safety, prioritize the symptom pathway and suppress easy-training suggestions where appropriate. |

The numbers above are examples for fixtures and copy review. Eligibility, actual duration, sets and effort must come from validated rules, recent exposure and the priority of adjacent sessions.

For #585, add any shorter-week observation inside the existing Recovery/Today explanation rather than as another
card or readiness input. Show comparable closed Garmin `sleepTimeSeconds` intervals, both window dates and coverage;
do not compare Apple Health's merged values unless device and protocol provenance are available. The 7-night and
28-night coverage floors and 60-minute drop are product heuristics, not sleep-need thresholds. Offer an editable
schedule change only after the athlete reports that scheduling restricts opportunity. Keep fixed wake time, skip and
decline available; difficulty sleeping suppresses the opportunity action. See [`sleep-opportunity-after-shorter-week`](../evidence.md#sleep-opportunity-after-shorter-week--limited-intervention-evidence-proposed)
and [ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md).

## Implementation backlog

Each task includes the portions already shipped and criteria for the remaining work. Start from the current delivery above.

### 1. Make the readiness inputs auditable

Coverage counts and missing-data reasons shipped in [#73](https://github.com/droidsam1/overreach/pull/73). Separate HRV series shipped in [#84](https://github.com/droidsam1/overreach/pull/84). Per-signal provenance, measurement protocol, plausible ranges, baseline overlap and the coverage of every input shipped with [ADR-0032](../adr/0032-auditable-readiness-inputs.md). The baseline keeps the nights it shares with the trend window and records how many. Device identity within Apple Health is not available.

- [x] Extend the readiness result with per-signal provenance, coverage, recency, measured values, reference window and comparison outcome. Keep device, statistic and measurement protocol comparable. Distinguish missing, stale and out-of-range data. Evaluate baseline overlap with the recent window and record the chosen policy. Keep the seven-day display summary distinct from the long-term baseline. [HRV series](../adr/0025-hrv-one-series-per-metric.md)
- **Done when** fixtures cover Garmin RMSSD and Apple SDNN together, sparse or invalid samples, a device switch, daytime fallback, a source outage and no data today. The low-night count always uses the eligible measured denominator and can explain why HRV was skipped. Old caches and backups decode or follow the documented rebuild path.

### 2. Join recovery with completed training

The first delivery ([#75](https://github.com/droidsam1/overreach/pull/75)) groups seven days of completed runs, strength workouts,
recovery and check-ins by local date. [ADR-0034](../adr/0034-reading-timing-and-race-tags.md) orders workouts by
the night behind each sleep reading and tags runs the athlete linked to a planned race. In Today, open
**Why → Training that counts** to see the closest timed readings before and after the latest confirmed race
when HRV is below baseline. For repeated runs, see [Personal HRV patterns](#personal-hrv-patterns).

- [x] After task 1, build a calendar-aligned timeline from metrics, check-ins, logged/imported strength and runs. Reuse History's source-matching behavior where applicable so mirrored workouts are counted once. Capture local start/end timing, run time/distance/effort where available and leg work from known muscle mappings and recorded sets/effort. Represent unclassified activities explicitly and allow confirmed race tags. Keep planned sessions out of completed load.
- **Done when** fixtures cover duplicate exports, indoor runs, missing RPE, overnight/time-zone boundaries, an actual race before a dip, a dip before a race and an empty training history. Show simple before/after comparisons first. A later within-person pattern requires repeated comparable bouts, lag and sample counts, and an uncertainty estimate. Evaluate confounders and sparse data before adding correlation coefficients. Avoid injury thresholds from coupled ACWR and avoid adding incomparable load units.

#### Personal HRV patterns

The pilot from [#509](https://github.com/droidsam1/overreach/issues/509) asks one question. How did Garmin
overnight RMSSD change from the night before a comparable moderate run to the next recorded night?
[ADR-0058](../adr/0058-personal-run-hrv-patterns.md) sets the scope and privacy boundary.

1. Look back 90 days. Select recorded Garmin activities classified as training runs lasting 30–45 minutes whose average
   HR is at 40–59% of heart-rate reserve. Calculate reserve using Garmin resting HR for the run day
   and the athlete's explicit maximum HR. Skip unavailable inputs.
2. Require two Garmin overnight RMSSD readings with sleep windows: the first sleep ends before the run
   starts and the next sleep starts after the run ends. Require 6–14 hours of recorded sleep
   each night, with duration differing by at most one hour. Exclude overlapping comparisons, other
   logged runs or lifts from the preceding day through the follow-up day, and known confounders in
   that window. Incomplete source reads suppress the analysis when that failure is available. Missing
   optional check-ins leave illness, travel, stress and other unreported factors unknown. Profiles
   with a recorded natural cycle are outside the pilot until phase matching is available.
3. For each bout calculate 100 × (after − before) / before. Require at least 12 non-overlapping bouts.
   Calculate the median and the 25th and 75th percentiles by linear interpolation. Show an insight only
   when the whole middle half lies above +15% or below −15%. The sample floor and change gate are
   heuristic display choices. See the [evidence entry](../evidence.md#personal-run-hrv-response--heuristic).
4. Report the two nights compared, the median percentage change, the range spanning the middle half
   of observed changes and the number of runs. Suppress sparse, noisy and confounded histories. The
   range describes observed variation. A confidence interval would require a model for serial
   dependence. Similar sleep duration can help compare nights and can also select away sleep changes
   associated with exercise. Unlogged training, device changes, run timing, stress, terrain and
   changes in fitness can still explain a pattern. Runs may be selected when the athlete feels better
   or worse, and any unusual first reading may move back toward typical values.

Before a future time-to-baseline claim, define recovery against a pre-run range and compare repeated fixed
lags with matched non-run nights. For readiness and performance, compare like-for-like lifts or runs
with measurements taken before the session and account for changes in the prescribed effort. For deload
and volume responses, use repeated comparable blocks and account for accumulated training and changing
fitness. Prespecify outcomes and lags, account for serial dependence and multiple comparisons, and
validate on later histories before proposing a calibration.

#### Comparable personal observations

[ADR-0058](../adr/0058-personal-run-hrv-patterns.md) remains the authority for the shipped
Garmin pilot. This proposed retrospective specification enables no new insight,
calibration or advice.

Use a 90-day local-date lookback ending at the evaluation cutoff. Include only completed,
deduplicated sessions and measurements available at the cutoff. Record session ID,
actual start/end, source and protocol, prescription version, local date and context.
Match within one athlete and comparable training phase, with the same exercise or run
protocol and measurement source. Exclude unknown identity, timing or required fields.
Do not treat absent logs as rest or impute outcomes. Exclude windows with illness, pain,
travel, unusual stress, competing sessions or known measurement changes. Disclose unknown
optional context and abstain when it prevents a match. For a recorded natural cycle require
the same confirmed phase. Unknown phase or changed hormonal context prevents matching.
A device or protocol change starts a separate series. Apple SDNN and Garmin RMSSD cannot
be pooled. Do not infer cycle phase from HRV.

Fix the outcome and lag before inspecting results. The following floors and matching
tolerances are proposed conservative product heuristics, without validated physiological
thresholds. Require 12 eligible independent pairs in discovery and 6 in a later held-out
period. Split chronologically at a date chosen before analysis, with a gap at least as
long as the longest outcome window. Each session and measurement can contribute once.
Match without replacement by closest date within 14 days, breaking ties by stable ID,
without looking at outcomes. Abstain if floors, comparability or independent time blocks
are unavailable.

| Question | Exposure and matching | Fixed outcome and held-out comparison |
| --- | --- | --- |
| Lifting | Compare the same exercise, equipment, range of motion and set order after a lower versus usual prior-day training dose. Use recorded hard sets and kg separately, with dose categories specified before selection. Require the same planned load, reps and effort target. | Compare first working-set completed reps at prescribed kg and recorded RPE at the next session 24–48 hours later. Analyze reps and RPE separately. Repeat the identical match and outcome in the held-out period. Stop if target or technique changed. |
| Running | Compare the same route or treadmill grade, run purpose, duration and prescribed intensity after a lower versus usual prior-day training dose, measured in minutes and distance separately. Require the same pace or HR protocol. | Compare mean speed in m/s at matched HR in bpm on the next comparable run 24–48 hours later. Use the same HR device and exclude races, intervals and materially different weather. Repeat in held-out sessions. Missing route, grade or HR prevents comparison. |
| Recovery | Compare matched training days of the same session type and intensity with a prespecified lower versus usual dose in minutes or recorded sets. Allow duration or set count to differ when it defines the exposure. Keep timing and sleep opportunity comparable. | Compare same-device overnight RMSSD in ms from the night before to the first night after the session, as percentage change from the positive baseline. Analyze resting HR in bpm separately if specified in advance. Repeat in held-out nights. Never infer time to baseline from one night. |

For the proposed dose contrast, define lower as at most 75% of the preceding
four comparable weeks' median dose and usual as 90–110% of that median. Require
four complete weeks with a positive median before either category. Keep dose units
separate and fix the dose measure per question before selection. These cutoffs are
heuristics. For lifting use hard sets with recorded effort and compare load in kg
separately. For running use minutes within the same intensity category. For recovery
use minutes for runs or hard sets for lifts. Exclude intermediate doses.
Require comparable preceding four-week training and performance trends; if the
categories occur only in different phases or fitness trends, abstain.

For time to baseline, separately prespecify nights 1, 2 and 3, a pre-session reference
range and matched non-training nights. Report the first observed return only when all
preceding nights are measured. Otherwise mark the observation incomplete. Exclude
intervening training and overlapping windows. A return inside a range can reflect
measurement noise or regression to the mean.

A qualifying lift pair might use the same squat machine, 60 kg for 8 prescribed reps
and RPE 7, with 8 versus 6 completed reps 36 hours after matched exposures. Reject a
pair if the second prescription changed to 50 kg for 12 reps, even if estimated strength
increased. Likewise reject a faster run on a downhill route after a watch change. A
recovery reading of 50 to 45 ms gives −10%, but a second hard session before sleep makes
the attribution ambiguous and excludes it.

Match recent fitness using prior comparable performance and training history available
before exposure. Separate changed prescriptions, equipment and training phases; abstain
when fitness drift or competing sessions cannot be separated from the exposure. Selection
of training based on readiness can itself explain differences. Summarize paired differences,
counts, missingness and observed spread in each period. Adjacent days are correlated.
Use time-block resampling only with enough independent blocks, and report uncertainty
separately from observed spread. Prespecify one primary outcome and lag per question;
additional outcomes require multiplicity control and a new held-out test. Do not search
lags until one appears favorable. Require consistent held-out direction and uncertainty
that supports the prespecified comparison before considering future display. If uncertainty
cannot be estimated reliably, abstain. These comparisons cannot establish causality or
optimal training. [ADR-0082](../adr/0082-show-retrospective-recovery-observations.md)
allows a descriptive display without an uncertainty estimate, under its own limits. That display looks at
the last completed calendar quarter, not a window ending at the current date.

Keep derived pairs, summaries and evaluation state on device. Exclude them from backups,
reports and AI context. Reset by discarding derived state and recomputing from current
local records after correction, deletion or a protocol change. No persisted calibration
is introduced. Open questions include practical effect sizes, reliable matching tolerances,
cycle phase verification, minimum independent blocks and prospective replication. Any
calibration needs a separate opt-in decision, bounded changes, explanation and reset,
with existing safety pathways preserved.

The local `LiftingReadinessComparison` implements a descriptive first-working-set
comparison. Supply one prespecified signal, source and non-overlapping value bands,
a chronological split, and verified equipment, technique and training phase. The
caller must confirm comparable recent fitness and context, including cycle phase
where applicable, and exclude illness, pain, travel, unusual stress and competing
sessions. Unknown context prevents matching. Supply the actual availability time
of each reading. Daily dates alone cannot establish that a reading preceded training.

The comparison uses completed sessions within 90 local days, a one-day split gap,
and nearest-date matching within 14 days without replacement. It requires the same
exercise, source and prescribed load, reps and RPE. Reduced days, rotation caps,
changed equipment and changed starting targets are excluded. It reports eligible
counts, unmatched and other exclusions, and paired median and range for completed
reps and separately for recorded RPE. Missing effort contributes no RPE difference.
The 12 discovery and 6 held-out pair floors are heuristics. The result provides
no uncertainty estimate or causal inference and does not change readiness or loads.
It has no storage, backup, report or AI export integration. Its display follows
[ADR-0082](../adr/0082-show-retrospective-recovery-observations.md).

The local `RunningRecoveryComparison` describes speed at comparable reported effort or segment heart
rate after two prespecified bands of one same-day recovery signal. It uses this recovery contrast
instead of the prior-day training dose in the table above. The caller confirms route or treadmill
grade, sensor, training phase, comparable recent fitness, cycle phase where applicable and other
context. Unconfirmed context prevents matching. Protocol identity and comparability come from the
run's effort report. Interrupted, unconfirmed and hot runs, and outdoor runs without a temperature
are excluded. So are the first two otherwise eligible recordings within the 90-day window for each
protocol, route, sensor, phase, source, kind and, for heart rate, segment conditions. Cycle phase
does not split this count. Matches need the same cycle phase, source, sensor and kind, duration
within 15%, temperature within 5 °C, and effort within 0.5 or heart rate within 5 bpm. These
tolerances are heuristics. Paired median and range in m/s appear only with 12 discovery and 6
held-out pairs. The result gives no uncertainty estimate and does not assess independent time
blocks; its display follows [ADR-0082](../adr/0082-show-retrospective-recovery-observations.md). It gives
no race prediction or pace advice, and has no storage, backup, report or AI export.

The local `RunLiftPairingComparison` compares the second session of a run and lift pairing with matched sessions
done alone. Groups are kept by order, hours between the sessions (under 3, 3 to under 24, 24 to 48), same local
day, leg demand, run type and the measured exercise or run protocol. The dose contrast in the table above does
not apply. A lift is measured by completed reps of its first working set at the same goal, context and
prescription, a run by speed at comparable reported effort under the running checks above. Its leg demand comes
from every set prescribed before the workout, ignoring changes made for effort during it, and an unknown run
type stays unknown. A session done alone has no session of the other discipline in the previous 48 hours. Every
session needs history covering those hours. Two or more earlier sessions are ambiguous and excluded. The caller
marks other confounders as ineligible; cross-training is one of them.

A first session without an end time (for a run, without its elapsed time) is listed apart from the hour groups.
Pain reports count from any source's copy of either run, and from any run in the days below. Reported pain, very
sore legs, heavy or limited legs, more fatigue than usual, illness and warning signs are read from the first
session's day to the day after the second, up to the cutoff. They are listed with their group and kept out of
its differences, even when the session fails another check. A group needs 3 matched pairs and reads as lower
output from a median of one rep or 2% of speed. A lift reads as tolerated only with 3 pairs that record RPE and
a median rise below 1. These are heuristics, far below the display floors above. Runs match on effort, so a run
that needed more effort for the same speed is unmatched. A group never reads as tolerated when a session of the
same pairing had symptoms, was excluded or unmatched, lacked an interval, or skipped or cut a later set. After a
run this includes other leg demand groups, since a lowered prescription moves a lift between them. Symptoms on a
session with ambiguous or uncovered history count against its exercise or protocol. Any unmatched session blocks
it, also one left over because no session done alone was still free; a future consumer must separate the two.
The result sets no wait time, changes no schedule or advice and has no UI, storage, backup, report or AI export.

### 3. Ask a question that changes the decision

The first delivery ([#76](https://github.com/droidsam1/overreach/pull/76)) asked about unusual stress or new
symptoms. Today now uses audited input comparisons and recent linked running pain to select a prompt.
An athlete can report warning symptoms from any check-in and edit the answer later.

- [x] Extend the local check-in to distinguish new symptoms, fatigue, local running pain, muscle soreness, unusual stress and uncertainty. Ask one optional question and recompute after save or correction.
- [x] Ask what may explain a deviating HRV or resting HR (alcohol, late meal, heat, travel, poor night) and add optional stress and sleep quality scales ([ADR-0049](../adr/0049-recovery-stress-and-check-in-questions.md), #414, #416). The wording names reported causes only and makes no medical claim; it is part of the evidence review below (ADR-0052).
- [ ] Run the adversarial evidence review ([ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md)) of the symptom wording, escalation and return guidance before release. Start with [`illness-return`](../evidence.md#illness-return--limited) and the [IOC consensus](https://doi.org/10.1136/bjsports-2022-105759).
- **Decision examples.** With a low trend, elevated resting HR and ambiguous context, ask about new symptoms first. With an otherwise stable pattern and no recorded unusual training, ask whether life stress or another recent change might explain how the athlete feels. With local pain after running, ask whether it worsened or affected their stride. Fever or symptoms such as chest discomfort, unusual breathlessness or dizziness need the appropriate rest or care pathway. Determine the exact wording and escalation with the evidence review (ADR-0052). Keep unrelated questions out of the daily flow.
- **Done when** an isolated low trend can prompt a question, reported stress can add context, reported illness or exercise-limiting symptoms can change the action, and skipped answers preserve uncertainty. An old check-in never silently answers for today. No illness or stress classification comes from wearable readings alone. Test backup round-trips and keep new health context local unless explicitly shared.

### 4. Ship the explanatory card in Today

Today leads with an action and up to two observations that support it. The HRV summary uses the count of
eligible readings. **Why this recommendation?** explains the signals, shows baseline comparisons and missing
context, and links research beside the claim it supports. **Data sources and coverage** shows which readings
the rule compared. The shared report uses the same rule result and research links under its existing privacy rules.

- [x] Present the leading observations and supporting detail with en, es and gl copy. Use the measured
  HRV denominator and show stable or unavailable measurements when the checks support it.
- [ ] Verify large text and VoiceOver on an iPhone. Use the [repeatable usability check](iphone-ux.md#repeatable-beforeafter-check)
  and record the results in [#21](https://github.com/droidsam1/overreach/issues/21).

### 5. Compare against today's strength session and offer an optional alternative

The initial light example shipped in [#79](https://github.com/droidsam1/overreach/pull/79). A dated routine and
strength rest days shipped in [#99](https://github.com/droidsam1/overreach/pull/99).

- [x] On amber days, compare a dated routine's progression target with lighter sets, reps and effort. Show a
  starting weight when recent easy sets support it. Keep the comparison available alongside a scheduled run.
- [x] With no strength session due, offer **I want to lift today**. Use the next undated routine, the athlete's
  rotation or a familiar recent session as a reference. The example never starts a workout or advances the rotation.
- [x] Suppress the example on strength rest days, after strength work recorded today and when readiness advises
  skipping training. A race due today suppresses an optional lift.

Applying or moving a dated session belongs to the calendar and adjustment flows in tasks 7 and 8.

### 6. Add a running objective to hybrid goals

[#89](https://github.com/droidsam1/overreach/pull/89) adds an editable running distance, optional time and pain-free
criterion to hybrid goals. Optional goal fields round-trip through backup and appear in the context export. Plan
shows progress from explicitly linked recordings and lets the athlete report pain during and after each run.
Confirmation requires one linked run to satisfy every selected criterion. A timed goal uses the recorded total
duration. A pain-free goal requires a clear response for both periods. An older link without measured distance can
still carry a pain report. The running and strength priority control shipped; task 8 covers using it in recommendations.

- [x] Can start independently. Extend `TrainingGoal` with optional distance, completion/time target, symptom-free criterion, optional target event/date and running/strength priority. Allow completion plus symptom-free and time plus symptom-free where desired. Add edit and progress surfaces in Plan and an optional onboarding path. Preserve priority lifts. Use recent performance or a recent tolerated run to ground progress and show uncertainty for ambitious targets.
- **Done when** “finish 5 km”, “run 5 km without pain” and “5 km in 15 min” round-trip in app storage, backup and the relevant versioned plan/context exchange. The last example displays a goal pace of 3:00/km and uses current performance to set training intensity. A pain-free goal tracks athlete-reported symptoms during and after runs and never promises a symptom-free outcome. Old hybrid profiles can continue with no running objective.

### 7. Represent planned runs, races and dates

[#89](https://github.com/droidsam1/overreach/pull/89) supports one manually entered next running day, including a
race or explicit rest. [#95](https://github.com/droidsam1/overreach/pull/95) adds the multi-day running calendar,
stable moves and explicit links to completed runs. The shared schedule includes dated strength alongside
structured running entries, with rest, the strength rotation and confirmed run links. [ADR-0040](../adr/0040-structured-running-schedule.md)
covers the prescription fields, race priority, moves and postponement. Applying proposed changes is task 8.

- [x] After task 6, add a shared schedule view that preserves the strength rotation. Include dated sessions/rest, undated next items, planned races with priority, completed/adjusted/postponed status and explicit or confirmed links to logged activity. For runs include purpose (easy, long, threshold, intervals, event), duration or distance, optional reps/recovery and an intensity basis (pace, HR zones or perceived effort).
- **Done when** two sessions can share a day, runs and races can be displayed or moved without losing identity, a missed run never implies a completed run, and import/export and restore cover old and new data under ADR-0017/0018. Document calendar and conflict semantics in an ADR before changing persistence.

### 8. Adjust planned runs and protect nearby sessions

[#89](https://github.com/droidsam1/overreach/pull/89) compares a saved session with a conversational run when
recovery signals and recent running support it. [#95](https://github.com/droidsam1/overreach/pull/95) extends the
checks to all running entries through tomorrow. Today distinguishes race day, keeps a running rest day and
uses discipline priority on strength/run days. A free-day option opens on request.

- [x] Compare planned runs with easy alternatives using recent duration and conversational effort. Apply
  a same-day change in Today or review a move in Plan. Search days two through seven for an empty running slot.
  Leave a day around other quality runs and races, and around dated strength in balanced and strength-first plans.
- **Done when** tests include hard intervals → easy, easy → shorter or unchanged, long run → a compatible alternative, race today, race soon, a strength/run double, explicit rest and no plan. Declining or skipping keeps the original schedule. Concrete example doses are configurable heuristics and never override the symptom pathway.

Re-planning the rest of the week after missed sessions, a low-readiness streak or an illness
([#506](https://github.com/droidsam1/overreach/issues/506)) has a pure planner, `WeekReplanner`, that reuses these
spacing rules ([ADR-0057](../adr/0057-adaptive-week-replanning.md)). Today's prompt, Plan's diff and apply/undo are
[#517](https://github.com/droidsam1/overreach/issues/517).

`WeekReplanner` proposals also carry each same-day run and strength pair, with its acute fatigue apart from what the
pairing may cost power, maximal strength or size over time
([`concurrent-training-quality`](../evidence.md#concurrent-training-quality--limited)). No screen shows it yet
([#1026](https://github.com/droidsam1/overreach/issues/1026)).

### 9. Research and validate hybrid planning rules before automating plans

- [x] Extend the evidence review with [candidate hybrid planning rules and replay cases](../evidence-readiness-and-hybrid.md#candidate-hybrid-planning-rules)
  for completion, symptom-sensitive and time goals. Record the evidence keys and distinguish candidate defaults
  from research findings.
- [ ] After tasks 6–8, replay the candidates before integrating automatic planning. Use the
  [review procedure](review-rotation-suggestions.md) and the [ADR-0052 evidence review](../adr/0052-evidence-review-instead-of-clinical-sign-off.md).
- **Done when** fixtures cover a first 5 km, return to a pain-free 5 km, a competitive 5 km target, strength as the
  priority, and a week with a race and two hard lower-body demands. Each proposed change explains the competing
  sessions and intended adaptation. Record expected and actual output, missing-data behavior, unnecessary prompts,
  skips and adverse recommendations. Use opt-in feedback for ongoing calibration when available.

Race-week moves also compare recorded session effort and duration with the proposed quality run. When comparable effort is unknown, the review offers an easy option or leaving the current plan intact. The athlete confirms any change. Race spacing remains protected. See [week-replan](../evidence.md#week-replan--heuristic) for the heuristic and limitations.

#### Descriptive returns after accepted deloads

The optional Today follow-up detail can show repeated returns for a lift within the last 90 days.
Only explicitly accepted weeks with a logged reduced exposure for that lift qualify. A linked set must
show lower load, fewer reps or fewer working sets than the preceding full session, with no increase
in that set load or reps. Total logged load times reps must also be lower for the session, with all
working sets known. Assisted exercises are excluded because assistance is not external load.
An absence,
an unconfirmed break, or an illness, pain, warning-sign or reported stress window cannot supply
a return. No answer is inferred from silence. The first full exposure within 14 days after
the week is compared with the last full exposure within 14 days before it. The same exercise,
source, first-set prescription and load are required. Changed equipment, skipped targets,
reduced days and incomplete logs cannot supply a match. A changed first prescription
leaves the follow-up missing even if a later session matches.

Count more, equal and fewer completed first-set reps at the matched target. Require two
matched returns per lift before showing the counts and missing follow-ups. Show proposed
set fractions, logged sets, comparable preceding counts when available, and optional feedback
separately. The proposal fraction uses the current standard or stress-aware plan; it is not
a fixed historical weekly target. Equipment and technique changes that were never recorded
can still confound the comparison. These product heuristics describe observations only.
They do not change DeloadAdvisor, infer recovery or establish a typical physiological effect.
The existing [deload evidence](../evidence.md#deload-follow-through--heuristic) includes
the survey and cessation trial limitations. Derived summaries remain local and are recomputed
from current records.


### Weekly cost of a proposed move

The replanner compares feasible slots using the declared session priority, required work displaced,
and compatibility with the next key session. It reports displaced run minutes when known and retains
unknown durations as unknown. Equal costs use the earliest date. Races and existing spacing rules
remain constraints, and no move is accepted automatically. These are scheduling heuristics.
For equally ranked slots, matching historical groups can be included as context. Planned sessions have no
confirmed order or interval, so observations cannot establish a personal timing rule for a proposed slot. See [ADR-0058](../adr/0058-personal-run-hrv-patterns.md).
