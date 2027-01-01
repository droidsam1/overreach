# Training focus, balance and blocks

Status: core implemented (`Analytics`: `FocusPrescription`, `FocusClassifier`, `FocusBalance`, `BlockAdvisor`).
UI pending (logger shows focus and rest; Plan screen shows blocks; Today/Trends show findings). ADR-0013.

## Focus resolution

exercise setting → session → active declared block → inferred from the sets.

## Default prescriptions

| Focus | Reps | RPE | %1RM | Rest | Default scheme |
| --- | --- | --- | --- | --- | --- |
| Strength | 1–6 | 8 | 80–95 % | 3–5 min | RPE-based 4×4 @ 8 |
| Hypertrophy | 6–15 | 8.5 | 60–85 % | 1.5–3 min | Double progression 3×8–12 @ 8.5 |
| Mixed | 4–10 | 8 | 70–88 % | 2–4 min | Double progression 3×5–8 @ 8 |
| Endurance | 15–30 | 8 | 40–60 % | 0.5–1.5 min | Double progression 2×15–25 @ 8 |

Hypertrophy is similar across a wide loading range when sets end close to failure, so the hypertrophy row is a
practical default, not a requirement. Heavy loads matter for 1RM strength.

## Classification (heuristic)

Set: ≥ 15 reps → endurance; ≤ 6 reps and ≥ 78 % of the recent e1RM → strength (≤ 5 reps if no e1RM); else
hypertrophy. Group (exposure, session, week): majority ≥ 60 %, otherwise mixed.

## Balance findings

| Finding | When | Evidence |
| --- | --- | --- |
| Session/exercise focus mismatch | Declared focus ≠ observed (mixed is compatible with both) | loading-by-goal |
| Focus streak | ≥ 4 sessions of hypertrophy/endurance with a strength goal; ≥ 6 of one focus for general/hybrid; not when a declared block matches | focus-heuristics |
| No heavy work on priority lift | Strength goal, no strength-focus exposure in 21 days | loading-by-goal |
| Muscle single focus | ≥ 95 % of a muscle's sets in one focus (≥ 4 sets/week), goal ≠ hypertrophy, no declared block | focus-heuristics |
| Low volume | < 4 logged weekly fractional sets, hypertrophy/general goals, complete mappings | focus-heuristics |

## Blocks

- Inferred: weekly dominant focus, consecutive equal weeks merged.
- Next block: continuation is offered whenever a current focus is known, conditional on progression and
  recovery. Missing signals never establish either. An optional variation uses the existing 4/6/10-week review
  points; they are coaching heuristics, not deadlines. Stalls prompt a progression review, not proof of fatigue.
- Declared blocks (including AI imports) keep their chosen timing; the draft respects the remaining duration.
  An open-ended declaration continues through the draft horizon. Advice never saves or changes a block.
- Plan: an optional template per goal, up to 52 weeks or the target date. Planned low-stress weeks are labelled
  explicitly and never claim detected fatigue. There is no immediate low-stress week just because a review point
  has passed. A competition taper is labelled separately and bounded by the target date.
- Reactive fatigue advice still comes from the shared deload assessment under ADR-0036, requiring current lift
  and fatigue signals and respecting recent recovery. It is independent of this calendar template.
- Streak/variety findings are goal-review prompts, not evidence that a productive focus must end. Streak
  thresholds carry heuristic evidence. No stored type changed; existing declared and AI-planned blocks,
  deloads, backup decoding and migration remain unchanged.

Usability check: previously, Next presented a dated switch and Coming months called every nil-focus row a
Deload. Now Next leads with conditional continuation alongside optional variation and its reasons; Coming
months labels optional low-stress weeks and competition tapers. Starting a block remains an explicit action.
No replacement calendar is claimed optimal.

## Evidence follow-ups (2026-12-11)

Further investigation after #538, tracked by [#576](https://github.com/droidsam1/overreach/issues/576).
This is a plan for later changes; current defaults, stored plans and code are unchanged by the investigation.

### What is actionable

Strong support for a broad training principle does not validate the trigger, exact number or full feature.
Useful, supported coaching heuristics are eligible for implementation even when no trial validates the exact cutoff.
The tasks below include any needed design/ADR and working behavior; design is not a separate sign-off gate.

