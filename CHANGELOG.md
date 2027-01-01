# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- Mark a working set with a different range of motion while logging or correcting History. It stays in volume and the log, and is excluded from weight progression (#1033).
- The Cycle screen asks whether you missed logging a period after an unusually long cycle, and your answer decides
  whether that cycle counts towards the next-period range (#1162).
- The Cycle screen shows practical notes only when they apply: a warmer day before a period, a race that may fall
  during your period and asking for a ferritin check after heavy bleeding. This phase says to eat enough all month
  (#1114).
- With Include cycle data on (off by default), Ask AI shares your cycle day, estimated phase, regularity and logged
  symptoms, never fertile days or LH tests (#1115).
- With cycle tracking on, Today asks about today's bleeding with one tap, states your period day or next-period
  range, and turns amber for cramps, headache or fatigue you logged, offering to train by effort, do a set less, run
  easy or rest. Missed targets on those days do not count towards a stall. When what you logged calls for care now,
  Today says so and suggests no training (#1143, #1144, #1145, #1146, #1161, #1165).
- The Cycle screen's Your patterns page groups outcomes into difference, probably no meaningful difference and
  cannot tell yet, comparing the days before a period with other days, with the spread and the number of cycles. It
  shows only what two reviews agree on and changes no target (#1156).
- With cycle tracking on, Recovery & Progress has a Cycle screen with the cycle day, estimated phase and next-period
  range, a daily log and a short first set-up. It works without Apple Health (#1130, #1141, #1142).
- The Cycle screen opens a month calendar, with logged periods filled and the predicted range outlined, where you can
  tap a day to log or correct it, and a history of cycle lengths, medians and symptom counts (#1121, #1158).
- In a natural cycle, the Cycle screen has a This phase page: a plain description of each phase, starting on the
  estimated one, what studies show for strength, effort, running and recovery with the level of evidence, and the
  sources. It changes no target (#1108).
- The cycle log can delete all cycle data after a confirmation. Apple Health, settings and existing backups are not
  changed (#1163).
- After a positive LH test, the Cycle screen says which days are likely or may have been fertile, and the calendar
  marks them with a dotted circle and an F. It is not contraception and no day is shown as safe (#1148).
- In a natural cycle, a positive LH test now places the start of the luteal phase 2 days later: the phase, its
  baselines and the next-period range follow it, and the Cycle screen says since about when once the likely fertile
  days have ended (#1110).
- Plan can preview, confirm and undo a temporary one-set change for one exercise in up to four future weeks.
  The original routine stays intact. Backups made now need this version or later (#1021).
- Cycle tracking can be set to Pregnancy or to Postpartum or breastfeeding, which give no phase estimate, and
  choosing peri- or post-menopause asks whether your last period was more than 12 months ago. Backups made now need
  this version or later (#1131).
- Answering "Prefer not to say" for sex keeps the cycle tracking option available (#1124).
- The training profile asks your birth year, if you want to give it (#1160).
- After a strength workout, the report asks (optionally) how hard the session was from 1 to 10, lets you note
  sensations and opens today's check-in for soreness or pain. Reopening a session shows the saved answer.
- An optional daily check-in reminder in Settings, off by default, with the time you choose.
- Server chat (Beta) can ask your model for a plan. The app checks the reply, shows problems and warnings, and imports it only after you review and confirm it (#928).
- Tap a day in Today or Plan to read its planned, optional, completed and missed activities, including recorded rides and swims (#954).
- The week strip shows the run on days that also have a lift (a small badge: done, planned, optional or missed) and has a one-line legend. Plan shows recorded cycling and
  swimming on their days, as Today does.
- Next-set suggestions are recorded with each workout on the iPhone and in backups: what was shown or applied
  automatically and what you did with it. Settings can turn recording off, and can start each new workout with
  automatic adjustment, which stays off until you choose it. Backups made now need this version or later (#844).
- The athlete analysis says how many sessions of each exercise are left out of its progression exposures, and why, so
  a lift done only on reduced days does not read as missing data (#940).
- Compatible MCP clients can query a selected Assistant export and preview plans through the offline CLI (#479).
- Plan offers an editable, dated strength-maintenance dose for running priorities or busy periods, with a before/after
  preview and review context. It preserves recovery and symptom limits and leaves the base routine unchanged (#581).
- Recovery has an optional "Personal observations" detail: what your own past records show after short sleep or
  training, with dates, matched pairs and variation, or why nothing can be compared. It changes no advice (#1016).
- Recovery's weekly sleep explanation compares a shorter week with the preceding four weeks of comparable Garmin
  nights. An optional schedule review previews an editable sleep opportunity before a fixed wake-up, with undo (#585).
- Plan offers continuing the current focus alongside optional calendar variation, respects declared block timing,
  and distinguishes planned low-stress weeks from competition tapers and fatigue-driven deload advice (#580).
- Analytics detects an optional fuelling-pattern cue from at least three sustained recovery signals, with explicit
  reasons and heuristic evidence. Separate menstrual referral flags respect tracking coverage and recorded exclusions;
  neither rule changes training loads (#527).
- Today and Assistant show the optional fuelling cue, reasons, evidence and disclaimer. Settings can hide cues,
  confirm cycle-record coverage and report a concern for clinician referral without training advice. Assistant
  sharing excludes body mass unless explicitly selected (#528).
- Settings offers an optional, read-only Apple Health body-mass trend for recovery context. It compares two
  14-day medians and can be paused for eight weeks during an intentional weight change. Readings stay local
  and are excluded from backups, reports and AI context (#526).
- AI plans can give a strength session an eligible date range within a block week. Preview shows the range before
  import, Plan shows it for pending strength, and an exact date can be confirmed in the calendar (#559).
- AI plans can adapt a named routine for a deload or return week, with working-set, rep and effort targets and
  omitted exercises. Today and Train resolve the same targets, including timed and power exercises. Train previews
  the changes before starting and preserves the chosen session on resume (#567).
- Train starts hypertrophy rest at 2 minutes for known multi-joint exercises and 90 seconds for isolation, with
  an explicit fallback for unknown profiles. Logger previews and AI plan estimates share these adjustable heuristic
  defaults; routine rest and restored timers keep their values (#577).
- Today offers one optional follow-up after newly accepted deload/steadier weeks: proposed dose, logged sets,
  effort coverage and separate runs, with neutral feedback and a recovery review when still unusually tired (#586).
- Train supports optional accessory pairs with editable transition, round and per-exercise recovery rests,
  round-based logging, skip/undo and draft restoration. Duration estimates show uncertainty; backups preserve
  pairs and older backups remain readable. Serial AI plans cannot silently replace paired routines (#582).
- Routine editing offers an optional strength-priority order review with before/after order, explicit protection
  for intentional earlier work, and confirmation before changing the draft (#578).
- Train can preview a shorter workout using explicitly protected exercises and a remaining-time budget. It keeps
  completed work, warm-ups and manual targets, offers confirm/undo across draft recovery, and preserves recovery
  caps without changing the saved routine (#583).
- Train offers Change exercise from Load unavailable, with goal-aware groups, a preview based on the substitute's
  own history and editable calibration. Logged sets remain on the original; changes affect this workout only (#556).
- Today's run details and hourly forecast, and recorded-run weather, show heat context from temperature and
  humidity, labelled as a coaching heuristic with effort advice. Training loads remain unchanged (#529).
- Running goal progress shows training paces from a recent race (or effort guidance without one), how realistic a time
  goal is, and planned runs worth reviewing: intensity mix, long-run share, weekly increase and taper. The AI plan
  evaluation reports the same checks.
- AI plan evaluation includes the app-computed running fitness basis, including marked time trials without a race.
- Plan suggests rechecking your paces when at least three of four recent comparable threshold or interval runs
  were more than 5% slower than prescribed.
- Running goal progress also shows paces from your best recent training efforts, labelled "at least this fast",
  with their evidence level and a reminder that a hard race or time trial gives better paces.
- Plan and AI plan evaluation review the first planned week's running time against the preceding seven days of
  recorded running when enough history is available.
- Without a race in the last 12 weeks, running goal progress suggests a 12-minute time trial (warm-up, flat ground,
  rested, mild weather) and lets you mark a recent run of 10 to 15 minutes as one. A marked run counts like a race for
  training paces. The validity of a 12-minute test for running is not verified.

- Running goal progress shows how pace and average heart rate moved across comparable linked easy runs, with a
  caveat about heat, hills and fatigue and the shared evidence disclaimer.

### Fixed
- Assisted exercises now progress by taking help away, and get easier by adding it (#1187).
- Repeated high effort now lowers strength targets (#1187). When half or more of the sets (two at least) are failed or at least 2 RPE
  above the target, the next session asks for fewer reps or less load (more help on assisted work), also after a
  completed reduced day at the same or a heavier load. Bodyweight, band and assisted exercises get next-set
  suggestions; without added load only the reps go down.
- Today's check-in card leaves once answered, so the other questions below it can show. A button at the top of
  Today edits the check-in.
- Today still asks about the effort and pain of a run when another activity source cannot be read.
- Opening a plan shows a single preview that closes after saving or cancelling. Diagnostics records plan checks
  and saves, and keeps the latest repeated Apple Health permission denial for each operation.
- Changing a setting or your plan on one screen no longer overwrites a change just made on another (#1055).
- A light workout keeps its lighter loads when targets are rebuilt: changing focus or settings, adding or substituting an
  exercise, also after reopening the app (#1073).
- Choosing the original targets on a light day keeps the deload week or planned week adjustment when targets are
  rebuilt, and the deload notice stays (#1077).
- The return-after-break session is no longer offered in a deload week or a planned week with fewer sets or easier
  efforts, where it was harder than the routine itself. In other planned weeks, declining it keeps that week's
  adjustment (#1080).
- The hybrid calendar shows completed lifts and missed assignments using the same rules as the week strip (#952).
- A strength workout recorded by a watch on a day with no planned lift no longer reads as unlogged rest, and the
  Today and Plan week strips and the hybrid calendar show it alike, together with any recorded run (#951).
- Workout labels its strength count as calendar-week progress, while Plan and Recovery & Progress name block weeks
  with their date intervals. Accumulated counts state the latest block week reached, cap adherence per week and keep
  extra sessions visible; a failed history read stays unavailable (#906, #907).
- Today keeps a recorded run and its completed totals visible while ambiguous plan links await review. Safety and
  active-workout actions keep priority, and reviewing the run exposes each possible plan link (#905).
- Train's plan follow-up reads illness answers from the same snapshot as today's readiness, so a second read
  that fails can no longer drop an illness rest proposal (#890).
- Today and Plan recognize matching runs and routine-based lifts completed up to two days early. Moving a run
  onto its recording date also resolves nearby alternatives (#901).
- Today and Plan recognize a compatible easy run on a nearby date, including optional runs done a day early (#629).
- Train previews the actual weekly target and muscle work before reducing strength sessions, labels lost sets
  explicitly and reports unknown inputs instead of promising equal gains. Routines stay unchanged (#579).
- Completed reduced and effort-capped strength sessions are reviewed against their saved adapted targets instead
  of being labelled unfinished. Reports explain the progression exclusion separately and retain real shortfalls
  and effort warnings, including when reopening existing workouts from History (#612).
- Train shows available-load confirmation from the start and separates non-comparable machine weights from
  normal load adjustments, preserving reps and effort and excluding those weights from progression (#557).
- Week re-planning uses the shared residual-fatigue model for moved runs and strength, accounting for routine
  muscle groups and recorded workouts while preserving race and unavailable-day protections (#547).
- The week strip on Today showed a planned run as a strength dumbbell. Today and Plan now draw days the same way: a planned run is a blue runner, a planned lift a violet dumbbell, and today is a ring until it is done.
- Clarified Spanish and Galician labels for back muscles, walking during a run, and the Today screen.
- The run/walk suggestion no longer takes a run without walk-break data as continuous. In a run's pain report you can
  now say whether you ran it all without walking, and that answer counts for a continuous running goal.
- Assisted exercises: a deload week or a plan week's `rpeOffset` no longer changes the assistance, which could make a
  lighter week harder, and the effort cap after a run no longer suggests less assistance than last time.
- Today stops recommending another undated lift once the calendar week or block week reaches its strength target.
  A lift explicitly scheduled for today still has its start button.
  Dated sessions still appear, including optional runs.
- Today, Plan and the hybrid calendar show the same pending strength routine and its block week. Dated runs
  retain their dates and optional labels, and a confirmed strength day appears on its calendar date (#555).
- Today shows HRV readings around a confirmed race in Why. The comparison uses recorded sleep and race intervals.
- Today eases a planned tempo, threshold, interval or long run that asked to avoid the day after leg work when you
  trained your legs hard yesterday: it says why and offers the easy run and a move to another day. Week progress
  counts an undated strength rotation's weekly target next to dated runs, and an optional run is no longer offered a
  move. Regression tests cover optional lifts and runs, rest weeks, sessions on other weekdays than a dated
  schedule, and re-importing or updating a plan with `runSessions`.
- A plan week's `rpeOffset` now changes the planned loads (rescaled from reps and RPE, rounded to the exercise's
  increment), not only the target RPE. A week's `runDoseMultiplier` also scales the repetitions of interval runs, and
  the import preview warns when a run's warm-up, repetitions and cool-down add up to more than its duration or
  distance.

### Changed
- One residual-fatigue model now decides how strength and running affect each other in Today, Plan and AI plan
  checks, based on a new evidence review. Three or more loaded leg sets of 5 reps or fewer now count as a
  heavy leg day everywhere, and importing or evaluating a plan warns about a hard run the day after leg strength.
  Per-muscle recovery curves were dropped from the product definition: the evidence does not support them.
- Today asks for an optional one-tap effort rating after a run. Your CR-10 rating takes precedence over heart rate
  in weekly load, follows the run across sources, and is included in backups (#515).
- The weekly load comparison counts runs as well as lifting and extra walking, each run once across sources, with run
  effort estimated from heart rate. A session without an effort uses your typical effort and the comparison says it
  is partly estimated, instead of disappearing; when too little effort data exists, Trends says why (#505).
- Ask AI shares its file as Markdown with the data and the request, instead of the data alone, and recommends the file
  for reports over 30 KB (#464).
- Train groups routines: "This block" (or "Your rotation" without a plan) first with the next session marked,
  then each upcoming block, then the rest folded under "Other routines". Without a plan, routines not done for six
  weeks fold under "Not used lately". Every routine shows when it was last done (#463).
- A block's optional routines (skill, mobility) from an AI plan show on Today as "Optional: Hip mobility" inside the
  plan card, startable like any routine, never the main recommendation, hidden on rest days and not counted in the
  week. Train marks them "Optional" under "This block" and shows each routine's kind. Skill goals are not part of
  this change.
- Ask AI shows "Copy the reply format" first under "Import the reply", always, next to the paste and file actions (#461).
- Ask AI is a labelled row on the Plan screen, after "View progress", so it is easy to find (#453).
- Pain guidance no longer adds a card to Today: the hero's reason line states it with a link to the full guidance
  under Why, so Today keeps at most four blocks. Sessions open with the same summary card from Today, Plan and History,
  and Plan's Current block is a set of cards that starts with a summary, with the assistant in the toolbar (#441).
- One primary and one secondary button style, one navigation row for Plan and Recovery & Progress, and one
  symbol per concept (strength, run, walk, rest, sleep, history, recovery, plan) across screens and tabs (#440).
- One colour per activity everywhere (strength violet, run blue, walk pink, rest and sleep teal) from a single
  `ActivityPalette`, so a run is no longer green in History. The done hero takes the colour of what was done and a
  mixed day uses a neutral ink; state tones no longer use system colours. The app tint is a neutral ink and the brand
  orange stays in the app icon and onboarding (#437, #438).
- Automatic strength prescriptions now choose rep ranges by exercise profile (#430).
- The daily check-in sheet asks energy, soreness, stress and sleep quality with the same symbol-and-word scales as
  the Today card (energy now uses battery symbols), puts the questions that change the recommendation first, folds
  stress, sleep quality and the note under "More details" and sick or warning signs under "Anything else?", and
  guides pain in steps with the red flags shown only when they matter (#439).
- Today shows at most one prompt: the rotation offer, run pain question and run offer join the same priority rule,
  section hints sit in the link row, link tiles use one neutral tint, Options are cards, and the remaining ad-hoc
  status colours use the shared tones (#405).
- Recovery shows sleep timing variation alongside the number of nights with bed and wake times. Training start
  time variation appears as a descriptive measurement (#349).

### Added
- Today and Plan can suggest changes to the week's schedule after missed training, several low-readiness days or
  illness. Review each change in Plan, then apply it, keep your current plan or undo an applied change (#517).
- Trends can show how overnight Garmin HRV differed after comparable moderate runs, with the number of runs
  and the middle half of observed changes (#509).
- Train can automatically adjust the next untouched working set when enabled for the workout. Each change can be
  undone, and the saved summary shows pilot outcomes for increases and reductions separately (#470).

- The offline `overreach-coach` CLI reads shared context and portable backups, reports athlete history,
  evaluates and compares plans, and exports a checked JSON proposal for manual import.
- Core can dry-run an AI plan against the local snapshot and compare schedules, strength rotations and
  running dose with structured import diagnostics (#476).
- A running goal can require the distance to be run continuously. A 5 km activity with walk breaks no longer
  confirms "a pain-free continuous 5 km", and a run without run/walk data shows "Continuous running not recorded"
  instead of counting as achieved. Set it with "Run it without walk breaks" in the goal editor or `continuous` in an
  AI plan's `goal.running`; the context shares it too.
- AI plans (`overreach.plan` v2) can set a hybrid goal and add, change or remove planned runs next to the strength
  routines and blocks, so one reply plans 2–3 lifting sessions and 0–2 runs a week towards a goal such as a pain-free
  5 km. `"mode": "extend"` adds to the current plan without restating it, and blocks with an `id` are updated in
  place. The import preview lists the goal and every run it adds, changes or removes, keeps completed, moved and
  postponed runs, and applies the single-session ceiling to the new runs. A plan can also give a weekly range of
  strength sessions (only the minimum counts as missed), weeks without strength, optional runs and mobility or
  skill routines that never count as missed, weekly runs without dates that the app places on preferred days and
  away from the day after leg strength, run/walk and interval structure, timed holds, and lighter or harder single
  weeks that workouts apply to sets and effort. A block sent again replaces the stored one, its weekly runs
  included: the context shares them so the assistant can keep them. The preview shows the whole plan after
  importing, marking every block and run as new, changed, removed or unchanged, and can copy a request asking the AI
  to send the whole plan again when it is not what you expected.
  v1 replies still import as before (ADR-0054).
- Train suggests an editable next set from logged effort and missed reps. The workout report flags repeated
  effort differences for individual lifts and across the same routine (#467, #468).
- Workout summaries name the lifts that repeatedly felt harder or easier together, show planned and completed
  sets, and preview an optional routine volume change when both sessions are comparable (#469).
- Today also suggests an easier day on day 3 after a heavy leg session when check-in soreness is 2 or 3 and higher than
  the day before (#411).
- AI context exports and the Markdown report state the days since the last heavy leg session and the last run, and today's check-in soreness (0 to 3), computed by the app in `DayTraining` so the assistant does not count days. They are optional fields of `today.training` that older readers ignore (#413).
- Recovery shows sleep this week: nights with sleep data out of 7, nights under 6 h, usual (median) sleep and, when usual sleep is under 7 h, a short tip to protect sleep in heavier weeks. Only nights with valid data count and the card makes no illness claim (#412).
- Today suggests an easier day when check-in soreness is 2 or 3 and the last heavy leg session was 4 or more days ago (at least 72 h): no hard run, lighter or no leg work, an easy walk, and medical advice if the pain is in a joint or tendon or does not settle. The readiness colour does not change; the threshold is `LowerBodyLoad.Settings.lingeringSorenessDays` (#411).
- The daily check-in can record one localized pain or soreness area: nine zones with a side, spread or one spot, dull,
  sharp, tingling or swollen, follow-ups for severity, settling overnight, morning stiffness and worsening, and red
  flags. Today shows conservative guidance (train around it, change the exercise and see a clinician, or see a
  clinician first; running pauses for lower-limb pain) with an evidence disclaimer. It never changes the readiness
  light. Ask AI shares the report, the guidance and each run's pain answers, and has a "Review my pain or soreness"
  request (#415, ADR-0051, ADR-0052).
- The check-in asks what may explain an HRV or resting HR deviation (alcohol last night, late or heavy meal, heat,
  travel, poor night, none of these). The answer shows beside the reading as what you reported, leaves the light
  unchanged and keeps those days out of the deload recovery-signal count (#414).
- The check-in has optional stress and sleep quality scales (1–5). Stress 4 or 5 counts as the life-stress answer
  for the steadier-week rule, with no weight in the light; the 14-day averages appear in the recovery explanation
  from 5 answers. Both are optional fields that older backups read without them (#416).
- Today's Why names the last heavy leg session and how many days ago it was: when it was 1 to 3 days ago, because soreness after it is expected (keep the day easy or walk), and up to 7 days ago when the check-in says soreness 2 or 3, as a plain fact. `LowerBodyLoad.lastHeavy` finds it with the same rule as the run offer. No claim about injury or illness.
- The exercise catalog shows illustrated thumbnails and three poses in exercise details, with equipment icons
  for exercises without matching artwork. Custom exercises can use any bundled illustration, with suggestions
  based on their names and aliases.
- Backups include imported Garmin activities and daily metrics for offline restore (#324).
- Garmin cycling, indoor rides and swims appear in History and in the weekly activity totals in Trends (#860).
- The History calendar and Today also show Garmin rides and swims, with the same sport icons as the History list (#863).
- Ask AI lets you select health metric groups and preview and confirm the report before sharing (#324).
- AI context exports include usual sleep and training times, timing variations and evidence-linked observations
  when health data sharing is enabled (#348).
- Recovery shows a "Sleep and training times" card from the last 28 days: usual bedtime, wake time and training
  start, and only the observations the timing analysis returns, each with its evidence level. It appears after a
  week of nights or five sessions and never changes load, readiness or the plan (#347).
- Sleep regularity now uses a Sleep Regularity Index built from bed and wake times of consecutive nights (or the
  sleep-midpoint spread when nights have gaps) instead of bedtime spread alone, so shifting wake times count and a
  weekend-only lie-in stays social jetlag (#351).
- AI plan previews show weekly session counts, flag routines over their time budget, and flag blocks with high weekly
  volume. Per-exercise rest intervals from the plan drive the workout timer, and marked deloads are checked against
  the previous block. The next-block request shares the reply template and optional availability with the context. Health data
  and the cycle tracking setting are opt-in (#34).
- Weather has a provider picker: Open-Meteo (no key, account or card; the default for new installs), OpenWeather One
  Call or an OpenWeather free key (3-hour steps, no past-run weather). Each option lists its setup, card, resolution,
  past-run and terms limits, has its own onboarding, links its attribution on Today and History, and switching clears
  the saved forecast but keeps the OpenWeather key. Installs with an OpenWeather key keep it (#372, #373, #374).
- Weather settings show a masked "API key saved" state with Replace key and Disconnect, and a four-step guide to
  getting an OpenWeather key that checks it before saving (#362, #363).
- The Today weather button is grey until weather is set up, then shows a coloured condition icon with the
  temperature, or a progress or warning badge while loading or when the forecast failed (#364).
- The weather forecast is kept between launches, shows "Updated HH:mm" and refreshes on pull without exceeding the
  daily request budget (#365).
- Today can show a local hourly weather forecast and likely dry and sunny periods for running or walks.
- The timing evidence review now covers long-term prevention: exercise hour and disease risk (no preferred time, cohorts
  disagree), weekend-warrior patterns (never a fault), consistent training time (habit, not circadian) and meal timing,
  with a health-lens test in the design note and an ADR-0045 amendment.
- Evidence review of sleep and training timing (zeitgebers): regular sleep, social jetlag, evening exercise and
  exercise phase shifts, with five register entries, ADR-0045 and a design note. `CircadianTiming` computes usual
  bedtime, wake and training times and returns neutral insights; it is not yet shown in the app (#347).
- Recovery & Progress shows observed 1, 5 and 10 km running times, recorded strength results and eligible
  estimated 1RM trends for the last 30 or 90 days. Select a chart point or session row to open its source.
  Plan progress, deloads and rest history remain available from Progress.
- Performance cards label recorded results, estimates and time upper bounds and show each with its own chart
  symbol (#333).
- Progress can compare Garmin heart rate during steady running blocks at similar pace and slope. Confirm the
  sensor for each run when its source is unknown, and open the running activities linked from the comparison.
- Today asks how the legs respond to a warm-up after a recent run when the next rotation slot works the legs.
  The answer can keep the session lighter, offer torso or leave the leg session pending.
- Plan shows the pending strength routine and recent recorded runs in the hybrid calendar, marking run days
  without logged strength. Today previews the resulting rotation before a swap or postponement is accepted.
- Today and Recovery & Progress show a one-time hint when a new section becomes available.
- The plan follow-up in Train uses today's recovery assessment, the one Today shows. When a session of the running block is due, an amber light proposes keeping it easy, a red light a recovery day, and warning signs, illness or pain skipping it, naming the signals and their evidence. The proposal is for today only: the stored plan, schedule and weekly targets stay as entered. Green or unavailable readings, a session already done and no running block propose nothing.
- Garmin runs of the last 14 days keep each lap's distance, time, pace, heart rate, cadence and elevation (`RunLap`), fetched from the activity's splits after the activity list: at most 5 more requests per sync, kept in the cache and never asked twice. A Garmin that does not serve the splits leaves the laps empty and the sync unaffected.
- Today suggests a swap or postponement after a recorded run. Accepting saves the change, and a swap starts the
  replacement workout. Keep plan hides the offer for the day. Why explains the run and readiness, and a capped
  workout uses no load increase and stays out of progression checks.
- Analytics decides what a recorded run means for the next leg-heavy session (`RotationAdjustment.suggest`, ADR-0044): keep after an easy run with green readiness, otherwise swap with the first later slot with no (then moderate) leg demand, postpone a day, or keep with no load increase and top sets at RPE 8. A swap never drops a slot or puts two heavy-leg sessions within 48 h; upper-body slots, red readiness and a missing rotation suggest nothing.
- Recorded runs include descent when Garmin or Apple Health supplies it. The next-lift carry-over rule
  uses descent per kilometre, with ascent as a fallback.
- Swaps and one-day postponements of the strength rotation can be recorded (`RotationAdjustment`, ADR-0044), stored in the profile and in backups (older backups load without them). Rotation detection and the projection tolerate a recorded swap or postponement, so Today keeps knowing the rotation; without a record, any change of order or rhythm still drops it.
- Today skips a strength postponement when the destination already has a quality run, long run, race, rest day
  or dated strength assignment (#448).
- Analytics rates how much a recorded run carries over into the next lift (`RunCarryover`, ADR-0044): notable after a hard, long, hilly or unaccustomed run, less than 24 h before the lift, or with soreness or pain that holds; light otherwise; unknown without a duration. Runs without training effect, such as Apple Health runs, are rated on the other criteria.
- Sections appear only when there is data behind them (ADR-0041). Today shows only the rest-day hero and the way to connect a source until a reading or a recorded workout or run exists, then adds the Recovery and History links one by one. Recovery & Progress lists Recovery with a reading, Recent load with a logged session or run and Progress with a goal or a lift trained twice, hides trend charts without points, and says what unlocks them when nothing is available yet.
- Today offers an optional "Good day for an easy run" (with your dog's name when you have one) under the rest
  hero on a rest day of your strength rotation that suits a run, with the run/walk example, a "Not today" button
  that hides it for the rest of the day, also after closing and reopening the app, and "Not today? Thursday also works" when another good day is left. The week strip
  marks those days with a small dot. It never shows on a red light, with symptoms, after a run or session today or
  right after leg work.
- Running: Today asks about pain after any recorded run when your goal is pain-free, with or without a plan: 0–10 during
  and after, and the next day whether it settled by morning. Mild pain (up to 3/10) that settled no longer holds the
  run/walk progression; stronger or unsettled pain does, and two holds in a row step back.
- Plan warns when a dated run is planned more than 10% longer than your longest run of the previous 30 days, the
  single-session spike linked to overuse injuries, and offers to shorten it to that distance. Runs less than 15
  minutes apart count as one, and a run planned by time is converted with your recent pace. It never blocks saving.
- History's run detail shows the watch's split when it has one: running and walking distance and time, the longest
  continuous running stretch, running-only pace, moving time and laps. The context pack (`runs[].runWalk` and
  related optional fields) and the Markdown report share the same values.

- Garmin runs now keep the lap count, moving time and the watch's run/walk detection: running, walking and standing
  distance, time, number of segments, the longest continuous running stretch and cadence, from the activity list
  Overreach already downloads. Running pace can be read without the walk breaks.

- The exercise picker in Train and in the routine editor can create an exercise search does not find. The typed
  name is kept, equipment comes from the name ("barra", "mancuernas"…) and muscles from the most similar exercise,
  so most of the time it is one tap on Add. A name that an exercise already answers to offers that one instead.

- 52 common exercises join the catalog, with Spanish names: barbell lunges, walking and reverse lunges, split
  squats, trap bar and single-leg Romanian deadlifts, push press, landmine press, Nordic curls, hip adduction,
  cable crunches, Pallof press, box jumps, farmer's walks, sled pushes and more.
- The logger can reorder exercises mid-session: long-press an exercise's name (or pick "Reorder exercises" in
  the session options) and the session collapses to names you drag, then Done. Each exercise's menu also has
  Move up and Move down. Sets and typed values move with the exercise.

- Warm-up sets are added from a button under each exercise's sets, next to "Add set": the first tap adds the
  suggested warm-up, later taps add one more warm-up set before the working sets.

- Today asks "With <dog>?" about your latest recent walk, with Yes and No. One tap saves the answer, and the
  app learns the times you usually walk the dog. You can set the dog's name in onboarding and Settings; History comes next.

- The profile can store the dog's name, and the app can now work out which walks to ask "With <dog>?" about:
  every walk at first, then only near the times you usually walk the dog. No screen yet.

- Walks can carry a dog tag. A matcher tags the walks a tracker's movement windows overlap, the athlete's own
  answer always wins, and the tag survives merging the Garmin and Apple Health copies of a walk. No screen yet.

- Recovery & Progress shows 30- and 90-day trends: HRV, resting heart rate and sleep in the Recovery detail,
  weekly strength sets and running distance in Recent load. Each chart names its metric, unit and interval,
  keeps days without a reading as gaps, and has a text summary for VoiceOver. Only readings from the series and
  source of the latest reading are plotted, and a usual-range band appears only when Garmin reports one.

- Recovery & Progress compares completed and planned strength sessions by imported block and week.

- Today compares planned runs with conversational alternatives and accounts for nearby races, quality runs and
  scheduled strength. Keep the session, switch to the easy run or review a clear date for the original run in Plan.

- Plan supports structured run targets, race priority and postponement in the hybrid calendar.
- Plan leads with your next scheduled sessions (tap one to move or change it), the current block and a goal
  summary; goal editing opens from the summary. Recovery periods, lifts to unblock and linked running results moved
  to a Progress section in Recovery & Progress, one tap from Plan's "View progress". A recent break question stays
  in Plan beside the block decision it affects.
- Recovery & Progress has a dedicated Recovery tab for the iPhone navigation trial. Settings opens from the
  gear button on Today, which still links directly to recovery readings.
- History shows Apple Health strength workouts and credits Apple Health when it supplies a copy of a Garmin workout.
- Today asks whether you have felt more stressed than usual before proposing a deload. If you say yes, it offers
  a steadier week (about 75 % of the sets, RPE 8 at most, keep moving) instead of a deload, explains why, and the
  workout logger applies it. The answer stays on your device and out of shared context.
- Review ambiguous Garmin strength matches in History, link or separate workouts, and undo matches from session details.
- Hybrid goals have a Running first, Strength first or Balanced priority in Plan. It is saved with the goal and
  shared in the context export.
- History lets you review competing Garmin and Apple Health run matches, link originals and undo a link.
  Choices persist across syncs and apply in both the list and calendar.
- Recent load in Recovery & Progress shows today's walking and how it compares with your usual day. Today
  keeps walking advice relevant to the day's training.
- The workout logger can fill the open sets of an exercise with last time's weight and reps from its menu, only when
  you choose it; effort and sets already done are left as they are.
- Recovery & Progress opens from Today with "View recovery". It lists HRV, resting heart rate and sleep against
  your usual range, with the source, latest reading, coverage and baseline of each, plus Garmin's estimates and
  the last 7 days of strength, running and everyday movement next to your usual week. Today's metric tiles moved
  there; a failing source or missing data is explained and can be retried.
- Today puts an unfinished workout first and highlights the next useful action when there is no workout to resume.
  Recommendation details, today's metrics and recent training have labeled entry points.
- Plan lists the lifts to unblock: each current stalled lift says since when it stopped progressing, its best set
  and one next step, with the evidence and other options on its detail. Smaller jumps, a rep range or a new rep
  range can be applied to that exercise's settings after confirmation.
- Today gives one main reason for a suggested deload. Open the explanation for all the signals, your last rest
  and recovery history, the changes to your next strength session and the supporting research.
- Today and Plan ask about the latest lighter training periods, with the strength and running activity recorded
  for those dates. Plan offers up to two recent questions and keeps the rest under Older periods.
- Count weeks without recorded training as rest separately for strength and running. After longer breaks, Today
  allows time to rebuild strength training before proposing a deload and suggests an easy return to running (ADR-0037).
- Walking beyond the usual day can contribute to the weekly strength load comparison used for deload advice.
  Today shows walking minutes against the usual day and suggests an easy warm-up after a walking spike if a
  leg session or run is scheduled (ADR-0010).
- Everyday movement counts walks and hikes recorded on a Garmin watch and walks nobody started on a watch, found in
  Apple Health's minute-by-minute steps (at least 10 minutes of steady walking outside any workout). The usual day
  now includes the dog walks and the commute, so only real departures from it stand out (ADR-0010).
- Today compares your steps with your usual day over the last four weeks. A walk or hike from Apple Health that is
  an hour or more above your usual walking is mentioned before leg work or a run, three very quiet days suggest a
  walk, and a red day suggests an easy walk, or keeping your usual dog walks easy (ADR-0010).
- Today leads with the recommended action and its main reasons. The explanation shows how many comparable HRV
  readings were low, what other readings say and where the readings and references came from.
- Today's HRV explanation uses when you actually slept: a run that ends after midnight still counts before last
  night's reading. A recorded run you linked to a planned race is marked as a race, and the explanation shows your
  comparable HRV before and after it (ADR-0034).
- Today asks one optional check-in question about symptoms, fatigue, running pain or unusual stress when the
  answer can inform the session. Editing the response updates today's advice, and the new answers stay local.
- Readiness records every input it read: where it came from, whether it was compared, missing, stale or out of
  range, the reference it was compared with and the outcome. The AI report lists them, and Today says when HRV
  was skipped because a watch stopped syncing or its readings were implausible. Daytime and sleep HRV readings
  are no longer mixed in one baseline, and implausible readings are ignored (ADR-0032).
- Today recognises the order you rotate through your workouts (A, B, C, D, then A again) and bases the easy
  strength option and the deload on the session you have next. Without a plan you can choose the next session, and a
  deload proposal shows each exercise of that session with fewer sets and less load, or a general example.
- Before suggesting a deload, Today asks whether a recent break it could not confirm was a rest; if it was, no new
  deload is suggested. Lighter sessions after a break no longer count as a performance drop.
- After the first session with an exercise, Train repeats it as a starting point and lets you preview and choose
  how to progress (reps, load or a wave); progression then waits for logged effort before advancing.
- Built-in exercises show their Spanish name when the app is in Spanish or Galician; search finds exercises by
  their English or Spanish names, and Strong imports and AI plans that use the Spanish names resolve to them.
- Cycle-aware recovery: with a natural cycle and regular periods in Apple Health, Today compares HRV and resting
  heart rate with the same window (follicular or luteal) of your previous cycles, and the deload signals do the
  same. Until two cycles have data, a low luteal HRV is context and the resting-HR threshold allows for the usual
  rise before a period. Hormonal contraception and menopause keep the overall baseline. The app never estimates
  ovulation or fertility (ADR-0009).
- Assign a routine or strength rest day alongside running in the hybrid calendar.
  On amber days, Today compares a scheduled routine with a lighter option and shows a starting weight when
  recent easy sets support it. With no strength session due, ask for an example with **I want to lift today**.
- The hybrid running calendar supports several dated runs, races and rest days, with optional links to recorded runs.
- Hybrid goals can include a running distance, time or pain-free target and the next planned running day.
- In Plan, linked runs show progress toward a hybrid running goal and can record pain during or after the run.
- Today can use the running goal, recent runs and recovery signals to propose a conversational run or a plan adjustment.
- Today suggests a deload week when your training shows fatigue (stalled lifts, dropping maxes or rising RPE) and
  your recovery has been poor all week (HRV, resting heart rate, sleep or check-ins), with the reasons. Start it
  or postpone it for a week; recovery alone never suggests a deload. During the deload week, workout targets have
  half the sets, about 10 % less load and RPE 7 at most.
- Log a watch-only strength workout from History: the new session starts with the watch's times, and once saved it
  shows the watch's heart rate and load. Apple Watch strength workouts appear too, and a Garmin workout and its
  Apple Health copy count once.
- The AI context adds what the watch recorded during each session (`sessions[].watch`).
- On an amber day, Today can show an optional light strength example alongside the next routine or recent session.
- Today explains low HRV in plain language, puts it alongside measured recovery and recent training, and links to the research.
- Today can offer one optional check-in question about symptoms or unusual stress when HRV stays below your range.
- History lists logged strength sessions, watch-only strength and runs together, with activity and source
  filters. Open any run to see its pace, heart rate and available training metrics.
- Garmin sync revisits the last seven days of activities to pick up workouts uploaded by the watch days later.
- Today shows seven days of completed runs, strength sessions and recovery readings together by local date.
- Today explains gaps in HRV coverage and shows how many comparable readings were low when the trend drops.
- Resume an interrupted workout with its routine, sets, notes and rest timer. Overreach saves the draft on
  the device and opens Train on relaunch so you can resume or discard it.
- History shows Garmin heart rate, training load and training effect on matched strength sessions. Watch-only
  strength workouts appear in the same list with their own read-only details.
- "Learn more" under explanations (ADR-0030): the readiness light, the logger's targets and stall suggestions, the
  plan check and the Plan screen link to the studies behind each rule and to curated plain-language reading
  (Fitness Revolucionario in Spanish), the user's language first. Only readings that agree with the evidence
  register are linked; `scripts/check-reading-links.py` reports dead links.
- Today says which numbers are the devices' estimates: sleep stages, Body Battery, stress and VO2max.
- Plan check (#34, ADR-0019). Train shows this week's planned and completed sessions. When sessions keep being
  missed, it proposes fewer sessions a week (with the same weekly sets, results are about the same) and a longer
  block. After a break of two weeks or more it says to keep the plan and ease back in, and after an "ill"
  check-in, to rest until the symptoms ease. Each proposal says why, with its evidence level, and nothing changes
  until you accept it. Plans can set `sessionsPerWeek` per block.
- Train from a plan (#34, ADR-0019). An AI plan can now include training blocks (`blocks`, `startDate`) and
  sets and reps for an exercise in one routine only (`routines[].prescriptions`), so a lift can be 5 × 3 in a
  strength block and 3 × 8–12 in a hypertrophy block. Train shows "Up next in your plan", with the block and week,
  and starts it in one tap. The engine still sets every load from recent sessions. Routines rotate, so a missed
  day never skips a session. The context pack shows the plan, so the AI can revise it.
- History → Calendar: a month calendar (Monday first) with strength days, runs and a steps ring per day that
  fills against the month's average. It has a legend, month totals (sessions, runs, km run, steps per day) and,
  for a tapped day, its sessions (opening their detail), runs (distance, duration, pace, heart rate) and steps.
  Runs from Garmin and Apple Health are combined and counted once, with training load and training effect shown
  when available. Steps come from Apple Health. The calendar still shows sessions and available runs if one source
  fails. List or calendar is remembered.
- Today reads Apple Health. It shows last night's sleep with deep and REM, HRV, resting heart rate, steps and
  VO2max, each with its 7-day average and where it came from, plus a "Connect Apple Health" button. Runs from
  Health are read too (shown in a later change). Sleep from several sources is merged without counting it twice
  (`HealthAggregation`).
- History → a session → "View summary" reopens its report, compared with the target the engine gave it then.
- An animated first-run tour (welcome, logging, coaching, AI, safety) before the setup. Every page can be skipped,
  it can be swiped, and it respects Reduce Motion.
- "What's new" after an update, with the highlights of every version since the last one seen. New installs do not
  see it, because the tour covers it.
- Backups you can rely on (ADR-0018): Settings warns, with a badge, when your data is only on the iPhone. The
  first-run setup offers "Restore from a backup". After a reinstall, choosing the backup folder offers to restore
  it. A frozen v1 backup in the tests guarantees future versions keep loading today's data, and there is a
  migration step for format changes.
- Session summary after finishing. It shows duration, working sets, volume and effective sets per muscle, and how
  many exercises met their target. Per exercise: above, on or below target with the numbers, effort against plan,
  personal records, a new stall and next time's target. It compares volume with the last session of the same name
  and can be shared with an AI app.
- Log effort as RPE or as reps in reserve (RIR), chosen from "How to log sets". Sets still store RPE, so history,
  targets and the AI context do not change. The guide explains how to rate effort and the common bias of guessing
  about 1 rep too few (`rir-estimation`).
- "Stalled", "Holding" and "Progressing" explain why, with the numbers behind them (best estimated 1RM recently
  against before, missed targets) and the evidence level. Stall suggestions say why they help.
- Finishing with unfinished exercises asks whether they count for progression. Left out, they are saved and shown
  as unfinished in History, but the engine ignores them for targets and stalls. This can be changed later from
  the session editor.
- Settings → Appearance: light, dark or the same as the iPhone (the default).
- Adjust unavailable loads in an active strength workout. Use a selectable load for the session or edit the
  exercise's load increment and see the updated target when you return (#418).

### Fixed
- The hybrid calendar lists completed runs and strength sessions for the week shown in its calendar strip.
- Progress lists each lift once, most trained first, with a source filter when several sources have data. Running best times fall back to the recorded track when laps do not cover the distance, and the heart-rate sensor list shows only runs still to confirm.
- Plan's week now shows recorded runs and logged rest like Today, and a past day with no training counts as a
  rest day in both. The weather provider picker updates as soon as you pick one.
- Settings opens an editable training profile with a Save button for your goal, personal context, walking routine,
  dog name and devices.
- Today's **Recovery** tile switches to the Recovery tab, like History, instead of pushing a copy of it inside Today.
- Editing a finished session now lets you add, change and clear each exercise's notes.
- Today asks "With your dog?" after a recent recorded run when your profile includes a dog. Yes and No are saved
  for that run, and you can add or change the answer in its History detail.
- The recovery signals behind a deload proposal judge each of the last 7 days against a full 60-day baseline; without
  cycle tracking the oldest days used a shorter one.
- Current stalls require progression-eligible work in the last 28 days. Today labels stall signals as
  main lifts only when those lifts are marked main.
- A lift is stalled or progressing in the same way in the workout, Plan, Today's deload advice and the AI context:
  all use the settings of the routine the lift was last trained in, and Plan no longer counts exercises left
  unfinished (ADR-0035).
- Today, Plan and the workout count from the same last deload or break. Today no longer says "51 weeks since your
  last deload" when Plan shows one two weeks ago, and proposes no new deload in the week after one. With no deload in
  the history it says how many weeks of training it looked at (ADR-0035).
- Garmin sync counts each activity once when the same activity appears on multiple API pages.
- The progression engine ignored the kind of set: warm-up sets in the history now no longer count for targets,
  stalls or the working weight.

### Changed
- Progress shows imported Strong and Overreach lifting sessions together in one chart per exercise and metric.
- First-run setup asks two things: your goal and your devices, where you also choose how to start (train, import from
  Strong or restore a backup). The sex, cycle and walking questions moved to Today, shown one at a time only when
  the answer would change a recommendation (a cycle question when recovery readings exist and you never answered
  it, a dog question once Health shows walks) and never asked twice; "Later" brings it back tomorrow. Settings →
  Training profile still edits everything.
- The run/walk example for a pain-free goal now keeps the whole session, walking included, within 10% of your
  longest run in the last 30 days, the single-session spike linked to overuse injury in a 5,200-runner cohort. Progress
  lengthens the continuous running stretch (from the watch's run/walk detection when available) and uses your own
  typical walk break. There is no weekly cap: weekly ratios showed no link to injury in that study.
- Today knows your next lifting day without a dated plan: when you repeat the same workouts in a fixed order at a
  steady rhythm (A, B, C, D on alternate days), the rotation is projected onto the calendar and a leg session
  tomorrow keeps today's optional run short. Each rest day is also scored as a running window (best, good, avoid)
  by its leg-heavy neighbours, ready for Today to show. A dated plan still wins.
- For a pain-free running goal, Today shows a small run/walk example in distance blocks (for example "2 km easy ·
  walk 0.5 km · 0.5 km easy"). It starts from your longest recent run without reported pain, adds one small step after
  a run without pain, repeats after pain or a missed fortnight and goes back a step after pain twice in a row. A
  heuristic, not a research finding.
- Reorder exercises in a session by touching one for a moment and dragging without lifting your finger: the session
  folds to compact cards, the others slide out of the way with a light tick, the screen scrolls near its edges, and
  letting go unfolds the sets with the moved exercise in view. Move up / Move down stay in the exercise menu and as
  VoiceOver actions, and Reduce Motion drops the sliding.
- Today is drawn as cards (ADR-0042): a hero with the readiness ring, verdict, one reason, up to three recovery
  signals with their trend and one action; Your week with the seven days and progress; one prompt with a one-tap
  check-in; and tiles for **Why · Options · Recovery · History**. **Why** shows what weighs, a chart or gauge per
  reason and its evidence. After training the hero shows the session totals and records. At the largest text sizes
  the cards stack instead of cutting text, every colour comes with a symbol or word, VoiceOver reads a replaced run
  as "Planned: …", and the ring does not animate with Reduce Motion.
- The Assistant context now says what you already trained today (`today.training`: strength, run and leg load), and
  Plan no longer suggests today for a new run once training or tired legs hold an unplanned one back. Today, the
  Assistant and Plan read one shared answer.
- Today no longer offers an unplanned run after lower-body strength: with leg work today, or a heavy leg session
  yesterday (8 or more working sets, or a set at RPE 9), it says to leave the run for another day and why. A run that
  is in your plan stays, kept short, and a running priority is not changed. The rule is a heuristic from concurrent
  training research, not a recovery clock.
- After you train, Today says so ("You've trained today. Recovery is part of the plan.") instead of recommending
  another session. A lift or a run finished today, from the logger, Apple Health or Garmin, ends the
  recommendation unless the plan has another dated session for the day; **Log another workout** stays one tap away.
- When the advice is to rest, Today's action is **Rest today**: it logs the day as a deliberate rest and
  confirms with "Rest logged. Recovery is training too.", tomorrow's plan when there is one, and an undo.
  History marks the day with a small moon, not as an activity. There is no streak to break.
- Today ends with one row of links: **Why · Other options · Recovery · History**. Reasons, evidence, guidance,
  the deload details and everyday movement moved to **Why this recommendation?**; the optional run and easy
  strength session moved to **Other options**. A test keeps Today to four blocks.
- Under the verdict Today shows at most one question or notice at a time: a failed source, the break
  confirmation, the check-in, connecting Apple Health or Garmin, or the dog walk, in that order. Answering one
  shows the next on the next refresh. Connecting a source stays in Settings.
- Today leads with the readiness verdict, its main reason and one action. Start a strength routine, open the
  run instructions or view Recovery on a rest day. Further reasons are under “Why this recommendation?”.
- Today shows confirmed dog walks separately, with their time, recorded distance and progress against your usual
  daily walks. Easy-walk advice refers to your dog by name when you have entered one.
- The report after finishing a workout leads with every real record of the session, not only the first: a new best
  estimated 1RM, more reps than ever at a load and, new, the most volume ever for a lift in one session. Equal is
  not a record and a lift's first session has nothing to beat. Completing a set now animates its checkmark (not
  with Reduce Motion), and all haptics go through one helper so a setting can turn them off.
- Plan opens with your real progress: "This week: 3 of 4 sessions" (planned strength sessions and runs against
  the ones done) and "Block: week 2 of 5" while a declared block runs, each with a bar. Only linked runs count as
  done, rest days and postponed runs are not counted as missed, and without a plan nothing is shown.
- Today puts the next action first and shows planned training before the detailed recovery explanation.
- The workout logger leads with the first exercise and its sets. "How to log sets" and the session focus moved to
  the session options menu, and the optional warm-up advice now follows the first exercise. Each exercise shows
  what you did last time, with its date, under today's target, completing a set gives a haptic confirmation, and
  the report after finishing leads with "Workout saved to History" and the session's record, when there is one.
- Evidence review of November 2026 (`docs/evidence-review-2026-11.md`):
  - The acute:chronic workload ratio is replaced by this week's load against the usual week (the 3 weeks before),
    uncoupled; it is a weak deload signal and never an injury-risk measure.
  - For people who track a natural cycle, a low HRV is shown as possibly the cycle and does not make the light red
    on its own.
  - Sets count toward weekly volume from RPE 6 (was 7).
  - Red light: "Make it a recovery day" instead of "Rest"; fewer sessions keep "about the same muscle and nearly
    the same strength". Periodisation and walking-no-interference evidence levels lowered to moderate.
- Training and history editing adapt set controls to narrow screens and large text. The rest countdown stays
  compact, with time adjustments available on demand.
- History switches to a daily agenda when the monthly grid needs more room. Today prioritizes available
  recovery data and the Apple Health connection, and gives large metrics a single column.
- Plan leads with what to do next, the AI screen shows the report and reply steps in order, and first-run
  setup can open the Strong import screen directly.
- Easier weight and reps fields while logging. The whole field, unit included, is the tap target. Tapping selects
  the value so typing replaces it. A "Done" button above the keyboard and scrolling hide the keyboard. Values save
  as you type, so marking a set right after typing keeps them.

### Added
- Warm-up sets (evidence: `warm-up-specific`, `warm-up-ramp`). Main lifts and the first exercise for each muscle get
  a ramp to close to today's load with few reps; other exercises get one on demand from their menu. Warm-ups show
  as W, do not start the rest timer and are saved apart. An optional general warm-up is suggested until the
  first set.
- The reply format for AI answers includes a JSON Schema of `overreach.plan` v1, also published in
  `docs/schemas/`. Corrections for the AI now locate broken JSON (line, column, the line itself). Fields the app
  does not use are listed as warnings instead of being dropped silently.
- Bring an AI's answer back (#34, ADR-0017): copy the reply format into ChatGPT or Claude, then paste its answer or
  open it as a file. The app previews the routines and exercise settings it would create or update. A problem such
  as an unknown exercise blocks the import and gives a correction to paste back into the chat. Importing the same
  routine again updates it instead of duplicating it (`overreach.plan` v1).
- Plan → Ask AI (ADR-0017): shares your training as versioned raw data (`overreach.context` v1: sessions with notes,
  exercise settings, routines, goal, trends and health metrics) with ChatGPT, Claude or another chat app, as text or
  as a `.json` file, with an optional first request. The format is documented in `docs/ai-exchange.md`.

### Changed
- The reasons under each target now say what to do today with its numbers (for example "Today: drop to 72.5 kg and
  aim for 8 reps…"), and the RPE menu says how many reps in reserve each value means.
- Long session names wrap in the logger instead of being cut.

### Added
- Notes per exercise and for the whole session while logging, saved with the session and in backups.
- Each exercise in the logger can have its own focus (e.g. bench for strength in a hypertrophy session), from its
  menu. It recomputes the target, keeps sets already done and is remembered for the exercise.
- "How to log sets" in the logger: what to change after a set, the RPE scale and what notes are for.

### Removed
- The seven-day "Recent training and recovery" list on Today: History has the record, and the readiness explanation
  keeps the workouts that matter for today's light.

## [0.1.0] - 2026-11-18

First testable release, sideloaded without TestFlight. See the [tester guide](docs/beta-guide.es.md).

### Changed
- Presentation layer (ADR-0014): screen state, intents and texts move to `<Feature>Presentation` modules in
  `OverreachCore` (Linux-testable); `Feature*` modules only render. `DesignSystem` no longer knows domain types,
  and SwiftLint guards the boundary (no `Analytics` in UI code, no `.filter`/`.sorted` in views).
- `scripts/test-core.sh` / `.ps1` run the core and presentation tests in Docker (same image as CI).

### Added
- App icon, an accent colour for light and dark mode, clearer error messages, empty states for lists and searches,
  and better VoiceOver and large-text support (#21).
- Finished strength sessions are saved to Apple Health (#20), without duplicates when edited, and removed with
  the session (ADR-0016).
- Spanish and Galician (#19): every screen, message and training explanation follows the language chosen for the
  app, and a CI check keeps the translations complete (ADR-0015).
- Optional first-run setup (#18): goal, sex and cycle tracking, walking routine, then import from Strong or start
  from the catalog. Every step can be skipped, it is not shown to existing users or before a restore offer is
  answered, and it can be reopened from Settings → Training profile.
- Rest timer (#16): completing a set starts the suggested rest for the exercise's focus, with ±15 s, skip, the
  evidence behind the suggestion and a local notification when the app is in the background.
- Per-exercise progression settings (#14): from an exercise, choose the scheme and its parameters, load
  increment (including microplates), focus and main lift, with defaults from the focus and equipment. Changes
  update the targets of an open session; sets already logged are kept.
- Routines (#15): create, edit, reorder and delete session templates with a name, focus and exercises from the
  Train tab, start a session from one with targets prefilled by the progression engine, or save a past session
  as a routine from History. Routines are included in backups and follow exercise merges.
- Custom exercises (#17): create them from the Exercises screen with name, other names, equipment and muscles.
  Names already used by another exercise are rejected; custom and imported exercises can be renamed and keep
  their old name for future imports. They appear in the logger and session-editing pickers.
- Exercises screen (Settings → Exercises, #13): imported exercises without muscles listed first with a badge;
  assign primary/secondary muscles and equipment, copy them from similar catalog exercises (name matching
  across Spanish aliases, accents and plurals), or merge into another exercise (history, progression settings
  and the name as alias move to the target).
- Backup and restore (#9): versioned JSON backup into an iCloud Drive folder after every session and when the
  app goes to the background, 14 days of dated copies, manual export, restore from file (merged by id, no
  duplicates) and a restore offer on a fresh install.
- Plan tab: goal (with target date and priority lifts), current block (declared or detected), next-block
  advice, balance findings and the plan for the coming months.
- Train tab: session focus (auto or declared), per-exercise focus and suggested rest; the focus picks the
  default progression scheme.
- Settings: import a Strong CSV with a preview (sessions, sets, new exercises, skipped lines).
- Training focus (strength, hypertrophy, mixed, endurance) declared per block/session/exercise or inferred
  from the sets; focus prescriptions (reps, RPE, %1RM, rest, scheme); balance findings against the goal; block
  suggestions and a plan up to a year ahead (ADR-0013, `docs/design/training-focus.md`).
- SwiftData persistence (`SwiftDataStore`): CloudKit-compatible records storing versioned JSON, built-in
  catalog merged with custom exercises, profile and per-exercise progression settings (ADR-0004).
- Train tab: live session logger with sets prefilled from the progression engine, target reasons with their
  evidence level and stall suggestions; only completed sets are saved.
- History tab: past sessions with sets, tonnage and e1RM per set; swipe to delete.
- Progression engine (`Analytics`): next-session targets for double progression, linear load, rep cycles and
  RPE-based schemes; RPE/RIR load prescription; stall detection with ordered suggestions; deload proposals
  from training signals. Every reason carries its evidence level (`docs/evidence.md`).
- Evidence-first policy for all recommendation logic (ADR-0012) and evidence register (`docs/evidence.md`).
- Domain types: `AthleteProfile` (sex, cycle tracking mode, walking routine), menstrual cycle and daily
  activity types, `EvidenceLevel`/`EvidenceReference`, and `ProfileRepository`, `CycleSource`,
  `ActivitySource` protocols.
- Strong CSV importer (`StrongImport`): header-based columns, `,`/`;` delimiters, warm-up/failure/drop sets,
  durations, kg/lb, stable ids for idempotent re-imports, unknown exercises flagged for muscle mapping.
- Built-in exercise catalog (73 exercises, Strong-style names, Spanish aliases, stable ids).
- Import strategy (ADR-0011) and guide with an AI prompt to convert free-form notes (`docs/import.md`).
- Phase 0 foundation: repository structure, `OverreachCore` and `OverreachKit` packages, XcodeGen app
  target, domain model, first analytics functions with tests, CI, documentation and ADRs.
- Progression engine design (`docs/design/progression-engine.md`).
- Cycle-aware training plan: ADR-0009 and `docs/design/cycle-aware-training.md`.
- Daily activity plan: ADR-0010 and `docs/design/daily-activity.md`.
- Build IPA workflow and guide for installing the app without a Mac (Sideloadly/AltStore).
