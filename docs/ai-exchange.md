# Exchanging data with AI chat apps

Overreach and AI chat apps (ChatGPT, Claude, …) exchange versioned JSON messages through the share sheet, the
clipboard or files (ADR-0017). This page is the field reference. The context pack links to it so an assistant can
read it.

For the planned offline coaching workflow and its Core boundaries, see [ADR-0055](adr/0055-offline-ai-coaching.md).
The portable coaching prompts and their supported artifact versions are listed in the
[coaching package manifest](coaching/manifest.json). For the consented Ask AI export, local report and plan
validation, import preview, and next-block workflow, see the [end-to-end guide](coaching-workflow.md).

## Versioning

- Every message has `format` (e.g. `overreach.context`) and an integer `version`.
- Adding an optional field keeps the version. Renaming or removing a field, or changing its meaning or unit, raises
  it.
- Absent fields mean "unknown" or "not set", never zero.
- Units: weight in kg, distance in m, duration in s, heart rate in bpm, HRV in ms. Days are `YYYY-MM-DD` in the
  user's calendar; instants are ISO 8601 in UTC.

## `overreach.context` v1 — app → AI

Shared from **Plan → Ask AI**, as text or as a Markdown file with the same content: a header, the context as JSON in a
code block and the request. Above 30 KB (a heuristic) the app recommends the file.
For **Plan my next block**, the shareable text also includes the reply schema, an example, the request and any
training availability the user enters. Choose the period and any health metric groups to include: sleep, heart rate and HRV, recovery,
training load and fitness, steps and walks, or profile biometrics and check-ins. Each group and **Include cycle data**
are off by default. Body mass has a separate, off-by-default **Include body mass** control; selecting
profile biometrics does not include it. Body-mass trend readings and fuelling-specific settings stay on the device.
Today and Assistant display the same fuelling explanation locally; a clinician referral replaces the starter
request with a request for referral only, without exporting its private reasons. The app previews the exact
report and requires confirmation before enabling the share
sheet, clipboard and file export. Editing the selection requires a new confirmation. Restored Garmin data is read
from the on-device cache. The export contains normalized fields and excludes credentials, raw provider payloads
and precise GPS routes. Without health data, the export excludes profile biometrics, check-ins (and with them each run's `pain` answers), daily metrics, the daily
assessment, strength watch summaries, and heart rate, load and training effect from runs. The daily assessment is also excluded when cycle tracking is configured and cycle data
is kept private, and then neither `athlete.cycleTracking` nor `cycle` is sent. Training notes are
included and can contain information the user entered manually.

The context's top-level fields:

| Field | Content |
|---|---|
| `format`, `version`, `about` | `overreach.context`, `1`, and a sentence saying what the data is |
| `generatedAt`, `app`, `units` | When it was made, by which app version, and in which units |
| `period` | `from` / `to` days the sessions, check-ins and metrics cover (4 weeks, 12 weeks or 6 months) |
| `athlete` | `sex`, `birthYear`, `bodyMassKg`, `maxHeartRate`, `restingHeartRate`, `cycleTracking`; `goal` (`kind`: `strength`, `hypertrophy`, `general` or `hybrid`; `targetDate`; `priorityLifts` by name; `priority`: `running` or `strength` for a hybrid goal, absent when balanced); `declaredBlocks` (`focus`, `start`, `plannedWeeks`, `name`, `routines` by name, `sessionsPerWeek`, and when set `id`, `minSessionsPerWeek`, `maxSessionsPerWeek`, `optionalRoutines`, `weekAdjustments`, `strengthWindows` and `runSessions` in the plan's shape) |
| `cycle` | Optional, only with **Include cycle data**. `cycleDay` on `period.to` (1 is the first day of the latest period); `estimatedPhase` (`menstrual`, `follicular`, `luteal` or `lateLuteal`, counted from period dates: an estimate, not a measurement); `regularity` (`regular`, `irregular` or `notEnoughData`) with `irregularReasons` (`lengthOutOfRange`, `variableLength`, `longBleeding`); `symptoms`, one entry per logged day of the period with `date` and `cramps`, `fatigue`, `headache`, `bloating` (0–3). The first three exist only for a natural cycle. No fertile window, LH test, flow, bleeding sign or note is sent ([`cycle-regularity`](evidence.md#cycle-regularity--limited)). |
| `catalog` | Names of every exercise in the app. Proposals should use these names. |
| `exercises` | Exercises used in the period, in routines or with their own settings: `name`, `equipment`, `primaryMuscles`, `secondaryMuscles`, `isCustom`, and `progression` when the user changed the defaults |
| `routines` | `id`, `name`, `focus`, `exercises` (names, in order), `prescriptions` (`exercise`, `scheme`) when the routine has its own sets and reps, `kind` when not strength, `holds` (`exercise`, `sets`, `seconds`) and optional `skillGoal` (`measure`, target, and exercise or ordered levels) |
| `sessions` | Optional `rotationAdjustments` (see below). Oldest first: `id`, `date`, `startedAt`, `durationSeconds`, `name`, `focus`, `source`, `sessionRPE`, `notes`, and `exercises` with `exercise` (name), `notes`, `sets` and `countsForProgression` (`false` when the app excludes the exercise from progression, such as after a cap or an unfinished workout), and `watch` when a watch recorded the same workout (`source`, `averageHeartRate`, `maxHeartRate`, Garmin `trainingLoad` in its own units, `aerobicTrainingEffect`, `anaerobicTrainingEffect`) |
| `exerciseTrends` | Per exercise in the period: `exposures`, `status` (`progressing`, `holding`, `stalled`, `notEnoughData`, judged over the last year with a working exposure in the last 28 days), `lastWorkingWeightKg`, and `estimatedOneRepMaxKg` per session (`date`, `kg`) |
| `checkIns` | `date`, `isSick`, `energy` (1–5), `soreness` (0–3), `note`; optional `localizedPain` (see below) |
| `dailyMetrics` | Per day and `source`: HRV, its statistic (`hrvMetric`: Garmin `rmssd` or Apple Watch `sdnn`, never comparable) and its baseline, resting heart rate, sleep (total, deep, REM, score), body battery, stress, steps, VO2max, training readiness, acute load, recovery time, and optional HRV high and status, light and awake sleep time, respiration rate, oxygen saturation and training status |
| `sleepTrainingTiming` | Optional summary from the same recent sleep and training analysis used in Recovery & Progress. Requires all health metric groups, as does the daily assessment. |
| `today` | Optional local readiness and deload decisions for `period.to`, `training`: what was already done that day, and `painGuidance` when today's check-in reports localized pain. See the decision fields below. |
| `runs` | `date`, `startedAt`, `source`, `durationSeconds`, `distanceMeters`, `paceSecondsPerKm`, heart rate, elevation, training load and effect; `pain` (`severityDuring`, `severityAfter`, `settledByMorning`) when the athlete answered the run pain question; when the watch recorded them, `movingDurationSeconds`, `lapCount` and the run/walk split (see below) |
| `walks` | Optional matched movement summaries when steps and walks are selected. Includes start, source, duration, steps, distance and elevation when available. Average heart rate requires the heart group. |
| `strengthRecordings` | Optional watch-only strength workouts when heart or load metrics are selected. Includes start, source, duration and selected watch metrics. Workouts matched to logged sessions use the session's `watch` field. |
| `rotationAdjustments` | Optional accepted schedule changes in the period, including pending ones. Each has `plannedDay`, optional `movedToDay`, optional `replacementSlotID` and `displacedSlotID`, and an `outcome`. |

The optional `muscleBalance` array holds strength balance suggestions from recent logged sessions. Entries
give the localized `text`, an `evidenceKey` and `evidenceLevel`, and optional `runningContext` for lower-body
findings. The audit uses its own recent analysis window. Running distance supplies context for those suggestions.

### Localized pain

A check-in's optional `localizedPain` is one area of pain or soreness, all fields optional (enums as strings):
`zone` (`neckUpperBack`, `shoulder`, `elbowWristHand`, `lowerBack`, `hipGroin`, `thigh`, `knee`, `shinCalfAchilles`,
`ankleFoot`), `side` (`left`, `right`, `both`), `extent` (`diffuse`, `focal`), `quality` (`dullAche`, `sharp`,
`tinglingOrNumb`, `swollen`), `onset` (`suddenDuringSession`, `gradual`), `severityDuringActivity` (0–10),
`settledOvernight`, `morningStiffness` (over 30 minutes), `limitsMovement`, `worseThanYesterday` and `redFlags`
(`cannotBearWeight`, `pointOnBone`, `nightOrRestPain`, `numbnessOrWeakness`, `lockingOrGivingWay`,
`darkUrineAfterSevereSoreness`, `feverWithJointPain`, `saddleNumbnessOrBladderChange`). It never changes the readiness colour.

`today.painGuidance` is the app's rule applied to today's report: `level` (`seeClinicianNow`, `modifyAndSeeClinician`,
`modifyLoad`, `expectedSoreness`), `zone`, `episodeDays` (days since the first report of the zone in the current
episode; reports at most 3 days apart continue it), `recentReports` (days with the zone in the last 30), `pausesRunning`,
`needsCareToday` (a red flag that needs medical care today) and `evidenceKey`. It is a conservative rule, not a diagnosis: prefer it when it is more cautious than your own reading.

### Rotation adjustments

A session's optional `rotationAdjustments` lists the recorded changes that applied to that workout.
Each outcome has an `action` (`swapped`, `postponed`, or `capped`) and may have `carryover`
(`light`, `notable`, or `unknown`), `reason` (`runCarryover`, `readiness`, `heavyLegsBeforeRun`,
or `other`), and `maximumRPE` for a cap. A postponed workout can also have a cap. Older
recorded changes can omit the carry-over level. Schedule slot IDs identify the originating
routine by UUID or use a `name:` prefix for rotations inferred from workout names.

### Values

- **Sleep and training timing:** `windowDays` (28, ending on `period.to`), `nights` and `sessions` give coverage.
  `usualBedtimeMinutesAfterMidnight`, `usualWakeMinutesAfterMidnight` and `usualTrainingStartMinutesAfterMidnight`
  are local clock times. `bedtimeSpreadMinutes`, `wakeSpreadMinutes`, `midpointSpreadMinutes` and
  `trainingSpreadMinutes` are circular standard deviations. `weekendShiftMinutes` is the signed difference between
  weekend and weekday sleep midpoints. `regularityIndex` ranges from −100 to 100, using the main sleep spans.
  `hardSessionsNearBed` counts sessions ending close to usual bedtime among `hardSessions` and requires a usual
  bedtime. Missing timing estimates are omitted. `insights` holds the returned observations with a `kind`
  (`irregularSleep`, `socialJetlag`, `variableTrainingTime` or `hardSessionsNearBed`), `evidenceKey` and
  `evidenceLevel`. See [circadian timing](design/circadian-timing.md) for how to interpret the observations.

- **Hybrid running goal:** `athlete.goal.running` has `distanceMeters`, optional `targetSeconds`, `aimsForPainFree` and `continuous` (present only when true).
  Optional `athlete.goal.runningSchedule` contains entries with an `id`, local `day`, `purpose` (`easy`,
  `intervals`, `tempo`, `threshold`, `long`, `race`, `rest`), optional `durationMinutes` and `distanceMeters`, and
  `completed` when a recorded result has been confirmed. Optional `prescription` includes `repetitions`,
  `recoverySeconds`, `intensityBasis` and `intensityTarget`, and the run structure when planned (`warmUpMinutes`,
  `coolDownMinutes`, `workSeconds`, `workMeters`, `recoveryMeters`, `recovery`). The target is seconds per
  kilometre for `pace`, the zone number for `heartRateZone` and a 1–10 rating for `perceivedEffort`. Optional
  `racePriority` is `primary` or `secondary`. Moved entries keep their `originalDay`; optional runs have
  `optional`. `athlete.goal.nextRun` skips entries marked `postponed`, which remain in the calendar.

- **Run/walk split:** optional, added after v1 shipped (ADR-0043). `runWalk` has `running`, `walking` and `standing`,
  each summing the watch's segments of that kind: `distanceMeters`, `durationSeconds`, `segments`,
  `longestSegmentMeters` and `averageCadence` (steps per minute). With a split, `runningPaceSecondsPerKm` is the pace
  of the running segments only and `longestContinuousRunMeters` the longest running segment. Absent for Apple Health
  runs and watches without run/walk detection: read `paceSecondsPerKm`, which includes walk breaks, and treat the
  whole run as unknown in how it split.
- **Set:** `weightKg`, `reps`, `rpe`, `durationSeconds`, `distanceMeters`. `kind` is absent for working sets,
  otherwise `warmup`, `dropSet` or `failure`.
- **RPE:** on the reps-in-reserve scale, so RPE 8 means about 2 reps were left. It is absent when not logged.
- **Focus:** `strength`, `hypertrophy`, `mixed` or `endurance`.
- **Progression scheme** (`type`):
  - `doubleProgression`: `sets` × `minReps`–`maxReps`. Reps are added first, then load.
  - `linearLoad`: `sets` × `reps`. Load is added after a complete session.
  - `repCycle`: rotates through `repBlocks`.
  - `rpeBased`: `sets` × `reps` at `targetRPE`, with the load taken from the estimated 1RM.
- **Exercise trend status:** these are the app's [progression rules](design/progression-engine.md). An exercise
  outside the current routine or rotation can keep its history and omit a current stall by reporting `notEnoughData`.
- **Decision fields:** `today.readiness` is `green`, `amber`, `red` or `unknown`. `today.reasons` lists stable English rule
  identifiers such as `hrvBelowBaseline` and `shortSleep`. `today.deload.state` is `none`, `inProgress`,
  `confirmBreak` or `proposed`. A proposal includes `today.deload.signals`, for example `liftsStalled` and
  `rpeCreep`. `hrvTrendBelowBaseline` counts sustained changes to the rolling HRV average used for deload advice.
  `hrvBelowBaseline` refers to the comparable readings used by today's readiness assessment.
  `today.training` has `strength` and `run` (completed today) and `lowerBody` (`none`, `today` or `yesterdayHeavy`);
  the app holds back an unplanned run after lower-body work, so do not propose a second session or such a run.
  Optional, added after v1 shipped: `daysSinceHeavyLegs` and `daysSinceRun` are whole calendar days since the last
  heavy lower-body session and the last run (0 is today), and `soreness` is today's check-in answer from 0 (none)
  to 3 (very sore). The app computes them; use them to place soreness or fatigue in time instead of attributing it
  to the week's total. Each is omitted when unknown. They describe training timing, not a diagnosis.
  The export omits private check-in answers and their corresponding reason identifiers. The readiness level and
  deload state still reflect the full assessment shown in Today.

The pack also lists `imports`: the formats the app can read back, with this reference.

## `overreach.plan-evaluation` v2

The [offline coaching CLI](coaching-cli.md) runs this workflow against local files on Linux and macOS.

`PlanImporter.evaluate(_:snapshot:)` takes UTF-8 plan text and a local
`PlanEvaluationSnapshot` containing the catalog, routines, progression settings, profile, calendar and as-of day.
The snapshot stays local. A missing profile represents an install without a saved plan or goal. A summary export
alone cannot supply authoritative IDs. Use `JSONEncoder` with `.sortedKeys` for reproducible output.

- `readable` reports the shared reader's format, supported version and decoding checks. `canImport` also
  applies the catalog, range and plan-state checks of the app preview. The published plan schemas are the producer
  contract. The reader accepts unsupported and inapplicable fields with an ignored-field warning.
- v2 adds optional [`runningFitness`](schemas/overreach.running-fitness.v1.schema.json): the performance selected by the shared app assessment for the proposed
  time goal (or current goal when the candidate is rejected). `day` is `YYYY-MM-DD`; `source` is `race`,
  `timeTrial` or `training`; `distanceMeters` and `seconds` are the observed performance or training equivalence.
  Optional `paceRangeSecondsPerKm` has `fast` and `slow` bounds for training uncertainty. It is absent without
  a time goal or usable estimate. The AI interprets these computed values; it does not fit its own fitness model.
  Example: `{"day":"2027-01-01","source":"timeTrial","distanceMeters":2500,"seconds":720}`.
  Plan input versions 1 and 2 remain readable. Context stays v1 with compatible optional run fields: `kind`
  (`unknown`, `training`, `treadmill`, `race`), `isTimeTrial` (boolean), `elapsedSeconds` (seconds including pauses), and
  `elevationLossMeters` (metres). Omitted fields retain their previous unknown meaning. Time-trial marks are
  applied locally before sharing; no provider identifiers, GPS tracks or additional personal details are added.
- Running warnings (`runHardSessions`, `runHardShare`, `runLongShare`, `runWeeklyIncrease`, `runTaper`,
  `runDurationsMissing`, `runGoalFarBeyond`) are the checks Plan shows (ADR-0061).
- `errors` and `warnings` include a code, field path or affected collection, and an English correction. Warnings
  that apply evidence rules carry the registry key and evidence level. Successful import does not establish safety,
  suitability or progress.
- `current` and `proposed` share the snapshot, importer merge rules and run placement. `changes` reports
  retained entries and completed runs, along with before and after routine and exercise progression prescriptions.
  Logged strength sessions and captured prescriptions are outside the write set. Replaying a plan with stable block
  and routine keys compares against the same entries. An unkeyed block in extend mode appends again, and removing
  an already removed run is an error.
- Strength projections model seven-day block weeks, with minimum, target, maximum and two- or three-session
  scenarios where those frequencies fit. The cursor carries across weeks, starting at the next routine from
  completed history when available. A partial first week models a full quota from that cursor. An open-ended
  block shows four weeks. Optional routines are separate offers and do not advance the rotation or count toward a
  shortage. Availability caps simulated strength slots and checks required run slots after app placement.
  It does not move scheduled runs or guess weekdays for undated strength.
- Strength estimates use the prescribed effort and set count, including planned week adjustments, with
  effective-set filtering and half credit for secondary muscles. Session time includes intra-exercise rests and
  30 seconds per rep-based set, excluding warm-up, transitions and pauses. Timed holds contribute time without
  invented RPE or effective sets. Actual loads and autoregulation depend on the workout.
- Running history uses the 28 days before the as-of day in four seven-day buckets, deduplicating across providers
  and including unmatched recordings. An unsplit recording without a continuity answer leaves continuity unknown.
  Session ceiling warnings use the importer's own 30-day rule. The comparison reports explicit dose in metres
  and seconds with metric coverage counts. Ratios compare a required week's dose to the mean observed weekly dose.
  They are omitted for an incomplete metric or a zero or unavailable baseline. An empty supplied history differs
  from withheld history. Source coverage within the supplied interval and biometric readiness cannot be inferred.

## `overreach.analysis` v1 — Core → AI

A compact, deterministic summary of one `overreach.context`, for a model that should read facts instead of
recomputing them from sessions ([ADR-0055](adr/0055-offline-ai-coaching.md), [#475](https://github.com/droidsam1/overreach/issues/475)).
`AthleteAnalysisBuilder.build(_:asOf:calendar:sharedGroups:)` in `AIExchange` produces it and
`AthleteAnalysisMessage` writes it as JSON with sorted keys, so the same context, day and calendar give the same
bytes. No screen shares it yet; the offline CLI ([#477](https://github.com/droidsam1/overreach/issues/477)) will.
[`examples/overreach.analysis.v1.json`](examples/overreach.analysis.v1.json) is the synthetic reference athlete's
last four weeks, checked byte for byte by `AthleteAnalysisTests`.

**Input and privacy.** The only input is a context after the athlete's selection (`selectingMetrics`). The analysis
never reads repositories, provider payloads, credentials, GPS tracks or the watch's raw records, and it writes no
notes, session names or timestamps. A group the athlete withheld is absent from the analysis as from the context.
`sharedGroups`, when the producer knows the selection, lets `missing` say `notShared` instead of `absent`.

**Calendar.** `asOf` (the context's last day by default) is the last day counted; later records are ignored.
`timeZone` assigns sessions and runs to days from their start instant; daily metrics and check-ins keep the
context's days. Weeks start on `weekStart`, the calendar's first weekday. `weeks` holds the 24 calendar weeks ending
with the one that contains `asOf`, oldest first. `windows` summarise the last 4, 8, 12 and 24 of them.

**Coverage and zeros.** A day is covered when it is inside the context's `period` and not after `asOf`. A week with
no covered day has no counts: it is unknown, not zero. A week with 1–6 covered days (the current week, or one cut by
the period) is `partial`: its counts are shown, but every per-week rate (`Rate`) divides by complete weeks only and
counts `zeroWeeks` among them. A covered week without training, such as a travel week, reports 0.

**Deduplication and pairing.** Runs recorded by two sources are combined with the app's run deduplication (Garmin
preferred); `duplicatesRemoved` counts the dropped copies. Pain answers given on a dropped copy stay with the run; when both copies
have answers, the highest severity and "not settled" win. A watch strength recording that overlaps a logged session
is that session (`watchMatchedSessions`); copies of one recording collapse first. Recordings with no logged session
are `watchUnmatchedRecordings` and never count as sessions, since they have no sets.

**Counts.** `strengthSessions` are logged sessions; `activities` adds runs; `trainingDays` counts distinct days
with either. `planned` holds the active declared block's `requiredStrengthSessions` (its minimum when it gives a range)
and maximum, and the goal's dated runs that week: required and optional separately, each with how many were marked
completed. Rest days and postponed runs are not counted. A block's `runSessions` appear here as the dated runs the
app placed. An optional run or session is never a missed commitment.

**Strength.** Warm-up sets are counted apart; drop and failure sets are working sets. `workingSetsWithRPE` over
`workingSets` is the RPE coverage. Effective sets follow
[`effective-set-threshold`](evidence.md#effective-set-threshold--heuristic): a working set counts unless its RPE is
below 6; `directSets` come from exercises where the muscle is primary (1 each), `fractionalSets` from those where it
is secondary (0.5 each). An exercise missing from the context's `exercises` is `unmapped` and adds no muscle volume.
Estimated one-rep maxes are the app's per-session best ([`e1rm-estimation`](evidence.md#e1rm-estimation--limited));
`status` is the app's one-year assessment from `exerciseTrends`. `sessionLoad` is session RPE × minutes for sessions
with both; its earlier and later values are weekly means of the first and last half of complete weeks (the middle
week is left out when their number is odd).

**Exposures and exclusions.** An exercise's `exposures` are the sessions that rep-based progression (load, reps and
estimated one-rep max) is judged on: those with a standard-execution working or failure set with reps in an entry that counts. Timed and
distance work never appears there; the app progresses it separately, so it shows as `noRepSets` and does not mean the
exercise is not progressed. `excludedSessions` lists the other sessions with working sets of the exercise as `reason`
and `sessions`, so zero exposures is not missing data. It is absent when none are excluded.

| `reason` | Meaning |
|---|---|
| `markedNotCounting` | The session has rep sets, but the context has `countsForProgression: false`: the app left the exercise out, as when it was left unfinished or done on a reduced day or under an effort cap. The context does not say which |
| `differentExecutionStandard` | Rep sets explicitly marked as using a different range or technique. The work remains in volume and history |
| `noRepSets` | No working or failure set with reps, such as timed, distance or drop sets only. Reported whether or not the entry counts |

Each session counts once, so `exposures` plus these counts is the number of sessions with working sets. Their sets
stay in `workingSets` and muscle volume. `status` is still the app's one-year assessment, so `notEnoughData` can come
with exclusions.

**Running.** `distanceMeters` and `longestRunMeters` include walk breaks. `runningDistanceMeters` and
`longestContinuousRunMeters` come only from runs whose watch split running from walking
([`run-walk-progression`](evidence.md#run-walk-progression--heuristic)); `runsWithoutContinuityData` counts the
others, whose distance is not evidence of continuous running.

**Recovery.** One value per day and metric, from Garmin before Apple Health when both report it. HRV keeps RMSSD and
SDNN apart ([`hrv-metric-type`](evidence.md#hrv-metric-type--moderate)). Each `Trend` gives the days with a value,
the window's covered days, the mean and the means of the first and second half of those days. The analysis makes no
readiness judgement.

**Pain.** Counts of runs with and without pain answers, the highest severities, answers not settled by the next
morning and check-ins with localized pain or red flags
([`localized-pain-guidance`](evidence.md#localized-pain-guidance--limited)). It is absent when the athlete withheld
profile data and check-ins. It reports answers, not a diagnosis.

**Missing.** Each window lists what it lacks: `coverage` (uncovered weeks), `rpe`, `sessionLoad`, `muscleMapping`,
`runWalk` and `pain` with the number of records concerned, and `hrv`, `restingHeartRate`, `sleep` and `steps` when the
window has none. `reason` is `notInContext`, `notRecorded`, `notShared` or `absent` (withheld or not recorded).

**Plan.** `plan` repeats the context's goal without its run history, the declared block in force on `asOf` and the
dated runs from `asOf` on. Week adjustments stay in the block as the context gives them.

## `overreach.plan` v2 — AI → app

The user copies the reply format from **Plan → Ask AI → Import the reply → Copy the reply format** into the chat when they want
routines, exercise settings, a multi-week plan, a hybrid goal or planned runs (ADR-0054). The AI answers with one JSON code block. In Overreach, **Import copied reply** reads the clipboard after the user taps it and opens the preview directly; fenced JSON and surrounding prose are accepted. **Import reply file** and **Copy the reply format** remain beside it. Empty, unrelated and unreadable content is explained in the preview with a correction prompt when possible. The app saves nothing until the user confirms.

The **Import plan from clipboard** and **Import plan from file** App Shortcuts open the same review flow and never save. Siri can invoke the clipboard action with “Import plan from clipboard in Overreach”; the shortcuts can also be added to Home Screen, Action Button or Back Tap. The optional **Show reply ready banner when returning to Overreach** setting is off by default. When enabled, returning to the app checks whether the clipboard contains an Overreach plan and shows a banner; tapping it reads the text and opens the preview.
For **Open in**, save the exact JSON object as `overreach-plan.overreach` (plain UTF-8 JSON with no wrapper). `.json` and `.txt` files are also accepted when their top-level `format` starts with `overreach.`; ordinary JSON files are not claimed.
Files must be non-empty UTF-8 and no larger than 1 MiB. To check the system flow, save the example below as
`overreach-plan.overreach`, open it from Files in Overreach and cancel the preview. Open the same content as
`.json`. A fresh preview should appear. Nothing is saved until you tap **Import**.

If a block refers to a routine missing from the file and your library, include that routine in the reply or
use the ID of an existing routine. The preview lists the issues and offers a correction to copy. In
**Settings → Diagnostics**, filter by **Plan preview** to check reading and validation or **Plan import**
to check saving. The journal records fixed outcomes without the file name, routine IDs or plan contents.

```json
{
  "format": "overreach.plan",
  "version": 2,
  "routines": [
    { "id": "upper-a", "name": "Upper A", "focus": "strength",
      "exercises": ["Bench Press (Barbell)", "Bent Over Row (Barbell)"],
      "prescriptions": [
        { "exercise": "Bench Press (Barbell)",
          "scheme": { "type": "rpeBased", "sets": 5, "reps": 3, "targetRPE": 8 } }
      ] }
  ],
  "exerciseSettings": [
    { "exercise": "Bench Press (Barbell)", "focus": "strength",
      "scheme": { "type": "rpeBased", "sets": 4, "reps": 4, "targetRPE": 8 },
      "incrementKg": 2.5, "isMainLift": true }
  ],
  "startDate": "2027-01-04",
  "blocks": [
    { "name": "Strength", "focus": "strength", "weeks": 6, "routines": ["upper-a"] }
  ]
}
```

### Routines

| Field | Content |
|---|---|
| `id` | Stable key chosen by the AI. Importing a routine with the same `id` again updates it. Without an `id`, a routine with the same name is updated. |
| `name` | Required. |
| `focus` | Optional: `strength`, `hypertrophy`, `mixed` or `endurance`. |
| `exercises` | Required. Names in order. They are matched to the catalog by name or alias, ignoring case, accents and extra spaces. |
| `maxDurationMinutes` | Optional session time budget, 1–1440 minutes. Used in the import preview. |
| `prescriptions` | Optional. `exercise` (one of the routine's exercises), `scheme` (as in exercise settings) and optional `restSeconds` (1–900). In sessions started from this routine, that scheme replaces the exercise's own. This is how one lift can be 5 × 3 in a strength block and 3 × 8–12 in a hypertrophy block. The app still sets the load from recent sessions. v2: a hold exercise (e.g. Plank) can give `hold` (`sets` 1–10, `seconds` 1–600) instead of a scheme; it sets the first session, then the hold progression of ADR-0053 takes over. |
| `kind` | v2, optional: `strength` (default), `skill` or `mobility`. Skill and mobility routines usually go in a block's `optionalRoutines`. |
| `skillGoal` | v2, optional, for `kind: "skill"`: `measure` (`holdSeconds`, `reps` or `level`), `target`, and either one `exercise` in the routine or ordered `levels` (exercise names, easiest first). Plan and Today compare logged sets; no logged sets means unknown. |

An `id` taken from the context pack (`routines[].id`) updates that routine.

### Exercise settings

Settings are keyed by `exercise`, and fields left out keep their current value.

- **`focus`:** declares the exercise's focus. If its scheme was the one suggested for the previous focus, it changes
  to the one suggested for the new focus.
- **`scheme`:** replaces the scheme. `sets` must be 1–10, reps 1–50 and `targetRPE` 5–10 (8 if left out).
- **`incrementKg`:** 0–20.
- **`isMainLift`:** `true` or `false`.

### Blocks

`blocks` lists a multi-week plan in order. Each block starts the day after the previous one ends. The first starts
on `startDate` (`YYYY-MM-DD`), or on the day of the import.

| Field | Content |
|---|---|
| `id` | v2, optional. Stable key, exported in `declaredBlocks[].id`. In `extend` mode a block with a known key is updated in place and keeps its start. |
| `name` | Optional, e.g. "Strength". |
| `focus` | Required: `strength`, `hypertrophy`, `mixed` or `endurance`. |
| `weeks` | Required, 1–52. |
| `routines` | Optional. Routine `id`s or names, from this plan or already in the app, in rotation order. |
| `sessionsPerWeek` | Optional, 1–14 (v2: 0–14). Target strength sessions each week; absent = one per routine. v2: 0 is a block without strength, a rest week from lifting, never counted as missed. |
| `minSessionsPerWeek`, `maxSessionsPerWeek` | v2, optional, 0–14, around the target. Only the minimum counts for adherence and missed sessions; once a week reaches the maximum, Train offers the next session the following week. |
| `optionalRoutines` | v2, optional. Routine ids or names kept with the block as extras (skill, mobility, technique). Their sessions are never planned, missed or rescheduled. |
| `strengthWindows` | Optional in the v2 strength-windows revision. Eligible ranges for occurrences of strength routines. See *Strength windows*. |
| `runSessions` | v2, optional; needs the block's `id`. Runs every week of the block without a date: `purpose` (`easy`, `intervals`, `tempo`, `threshold`, `long`), `durationMinutes`, `distanceMeters`, `prescription` (as in `runs`), `required`, `preferredDays` (weekdays to try first, in order), `avoidDayAfterLowerBody` and an optional `id`. See *Run sessions*. |
| `weekAdjustments` | v2, optional. Weeks of the block that differ: `week` (1 to the block's weeks), `setsMultiplier` (0.25–2), `rpeOffset` (−3 to 2) and `runDoseMultiplier` (0.25–2). `rpeOffset` is added to each set's target RPE (5–10) and the load is rescaled to the new effort at the same reps (RIR-based RPE, rounded to the exercise's increment); bodyweight and the assistance of assisted exercises stay. |
| `isDeload` | Optional preview check. When true, the preview compares weekly sets and average RPE with the preceding block. The routines carry the actual reduction. |

- **Saved as declared blocks** in the profile (ADR-0013). Blocks that start before the plan are kept, and declared
  blocks from the plan's start on are replaced. Focus checks treat a matching streak as intentional.
- **Up next.** Train shows the running block's next session, with its week ("Strength · week 2 of 6"). Routines
  rotate: the next one follows the routine of the last session started from the block, so a missed day moves the
  plan back rather than skipping a session. Sessions not started from one of its routines do not move it.
- **Pending strength.** Each block week is seven days counted from the block's start. While the strength target
  is open, Today can offer the next undated routine and Plan shows it with the block week's date range. In the
  hybrid calendar it stays in the upcoming list until a matching strength day is confirmed for that week. Plan
  also counts required undated strength against the Monday-to-Sunday calendar week. If block-week progress has
  already closed the rotation while the calendar week still has required strength remaining, Plan says how many
  sessions still need dates and links to the hybrid calendar; it does not invent a routine or a date. A dated
  required strength entry suppresses this undated count, and optional sessions never count as owed.
- **Follow-up.** Train shows this week's planned and completed sessions, and proposes changes (ADR-0019,
  `docs/evidence.md`): rest while ill, ease back in after a break of 14 days or more, and after two weeks below
  two thirds of the planned sessions, fewer sessions a week and a longer block. The user accepts or ignores each.
  When a session of the running block is due today and not done, the follow-up also reads today's recovery
  assessment, the same one Today shows (ADR-0035): an amber light proposes an easy session, a red one a recovery day
  (a walk or a very easy session, light if lifting), and warning signs, illness or pain skipping it. The proposal
  names the signals and their evidence, is for today only and changes nothing in the stored plan. A green or unknown
  light, missing readings, a finished session or no running block add nothing. An illness keeps its own advice alone.

**Strength windows.** `strengthWindows` entries identify a rotation `routine` by id or name and its 1-based
`occurrence` within a block week. The count resets each week and advances when that routine is completed.
`startDay` and `endDay` are inclusive offsets from the start of the week (0 through 6, in order). For a block
starting Monday, `3` through `5` means Thursday through Saturday. Omit `week` to apply the window every week.
Specify a 1-based week within the block to override the recurring window for that occurrence in that week.

The importer checks bounds, routine membership, occurrences within the weekly strength target and duplicate
routine/occurrence/week combinations. With no matching window, the next session is eligible all week.
Plan shows the range for the pending session, and Today offers the pending session during its range. The
rotation and manual workout logging remain available. Confirm a date in the calendar to book a session.
Plan revisions preserve completed workouts and confirmed strength dates, including dates outside a revised range.
When revising a block, copy the windows to keep from `declaredBlocks[].strengthWindows`.

### Hybrid goal and planned runs

v2 adds `goal`, `runs` and `mode`. They plan strength and running together, for example 2–3 strength sessions a
week and 0–2 runs towards a pain-free 5 km.

```json
{
  "format": "overreach.plan",
  "version": 2,
  "mode": "extend",
  "goal": { "kind": "hybrid", "priority": "strength",
            "running": { "distanceMeters": 5000, "aimsForPainFree": true } },
  "runs": [
    { "id": "w1-wed", "week": 1, "weekday": "wednesday", "purpose": "easy", "durationMinutes": 20 },
    { "id": "w1-sat", "day": "2027-01-09", "purpose": "long", "durationMinutes": 25 },
    { "id": "w0-sat", "remove": true }
  ]
}
```

**`goal`.** Changes to the training goal; fields left out keep their stored value, and its runs and pain answers
stay. `kind` (`strength`, `hypertrophy`, `general`, `hybrid`) is required when there is no goal yet. `priority`
(`balanced`, `running`, `strength`) and `running` (`distanceMeters` 100–1,000,000, optional `targetSeconds`,
`aimsForPainFree` and `continuous`) need a hybrid goal. `targetDate` is a day; `priorityLifts` are catalog names.

**`runs`.** Each entry is one planned run, as in `athlete.goal.runningSchedule` of the context:

| Field | Content |
|---|---|
| `id` | Optional stable key. An id from `runningSchedule` in the context, or from an earlier import, updates that run. Without one, the day and purpose identify it. |
| `day` | `YYYY-MM-DD`, today or later. Or use `week` and `weekday` instead. |
| `week`, `weekday` | Week 1–104 of the plan and `monday`–`sunday`. Week 1 is the 7 days from the first block's start, or from `startDate` (or the import day) when the plan has no blocks. |
| `purpose` | Required: `easy`, `intervals`, `tempo`, `threshold`, `long`, `race` or `rest`. |
| `durationMinutes`, `distanceMeters` | Optional, 1–1440 min and 1–1,000,000 m, for the whole session with walk breaks, as recorded runs report them. Continuous running is not planned separately; the app grows it inside the session (`run-walk-progression`). |
| `prescription` | Optional `repetitions` (1–100), `recoverySeconds` (1–3600), `intensityBasis` and `intensityTarget` (s/km for `pace`, 1–10 for `heartRateZone` and `perceivedEffort`). |
| `racePriority` | `primary` or `secondary`, for a race. |
| `remove` | `true` with an `id` removes that run. |

Runs need a hybrid goal, stored or set in the same plan. Completed runs cannot be changed or removed.

**Optional runs.** `"required": false` on a run or a run session makes it optional: it shows on its day and counts
when done, but it is never planned in the week's progress, never missed and never moved by the app.

**Run structure.** `prescription` also takes `warmUpMinutes` and `coolDownMinutes` (1–120), and for intervals
`workSeconds` (1–3600) or `workMeters` (1–100,000) per repetition, `recoverySeconds` or `recoveryMeters`, and
`recovery` (`walk`, `jog` or `stand`). Interval lengths need `repetitions`. Run/walk is intervals with
`"recovery": "walk"`; the session's duration and distance still cover all of it, warm-up and cool-down included.

**Run sessions.** A block's `runSessions` are placed by the app once the block's dates are known, every week of the
block, as planned runs (`RunSessionPlacement`). In each week a day that already has a run, or is before today, is
never used; a session with `avoidDayAfterLowerBody` never gets the day after a dated lower-body strength entry. Then
`preferredDays` come first in their order, then days without a run the day before or after, then the earliest day.
The week's `runDoseMultiplier` scales its duration and distance, and the number of `repetitions` of a structured
session (rounded, at least 1; work, recovery, intensity, warm-up and cool-down stay), so a lighter week does not keep
the full interval set. If the fixed warm-up and cool-down still leave the timed structure over the scaled duration,
repetitions are dropped until it fits. There are no per-week prescriptions. The preview warns when the warm-up,
repetitions and cool-down of any run add up to more than its `durationMinutes` (timed parts only, 2 minutes of
tolerance) or the repetitions to more than its `distanceMeters` (distance parts only, 200 m). A session that finds no day is left out and the
preview says so. The same reply places its runs on the same days again: the plan's own earlier runs do not block a
day, and runs of it that the athlete completed, moved or postponed stay where they are. Dated `runs` remain for
races, tests and appointments.

**Sending a block again.** A block sent replaces the stored block with that `id` entirely, its `runSessions`
included; the context exports them in `declaredBlocks[].runSessions` so the assistant can copy the ones to keep.
The app places the block's sessions again and removes the future runs of sessions or weeks the reply no longer has;
the preview lists them before the athlete confirms. Completed runs, and runs the athlete moved or postponed, always
stay. Blocks and runs the reply does not send are not touched in `extend` mode.

**Preview.** The preview shows the plan as it will be after confirming, not only the reply: every declared block
that has not ended and every planned run from today on, each marked new, changed, removed or unchanged, with the
counts and whether the reply replaces the plan from a day or adds to it. Re-importing the same reply shows no
changes. When the result is not what the athlete wanted, *Not what you expected?* copies a request for the AI with
their note, that plan as JSON and what it would remove, asking for the whole plan again with `"mode": "replace"`.

**`mode`.**

- `replace` (default, the v1 behaviour): declared blocks from the plan's start are replaced, and planned runs from the
  plan's first run on are replaced. Completed runs, and runs the athlete moved or postponed, stay; the preview lists
  every run it removes. A plan cannot replace a block that has already ended.
- `extend`: blocks with a known `id` are updated in place; the others start after the last declared block ends (or on
  `startDate`, whichever is later). Runs are added or updated by id; besides runs removed by id, only the future
  runs of a sent block that it no longer places are removed (see *Sending a block again*). Importing the same
  reply again changes nothing, so an assistant can add to the plan without restating it. An update that would make a
  block overlap the next one, or change a block that has ended, is refused.

How these fields divide the work between the assistant and the app is in
[the hybrid planning contract](design/ai-hybrid-planning-contract.md).

**Version 1.** The app still reads v1 messages with their v1 meaning; `goal`, `runs`, `mode` and the other v2 fields
in a v1 message are reported as ignored. An app that only knows v1 refuses v2 and asks for an update.

### JSON Schema

The current [v2 strength-windows schema](schemas/v2-routine-variants/overreach.plan.v2.schema.json) is a
draft 2020-12 JSON Schema. Each advertised schema revision is frozen. The
[original v2 path](schemas/overreach.plan.v2.schema.json) remains available for earlier installations.
Use the schema advertised by the recipient installation, even when both schemas say v2. Earlier v2 importers
can ignore `strengthWindows` with a warning.
Version 1 keeps its own: [`schemas/overreach.plan.v1.schema.json`](schemas/overreach.plan.v1.schema.json).

- **In the reply format.** The schema is part of what the user copies into the chat, and the context pack links it
  in `imports`.
- **No extra fields.** It has types, required fields, allowed values and ranges, and `additionalProperties: false`.
- **Guidance in chat apps.** Chat apps cannot enforce a schema, so the app still validates everything. A test keeps
  the schema, the published file and the app's validation identical.
- **Agent validator.** The offline [`package-plan` CLI and fallback instructions](coaching-cli.md#package-a-standalone-plan)
  validate drafts and create the `.overreach` file. Context pack `imports[].validationGuide` links to the same guide.

### Validation

- **All or nothing.** Any problem blocks the whole import, so a plan is never half-applied. Examples are an unknown
  exercise (the closest catalog name is suggested), an empty or unnamed routine, a repeated `id`, or a value out of
  range.
- **Correction.** The app writes a correction in English for the user to paste back into the chat. Each point
  names the field path (`exerciseSettings[0].scheme.sets is 30; expected 1 to 10`). Broken JSON gets its line,
  column, what was expected and the line itself, with hints for trailing commas, curly quotes and truncated text.
- **Workload.** The preview warns when estimated working sets and their rest intervals exceed the routine's time budget.
  It also flags the highest weekly fractional set totals in each block above the app's 20-set guide. It uses the
  routine rotation and the settings that would apply after import. If a marked deload and its preceding block both
  have enough prescription data to estimate workload, the preview flags a deload that reduces neither estimated
  working sets per week nor average set RPE. See `docs/evidence.md` for the duration
  heuristic and volume dose-response.
- **Run length.** The preview applies the Plan screen's single-session ceiling (ADR-0043, `single-session-ceiling`):
  a planned run more than 10% over the longest session of the 30 days before it, counting every recorded run and the
  runs planned earlier, is flagged. A duration is converted with the recent pace. It never blocks the import.

- **Ignored fields.** Fields the format does not have, or that the scheme type does not use (e.g. `reps` in a
  double progression), are listed as warnings. They do not block the import, and the correction can ask the AI to
  remove them.
- **Versions.** A newer version is refused with a request to update the app. Every version documented here stays
  readable.

### Temporary routine variants (v2 routine-variants revision)

A block's `weekAdjustments[]` can contain optional `routineVariants`, scoped to that block week and routine.
Each variant requires `routine` (a routine key, UUID or name in the block), `reason` (`deload`,
`returnAfterDeload` or `returnAfterBreak`) and a nonempty `exercises` array. Each entry requires an exercise
catalog name belonging to the routine and at least one change: `workingSets` (integer 1–20), `reps` (integer
1–100), `targetRPE` (number 5–10), or `omitted: true`. Omission cannot accompany targets. Timed exercises
accept only working sets or omission. Other targets inherit the base routine. Duplicate routines or exercises,
unknown references, invalid bounds, and an empty resulting workout block import.

```json
{"week": 4, "routineVariants": [{"routine": "lower-b", "reason": "returnAfterDeload", "exercises": [
  {"exercise": "Squat (Barbell)", "workingSets": 2, "reps": 5, "targetRPE": 6},
  {"exercise": "Calf Raise (Standing)", "omitted": true}
]}]}
```

Train previews original and adapted targets and omissions, then starts the same prepared sets. A selected
variant replaces generic strength week adjustments and accepted reactive deload reductions for that session;
day-level caps still apply last. Loads use the existing reps/RIR model and equipment increments; unloaded
exercises stay unloaded and assistance stays unchanged. Drafts retain the chosen dose across resume and date
changes. Routine identity, rotation, bookings and completed history remain intact. Actual work contributes to
history and load; intentionally reduced work does not advance progression or create stalls on its own. The
base routine resumes when the scoped week ends. Reimport updates the same block without creating a routine copy.

Planned return weeks can follow a deload or a known vacation without reaching the detected-break threshold.
No automatic ramp is inferred. A detected strength break offers an optional one-RPE-lower starting session,
labelled as a heuristic, except in a deload or reduced planned week; illness remains symptom-led. These controls do not establish a validated return dose.
See [ADR-0064](adr/0064-temporary-strength-routine-variants.md). V1 and earlier v2 plans remain readable.

## App-only paired sets

Plan versions 1 and 2 prescribe serial exercises. Pairing is edited in Train and is not part of this wire
contract or the context pack's logger metadata. A plan with `pairs`, `groups`, `supersets` or pair IDs is rejected
rather than imported with serial rest. Replacing an existing paired routine is blocked: explicitly unpair it in
Train first, or import a separately named routine. Existing serial plans remain readable. Changing this requires
a new plan version with pair wire types, schema and template; see ADR-0067. Backup v7 preserves all pair settings.