| Work | Current gap on fresh `origin/main` | Decision |
| --- | --- | --- |
| [#577 Exercise-sensitive rest](https://github.com/droidsam1/overreach/issues/577) | `FocusPrescription` supplies the same lower-bound rest by focus to `RestTimerModel` and `PlanWorkload`. | Share one resolver using exercise demand; routine/user overrides win. Exact seconds are heuristics. |
| [#578 Priority-lift order](https://github.com/droidsam1/overreach/issues/578) | Priority lifts and routine order exist; `FocusBalance` checks heavy exposure, not order. | Optional strength-specific review, with no growth claim or blanket compound-first rule. |
| [#579 Fewer sessions and actual dose](https://github.com/droidsam1/overreach/issues/579) | `PlanReviewer.applying(.fewerSessions)` changes session count without redistributing work. | Preview actual dose; distinguish reduced work from volume-equated redistribution. |
| [#580 Continue a productive block](https://github.com/droidsam1/overreach/issues/580) | `BlockAdvisor` proposes switches and template deloads from elapsed weeks. | Offer continuation; distinguish an optional calendar template from detected fatigue. |
| [#581 Maintenance intent](https://github.com/droidsam1/overreach/issues/581) | Low-volume assessment lacks explicit maintenance intent; specialization is a different concept. | Implement explicit intent and editable reduced-dose previews; no universal minimum-dose promise. |
| [#582 Paired sets](https://github.com/droidsam1/overreach/issues/582) | Routine/draft lists and duration estimates have no first-class pair semantics. | Implement user-selected pairs, explicit rest and estimates, with optional conservative suggestions. |
| [#583 Short-on-time preview](https://github.com/droidsam1/overreach/issues/583) | Import time budgets and explicit variants exist, but no current-session time-budget proposal. | Protect user-confirmed work and trim later accessories with a reversible preview. |

These tasks have no prerequisite implementation among themselves. #581 and #582 include an ADR for stored
semantics before implementation, within the same task. Coordinate #579 with #506 (remaining-week re-planning)
and #384 (projected muscle balance); neither umbrella is duplicated here.

### Heuristics double-check and starting choices

Rechecked 2026-12-11 after the user requested useful, defensible heuristics as implementation work. The benefit
must be explicit, the exact choice documented and editable, and known exceptions tested. Lack of a trial for an
exact number does not by itself block implementation. These are candidate defaults for the issues, not changes
already shipped by this review.

| Heuristic | Why it is useful and supported | Limits and override |
| --- | --- | --- |
| Hypertrophy rest: 120 s for known multi-joint work, 90 s for known isolation | IUSCA's exercise-dependent guidance supports a practical default (#577). | No optimal-rest claim; explicit routine rest wins; unknown profiles stay explicit. |
| Maintenance preview: roughly half the current sets, rounded up with at least one per retained exercise | Reduced-dose trials and time-poor coaching practice support keeping useful work when normal training does not fit (#581). | Halving sets differs from a trial's volume-load reduction; show weekly dose, keep editable and never compensate by raising effort. |
| Pair antagonist/non-competing accessories where equipment access is practical | Zhang's subgroup findings and time-efficient programming support an optional efficiency choice (#582). | Pair suitability is heuristic; preserve same-exercise recovery and heavy/power priorities, allow immediate unpairing. |
| Protect the first two planned sets of selected priority exercises, trim later accessories | Pritchard's flexible-set programming supports a useful shorter-session option (#583). | Two is a configurable planning floor, not a sufficient-dose claim. Keep completed work/warm-ups; disclose when the budget cannot fit. |
| Continue a productive block instead of requiring a calendar switch | No source validates our exact block lengths (#580). | Planned variation/tapers and fatigue-triggered deloads remain distinct choices. |

Additional double-check: [Tavares 2017](https://pubmed.ncbi.nlm.nih.gov/28316261/) (abstract) found retention after
reduced volume-load in untrained men; [Iversen 2021](https://doi.org/10.1007/s40279-021-01490-1) (relevant volume,
maintenance and time-efficiency sections) supports practical reduced-dose options with population limits.
These complement the later syntheses above; they do not prove personal maintenance or a universally sufficient
set count. No new dose requires clinical sign-off; symptom/recovery restrictions still take precedence.

### Research scope and access

Searched 2026-12-11 across resistance-training prescription, rest, exercise order, volume/frequency, maintenance,
paired sets, range of motion, advanced methods and strength for running economy. Compared outcomes, uncertainty,
training status and what app inputs can actually establish. This was a targeted investigation, not a preregistered
systematic review or a second extraction of every primary trial.

- Syntheses/trials: extended Pelland beyond its abstract to results/limitations in a full-text copy. Read relevant
  results/limitations for Zhang, Cowley, Lyristakis and Mpampoulis; Nunes, Spiering and Varovic were abstract checks.
  The 2026 acute paired-set and longer-muscle-length reviews were search-abstract checks. Older retained references
  were not all independently re-read. Newer preprints found in searches were not used to raise evidence levels.
- Committees: reused the ACSM and IUSCA checks above. No new directly applicable ISSN prescription stand was found;
  NSCA access remained limited to search excerpts. These committees do not validate the proposed algorithms.
- Practitioners: read Pritchard's adaptable-program article and Pritchard/Pak's time-poor article alongside the
  earlier Nuckols/RP checks. Their priority and maintenance suggestions corroborate optional approaches; commercial
  products and coach methods supply no independent validation of exact app thresholds.
- Forums: read the naturalbodybuilding paired-set thread's post and early replies for equipment/space constraints,
  plus the earlier weightroom program review. Both are anecdote. No other thread is claimed as read.
- Professional heuristics: compared committee rest guidance, declared lift priorities, reduced-dose practice and
  paired-set arrangements with current data structures. No source settles a universal rest, maintenance dose,
  redistribution cap or fatigue penalty.

See the [new evidence entries](../evidence.md#further-strength-opportunities-2026-12-11) for source links and
entry-specific uncertainty. Rest, periodization and frequency conclusions also use their existing entries.

### Ideas not promoted to automatic rules

- Always prefer lengthened partials: mean muscle length, partial ROM, fascicle length and regional growth are
  different comparisons/outcomes; the reviewed evidence does not settle a universal winner.
- Prescribe an advanced method because it ranks highest: uncertain network rankings and selected populations
  do not justify a general advantage. Paired sets are proposed for time constraints, not superior gains.
- Calculate personal optimal sets or maximum recoverable volume from pooled curves: group models, short studies
  and uncertain high-volume tails cannot identify an individual's optimum or diagnose fatigue.
- Add volume whenever a stall is detected, or deload at a fixed interval: the initial pass found no validated
  detector or dose. Preserve the separation between lack of progress, fatigue and planned variation.
- Convert running kilometres into leg sets or derive economy gains from watch heart rate: the app already keeps
  these separate. [Llanos-Lagos et al. 2024](https://doi.org/10.1007/s40279-023-01978-y) supports possible economy
  benefits (abstract checked, moderate/low certainty), not a conversion or a personal race-time prediction.

### Low-volume review cues

The four-set cutoff is a coaching review point. The population dose-response has diminishing
returns and does not establish a minimum useful dose for an individual. Logged focus findings
average working sets over the configured window, counting primary sets as one and secondary
sets as half. Missing mappings suppress shortfall cues. Planned rotation estimates are labelled
as plans and respect declared specialization and maintenance scope.
## The Muscle Ladder crosswalk (2026-12-29)

Scope: chapter topics from the [licensed catalogue contents](https://www.perlego.com/book/5391111/the-muscle-ladder-get-jacked-using-science-pdf)
and [Nippard's public book description](https://jeffnippard.com/pages/the-muscle-ladder). The latter describes
flexible plans, technique demonstrations and nutrition guidance. We read the public descriptions and contents,
and the author's public [training overview](https://www.youtube.com/watch?v=71op1DQ2gyo) description.
We did not review the full book or its programs. The applications below are our interpretations of the topics,
not claims about the author's exact prescriptions. Chapter numbers follow the 2024 catalogue.

| Chapter / topic | App decision or limit |
| --- | --- |
| 1 · Framework | Focus is resolved from exercise, session and block settings. The ladder's ordering is a coaching framework, not an app scoring system. |
| 2 · Sustainability | Shorter-session and maintenance previews preserve chosen work and expose the reduced dose. A feasible schedule takes priority over maximizing sets. |
| 3 · Mindset | Today offers choices and respects user decisions. The app does not infer motivation or psychological state from missed sessions. |
| 4 · Technique | Exercise selection and logging cannot assess form or pain from reps. No technique quality score is inferred. |
| 5 · Selection | Exercise profiles influence default rep schemes; explicit prescriptions take precedence. No universal best exercise is ranked. |
| 6 · Effort | Focus prescriptions suggest RPE; progression uses reported effort where required. Failure is optional and exact RPE defaults are heuristics. |
| 7 · Progression | ProgressionTargets compares eligible exposures with targets. Stall advice considers known weekly volume and recovery before suggesting more work. |
| 8 · Volume | Muscle balance uses logged fractional sets and mapping coverage. Review points are heuristics and maintenance intent can suppress increases. |
| 9 · Splits and frequency | Plan reviews the distribution of work and allows fewer sessions with a dose preview. Frequency alone cannot establish equal weekly work. |
| 10 · Load and repetitions | FocusPrescription supplies goal-specific ranges; ExerciseProgressionDefaults varies defaults by profile. Heavy strength practice has a specificity rationale. |
| 11 · Rest | RestPrescription resolves explicit rest first, then focus and exercise profile. Timers are adjustable starting points. |
| 12 · Advanced methods | Paired sets are optional and preserve same-exercise recovery. No general requirement for failure, drop sets or other advanced methods is inferred. |
| 13 · Periodization | BlockAdvisor offers continuation and optional variation; calendar review points and fatigue-driven deloads have distinct meanings. |
| 14 · Nutrition, cardio and supplements | Running and lifting context informs recovery planning. Nutrition and supplement prescriptions are outside the deterministic lifting engine. |
| 15 · Program structure | PlanAnalysis combines declared blocks, inferred history and balance findings. Imported or suggested plans require user acceptance. |

### Research comparison

The [ACSM 2026 overview](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/) supports consistent training,
heavier loads for strength and higher weekly volume for hypertrophy. Its healthy-adult scope limits extrapolation
to individual hybrid athletes. The [IUSCA 2021 position stand](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323)
provides athletic-population guidance on volume, exercise selection, frequency and rest. Neither validates our
exact default ranges or review thresholds. Both allow practical variation.

The [Pelland volume/frequency meta-regression](https://pubmed.ncbi.nlm.nih.gov/41343037/) abstract supports
fractional counting as an analytical approach and finds diminishing returns. The [Robinson effort
meta-regressions](https://pubmed.ncbi.nlm.nih.gov/38970765/) abstract associates closer estimated failure with
hypertrophy, with uncertainty about exact RIR. The [Singer rest review](https://www.frontiersin.org/journals/sports-and-active-living/articles/10.3389/fspor.2024.1429789/full)
finds a small possible advantage for longer rests. These findings do not establish an individual optimum.
The [concurrent-training review](https://link.springer.com/article/10.1007/s40279-021-01587-7) found no clear
average impairment of maximal strength or hypertrophy, with more concern for explosive strength in the same
session. The [ISSN protein stand](https://link.springer.com/article/10.1186/S12970-017-0177-8) discusses protein
intake for exercising people. Neither source supplies a personalized nutrition prescription here.

### Trace and counterexample

PlanModel calls PlanAnalysis.run, which calls FocusBalance.findings with the athlete profile and exposure index.
A strength goal with no recent heavy exposure on a priority lift can produce a review finding. For example,
three weeks of light accessories do not satisfy the heavy-exposure check, even if they provide substantial
muscle volume. Conversely, a hypertrophy goal does not require the same heavy-lift finding. The 21-day window
is a configurable heuristic. PlanAnalysis also calls BlockAdvisor for suggestions, and
WorkoutModel preparation uses focus defaults while DraftExercise.summary resolves rest through
RestPrescription. An explicitly chosen 60-second rest wins over the 120-second multi-joint default, even
though longer rest may help preserve repetitions. The user can change it after reviewing the trade-off.
No stored schema, localization or recommendation behavior changes in this documentation pass.

## Advanced set methods (2027-01-01)

Straight sets remain the default. Choose a method for a specific constraint and review whether
performance and recovery remain acceptable. These options are for healthy adults and do not
establish an individual safe dose. Stop if pain or loss of control occurs.

| Method | Audience and purpose | Setup and fatigue constraints | Logging and comparison |
| --- | --- | --- | --- |
| Drop sets | Experienced lifters seeking time-efficient accessory work | Reduce load after a controlled bout on a stable machine or isolation exercise. Effort can rise quickly; avoid forced reps and heavy unsupported lifts. | Record each load and reps, marking reduced-load bouts as drop sets. They count as working volume but are excluded from strength estimates. Compare the initial straight bout only when conditions match. |
| Rest-pause | Experienced lifters with limited time for a stable accessory | Use brief pauses within a bout and stop before technique deteriorates. Additional bouts can increase fatigue. | Record bouts and pauses in notes where available. There is no dedicated rest-pause kind. Avoid comparing the combined reps with a straight set or treating each mini-bout as an equivalent set. |
| Myo-reps | Experienced lifters exploring compact accessory work | An activation bout followed by short-rest mini-bouts requires careful effort control. Avoid compulsory failure and stop when form changes. Evidence for this named protocol is limited. | Note the activation and mini-bouts separately in the workout record where possible. No dedicated kind or reliable equivalence exists. Keep straight-set comparisons separate. |
| Lengthened partials | Experienced lifters experimenting with an exercise-specific range | Use a controlled, tolerable range with suitable equipment. Avoid forcing depth or working through pain. Evidence varies by exercise and comparator. | Record the changed execution standard when applicable. Compare only like ranges and technique; partial reps cannot be assumed equivalent to full-range reps. |
| Paired sets | Time-limited lifters alternating non-competing accessories | Use available equipment and preserve recovery before repeating each exercise. Pairing can increase perceived exertion. Avoid priority heavy lifts and overlapping muscles. | Use the existing pair and individual set records. Compare each exercise only with similar pairing, rest and execution; allow for changed fatigue. |

### Optional time-saving pilot

Offer the existing user-selected paired-set flow for eligible non-competing accessories only.
The existing eligibility checks exclude priority lifts, overlapping muscle groups and uncertain
profiles. Keep explicit recovery and transition times and show the duration range, including
zero possible saving. Let the athlete decline or unpair. No new automatic technique prescription,
stored set kind or progression rule is introduced here. The other methods remain educational
until their logging and comparison semantics can be represented reliably.

For a short accessory session, a user can alternate a curl and an eligible non-competing
accessory when both stations are available, retaining the prescribed recovery for each.
If the second station is busy or repetitions fall, use straight sets. In a heavy primary
squat session, preserve the planned rest and straight sets. Pairing squats with lunges
would overlap demand and could compromise the priority work even if the clock improves.

### Evidence and limits

The [drop-set meta-analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC10390395/) found
similar growth across methods in a small evidence base. The [2026 acute review](https://pubmed.ncbi.nlm.nih.gov/41920484/)
reports greater perceived exertion and lactate. Neither establishes superior long-term growth.
A [volume-matched trial](https://pubmed.ncbi.nlm.nih.gov/34260860/) found similar hypertrophy
with rest-pause and traditional sets. The [advanced systems review](https://pubmed.ncbi.nlm.nih.gov/41718208/)
found no overall hypertrophy advantage; evidence specific to myo-reps remains uncertain.
The [lengthened training review](https://pubmed.ncbi.nlm.nih.gov/41646176/) describes mixed
findings and measurement limits. A [full versus lengthened-partial trial](https://pubmed.ncbi.nlm.nih.gov/41055237/)
found small between-condition differences. The [superset meta-analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC12011898/)
supports shorter sessions on average, with greater perceived exertion and similar chronic
adaptations. These group results do not guarantee time savings for an individual.
