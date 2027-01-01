# Evidence register

Every rule in `Analytics` that recommends, proposes or evaluates something has an entry here (ADR-0012).
Levels: **strong** (meta-analyses / umbrella reviews / position stands built on them), **moderate** (RCTs or
low-certainty syntheses), **limited** (consensus, observational, mechanistic), **heuristic** (coaching default,
configurable). Keys are referenced from code as `EvidenceReference(key:level:)`.

Latest full review: `docs/evidence-review-2026-11.md` (2026-11-20), with open findings and proposed entries.

## Skill goal progression

### `skill-goal-progression` — heuristic

Reviewed 2026-12-13 for #483. Log-based comparisons describe only the chosen exercise, hold time, repetitions or
variation level. They do not measure technical quality, readiness, or future performance. The app has no validated
cutoff for advancing, holding or regressing a skill, so these labels are configurable descriptive heuristics; no
missed optional session is treated as a failed exposure.

1. **Syntheses and trials.** Checked a systematic review and meta-analysis on transfer between dynamic and
   isometric strength: [Task Specificity of Dynamic Resistance Training and Its Transferability to Non-trained
   Isometric Muscle Strength](https://pmc.ncbi.nlm.nih.gov/articles/PMC12296774/), searched through March 2024.
   It supports treating unlike tasks separately, not a skill advancement threshold. Checked the
   [2025 handstand training intervention](https://openurl.ebsco.com/contentitem/gcd%3A186513853?crl=f&id=ebsco%3Agcd%3A186513853&jrnl=22322639&sid=ebsco%3Aplink%3Acrawler-gcd)
   abstract; it does not validate this app's rule.
2. **Committees and coaches.** Checked the FIG [age-group program manual](https://www.gymnastics.sport/site/pages/education/agegroup-pk-manual-e.pdf)
   progression charts. They are sport-specific coaching guidance, not a general validation study.
3. **Rule limit.** No direct evidence found for using a fixed percentage drop or exposure count to infer skill regression.
   Missing data remains unknown; optional sessions do not affect adherence or the progression state.

## Exercise technique cues

### `exercise-technique-cues` - heuristic

Reviewed 2026-12-31 for #1029. The six cue sequences describe conventional setups and optional,
comfortable ranges. They cannot certify form, determine safe loads or prescribe a universal depth.
Stop with pain and seek qualified advice for persistent symptoms.

The [ROM synthesis](https://pubmed.ncbi.nlm.nih.gov/34170576/) supports considering range in training
but does not establish a safe range for an individual. The [muscle-length synthesis](https://pubmed.ncbi.nlm.nih.gov/40570881/)
finds small regional differences and does not justify a universal growth claim. The
[technique review](https://pmc.ncbi.nlm.nih.gov/articles/PMC10801605/) describes limited direct
research on specific positioning cues. Exercise-specific wording remains a coaching heuristic.
No cue predicts hypertrophy or injury prevention.

## Where to look

Before a rule, search in this order (ADR-0012, ADR-0052) and write down what each step found, including nothing:
1. **Syntheses and trials**: umbrella reviews, meta-analyses, systematic reviews, RCTs.
2. **Expert committees and position stands**: ACSM, NSCA, ISSN, ECSS, IOC, BASES, UKSCA, World Athletics and national
   federations.
3. **Elite and world-class coaches and recognised practitioners**, in their books, articles and interviews. Running:
   Daniels, Pfitzinger, Magness, Canova, Hansons, Seiler, Fitzgerald. Strength and hypertrophy: Helms, Schoenfeld,
   Israetel (Renaissance Periodization), Nuckols (Stronger By Science), Tuchscherer (RPE), Zourdos (RIR), Krieger, and
   bodybuilding coaches' published practice. A coach's method is a heuristic, not a finding.
4. **Specialist forums** to find the questions, failure modes and edge cases that trials miss. Running: LetsRun,
   r/AdvancedRunning, Slowtwitch, Strength Running. Strength and bodybuilding: Stronger By Science forum,
   r/weightroom, r/naturalbodybuilding, Elitefts, T-Nation. A forum thread is anecdote.
5. **Professional heuristics** from coaching education and federations (rules of thumb such as set ranges, RIR targets,
   weekly volume landmarks, taper or long-run shares).

Rules for using the last three steps:
- They never raise an evidence level. They can confirm a `heuristic`, show where practice disagrees with the trials, or
  send you back to step 1 with a sharper question.
- Cite the source with a link and the date read. Name a forum thread only if it was read, and say it is anecdote.
- State disagreements between experts and between experts and trials as residual uncertainty; do not pick silently.
- Flag commercial methods (vendor metrics, brand-specific protocols) that have no independent validation.
- The same pass applies to running and to strength and hypertrophy rules. Put sources checked and what changed in the
  PR description and in the entry's `Reviewed` line.

## Strength source pass (2026-12-11)

Read 2026-12-11 for #538. The eight entries below retain their levels and all implemented thresholds.
The sources qualify the rationale; practitioner methods and forum reports do not raise a level.

1. **Syntheses and trials.** Checked Pelland's 2026 volume abstract, Robinson's 2024 proximity-to-failure
   abstract, Singer's 2024 rest synthesis, Moesgaard's 2022 periodization abstract/search summary and Coleman's
   2024 deload trial. Full text was available for Singer and Coleman; do not treat the other checks as full-paper
   appraisal. Existing older references were retained, not all independently re-read. No validated stall detector
   or optimal deload interval was found in the sources checked.
2. **Committees.** Read relevant results and discussion in the ACSM 2026 position stand and IUSCA 2021
   recommendations (including Schoenfeld and Helms). NSCA's 2015 strength-rest table was available only as a
   search excerpt; the PDF could not be opened. Targeted ISSN position-stand searches returned no directly relevant
   prescription stand; no ISSN endorsement of these thresholds is claimed.
3. **Practitioners.** Read [Greg Nuckols on plateaus](https://www.strongerbyscience.com/plateaus-training-intensity/)
   and [RP's volume landmarks](https://rpstrength.com/blogs/articles/training-volume-landmarks-muscle-growth).
   RP sells training products; its landmark scores and progression algorithm have no independent validation
   identified in this pass. Nuckols' discussion is interpretation of research, not a trial of our stall rules.
   No separate Tuchscherer, Krieger or elite-coach interview was read; this is a bounded source check.
4. **Forums.** Read the post and program modifications in this
   [r/weightroom SBS program review](https://www.reddit.com/r/weightroom/comments/1ccu48o/).
   Reduced lower-body sets, scheduled deloads and testing maxima during deloads expose differences in what
   athletes call a deload. These are uncontrolled anecdotes; reported gains or injuries establish no causation.
5. **Professional heuristics.** Compared IUSCA's exercise-dependent rest and volume guidance, NSCA's strength
   rest range, RP's response-based landmarks and Bell's expert-coach Delphi with the defaults in the entries.
   Exact RIR, fractional-set ranges, stall windows, reset sizes and deload timing remain uncertain.

The entry-specific changes and disagreements are recorded in each `Reviewed` line and its preceding rationale.

## Menstrual cycle

### `cycle-phase-performance` — limited (no phase-based rules)
No influence of cycle phase on acute strength or resistance-training adaptations shown by current evidence;
performance possibly trivially lower in the early follicular phase, low-quality evidence; individual approach
recommended. → Cycle used only as context (ADR-0009).
Newer work agrees: no day of the cycle disadvantages eumenorrheic women in strength or power (Blagrove et al.
2020), a 2025 NSCA review finds the case for phase-based periodization lacking, and a phase-periodized pilot gave
no advantage over usual training (Vargas-Molina et al. 2022). Oral contraceptive users show trivially lower
performance than naturally cycling women (Elliott-Sale et al. 2020), not a reason to change loads.
Refs: Colenso-Semple et al. 2023, Front Sports Act Living 5:1054542 (umbrella review); McNulty et al. 2020, Sports
Med 50:1813 (meta-analysis); Blagrove et al. 2020, J Sci Med Sport 23:1220 (meta-analysis); Elliott-Sale et al.
2020, Sports Med 50:1785 (meta-analysis); Vargas-Molina et al. 2022, J Strength Cond Res (pilot RCT).
Reviewed 2026-11-20.

### `cycle-phase-baselines` — moderate (heuristic windows)
Within a natural cycle, wearable signals shift with phase: nocturnal resting HR and skin temperature rise in the
mid and late luteal phase (about +2 to +5 bpm vs the early follicular phase), and time-domain HRV (RMSSD/SDNN) is
3–9 % lower late vs early in the cycle, up to ~16 % RMSSD in the late luteal phase. Sleep metrics do not shift
consistently. A whole-cycle baseline therefore makes normal luteal values look like poor recovery.
→ For people who track a natural cycle and have a confident phase estimate, the HRV and resting-HR signals compare
today with the same phase window (follicular vs luteal) of previous cycles once ≥ 2 cycles have data in that
window; until then a low HRV keeps `hrvMayReflectCycle` and the resting-HR threshold widens by 3 bpm in the luteal
window. Window sizes, the 2-cycle minimum and the 3 bpm widening are labelled heuristics.
Refs: living systematic review of wearable HRV across the cycle, Sports Med 2025, doi 10.1007/s40279-025-02388-y;
Schmalenberger et al. 2019, J Clin Med 8:1946 (meta-analysis); Alzueta et al. 2022, Int J Womens Health 14:491,
doi 10.2147/IJWH.S341917; Goodale et al. 2019, J Med Internet Res 21:e13404. Reviewed 2026-11-20.

### `cycle-phase-estimation` — moderate (limits)
Real-world cycles vary: in 612,613 tracked cycles the mean length was 29.3 days, the follicular phase averaged 16.9
days and the luteal 12.4 days, but the luteal phase still ranged 7–19 days, so "start − 14" is an approximation. Counting days from
the period start cannot verify phase: research best practice needs urinary LH and serum progesterone, and
calendar-only studies are judged low validity.
→ The app estimates only coarse windows from period starts in Health (menstrual, follicular, luteal, late luteal),
never ovulation or fertility from dates (LH tests: `cycle-fertile-window`), with a confidence that drops with few cycles, a cycle-length spread > 7 days, cycles
outside 21–35 days or an overdue period. Low confidence → no phase is used. Refs: Bull et al. 2019, npj Digit Med
2:83; Elliott-Sale et al. 2021, Sports Med 51:843 (methodological recommendations); 2025 audit in J Sports Sci,
doi 10.1080/02640414.2025.2583013. Reviewed 2026-11-20.

### `cycle-symptoms` — limited
Cycle symptoms are common (pooled dysmenorrhoea about 32 %; 74 % of non-users of hormonal contraception in one survey,
where 45 % had at some point refrained from planned training), but which phase and how much varies widely between
people and studies.
→ Symptoms logged on the day offer autoregulation (RPE-based targets), for any phase; the reason names the symptom,
never the phase. Cramps or headache at severity 2–3 of 3 in the cycle log also turns Today amber, never red on its
own; the threshold is our heuristic. Fatigue at 2–3 counts as low energy does (ADR-0020). Heuristic too: a missed
target on such a day does not count towards a stall, and the session options (by effort at RPE 7 or less, one set
less per exercise, easy run, rest) are the athlete's to choose. The cramps and headache reasons say when to seek care
(NHS period pain and headache pages). Refs: Taim et al. 2023, doi 10.1007/s40279-023-01871-8 (systematic review);
Ekenros et al. 2022, doi 10.3389/fphys.2022.954760 (survey); Oester et al. 2024, doi 10.1016/j.jsams.2024.02.012
(scoping review); Bruinvels et al. 2021, doi 10.1136/bjsports-2020-102792.
Reviewed 2026-12-31, adversarially (ADR-0052). Residual uncertainty: the severity cut-off, the amber level, the stall
exclusion and the options are untested in trials.

### `cycle-hormonal-contraception` — limited
Combined oral contraceptives suppress the natural hormone cycle; in the active-pill phase resting HR is higher and
RMSSD lower than in the pill-free week, mostly explained by HR. Users also show lower HRV than naturally cycling
women. → With hormonal contraception or menopause no phase is estimated and the overall baseline is used; the
pill-week effect is too small and inconsistent for a rule. Refs: Stone et al. 2026, Physiol Rep,
doi 10.14814/phy2.71175; wearable HRV living review (Sports Med 2025). Reviewed 2026-11-20.

### `cycle-luteal-nutrition` — limited
Meet carbohydrate and energy needs in all phases; protein 1.4–2.2 g/kg/day, the same all month. The ISSN stand
suggests the upper end in the luteal phase, but trials with verified hormones found no phase or progesterone effect
on muscle protein synthesis. Energy intake runs about 168 kcal/day higher in the luteal phase, with weak methods:
appetite may rise, no target changes. Refs: Sims et al. 2023 (ISSN); J Physiol 2025, doi 10.1113/jp287342 (n=12);
J Physiol 2026, doi 10.1113/jp292285 (progesterone, n=20); Nutr Rev 2025, doi 10.1093/nutrit/nuae093. Reviewed
2026-12-29 (abstracts).

### `cycle-prediction-interval` — limited (centre), heuristic (width)
In 186,000 tracker users, a learned model beat the mean and median of past cycle lengths, by little at the start of
a cycle (RMSE 7.4 against 7.5 days) and by much more once it ran long. In a separate Apple Women’s Health Study analysis of 12,608 participants and 165,668 cycles, within-person spread is lowest at 35–39 and higher under 20 and at 45–49.
→ Median of the last n ≤ 6 cycles; 80 % range with s² = (3·σ0² + Σ(Lᵢ − median)²) / (2 + n), σ0 = 4 days at 26–41
and 5 days otherwise, half-width t₀.₉₀ (one-sided quantile, n + 2 degrees of freedom) · s · √(1 + 1/n), rounded
outwards to whole days. No range from 50, as variability increases; the predictor study
covered ages 21–33. The prior, its weight, the coverage check (6 or fewer of the last 12, which a calibrated range
does about 2 % of the time) and the missed-log threshold (over median + 15 days,
or about twice the median) are unvalidated heuristics. Refs: Li K et al. 2021, JAMIA, doi 10.1093/jamia/ocab182; Li H et al. 2023, npj Digit Med,
doi 10.1038/s41746-023-00848-1. Reviewed 2026-12-29 (abstracts).

### `cycle-prediction-model` — limited (elapsed days, observational), heuristic (model constants)
At the start of a cycle the model of Li et al. 2021 beat the median by little (RMSE 7.38 against 7.49 days in
186,000 users). Conditioning on the days already elapsed and allowing for missed logs matters later: 8.6 against 9.4 days
for the median on day 30 and 11.8 against 23.4 on day 40. In 53 healthy women followed for a year, the luteal phase varied within
the same woman too (median variance 3.0 days²), so it is not a fixed 14 days.
→ Predictive distribution over the length, updated daily, adopted only if a walk-forward replay beats the baseline
of `cycle-prediction-interval`. All priors and mixture weights are unvalidated. Refs: Li K et al. 2021,
doi 10.1093/jamia/ocab182; Henry et al. 2024, Hum Reprod, doi 10.1093/humrep/deae215; Creighton corpus
(CC BY-NC 3.0, evaluation only), doi 10.7278/rgp0q-5p086. Reviewed 2026-12-29.
Replay, 2027-01-01 (Creighton, 471 women, 2,543 cycles): the elapsed-day update lowered CRPS (2.465 to 2.360) but
day-0 coverage was 0.939, above the 77–86 % band, so it does not ship. Method, limits and next steps:
[cycle prediction validation](design/cycle-prediction-validation.md).

### `cycle-retrospective-ovulation` — limited
Wrist or finger temperature places ovulation after the fact with a mean error of about 1.2–1.6 days, not in every
cycle, in studies run or funded by the device makers. Calendar estimates miss by about 3.4 days. Those figures do
not transfer to a rule of our own, and temperature also gave estimates in simulated cycles without ovulation.
Ovulation followed the serum LH surge by 1–2 days in most cycles of a 53-woman study. → Use a logged LH test from
2 days after it (next period: test + 13.4 days, spread 2.4, until 3 personal luteal lengths are known), or a
temperature rise (3 nights above the previous 6, heuristic) checked against the athlete's history, only to place
the follicular/luteal boundary. Refs: Behre et al. 2000, Hum Reprod,
doi 10.1093/humrep/15.12.2478; Bull et al. 2019, doi 10.1038/s41746-019-0152-7; Wang et al. 2025, Hum Reprod, doi 10.1093/humrep/deaf005; Thigpen et al. 2025, J Med Internet Res,
doi 10.2196/60667. Reviewed 2026-12-29 (abstracts).
A positive can also come well before ovulation (see `cycle-fertile-window`), so this boundary is an estimate.

### `cycle-fertile-window` — limited (observational), heuristic (day and age limits)
Conception happens in the six days ending on ovulation. From dates alone the window is unpredictable: only about
30 % of women have it entirely within days 10–17, and apps using cycle length named the ovulation day at most 21 %
of the time. Fertility-awareness methods that avoid pregnancy rely on defined protocols, some calendar-based, most using daily
signals, with typical-use pregnancy rates from about 2 to 34 per 100 woman-years and no high-quality study. The LH
timing comes from a home hormone monitor in one 53-woman study of 21–42 day cycles in women aged 18–39, not from
generic strips. That PCOS and perimenopause can mislead LH tests is a caution we did not source from a study. In women
trying to conceive (under 40), urinary ovulation tests probably raise live births (moderate, one trial); that does
not validate the days shown here. In one cohort with ultrasound, the first urine LH of at least 15 mIU/mL (laboratory assay) fell within 1 day of
ovulation in 70 % and within 2 days in 81 % of the 243 of 283 ovulatory cycles that reached it. In the same cohort,
at a 25 mIU/mL threshold, a positive followed by three negatives came before ovulation in 31 % of cycles, and the
authors advise against using LH alone to define the end of the fertile window; the end shown here is therefore only
an estimate. Five strips agreed 92–97 % with serum LH but detected 38–77 % of surges (23 patients, 13 with a surge),
and line tests are often misread. We found no study that validates the retrospective days. The owner chose on
2026-12-29 to show the window on this limited evidence. → Show
a window only from a positive LH test (that day and 2 more; afterwards 5 days before to 2 after); none with unknown
age, under 18 or from age 50, before the first complete cycle, outside 21–42 day cycles or with prolonged or
repeated positives; never from dates or temperature, never "safe days". The day and age limits are our heuristic.
Refs: Wilcox et al. 1995, NEJM, doi 10.1056/NEJM199512073332301; Wilcox et al. 2000, BMJ,
doi 10.1136/bmj.321.7271.1259; Johnson et al. 2018, doi 10.1080/03007995.2018.1475348; Peragallo Urrutia et al.
2018, Obstet Gynecol, doi 10.1097/AOG.0000000000002784; Behre et al. 2000; Gibbons et al. 2023, Cochrane,
doi 10.1002/14651858.CD011345.pub3; one 107-woman cohort: doi 10.3389/fpubh.2017.00320 and
doi 10.3389/fendo.2026.1992715; strips: doi 10.1016/j.fertnstert.2024.09.031; reading: doi 10.1517/17530059.2011.617737. Reviewed 2026-12-29 (abstracts).
Wording reviewed 2026-12-31 (issue #1148): the FDA advises against using urine ovulation tests to help prevent
pregnancy (https://www.fda.gov/medical-devices/home-use-tests/ovulation-urine-test). The warning names days before
and after the window, and the calendar legend says "possibly fertile". Residual uncertainty: no study validates the
retrospective days with generic strips; strip accuracy in PCOS or perimenopause is unknown; early pregnancy might
turn a test positive (unverified), so a late period with a positive test can still read "likely fertile".

### `cycle-regularity` — limited (FIGO consensus ranges), heuristic (repetition, urgency and wording)
FIGO normal bleeding: 24–38 days between periods, up to 8 days, shortest-to-longest variation up to 7–9 days by
age. Athletes often report heavy bleeding (about a third to a half in one survey), linked to self-reported anaemia,
and few seek advice. → Labels need 3 cycles, ages 18–45. "Worth discussing with a doctor" for bleeding
over 8 days, between periods or after menopause, pain that stops daily activities, two consecutive cycles under
24 days from age 18 (heuristic), or 2 of: large clots, double protection, changing every 2 hours or less,
flooding. "Seek care now" for soaking through protection every hour for several hours (a CDC heavy-bleeding
sign; treating it as urgent is our heuristic), heavy bleeding with fainting or dizziness, or bleeding in
pregnancy. Refs: Munro et al. 2018, doi 10.1002/ijgo.12666; Jain et al. 2023, doi 10.1002/ijgo.14946;
[CDC](https://www.cdc.gov/female-blood-disorders/about/heavy-menstrual-bleeding.html); Bruinvels et al. 2016, PLoS One,
doi 10.1371/journal.pone.0149881. Reviewed 2026-12-29 (abstracts).
Reviewed 2026-12-31 (independent review of the referral rules). Changes: a heavy-bleeding sign counts as bleeding
without a flow answer; in pregnancy, fainting, dizziness or pain that stops daily activities is also "seek care
now"; fainting with heavy bleeding reads Apple Health and both recent days; after a confirmed year without a
period, any bleeding is raised also once natural-cycle tracking is chosen. A late period also says to seek care now
for severe abdominal pain, fainting, severe dizziness or shoulder-tip pain (NHS ectopic pregnancy symptoms, below;
saying "now" for shoulder-tip pain on its own is stricter than the NHS).
[CDC warning signs](https://www.cdc.gov/hearher/maternal-warning-signs/index.html) (bleeding, dizziness or fainting
and severe belly pain in pregnancy: care at once),
[NHS ectopic pregnancy](https://www.nhs.uk/conditions/ectopic-pregnancy/),
[NHS bleeding after menopause](https://www.nhs.uk/conditions/post-menopausal-bleeding/) (any amount: see a doctor).
NICE NG12, MSD and StatPearls were seen only as summaries. Heuristics: the 90-day window; "recent" as today or
yesterday; spotting more than 8 days after a start and not in the 3 days before the next; the 30-day blocks and 180
quiet days on hormonal contraception; treating the pregnancy-or-breastfeeding toggle as pregnancy, in natural cycle only; reading pain that
stops daily activities as the pregnancy warning sign. Residual uncertainty: the same signs after birth are not raised
in postpartum mode; long bleeding is not flagged in menopause mode; between-periods notes count spotting only; with the answer about a year without a period "No" or missing,
switching from menopause to natural cycle drops a recorded gap of 365 days or more; someone pregnant or breastfeeding
who stays in hormonal contraception mode gets no pregnancy notes, even with the toggle left on.
That iOS reports a missing HealthKit entitlement as
[errorAuthorizationDenied](https://developer.apple.com/documentation/healthkit/hkerror/code) is observed, not
documented (Apple documents it for saving without permission) and unverified on a device.

### `cycle-personal-patterns` — heuristic
Effects differ between people and may not repeat: in 21 hormone-verified endurance athletes, individual patterns in
VO2peak showed no consistent best phase, and HRV curves differ by person. No validated single-athlete method was
found. The UEFA "three consecutive cycles" concerns tracking bleeding and symptoms, not proving a performance
effect. Recall overstates symptoms compared with daily logs.
→ One adjusted contrast per cycle, shrunk towards no effect (prior N(0, m²), variance with 3 pseudo-observations),
m = 1 rep, RPE 0.5, running or resting heart rate 3 bpm, sleep 30 min, HRV 10 %, symptom severity 1. A difference
needs |estimate| > m and |estimate|/SD > 2.69 (0.05 split over 7 outcomes); "no meaningful difference" needs 90 %
posterior probability within ±m. In our simulation, with assumed noise, false differences stayed under 1 % per
outcome per review. With the two-review confirmation they were under 0.5 % per outcome over 37 cycles, and an
RPE effect of 1.5 m was shown in about 15 % of cases by 9 cycles, 32 % by 13, 53 % by 19 and 74 % by 25. The
simulation assumed independent cycles with day noise SD 1 RPE (AR(1) 0.3), 2 sessions in the window and 8 outside,
between-cycle effect SD 0.5 m, a known noise prior and no covariate adjustment, so the fix for training blocks is
untested; the replay gate of ADR-0079 covers it. Every threshold is a heuristic. Refs: Taylor et al. 2024, MSSE,
doi 10.1249/mss.0000000000003447; Am J Physiol Regul 2026, doi 10.1152/ajpregu.00028.2026; UEFA consensus 2025,
doi 10.1136/bmjsem-2025-002769; Badier et al. 2025, doi 10.3389/fspor.2025.1693190. Reviewed 2026-12-29
(abstracts).

### `cycle-guidance-content` — limited
Phase descriptions are education, not advice. Strength, power and VO2max differ trivially or not at all between
phases on average, with low or very low certainty; one meta-analysis finds lower maximal strength early in the
follicular phase, and a hormone-verified study of 28 found negligible differences. Soreness and strength loss after
damaging exercise may be larger early in the follicular phase (a 2026 review disagrees), one short sprint-interval
trial favoured follicular loading, and breathing is higher in the luteal phase. A meta-analysis of aerobic exercise finds no effect on perceived exertion; a 12-week randomised trial found no gain from
phase-based volume; running economy may be slightly worse mid-luteal (conflicting); exercise core temperature is
higher in the luteal phase. Injury evidence is very uncertain, so no daily risk is shown. Refs: Prado et al. 2024 (perceived
exertion), PMID 38659609; Goldsmith and Glaister 2020 (running economy, 10 runners),
doi 10.23736/S0022-4707.20.10229-9; Martin et al. 2021, doi 10.3389/fspor.2021.616999; McNulty et al. 2020,
doi 10.1007/s40279-020-01319-3; Colenso-Semple et al. 2023, doi 10.3389/fspor.2023.1054542; D'Souza et al. 2026,
MSSE, doi 10.1249/mss.0000000000004031; Schlie et al. 2025, doi 10.1152/japplphysiol.00223.2025; Giersch et al.
2020, doi 10.1016/j.jsams.2020.05.014; Elliott-Sale et al. 2020 (oral contraceptives),
doi 10.1007/s40279-020-01317-5; Niering et al. 2024, doi 10.3390/sports12010031; Romero-Parra et al. 2021,
doi 10.1519/JSC.0000000000003878; Front Sports Act Living 2026, doi 10.3389/fspor.2026.1878668; Sports Med 2026,
doi 10.1007/s40279-026-02459-8; Kissow et al. 2025, doi 10.1016/j.mcpro.2025.101053; ventilation meta-analysis
2025, doi 10.1016/j.resp.2025.104468. Reviewed 2026-12-29 (abstracts).
Reviewed 2026-12-31, adversarially (ADR-0052), for the This phase texts, by the implementing agent and then by an
independent reviewer, mostly on abstracts. Changes: "breathing rate" became "breathing", because the ventilation
meta-analysis (Rattley et al. 2025, doi 10.1016/j.resp.2025.104468) finds more air per minute in the luteal phase
with minimal effect on respiratory frequency; the period text is shown as limited, not moderate. Running heart rate
is mixed: higher in the luteal phase in Barba-Moreno et al. 2022 (doi 10.1519/JSC.0000000000003447), no difference in
Goldsmith and Glaister 2020, De Souza et al. 1990 (doi 10.1249/00005768-199010000-00006) or in the heat (Giersch et
al. 2020), so "can run slightly higher" stays limited. Heuristics, not findings: "Train by how you feel", and "the
same effort may feel warmer in the heat", an inference from higher core temperature that no cited study measured as
sensation (perceived exertion shows no average difference). The recovery row rests on `cycle-phase-baselines`.

### `neuromuscular-warm-up` — strong (ACL), limited (all lower-limb injuries)
In female athletes, neuromuscular training programmes reduced ACL injuries (RR 0.39, 0.25–0.60, high certainty);
for all lower-limb injuries the effect is uncertain (RR 0.81, 0.61–1.08). → A future optional warm-up, independent
of the cycle. Refs: IOC FAIR 2025 meta-analyses, doi 10.1136/bjsports-2025-109910. Reviewed 2026-12-29 (abstract).

### `cycle-practical-notes` — limited
Iron deficiency is common in female athletes and lowers endurance performance; heavy bleeding is linked to it.
Exercise core temperature is higher in the luteal phase, with mixed performance effects. → After heavy bleeding,
suggest asking for a ferritin check, never a supplement. On a hot day in the likely luteal window, say she may run
warmer. A race checklist is coaching practice (heuristic). Refs: Pengelly et al. 2025,
doi 10.1016/j.jshs.2024.101009; Giersch et al. 2020, doi 10.1016/j.jsams.2020.05.014. Reviewed 2026-12-29
(abstracts).

## Daily activity

### `walking-active-recovery` — moderate
Active recovery gives a small-to-moderate reduction in DOMS and perceived fatigue vs passive rest.
Refs: Dupuy et al. 2018 (meta-analysis, 99 studies). Reviewed 2026-11-16.

### `walking-no-interference` — moderate
Interference scales with endurance-training frequency/duration; concurrent aerobic training does not
compromise hypertrophy or maximal strength (may blunt explosive strength, more within the same session than with
≥ 3 h between). Low-intensity walking is below that. Moderate, not strong: the trials are of structured endurance
training, and walking is an extrapolation (in the safe direction). Refs: Wilson et al. 2012; Schumann et al. 2022,
Sports Med 52:601 (meta-analyses). Reviewed 2026-11-20.

### `low-steps-exercise-resistance` — moderate
≈ 5,000 steps/day or fewer blunted the metabolic response to exercise; ≈ 8,500 protected it.
Refs: Burton & Coyle 2021 (randomised crossover). Reviewed 2026-11-16.

### `walking-load-baseline` — heuristic
Only walking above the 28-day personal baseline counts as extra load; weight starts low and is configurable.
A dog-walk tag adds context in Today. The same walking minutes feed the baseline and load with or without a tag.
Implemented defaults (`EverydayMovement.Settings`): the baseline is the median of the 28 days before, used from
14 days with data; a walking spike is ≥ 60 min above the usual walking minutes; "far below" is under both half the
usual steps and 5,000 steps (`low-steps-exercise-resistance`) on each of the last 3 complete days.
Walks found in step counts (`StepWalkDetection.Settings`): at least 10 minutes of 60–140 steps a minute, with
pauses of up to 3 minutes inside one walk. 60 steps/min separates walking from pottering about; above ≈ 140
steps/min people usually run, so those minutes are left out. Both are product heuristics.

For weekly load, excess minutes are allocated proportionally across bouts. Effort is estimated as ten times
the HR reserve fraction, bounded to 1–3. Without usable HR reserve, effort is 1, multiplied by 1.3 at 50 m of
ascent per kilometre. The walking estimate contributes at weight 0.25 to the weekly comparison. These values
are product heuristics. A small crossover study found next-day soreness after downhill walking. Ascent data
only adjusts the fallback load estimate. The warm-up cue asks the athlete to check for fatigue.
Reviewed 2026-11-21. [Downhill walking trial](https://pubmed.ncbi.nlm.nih.gov/29679309/)

## Progression engine

### `dog-walk-suggestion` — heuristic
Overreach asks "With <dog>?" on walks of 10 minutes or more that nobody has answered. With fewer than 10 answered
walks it asks on every one. Afterwards it asks only within ±45 minutes of a usual slot, a time of day with at least 3
confirmed dog walks in the last 28 days; a slot whose last 5 answers are all "No" stops asking, and weekend slots are
learned apart once weekends have 10 answers of their own. Implemented in `DogWalkSuggestion`. Product heuristics to
keep the question rare once learned; none is a clinical rule. Reviewed 2026-11-22.

### `dog-run-slots` — heuristic
Three agreeing days in the last 28 calendar days, with more Yes than No answers or vice versa, establish a usual
weekday for running with or without the dog. Count a day once and omit it if its answers conflict. Companion
history changes the optional run offer's wording and favors a suitable fallback day with a confirmed dog-run
pattern. The strength rotation and readiness rules still determine which days suit an easy run.

### `first-progression` — heuristic
Repeat the first session as a starting point. Progressive overload for long-term adaptation can come from
load or reps. Plotkin et al. compared both in trained lifters over eight weeks and found broadly similar
adaptations. Chaves et al. compared both in untrained adults over ten weeks and found similar quadriceps
growth, with a larger gain on the leg-extension 1RM in the load group. These trials support offering both
options and leave the size and timing of each increment open. ACSM's historical
2009 guideline suggested increasing load by 2–10% after exceeding the rep goal by one or two reps on two
consecutive sessions. The 2026 update discusses individualizing the stimulus and gives no universal
session-to-session step. Overreach's equipment increments, effort gate, two-rep range extension and
5%/10% caps are product heuristics. They are not estimates of the optimal training dose.
Overreach's automatic estimated-load policy also holds when working loads differ, any working set
lacks an RPE from 6 to 10, or a set was marked as failure. It uses only the latest exposure's
estimate, and declines to estimate from unloaded sets or sets above 12 reps. The final load is checked after weekly dose scaling, including when
the unscaled estimate equals the previous load. Easier loads and additional assistance remain possible.
Ordinary unweighted rep progression can still proceed. These are conservative coaching heuristics. The
[`rir-estimation`](#rir-estimation--moderate) review by Halperin et al. supports greater uncertainty
far from failure and at higher reps. The [ACSM 2026 review](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/)
supports individualizing progression and does not establish a universal increment. Neither source
validates these exact cutoffs, a same-load requirement, or a session-to-session hold rule. The Epley calculation is described separately below.

Refs: [ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/),
[ACSM 2009](https://pubmed.ncbi.nlm.nih.gov/19204579/),
[Plotkin et al. 2022](https://doi.org/10.7717/peerj.14142),
[Chaves et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38286426/). Reviewed 2026-11-20.

### `linear-effort-hold` — heuristic
In a linear-load scheme with an ongoing history, keep the load when every planned rep was done but a set was more
than 0.5 RPE above the target. Such a session still counts towards the 3-session, 10 % reset in
[`stall-heuristics`](#stall-heuristics--heuristic), and the reset then names high effort or missing reps. The
tolerance, the session count and the reset size are product heuristics; no source checked validates them.
Helms et al. changed the load of the next set by 2 % for each 0.5 RPE outside a target range, within a supervised
8-week trial in 21 trained men; that is a between-set rule, so it only supports using effort to guide load.
ACSM 2026 reports insufficient data on whether intrasession autoregulation affects strength. The wording reports
what was logged and names no cause. It remains uncertain whether holding beats a smaller increase, and logged RPE
can be wrong (`rir-estimation`).
Refs: [Helms et al. 2018, load trial](https://doi.org/10.3389/fphys.2018.00247) (read),
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/) (first part of the full text read).
Reviewed 2026-12-27.

### `high-effort-reduction` — heuristic
When at least half of the latest working sets, and two unless there was only one, were failed or rated at least
2 RPE above the target, make the next
target easier. RPE is anchored to reps in reserve ([`rir-based-rpe`](#rir-based-rpe--moderate)), so double
progression takes one rep off per RPE above target (median across sets), within its range, then one load step.
The 2-point margin follows the immediate trigger of
[`intra-session-adjustment`](#intra-session-adjustment--heuristic) and sits beyond the roughly one-rep average error
of RIR estimates ([`rir-estimation`](#rir-estimation--moderate)). The margin, the half-of-sets share, the step sizes,
the 2.5 kg step for added bodyweight load and using hard sets from reduced days are product choices; no source
checked validates them. It remains uncertain whether reducing beats holding, and logged RPE can be wrong.
Refs: [Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/),
[`intra-session-fatigue`](#intra-session-fatigue--moderate). Reviewed 2026-12-30.

### `equipment-adjusted-target` — heuristic
For a selectable load, match the estimated demand of each planned set at its target effort, within the
active rep range. Keep fixed reps in fixed-rep schemes and label differences in demand. The strength estimate
and rep rounding are product heuristics. The double-progression rule also holds the current load if moving to
the next increment at the bottom of the range would raise estimated demand by more than 5%.
See [ADR-0050](adr/0050-strength-targets-for-available-equipment.md)
and [rep or load progression](#progression-load-or-reps). Reviewed 2026-12-02.
**At the rep ceiling.** In [S.A and S.C](coaching-findings.md#strength), reaching 12 curl reps at 20 kg exhausts the range. The 25 kg setting exists but exceeds the demand check even at eight reps. Reaching the upper rep count alone cannot promise a load increase.

### `progression-load-or-reps` — moderate
Progressing by adding reps at a fixed load and by adding load at fixed reps gave similar hypertrophy and
strength in trained lifters over 8 weeks (strength slightly favoured load, of questionable practical size).
→ Double progression is the default; rep progression is a valid way to progress.
Refs: Plotkin et al. 2022, PeerJ 10:e14142 (RCT). Reviewed 2026-11-16.

### `proximity-to-failure` — strong
Hypertrophy tends to improve as sets end closer to failure; strength gains are similar across a wide range of RIR.
→ General progression defaults to RPE 8 (≈ 2 RIR); the declared hypertrophy focus uses RPE 8.5.
Both are coaching defaults; strength work does not need to approach failure.
Training to failure gave only a trivial hypertrophy advantage over stopping short (Refalo et al. 2023, 15 studies),
and 1–2 RIR matched failure for quadriceps growth in trained lifters over 8 weeks (Refalo et al. 2024).
Robinson's meta-regression is exploratory and uses estimated RIR; it does not validate an exact optimum.
ACSM 2026 finds failure unnecessary and exact RIR targets uncertain. RPE 8 remains a coaching default, not a
strong-evidence cutoff. IUSCA's Schoenfeld/Helms panel also cautions against indiscriminate failure training.
Refs: [Robinson et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38970765/);
Refalo et al. 2023, Sports Med 53(3) (meta-analysis); Refalo et al. 2024, J Sports Sci (RCT);
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/);
[IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323).
Reviewed 2026-12-11: confirmed direction, qualified exact target; see the [source pass](#strength-source-pass-2026-12-11).

### `rir-based-rpe` — moderate
RPE scale anchored to reps in reserve (RPE = 10 − RIR). Loads for reps × RPE are derived from the estimated
1RM assuming a set of r reps at RIR behaves like a set of r + RIR to failure (Epley).
Refs: Zourdos et al. 2016, J Strength Cond Res; Helms et al. 2016. Reviewed 2026-11-16.

### `rir-estimation` — moderate
Estimates of reps in reserve were about 1 rep off on average, usually too low: people thought they had fewer reps
left than they did. A scoping review with exploratory meta-analysis (12 studies, 414 participants) found this,
with very high heterogeneity. Estimates are more accurate close to failure, in sets with fewer reps and with
heavier loads. Training experience did not clearly help (systematic review of 26 studies; findings conflict
between studies).
→ RPE and RIR are the same scale (RPE = 10 − RIR), and users choose how to log it. The effort guide warns about
the bias: when unsure, pick the value with more reps left.
Refs: Halperin et al. 2022, Sports Med 52(2):377–390; Russo et al. 2025, Phys Ther Rev 31(1) (systematic review).
Reviewed 2026-11-19.

### `rir-calibration` — heuristic
The guide suggests taking the last set of a safe exercise (a machine or an isolation exercise) to failure now and
then, to compare the estimate with what was possible. No trial shows this improves accuracy. Never with heavy
barbell lifts without safeties.

### `autoregulation-load` — moderate
Autoregulated (RPE/velocity) and percentage-based load prescription gave similar strength gains.
→ RPE-based scheme offered as an option, not as superior.
Refs: Hickmott et al. 2022, Sports Med Open 8:9 (meta-analysis, 15 studies). Reviewed 2026-11-16.

### `intra-session-rpe` — moderate
Helms et al. used target RPE ranges to adjust the next squat or bench press set in an eight-week trial
with 21 trained men completing the protocol. Load changed by 2% for each 0.5 RPE outside the range.
That rule was one part of a supervised protocol with 5–7 minutes of rest. Hickmott et al. pooled six
load-autoregulation studies (RPE and velocity) and found an estimated 1RM difference of +2.07 kg
(95% CI −0.32 to +4.46) versus fixed percentage loading. This supports offering autoregulation;
the effects of any particular between-set threshold or load change remain uncertain.
Refs: [Helms et al. 2018, load trial](https://doi.org/10.3389/fphys.2018.00247),
[Hickmott et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35038063/). Reviewed 2026-12-03.

### `intra-session-fatigue` — moderate
Refalo et al. found more acute fatigue and a larger drop in reps across sets with failure than with
1–2 RIR, with similar quadriceps growth over eight weeks in trained lifters. The ACSM 2026 position
stand finds that momentary failure is unnecessary for adaptation. An acute crossover study found
that shorter rests reduced subsequent repetition performance under near-maximal loads. A one-off
hard set can justify an easier next set; its cause could include rest, load or accumulated fatigue.
Refs: [Refalo et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38393985/),
[ACSM 2026](https://pubmed.ncbi.nlm.nih.gov/41843416/),
[Scudese et al. 2016](https://doi.org/10.1519/JSC.0000000000001142). Reviewed 2026-12-03.

### `intra-session-adjustment` — heuristic
Use an effort band and require repeated comparable sets before suggesting an increase. Halperin et al.
found a mean signed underestimate of 0.95 reps in reserve with high heterogeneity. This supports caution
with a one-point difference, and the pooled bias cannot serve as an individual error margin or correction.
The band, two-set gate, immediate reduction criteria, rest cue and adjustment caps are product choices.
Expose them as heuristics alongside the observed sets and the research behind using RPE and avoiding
unintended failure. See the [live progression proposal](design/progression-engine.md#adjusting-sets-during-the-workout-proposed).
Refs: [Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/),
[`intra-session-rpe`](#intra-session-rpe--moderate), [`intra-session-fatigue`](#intra-session-fatigue--moderate).
Reviewed 2026-12-03.

### `repeated-effort-mismatch` — heuristic
Repeated differences between prescribed and logged effort can prompt a review of that prescription.
Halperin's scoping review and exploratory meta-analysis found a mean signed underestimate of 0.95 reps
to failure, with substantial heterogeneity; this pooled bias is not an individual correction. Hickmott's
meta-analysis found similar strength gains with autoregulated and fixed load prescription. The 2026 ACSM
position stand finds insufficient evidence for exact RIR targets and does not require momentary failure.
These findings support a cautious review, without establishing a diagnostic threshold or a volume change.
→ Compare the latest same-routine exposure of an exercise within 42 days, on a different calendar day,
at the same recorded straight-set prescription. In each exposure require ratings on a majority of planned
sets, at least two off-target ratings in the same direction and a majority of rated sets in that direction,
with no ratings in the opposite direction. Easier means RPE ≤ target − 1; harder means RPE > target + 1.
A recorded reduction after RPE 10 or at least target + 2 can retain that hard observation even when fewer
unchanged sets remain. Missing provenance and changed equipment or prescriptions suppress comparison. A completed
reduced day can only report harder, matched on load and reps. Shared previous-session IDs identify co-occurrence across exercises; they do not prove a cause
or a need for deload. The window, coverage, effort thresholds and accepted-reduction exception are product
heuristics. See [the design](design/progression-engine.md#repeated-effort-differences-between-sessions).
Refs: [Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/),
[Hickmott et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35038063/),
[ACSM 2026](https://pubmed.ncbi.nlm.nih.gov/41843416/),
[`rir-estimation`](#rir-estimation--moderate), [`intra-session-fatigue`](#intra-session-fatigue--moderate).
Reviewed 2026-12-03.

### `e1rm-estimation` — limited
Lifters under-predict reps to failure by ~1 rep on average and get less accurate in higher-rep sets.
→ e1RM uses sets of ≤ 12 reps; RPE < 6 is ignored (treated as a set to failure, a conservative estimate).
Refs: Halperin et al. 2022, Sports Med (meta-analysis). Cut-offs are heuristic. Reviewed 2026-11-16.

### `volume-dose-response` — strong
Weekly set volume has a positive dose-response with diminishing returns for hypertrophy and strength. Counting
indirect sets as 0.5 (fractional) fit the weekly data best; this is a population model, not an exercise-specific
measurement of stimulus or a personal optimum.
→ Effective sets per muscle use 1 / 0.5 weighting. Stall suggestions compare against a configurable 10–20
weekly fractional sets range (heuristic). For the separate per-session estimate, see
`muscle-balance-session-volume`. An AI plan's week adjustments (ADR-0054) change a week's sets by the plan's own
multiplier; the app applies that dose and adds no threshold of its own.
IUSCA's approximately 10 weekly sets is a general hypertrophy starting prescription, with lower-volume responders;
its counting is not interchangeable with fractional sets. RP's individualized volume landmarks support adjusting
for response, but do not validate the app's range or require weekly set increases.
Refs: [Pelland et al. 2026](https://doi.org/10.1007/s40279-025-02344-w) (67 studies; abstract checked),
[Schoenfeld et al. 2017](https://pubmed.ncbi.nlm.nih.gov/27433992/),
[IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323),
[RP volume landmarks](https://rpstrength.com/blogs/articles/training-volume-landmarks-muscle-growth).
Reviewed 2026-12-11: confirmed dose-response, qualified counting and range; see the
[source pass](#strength-source-pass-2026-12-11).

Reviewed 2026-12-29 for stall explanations. Pelland et al. support fractional counting and diminishing
returns, especially for strength. Their population model does not establish a personal optimum or show
that adding a set resolves a stall. The 10–20 range remains a coaching heuristic. Deliberately reduced
weeks and active recovery or maintenance periods should not trigger a set increase from a low count.

### `plan-duration-estimate` — heuristic
The import preview budgets 30 seconds per working set plus the prescribed rest between sets of each exercise,
or the app's standard rest where no interval is set.
The estimate excludes warm-ups, time between exercises and equipment waits. The time limit comes from the user.

### `effective-set-threshold` — heuristic
A working set counts toward weekly volume from RPE 6 (≈ 4 RIR), or when no RPE is logged. Hypertrophy improves
gradually as sets end closer to failure, with no cliff at a given RIR, and strength gains are similar across a wide
RIR range; RIR estimates are also about 1 rep off. So only clearly easy sets are left out; the exact cut-off is a
default. Refs: Robinson et al. 2024, Sports Med 54(9) (meta-regressions); Pelland et al. 2026, Sports Med 56(2):481;
Halperin et al. 2022 (RIR accuracy). Reviewed 2026-11-20.

### `deload-design` — limited
Expert Delphi consensus defines a deload as a period of reduced training stress to mitigate fatigue and
enhance preparedness; typically reduced volume and/or intensity of effort, not complete rest.
[Pancar et al. 2026](https://doi.org/10.1038/s41598-026-40612-5) found similar eight-week hypertrophy
and strength-endurance with two reduced-volume weeks in untrained men. The trial did not test when to prescribe
a reduction. Overreach's fatigue requirement is a product heuristic ([ADR-0036](adr/0036-deload-needs-fatigue.md)).
Refs: Bell et al. 2023, Sports Med Open 9:87. Reviewed 2026-11-21.

For explicitly planned routine variants, the athlete or imported plan chooses sets, reps, effort and omissions.
The Delphi consensus supports these controls, including exercise selection, but establishes no universal dose.
The app calculates loads using its existing reps/RIR model and retains assistance (ADR-0053). A planned return
week after lighter lifting is distinct from a return after no lifting; neither implies a mandatory second week.
[Bell 2023](https://doi.org/10.1186/s40798-023-00633-0). Reviewed 2026-12-10.

### `deload-follow-through` — heuristic
Optional feedback after an accepted reduced-stress week describes how the athlete feels, not whether the
intervention worked. [Bell 2023](https://doi.org/10.1186/s40798-023-00633-0), a coach Delphi, supports individual
decisions using athlete feedback and performance. [Rogerson 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10948666/),
a convenience survey of 246 competitive strength/physique athletes, reports fatigue, soreness and performance
as criteria used in practice. Neither establishes efficacy, validates a score or generalizes directly to hybrids.

Refutation: [Coleman 2024](https://pubmed.ncbi.nlm.nih.gov/38274324/) tested complete cessation in trained adults,
not fatigue-triggered reduced training; no hypertrophy, power or endurance advantage, with lower-body strength
favoring continuous training. [Pancar 2026](https://pubmed.ncbi.nlm.nih.gov/41730991/) tested reduced sets/frequency
within 19 novice men over eight weeks; nonsignificant differences in hypertrophy/strength-endurance do not prove
equivalence, optimal dose or benefit in trained hybrids. Regression to the mean, incomplete logs, running and
life stress defeat causal attribution.

The 14-day expiry, familiar-next-session gate and four optional answers are configurable product heuristics.
Only new in-app acceptances qualify. Count logged working sets, exclude warm-ups/duplicates, show valid RPE
coverage and separate runs. Use raw counts/unknown when exercise or source comparability is absent. Proposed
reduction is distinct from logged work; no weekly target is invented. Still tired offers existing recovery review,
never a forced extra deload or diagnosis. Reviewed 2026-12-12: independent adversarial review checked the four
sources above (ADR-0052); no efficacy claim retained. Residual uncertainty: no trial validates this follow-up
schedule or benefit in hybrid athletes. The existing recovery disclaimer accompanies the detail.

### `deload-cost` — moderate
A 1-week training break mid-programme slightly reduced lower-body strength gains and did not change
hypertrophy. → Deloads are proposed from fatigue signals, not on a timer alone, and reduce training instead
of stopping it. Refs: Coleman et al. 2024, PeerJ 12:e16777 (RCT). Reviewed 2026-11-16.

### `deload-recovery-signals` — limited
No single recovery marker identifies accumulated fatigue: the ECSS/ACSM consensus treats overtraining as a diagnosis
of exclusion built on a sustained performance decrement plus mood and other signs. Resting HRV and resting HR are
largely unchanged in functional overreaching in meta-analysis (Bellenger 2016); weekly-averaged vagal HRV can even
rise (parasympathetic hyperactivity, Manresa-Rocamora 2021), so a low-HRV rule misses part of overreaching and is
never decisive. Self-reported well-being tracks load more sensitively than objective markers (Saw 2016), and short
sleep lowers performance (Craven 2022).
→ Recovery signals only reinforce a deload that training already suggests: each adds 1 point, at most 2 in total,
and a proposal still needs a lift signal (stalls, an e1RM drop or RPE creep). A proposal also needs at least one
fatigue signal. Recovery signals count only when
sustained over the last 7 days (HRV 7-day trend below the personal range on ≥ 5 days, judged within one HRV
statistic, ADR-0024; resting HR ≥ 5 bpm above its baseline on ≥ 4 days; < 6 h sleep on ≥ 4 nights; low energy or
high soreness in ≥ 3 check-ins). Being sick in the last 7 days replaces the deload with a return-to-training note
(`illness-return`). Garmin stress and Body Battery are proprietary scores without validation for this and are not
used. Phase-aware baselines (ADR-0009) are not applied yet. Refs: Meeusen et al. 2013, Eur J Sport Sci 13:1 and Med
Sci Sports Exerc 45:186 (ECSS/ACSM joint consensus); Bellenger et al. 2016, Sports Med 46:1461 (systematic review
and meta-analysis); Manresa-Rocamora et al. 2021, Scand J Med Sci Sports 31:1164 (meta-analysis); Saw, Main &
Gastin 2016, Br J Sports Med 50:281 (systematic review); Craven et al. 2022, Sports Med 52:2669 (meta-analysis).
Reviewed 2026-11-20.

### `deload-life-stress` — limited

Training and life demands add up: the 2018 consensus on recovery frames the balance between stress (training load
and other life demands) and recovery as what sustains performance. In students lifting weights, higher life
stress went with worse recovery of muscle function over 96 hours (Bartholomew 2008; Stults-Kolehmainen 2012, 2014;
small, observational) and smaller strength gains over 12 weeks. In a collegiate team, HRV changes that look like
fatigue can come from non-training factors, so the fix may be life stress or sleep, not less training (Flatt et al.
2018). Exercise itself is not a stressor to avoid: a single bout lowers blood pressure and cortisol reactivity to
stress, with higher intensity giving larger reductions, and self-reported stress changes little (2024 systematic
review, 31 studies); exercise programmes lower anxiety and depressive symptoms (resistance training: Gordon 2018,
Conn 2010 for activity in general), and for perceived stress the pooled evidence is thin. No study tests which
exercise is best for a stressed athlete, or whether harder is better.
→ A yes to the stress question (last 14 days) keeps the proposal's score and changes the week to a steadier one:
same days, 75 % of the sets, about 5 % less load, RPE 8 at most, with no sets to failure and a prompt to protect
sleep and keep moving at a comfortable effort. Stress alone never proposes a week. No stress is inferred from the
device ([ADR-0038](adr/0038-life-stress-in-deload-proposals.md)). The multipliers are product heuristics.
Refs: [Kellmann et al. 2018](https://pubmed.ncbi.nlm.nih.gov/29345524/), Int J Sports Physiol Perform 13:240
(consensus); Bartholomew et al. 2008 ([PubMed 18545186](https://pubmed.ncbi.nlm.nih.gov/18545186/)),
Stults-Kolehmainen et al. 2012 ([22688829](https://pubmed.ncbi.nlm.nih.gov/22688829/)) and 2014
([24343323](https://pubmed.ncbi.nlm.nih.gov/24343323/)) on life stress, recovery and strength gains; Flatt et al.
2018 (HRV and non-training factors in collegiate swimmers); [J Behav Med 2024](https://link.springer.com/10.1007/s10865-024-00470-w)
(acute exercise and stress reactivity); Gordon et al. 2018, JAMA Psychiatry (resistance training and depressive
symptoms); Conn 2010 ([PubMed 20410849](https://pubmed.ncbi.nlm.nih.gov/20410849/), activity interventions and
anxiety). Reviewed 2026-11-21.

### `unplanned-deload` — heuristic

Bell et al. [2023 Delphi](https://pmc.ncbi.nlm.nih.gov/articles/PMC10511399/) and
[2024 athlete survey](https://pmc.ncbi.nlm.nih.gov/articles/PMC10948666/) support looking for a short period
of reduced training stress and volume. Retrospective detection in hybrid athletes is an Overreach heuristic.
Overreach checks seven complete calendar days against recent training and, for matched strength routines,
reconstructed progression targets. The 50% and 65% load ratios, effort cutoffs, running-duration fallback,
and one-week grace period for repeat advice are product heuristics. A break in logging can require
confirmation before it counts as recovery. Plan prioritizes up to two unanswered periods from the last 12 weeks
after the last strength recovery. Today uses the same selection and asks when the answer would change a deload
proposal. The display limit and review window are product heuristics. Performance drops only compare sessions
since the last recovery period (ADR-0033). The last recovery is the latest
accepted deload week or counted period (`RecoveryHistory`), and no deload is proposed in the 7 days after it.
Reviewed 2026-11-21.

### `training-breaks` — heuristic

[Coleman et al. 2024](https://peerj.com/articles/16777/) found similar hypertrophy after a one-week strength break
in a nine-week trial, with greater strength gains in the continuous-training group.
[Chen et al. 2022](https://pubmed.ncbi.nlm.nih.gov/33517866/) found lower VO₂max after two weeks of detraining in
15 endurance-trained men. These studies examine cessation in single disciplines. Counting seven complete days as
rest, using 14 days to start a return period, requiring four weeks before a strength deload and advising an easy
pace for the first two runs are product heuristics. See [ADR-0037](adr/0037-training-breaks-by-discipline.md).
Reviewed 2026-11-21.

### `stall-heuristics` — heuristic
Stall = no e1RM gain > 1 % over the last 3 exposures vs the 6 before, with ≥ 2 missed targets. Linear reset
−10 % after 3 misses. A stalled lift leads with a rep-range option (linear → double progression, else a new rep
range). After it, ask whether smaller load increments are available, only when the latest miss reached every target
load and was exactly one rep short, the configured step is at least 2 kg, and no target in the last 3 exposures was
adjusted to the equipment. The question is advice: a configured step does not show that smaller plates exist, so no
setting changes. The order, the one-rep and 2 kg conditions are product heuristics. Variation swap is 3–4 weeks.
Applying a suggestion from Plan: linear → double progression keeps the sets and uses the current reps as the floor
(5 → 5–7, 8 → 8–12); a new rep range moves 2 reps heavier when the floor stays at 3 or more (8–12 → 6–10), else lighter.
Current stall assessments require a progression-eligible exposure in the last 28 days. Deload and Plan signals
also use active routine or rotation membership when it is known. Stalls and elapsed time alone do not imply
accumulated fatigue. These are Overreach heuristics ([ADR-0036](adr/0036-deload-needs-fatigue.md)). The [2026 ACSM position stand](https://pubmed.ncbi.nlm.nih.gov/41843416/)
reviews prescription variables for strength and hypertrophy. The thresholds above are product choices.
Nuckols supports considering different loads when progress stalls, but supplies no validation of these exposure,
miss, reset or swap thresholds. RP also distinguishes poor sleep/stress from a persistent performance drop.
A [weightroom program review](https://www.reddit.com/r/weightroom/comments/1ccu48o/) reports reducing squat and
deadlift sets to manage fatigue: anecdote that challenges automatically adding volume after a stall, not evidence
for a threshold. Refs: [Nuckols 2023](https://www.strongerbyscience.com/plateaus-training-intensity/);
[RP volume landmarks](https://rpstrength.com/blogs/articles/training-volume-landmarks-muscle-growth).
Reviewed 2026-12-11: confirmed heuristic status, recorded alternative explanations; see the
[source pass](#strength-source-pass-2026-12-11).
**Equipment check.** A repeat at 100 kg and a 10% reset to 90 kg both fit a 2.5 kg grid, while a 1.25 kg step
needs equipment the app cannot verify. Plan therefore asks before reducing the jump and offers the rep range first.
See [S.P](coaching-findings.md#strength).
Reviewed 2026-12-27 (increment check). Read for this change: most of the
[Plotkin et al. 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9528903/) full text (load versus rep progression in
trained adults over 8 weeks, 38 completing; both worked, and it did not test stalled lifters or increment size); the
first part of the [ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/) full text, which does not settle how
to size a load step in that part; and [Nuckols 2023](https://www.strongerbyscience.com/plateaus-training-intensity/),
which discusses muscle-growth plateaus and does not address small increments. One web search found no trial of
microloading. Which option gets a stalled lifter progressing sooner remains uncertain.

### `rpe-creep` — heuristic
Same load and reps over 3 exposures with RPE up ≥ 1 point → accumulated fatigue signal (weight 1).
Reviewed 2026-11-16.

### `weekly-load-change` — heuristic
The last 7 days' load against the usual week (mean of the 3 weeks before it, uncoupled), counting logged lifting,
runs (once each across sources) and extra walking. Above 1.5× it adds a weak deload signal (weight 1, never enough on
its own). It replaced the acute:chronic workload ratio (ACWR): the coupled ratio (acute week inside the chronic
window) creates a spurious acute–chronic correlation, the injury association has been argued to be largely an
artefact of the ratio, and window lengths are arbitrary. Never shown as injury risk.
Re-checked 2026-12-08 (#505, ADR-0056). In 5,205 runners followed for 18 months, single-session distance spikes
against the longest run of the previous 30 days were associated with overuse injury, while week-to-week ratios and
ACWR were not (Frandsen et al. 2025, prospective cohort, self-reported injuries). A 2018 systematic review found very
limited evidence that sudden load changes raise running injury risk (Damsted et al. 2018), and a 2025 meta-analysis
that pooled ACWR studies still called for caution because of heterogeneous calculations and possible publication bias
(Qin et al. 2025). None of this supports an injury threshold; the comparison stays a "this week is well above your
usual week" fatigue cue, and 1.5× stays a configurable heuristic.
Refs: Lolli et al. 2019, Br J Sports Med 53:921; Impellizzeri et al. 2020, Int J Sports Physiol Perform
15:907; Impellizzeri et al. 2021, Sports Med 51:581;
[Frandsen et al. 2025](https://doi.org/10.1136/bjsports-2024-109380) ·
[Damsted et al. 2018](https://pubmed.ncbi.nlm.nih.gov/30534459/) ·
[Qin et al. 2025](https://doi.org/10.1186/s13102-025-01332-x). Reviewed 2026-12-08.

### `run-effort-heart-rate` — heuristic
A run's effort for the weekly comparison is ten times the fraction of the heart-rate reserve its average heart rate
used, bounded 1–10, times its minutes: session-RPE units, so it can be added to lifting sRPE. The reserve is the
profile's resting and maximum heart rate; without them, the median recent resting heart rate and the higher of
208 − 0.7 × age (Tanaka et al. 2001, meta-analysis plus lab validation) and the highest heart rate recorded on a run.
- Session RPE is valid and reliable across endurance and team sports (Haddad et al. 2017, review of 36 studies) and
  in resistance exercise (Lea et al. 2022, meta-analysis, r = 0.88 with physiological criteria, very high
  heterogeneity). It is the preferred input; Overreach does not ask for it after runs yet.
- Heart-rate TRIMP and sRPE both tracked endurance dose in 7 trained runners over 15 weeks (Wallace et al. 2014), but
  sRPE and TRIMP agreed only moderately in outdoor running (r = 0.49) and TRIMP did not separate easy, tempo and
  interval sessions (Scheltinga et al. 2026, n = 12). In elite skiers agreement fell from r ≈ 0.7–0.8 for easy
  sessions to ≈ 0.3–0.5 for high intensity (Yang et al. 2024). Expect intervals to read low.
- Wrist heart rate has a small mean bias while walking and running (−0.5 bpm) but larger during resistance exercise
  (Zhang et al. 2020, meta-analysis of 44 studies), so lifting keeps its rated effort.
- Garmin's training load is EPOC-based and proprietary; no independent validation of it was found, so it stays
  display-only.
- No study validates adding lifting and running sRPE into one number. The comparison adds them and keeps each part, so
  Trends shows lifting and running each against their own usual week.
Refs: [Haddad et al. 2017](https://doi.org/10.3389/fnins.2017.00612) ·
[Lea et al. 2022](https://doi.org/10.1186/s40798-021-00386-8) ·
[Wallace et al. 2014](https://doi.org/10.1007/s00421-013-2745-1) ·
[Scheltinga et al. 2026](https://doi.org/10.1186/s40798-025-00969-9) ·
[Yang et al. 2024](https://doi.org/10.3389/fnins.2024.1341972) ·
[Zhang et al. 2020](https://doi.org/10.1080/02640414.2020.1767348) ·
[Tanaka et al. 2001](https://doi.org/10.1016/s0735-1097(00)01054-8) ·
[Impellizzeri et al. 2019](https://doi.org/10.1123/ijspp.2018-0935). Reviewed 2026-12-08.

### `load-effort-coverage` — heuristic
A lifting session or run without its own effort (no RPE, no usable heart rate) takes the athlete's median measured
effort for that discipline in the 28-day window and is marked estimated; Trends and the deload signal say "partly
estimated". The comparison is withheld, with the reason, when a session has no duration, when no typical effort
exists for its discipline, when fewer than half of the sessions in either window have a measured effort, or when runs
could not be read. Missing effort never counts as zero, which would make the week look light. The 50 % floor and
median imputation are product defaults, not research findings. Reviewed 2026-12-08.
The report of a strength workout asks for its session effort (1–10); answering is optional.

### `deload-practice` — limited
Competitive strength and physique athletes report deloads of about 6 days every 5–6 weeks, mainly to manage
fatigue, reducing volume and load and raising RIR while keeping frequency and exercises (survey, n = 246).
→ The planned interval (default 6 weeks) adds one point to a deload proposal; it never triggers one alone.
Bell's expert-coach Delphi supports individualizing reduced training stress with athlete feedback and performance.
It does not prove a recovery benefit or optimal interval. Coleman's 9-week trial found no hypertrophy advantage
from a scheduled week without resistance training, with lower-body strength favoring continuous training.
Complete cessation is not the same intervention as reduced-volume training; neither validates the six-week default.
Refs: Rogerson et al. 2024, Sports Med Open 10:22;
[Bell et al. 2023](https://doi.org/10.1186/s40798-023-00633-0) (expert consensus);
[Coleman et al. 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10809978/) (RCT, 39 completers).
Reviewed 2026-12-11: retained limited for reported practice, added counterevidence; see the
[source pass](#strength-source-pass-2026-12-11).

### `performance-trend-pilot` — heuristic

Grgic et al. (2020) found that repeatability of measured 1RM varied by protocol. Across the reviewed studies,
the coefficient of variation had a median of 4.2% and a range of 0.5–12.1%. Ritti-Dias et al. (2011) measured
bench and squat over four sessions and found a familiarization effect in participants without resistance training
experience. These studies cover measured 1RM. The thresholds for effort-adjusted estimates in the app are
product heuristics, with repeatability assessed from the athlete's own comparable sessions.
[Grgic 2020](https://pubmed.ncbi.nlm.nih.gov/32681399/) ·
[Ritti-Dias 2011](https://pubmed.ncbi.nlm.nih.gov/21522076/) ·
[Coverage, thresholds and synthetic replay](design/recovery-progress-performance.md)

## Warm-up

### `warm-up-general` — moderate
In a meta-analysis of 32 studies, a warm-up improved performance in 79 % of the outcomes studied. Before a
leg-press 1RM, 20 minutes of easy cycling added to the specific warm-up raised the 1RM by about 8 % (crossover,
n = 13). In another crossover study, warm-up conditions did not change reps to failure at 80 % 1RM.
→ The logger offers an optional tip (5–10 minutes of easy cardio) until the first set. It is never added to the
session.
Refs: Fradkin et al. 2010, J Strength Cond Res 24(1):140–148 (systematic review and meta-analysis); Abad et al.
2011, J Strength Cond Res 25(8):2242–2245; Ribeiro et al. 2014, Rev Bras Cineantropom Desempenho Hum.
Reviewed 2026-11-19.

### `warm-up-specific` — moderate
Specific warm-up sets give mixed results across 11 studies. A general warm-up followed by a low-volume specific
warm-up is suggested.
- **Squat:** one set at about 80 % of the training load gave higher bar velocity than one at 40 % (trained men,
  crossover).
- **Bench press:** a progressive 40 % → 80 % warm-up gave more total work. Light-only warm-ups were the weakest.
- **Training volume:** 5 reps at 80 % of the 10RM gave more total volume than 10–15 reps at 40–60 %.

→ Warm-ups end close to the working load (about 80 %, 90 % for heavy work) with few reps. Muscles already
worked earlier in the session get a single set. Warm-up sets are saved as warm-ups and never count for progress or
volume.
Refs: Ribeiro et al. 2021, Motricidade 17(1) (systematic review); Ribeiro et al. 2020, Int J Environ Res Public
Health 17(18):6882; Viveiros et al. 2024, J Bodyw Mov Ther 40:1487–1491. A 2026 scoping review on the topic (Neves
et al., J Sci Sport Exerc) was retracted and is not used. Reviewed 2026-11-19.

### `warm-up-ramp` — heuristic
The number of steps and their percentages and reps come from 1RM-testing practice and coaching defaults:
- heavy work (about 80 % 1RM or more): 40 % × 5, 60 % × 3, 80 % × 2, 90 % × 1;
- moderate work: 50 % × 6, 80 % × 4;
- light work: 60 % × 6.

Warm-up reps never exceed the working reps. Loads are rounded to the exercise's increment, never below the empty
20 kg bar for barbell lifts. Warm-ups are added automatically for main lifts and for the first exercise that
works a muscle in the session; the other exercises get them on demand.

## Further strength opportunities (2026-12-11)

Follow-up investigation requested after the eight-entry pass. These entries support proposed work, not new
implemented rules. The [implementation map](design/training-focus.md#evidence-follow-ups-2026-12-11) links each
finding to current code and issues. Levels apply to the stated research outcome, never to an entire feature.

### `priority-exercise-order` — moderate
Nunes' 11-study meta-analysis found greater exercise-specific strength gains for exercises performed first,
without an overall strength advantage across all tests or a hypertrophy advantage. Prioritize a declared strength
lift, rather than always putting compounds first. A specific alert position and handling competing priorities are
product heuristics. ACSM agrees with early placement for strength; Pritchard's practitioner guidance also does.
→ Optional routine-order review ([#578](https://github.com/droidsam1/overreach/issues/578)), not automatic reordering.
Refs: [Nunes et al. 2021](https://doi.org/10.1080/17461391.2020.1733672) (abstract checked),
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/),
[Pritchard, SBS](https://www.strongerbyscience.com/adaptable-training-program/).
Reviewed 2026-12-11 (adversarial): rechecked Nunes, ACSM 2026 and Pritchard. The pooled overall
strength comparison and hypertrophy result do not establish an order benefit. Keep only the exercise-specific
strength suggestion, including single-joint priorities; do not infer injury prevention. Practitioner compound-first
advice does not override the declared lift. Residual uncertainty: small underlying trials and competing priorities.

### `priority-order-trigger` — heuristic
A strength-goal routine is eligible when any present priority follows non-priority work. Stable partition moves
all present priorities ahead while preserving relative order within both groups. This trigger is a product heuristic,
not a trial-derived cutoff. No conclusion for missing priorities, unknown order, non-strength goals or skill/mobility
routines. The editor requires explicit permission to move earlier work; power, skill, warm-ups and deliberate
ordering are protected by default. Manual moves reset that permission. Preview and confirmation affect only the
draft, with Save required and a stale-routine check. No persisted fields are added.
Refs: the research and practitioner guidance in `priority-exercise-order` above.
Reviewed 2026-12-11: exact partition and trigger have no direct efficacy evidence; label them heuristic in the UI.

### `strength-maintenance-intent` — moderate principle; heuristic defaults

Reduced resistance training can retain some previously developed adaptations, but retained strength and muscle
size are separate outcomes and depend on age, training status, dose and duration. Spiering et al.'s 2021 narrative
review summarizes limited studies: strength and size may be maintained for up to 32 weeks in younger populations
with one weekly strength session and one set per exercise if relative load is maintained; older adults may need
more work to retain muscle size. The review says specific recommendations for athletes cannot be made because data
are insufficient. Bickel et al.'s 32-week trial found that both one-third and one-ninth maintenance prescriptions
preserved phase-one muscle hypertrophy in young adults, but neither preserved it in older adults. Strength gains
were largely retained across both age groups, including detraining, showing why strength must not stand in for
muscle-size retention. This single trial does not establish an age-only prescription.

Tavares et al. found that untrained young men maintained half-squat strength and quadriceps cross-sectional area
for eight weeks with continued training at reduced frequency and roughly 50–57% lower volume-load. That
intervention was not equivalent to halving set counts. Mpampoulis et al. studied 27 young women who completed
12 weeks of concurrent training: lower-limb strength and quadriceps size remained unchanged over the next 12
weeks with one weekly session, while the fortnightly group had some declines. This narrow population and
protocol do not establish a dose for hybrid athletes. Strength performance and muscle size are distinct
outcomes; neither the study's retained post-training size nor performance guarantees a fraction of gains will
be preserved in other athletes.

→ An explicit, time-limited athlete-chosen maintenance intent is supported as a product capability by the
moderate principle that reduced training can retain some prior adaptations. The editable example of about half
the planned working sets, rounded up with at least one set per included exercise, is a heuristic only; no trial
here tests that set-count rule. Show projected planned work, allow edits or no change, and never raise load or
effort to compensate for fewer sets. The intent narrows applicable growth-oriented volume findings within its
scope; it does not prove that the selected dose is adequate or cancel unrelated balance, symptom or recovery
findings. Unknown data cannot establish retention.

Adversarial review 2026-12-11: checked the Spiering and Bickel abstracts and Bickel full text, Tavares abstract,
and the full Mpampoulis article including methods, results and limitations. The NSCA older-adult position
statement recommends resistance training on 2–3 nonconsecutive days per week per muscle group as a practice
guideline that may support maintenance; it does not validate this product's reduced-dose default. Iversen's
narrative review and Pritchard/Pak's practitioner article discuss time-efficient or reduced training but do not
validate a specific maintenance set-count. One Stronger By Science forum thread exposed disagreement about
minimum-dose advice; it is anecdote. No current committee statement or the sources checked establish a
universal maintenance minimum. The app lacks muscle-size measures and cannot infer retention from e1RM. No
age-only dose formula or fixed time-to-loss threshold is supported. Refs: [Spiering et al. 2021](https://pubmed.ncbi.nlm.nih.gov/33629972/),
[Bickel et al. 2011](https://pubmed.ncbi.nlm.nih.gov/21131862/), [Tavares et al. 2017](https://pubmed.ncbi.nlm.nih.gov/28316261/),
[Mpampoulis et al. 2024](https://www.mdpi.com/2075-4663/12/7/198), [NSCA older-adult position statement](https://pubmed.ncbi.nlm.nih.gov/31343601/),
[Iversen et al. 2021](https://doi.org/10.1007/s40279-021-01490-1), [Pritchard and Pak, time-poor training](https://www.strongerbyscience.com/training-for-time-poor/),
[Stronger By Science forum discussion](https://www.reddit.com/r/StrongerByScience/comments/1ds5ovc/minimum_effective_dose_training_for_maintenance/).
The forum thread is anecdotal and commenters disagree; no r/weightroom thread was read. Reviewed 2026-12-11.

### `paired-set-efficiency` — moderate (optional time efficiency)
Zhang's meta-analysis supports shorter sessions with paired sets and higher perceived effort. Chronic estimates
have wide intervals; only two studies inform hypertrophy. A non-significant difference does not prove equivalence.
Pair type, rest and equipment access matter. The 2026 paired-set review concerns acute outcomes only. Cowley's
broader review gives no general adaptation advantage to advanced methods. A naturalbodybuilding forum thread
raises equipment-access constraints, not evidence about gains. No fixed recovery-day penalty follows from lactate.
→ Optional user-selected pairs ([#582](https://github.com/droidsam1/overreach/issues/582)); see
[ADR-0067](adr/0067-explicit-accessory-pairs.md). Confirm non-competing accessory intent and equipment access.
Keep heavy/power/priority lifts separate and preserve editable same-exercise recovery. Higher session effort is
not a missed muscular RIR signal. No automatic pairing, pre-fatigue recommendation or extra recovery days.
Refs: [Zhang et al. 2025](https://doi.org/10.1007/s40279-025-02176-8) (results and limitations checked),
[paired-set review 2026](https://pubmed.ncbi.nlm.nih.gov/42783664/) (search abstract only),
[Cowley et al. 2026](https://doi.org/10.1007/s40279-026-02428-1) (abstract/results checked),
[r/naturalbodybuilding](https://www.reddit.com/r/naturalbodybuilding/comments/1kdjgzz/) (post and early replies read;
anecdote). Reviewed 2026-12-11: optional efficiency, no guaranteed equivalent growth or universal time discount.

### `paired-set-policy` — heuristic
Eligibility uses known accessory profiles and disjoint primary/secondary muscle mappings, excluding broad,
unknown or internally inconsistent mappings and declared strength priorities. The athlete confirms accessory
intent and equipment access. These exclusions are conservative product scope, not a validated suitability test.
Transition starts at 30 seconds; round rest starts at the longer normal rest. Each exercise's normal rest
(including routine overrides) initializes its separately editable recovery reference. The timer takes the larger
of transition/round rest and the next exercise's remaining recovery. Unequal tails use solo recovery.
Duration simulates this same schedule using 20–45 seconds per set. Possible savings include zero and compare
serial and paired schedules at matching set durations; no percentage discount. Setup, queues and warm-ups are
excluded. These exact defaults and bounds are not empirically calibrated predictions.
Refs: [Iversen et al. 2021](https://doi.org/10.1007/s40279-021-01490-1) (superset/rest sections),
[NSCA time-efficient training](https://www.nsca.com/education/articles/ptq/time-efficient-training)
(practitioner example distinguishes pair and round rest; does not validate our defaults),
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/) (set structure lacks consistent adaptation benefit),
and the Zhang/Cowley/forum sources above.
Reviewed 2026-12-11, adversarial check (ADR-0052): rejected equal-growth and guaranteed-savings interpretations;
kept eligibility, 30-second transition, normal-rest round default and set-duration bounds labelled heuristics.
Zhang's acute RPE/lactate differences do not validate muscular RIR conversion or a recovery-day penalty. ACSM and
Cowley do not support general adaptation superiority. Iversen and NSCA support practical optional use, not exact
thresholds. Crowded-gym reports support an explicit unpair fallback only. The 2026 acute review was available as
search abstract; it supplies no chronic claim. Residual uncertainty: individual tolerance, real equipment delays,
long-term outcomes and estimate calibration. Advice shows the shared disclaimer; no diagnosis.

### `time-limited-strength-session` — heuristic
When time is limited, preserve athlete-confirmed priorities and offer fewer later accessory sets rather than an
all-or-nothing session. Pritchard recommends flexible set ranges; Iversen reviews low-volume/time-efficient training.
These support offering a practical option, not an algorithm's exact trimming order or equivalent growth.
→ Current-session preview ([#583](https://github.com/droidsam1/overreach/issues/583)): protect warm-ups/completed work and initially the first
min(2, planned remaining) working sets of protected exercises; trim remaining non-priority work with a preview.
The two-set floor, ordering and time estimate are configurable heuristics. Keep loads/effort and normal rest;
existing recovery caps still apply. Say when protected work exceeds the time budget. User may decline or edit.
Refs: [Pritchard](https://www.strongerbyscience.com/adaptable-training-program/) (flexible-set section read),
[Iversen et al. 2021](https://doi.org/10.1007/s40279-021-01490-1) (relevant sections checked).
Reviewed 2026-12-11: useful coaching default, no guaranteed finish time or minimal-effective-dose claim.
Implementation review: the latest non-priority sets are removed first, then excess priority sets above the floor.
Non-priority work retains one pending set unless omission is explicitly enabled. Manually edited rows, completed
sets and warm-ups are fixed. Completed work is excluded from remaining-time estimates. Explicit rests are retained;
rep-based/unknown duration uses the shared 30-second allowance, with both sides counted for unilateral work.
Adversarial evidence review: Iversen is a narrative review, not validation of a personal countdown. The
[2026 ACSM position stand](https://pubmed.ncbi.nlm.nih.gov/41843416/) supports priority work early and multiple sets,
and [Pelland 2026](https://pubmed.ncbi.nlm.nih.gov/41343037/) reports diminishing returns, especially for strength;
neither validates this floor, trimming order or equivalent gains with fewer sets. Pritchard is coaching guidance,
not trial evidence. Keep the rule heuristic, show timing uncertainty and the advice disclaimer, require explicit
priorities/confirmation, and reject a budget that retained work exceeds. No compensating effort, rest reduction,
fatigue inference or automatic weekly change. A lower intended dose is excluded from progression comparisons.

### `strength-method-prescription-limits` — moderate (limits; no new rule)
Varovic's 12-study synthesis found mostly trivial regional hypertrophy differences between longer and shorter mean
muscle lengths, with limited separation between conditions. A separate longer-muscle-length review suggests
benefits for fascicle length/size. These outcomes and comparisons differ; neither establishes that all exercises
should use lengthened partials. Cowley finds no consistent general superiority for advanced methods in untrained
to moderately trained adults. Lyristakis' dose model mainly concerns untrained adults and relative strength;
its aggregate arbitrary-unit plateaus cannot become personal session caps. These checks do not prove techniques
are useless; they rule out a supported universal recommendation from the sources examined.
→ No automatic partial-ROM preference, advanced-method ranking or exact optimal-dose calculator proposed.
Refs: [Varovic et al. 2025](https://pubmed.ncbi.nlm.nih.gov/40570881/) (abstract checked),
[longer-muscle-length review](https://pubmed.ncbi.nlm.nih.gov/41646176/) (search abstract checked),
[Cowley et al. 2026](https://doi.org/10.1007/s40279-026-02428-1),
[Lyristakis et al. 2026](https://doi.org/10.1007/s40279-026-02432-5) (results and limitations checked).
Reviewed 2026-12-11: conflicting outcomes and population mismatch prevent stronger automated claims.

## Training focus and blocks

### `loading-by-goal` — strong
Heavier loads generally improve tested 1RM more; hypertrophy is similar across a wide loading range when sets
go to or near failure. The > 60% comparison in older reviews is not a universal boundary for strength gains.
→ Strength focus uses heavy loads; hypertrophy focus is flexible on load.
ACSM 2026 favors ≥ 80% 1RM for maximizing strength. IUSCA recommends a range of loads for hypertrophy,
with moderate loads often more practical. Nuckols' plateau discussion supports trying a different rep range,
while warning that group averages do not establish an individual's response. No app loading threshold changes.
Refs: Schoenfeld et al. 2017, J Strength Cond Res 31:3508 (21 studies); Lopez et al. 2021, Med Sci Sports Exerc;
Schoenfeld et al. 2021, Sports 9:32;
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/);
[IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323);
[Nuckols 2023](https://www.strongerbyscience.com/plateaus-training-intensity/).
Reviewed 2026-12-11: confirmed goal specificity, clarified load boundary; see the
[source pass](#strength-source-pass-2026-12-11).

### `rest-hypertrophy` — moderate
Singer's synthesis suggests a small hypertrophy benefit of rests > 60 s, with overlapping uncertainty and no
appreciable average difference detected beyond ~90 s. This does not establish a universal 90-second ceiling.
→ Hypertrophy starts at 120 s for known multi-joint profiles and 90 s for isolation; these are practical defaults.
IUSCA recommends ≥ 2 min for multi-joint work and permits 60–90 s for single-joint and some machine exercises;
failure sets may need longer. These recommendations challenge treating every exercise alike. ACSM 2026 finds
insufficient hypertrophy evidence on rest. Allow longer rest to maintain performance.
Refs: [Singer et al. 2024](https://doi.org/10.3389/fspor.2024.1429789) (Bayesian meta-analysis, 9 studies);
[IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323);
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/).
Reviewed 2026-12-11: qualified ceiling and exercise dependence; see the [source pass](#strength-source-pass-2026-12-11).

### `exercise-rest-defaults` — heuristic
The shared rest resolver uses 120 s for hypertrophy profiles `primary`, `deadlift`, `compound`, `unilateral`,
`bodyweightStrength` and `assistedBodyweight`; the catalog's unilateral entries are lunges, split squats and hinges.
Only `isolation` is classified as isolation (90 s). `bodyweightAccessory`, `highRepAccessory`, `dynamicCore`,
`isometric`, `power`, `conditioning` and missing/custom unknown profiles fall back to 90 s without claiming a joint
classification. Neither equipment, muscle count nor body region classifies demand. Strength/mixed/endurance retain
180/120/30 s across profiles; absent focus follows hypertrophy. Every explicit routine rest wins, even when shorter.
The timer, logger preview and plan duration use this resolver. Restoring a timer keeps its saved end time and duration;
stored routines and drafts are not rewritten. Athletes can extend or skip rest. Near-failure work or reported poor
readiness may warrant longer rest; the timer does not infer fatigue from short rest or calculate a recovery deadline.
IUSCA's >=2 min multi-joint and 60–90 s single-joint guidance supports the distinction, not the exact profile map.
Singer's overlapping estimates and ACSM's uncertainty refute treating the chosen seconds as optimal adaptation targets.
Refs: [IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323);
[Singer 2024](https://doi.org/10.3389/fspor.2024.1429789);
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/).
Reviewed 2026-12-11 (adversarial): rechecked the position stands and meta-analysis; retained explicit overrides,
ambiguous-profile fallback and heuristic UI wording. Residual uncertainty: progression profiles do not encode joints,
and no exact rest optimum or physiological deadline is established. Coaching defaults remain adjustable.

### `rest-strength` — moderate
Longer rests (3 min vs 1 min) improved strength and hypertrophy in Schoenfeld's trained-men trial.
→ Strength rest 3–5 min remains a practical default, not a proven optimum for all lifters.
NSCA's coaching-education guide gives 2–5 min for strength. ACSM 2026 finds no overall strength difference
between short and long rests in its broader synthesis. A specific trial and pooled results need not agree;
training status, task and maintaining set performance matter. Neither source validates an exact 3-minute minimum.
Refs: Schoenfeld et al. 2016, J Strength Cond Res (RCT);
[NSCA Foundations of Fitness Programming](https://www.nsca.com/contentassets/8323553f698a466a98220b21d9eb9a65/foundationsoffitnessprogramming_201508.pdf)
(2015, strength table; search excerpt only);
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/).
Reviewed 2026-12-11: retained default, recorded committee disagreement; see the
[source pass](#strength-source-pass-2026-12-11).

### `periodization` — moderate
Moesgaard's volume-equated meta-analysis favors periodized over nonperiodized training for 1RM, and undulating
over linear in trained lifters; it finds no hypertrophy advantage. Linear vs daily undulating give similar growth.
ACSM 2026 considers strength evidence insufficient overall and finds no consistent benefit of periodization
when progressive overload is provided. Thus a particular block structure is not established as superior.
→ Block suggestions for strength goals remain an optional programming approach; hypertrophy periodization is optional.
RP's accumulation/deload model is coaching practice, not proof that volume must rise every week or blocks must
end at a fixed interval. Retain moderate for the narrower synthesis; do not extend it to exact block prescriptions.
Refs: [Moesgaard et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35044672/) (35 studies; abstract/search summary checked);
Grgic et al. 2017, PeerJ 5:e3695;
[ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/);
[RP volume landmarks](https://rpstrength.com/blogs/articles/training-volume-landmarks-muscle-growth).
Reviewed 2026-12-11: qualified superiority and removed stale newer-synthesis claim; see the
[source pass](#strength-source-pass-2026-12-11).

### `focus-heuristics` — heuristic
Set classification cut-offs (≤ 6 reps at ≥ 78 % e1RM = strength; ≥ 15 reps = endurance; 60 % majority), streak
lengths, block review points (including 4/6/10 weeks), templates and planned low-stress placement. These are
product defaults, not validated deadlines or fatigue detectors. Continuation remains a valid choice while progress
and recovery are satisfactory; absent observations cannot establish either. Declared/AI blocks retain chosen
intent and timing; competition tapers serve a target date. Reactive deloads require ADR-0036 signals.
Reviewed 2026-12-11 (#580): adversarial check against ACSM 2026 (periodization section), Moesgaard 2022
(abstract), Coleman 2024 (results/limitations) and Bell's Delphi consensus. None validates our exact calendar
or requires cessation for a progressing athlete. Coleman tested cessation, not all reduced-stress approaches.
[NSCA coaching discussion with Bell](https://www.nsca.com/education/podcasts/nsca-coaching-podcast/nsca-s-coaching-podcast-season-9/season-9-episode-18/)
and the existing RP practice support optional planning, not mandatory switches. Residual uncertainty: which
variation or recovery schedule works best for an individual. No optimal replacement calendar is asserted.

## Muscle balance

### `muscle-balance-maintenance` — heuristic
A 32-week trial tested one-third and one-ninth of the previous training dose after 16 weeks of training.
Both reduced doses preserved muscle size gains in younger adults. Older adults lost those gains despite
retaining much of their strength. This provides moderate evidence that maintenance doses can be lower than
growth doses. A short resistance program can also improve 1RM in trained men.
→ Zero direct sets describes the logged stimulus. ~4 fractional sets per week is a heuristic for reviewing
low coverage across training goals. Bickel et al. found that both reduced prescriptions preserved hypertrophy
in young adults, but neither preserved hypertrophy in older adults; strength gains were largely retained across
age groups. The maintenance trials did not establish this cutoff.
Refs: [Bickel et al. 2011](https://pubmed.ncbi.nlm.nih.gov/21131862/),
[Spiering et al. 2021](https://doi.org/10.1519/JSC.0000000000003964),
[Iversen et al. 2021](https://doi.org/10.1007/s40279-021-01490-1),
[Androulakis-Korakakis et al. 2020](https://pubmed.ncbi.nlm.nih.gov/31797219/).

### `muscle-balance-volume` — limited
Baz-Valle et al. suggested 12–20 weekly sets per muscle as a general hypertrophy range in young trained
men. Pelland et al. found diminishing marginal gains as weekly volume rose. Neither establishes a cutoff
in fractional sets for individual lifters.
→ The weekly review levels around 20–22 and 30 fractional sets flag possible diminishing returns.
Refs: [Baz-Valle et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35291645/),
[Pelland et al. 2026](https://pubmed.ncbi.nlm.nih.gov/41343037/).

### `muscle-balance-session-volume` — limited
The Remmert et al. preprint estimated 11 fractional sets per session for hypertrophy (Table 1). Above
that point the model did not give an improvement over its smallest detectable effect more than 50%
probability in any comparison to a higher modeled dose. The estimate quantifies detectability and gives
no physiological ceiling.
→ ~11 fractional sets in one session is a provisional prompt to consider spreading the sets across sessions.
Ref: [Remmert et al. 2025](https://sportrxiv.org/index.php/server/preprint/download/537/1148/1071) (preprint).

### `muscle-balance-push-pull` — heuristic
The shoulder literature on overhead athletes considers rotator-cuff strength ratios. Those measurements
cannot establish a ratio of pressing and pulling sets in recreational strength training.
→ ~0.75 pulling sets per pushing set is a descriptive balance prompt.
Ref: [Cools et al. 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4647145/).

### `muscle-balance-delts` — heuristic
Deltoid EMG varies by exercise and deltoid portion. A within-person trial in 24 trained adults found that
lateral deltoid thickness increased 3.3–4.6% after eight weeks of dumbbell or cable raises. These data give
no weekly set requirement tied to pressing volume.
→ The direct side- and rear-delt review thresholds are heuristics.
Refs: [Campos et al. 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7706677/),
[Youdas et al. 2021](https://pubmed.ncbi.nlm.nih.gov/32940548/),
[Rabello et al. 2024](https://pubmed.ncbi.nlm.nih.gov/39593452/),
[Larsen et al. 2025](https://doi.org/10.3389/fphys.2025.1611468).

### `muscle-balance-pulling-patterns` — heuristic
Exercise selection changes which areas of the upper back and shoulders are recruited. The cited studies
measure acute activation or give exercise selection guidance. They offer no outcome comparison for
including both vertical and horizontal pulling.
→ A pulling pattern absent over two weeks is a prompt to review exercise variety.
Refs: [Youdas et al. 2021](https://pubmed.ncbi.nlm.nih.gov/32940548/),
[Iversen et al. 2021](https://doi.org/10.1007/s40279-021-01490-1).

### `muscle-balance-hamstrings` — limited
Across 8,459 athletes, mostly footballers, van Dyk et al. reported a hamstring-injury risk ratio of
0.49 (95% CI 0.32–0.74) for programs that included Nordics. Transfer to a set-count
rule is limited. Prospective studies and reviews of strength screening report mixed results across tests and
populations.
→ Several weeks of quadriceps work without direct hamstring sets is a descriptive finding about training coverage.
Refs: [van Dyk et al. 2019](https://bjsm.bmj.com/content/53/21/1362),
[Green et al. 2020](https://pubmed.ncbi.nlm.nih.gov/32299793/),
[Lee et al. 2018](https://pubmed.ncbi.nlm.nih.gov/29233665/),
[Opar et al. 2015](https://pubmed.ncbi.nlm.nih.gov/25137368/),
[Opar et al. 2021](https://pubmed.ncbi.nlm.nih.gov/33914283/).

### `muscle-balance-relative-volume` — heuristic
The lifter's median logged volume provides a reference for identifying lower-volume muscle groups.
The fraction of that median used to flag a group is a product default.

### `muscle-balance-regions` — heuristic
An empty upper- or lower-body region describes the recorded or projected training. A preferred
upper-to-lower set ratio has no basis in the reviewed studies.

### `muscle-balance-running` — moderate
Schumann et al. found comparable maximal strength and hypertrophy outcomes for concurrent training and
strength training alone on average, with smaller explosive strength gains. Huiberts et al. found
some subgroup differences, including smaller lower-body strength adaptations in men doing concurrent
training. Strength work can improve running economy. These outcomes provide no conversion between
running distance and muscle-specific resistance sets.
→ Show kilometres alongside lower-body findings as training context.
Refs: [Schumann et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34757594/),
[Huiberts et al. 2024](https://doi.org/10.1007/s40279-023-01943-9),
[Wilson et al. 2012](https://pubmed.ncbi.nlm.nih.gov/22002517/),
[Balsalobre-Fernández et al. 2016](https://pubmed.ncbi.nlm.nih.gov/26694507/),
[Blagrove et al. 2018](https://doi.org/10.1007/s40279-017-0835-7).

Reviewed 2026-11-27. See [ADR-0047](adr/0047-muscle-balance-alerts.md) for rollout criteria.

## Training plans

### `frequency-volume-equated` — strong (hypertrophy principle, conditional on volume)
With weekly volume equated, frequency has little independent effect on hypertrophy; strength may benefit from
more frequent practice. Pelland's volume-adjusted analysis agrees in direction, with diminishing returns for strength.
This does not predict equal outcomes when fewer sessions also remove working sets.
→ The missed-session follow-up offers a simpler reduced-dose option, with before/after target-rotation working
sets and fractional muscle sets. It changes cadence only and never redistributes sets. The adherence proposal is
labelled heuristic; this frequency evidence explains the trade-off, not equal gains after losing sets. Optional
sessions are excluded from target averages. Missing inputs or unsupported temporary prescriptions suppress numbers.
Refs: Schoenfeld, Grgic & Krieger 2019, J Sports Sci 37:1286; Grgic et al. 2018, Sports Med 48:1207;
Saric et al. 2019, J Strength Cond Res 33:S122;
[Pelland et al. 2026](https://doi.org/10.1007/s40279-025-02344-w)
([full-text copy](https://www.fisiologiadelejercicio.com/wp-content/uploads/2025/12/The-Resistance-Training-Dose-Response.pdf),
results and limitations checked).
Reviewed 2026-12-11 (#579): adversarial check against Pelland's full-text results and limitations and
[Pritchard's practical prioritization guidance](https://www.strongerbyscience.com/adaptable-training-program/).
Rejected equal-strength and equal-hypertrophy promises after removing sets; even equal total sets do not ensure
equal per-muscle work. No redistribution or new dose threshold is offered. Group averages cannot predict an
individual's response; a base-rotation projection is not a forecast of completed work or gains.

### `retraining-after-break` — moderate
A break of up to ~10 weeks lowers strength and size, but they come back quickly with retraining, and after a
second training block the outcomes match continuous training. Strength is kept better than size. Evidence on how
long gains last without training is thin and mostly in untrained or older people.
→ After 14 days or more without strength sessions, the follow-up says to keep the plan and ease back in, rather
than restart or shorten it.
Refs: Halonen et al. 2024, Scand J Med Sci Sports 34:e14739 (RCT, n = 55); Ogasawara et al. 2011, Clin Physiol
Funct Imaging 31:399 (randomised, PubMed 21771261); Encarnação et al. 2022, Muscles 1:1 (systematic review); Grgic 2022, Int J Environ Res
Public Health 19:14048 (meta-analysis, older adults). Reviewed 2026-11-19.

### `return-session-dose` — heuristic

An optional first session after a detected strength break lowers target RPE by one, keeps the routine and rep
targets, and calculates corresponding loads through the existing load model. The athlete must accept it. It is not
offered during an accepted deload or a planned week with fewer sets or easier efforts, where it would be the harder
session.
This is a product starting option, not a validated return protocol. Halonen's ten-week detraining trial in
previously untrained adults supports recovery of adaptations with retraining, but does not establish a safe
dose, a one-RPE reduction, or a ramp length after a short vacation. Coleman tested complete cessation during
one week, not a lighter return week. Explicit planned return weeks are allowed without the 14-day threshold;
illness continues through symptom-led guidance. No automatic multiweek progression follows from either reason.
[Halonen 2024](https://doi.org/10.1111/sms.14739) ·
[Coleman 2024](https://doi.org/10.7717/peerj.16777). Reviewed 2026-12-10.

### `illness-return` — limited
For acute respiratory illness in athletes, return to training is decided by symptoms, severity and warning signs,
not by a fixed timeline; most cases cost a few days.
→ A recent "ill" check-in replaces every other proposal with "rest until the symptoms ease, then come back
gradually". The app never says when it is safe to train: it is not a medical device.
Refs: Schwellnus et al. 2022, IOC consensus, Br J Sports Med 56:1066; Snyders et al. 2022, Br J Sports Med
(systematic review, 54 studies). Reviewed 2026-11-19.

### `easy-run-example` — heuristic

Today can offer conversational running on green or amber days with usable recovery data. Green needs recent
comparable HRV or sleep. Amber needs an active HRV, resting heart rate or sleep signal. Severe soreness, a symptom
reason to skip training or a run already completed today suppresses the example. An explicit running rest day is
respected, and an event today or tomorrow takes precedence. Review multiple due runs in Plan. A confirmed link
counts as a completed run even during a source outage. Green keeps planned quality and long runs in place.
The athlete can apply a suggested same-day easy session from Today. Plan rechecks available space before saving
a suggested move. The search uses an empty running slot two to seven days away and leaves one day on either side
of a hard run or event. That spacing is a schedule heuristic.

Duration uses the lower median of the last five or fewer measured runs in 28 days, with at least one within 14 days.
Use three quarters of that duration on amber and cap by the relevant planned duration when available. The example
is capped at 30 minutes, 20 for a pain-free objective or 15 before a next-day quality or long run, with a 5-minute
minimum. Balanced and strength-first plans also use the lower cap around dated strength, and put today's strength
session ahead of an optional run. Without a fresh run or a nearby key session, the optional cue uses familiar
duration chosen by the athlete. Goal time is displayed in Plan
as an ambition and never used to set the easy pace. The time limits, cutoffs and goal-specific cap are conservative
product defaults. Talk-test studies support the intensity cue. HRV-guided endurance research supports considering
individual changes but does not validate these specific wearable or dosing cutoffs. Reviewed 2026-11-20.
[Talk-test study](https://pubmed.ncbi.nlm.nih.gov/18277826/) · [Individual endurance training trial](https://pubmed.ncbi.nlm.nih.gov/26909534/) · [Single-session running exposure cohort](https://bjsm.bmj.com/content/59/17/1203)
**Spacing and effort.** In [the two rotation histories](coaching-findings.md#recovery) the calendar establishes a window between lifts. It cannot establish fresh legs. The optional example and the logged session target can differ. The accompanying explanation should name the scheduling constraint and any reported limitation.

**Review for #964.** The [self-report systematic review](https://pubmed.ncbi.nlm.nih.gov/26423706/) supports
considering the athlete's report alongside other measures. The [talk-test study](https://pubmed.ncbi.nlm.nih.gov/18277826/)
supports the conversational effort cue. Neither validates a 15-minute cap or the amber eligibility gate.
The [concurrent-training review](https://pubmed.ncbi.nlm.nih.gov/34757594/) does not establish next-day freshness
from calendar spacing. Keep the existing dose and eligibility heuristics, name the projected session and
reported heavy legs, and explain when a subjective report alone lacks the active usable signal required for an
amber example. The exact thresholds and individual recovery remain uncertain. Symptom escalation remains in force.

### `run-walk-progression` — heuristic

For a pain-free running goal, Today can show a small run/walk example in distance blocks, for example
"3 × (1.25 km easy · walk 0.25 km) · 0.3 km easy". Pace is never the target, because outdoor runs have stops and pace
changes.

**Session ceiling (cohort evidence).** The whole session, walking included, stays within 10% of the longest run of
the last 30 days and never passes the goal distance. In a Garmin cohort of 5,205 runners followed for 18 months,
single sessions more than 10% longer than the longest run of the previous 30 days had higher overuse-injury rates
(adjusted hazard rate ratios 1.64 for 10–30%, 1.52 for 30–100% and 2.28 for more than 100%). Week-to-week ratios
showed no association and the acute:chronic workload ratio showed an inverse one, so Overreach does not cap weekly
volume. Older evidence agrees that weekly rules are weak: the 10% weekly rule did not reduce injuries in a randomized
trial of 532 novices (20.8% vs 20.3%), and a novice cohort linked only increases above 30% over two weeks to some
injury types. The cohort is observational, with self-reported injuries; the 10% cut-off was chosen by its authors.

**Inside the ceiling (heuristic).** Progress turns walking into running. The running stretch starts from the longest
continuous running segment without reported pain: Garmin's run/walk detection (`RWD_RUN`) when the watch provides it,
or the whole run when the athlete says they ran it all without walking; otherwise it is unknown and does not grow
from that run (self-reported continuity has not been studied here). After a run without reported pain it grows by 0.25 km and repeats with the athlete's own
typical walk break (Garmin `RWD_WALK`, 0.1 to 0.5 km, 0.25 km by default) until the ceiling. A new runner begins with
0.5 km of running, a 0.5 km walk and 0.5 km of running. A run holds the progression, repeating the last tolerated
session, when its pain was above 3/10 (a configurable product default), did not settle by the next morning, or was
not yet confirmed as settled; two holds in a row shorten the stretch by 0.25 km and the session to 90% of the longest
tolerated run. Pain up to the threshold that settled by morning does not hold. Older yes/no answers keep the cautious
reading: any pain holds. A confirmed run that meets the goal ends the progression. The stretch step, walk lengths,
the 14-day gap, the 3/10 threshold and the step back are conservative product defaults, not research findings.
Pain-monitoring models accept mild pain (up to 5/10) that settles by the next morning in Achilles tendinopathy
rehabilitation; Overreach uses the lower 3/10 because it is not tied to one injury. Pain is asked after any recorded
run when the goal aims for pain-free running, with or without a plan: 0–10 during and after, and the next day
whether it settled. The answer is stored by run (activity id and source). The goal-met rule is unchanged: a
pain-free goal still needs no pain. The wording follows the evidence review of [ADR-0052](adr/0052-evidence-review-instead-of-clinical-sign-off.md). Not medical
advice: pain that persists belongs with a clinician. Decision record: [ADR-0043](adr/0043-running-dose-single-session-ceiling.md). Reviewed 2026-11-23.
The AI plan import preview applies the same `SessionCeiling` check to the runs a plan adds, as a warning that does not
block the import ([ADR-0054](adr/0054-hybrid-plans-from-ai.md)).
[Single-session spike cohort](https://doi.org/10.1136/bjsports-2024-109380) · [Graded novice programme trial](https://doi.org/10.1177/0363546507307505) · [Weekly progression cohort](https://www.jospt.org/doi/10.2519/jospt.2014.5164) · [Pain-monitoring model trial](https://doi.org/10.1177/0363546506298279)
**What the file establishes.** [The sparse and continuous recordings](coaching-findings.md#running) both end at 2 km. The sparse file supports the total, while the continuous control supplies the run block and symptom answers. Keep an absent report separate from a recorded zero. The words “without reported pain” describe the filter. They cannot establish that the athlete experienced none.

### `single-session-ceiling` — limited

Plan warns when a dated run is planned more than 10% longer than the longest session of the 30 days before it, and
offers to shorten it to that ceiling (rounded down to 100 m). It is a warning, never a block. Source: the Garmin
cohort of 5,205 runners in `run-walk-progression` (Frandsen et al., BJSM 2025), where single sessions more than 10%
over the longest run of the previous 30 days had higher overuse-injury rates (adjusted hazard rate ratios 1.52–2.28),
and week-to-week ratios showed no association. As in that study, runs that start less than 15 minutes after the
previous one ended count as one session. A run planned only by duration is converted with the pace of the last 30
days. Runs planned earlier in the calendar count for later days, so a plan that grows by up to 10% per session passes;
races keep their distance and are not flagged. Without any recorded or planned run in the window there is no ceiling.
The evidence is observational, with self-reported injuries, and the 10% cut-off was chosen by the authors. Decision
record: [ADR-0043](adr/0043-running-dose-single-session-ceiling.md). Reviewed 2026-11-23.
[Single-session spike cohort](https://doi.org/10.1136/bjsports-2024-109380)

### `novice-running-programmes` — limited (no rule)

Beginner programmes lose many people and injuries are common: 27.3% completed a modified 9-week Couch-to-5k with 19%
injured (110 adults), 10.9% of 1,696 novices were injured in a supervised 6-week programme, and injury was the main
reason given for stopping within 26 weeks. A graded 13-week plan did not reduce injuries against an 8-week plan. No
trial found compares run/walk with continuous running in novices, or tests planned lighter weeks. No programme length,
frequency or completion chance follows for an individual. Abstracts, with passages of Relph's full text. Plan:
[continuous 5 km](design/continuous-5k.md). Not medical advice. Reviewed 2026-12-03 (adversarial check by the author
and an independent AI reviewer, [ADR-0052](adr/0052-evidence-review-instead-of-clinical-sign-off.md)).
[Relph et al. 2023](https://doi.org/10.3390/ijerph20176682) ·
[Kluitenberg et al. 2015](https://doi.org/10.1111/sms.12346) ·
[Fokkema et al. 2019](https://doi.org/10.1016/j.jsams.2018.06.003) ·
[Buist et al. 2008](https://doi.org/10.1177/0363546507307505)

### `running-injury-exercise-prevention` — limited (no rule)

Whether strength or other exercise reduces running injuries is unsettled. A meta-analysis of 9 RCTs found no overall
reduction, with a post hoc benefit in supervised programmes (three small trials) and seven trials at high risk of
bias. A later RCT in 325 novices found
fewer lower-limb injuries with physiotherapist-guided hip and core work (HR 0.66), not with ankle and foot work.
A self-directed programme in 720 first-time marathoners did not reduce overuse injuries that stopped them finishing.
Do not tell the athlete that lifting prevents running injuries. Abstracts, with passages of Wu's full text. Reviewed
2026-12-03 (adversarial check by the author and an independent AI reviewer, ADR-0052).
[Wu et al. 2024](https://doi.org/10.1007/s40279-024-01993-7) ·
[Leppänen et al. 2024](https://doi.org/10.1136/bjsports-2023-107926) ·
[Toresdahl et al. 2020](https://doi.org/10.1177/1941738119877180)

### `easy-strength-example` — heuristic

When Today opens a scheduled lift with a light-effort cue, the athlete can compare the actual original and
light targets before starting. The optional light target uses the existing RPE 6 ceiling, retaining any
stricter cap. For loaded, unassisted exercises the starting load is scaled using the app's estimated
repetition-to-load relation and rounded to the equipment increment. This is a heuristic starting estimate,
not a measured capacity. The 2024 scoping review of repetitions-in-reserve scales supports their use for
load regulation while noting lower prediction accuracy farther from failure
(https://pubmed.ncbi.nlm.nih.gov/38563729/). The athlete can adjust or stop based on how the set feels.
An accepted ceiling prevents automatic increases and persists with the draft.

On an amber day with no strength workout detected today, Today can show a separate light example. The next
undated routine supplies the reference, using ordinary progression targets. If it has no recently performed
exercises, a recent logged session supplies examples instead. A session with insufficient information falls back
to an effort cue. Workouts already logged today or captured by the watch suppress the example.

The defaults are up to three exercises performed in the last 42 days, up to two working sets per exercise
(roughly half the reference, with one as the minimum), repetitions within the reference and recent exposure,
and at least four repetitions in reserve. A lower reference effort is respected. A starting load requires a
recent session with enough working sets at or below the effort ceiling, at least as many reps per set, and
recorded weights at or below the lowest reference weight. Use the lightest qualifying weight in that session.
When those data are missing, use the effort cue. Today's effort takes precedence over the starting load.

Today compares a dated routine on amber days. Without one, the athlete asks for the example and can use the next
routine, the next workout in their rotation or a recent workout (ADR-0033). The example creates no session and
leaves the rotation in place. An explicit strength rest day, a pending race today without a dated lift, or
strength work already recorded today suppresses the opt-in. Reduced volume and effort are used in deload practice.
The studies support neither the exact thresholds nor prescribing this example from HRV. Reviewed 2026-11-21.
[Deload consensus](https://doi.org/10.1186/s40798-023-00633-0) · [Athlete survey](https://pubmed.ncbi.nlm.nih.gov/38499934/) · [Repetitions in reserve](https://pubmed.ncbi.nlm.nih.gov/27531969/)
**Workout entry.** A light example is a reference. In [the short-sleep case](coaching-findings.md#recovery), the routine still opens at RPE 9. A distinct, active leg-response ceiling enters the logger and prevents an increase even after two easy sets. The replay verifies the handoff and leaves the optimal target open.

### `plan-adherence` — heuristic
A break is 14 days without strength sessions; low adherence is under two thirds of planned sessions over the last
two finished weeks of a block; the proposed frequency is the sessions actually done per week, rounded up;
missed sessions add whole weeks to the block, at most 4 in all, and each missed week is offered once. All
configurable. Reviewed 2026-11-19.

### `missed-session-handling` — limited
Missed sessions are not made up by adding volume. Supporting (easy) sessions are let go; a missed key session moves to
a free, well-spaced day only when one exists; nothing is made up after an illness or in the last week before a race.
- Short gaps cost little and long ones cost more: in 300,000 recreational marathoners (Strava, 2014–2017), training
  breaks of 7 days or more went with 5–8 % slower finishes than the same runners' undisrupted marathons, more for men,
  faster runners and breaks close to race day; over half had breaks of up to 6 days (Feely et al. 2023, observational,
  within-runner comparison, no randomisation).
- Fitness is kept for weeks on much less training when intensity is kept: endurance for up to 15 weeks with as few as
  2 sessions a week or 33–66 % less volume, strength and size (younger adults) for up to 32 weeks with 1 session a
  week and 1 set per exercise (Spiering et al. 2021, narrative review; little data in athletes; the endurance data
  date back to small 1980s studies).
- No trial compares making up missed sessions with skipping them. Not cramming follows coaching practice and the
  single-session spike data in `single-session-ceiling`; it is a judgement, not a tested intervention.
- Illness: return is symptom-led and gradual (`illness-return`), so sessions missed while ill are not made up.
Refs: [Feely et al. 2023](https://doi.org/10.3389/fspor.2022.1096124) ·
[Spiering et al. 2021](https://doi.org/10.1519/JSC.0000000000003964). Reviewed 2026-12-08.

**Interrupted-week explanation (#1043).** Reviewed 2027-01-01 under ADR-0052. The count compares required
sessions only and makes no inference about a plateau or the cause of an absence. Planned reductions and
maintenance intent are respected. Showing the latest finished week and suppressing resolved prompts are
presentation heuristics. The no-catch-up suggestion follows `missed-session-handling`; no trial establishes
an optimal response to one missed week. Illness uses `illness-return` and reported warning signs take
precedence using `readiness-reported-symptoms`. The [IOC consensus](https://doi.org/10.1136/bjsports-2022-105759)
supports individualized assessment and stopping for concerning symptoms. [NHS chest pain](https://www.nhs.uk/symptoms/chest-pain/)
and [breathlessness](https://www.nhs.uk/symptoms/shortness-of-breath/) support urgent escalation for persistent
chest discomfort or severe breathing difficulty. Reports cannot establish a diagnosis or clearance.

### `week-replan` — heuristic
What the rest-of-week re-plan (ADR-0057) does with the athlete's priorities. Races are key; quality runs are key
unless strength comes first; dated strength is key unless running comes first; easy runs support; optional runs are
never missed. Triggers: a missed non-optional session in the last 6 days, 3 or more consecutive amber or red days, an
ended sick check-in in the last 7 days. A low-readiness streak moves a key quality run in the next 2 days to a fresher
day when one fits, otherwise it becomes an easy run of at most 30 minutes; after an illness the quality runs of the
2 following days become easy. Spacing reuses `hybrid-priority-spacing` and `concurrent-lower-body-run`
(`EasyRunAdvisor.canReschedule`); a race ahead keeps its last 7 days free of moved long runs and its last 2 free of
moved quality runs (`hybrid-race-taper`).
Readiness-guided training adjusts the coming days' intensity: in HRV-guided endurance trials it beat predefined plans
on submaximal markers (medium effect) and slightly, not significantly, on performance and VO₂peak, with fewer
non-responders (Düking et al. 2021; Manresa-Rocamora et al. 2021, both meta-analyses of small trials). No trial
re-plans a whole hybrid week, and none uses a traffic-light streak, so the streak length, the 2-day window and the
30-minute cap are product defaults (`WeekReplanner.Settings`).
Refs: [Düking et al. 2021](https://doi.org/10.1016/j.jsams.2021.04.012) ·
[Manresa-Rocamora et al. 2021](https://doi.org/10.3390/ijerph181910299). Reviewed 2026-12-08.
**Weekly move costs (#1025).** Among feasible slots, prefer less displaced required work, treating unknown
duration conservatively. Then compare next-key compatibility and demanding sessions on consecutive days.
Equal costs use the earliest date. This ordering is a product heuristic. Concurrent-training research does
not validate these tie-breakers or establish a personal wait time. The systematic review by Schumann et al.
found greater attenuation of explosive strength in same-session training, with uncertainty across
other outcomes. The 2026 umbrella review reports no significant sequence effect overall.
[Schumann et al.](https://pubmed.ncbi.nlm.nih.gov/34757594/) ·
[Umbrella review](https://pubmed.ncbi.nlm.nih.gov/41762427/). Matched historical pairings provide
context only when feasible slots tie. Planned order and interval remain unknown. Reviewed 2026-12-31.
**Race-week effort review (#961).** Compare proposed quality sessions with recorded runs in the last
28 days with athlete-reported RPE of at least 7 and at least the proposed duration. Comparable effort
must be within the last 7 days to support an unchanged race-week move. Whole-session
RPE and duration are imperfect proxies for interval work. Unknown effort or missing history prompts an
easier option or keeping the current plan. These thresholds are product heuristics, not validated
tolerance limits. A taper meta-analysis supports retaining intensity while reducing volume in trained
endurance athletes, but does not establish a safe catch-up dose after a gap. The comparison cannot
establish individual tolerance. Reviewed 2026-12-27.
[Wang et al. 2023](https://doi.org/10.1371/journal.pone.0282838).

**Placement and dose.** [The two race weeks](coaching-findings.md#running) differ by one slot. With Wednesday open, the planner can place all 45 minutes of intervals after ten days with no recorded running. The check protects the calendar. No estimate of tolerated intensity follows from an open day. A week without a proposed edit can still contain missed work.

## Readiness

The daily traffic light on Today (ADR-0020). Each signal compares today with the person's own baseline; how they
combine is a labelled heuristic.

### `personal-run-hrv-response` — heuristic

Show a descriptive before/after pattern for overnight Garmin RMSSD across comparable moderate runs.
The pilot uses one predefined lag, a 12-bout floor and a ±15% display gate. No study validates those
settings for hybrid athletes. The gate is a conservative product choice for suppressing small
observed patterns. Within-device repeatability and the smallest useful individual change need their
own validation. [Pilot methods](design/readiness-and-hybrid-planning.md#personal-hrv-patterns)

Nuuttila et al. found similar overnight HR and HRV after two standardized low-intensity training
sessions and lower overnight lnRMSSD after a maximal 3000 m trial in small recreational-runner
samples. Their follow-up showed that acute responses depend on measurement window and used half of
each person's baseline variability on the log scale as a smallest worthwhile change. Acute changes
did not track the change in 3000 m performance. Dial et al. found a mean absolute percentage
error of about 10.5% for Fenix 6 RMSSD against ECG in a small healthy adult sample. That comparison
measures agreement with a reference device. It leaves the typical within-device night-to-night
error and an individual change threshold unresolved. Dial et al. excluded Garmin from the resting
HR comparison, so the pilot uses device-reported resting HR only to screen run intensity.
[Nuuttila et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35894977/) ·
[Nuuttila et al. 2024](https://doi.org/10.1186/s40798-024-00779-5) ·
[2024 citation correction](https://doi.org/10.1186/s40798-024-00806-5) ·
[Dial et al. 2025](https://doi.org/10.14814/phy2.70527) ·
[ACSM position stand](https://pubmed.ncbi.nlm.nih.gov/21694556/)

A large observational wearable study associated later and harder exercise with lower nocturnal HRV
and shorter sleep. Timing and intensity can therefore confound this pilot's comparisons. Menstrual
phase can shift HRV. Repeated observations from one athlete can share period, carryover and serial
effects. A pre-post comparison without a control night can also pick up regression to the mean and
the athlete's choice of when to run. The pilot fixes the window, restricts the bout and measurement
conditions, and reports the observed interquartile range. The insight supplies descriptive context.
[Leota et al. 2025](https://pubmed.ncbi.nlm.nih.gov/40234380/) ·
[Schmalenberger et al. 2019](https://pubmed.ncbi.nlm.nih.gov/31726666/) ·
[Serial correlation methods](https://pmc.ncbi.nlm.nih.gov/articles/PMC10081537/) ·
[Atkinson and Batterham 2015](https://doi.org/10.1113/EP085070)

Reviewed 2026-12-09. Searched for newer syntheses and primary studies on within-person methods, nocturnal
measurement error, HRV-guided prescriptions and performance prediction. An endurance prescription trial
used nocturnal HRV alongside perceived recovery and an HR–speed index, so it leaves the contribution
of HRV alone unresolved. The methodological meta-analysis found small, uncertain endurance effects.
A small study in resistance-trained men found that acute HRV and squat velocity recovery were unrelated
after an exhaustive session. These studies support keeping performance prediction and personal threshold
calibration outside the pilot. [Nuuttila et al. 2022 training trial](https://pubmed.ncbi.nlm.nih.gov/35975912/) ·
[Manresa-Rocamora et al. 2021](https://pubmed.ncbi.nlm.nih.gov/34639599/) ·
[Resistance exercise study](https://pubmed.ncbi.nlm.nih.gov/32079921/).

### `readiness-hrv` — moderate
HRV-guided training (train hard while the 7-day rolling ln HRV is inside the personal normal range, easy when it
drops below) gives similar or slightly better endurance and VO2max changes than predefined plans, with fewer
non-responders and better vagal HRV; effects on performance are trivial to small and the trials are few.
A 7-day rolling average is more valid than a single morning value, and needs at least ~3 valid nights a week.
The one RCT of HRV-guided resistance training found no advantage for strength or muscle (small sample, older
women), so HRV only moderates intensity here and never decides the strength plan alone.
→ Baseline = mean ± 0.5 SD of ln nightly HRV over the previous 60 days (≥ 14 nights); signal when the 7-day mean
(≥ 3 nights) is below that range. Apple Watch reports SDNN, not RMSSD, and wearable HRV agrees only loosely
with chest-strap references: the same personal-range rule is applied to whatever the source reports, which is a
heuristic transfer, and only ever within one statistic (`hrv-metrics`).
→ Readiness reports the number of comparable daily readings actually used in the rolling window and indicates
when either window has insufficient coverage. Missing, non-positive and non-finite values are excluded. The
calendar windows retain their existing overlap, and the displayed count does not change the decision threshold.
→ The Today details distinguish observed readings, the app's reference window and the remaining uncertainty about
the cause. Recent workouts are aligned by local date to the latest comparable reading. Date order does not establish
the precise sleep or measurement interval. For easy-run copy, conversational effort is a practical cue rather than
a conversion to a particular zone system. [Foster et al., talk-test study](https://pubmed.ncbi.nlm.nih.gov/18277826/)
Refs: Düking et al. 2021, J Sci Med Sport 24:1180 (meta-analysis, wearables); Manresa-Rocamora et al. 2021, Int
J Environ Res Public Health 18:10299 (meta-analysis); Granero-Gallegos et al. 2020, Int J Environ Res Public
Health 17:7999 (meta-analysis); Vesterinen et al. 2016, Med Sci Sports Exerc 48:1347 (RCT, SWC protocol); Plews
et al. 2012, Eur J Appl Physiol 112:3729 (7-day rolling average); Front Physiol 2024, 15:1472702 (RCT,
HRV-guided resistance training, n = 21); Sensors 2024, 24:6220 (Apple Watch HRV validity). Reviewed 2026-11-19.

### `hrv-metrics` — strong
RMSSD and SDNN are different statistics: RMSSD reflects beat-to-beat (vagal) variation, SDNN the total variation
over the recording, and both depend on recording length. Their values and norms differ, so a baseline built with one
cannot judge the other. Garmin reports nightly RMSSD (Personal API `lastNightAvg`); Apple Health stores
`heartRateVariabilitySDNN` from short Apple Watch readings. Athlete monitoring is usually built on ln RMSSD.
→ Each statistic is its own series (`hrvRMSSDMs`, `hrvSDNNMs`); readiness judges one series and Today's 7-day
average uses one statistic, never mixing or converting them. A new watch builds its own baseline (14 nights) instead
of causing a false drop or rise (ADR-0024, ADR-0025). Refs: Task Force of the ESC and NASPE 1996, Circulation 93:1043 (standards); Shaffer &
Ginsberg 2017, Front Public Health 5:258 (review of HRV metrics and norms); Plews et al. 2013, Sports Med 43:773
(ln RMSSD for athlete monitoring). Reviewed 2026-11-20.

### `hrv-metric-type` — moderate
SDNN and RMSSD measure different things (overall vs beat-to-beat variability; short-term SDNN tracks LF power,
r = 0.90–0.94), RMSSD is the more robust metric in short recordings, and no conversion between them exists.
Wearable HRV is comparable only within one device and one metric.
→ Apple Watch SDNN and Garmin RMSSD are separate series, both kept when a night has both; when both can be compared
the rule uses RMSSD, the better-supported input (ADR-0025, [research note](design/hrv-sources.md)).
Refs: Esco 2026, J Funct Morphol Kinesiol 11:304 (narrative review); Shaffer & Ginsberg 2017, Front Public Health
5:258 (review); Munoz et al. 2015, PLoS One 10:e0138921 (n = 3,387); Doherty et al. 2025, Transl Exerc Biomed
(review of 14 composite scores). Reviewed 2026-11-20.

### `wearable-hrv-validity` — moderate
Wrist HRV is inaccurate in absolute terms but reliable enough for a personal trend. Nocturnal RMSSD vs chest-strap
ECG (536 nights): Garmin Fenix 6 CCC 0.87, MAPE 10.5 %, behind Oura (0.97–0.99) and WHOOP (0.94); against each
person's own baseline (nightly Z-scores) Garmin agreed least (CCC 0.77). Garmin Elevate v4 (short supine and seated
recordings): test–retest ICC 0.84 / 0.79, proportional bias, individual errors from −43 % to +118 %. Apple Watch
S9/Ultra 2 SDNN from 5-minute morning Breathe readings: −8.3 ms bias, limits of agreement −53.8 to +37.2 ms, MAPE
28.9 %, outside a ±10 ms equivalence margin; no validation of the passive nocturnal SDNN (3–4 spot readings a
night) that Health stores.
→ Interpret wearable HRV against the person's own baseline for the same device. The use of passive Apple Watch
SDNN in the readiness rule remains a heuristic transfer. Refs: Dial et al. 2025, Physiol Rep 13:e70527;
Sensors 2026, 26:6549 (Elevate v4, n = 23);
O'Grady et al. 2024, Sensors 24:6220; Miller et al. 2022, Sensors 22:6317. Reviewed 2026-11-20.

### `hrv-nocturnal` — moderate
Nocturnal HR and RMSSD are reliable, have a low typical error and respond to the preceding training load; their
response to two weeks of overload tracked 3000 m performance changes, while morning values responded differently.
→ Nightly averages are a valid input for the 7-day rolling rule. Refs: Nuuttila et al. 2022, Int J Sports Physiol
Perform 17:1296; Nuuttila et al. 2024, Sports Med Open 10:120; Mishica et al. 2022, PLoS One 17:e0262333.
Reviewed 2026-11-20 (full texts checked).

### `composite-scores` — limited
Device scores (Garmin HRV status and baseline, Body Battery, training readiness, other brands' readiness and
recovery) have undisclosed inputs, weights and baselines and no rigorous independent validation; they can change
without notice.
→ Shown as context, labelled as the device's, never a rule input. Refs: Doherty et al. 2025, Transl Exerc Biomed,
doi 10.1515/teb-2025-0001; Garmin HRV status documentation. Reviewed 2026-11-20.

### `hrv-cycle-phase` — moderate
Vagally mediated HRV falls from the follicular to the luteal phase (d = −0.39, 37 studies), and within-person
studies tie it to higher progesterone. → Until phase-aware baselines exist (ADR-0009), for people who track a
natural cycle a low HRV is shown with the cycle as a possible cause (`hrvMayReflectCycle`) and does not count
towards red; other signals still do. Superseded for confident phase estimates by `cycle-phase-baselines`. Refs: Schmalenberger et al. 2019, J Clin Med 8:1946 (meta-analysis).
Reviewed 2026-11-20.

### `readiness-resting-hr` — limited
Short-term overload raises resting HR moderately, longer overload does not, and changes must be read together with
other signs; daily resting measures are most useful next to training logs and questionnaires.
→ Signal when today's resting HR is ≥ 5 bpm above its 60-day mean (≥ 14 nights). The 5 bpm threshold is a
coaching default (configurable). Refs: Bosquet et al. 2008, Br J Sports Med 42:709 (systematic review, PubMed
18308872); Buchheit 2014, Front Physiol 5:73 (review). Reviewed 2026-11-19.

### `readiness-sleep` — moderate
Acute sleep loss lowers performance: about −3 % for maximal strength and more for endurance and
strength-endurance, with high heterogeneity; the effect likely grows over several short nights. Athletes often
sleep < 7 h, and sleep need is individual rather than a fixed 7–9 h.
→ Signal when last night was under 6 h (configurable; a personal sleep baseline is a later refinement).
Weekly view (Recovery, no readiness signal): over the last 7 days the app shows nights with valid data, nights under
6 h and the median night, and a tip when the median is under 7 h ("most adults do best with 7 h or more"). Shorter
actigraphy sleep went with more clinical colds after rhinovirus exposure ([Prather et al. 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4531398),
adults, not athletes), and a 2024 consensus statement associates under 7 h a day with more injury in athletes (cited
in the task for issue #412; add the exact reference when re-reviewed). These are associations: the copy shows
coverage, not a score, and does not claim that sleep prevents illness or injury. Nights without data are never
counted as short. Sleep need is individual.
Refs: Craven et al. 2022, Sports Med 52:2669 (meta-analysis); Walsh et al. 2021, Br J Sports Med 55:356 (expert
consensus); Prather et al. 2015. Reviewed 2026-11-19; weekly view 2026-12-02.

### `readiness-subjective` — moderate
Self-reported well-being responds to acute and chronic training load more sensitively and consistently than common
objective markers, and the two often disagree, so both are worth collecting.
→ Check-in energy ≤ 2 / 5 and soreness 3 / 3 are one signal each. Optional one-tap stress (1–5) and sleep quality
(1–5) scales are context only: neither moves the readiness colour. Stress 4 or 5 counts as "yes" for the life-stress
rule of `deload-life-stress` over 14 days (the latest answer wins; the scale beats the yes/no question of the same
day). Their 14-day averages are shown in the recovery explanation from 5 answers. Cut-offs are heuristics; custom
short scales lack strong validation (`check-in-brief-questions`). Refs: Saw, Main & Gastin 2016, Br J Sports Med
50:281 (systematic review, 56 studies). Reviewed 2026-11-19.

### `readiness-context-prompt` — heuristic

Compared HRV below range and resting heart rate above range prompt a question about symptoms that affect
training. Recent pain reported on a linked run prompts a question about worsening pain or changes in stride.
A positive answer favors skipping the session. Rehabilitation protocols use these observations to guide running
progression. The choice to skip the session and the prompt window are coaching heuristics.
With a low HRV trend, Today asks about fatigue after recorded training or unusual stress when no recent training
was recorded. Low reported energy with a stable comparison and no recent training can also prompt the stress
question. Reported fatigue counts once with the energy scale. Reported stress explains what the athlete felt
and carries zero weight in the readiness level. Negative, unsure and skipped answers preserve the existing
decision. Answers apply only to their calendar day. Reviewed 2026-11-21.
[Daily-life study](https://pubmed.ncbi.nlm.nih.gov/39032150/) · [Brigham and Women's return-to-running guidance](https://www.brighamandwomens.org/assets/bwh/patients-and-families/rehabilitation-services/pdfs/le-running-injury-prevention-tips-and-return-to-running-program-bwh.pdf)

### `readiness-reported-symptoms` — limited

Feeling too unwell to train pauses exercise advice. Fever or feeling ill uses `illness-return`. Chest discomfort,
unusual breathlessness or dizziness takes priority over biometrics and session or warm-up advice. The check-in groups
those symptoms, so the advice calls for medical assessment before exercise and adds an emergency instruction if chest
discomfort persists or breathing is severely difficult. The IOC lists reasons to stop an exercise challenge and seek
assessment in the context of acute respiratory infection. Its exercise challenge for mild cases does not establish a
generic warm-up test for unexplained symptoms. Symptom reports cannot determine a diagnosis or clearance.
Refs: [IOC consensus](https://doi.org/10.1136/bjsports-2022-105759) ·
[NHS advice on chest pain](https://www.nhs.uk/symptoms/chest-pain/) ·
[NHS advice on shortness of breath](https://www.nhs.uk/symptoms/shortness-of-breath/).
Reviewed 2026-12-03. Adversarial review: [ADR-0052](adr/0052-evidence-review-instead-of-clinical-sign-off.md), #449.

### `readiness-combination` — heuristic
Sick in the check-in → red (see `illness-return`). No signal → green; one or more → amber; two or more with at
least one of HRV or resting HR → red. Subjective and sleep signals alone never make it red. Nothing to judge
(no baseline, no sleep, no check-in) → unknown. Phase-aware baselines for naturally cycling users (ADR-0009)
are not applied yet. All thresholds configurable. Reviewed 2026-11-19.
**Signal priority.** The [paired readouts](coaching-findings.md#recovery) put a single low night beside a low week. Adding a short night or a raised resting pulse to the low week changes the action. Identify the additional observation when explaining it. Green with too few comparable readings leaves that metric unresolved. Rest advice and an enforced session limit are separate observations.

#### Why narrative review (#652, 2026-12-12)

The decision comes from Today's action. A completed session or logged rest takes precedence over a green
light. A pending check-in asks for input. Clinical, symptom and limiting pain advice suppress the ordinary
summary, including when biometrics look reassuring. Unknown coverage gives no exercise prescription.
Amber and red reuse the existing effort guidance and supporting reasons. The combination remains a coaching
heuristic. The order and four sentence limit are editorial choices.

- [Manresa-Rocamora et al.](https://pubmed.ncbi.nlm.nih.gov/34639599/) found uncertain performance benefits.
  Reject using high HRV as clearance or reporting one night as a trend. Require the selected series comparison.
- [Bosquet et al.](https://pubmed.ncbi.nlm.nih.gov/18308872/) found pulse changes can overlap daily noise.
  Describe the comparison only. A recorded workout does not establish why a reading changed.
- [Craven et al.](https://pubmed.ncbi.nlm.nih.gov/35708888/) report variable effects of sleep loss.
  Passing the short sleep threshold cannot establish adequate sleep or a personal normal range.
- [Saw et al.](https://pubmed.ncbi.nlm.nih.gov/26423706/) support retaining subjective reports when device
  measures disagree. Cycle and stress context cannot become independent votes. Retain the escalation in
  readiness-reported-symptoms and the shared disclaimer. No reviewed study validates individual daily
  performance forecasts from this combination.

### `readiness-input-quality` — heuristic
Data-quality defaults for the readiness inputs (ADR-0032). HRV outside 3–300 ms, resting HR outside 25–150 bpm and
sleep of 0 h or above 18 h are treated as measurement errors and ignored. Sleep and daytime HRV readings are
separate series, as HRV depends on posture, activity and time of day. An earlier day never stands in for today's
resting HR or sleep. The ranges are wide engineering limits, not physiological norms. Reviewed 2026-11-21.

### `recovery-stress-inference` — limited (no stress rule)
Stress cannot be read from resting HR, HRV or sleep: they move with training, illness, heat, cycle phase, alcohol and
sleep loss. Alcohol raised nocturnal resting HR by about 3 bpm in a smartwatch study and lowered HRV dose-dependently
in about 21,000 wearable users. Garmin stress and Body Battery have no independent validation. Stress response and short
sleep go with injury risk, with small, heterogeneous effects. Self-report tracks load more sensitively than objective
markers (`readiness-subjective`), and no single marker identifies under-recovery (`deload-recovery-signals`).
→ Biometrics prompt a question about the cause; the answer explains the deviation. When HRV is below range or resting
HR above range, the check-in asks what may explain it (alcohol last night, late or heavy meal, heat, travel, poor night,
none of these). A named cause is shown beside the reading ("Your HRV dip may reflect last night's alcohol") as what the
athlete reported, never as fact; it leaves the readiness level unchanged and its days add nothing to the HRV and
resting HR counts of `deload-recovery-signals`. "None of these" explains nothing. The cause list is a heuristic: late
meals and caffeine have no reliable source. No stress is inferred from the device
and no anxiety or depression screen is scored. See [ADR-0049](adr/0049-recovery-stress-and-check-in-questions.md).
Refs: [Saw et al. 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4789708) ·
[Meeusen et al. 2013](https://pubmed.ncbi.nlm.nih.gov/23247672/) ·
[Kellmann et al. 2018](https://pubmed.ncbi.nlm.nih.gov/29345524/) ·
[Ivarsson et al.](https://pubmed.ncbi.nlm.nih.gov/27406221/) ·
[alcohol and nocturnal HR](https://pubmed.ncbi.nlm.nih.gov/40362779/) ·
[HRV-guided training meta-analysis](https://pubmed.ncbi.nlm.nih.gov/34489178/). Reviewed 2026-11-28.

### `check-in-brief-questions` — limited
Brief wellness items (soreness, fatigue, sleep quality, stress, mood; Hooper-style) are widely used and respond to
training load, but custom short scales lack strong validation and no study links them to non-functional overreaching.
No validated cut-off separates DOMS from injury pain on a 0–10 scale; DOMS peaks at 24–48 h and resolves in 5–7 days.
GAD-2 is a clinical screen, not a daily monitoring item.
→ Optional one-tap stress and sleep-quality scales; soreness zone and type only when soreness is 2 or more; pain
that is focal, worsening or over 7 days points to a clinician. Thresholds are heuristics. Localized pain has its own
entry: [`localized-pain-guidance`](#localized-pain-guidance--limited).
Refs: [wellness questionnaires review](https://pmc.ncbi.nlm.nih.gov/articles/PMC7534939). Reviewed 2026-11-28.

### `localized-pain-guidance` — limited
→ Today's precaution outranks the normal hybrid recommendation when a report calls for caution or urgent care,
including movement limited after the warm-up. Leave the session pending and withhold keep, swap, lighter-effort
and warm-up suggestions. The readiness colour still describes the recovery inputs.

- **Focal pain.** The Silbernagel trial allowed continued loading in a monitored rehabilitation programme for
  diagnosed Achilles tendinopathy. Focal lower-limb pain of unknown cause is a counterexample to using that trial's
  pain score as permission to run. Pause exercises that bring on symptoms and pause running for a focal lower-limb
  report. The need to pause is a conservative product heuristic. The pain score remains a record.
- **Movement and course.** Low pain can alter movement. Temporary relief or settling overnight can be followed by
  worsening. A report of restricted movement, worsening or failure to settle escalates regardless of the pain score
  or whether the athlete described soreness as diffuse. Episode gaps, duration and recurrence thresholds remain
  product heuristics. The check-in records part of the symptom course and leaves the cause unknown.
- **Urgency.** New saddle numbness or bladder or bowel changes route to an emergency department. Other alarm signs
  keep the existing same-day or pre-training escalation from [ADR-0051](adr/0051-localized-pain-check-in.md).
  The reports lack a clinical exam, so timing guidance is precautionary. Remove automatic cardio alternatives
  when pausing running and reassurance that soreness is harmless. Diffuse soreness with usual movement gets
  light-effort wording.
- **Return.** Participation and full performance are different points in recovery. Use symptoms and clinical
  assessment as appropriate, without a return date or clearance from the recommendation.

Refs: [Silbernagel et al. 2007](https://doi.org/10.1177/0363546506298279) ·
[Bone stress Delphi consensus](https://doi.org/10.1136/bjsports-2024-108616) ·
[Finucane et al. 2020](https://doi.org/10.2519/jospt.2020.9971) ·
[Nye et al. 2021](https://doi.org/10.1249/JSR.0000000000000822) ·
[NHS spinal emergency guidance](https://www.kch.nhs.uk/wp-content/uploads/2024/09/4139-Cauda-equina-syndrome-patient-Info-Nov-2024_FINAL-2.pdf) ·
[Bern return-to-sport consensus](https://doi.org/10.1136/bjsports-2016-096278).
Reviewed 2026-12-03. Adversarial review: [ADR-0052](adr/0052-evidence-review-instead-of-clinical-sign-off.md), #449.

### `exercise-immune-load` — limited (no rule)
Does training load raise the risk of colds or allergy-like symptoms? The "open window" idea is contested (Campbell and
Turner 2018). Signals of more upper-respiratory symptoms are in marathon and ultra events, heavy blocks and congested
periods, from narrative reviews, observational data and salivary IgA surrogates. Nothing shows it for moderate hybrid
training. Named risk factors: sudden load rises, psychological stress, travel, short sleep and low energy availability
(IOC consensus; Walsh 2011, 2019). Shorter actigraphy sleep went with more clinical colds after rhinovirus exposure
(Prather 2015, adults, not athletes). Carbohydrate during sessions of about 90 min or more blunts cortisol rises
(Christ 2024); glutamine, vitamins C/E, probiotics and vitamin D have weak or mixed support; no trial shows exercise
worsens allergic rhinitis.
→ No rule and no supplement advice. See [ADR-0048](adr/0048-training-load-immunity-and-soreness.md).
Refs: [Campbell and Turner 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5911985) ·
[Schwellnus et al. 2016](https://pubmed.ncbi.nlm.nih.gov/27535991/) ·
[Walsh et al. 2011](https://pubmed.ncbi.nlm.nih.gov/21446353/) ·
[Prather et al. 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4531398) ·
[Christ et al. 2024](https://www.frontiersin.org/journals/sports-and-active-living/articles/10.3389/fspor.2024.1264814/pdf).
Reviewed 2026-11-28.

## Circadian timing

When the athlete sleeps and trains (ADR-0045). Reviewed 2026-11-25. Timing statistics are associations; none of this
is a diagnosis. Light is the strongest human zeitgeber, but the app has no light data, so it appears only as advice.

### `sleep-regularity` — limited
In 60,977 UK Biobank adults with 7 days of accelerometry, a more regular sleep pattern (Sleep Regularity Index) was a
stronger predictor of all-cause mortality than sleep duration; the most regular quintile had a 22–57 % lower
cardiometabolic mortality risk than the least regular. After adjusting for duration the link held for cancer and other
deaths but not for cardiometabolic deaths, and a 2025 cohort found duration and regularity interact. Observational:
direction of effect is not established.
→ Over ≥ 7 nights, compute the Sleep Regularity Index (Phillips et al. 2017) from consecutive nights' bed and wake
times and flag it below 70; the cohort median was 81 (IQR 73.8–86.3), so 70 is roughly the least regular fifth. With
fewer than 5 consecutive pairs, flag a sleep-midpoint spread (circular SD) above 60 min instead. Both thresholds are
labelled heuristics, and the index from main sleep spans misses naps and night wakings, so it reads higher than
actigraphy. Bedtime spread alone no longer flags: it ignores wake time, which the regularity evidence includes. Worded
as long-term prevention, independent of training. Same direction in MESA (Huang et al. 2020, J Am Coll Cardiol
75:991: irregular sleep duration and incident cardiovascular events; Lunsford-Avery et al. 2018, Sci Rep 8:14158).
Refs: Windred et al. 2024, Sleep 47(1):zsad253; Phillips et al. 2017, Sci Rep 7:3216; Sci Rep 2025,
doi 10.1038/s41598-025-15828-6. Reviewed 2026-11-27.

### `social-jetlag` — limited
Weekend-vs-weekday shift of sleep midpoint shows small observational associations: with BMI (r ≈ 0.12; 23 % higher
odds of overweight or obesity), with depressive symptoms (r ≈ 0.05–0.16, high heterogeneity), and no clear link with
type 2 diabetes in high-quality studies.
→ Mention a weekend midpoint more than 60 min later than weekdays, without claiming harm. Free days (waking Sat/Sun)
stand in for the unknown work schedule. Refs: Social jetlag and obesity, meta-analysis, PMID 38072635; Social jet lag
and mental health, meta-analysis, PMID 40818420; Bouman et al. 2023, J Sleep Res, doi 10.1111/jsr.13770.
Reviewed 2026-11-25.

### `evening-exercise-sleep` — moderate
Evening exercise does not generally disrupt sleep in healthy adults. Meta-analyses: high-intensity exercise ending ≥ 2 h
before bed promotes sleep onset and total sleep time, while ending ≤ 1 h before bed can lengthen sleep latency and
shorten sleep, and acute evening high-intensity exercise reduces REM a little. Network meta-analysis: no intensity
disrupted subsequent sleep. A 2025 wearable dose-response study found higher strain ending ≥ 6 h before habitual sleep
onset linked to earlier sleep onset. Effects are small and heterogeneous, mostly in healthy young and middle-aged adults.
→ Do not warn about evening training in general. Flag only when ≥ 25 % of hard sessions (≥ 3 recorded) end less than 60 min
before the usual bedtime, and suggest finishing ≥ 2 h earlier or making that session easier. Refs: Stutz et al. 2019,
Sports Med 49:269; Frimpong et al. 2021, Sleep Med Rev 60:101535; Nat Sci Sleep 2023 network meta-analysis,
doi 10.2147/NSS.S388863; Nat Commun 2025, doi 10.1038/s41467-025-58271-x. Reviewed 2026-11-25.

### `exercise-circadian-phase` — moderate (no rule)
Exercise is a weaker zeitgeber than light but shifts the human clock in a time-dependent way. In a 5-day trial of 52
sedentary adults, morning exercise advanced dim-light melatonin onset by ≈ 0.6 h and evening exercise produced no
average shift; later chronotypes advanced with either, earlier chronotypes were delayed by evening exercise (≈ −0.4 h).
Phase-response curves place the largest advance in the early-to-mid afternoon and morning, and delays late in the
evening, though results for early evening conflict and samples are small.
→ No rule: shifting the clock is a goal the athlete sets, and the effect sizes are too small and variable to prescribe.
Used only to explain why a very late or very early habitual session moves sleep timing. Refs: Thomas et al. 2020,
JCI Insight 5(3):e134270; Youngstedt et al. 2019, J Physiol 597:2253; Buxton et al. 2003, Am J Physiol Regul Integr
Comp Physiol 284:R714. Reviewed 2026-11-25.

### `training-time-consistency` — limited
A steady training time is associated with *doing more exercise*, not with a circadian benefit. In 375 National Weight
Control Registry members, people who trained at a consistent time (> 50 % of sessions) exercised more (4.8 vs 4.4
days/week; 350 vs 285 min/week) and met the 150 min/week guideline more often, whichever time of day it was; the design
is correlational. Training at a fixed time also tunes performance to that time (adaptations are larger at the usual
hour), and time of day does not change hypertrophy or strength gains (no evidence for or against any time; matching
training and testing times helps).
→ State a very variable start time (spread > 2 h over ≥ 5 sessions) as an observation about habit, never as a fault, and
never rank times of day. The 2 h threshold is a heuristic. Refs: Schumacher et al. 2019, Obesity 27:1785,
doi 10.1002/oby.22535; Chtourou & Souissi 2012, J Strength Cond Res 26:1984, doi 10.1519/JSC.0b013e31825770a7;
Grgic et al. 2019, Chronobiol Int 36(4):449 (PMID 30704301); Sports Med Open 2023, doi 10.1186/s40798-023-00577-5;
Dighriri et al. 2026, Exp Physiol, doi 10.1113/EP093020. Reviewed 2026-11-25.

### `exercise-timing-prevention` — limited (no rule)
Does the hour of exercise change long-term disease risk, beyond what the exercise itself does? Observational
accelerometer cohorts disagree. UK Biobank, about 92,000 adults: midday-afternoon and mixed timing had lower all-cause
and cardiovascular mortality than morning-dominant, evening did not. UK Biobank adults with obesity (29,836): evening
aerobic activity had the lowest mortality, cardiovascular and microvascular risk. UK Biobank, about 59,000 meeting the
guideline: incident atrial fibrillation was 4.1 % morning, 3.7 % afternoon, 2.7 % evening (only about 7 % trained in the
evening). Other reports favour morning for cardiometabolic risk. All find that activity at any time lowers risk. Timing
is confounded by chronotype, shift work, job, season and reverse causation, and the groups differ in size. Trials in type
2 diabetes are small: afternoon exercise improved glycaemia more than morning in some crossover work, but a 2025 crossover
found no difference in 24 h glucose.
→ No rule and no preferred time. The honest message is that total moderate-to-vigorous activity matters and the hour
does not have a reliable preventive effect yet. Revisit if a randomised trial or a pooled analysis agrees across
cohorts. Refs: Feng et al. 2023, Nat Commun 14:930, doi 10.1038/s41467-023-36546-5; Diabetes Care 2024 47:890
(adults with obesity, PMID 38592034); Khurshid et al., timing of physical activity and incident CVD, PMC13186595;
Eur J Prev Cardiol 2023 30:232; Savikj et al. 2019, Diabetologia (afternoon vs morning HIIT, PMC6323076); Diabetologia
2025, doi 10.1007/s00125-025-06477-5. Reviewed 2026-11-25.

### `weekend-warrior` — limited (no penalty)
Concentrating the usual weekly activity into 1–2 days is still associated with lower mortality and cardiovascular risk
than inactivity, similar to spreading it. In 89,573 UK Biobank adults, the weekend-warrior pattern was linked to lower
risk of most of the 678 conditions studied, and more activity was better within both patterns; in people with
cardiovascular disease, weekend-warrior (HR 0.61) and regularly active (HR 0.68) both had lower all-cause mortality
than inactive. Observational, leisure-time activity self-reported or accelerometer-derived.
→ Never penalise a week because load is uneven across days; the load rules (`weekly-load-change`) and recovery rules
stay as they are. This only prevents a timing insight from implying that spread-out training is required for health.
Refs: Circulation 2024, doi 10.1161/CIRCULATIONAHA.124.068669 (phenome-wide, UK Biobank); JAHA 2025 (UK Biobank and
NHANES, 1–2-day activity and mortality). Reviewed 2026-11-25.

### `meal-timing` — limited (not measured)
Eating the main meal late was linked to less weight lost in a 20-week programme (Garaulet et al. 2013, Int J Obes
37:604, doi 10.1038/ijo.2012.229); evening eating is associated with worse glycaemia in the lab during the biological
night. Overreach does not record meals, so this has no rule or insight; it may appear later as optional advice.
Reviewed 2026-11-25.

## Fuelling and heat

Research entries for [ADR-0059](adr/0059-fuelling-and-heat-as-recovery-context.md) (proposed; no rule ships before the
owner accepts it). Searched 2026-12-09 from abstracts and excerpts; full texts not read.

### `energy-availability-screening` — limited (no rule)
The IOC 2023 consensus defines REDs as harms from low energy availability and adds the clinician tool REDs CAT2.
LEAF-Q was validated for female endurance athletes and about 12 items concern menstruation, so it does not apply to
men; the male tool SEAQ-I has thin validation. Energy availability is hard to measure outside a lab, and self-reported
intake in athletes runs about 10–50 % low (`dietary-intake-self-report`). → No questionnaire, no energy-availability
number in the app; the cue tells the user a clinician or dietitian can assess it. Refs:
[Mountjoy et al. 2023](https://pubmed.ncbi.nlm.nih.gov/37752011/) ·
[LEA/RED-S questionnaires review, J Eat Disord 2021](https://doi.org/10.1186/s40337-021-00396-7) ·
[CAT2 biomarker review, Sports Med 2024](https://doi.org/10.1007/s40279-024-02108-y). Reviewed 2026-12-09.

### `fuelling-pattern-cue` — heuristic
Under-recovery from low energy availability looks like overtraining (fatigue, flat performance, HRV or resting HR off
baseline). LEA looks common in male endurance athletes in small, competitive samples (about 47 % high risk in 108 men
with female cut-points); no prevalence for recreational hybrid athletes was found. → Opt-in Analytics cue: three or
more of body-mass trend decline, low energy answers, flat or falling performance, persistent HRV deviation (resting HR
alone never counts: it did not differ between low and adequate energy days in one 2026 abstract) and, with natural-cycle tracking, missing or irregular cycle over about 4 weeks. Wording is "consider
fuelling / talk to a doctor or sports dietitian", noting overtraining looks the same and a normal weight does not
exclude it; never a diagnosis, never a load change, no calorie target, no
weight-loss nudge. The combination and window are a heuristic following IOC listing of the same indicators. Refs:
[Mountjoy et al. 2023](https://pubmed.ncbi.nlm.nih.gov/37752011/) ·
[male endurance LEA survey](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6843850/) ·
[male LEA systematic review](https://pure.ul.ie/en/publications/low-energy-availability-in-male-athletes-a-systematic-review-of-i/).
Reviewed 2026-12-11 for #527 against the IOC 2023 consensus and CAT2 rationale
([CAT2](https://bjsm.bmj.com/content/57/17/1109)). Adversarial review: these sources do not validate the combination,
HRV specificity or any persistence cutoff. The rule therefore remains heuristic. Low energy means answers 1–2/5
on at least half the observed days in each consecutive 14-day window (at least two answers per window).
Persistent HRV means a precomputed baseline deviation on at least half the observed days in each window (at least
seven comparisons per window). Conflicting duplicates count against a signal; stale and future days do not count.
Performance accepts a current comparable PerformanceTrend assessment; insufficient evidence never counts. Intentional
weight change removes only the mass reason, while an available mass trend remains mandatory. Known menstrual referral
flags suppress the cue. No sources establish sensitivity or specificity for recreational hybrid athletes.
Synthetic scenarios cover the rule and boundaries; no consenting real history with body mass was available. The owner
accepted proceeding without that replay on 2026-12-11. Real-history alert frequency remains unvalidated before release.
Reviewed 2026-12-11 for #528 wording against the IOC consensus passages on overlapping symptoms and clinician-led
assessment (pp. 3, 12–13). The cue retains alternative explanations, referral and the disclaimer. This check does
not validate the app's signal combination or thresholds; they remain heuristic, with real-history replay in #592.


### `body-mass-trend` — heuristic
Daily body mass moves with hydration, glycogen and gut content (NATA ties a session loss above 5 % to impaired
performance). No validated threshold for a trend that should prompt a fuelling question was found. In one man,
relative mass differences had an SD of 0.53 % at one day and 0.69 % at seven days (Schneditz et al. 2023).
A separate study observed higher mass early in the week (Orsama et al. 2014). → Read body mass from Apple Health
only on opt-in; use a median of about 14 days (whole weeks) with at
least 4 readings in 28 days, otherwise show nothing; count a decline only when two consecutive medians differ by 2 % or
more; hide the signal when the user marks an intentional change. The 2 % threshold is roughly three times the
single-person seven-day SD, not a validated comparison of fortnight medians. Sparse or clustered readings may
retain weekday and hydration effects; a decline alone gives no fuelling advice or training-load change. Refs:
[Schneditz et al. 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10653631/) ·
[Orsama et al. 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC5644907/) ·
[NATA 2017](https://pubmed.ncbi.nlm.nih.gov/28985128/) · [ACSM 2007](https://pubmed.ncbi.nlm.nih.gov/17277604/).
Reviewed 2026-12-11. Adversarial review for #526 corrected the source attribution and retained heuristic status;
the observational findings do not establish a diagnostic cutoff or validate sparse sampling.

### `dietary-intake-self-report` — limited (not read)
Self-reported athlete intake is about 10–50 % below doubly-labelled-water expenditure, mostly from under-recording
(mean about 19 % low in a systematic review of 11 comparisons); photo logging helps burden, not individual accuracy.
→ Dietary energy and water are not read from Apple Health. Protein (ISSN 1.4–2.0 g/kg/day) and carbohydrate (about
1.2 g/kg/h only when under 4 h to refill) stay educational; no target is computed. Refs:
[Nutr J 2014;13:41](https://doi.org/10.1186/1475-2891-13-41) · [ISSN protein 2017](https://doi.org/10.1186/s12970-017-0177-8) ·
[ISSN nutrient timing 2017](https://doi.org/10.1186/s12970-017-0189-4). Reviewed 2026-12-09.

### `menstrual-red-flag` — limited (referral wording)
Secondary amenorrhea is usually defined as 3 months or more without periods in women with regular cycles (6 months if
irregular before); the exercise literature also uses fewer than 5 periods in 12 months, and oligomenorrhea is cycles
over 35 days. World Athletics gives 3 to 12 consecutive missed menses, so the cut-off varies. Reviews call
exercise-related amenorrhea abnormal even in elite runners and a diagnosis of exclusion; pregnancy comes first. The Triad
consensus links menstrual irregularity to bone stress injury. → With natural-cycle tracking and no hormonal
contraception, pregnancy, breastfeeding or menopause recorded, 3 months without a period (6 if previously irregular),
fewer than 5 periods in 12 months or repeated cycles over 35 days show only "see a doctor", no training advice. For men
nothing is scored; help text names persistent loss of morning erections or low libido as a reason to see a doctor
(general medical guidance, not an athlete screen). Refs:
[AAP Triad handout](https://www.aap.org/globalassets/publications/coya/female-athlete-triad_final_secured.1.0.pdf) ·
[AFP 2018](https://www.aafp.org/pubs/afp/issues/2018/0415/p499.html) ·
[StatPearls](https://www.ncbi.nlm.nih.gov/books/NBK430787/) ·
[Amenorrhea in the Female Athlete, PMID 27031318](https://pubmed.ncbi.nlm.nih.gov/27031318/) ·
[ASRM committee opinion 2024](https://www.asrm.org/practice-guidance/practice-committee-documents/current-evaluation-of-amenorrhea/) ·
[Triad Coalition 2025, Part 2](https://doi.org/10.1007/s40279-025-02332-0).
Reviewed 2026-12-11 for #527. Adversarial review: ASRM supports investigation at three/six months, but says more than
three months for previously regular cycles; this rule includes the calendar-month anniversary as the accepted ADR
specifies. The 2025 Triad update uses fewer than six periods per year and different cycle-length risk bands, so fewer
than five is a conservative ADR-specific referral trigger, not a universal clinical threshold. Repetition means the
two most recent completed cycles both exceed 35 days (heuristic). Confirmed continuous tracking is required: sparse
imports alone cannot establish absent periods; a full year is required for the annual count. All exclusions disable
these flags. No diagnosis or causal link to fuelling is inferred.
Reviewed 2026-12-11 for #528 display against selected passages of the
[IOC consensus](https://stillmed.olympics.com/media/Documents/Athletes/Medical-Scientific/Consensus-Statements/REDs/BJSM-IOC-consensus-statement-on-Relative-Energy-Deficiency-in-Sport-REDs.pdf)
(pp. 4, 12–13) and the ASRM 2024 definition above. IOC lists male libido/morning-erection changes as potential
indicators and requires consideration of other causes, supporting help and referral rather than a male score.
Adversarial checks preserved the three/six-month caveat above, explicit coverage and exclusions, source-failure
suppression and emergency precedence. Referral displays hide training suggestions; thresholds are unchanged.


### `nutrition-tracking-harms` — limited (guardrail)
Calorie-tracker use associates with eating concern and restraint (cross-sectional; Simpson and Mazzeo 2017); athlete data
are thin. → No default calorie goals, no weight-loss nudges, no eating questions; red flags go to "see a clinician".
Refs: [Simpson and Mazzeo 2017](https://pubmed.ncbi.nlm.nih.gov/28214452/). Reviewed 2026-12-09.

### `heat-run-context` — heuristic
Marathon speed is best at about 10–12 °C and falls progressively from 5 to 25 °C WBGT, more for slower runners; race
data show about 0.3–0.4 % per degree WBGT outside roughly 7.5–15 °C. Acclimatisation improves performance in trials, but
its offset of pace loss is not quantified. Coaches pace by temperature plus dew point (°F): about 2–3 % slower at
131–140, 3–4.5 % at 141–150, no hard running above 180 (Hadley's table; no primary source), and by effort or heart rate.
→ A run on a hot day shows a heat note in tiers of temperature plus dew point (dew point from forecast temperature and
humidity): from 131 "about 2–3 % slower, run by effort", from 151 "4–6 % slower, ease off", above 180 "postpone or
move indoors". The bands are coaching practice, configurable. Without humidity a soft note appears only above 24 °C.
It may be named as a cause of HRV or resting HR deviation; no load change, no acclimatisation plan, no fluid
prescription. Refs: [Sports Med 2023](https://doi.org/10.1007/s40279-023-01972-4) ·
[El Helou et al. 2012](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0037407) ·
[RunnersConnect](https://runnersconnect.net/dew-point-effect-running/) ·
[COROS](https://coros.com/au/stories/coros-coaches/c/training-and-racing-in-the-heat). Reviewed 2026-12-09.

Implementation review (2026-12-11, #529): the Magnus approximation uses 17.625 and 243.04 °C
([FAA AEDT technical manual, dew point](https://aedt.faa.gov/Documents/AEDT3e_TechManual.pdf)).
Adversarial review: the [IOC heat consensus](https://doi.org/10.1136/bjsports-2022-105942) and
[2024 environmental review](https://bjsm.bmj.com/content/58/15/870) support heat-related strain, but do not
validate these temperature-plus-dew-point bands or individual pace percentages. Sun, wind, exposure duration,
fitness and acclimatisation are not captured. The coaching table is secondary evidence, so the level remains
heuristic and a low score never claims safe conditions. The implemented bands intentionally follow ADR-0059's
coarse 131/151/>180 tiers, not every row in the coaching table. Invalid humidity uses the missing-data soft note;
missing temperature shows nothing. Forecast notes describe the forecast interval; recorded-run notes describe
conditions near the start, not a reconstruction of the whole run. Heat remains a user-selected possible explanation
for HRV/resting-HR deviations, never an inferred cause or a reason to discard a reading automatically.
## Recovery follow-ups (third pass, 2026-12-11)

A dedicated subagent checked current recovery code, research, committee guidance and practitioner practice;
the coordinator checked the proposed actions and core sources. These entries support implementation issues,
not new shipped rules. See the [gap map and review limits](evidence-readiness-and-hybrid.md#third-pass-recovery-and-overreaching-2026-12-11).
Useful coaching heuristics are eligible when their benefit, limits, missing-data behavior and overrides are explicit.

### `post-marathon-easy-return` — limited (recovery outcomes)
A 64-finisher road-marathon trial found no detected muscle-damage blood-marker disadvantage from moderate
running/elliptical at 48, 96 and 144 h versus rest, and a jump-performance advantage at one time point.
A 24-runner half-marathon MRI study found slower imaging recovery with moderate/high running beginning at 24 h.
Different events, timing, doses and endpoints prevent a universal active-recovery prescription or safety claim.
Higdon and Pfitzinger support gradual easy returns, with different schedules (coaching practice).
→ Only a road-marathon flag the athlete confirms on an explicitly linked race entry and recording between 40 and
44.5 km qualifies. Show one review through finish day 7; acceptance or decline is kept on-device and suppresses
repeat prompts for that finish. The window is a coaching review period, not a recovery deadline. During the first
48 hours offer comfortable walking or rest; later offer a familiar easy outing only when today's check-in reports
normal leg movement and zero or decreasing soreness. An example of min(20 min, half usual recent easy duration),
only when known, is a heuristic. Show planned quality runs and lower-body routines through day 7. The athlete may
accept an easier run or postpone a hard run; races and rest days stay protected. Accepted edits have a separate undo.
Symptoms and explicit rest days take precedence. No hard-work clearance is implied.
Refs: [Martinez-Navarro et al. 2021](https://pubmed.ncbi.nlm.nih.gov/33251988/) (abstract checked),
[Zhou et al. 2026](https://doi.org/10.1186/s13102-026-01640-w) (methods/results sections checked by subagent),
[Higdon](https://www.halhigdon.com/training-programs/post-marathon-recovery/novice-post-marathon/),
[Pfitzinger](https://www.runnersworld.com/advanced/a20825180/marathon-recovery-part-ii/).
Reviewed 2026-12-12: Plan requires the athlete to link a recording and explicitly confirm a road marathon; trail,
training and ultra events are not inferred. Actual elapsed finish time drives the 48-hour option, with the recorded
duration as a labelled calendar-day approximation when elapsed timing is absent. Optional return support only; no
hard-work clearance or mandatory rest clock.

### `sleep-opportunity-after-shorter-week` — heuristic (limited intervention evidence)
Walsh's athlete consensus supports individual sleep opportunity and schedule review, with caution when someone
already has enough opportunity but has trouble sleeping. Cunha's 25-study review found extension/naps promising,
but no included study was low risk of bias. Neither establishes a personal-duration threshold or a performance
promise. Usual recorded sleep is observational, not the athlete's physiological sleep requirement.
→ [#585](https://github.com/droidsam1/overreach/issues/585): compare recent seven-night median (at least four
valid nights) with the preceding 28 nights (at least 14), with compatible source/definitions. A decrease of at least
60 min prompts a practical optional opportunity review, not a new readiness score. For reported schedule-limited
sleep, offer an editable 30–60 min earlier opportunity before a fixed wake-up. Windows/action are heuristics.
No imputation, sleep-debt estimate, insomnia time-in-bed prescription or automatic nap. Coalesce existing cues.
Refs: [Walsh et al. 2021](https://bjsm.bmj.com/content/55/7/356) (toolbox/recommendations checked),
[Cunha et al. 2023](https://doi.org/10.1186/s40798-023-00599-z) (results/limitations checked),
[Roberts et al. 2019](https://pubmed.ncbi.nlm.nih.gov/31246714/) (nine trained male endurance athletes; abstract),
[AIS sleep](https://www.ausport.gov.au/ais/rest-hub/sleep).
Adversarial review (2026-12-11): the recent 7-night / preceding 28-night windows, minimum coverage of 4 and 14,
and 60-minute difference are not validated thresholds in any source checked. They describe a product-selected
within-person change only; even with adequate coverage, it can reflect a chronically short baseline, life changes,
missed or unrecorded naps, or device/algorithm changes. It cannot diagnose inadequate sleep, quantify sleep debt,
establish why sleep changed, or show that the athlete needs more sleep. Show the dates and counts, suppress sparse,
stale, open or incompatible records, and keep the result out of readiness and performance scoring. For the proposed
implementation, compare only closed Garmin intervals using the same `sleepTimeSeconds` field. Apple Health records
are eligible only if contributing device and protocol provenance can be established for both windows; the current
merged records do not supply that provenance, so suppress that comparison. Consumer
wearables can estimate broad sleep timing/duration, but device performance is algorithm-specific; validation does
not establish cross-device equivalence ([wearable validation](https://pubmed.ncbi.nlm.nih.gov/36016077/)).

The action is also conditional, not an intervention proven by this trigger. Walsh recommends targeting people or
situations at risk, considers schedule and training timing, and warns that encouraging more time in bed can be
counterproductive for insomnia. Cunha included 25 small athlete intervention studies (participants 9–31; mixed
designs), found some positive extension results alongside mixed nap/other results, and judged none low risk of bias.
Its 9–10-hour time-in-bed protocols and Roberts' three-night extension in nine male endurance cyclists/triathletes
do not establish that adding 30–60 minutes of opportunity after an observed weekly drop improves sleep, recovery or
performance in hybrid athletes. Craven's acute-loss meta-analysis concerns experimentally restricted/deprived
sleep and next-day performance; it does not validate this weekly trigger or its proposed action. Require the
athlete's confirmation that scheduling limits opportunity; offer an editable earlier opportunity before their
fixed wake time or a confirmed early-training-slot move. If they have enough opportunity but difficulty sleeping,
offer no extra time in bed, nap or training prescription. The 30–60-minute amount and timing remain an optional
editable heuristic; no performance promise. AIS REST Hub offers general sleep-prioritization resources, not
validation of this threshold. Practitioner/committee check: Walsh consensus and AIS REST Hub read; no independent
elite-coach protocol or specialist-forum thread was found/read that validates these thresholds. Those would remain
heuristics even if found.

Refs: [Walsh et al. 2021 consensus](https://bjsm.bmj.com/content/55/7/356) (recommendations and toolbox checked),
[Cunha et al. 2023 systematic review](https://doi.org/10.1186/s40798-023-00599-z) (results, risk of bias and limitations
checked), [Roberts et al. 2019 RCT](https://pubmed.ncbi.nlm.nih.gov/31246714/) (abstract; n=9, male cyclists/triathletes),
[Craven et al. 2022 meta-analysis](https://doi.org/10.1007/s40279-022-01706-y) (abstract/results and limits checked),
[AIS REST Hub sleep](https://www.ausport.gov.au/ais/rest-hub/sleep),
[wearable sleep validation](https://pubmed.ncbi.nlm.nih.gov/36016077/) (abstract).
Reviewed 2026-12-11: kept limited for intervention evidence; explicitly refuted any evidence-backed interpretation of
the trigger or action amount. Exact windows, coverage, 60 min and 30–60 min remain product heuristics. Residuals:
sensor error, device/protocol provenance, incomplete nap logging, baseline adequacy, night-shift schedules, fixed
care/work duties and sleep disorders can make an offer misleading or infeasible; user confirmation, skip/decline and
no-insomnia/no-performance wording are required. No practitioner or forum source supports a numeric cutoff.

### `deload-follow-through` — limited (practice; proposed)
Rogerson's survey of 246 strength/physique athletes describes fatigue, motivation and performance as common
criteria for judging a deload. Bell's coach Delphi supports individualized reduced stress. Neither validates a
success score. Coleman tested complete cessation; a 2026 within-person novice trial tested fewer sets/sessions
and found no significant hypertrophy/10RM strength-endurance difference. These designs do not establish
optimality, equivalence or the efficacy of a fatigue-triggered deload in a trained hybrid athlete.
→ [#586](https://github.com/droidsam1/overreach/issues/586): compare accepted recent deload intent with logged
work/coverage and offer one optional fresher/same/still-tired/skip response at return. Still tired can offer review
or an editable comfortable familiar session, without a forced second week. Timing/choices are heuristics.
Separate running load, unknown effort and incomplete logs. Athlete feedback is not a causal verdict.
Refs: [Rogerson et al. 2024](https://doi.org/10.1186/s40798-024-00691-y) (results/limitations checked),
[Bell et al. 2023](https://doi.org/10.1186/s40798-023-00633-0),
[Coleman et al. 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10809978/),
[2026 reduced-volume trial](https://www.nature.com/articles/s41598-026-40612-5)
(methods/results sections checked by subagent; 19 untrained men).
Reviewed 2026-12-11: follow-through closes a practical gap; no inference that accepting means completing/recovering.

### `comparable-running-effort` — heuristic (proposed)
Self-report can track training response, but overload-study findings do not establish a field easy-run fatigue
detector. Roete's review included small, heterogeneous studies; RPE rose in one running test at 85% peak speed,
not reliably at 70%, and increased RPE partly selected studies. Conditions, intent and protocol can explain changes.
→ [#587](https://github.com/droidsam1/overreach/issues/587): opt-in comparison of measured RPE from athlete-confirmed
repeat easy protocols. Start with four prior matched efforts over six weeks and two recent matched efforts within
14 days, each at least two RPE points above prior median. Keep reference/recent groups separate. All numbers are
configurable heuristics. Require compatible demand/conditions; otherwise show raw ratings without an alert.
Offer inspection/conversational effort, no automatic pace/load edit. Never substitute HR-estimated RPE or diagnose.
Refs: [Roete et al. 2021](https://pure.rug.nl/ws/files/179018414/A_Systematic_Review_on_Markers_of_Functional_Overreaching_in_Endurance_Athletes.pdf)
(designs/tables/discussion checked by subagent),
[Saw et al. 2016](https://bjsm.bmj.com/content/50/5/281),
[Duignan et al. 2020](https://doi.org/10.4085/1062-6050-0528.19),
[AIS wellness practice](https://support.sportsintel.ausport.gov.au/hc/en-us/articles/9612727024015-AMS-WELLNESS).
Reviewed 2026-12-11: lower-priority optional comparison; suppress a noisy alert rather than imply maladaptation.

## Wearable data

How Today presents numbers from the devices (evidence review 2026-11, §5). Only measured values and Overreach's own
calculations feed rules; the devices' estimates are shown as such.

### `wearable-sleep-stages` — limited
Consumer wrist devices detect sleep well but agree only fairly to moderately with polysomnography on stages
(κ ≈ 0.2–0.5 across six devices); an Apple Watch Series 8 underestimated deep sleep by about 43 minutes.
→ Deep and REM sleep are shown as "watch estimate" and never feed a rule. Refs: Schyvens et al. 2025, Sleep Adv
6(2):zpaf021; Apple Watch S8 validation 2024. Reviewed 2026-11-20.

### `wearable-vo2max` — moderate
Exercise-based watch VO2max estimates are acceptable at group level but have wide individual error; resting-based
ones overestimate. → Shown as a watch estimate to follow as a trend. Refs: Molina-García et al. 2022, Sports Med
52:1577 (meta-analysis, INTERLIVE). Reviewed 2026-11-20.

## Hybrid plan candidates

### `hybrid-priority-spacing` — heuristic

Check whether hard lower-body work competes with a priority run or lift on the same or an adjacent
day. Treat the calendar window as a review trigger and use actual timing when available. Try to move
the lower-priority session to a compatible available slot before proposing reduced work. Concurrent
training outcomes and acute fatigue studies inform the check. [Evidence and replay cases](evidence-readiness-and-hybrid.md#candidate-hybrid-planning-rules)

### `concurrent-residual-fatigue` — limited

One model of how strength and running sessions affect each other, used by Today, Plan placement and the AI plan
evaluator (`ConcurrentFatigue`, ADR-0060, #507). Searched 2026-12-09 (meta-analyses and reviews first, then trials).
*Chronic:* concurrent training does not blunt hypertrophy or maximal strength on average; explosive strength is the
outcome most affected, mostly within one session (Schumann et al. 2022). Lower-limb maximal strength is slightly lower
with most endurance modes, interval running no worse than others, all intervals crossing zero (Chen et al. 2024,
network meta-analysis, 40 studies). Interference appeared mainly in trained men, not women (sex and training-status
analysis below). *Acute:* one lower-body strength session lowers peak torque and raises soreness and CK in runners for
24–48 h with little effect on submaximal running (de Carvalho e Silva et al. 2022, meta-analysis of 13 studies);
running economy was impaired up to 48 h in some trials and not at 24 h in highly trained runners. Recovery lengthens
with volume, training to failure, lower-body, multi-joint, eccentric and lengthened work, with wide individual
variation (Sousa et al. 2024, narrative review). Over three bouts, submaximal running recovered faster (repeated-bout
effect) but maximal running stayed 12–20 % down at 24 h (Doma et al. 2017). After a marathon, strength and jump
recover in 48–72 h. Same-day order changed power but not strength or aerobic fitness with a 3 h gap (2020 trial
below); strength first favours lower-body strength (Eddens et al. 2018). *Refuting evidence and gaps:* no study derives
numeric per-muscle recovery curves, so the "48–72 h legs / 24–48 h arms" windows are not used as decay constants;
no trial tests an easy run after leg work; samples are small, mostly young men; no NSCA or UKSCA position stand on
hybrid weekly structure was found. → Rule-based windows, all heuristics (`ConcurrentFatigue.Settings`): heavy legs
(8+ lower-body working sets, a set at RPE ≥ 9, or 3+ loaded sets of ≤ 5 reps, heavy relative loads on multi-joint leg work) then a hard run
(quality, long, race, or a recorded run with a notable carry-over) the next day is a *conflict*, an easy run a
*caution*; moderate legs then a hard run, or a hard run then heavy legs, a *caution*; two heavy-leg sessions under
2 days apart a *conflict*; the same day a *caution* with the order and gap, under 3 h called out. Upper-body strength
never limits a run. Habituation comes from `run-before-strength-carryover` (an unaccustomed run is notable).
Refs: [Schumann et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34757594/) ·
[Chen et al. 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10767279/) ·
[de Carvalho e Silva et al. 2022](https://doi.org/10.1186/s40798-022-00497-w) ·
[Sousa et al. 2024](https://doi.org/10.5114/jhk/186659) ·
[Doma et al. 2017](https://researchonline.jcu.edu.au/49494/) ·
[Eddens et al. 2018](https://pubmed.ncbi.nlm.nih.gov/28917030/) ·
[Same-day order trial 2020](https://doi.org/10.1371/journal.pone.0233134) ·
[Post-marathon recovery review](https://doi.org/10.3389/fphys.2023.1117687) ·
[Sex and training-status analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC10933151/). Reviewed 2026-12-09.

### `concurrent-training-quality` — limited

What a run paired with leg work may cost each quality over weeks of training, kept apart from the acute fatigue of
`concurrent-residual-fatigue` (`ConcurrentFatigue.pairing`). Searched 2026-12-31. It informs; it changes no verdict,
schedule or target.

| Quality | Known from | Same day, under 3 h apart | Limits |
| --- | --- | --- | --- |
| Power | exercise profile `power` | gains may be smaller | Schumann 2022 saw the loss within one session, defined as about 20 min or less between the two, and not with ≥ 3 h between, so "under 3 h" extrapolates to untested gaps. By mode, running alone showed no significant explosive-strength loss (cycling did, until an outlier study was removed), and mode did not differ as a moderator. The profile cannot tell how fast or heavy the athlete moved (a kettlebell swing and a power clean count alike). |
| Maximal strength | a confirmed priority lift on a heavy-capable profile | gains may be smaller | Schumann 2022 found no average loss. Petré 2021 found smaller lower-body 1RM gains only in trained people training both in one session, under about 20 min apart, and none over 2 h apart. The app does not know training status. |
| Size | a hypertrophy goal | not shown to be lost | Whole-muscle growth is preserved on average (Schumann 2022). Lundberg 2022 found slightly smaller fibre growth, possibly more with running than cycling. |

The 3-hour cut is the existing `sameDayGapHours` heuristic and is wider than Petré's finding. With unknown times,
power and maximal strength stay "timing unknown"; order is never guessed. Nothing is said across days, for
upper-body work, or for exercises and goals that are unknown, because the trials do not cover them. The trials are
mostly eight to twelve weeks in young adults, mostly men, and none studies one hard run beside one lift. A race that
day or the next replaces this note, as does an illness or untolerated running pain on the days up to a week after it
(a product heuristic).
Refs: [Schumann et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34757594/) ·
[Petré et al. 2021](https://doi.org/10.1007/s40279-021-01426-9) ·
[Lundberg et al. 2022](https://doi.org/10.1007/s40279-022-01688-x)

### `concurrent-lower-body-run` — heuristic

Leg strength work today, or a heavy leg session yesterday, holds back an *unplanned* easy run in Today; a run
the athlete scheduled stays, shortened to the nearby-session maximum. A running priority turns the rule off.
Chronic evidence does not call for avoiding runs: concurrent training does not blunt hypertrophy or maximal
strength on average, and between-session spacing matters less than within-session order (Schumann et al. 2022;
Eddens et al. 2018, strength before endurance favours lower-body strength). What it does support is smaller:
explosive strength is the outcome most affected, the lower-body strength effect in trained people appeared
mainly with both in one session, and a hard second session is limited by acute fatigue (Doma and Deakin 2013).
Direct trials of an easy run after leg work are missing, so the rule is a conservative default for an extra,
unplanned run and never overrides the athlete's own plan. → Implemented defaults (`LowerBodyLoad.Settings`):
"heavy" is the one rule of `concurrent-residual-fatigue` (8 or more lower-body working sets, any set at RPE 9 or
higher, or 3 or more loaded sets of 5 reps or fewer); the window is today and yesterday,
by calendar day; a lower-body exercise is one with a lower-body primary muscle. Without dated strength, a rotation
repeated at a steady gap (`RotationProjection`, at most every 4 days) supplies tomorrow's session; its leg demand
comes from that workout's last session by the same rule. Rest days in the projected cycle are scored as run windows
by `concurrent-residual-fatigue` for a hard run: a conflict (the day after a heavy leg session) is *avoid*, a caution
(the day before one or after a moderate one) is *good*, the rest are *best*. These are product heuristics.
Re-reviewed with `concurrent-residual-fatigue` on 2026-12-09: no newer trial changes the window.
Refs: [Schumann et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34757594/) ·
[Eddens et al. 2018](https://pubmed.ncbi.nlm.nih.gov/28917030/) ·
[Doma and Deakin 2013](https://pubmed.ncbi.nlm.nih.gov/23724883/) ·
[Sex and training-status analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC10933151/). Reviewed 2026-11-22.

### `cross-training-carryover` — heuristic

How a ride or swim bears on a later run or leg session (ADR-0075, #862). Supporting findings: in a meta-analysis of
15 studies in trained men, mostly same-session, aerobic work lowered subsequent strength, and cycling lowered it more
than running (SMD 0.79 and 0.28); longer or harder work showed larger declines, but those subgroup differences were
not significant (Markov et al. 2022). Leg-press volume was lower 4 and 8 h after cycling and back at 24 h (Sporer and
Wenger 2003, n = 16). After 10 × 10 s cycling sprints (n = 10), neuromuscular function had recovered at 48 h but not
at 24 h. A 3-day block of running caused more muscle damage than cycling, which does not mean cycling affects lifting
less. For swimming, a recovery swim (20 × 100 m at 90 % of 1 km time-trial speed, n = 9) was followed by a longer
run to exhaustion the next day than passive rest (Lum et al. 2010), and a 2 km swim impaired cycling right after.
None tests a threshold for a demanding ride or swim, a long ride before lifting, or a demanding swim before a quality
run. The levels, windows and actions in the [design](design/cross-training.md) are product heuristics; the day-before
window for lifting is a precaution beyond these results. Refs:
[Markov et al. 2022](https://doi.org/10.1007/s40279-021-01615-6) ·
[Sporer and Wenger 2003](https://pubmed.ncbi.nlm.nih.gov/14636098/) ·
[Cycling repeated sprints](https://pubmed.ncbi.nlm.nih.gov/33300757/) ·
[Running versus cycling block](https://pubmed.ncbi.nlm.nih.gov/24055861/) ·
[Lum et al. 2010](https://pubmed.ncbi.nlm.nih.gov/19908172/) ·
[2 km swim](https://pubmed.ncbi.nlm.nih.gov/30959840/). Reviewed 2026-12-28.

### `run-before-strength-carryover` — limited

How much a recorded run carries over into the next lift. Aerobic work before strength lowers strength moderately,
most after more than 30 min or moderate-to-high intensity and little after short easy work (Markov et al. 2022,
meta-analysis, trained men, mostly same-session). Leg-press volume was lower 4 and 8 h after aerobic work and back at
24 h, for intervals and continuous work alike (Sporer and Wenger 2003, cycling). Unaccustomed and downhill running
cause muscle damage with strength back after about 48 h; regular runners are protected by the repeated-bout effect.
Running may interfere more than cycling at the fibre level (Lundberg et al. 2022). → Defaults
(`RunCarryover.Settings`, #269): *notable* when anaerobic training effect ≥ 2.0 or aerobic ≥ 4.0, more than 60 min or
110 % of the longest run in 30 days, descent ≥ 15 m/km (ascent if descent is missing), no run in the previous 14 days,
check-in soreness 3 of its 0–3 scale, or a pain report that holds (ADR-0043). Relative distance and the absence of
recent runs require coverage for their reference windows. A successful import alone does not establish coverage.
Less than 24 h to the next lift is recorded as timing context. The acute meta-analysis primarily covers same-session
testing, and recovery at 24 h in the cycling trial does not define a cutoff for running.
The thresholds are heuristics. Refs: [Markov et al. 2022](https://doi.org/10.1007/s40279-021-01615-6) ·
[Sporer and Wenger 2003](https://pubmed.ncbi.nlm.nih.gov/14636098/) ·
[Lundberg et al. 2022](https://doi.org/10.1007/s40279-022-01688-x) ·
[Downhill running recovery](https://doi.org/10.1038/s41598-020-76008-2) ·
[Readiness assessment systematic review](https://pubmed.ncbi.nlm.nih.gov/42926133/). Reviewed 2026-11-24.

### `soreness-after-heavy-legs` — heuristic

Naming the session that matches the timing of leg soreness (ADR-0048). Delayed-onset muscle soreness after eccentric
or unaccustomed work usually peaks 24–72 h after the session and fades by about 72 h (practitioner sources, not a
controlled threshold); heavy leg strength work leaves residual fatigue for one to several days (Doma et al. 2017,
review). → Defaults (#410): a session is *heavy* by the same rule as `concurrent-lower-body-run` (8 or more
lower-body working sets, or a lower-body set at RPE 9 or higher). Today states how many whole days ago the last one
was when it was 1–3 days ago (soreness is expected, keep today easy or walk) and, with check-in soreness 2 or 3, up
to 7 days ago (the fact only). Soreness 2 or 3 four or more whole days after the session (so at least 72 h;
`LowerBodyLoad.Settings.lingeringSorenessDays`, a heuristic like the rest) suggests an easier day instead: no hard run,
lighter or no leg work, an easy walk, with advice to ask a doctor or physio if the pain is in a joint or tendon or does
not settle (#411). The same advice applies on day 3
(`risingSorenessDay`) when soreness 2 or 3 is higher than in the previous day's check-in; without that check-in there
is no comparison. Soreness alone does not change the readiness colour. It makes no claim about injury or illness. Refs:
[Doma et al. 2017](https://researchonline.jcu.edu.au/51391/). Reviewed 2026-11-28.

### `rotation-reorder-after-run` — heuristic

Whether to keep, swap, postpone or cap the next leg-heavy session after a recorded run (ADR-0044). Supporting
findings: weekly volume matters more than the day a muscle is trained (`frequency-volume-equated`); choosing the
day's session by readiness gave equal or better leg strength than a fixed order (McNamara and Stearne 2010, small
trial); autoregulated loads match or beat fixed loads for maximal strength (Zhang et al. 2021, meta-analysis); heavy
leg strength work leaves residual fatigue for one to several days (Doma et al. 2017, review); HRV-guided resistance
training did not beat fixed recovery in a trial (Bittencourt et al. 2024, older women). No trial tests swapping
sessions after an extra run. → Planned defaults (#271): light carry-over and green readiness keep the plan; otherwise
swap with the next slot without heavy leg demand when every slot stays in the cycle and heavy-leg sessions stay
≥ 48 h apart, then postpone one day, then keep with no load increase and top sets at RPE 8. Refs:
[McNamara and Stearne 2010](https://lida.sport-iat.de/ta/Record/4019534?lng=en) ·
[Zhang et al. 2021](https://doi.org/10.3389/fphys.2021.651112) ·
[Doma et al. 2017](https://researchonline.jcu.edu.au/51391/) ·
[Bittencourt et al. 2024](https://doi.org/10.3389/fphys.2024.1472702). Reviewed 2026-11-23.
A warm-up response after a run adds functional context. A systematic review found heterogeneous readiness measures
and limited evidence that they predict performance. Heavy legs with normal movement can support an effort cap.
Limited movement leaves the leg session pending and suppresses a swap, cap and further warm-up suggestion
(`localized-pain-guidance`). The answer options and actions are coaching heuristics for review. [Micheli et al. 2026](https://pubmed.ncbi.nlm.nih.gov/42926133/).
Partial replay (#273): two Garmin runs, no eligible rotation suggestions with the recorded cadence,
and no adjusted session available for an outcome comparison. [Replay details](evidence-readiness-and-hybrid.md#partial-replay-of-rotation-adjustments).
The calendar excludes a known conflict for the postponed workout: planned quality running, long runs, races,
rest or dated strength. An empty day is only an unconfirmed proposal. The athlete must accept a calendar edit.
For comparing alternatives, carrying out the same lifts at lower effort differs from cutting volume. The 2026
ACSM position stand links greater volume with hypertrophy and finds insufficient evidence for exact RIR targets.
Refalo et al. found similar quadriceps hypertrophy and less acute fatigue at 1–2 RIR versus failure over eight
weeks in trained participants. Mathieu et al. found higher perceived effort but no detectable bar-velocity
difference when rugby players ran sprint intervals four hours before lifting. None tests the candidate
adjustments after a runner's warm-up. Keep RIR targets, series cuts and calendar cutoffs as coaching heuristics.
[ACSM 2026](https://pubmed.ncbi.nlm.nih.gov/41843416/) · [Refalo et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38393985/) ·
[Mathieu et al. 2022](https://doi.org/10.3390/sports10050075) · [Candidate review](design/review-rotation-suggestions.md#strength-candidates).
Reviewed 2026-12-03.

### `hybrid-rotation-intent` — heuristic

A dated assignment or an explicit request to assess strength establishes intent for that comparison. A stable
projection has its own due date and yields to explicit scheduling. Variable rest and repeated slots can leave
an undated next routine pending. Keep the known slot and assess the run after the athlete supplies intent.
Sparse history leaves exposure unknown. Session demand uses the recorded exercises, so a torso label does not
hide leg work. Cycling before lifting reduced leg-press repetitions without a corresponding bench-press effect
in Sporer and Wenger. Robineau compared training adaptations with different spacing. Neither study determines
today's intent or a cutoff for a run before a particular lift. See [the paired replay](design/run-to-strength-replay.md#paired-synthetic-replay).
[Sporer and Wenger 2003](https://pubmed.ncbi.nlm.nih.gov/14636098/) ·
[Robineau et al. 2016](https://doi.org/10.1519/jsc.0000000000000798). Reviewed 2026-12-03.

### `hybrid-warm-up-question` — heuristic

A question about movement adds context to an actionable leg session after running. It should affect the action
or explanation. A pending rotation, a completed session, a torso-only session or a symptom precaution does not
call for that question. Leave skipped, stale and missing responses unknown. Keep normal movement separate from
the recovery input comparison. In a rugby crossover study, running intervals four hours before lifting raised
perceived effort without a detectable difference in bar velocity. In a controlled endurance study, vagal HRV
increased with both functional overreaching and performance improvement. Neither study tests the question or
predicts performance for an individual lift. See [#459](https://github.com/droidsam1/overreach/pull/459),
`readiness-hrv`, `readiness-input-quality` and `localized-pain-guidance`.
[Mathieu et al. 2022](https://doi.org/10.3390/sports10050075) ·
[Bellenger et al. 2016](https://pubmed.ncbi.nlm.nih.gov/26640275/). Reviewed 2026-12-03.

### `hybrid-race-taper` — limited

For an athlete with established running exposure, reducing running volume before a priority race
while retaining familiar intensity is a candidate for review. The evidence spans endurance sports
and protocols. Specific dates, volumes and adjustments to lifting require validation for this
population. [Taper meta-analysis](https://doi.org/10.1371/journal.pone.0282838)

### `hybrid-tolerated-exposure` — heuristic

Start with completed comparable work that the athlete reports tolerating. Compare running duration,
distance and intensity separately from hard lifting sets and impact work. Change one running demand
at a time as a candidate default. Hold progression when the decision depends on missing exposure
or symptom information. [Evidence and replay cases](evidence-readiness-and-hybrid.md#candidate-hybrid-planning-rules)

### `comparable-running-heart-rate` — limited

Exercise heart rate at a standardized submaximal running speed can track aerobic changes, with mixed results
across protocols. Absolute bpm changes require repeatable conditions and do not by themselves establish improved
fitness. The pilot filters warm-up, steady effort, pace, grade, duration, conditions and sensor, then compares
equal periods with at least three sessions each. Numeric eligibility thresholds are product heuristics.
[Systematic review](https://pubmed.ncbi.nlm.nih.gov/36332619/)

### `exercise-progression-profiles` — heuristic

Heavier loads favor maximal strength. Hypertrophy responds across a wide loading range, with moderate loads
recommended by the IUSCA for most sets on practical grounds. In an eight-week trial including squats, leg
extensions and calf raises, rep and load progression produced broadly similar adaptations. These findings
support prioritizing load for strength-specific lifts and reps for accessory work. Exercise-level defaults are
coaching heuristics. Injury epidemiology in strength sports does not establish a safe minimum rep count for
curls, raises or other isolations.

[ACSM 2026](https://doi.org/10.1249/MSS.0000000000003897) ·
[IUSCA 2021](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323) ·
[Plotkin et al. 2022](https://doi.org/10.7717/peerj.14142) ·
[Injury review](https://doi.org/10.1136/bmjsem-2024-001884)

### `performance-progression` — heuristic

Isometric adaptation depends on position, intensity and intent. Use held seconds as a comparable measure within
the same position. Start at 20 seconds and add five seconds after manageable effort up to one minute as a
coaching default. For power, ACSM favors a fast concentric intent with moderate loads. Use short sets and stop
when speed or technique drops, without predicting load from repetition performance. A 2% increase in time or
distance after a manageable conditioning interval is a small editable starting adjustment.

[Oranchuk et al. 2019](https://pubmed.ncbi.nlm.nih.gov/30580468/) ·
[ACSM 2026](https://doi.org/10.1249/MSS.0000000000003897)

### `exercise-substitution` — moderate

Reviewed 2026-12-11 against the [substitution design](design/exercise-substitution.md).
The reviewed directional match is barbell bench press to floor push-ups for a confirmed chest hypertrophy
purpose, conditional on suitable difficulty and a feasible rep/effort dose. It never preserves barbell-specific
strength. ACSM's 2026 overview supports specificity; Kikuchi and Nakazato's small eight-week trial supports
chest/triceps growth with appropriately adjusted push-ups. This is conditional programming guidance, not a
claim of identical regional growth. Catalogue tags and row patterns surface variations only (heuristic).

Adversarial review: the push-up trial cannot justify converting bench kilograms or body mass to resistance,
generalizing to trained lifters or every setup, or inferring equivalence from EMG. Different row emphasis,
unknown custom data and unknown purpose receive no equivalence claim. First-set calibration at RPE 7 and
the two-exposure history threshold are conservative product heuristics; effort estimates can be inaccurate.
Equipment and difficulty require athlete confirmation. No original load or e1RM enters a substitute target.

Refs: [ACSM 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/);
[Kikuchi and Nakazato 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5812864/);
[Haugen et al. 2023](https://doi.org/10.1186/s13102-023-00713-4);
[Kassiano et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35438660/);
[Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/).

Directional extensions for #1035 use the [design review](design/exercise-substitution.md).
Squat to leg press, barbell to dumbbell RDL and standing to incline curl use heuristic
pair-level judgments. Cable to incline row is heuristic because direct regional evidence
is unavailable. None establishes regional equivalence or exercise-specific strength.



## Running intensities and plan checks

Searched 2026-12-09, from search summaries and abstracts. See ADR-0061.

### `running-fitness-estimate` — limited

Riegel's equivalence was well calibrated up to a half marathon and too fast for the marathon in 2,303 recreational
runners. → Paces come from a race of 1.5 km to a half marathon in the last 12 weeks (window: heuristic). Critical
speed from habitual training agreed with time trials in 23 recreational runners, but needs efforts known to be hard,
so it is not used. Refs: [Vickers and Vertosick 2016](https://doi.org/10.1186/s13102-016-0052-y);
[remote critical speed 2023](https://doi.org/10.1123/ijspp.2023-0276). Reviewed 2026-12-09.

### `running-intensity-zones` — heuristic

Threshold is the pace the race predicts for one hour, intervals the pace of a 3 to 5 km race, easy 1.2–1.35 times the
threshold pace, as common coaching practice. Without a race, the talk test. Age-based maximal heart rate errs by
about 10 bpm, so no heart-rate zones are derived. Goal realism follows the gain seen in controlled 10-week trials
of recreational runners, about 3–5% of race time (extrapolated from 10 km results; no 5 km trial found): plausible
up to 0.3% a week (3% in a block), ambitious up to 0.5% a week (5%), beyond that or over a 10% gap far beyond; under
1.5% is within the noise of the equivalence. These are product defaults. Ref: [Esteve-Lanao et al. 2013](https://pubmed.ncbi.nlm.nih.gov/23752040/). Refs: [talk test](https://pubmed.ncbi.nlm.nih.gov/21311346/);
[maximal heart rate](https://pubmed.ncbi.nlm.nih.gov/11153730/). Reviewed 2026-12-09.

### `running-intensity-distribution` — heuristic

Polarized and pyramidal distributions gave similar time-trial results; recreational athletes may gain more from
pyramidal. No distribution, long-run share or weekly increase is proven optimal. → Review more than two hard runs a
week; over 25% hard time (Daniels caps threshold near 10% and intervals near 8% of weekly distance, and Seiler's
elites keep about 20% hard); a long run over 30% of the week's time, or 1.5 times an average run when that is more (50%
with three runs; Daniels and Hansons cap it near 25–30%), or over 150 minutes (Daniels' cap; one source says 120);
over 30% more weekly running time than the week before. The first planned week uses recorded running time from
the preceding seven days when the history read succeeds and the recorded runs have known, positive durations.
The 30% threshold is a coaching prompt to review progression. Nielsen et al. found no significant association
between a greater than 30% distance increase over two weeks and distance-related injuries in novice runners
(HR 1.59, 95% CI 0.96–2.66). Frandsen et al. found no significant week-to-week distance association with overuse
injury in 5,205 adult runners. Both studies measured distance. The app compares duration and makes no injury-risk
inference.
Refs: [Rosenblat et al. 2025](https://doi.org/10.1007/s40279-024-02149-3);
[Oliveira et al. 2024](https://doi.org/10.1007/s40279-024-02034-z);
[running injuries review](https://pmc.ncbi.nlm.nih.gov/articles/PMC9528699/);
[Nielsen et al. 2014](https://doi.org/10.2519/jospt.2014.5164);
[Frandsen et al. 2025](https://doi.org/10.1136/bjsports-2024-109380). Reviewed 2026-12-09.

### `running-race-taper` — limited

Tapers of up to 21 days with 41–60% less volume at the same intensity and frequency improved time trials in mixed
endurance athletes. Mujika and Padilla recommend progressive tapers that cut volume by up to 60–90%
and frequency by no more than 20%, for 4 to over 28 days. → Review a plan whose final week cuts less than 30% from the
two weeks before. The line sits between surveyed practice (22% for high mileage) and the 41–60% target.
Refs: [Wang et al. 2023](https://doi.org/10.1371/journal.pone.0282838);
[Mujika and Padilla 2003](https://pubmed.ncbi.nlm.nih.gov/12840640/). Reviewed 2026-12-09.

### `running-critical-speed` — limited

Critical speed (CS) is the boundary between speeds the body can hold in a steady state and speeds it cannot. It is
fitted from two or three maximal efforts of about 2–15 minutes (distance against time). See the plan in
[running fitness without a race](design/running-fitness-without-race.md).
- A cycling comparison of field and laboratory tests found a mean error of 2.2% for CP but 27% for W′ (the work above
  it); Karsten et al. validated 3, 7 and 12-minute field tests, and a single-visit running field test gave a D′
  significantly different from the real one (Galbraith et al. 2015). I did not read these papers in full.
  → Use CS only, never D′.
- Efforts shorter than 3 minutes raise CS and efforts longer than 30 minutes lower it; different valid trial sets
  give different CS (Vandewalle et al. 1997; Jones et al. 2010). → Accept efforts of 3–30 minutes only.
- Speed from watch GNSS or shoe sensors varied about twice as much as power-meter data (CV 10.9% vs 4.9% when predicting a
  60-minute run from 1, 3 and 10-minute trials; Ruiz-Alías et al. 2024). GNSS speed is also worse on bends and sudden
  changes. → Take pace over windows of distance and time, never instantaneous speed.
- Raw Strava-style training data from 31,190 marathoners gave a CS from the best 400 m, 800 m and 5 km that predicted
  marathon time with 7.7% error (R² 0.695; Smyth and Muniz-Pumares 2020). That is useful for pacing, not precise, and
  the study did not check CS against a lab test.
- The moderate–heavy boundary (top of easy running) lies at 82.3% of CS (95% CI 81.1–83.6; 26 studies, 527 runners;
  80.6% at low CS, 84.2% at high; Hunter et al. 2024). Our easy range (1.2–1.35 × one-hour pace) sits close to this.
- Critics argue the hyperbolic model holds only for maximal efforts of roughly 2–15 minutes and that published CS often
  matches a 20–60 minute pace; part of its popularity comes from power-meter marketing (Run-Motion commentary, not
  peer reviewed). Treat CS as a pace that a runner can hold for about 30–40 minutes, not as a physiological constant.
Refs: [Karsten et al. 2015](https://research.aber.ac.uk/en/publications/validity-and-reliability-of-critical-power-field-testing/) ·
[Smyth and Muniz-Pumares 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7664951) ·
[Ruiz-Alías et al. 2024](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC11534629/) ·
[Hunter et al. 2024](https://pubmed.ncbi.nlm.nih.gov/39048094/) ·
[Run-Motion](https://en.run-motion.com/critical-speed-running-science-debunks/). Reviewed 2026-12-09.

### `running-training-best-efforts` — heuristic

A hard effort found in training is a lower bound on fitness, not a measurement: nothing tells the app the runner was
at the limit. Daniels warns that a non-maximal or easy race gives paces that are too slow
([VDOT](https://vdoto2.com/LearnMore/TrainingDefinitions)), and the training-data CS above is only as good as the
best efforts the runner happened to run. COROS uses the last six weeks of training for its running-fitness and race
predictions ([COROS](https://coros.com/stories/coros-metrics/introducing-running-fitness)); Stryd checks its critical
power against reported effort ([Stryd](https://blog.stryd.com/2026/02/17/closer-look-improved-critical-power-accuracy-in-adaptive-training/)).
Both are vendor claims, not validation. Stryd's CP from its website was a realistic but method-dependent estimate,
about the level of a 3-test CP (Dearing and Paton 2022;
[Biology of Sport](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC10286607/)); a Slowtwitch thread agrees on repeatability
but notes accuracy was not tested ([thread](https://forum.slowtwitch.com/t/stryd-power-estimates/758319)).
→ A fitness estimate from training is shown as "at least", never as a limit, and cannot make a goal look
unrealistic; only a race can. `RunningBestEfforts` finds the efforts: the fastest time over 400 m–10 km and the
longest distance in 3–30 minutes, over whole windows of the last 42 days. A window with a pause (a sample gap over
10 s, a stop of 5 s or more, a stopped timer), a GPS jump over 10 m/s, net descent over 10 m/km or a pace outside
2:30–12:00 /km is skipped; runs without a recorded track use whole laps, distances only. These limits are product
heuristics. The training assessment excludes linked easy runs and requires the shortest effort's pace to be more
than 1.5% faster than the longest effort's pace. This applies the existing pace-noise allowance as a heuristic for
a nearly flat curve, since unlabelled runs have no verified effort rating. Reviewed 2026-12-09.

### `running-time-trial` — heuristic

A run the athlete marks as a 12-minute all-out time trial counts like a race for the pace table (ADR-0062). The
validity of a 12-minute test for running was **not verified**: I found no running study I could tie to this exact
test, and I did not read any in full. The only support is the range check of `running-fitness-estimate`: Riegel's
equivalence was calibrated from 1.5 km up to a half marathon, and a 12-minute run lies inside it (about 2.5–4 km for
most runners). The 12-minute length itself comes from field tests of cycling critical power
(Karsten et al. 2015, see `running-critical-speed`), which is another sport. An effort that was not maximal gives paces
that are too slow (Daniels, see `running-training-best-efforts`), and nothing in the app can tell. So the test is a
suggestion, with the conditions that keep it comparable: flat ground, rested, mild weather and a warm-up. Distance
must be 1.5–21.2 km, the pace and net-descent checks of a race apply, and the 84-day window applies. A run of 10–15
minutes can be marked; the exact length is not tested. → Heuristic. Refs: none beyond those cited here. Reviewed 2026-12-09.

### `running-pace-drift` — heuristic

Buchheit and Laursen (Sports Med 2013, [PMID 23539308](https://pubmed.ncbi.nlm.nih.gov/23539308/)) describe work
and recovery intensity as distinct inputs to interval training. Compare recorded work pace with the session's
prescribed pace. For a steady threshold prescription, use the whole-run pace if work steps are unavailable.
More than 5% slower in at least three of the last four comparable sessions is a coaching heuristic for suggesting a
pace review. The cutoff and the count have no validation. The cue does not update the fitness estimate or plan.

### `running-heart-rate-pace` — limited (planned, no rule on paces)

The heart-rate/speed line of an individual is close to linear in submaximal running, but its slope and intercept
differ between runners, and heat, hills, fatigue and dehydration move it without any change in fitness. In a small
controlled study, average heart rate rose over time during steady running in the heat
([running and cycling in heat](https://pubmed.ncbi.nlm.nih.gov/32102057/)). Plan compares similar linked easy runs
using heuristic distance, elevation and temperature limits. The study does not validate those limits.
The 84-day window, minimum four runs spanning 28 days, 25% distance tolerance, ascent/descent caps of 10 m/km,
5 °C known-temperature tolerance, and 3% pace / 5 bpm similarity bands are product heuristics.

Adversarial review 2026-12-10: the systematic review of
[running-based submaximal protocols](https://pmc.ncbi.nlm.nih.gov/articles/PMC9940993/) and the
[exercise-heart-rate meta-analysis](https://pmc.ncbi.nlm.nih.gov/articles/PMC10039193/) concern controlled tests,
not averages from unmatched outdoor runs. Search-indexed summaries were available; full text was inaccessible.
Together with the heat study above, they support keeping this result descriptive, with the conditions caveat,
and separate from fitness estimates and prescriptions. They do not validate this grouping or its thresholds.
Unknown weather, hydration, effort and wrist-sensor error remain uncontrolled. The card includes the common
evidence disclaimer. Aerobic decoupling is optional in #535 and is not implemented here.
- Watch VO₂max estimates (heart rate plus pace) carry real error: the Apple Watch read 6.1 mL/kg/min low on average
  (mean absolute error 13%, n = 30; [Apple Watch 2025](https://pubmed.ncbi.nlm.nih.gov/40373042/)); Garmin and Polar
  estimates showed large random error ([Polar V800 and Garmin 230](https://pubmed.ncbi.nlm.nih.gov/30640299/)) and
  mixed results in trained athletes ([Forerunner 245](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12881131/)). A
  maximal heart rate set 15 bpm low gives about 9% error in the estimate (secondary source,
  [Wareable](https://www.wareable.com/garmin/how-garmin-calculates-estimates-vo2-max-accuracy)). → No VO₂max or paces
  from heart rate. Use the watch value only as the user's own device number, if at all.
- In an older comparison, the heart-rate deflection point gave a threshold speed above the lactate one and could not
  be validated, and a 30-minute time trial still had a standard error of 0.21 m/s (about 0.76 km/h) for lactate-threshold
  speed in 27 competitive runners ([methods comparison](https://pubmed.ncbi.nlm.nih.gov/16095403/); summaries only,
  I could not tie each figure to one paper). → No threshold from the heart-rate curve.
- Aerobic decoupling (pace-to-heart-rate drift, "Pa:HR") under 5% on a long steady run is Friel's practitioner
  benchmark; no study validates the 5% line, and heat and dehydration inflate drift
  ([TrainingPeaks](https://www.trainingpeaks.com/learn/articles/aerobic-endurance-and-decoupling/),
  [Polar](https://www.polar.com/en/guide/cardiac-drift-effect-on-training)). → May be shown as information on steady runs of
  an hour or more, labelled a convention, with no recommendation tied to it.
- A fall in pace at the same heart rate is ambiguous: a summer of data showed drift above 8% and slower pace at similar
  effort ([Wareable](https://www.wareable.com/smartwatches/my-summer-running-pace-got-slower-what-my-garmin-data-really-showed)),
  and COROS says heat first lowers efficiency and acclimation restores it
  ([COROS](https://coros.com/us/stories/coros-coaches/c/training-and-racing-in-the-heat)). A pace × heart-rate
  "efficiency" correlated with volume and season progress in a small sample ([arXiv 2509.05961](https://arxiv.org/pdf/2509.05961v2)).
  → Compare only like with like: similar duration, grade and conditions, over several runs, and never state a change in
  fitness from one run. Reviewed 2026-12-09.

### Practitioner guidance for the running rules

Checked 2026-12-09 from search summaries. Coaches' books, coaching articles and one elite case study are expert
practice, not trials: they inform the `heuristic` defaults above and never raise a level. No forum thread was read, so
none is cited.

- **Paces** (`running-intensity-zones`). Daniels' VDOT turns one flat-out race into easy, marathon, threshold,
  interval and repetition paces and warns that a non-maximal or poor-conditions race gives paces that are too slow
  ([VDOT definitions](https://vdoto2.com/LearnMore/TrainingDefinitions)). A third-party VDOT calculator gives a 20:00
  5 km 5:06–5:28 /km easy, 4:16 threshold and 3:55 intervals ([the5krunner](https://the5krunner.com/tools/running-calculators/vdot-calculator/));
  our table gives 5:06–5:44, 4:15 and 3:53–4:00 (`RunningIntensityTests`). The easy range is 61–71% of VDOT by the
published Daniels–Gilbert oxygen-cost equation (my check), inside Daniels' 59–74%. We add no marathon or repetition pace. Coaching
  articles agree most runners run easy days too fast and judge by talk test, which is why a race is needed and the
  too-fast easy check exists ([Tom's Guide](https://www.tomsguide.com/features/youre-probably-running-your-easy-miles-too-fast-heres-how-to-pace-yourself)).
- **Distribution** (`running-intensity-distribution`). Seiler's review of elite endurance athletes found roughly 80%
  of sessions at low intensity, with few at threshold, in athletes training 10–13 times a week
  ([Seiler 2010](https://pubmed.ncbi.nlm.nih.gov/20861519/)). Kenyan elites split between a high-volume low-intensity
  and a low-volume high-intensity model ([Billat et al. 2003](https://pubmed.ncbi.nlm.nih.gov/12569219/)), so elite
  practice supports no single distribution. The Norwegian double-threshold method rests on practitioner lactate data;
  coaching critiques say 30–60 km/week amateurs gain more from base volume and easy running than from copying it, and
  its main risk is running the threshold sessions too fast ([Marathon Handbook](https://marathonhandbook.com/double-threshold-training/)).
  → The app prescribes no lactate-guided threshold work. Our 25% hard-time limit sits just above Daniels' caps and the 80:20 pattern
  because durations include some easy running.
- **Long run** (`running-intensity-distribution`). A secondary source gives the Hansons long-run cap as 25–30% of
  weekly mileage ([Athletics Weekly](https://athleticsweekly.com/?p=45900)); Magness argues a weekly long run is not
  required ([Running Magazine](https://runningmagazine.ca/sections/training/why-you-dont-need-to-do-a-long-run-every-weekend/)).
  The 30% limit would flag most three-run weeks, so it rises to 1.5 times an average run (50% with three runs).
- **Taper** (`running-race-taper`). Pfitzinger advises shorter long and easy runs and extra rest days while keeping
  short VO2max and tempo work ([article](https://www.goodreads.com/author_blog_posts/13758916-tips-for-nailing-your-marathon-taper)).
  Suunto's survey of existing marathon plans found peak-to-race-week cuts of 22% ± 12% above 90 km/week and
  50% ± 24% below 40 km/week; it reports practice, not an optimum ([Suunto](https://us.suunto.com/blogs/blog/marathon-taper)).
  Our 30% minimum is above the high-mileage practice and below low-mileage practice. No Canova source was found.

#### Not found for critical speed and heart rate

Checked 2026-12-09. No Magness, Pfitzinger or Canova source prescribes critical speed or a fitness estimate from
training; Magness's split-threshold session (threshold work broken up with easy recovery when form slips) is the
nearest practice ([Running Magazine](https://runningmagazine.ca/?p=110911)). No LetsRun or Reddit thread was read;
the only forum source is the Slowtwitch thread above, cited for repeatability only. No study validates the 5%
decoupling line or a fitness estimate from training-run best efforts against a race. The plan therefore ships no
pace from these methods as fact.
### `easy-run-effort-comparison` — heuristic

An athlete can opt into a named repeat-easy protocol and confirm similar route, grade and weather, and that the run was not part of intentional progression, when recording whole-session CR-10 effort. Compare at least four earlier ratings from days 15–42 with at least two recent ratings from the last 14 days; recent median must be at least 2 points higher. Reports without a confirmed protocol, a valid self-reported RPE, or conditions/progression confirmation do not count. Duplicate source recordings are merged; races, time trials, run/walk sessions, and mismatched duration, distance, run kind or known treadmill grade are excluded. Missing grade metadata is only comparable when missing on both runs. No weather or route measurement is available, so athlete confirmation remains a weak comparability claim and the cue asks the runner to review conditions. These sample counts, windows and threshold are unvalidated heuristics; the cue does not diagnose fatigue or change a plan.

The evidence is indirect: Roete et al. (2021) found possible RPE changes in small overload studies, with mixed results across running intensities; it does not validate this everyday comparison. See [the systematic review](https://pure.rug.nl/ws/files/179018414/A_Systematic_Review_on_Markers_of_Functional_Overreaching_in_Endurance_Athletes.pdf), [Saw et al.](https://bjsm.bmj.com/content/50/5/281), and [Duignan et al.](https://doi.org/10.4085/1062-6050-0528.19). Reviewed 2026-12-12.

### `continuous-run-plan-step` — heuristic

Plan evaluation compares a prescribed continuous distance with the longest known continuous stretch in the previous
28 days plus the 250 m step used by `run-walk-progression`. It warns above that step and reports the check as
unavailable without measured splits or a declared continuous run. Structured repetitions and duration-only
prescriptions are left unchecked because their continuous distance is unknown.

**Evidence review.** The [2025 cohort](https://doi.org/10.1136/bjsports-2024-109380) studied total session distance
over 30 days, so it cannot validate this continuous-stretch threshold. The [systematic review](https://pubmed.ncbi.nlm.nih.gov/30534459/)
found limited evidence for load changes and injury. The 250 m step and 28-day comparison remain product heuristics,
not a demonstrated safe increase. The warning is advisory and does not change progression or readiness.
Reviewed 2026-12-27.

The next progression stretch is also accepted when the app removes the last walk break.

### `personal-comparable-observations` — heuristic

The proposed [retrospective specification](design/readiness-and-hybrid-planning.md#comparable-personal-observations)
uses fixed comparisons and a chronological holdout. The sample floors, matching windows
and lags are product heuristics. They have no validated individual performance threshold.
[Self-tracked time series methods](https://statsof1.org/2018_daza_latexversion.pdf) describe
the assumptions needed to interpret observational associations causally.
[Load–velocity prediction review](https://doi.org/10.1007/s40279-023-01854-9) cautions
about individual strength estimation. [Wearable review](https://doi.org/10.1016/j.jacc.2023.04.054)
describes measurement and context limitations. Neither validates the proposed gates.
The [HRV-guided training review](https://doi.org/10.1111/sms.13802) does not establish
that these retrospective associations improve prescriptions. Reviewed 2026-12-29.

The Recovery detail ([ADR-0082](adr/0082-show-retrospective-recovery-observations.md)) shows a difference
only when an exact sign test on the matched pairs passes at 0.11 in both periods. That gate, the "undeclared"
training phase and the source standing in for the sensor are heuristics. Time of day is not matched. The gate
does not estimate uncertainty, and the detail says a difference may be chance and does not show cause.
It reads the last completed calendar quarter, about four looks a year. Under no effect with independent
pairs: per look at most 2.4% per finding (1.6% at the floors); per year at most 9.3% (6.2% at the floors).
Late-synced or edited records can change a closed quarter, and so can Garmin's 180-day track retention, one day
short of the oldest window read. A check-in naming a poor night does not exclude a run, so the short-sleep group
is not filtered by the athlete's report of it; other named causes, illness, pain and high stress do.

Adversarial review 2026-12-31 ([ADR-0052](adr/0052-evidence-review-instead-of-clinical-sign-off.md), PR #1190):
[Craven et al. 2022](https://doi.org/10.1007/s40279-022-01706-y) support the 6 h short-sleep boundary at group
level only (acute sleep loss, heterogeneous, mostly male samples); it does not validate an individual
comparison. [CENT 2015](https://doi.org/10.1136/bmj.h1738), the reporting standard for single-person trials,
was checked for precision: these observations are retrospective and unrandomised and give none.

`RunningRecoveryComparison` contrasts one same-day recovery signal instead of the specification's prior-day
training dose. Its 2% pause limit, two familiarisation runs, 15% duration, 5 °C, 0.5 effort and 5 bpm
tolerances are also product heuristics without validated thresholds. It is descriptive only and is displayed
under ADR-0082.

`RunLiftPairingComparison` groups matched observations by order and interval. Its 3, 24 and 48 hour bins,
3-pair minimum, one-rep, 2% speed and 1 RPE margins are product heuristics. The order and timing findings
under `concurrent-residual-fatigue` are group results and set no personal wait time. It is not displayed.
[Sangan et al. 2021](https://doi.org/10.1123/ijspp.2020-0904) report coefficients of variation of 2.5 to 5.6%
on retest (11 runners, abstract only read) in a submaximal run test at prescribed effort, across speed, heart
rate and lactate, so the 2% speed margin may be within normal variation.

### `muscle-set-preview` — heuristic

Reviewed 2026-12-31 for [#1020](https://github.com/droidsam1/overreach/issues/1020).

A bounded preview can keep progressing work, consider one extra weekly set for a prioritized stall,
or consider one fewer after two comparable reports of poor tolerance. Missing or conflicting
coverage and ceilings suppress the preview. The two-report threshold and one-set step are coaching
choices. [Pelland et al.](https://pubmed.ncbi.nlm.nih.gov/41343037/) support fractional volume
accounting and diminishing returns at population level. The [ACSM overview](https://pubmed.ncbi.nlm.nih.gov/41843416/)
supports individualization. Neither establishes that this intervention resolves a stall. Maintenance
windows and other conflicting plan adjustments are excluded until their doses can be reconciled.

### `cycle-withdrawal-bleeding` — heuristic

Reviewed 2027-01-01 for [#1250](https://github.com/droidsam1/overreach/issues/1250).
[Cleveland Clinic](https://my.clevelandclinic.org/health/symptoms/withdrawal-bleeding) describes bleeding after
hormone withdrawal, and [University Hospitals Birmingham](https://www.uhb.nhs.uk/gps/referrals/referrals-by-specialty/neurology/epilepsy-and-seizure-referral-pathway/contraception-and-anti-seizure-medication/)
describes onset approximately three days after stopping a pill. Neither validates a universal seven-day
cutoff or a one-day gap. The app groups possible withdrawal episodes conservatively and retains all bleeding
for urgent referrals. A real period can be excluded, especially with methods that permit ovulation.
Method-specific rules remain deferred to #1241.

[CDC guidance on injectables](https://www.cdc.gov/contraception/hcp/usspr/injectables.html) describes variable return to ovulation after the last injection. The due date is a practical boundary and does not establish ovulation.
