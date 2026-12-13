# Garmin Wake S11 — sleep and circadian evidence

Issue: [#608](https://github.com/droidsam1/overreach/issues/608) · Epic: [#597](https://github.com/droidsam1/overreach/issues/597)

Reviewed 2026-12-13. This is a literature review, not a Forerunner 265 or Garmin alarm validation. It does not establish a safe or effective wake time for an individual.

## Search and review record

The review followed ADR-0012 and ADR-0052. On 2026-12-13, searches covered PubMed-indexed records, publisher pages, the AASM/Sleep Research Society and open full text. Search phrases included *sleep inertia review*, *sleep inertia awakening sleep stage*, *smart alarm sleep inertia trial*, *circadian phase DLMO sleep schedule proxy*, *sleep restriction recovery history*, *adult sleep duration consensus*, and *wearable sleep stages polysomnography validation Garmin*. The following syntheses, consensus statements and relevant controlled studies were checked. Full text was read where linked below; otherwise the accessible abstract or indexed record was checked. The search was targeted, not a registered systematic review, and no effect-size meta-analysis was performed.

## Findings

### Sleep inertia and sleep pressure

Sleep inertia is a temporary reduction in alertness and performance after waking. Severity and duration vary with prior sleep loss, circadian phase, task, and person. The review by Hilditch and McHill describes these interacting factors and finds mixed evidence that stage at awakening independently predicts inertia; findings that awakening from slow-wave sleep is worse do not consistently replicate. A fixed early-morning clock time also does not reveal the person's biological night. The older Tassi and Muzet review describes stronger inertia after slow-wave sleep, but later reviews document counterexamples and important context effects. Therefore, a stage-only “light sleep” target is not an established intervention.

The two-process model describes homeostatic sleep pressure increasing during wake and dissipating in sleep, while circadian phase modulates sleep propensity and alertness. Neither a consumer watch's sleep score nor a few recorded sleep durations measure an individual's homeostatic pressure or accumulated “sleep debt.” In a controlled 70-adult study, impairment accumulated across repeated 4-hour sleep-opportunity restriction; one 0–12-hour recovery opportunity had only a slight, short-lived effect on the subsequent restriction period. A recent recovery-sleep review concludes that recovery depends on acute versus chronic loss, outcome, and repeated opportunities; the amount and time needed for full recovery remain unresolved.

### Circadian phase and schedule proxies

Dim-light melatonin onset (DLMO) is a direct, widely used marker of circadian phase, measured under controlled dim-light sampling. Sleep midpoint on free days, chronotype questionnaires, and wearable rest/activity patterns can correlate with phase, but they describe behavior or preference and are proxies. Work and school schedules, shift work, social obligations, travel, light exposure, naps, and prior sleep loss can move observed sleep timing independently of internal phase. Weekend-versus-weekday midpoint differences may describe social schedule mismatch (“social jet lag”); they do not prove circadian misalignment or identify an ideal wake instant. Existing Overreach circadian timing insights already treat these as schedule observations; this review does not justify changing them.

### Minimum sleep and a wake-window guard

The AASM/SRS consensus recommends adults aged 18–60 obtain at least 7 hours regularly for health. It is a population-level regular-sleep recommendation, not an individualized minimum for one night, not a guarantee of adequate sleep, and not a validated wake-alarm cutoff. Individual needs vary; the consensus could not set an upper bound and notes longer sleep may be appropriate for some groups or recovery. A “minimum sleep” guard in any prototype must therefore be an explicit, conservative policy parameter, not inferred from stage, readiness, or a fabricated sleep-debt total. Do not trigger before the athlete's own fixed deadline. The independent native alarm remains at that deadline. Never shorten the sleep opportunity to chase a purportedly better stage.

### Wearable sleep-stage accuracy

Consumer wearables generally detect sleep better than wake and have substantially weaker agreement for individual stages. Validation of the Garmin Forerunner 245 found only 50% four-class epoch agreement with PSG (κ=0.25); a separate Forerunner 945/Polar Ignite study in 49 sleep-clinic patients also found limitations. These are older models, different populations and software, so they cannot quantify Forerunner 265 accuracy. No Forerunner 265 PSG validation was located in this targeted search. Vendor algorithms and firmware may change, and group-level validation does not establish a specific user's nightly stage. Garmin stage labels must not be presented as ground truth or used alone to trigger an early wake.

### Smart-alarm trials

The directly relevant 2024 multimodal bedroom smart-alarm study recruited 29 adults with frequent self-reported inertia; eight were excluded after technical failures. The four-night counterbalanced comparison combined temperature, light and sound, with light partly keyed to a mattress sensor's “light sleep” estimate. Across conditions it found no significant overall difference in vigilance, sleepiness or mood. Exploratory short/long light-exposure and chronotype subgroups had mixed small effects. Sleep efficiency was lower in the intervention condition (83.97% vs 86.65%, p=.042); the study could not isolate the stage-trigger contribution. It is a small, short study of a bedroom system, not a Garmin watch validation. It does not demonstrate that a wearable stage-aware alarm reduces sleep inertia or is reliable as an alarm. A small sleep-laboratory snooze study (10 participants) is also insufficient to support a wake-window policy.

## Conservative product implications (heuristics, not validated rules)

1. Use a user-set fixed wake deadline with an independently configured native backup alarm. If an optional early window is ever explored, make the window explicit and user controlled; do not make an early wake the default or claim an optimal wake instant.
2. Do not wake early from a Garmin sleep-stage label. If hardware experiments later show a dependable alert path, evaluate it only as an optional convenience layered on a fixed deadline, with a no-data and missed-callback fallback.
3. Keep the sleep-opportunity guard independent of stage estimates. The adult 7-hour regular-sleep consensus may be explained as context, but it is not an individual one-night cutoff. Do not infer sleep debt or reduce the user's stated minimum opportunity.
4. Describe schedule regularity or midpoint as observed behavior. Do not call it biological phase, chronotype, or circadian misalignment without a validated assessment; no phase-shifting advice follows from these records.
5. Missing, stale, contradictory, or device-changed data means no stage-based early decision. Never fill gaps by guessing sleep stages.

## Prospective within-person validation protocol

This protocol is a proposal for a later hardware/evidence gate, not evidence that the policy works. Do not run until the hardware feasibility issues establish reliable delivery and safe fallback.

- **Design:** pre-register a randomized, counterbalanced n-of-1 crossover of fixed-deadline waking versus the optional candidate policy. Keep the same required wake deadline and independent backup every night. Do not compare an early wake with additional sleep opportunity being removed from one condition. Use repeated blocks and exclude acclimation nights by a declared rule.
- **Record before analysis:** device model, firmware/app version, sleep-stage algorithm version if available, watch fit/charge, sleep schedule, time zone/DST, detected interval and data coverage, alarm callback/alert timestamp, actual out-of-bed time, backup alarm, and all missed/duplicate alerts. Keep raw exports locally and link a de-identified protocol/results artifact; do not commit personal sleep data.
- **Outcomes:** participant-rated sleepiness/alertness immediately after waking and at fixed intervals (for example 15, 30 and 60 minutes), a short repeatable non-driving task if acceptable, actual sleep opportunity/duration, unwanted early wakes, missed alarms, and battery/native sleep-tracking effects. Record naps, illness, travel, alcohol/caffeine changes and unusual schedule constraints as potential confounders. Do not use Garmin stage as the outcome standard.
- **Analysis:** compare within-person distributions and uncertainty, not just averages; report adherence, missingness and adverse outcomes. Analyze subjective benefit and task performance separately. A single person's result does not generalize to other users or validate stage classification. Stop on any missed deadline alarm, harmful sleep loss, or interference with native tracking.
- **Residual uncertainty:** the literature does not supply a clinically meaningful alertness change, minimum study duration, optimal window, or acceptable false-early-wake rate for this product. Those require a pre-specified product decision and real-device feasibility work (#599–#607), followed by an independently reviewed protocol. No result can establish clinical benefit or guarantee waking.

## Sources checked

- Hilditch CJ, McHill AW. *Sleep inertia: current insights*. Nature and Science of Sleep. 2019;11:155–165. [doi:10.2147/NSS.S188911](https://doi.org/10.2147/NSS.S188911) — review; full text checked.
- Tassi P, Muzet A. *Sleep inertia*. Sleep Medicine Reviews. 2000;4(4):341–353. [doi:10.1053/smrv.2000.0098](https://doi.org/10.1053/smrv.2000.0098) — older review; abstract checked.
- Klerman EB et al. *Keeping an eye on circadian time in clinical research and medicine*. Clinical and Translational Medicine. 2022;12:e1131. [doi:10.1002/ctm2.1131](https://doi.org/10.1002/ctm2.1131) — methods/review; full text checked.
- Banks S et al. *Long-term influence of sleep/wake history on the dynamic neurobehavioural response to sustained sleep restriction*. Journal of Sleep Research. 2024;33:e14117. [doi:10.1111/jsr.14117](https://doi.org/10.1111/jsr.14117) — randomized laboratory dose-response study, 70 healthy adults; full text checked.
- Guzzetti JR, Banks S. *Dynamics of recovery sleep from chronic sleep restriction*. Sleep Advances. 2023;4(1):zpac044. [doi:10.1093/sleepadvances/zpac044](https://doi.org/10.1093/sleepadvances/zpac044) — review; full text checked.
- Watson NF et al. *Recommended amount of sleep for a healthy adult: a joint consensus statement of the AASM and SRS*. Journal of Clinical Sleep Medicine. 2015;11(6):591–592. [doi:10.5664/jcsm.4758](https://doi.org/10.5664/jcsm.4758) — consensus; statement and methodology checked.
- Chinoy ED et al. *Performance of seven consumer sleep-tracking devices compared to polysomnography*. Sleep. 2021;44(5):zsab071. [doi:10.1093/sleep/zsab071](https://doi.org/10.1093/sleep/zsab071) — PSG validation; record/results summary checked.
- Miller DJ et al. *A validation of six wearable devices for estimating sleep, heart rate and heart rate variability in healthy adults*. Sensors. 2022;22(16):6317. [doi:10.3390/s22166317](https://doi.org/10.3390/s22166317) — included Garmin Forerunner 245 Music; abstract and results checked.
- Blume C et al. *Validity of two consumer multisport activity tracker and one accelerometer against polysomnography for measuring sleep parameters and vital data in a laboratory setting in sleep patients*. Sensors. 2022;22(23):9540. [doi:10.3390/s22239540](https://doi.org/10.3390/s22239540) — FR945/Polar, 49 patients; abstract and results checked.
- Baumgartner HM et al. *The efficacy of a multimodal bedroom-based “smart” alarm system on mitigating the effects of sleep inertia*. Clocks & Sleep. 2024;6(1):13. [doi:10.3390/clockssleep6010013](https://doi.org/10.3390/clockssleep6010013) — small crossover study; full text checked.
- Hayashi M et al. *Effects of using a snooze alarm on sleep inertia after morning awakening*. Journal of Physiological Anthropology. 2022;41:43. [doi:10.1186/s40101-022-00317-w](https://doi.org/10.1186/s40101-022-00317-w) — small laboratory component (n=10); abstract/full text record checked.

## Search gaps

No current systematic review or adequately powered trial was found showing that stage-aware consumer alarms improve waking outcomes while preserving sleep opportunity. No independent Forerunner 265 PSG-stage validation or study of a Garmin offline alarm's reliability was found. Evidence on sleep inertia and recovery is not specific to hybrid athletes. These gaps remain open; the proposed n-of-1 method cannot close hardware reliability or population-generalization questions.
