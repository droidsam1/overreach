# 0078 — Cycle log, next-period prediction and regularity

- **Status:** Accepted
- **Date:** 2026-12-29

## Context

Female athletes ask for cycle tracking: when the next period starts, which phase they are in and how regular
they are. ADR-0009 reads flow from Apple Health plus a manual "period started today" entry, estimates coarse
windows and says the app is not a cycle tracker. In the code, the manual entry was never built and
`CycleSymptoms` is not used, so a person without another tracking app gets nothing.

Dates alone cannot confirm a hormonal phase or ovulation. Cycle length varies within and between people. A
simple median of past cycles is a sound baseline: a learned model beat it only narrowly at the start of a cycle
(`cycle-prediction-interval`). Software that supports contraception or conception can be a medical device
(EU Regulation 2017/745; 21 CFR 884.5370).

## Decision

1. **The app keeps its own cycle log**, opt-in, replacing the "we do not build a cycle tracker" part of
   ADR-0009 §3. Period days, flow, symptoms and LH test results can be entered by hand and are merged with Apple
   Health by day. A manual entry wins for its day. The app writes nothing about the cycle to Apple Health.
2. **Next period is a date range**, never a single day (`cycle-prediction-interval`). Centre: median of the last
   6 complete cycles. Width: an 80 % interval from the athlete's spread, shrunk towards an age prior while history
   is short. No date before the first complete cycle, and none from age 50. Once the range has passed, the app says
   the period is late, offers to log a missed one, adds "if you could be pregnant, consider a test" and gives no
   new date. A probably missed log is asked about; unanswered, that cycle is left out of the estimate and kept in
   the log. Width and centre are the baseline that the predictive model (see the update below) has to beat.
3. **Every prediction is scored** when the period arrives, on the device. The screen shows the recent error. From
   12 scored predictions, if 6 or fewer of the last 12 held the real start, the range is widened by half until 8 of
   the last 12 do.
