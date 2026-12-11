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
| Focus streak | ≥ 4 sessions of hypertrophy/endurance with a strength goal; ≥ 6 of one focus for general/hybrid; not when a declared block matches | periodization |
| No heavy work on priority lift | Strength goal, no strength-focus exposure in 21 days | loading-by-goal |
| Muscle single focus | ≥ 95 % of a muscle's sets in one focus (≥ 4 sets/week), goal ≠ hypertrophy, no declared block | loading-by-goal |
| Low volume | < 4 weekly fractional sets, hypertrophy/general goals | volume-dose-response |

## Blocks

- Inferred: weekly dominant focus, consecutive equal weeks merged.
- Next block: strength goal alternates hypertrophy/mixed (≈ 6 weeks) and strength (≈ 3–6 weeks); stalls on ≥ 2
  lifts bring the switch forward; a target date within 5 weeks triggers a peak. Hypertrophy goal stays on
  hypertrophy up to ~10 weeks, then a short mixed phase. General/hybrid alternate 6 and 4 weeks.
- Plan: template per goal with deload weeks between blocks, up to 52 weeks or the target date (ending with a
  strength block and a taper week).

## Evidence follow-ups (2026-12-11)

Further investigation after #538, tracked by [#576](https://github.com/droidsam1/overreach/issues/576).
This is a plan for later changes; current defaults, stored plans and code are unchanged by the investigation.

### What is actionable

Strong support for a broad training principle does not validate the trigger, exact number or full feature.
Four corrections can be implemented with explicit heuristics; two additions need a design before implementation.

| Work | Current gap on fresh `origin/main` | Decision |
| --- | --- | --- |
| [#577 Exercise-sensitive rest](https://github.com/droidsam1/overreach/issues/577) | `FocusPrescription` supplies the same lower-bound rest by focus to `RestTimerModel` and `PlanWorkload`. | Share one resolver using exercise demand; routine/user overrides win. Exact seconds are heuristics. |
| [#578 Priority-lift order](https://github.com/droidsam1/overreach/issues/578) | Priority lifts and routine order exist; `FocusBalance` checks heavy exposure, not order. | Optional strength-specific review, with no growth claim or blanket compound-first rule. |
| [#579 Fewer sessions and actual dose](https://github.com/droidsam1/overreach/issues/579) | `PlanReviewer.applying(.fewerSessions)` changes session count without redistributing work. | Preview actual dose; distinguish reduced work from volume-equated redistribution. |
| [#580 Continue a productive block](https://github.com/droidsam1/overreach/issues/580) | `BlockAdvisor` proposes switches and template deloads from elapsed weeks. | Offer continuation; distinguish an optional calendar template from detected fatigue. |
| [#581 Maintenance intent](https://github.com/droidsam1/overreach/issues/581) | Low-volume assessment lacks explicit maintenance intent; specialization is a different concept. | Design a user-chosen intent; do not promise a universal minimum dose. |
| [#582 Paired sets](https://github.com/droidsam1/overreach/issues/582) | Routine/draft lists and duration estimates have no first-class pair semantics. | Design optional pairs, rest and compatibility first; no automatic pairing yet. |

These tasks have no prerequisite implementation among themselves. #581 and #582 deliver designs, then open
implementation tasks with GitHub dependencies. Coordinate #579 with #506 (remaining-week re-planning) and #384
(projected muscle balance); neither umbrella is duplicated here. This research creates no new clinical sign-off gate.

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
