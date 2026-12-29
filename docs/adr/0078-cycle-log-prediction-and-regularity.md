# 0078 — Cycle log, next-period prediction and regularity

- **Status:** Proposed
- **Date:** 2026-12-29

## Context

Female athletes ask for cycle tracking: when the next period starts, which phase they are in and how regular
they are. ADR-0009 reads flow from Apple Health plus a manual "period started today" entry, estimates coarse
windows and says the app is not a cycle tracker. In the code, the manual entry was never built and
`CycleSymptoms` is not used, so a person without another tracking app gets nothing.

Dates alone cannot confirm a hormonal phase or ovulation. Cycle length varies within and between people. A
simple median of past cycles predicts the next start about as well as learned models until the cycle runs long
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
   the log.
3. **Every prediction is scored** when the period arrives, on the device. The screen shows the recent error. From
   6 scored predictions, if 3 or fewer of the last 6 held the real start, the range is widened by half until 4 of
   the last 6 do.
4. **Phases stay estimates** and are labelled as such, with the method: dates, LH test or wrist temperature.
5. **Ovulation evidence is used only after the fact**, replacing "never estimates ovulation" in ADR-0009 for this
   use (`cycle-retrospective-ovulation`). A positive LH test, applied from 2 days after it, or later a sustained
   wrist-temperature rise, moves the follicular/luteal boundary and refines the next-period range. The app shows
   "luteal phase probably since about <date>". It never shows a fertile window, safe days or a future ovulation
   date, and says it is not for contraception or trying to conceive. Both signals can be wrong, for example with
   PCOS or a cycle without ovulation, and a missing signal is never read as "you did not ovulate". Temperature
   ships only if replaying the athlete's own history shows it does not worsen the next-period error.
6. **Regularity** uses FIGO bleeding parameters: 24–38 days between periods, up to 8 days of bleeding, and
   longest minus shortest cycle up to 9 days (ages 18–25 and 42–45) or 7 days (26–41) (`cycle-regularity`). It
   needs 3 complete cycles. No label under 18, over 45 or with hormonal contraception; with no known age the
   9-day limit applies. The 21–35 day rule stays only as the
   confidence gate of `cycle-phase-estimation`; `menstrual-red-flag` keeps its own thresholds, and a referral is
   never shown next to the word "normal".
7. **Predictions pause** for pregnancy, postpartum and breastfeeding, and are off with hormonal contraception and
   menopause. Bleeding on hormonal contraception is not a period. After a pause, older cycles do not feed the
   prediction and the gap is not a cycle.
8. **Privacy.** The cycle log stays on the device. It is excluded from the automatic backups the app writes to the
   athlete's folder (which may be in iCloud Drive) and from the device's iCloud backup, as required by App Store
   guideline 5.1.3. It is included only in an export the athlete starts, after saying so. Restoring a file without
   cycle data never erases the log. It can be deleted on its own, and goes into reports or Ask AI only with the
   existing opt-in, off by default.

## Consequences

- One more persisted type: the backup format changes and needs a migration (ADR-0018).
- The app owns health data it used to only read, and must keep it deletable.
- A lost phone loses the log unless the athlete exported it or the entries are also in Apple Health.
- Ranges will look wide for irregular cycles. That is the honest answer.
- Perimenopause, PCOS and adolescence get logging and referral notes, not special models.

## References

See `docs/evidence.md`: `cycle-prediction-interval`, `cycle-retrospective-ovulation`, `cycle-regularity`.
