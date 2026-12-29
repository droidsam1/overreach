# 0079 — Cycle insights and advice

- **Status:** Accepted
- **Date:** 2026-12-29

## Context

Athletes want to know what each phase is like, how it affects strength, effort and running, and what to do.
Group averages do not support it: phase effects on strength, power and VO2max are absent to trivial, perceived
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
   places the boundary. A short fixed list of outcomes: reps and recorded RPE at matched load, running heart rate
   at matched pace, sleep, resting heart rate, HRV and logged symptoms. It reuses the matching, exclusions and
   abstention of the
   [comparable observations specification](../design/readiness-and-hybrid-planning.md#comparable-personal-observations),
   except that the 90-day lookback and the same-phase requirement do not apply, and with its own floor: at least 4 complete cycles with data in both windows, and a difference above the outcome's
   minimum size, in the same direction, over the last 6 such cycles with at most one disagreeing (all 4 when there are only 4). Before shipping, a replay with shuffled
   window labels must produce any pattern in under 5 % of histories. It shows counts and spread. "No consistent
   difference" is a normal result. It changes no target.
3. **Today's options** come from today's symptoms and readiness, in any phase (`cycle-symptoms`): keep the plan,
   train by effort, cut sets, swap for an easy run, or rest. The athlete chooses. A target missed on such a day
   does not count towards a stall.

Around those layers:

- **Biomarkers.** The phase-aware baselines stay. A note may say a shift is usual for that part of her cycle. It
  never hides a large or new deviation, illness or a warning sign.
- **Practical notes**, shown only when relevant: heat on a hot day in the likely luteal window, a checklist when a
  race or key session falls inside the predicted bleeding range, iron after heavy bleeding, and eating enough in
  every phase (`cycle-luteal-nutrition`). No supplement or medicine doses.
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

## References

See `docs/evidence.md`, section "Menstrual cycle".
