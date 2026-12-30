# 0079 — Cycle insights and advice

- **Status:** Accepted
- **Date:** 2026-12-29

## Context

Athletes want to know what each phase is like, how it affects strength, effort and running, and what to do.
Group averages do not support it, with low certainty and isolated exceptions: phase effects on strength, power
and VO2max are on average absent to trivial, perceived
exertion in aerobic exercise shows none, and phase-based programmes have no demonstrated advantage (`cycle-guidance-content`).
Symptoms are common and matter for how training feels. Resting heart rate and temperature do rise, and HRV
falls, after ovulation (`cycle-phase-baselines`). Individuals may differ, so the athlete's own history is the
only basis for a personal statement.

## Decision

Three layers, always shown apart. None changes load, volume or rest from the calendar (ADR-0009 §1 stands).

1. **General description** of each phase (period, before ovulation, around ovulation, early luteal, days before
   the period): what often happens, what is and is not known for strength, effort and running, with the evidence
   level (`cycle-guidance-content`). Wording is "some people". No forecast of a bad day.
2. **Her own observations** (`cycle-personal-patterns`). Windows anchored on logged events: bleeding days, the
   5 days before the next period (known afterwards) and the other days; follicular/luteal when LH or temperature
   places the boundary. A short fixed list of outcomes, with one primary outcome
   named in advance per question: RPE at matched load (lifting), heart rate at matched pace (running), resting heart
   rate (recovery) and logged symptom severity. Reps, sleep and HRV are secondary, shown as exploratory and never labelled a difference. It
   reuses the matching and exclusions of the
   [comparable observations specification](../design/readiness-and-hybrid-planning.md#comparable-personal-observations),
   except that the 90-day lookback and the same-phase requirement do not apply, and that cramps and headache do not
   exclude a window (the pain exclusion is for injury and running pain).
   The method is in the update below. It changes no target.
3. **Today's options** come from the symptoms in today's cycle log and from readiness, in any phase (`cycle-symptoms`): keep the plan,
   train by effort, cut sets, swap for an easy run, or rest. The athlete chooses. A target missed on such a day
   does not count towards a stall.

Around those layers:

- **Biomarkers.** The phase-aware baselines stay. A note may say a shift is usual for that part of her cycle. It
  never hides a large or new deviation, illness or a warning sign.
- **Practical notes**, shown only when relevant: heat on a hot day in the likely luteal window, a checklist when a
  race or key session falls inside the predicted bleeding range, iron after heavy bleeding, and eating enough in
  every phase, with the same protein range all month (`cycle-luteal-nutrition`). No supplement or medicine doses.
- **Referral notes** name no condition (`cycle-regularity`):
  - *Seek care now:* soaking a pad or tampon every hour for several hours, heavy bleeding with fainting or
    dizziness, or any bleeding during a recorded pregnancy.
  - *Worth discussing with a doctor:* the `menstrual-red-flag` triggers; bleeding over 8 days, between periods or
    after 12 months without a period; heavy-bleeding signs; period pain that stops daily activities; and, from age 18, two
    consecutive cycles under 24 days.
  - Cycle-length and bleeding-duration triggers do not apply with hormonal contraception, pregnancy or postpartum.
    The urgent message applies in every state.
    With hormonal contraception, bleeding between periods counts only when it is new or persistent.
  - The new notes do not hide training suggestions, except the urgent one.

## Consequences

- The app will not answer "how much weaker will I be next week". It can answer what happened before.
- Personal observations need months of logs; most screens start as general text.
- Every text needs es and gl translations and an adversarial evidence review (ADR-0052).
- Automatic target changes from a personal pattern would need a separate opt-in decision, as in ADR-0058.

## Update 2026-12-29 — how a personal effect is estimated

Replaces the earlier "4 of 4 or all but one of 5–6 cycles" rule, which in simulation missed most real effects,
gained no power after 6 cycles and could report a training block as a cycle effect (`cycle-personal-patterns`).

- **One contrast per cycle.** The primary window is the 5 days before the period against the other non-bleeding
  days; other windows are exploratory and unlabelled. Sessions are first adjusted by a linear fit, without the
  window label, on training-block week (or deload flag), load of the previous 7 days, previous night's sleep (not
  when sleep is the outcome), a linear time trend and, for runs, temperature. No result when the window label's
  variance inflation against those terms exceeds 5.
- **Shrunk estimate** over all n complete cycles with contrasts cᵢ (mean c̄, squared deviations SS), minimum size
  m: s² = (3σ0² + SS)/(n + 2), V = 1/(1/m² + n/s²), μ = V·n·c̄/s². σ0 = her adjusted session standard deviation,
  ignoring labels, times √(1/a + 1/b), with a and b the usual sessions per cycle inside and outside the window.
- **Three results.** *Difference:* |μ| > m and |μ|/√V > 2.69. *Probably no meaningful difference:* probability of
  |effect| < m at least 90 % under N(μ, V). *Cannot tell yet:* everything else.
- **Review points** at 6, 9 and 13 cycles, then every 6. A result is shown only when two consecutive reviews agree,
  so nothing appears before 9 cycles.
- **Gate before shipping:** replay on synthetic histories with correlated noise, gaps, training blocks aligned or
  not with the cycle and fitness drift, plus shuffled and shifted window labels. At most 5 % of no-effect histories
  show any difference, counting all primary outcomes and all reviews up to 39 cycles.
- The screen says how much data there is. Smaller effects may need years, and some will never be separable from
  noise.

## Update 2026-12-29 — today's symptoms can turn the verdict amber

Extends layer 3 and the signals of ADR-0020. Cramps or headache logged today in the cycle log at severity 2 or 3
(of 3; heuristic) is one more signal that turns Today's verdict amber. It never counts towards red, which keeps its
ADR-0020 rule; low energy already counts there. The reason names the symptom, never the phase, and offers training
by effort and the other options. The athlete chooses and can keep the plan, and warning signs keep precedence.

## Injury prevention

Neuromuscular warm-up programmes reduce ACL injuries in female athletes whatever the cycle day. That is a
training feature, not a cycle warning, and belongs to its own task (`neuromuscular-warm-up`).

## References

See `docs/evidence.md`, section "Menstrual cycle".