4. **Phases stay estimates** and are labelled as such, with the method: dates, LH test or wrist temperature.
5. **Ovulation is estimated**, replacing "never estimates ovulation" in ADR-0009 (`cycle-retrospective-ovulation`).
   A positive LH test, applied from 2 days after it, or later a sustained wrist-temperature rise, moves the
   follicular/luteal boundary and refines the next-period range: "luteal phase probably since about <date>".
   Both signals can be wrong, for example with PCOS or a cycle without ovulation, and a missing signal is never
   read as "you did not ovulate". Temperature ships only if replaying the athlete's own history shows it does not
   worsen the next-period error.
   **A fertile window is shown only from a positive LH test** (`cycle-fertile-window`, limited evidence, shown by the owner's choice): "likely fertile" on that day
   and the next 2; afterwards, "may have been fertile" from 5 days before the test to 2 days after. Temperature and
   dates alone give no window, and there are **no "safe days"**: nothing the app can compute shows that a day is
   infertile. It is labelled an estimate, not medical advice and not contraception, and says other days may also be
   fertile. No window with unknown age, under 18 or from age 50,
   before the first complete cycle, or when recent cycles fall outside 21–42 days; the boundary still moves in these
   cases. For the under-18 limit age is the current year minus the birth year minus 1; for the age-50 limits it is the current
   year minus the birth year. "Outside 21–42 days" means any of the last 6 complete cycles. When positives
   appear on more than 3 days of one cycle or again after a negative, there is no window and no boundary move, and a
   note says PCOS and perimenopause can make these tests misleading. The window is anchored on the cycle's first
   positive, and the luteal note appears once "likely fertile" has ended. Widening any of this needs strong evidence
   for the method used and a new decision.
6. **Regularity** uses FIGO bleeding parameters: 24–38 days between periods, up to 8 days of bleeding, and
   longest minus shortest cycle up to 9 days (ages 18–25 and 42–45) or 7 days (26–41) (`cycle-regularity`). It
   needs 3 complete cycles. No label under 18, over 45 or with hormonal contraception; with no known age the
   9-day limit applies. The 21–35 day rule stays only as the
   confidence gate of `cycle-phase-estimation`; `menstrual-red-flag` keeps its own thresholds, and a referral is
   never shown next to the word "normal".
7. **Predictions pause** for pregnancy, postpartum and breastfeeding, and are off with hormonal contraception and
   menopause. In all these states there is no fertile window and no LH or temperature boundary. Bleeding on hormonal contraception is not a period. After a pause, older cycles do not feed the
   prediction and the gap is not a cycle. After hormonal contraception, the pause ends on the supplied stop day
or today when skipped. A possible withdrawal episode cannot start a cycle; bleeding remains available for referrals.
The seven-day window and one-day gap are heuristics.
8. **Privacy.** The cycle log stays on the device and in the athlete's own backups: it is part of the automatic
   backups and the device backup, so it survives a lost phone, even when the chosen folder is in iCloud Drive.
   Restoring a file without cycle data never erases the log. It can be deleted on its own (older backups keep
   their copy), and goes into reports or Ask AI only with the existing opt-in, off by default.

## Consequences

- One more persisted type: the backup format changes and needs a migration (ADR-0018).
- The app owns health data it used to only read, and must keep it deletable.
- Backups in iCloud hold health data. App Store guideline 5.1.3(ii) forbids storing personal health information
  in iCloud, so revisit this before any App Store submission.
- A fertile window can make the app a medical device under EU Regulation 2017/745 ("control or support of
  conception"); a disclaimer does not settle that. Revisit before distributing the app widely.
- Someone may still read days outside the window as infertile. The screen must say they are not.
- Ranges will look wide for irregular cycles. That is the honest answer.
- Perimenopause, PCOS and adolescence get logging and referral notes, not special models.

## Update 2026-12-29 — predictive distribution

Extends §2 and replaces the earlier 3-of-6 widening rule of §3 (`cycle-prediction-model`).

- **A distribution, not only a range.** For each possible length the model gives a probability, from a small grid
  posterior over her mean and spread with an age prior. A logged length can be an ordinary cycle, a real long cycle
  or one that hides a missed log. It runs on the device, without sampling.
- **It updates every day.** While no period has started, lengths already passed get no probability, so the shown
  range moves forward. This is where published models gain most. The range as of the cycle's first day, recomputed
  from the log, is the one scored (§3), and once today passes its upper end the late-period rule of §2 applies.
- **Widening** (§3) applies to whichever model ships; hits are counted against the range before widening.
- **It ships only if it wins**, against the §2 baseline read as a distribution (Student t, n + 2 degrees of
  freedom, location the median, scale s·√(1 + 1/n), in whole days). Walk-forward, forecasting at day 0 and, while
  no period has started, days 14, 28 and 35, with CRPS averaged per woman over all those forecasts. First the
  baseline with the elapsed-day update (the same distribution, days already passed removed and the rest rescaled)
  must beat the unconditioned one; then the full model must beat whichever of the two would ship. "Beat" means the
  95 % interval of the CRPS difference (bootstrap by woman) is below zero, day-0 80 % coverage is between 77 % and
  86 %, and the day-0 mean absolute error of the predictive median is no more than 0.1 days worse than the median
  of the last 6 cycles.
- **Validation data.** Synthetic cohorts in CI check that the code is correct and calibrated. The decision is taken
  on the Creighton cycle-length corpus (CC BY-NC 3.0), run locally: not committed, not redistributed, and no
  constant is fitted to it. It describes selected regular cycles, so it says nothing about athletes or irregular
  ones.
- The grid, age priors (also for unknown age) and the long-cycle and missed-log weights are fixed, with their
  sources, in the implementing task before the test is run.
- Dochia (MIT) is a useful comparison arm. Its ovulation module and constants are not adopted.

## References

See `docs/evidence.md`: `cycle-prediction-model`, `cycle-prediction-interval`, `cycle-retrospective-ovulation`,
`cycle-fertile-window`, `cycle-regularity`.

## Update 2027-01-01 — stopping hormonal contraception

S4 permits a skippable stop day when returning to a natural cycle. The last active pill, removal day, or
next injection due day ends the pause. The separately stored day identifies a possible withdrawal episode;
its bleeding remains available for referrals. The seven-day window and one-day gap are heuristics.
