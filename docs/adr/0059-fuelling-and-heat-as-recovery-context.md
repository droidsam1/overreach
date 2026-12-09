# 0059 — Fuelling, body-mass trend and heat as recovery context

- **Status:** Proposed (the owner approves before any feature code; issue #510)
- **Date:** 2026-12-09

## Context

Readiness, deload and plan advice read sleep, HRV, resting HR, check-in answers, cycle, weather and a declared cause
for deviating days ([ADR-0049](0049-recovery-stress-and-check-in-questions.md)). They do not read fuelling. A sustained
energy deficit can look like "too much training" (flat or falling performance, fatigue, low HRV or raised resting HR),
and the app would answer with a deload or an easier week when the missing input is food. Heat does the same on single
days. `docs/product.md` says "Nutrition comes later"; [ADR-0048](0048-training-load-immunity-and-soreness.md) rules
out supplement advice. This ADR sets the boundary. It is a research record: searches were run on 2026-12-09 and most
sources were read from abstracts or excerpts, not full text (see Limits).

### What the evidence says

1. **REDs is a consensus syndrome, not a measurement.** The 2023 IOC consensus defines Relative Energy Deficiency in
   Sport as health and performance harms from low energy availability (LEA), covers male athletes, and adds a clinical
   tool (REDs CAT2). It reports prevalence from about 15 % to 80 % depending on sport, mostly in competitive athletes
   (Mountjoy et al. 2023, *Br J Sports Med* 57:1073, doi 10.1136/bjsports-2023-106994). Management is dietary and
   clinician-led.
2. **Recreational and male athletes.** A survey of 108 competitively trained male endurance athletes found about 47 %
   at high risk of LEA with female-derived cut-points and about 80 % at some risk; the authors say male cut-points are
   unknown ([PMC6843850](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6843850/)). A systematic review of male athletes
   found LEA common in endurance and weight-class sports but from few, small studies
   ([McGuire et al., Univ. of Limerick](https://pure.ul.ie/en/publications/low-energy-availability-in-male-athletes-a-systematic-review-of-i/)).
   Nothing found estimates prevalence in recreational hybrid athletes.
3. **Screening tools do not fit self-use.** LEAF-Q was validated for female endurance athletes and about 12 of its
   items concern menstrual function, so it cannot be used in men (systematic review of LEA/REDs questionnaires,
   *J Eat Disord* 2021, doi 10.1186/s40337-021-00396-7). A male questionnaire (SEAQ-I) exists with thinner validation.
   REDs CAT2 is a clinician tool built on objective indicators; a 2024 systematic review of biomarker agreement with it
   found 7 of 13 studies at 60 % agreement or better (*Sports Med*, doi 10.1007/s40279-024-02108-y; read from the
   snippet). A critical review argues that energy availability cannot be measured accurately enough in the field.
4. **Intake data are unreliable.** In doubly-labelled-water comparisons self-reported athlete intake runs about 10–50 %
   below expenditure, mostly under-recording (mean about 19 % low in one systematic review of 11 comparisons;
   [Nutr J 2014;13:41](https://link.springer.com/article/10.1186/1475-2891-13-41)). Smartphone photo logging lowers
   burden but remains inaccurate for individuals ([Roberts et al., J Sports Sci 2022 (ecological validation)](https://pure.northampton.ac.uk/files/43517635/Roberts_etal_JSE_2022_Ecological_validation_and_practical_challenges_of_conducting_dietary_analysis_in_athletic_individuals_using_a_novel_remote_food_photographic_method_mobile_phone_application.pdf)).
   Dietary energy that a user happens to log in Apple Health would be incomplete and biased low.
5. **Body mass is a context signal, not a verdict.** Daily mass moves with hydration, glycogen and gut content. NATA
   ties a loss above 5 % within a session to impaired performance and symptoms
   ([Casa et al. 2017, NATA statement](https://pubmed.ncbi.nlm.nih.gov/28985128/); ACSM 2007 stand,
   [PMID 17277604](https://pubmed.ncbi.nlm.nih.gov/17277604/)). No validated threshold for a *trend* that should
   prompt a fuelling question was found; any threshold is a heuristic.
6. **Protein and carbohydrate.** ISSN: 1.4–2.0 g/kg/day for exercising people; carbohydrate about 1.2 g/kg/h with
   protein only when glycogen must refill within about 4 h
   ([ISSN protein 2017](https://jissn.biomedcentral.com/articles/10.1186/s12970-017-0177-8);
   [ISSN nutrient timing 2017](https://link.springer.com/10.1186/s12970-017-0189-4)). No 2025 stand specific to
   concurrent training was found. Targets are actionable only with food tracking, which the app does not do.
7. **Heat.** In a 1,258-race analysis, performance fell about 0.3–0.4 % per degree WBGT outside roughly 7.5–15 °C
   WBGT (10–17.5 °C air), and WBGT predicted better than air temperature (the analysis is cited in a search result I
   did not open in full; [Sports Med 2023 review of short relocation acclimatisation](https://link.springer.com/article/10.1007/s40279-023-01972-4)
   is the acclimatisation source). Heat acclimatisation improves performance in meta-analyses of trials, but no study
   found quantifies how far it offsets race-pace loss. The weather source of [ADR-0046](0046-weather-providers.md) gives
   air temperature, not WBGT.
8. **Harms of nutrition tracking.** Calorie-tracker use is associated with eating concern and restraint in
   cross-sectional work (Simpson and Mazzeo 2017, *Eat Behav*, [PMID 28214452](https://pubmed.ncbi.nlm.nih.gov/28214452/);
   a 2025 *Body Image* systematic review reports the same direction). Athlete-specific evidence is thin and the
   designs are correlational. The practical lesson is to screen before prescribing intake and not to push calorie
   goals.

## Decision

1. **No energy-availability number, no calorie or macro targets, no food logging, no supplement advice.** Findings 3
   and 4 show the number cannot be computed reliably from what the app has, and finding 8 shows pushing it can harm.
   Extends [ADR-0048](0048-training-load-immunity-and-soreness.md).
2. **No screening questionnaire in the app.** LEAF-Q does not apply to men and CAT2 is clinician-led. The app tells
   the user a clinician or sports dietitian can assess it.
3. **Optional body-mass reading from Apple Health (read-only, off by default).** Used only as a smoothed trend (median
   over about 14 days, at least 4 readings in 28 days, otherwise nothing is shown or inferred). Dietary energy and
   water are not read. Stays on the device, is not in backups beyond existing health caches, and is excluded from AI
   context and reports unless the user turns it on for them.
4. **A single "fuelling pattern" cue, never a diagnosis.** It appears only when the user has opted in and at least
   three of these coincide over about 4 weeks: a body-mass trend decline, low energy answers in the check-in, flat or
   falling performance (`performance-trend-pilot`/stall rules), HRV or resting HR persistently off baseline, and, for
   users with natural-cycle tracking on, a missing or irregular cycle (`cycle-symptoms`). Wording: "Several signals
   point to under-recovery. Fuelling can be one cause. Consider eating more around training and talk to a doctor or
   sports dietitian." It includes the evidence level (`limited`), the disclaimer (`HealthAdviceText.disclaimer`) and
   the reasons. It suppresses weight-change numbers, proposes no weight loss, and never changes training loads.
5. **Missing data lowers confidence.** Fewer than three signals with data, or no body-mass data, shows nothing.
   Intentional diet changes are acknowledged: "I am changing weight on purpose" (one tap, remembered for 8 weeks)
   hides the body-mass signal but not the others. A "don't show fuelling cues" setting turns the cue off for good.
6. **Red flags escalate to "see a clinician".** Missing periods for 3 months or more, stress-fracture or recurrent bone
   pain, fainting, a rapid unplanned drop in mass, or eating distress go straight to the clinician message with no
   training advice. The app does not ask about eating disorders; it points to professional help when the user reports
   distress.
7. **Heat is run context, not a rule on load.** A run assessed on a day with air temperature above a configurable
   threshold (heuristic default, set from the 10–17.5 °C optimum above; start at 24 °C) shows "Heat may slow your pace.
   Slow down and drink to thirst" and is listed as a possible cause for HRV or resting HR deviations (already a cause
   in ADR-0049). No acclimatisation plan, no fluid prescriptions and no WBGT until a humidity source exists.
8. **Hydration, protein and carbohydrate:** no rule. The Further Reading list ([ADR-0030](0030-further-reading.md)) may
   link a position stand later.

## Consequences

- New evidence entries `energy-availability-screening`, `fuelling-pattern-cue`, `body-mass-trend`, `dietary-intake-self-report`,
  `nutrition-tracking-harms` and `heat-run-context` in [evidence.md](../evidence.md#fuelling-and-heat).
- Nothing in this PR changes code. If accepted, candidate issues (each its own PR): (1) opt-in body-mass trend
  reading and its Health permission with backup-compatible optional fields (ADR-0004/0018); (2) pure `Analytics`
  fuelling-pattern detection with fixtures: true pattern, intentional diet, missing data, cycle tracking off;
  (3) cue UI and strings in en/es/gl, plus the Assistant-context exclusion; (4) heat note on run assessments reusing
  the ADR-0046 forecast. None starts before the owner accepts this ADR.
- Risk: a false positive could worry an athlete, or a false negative could miss a deficit. The cue needs three
  signals, shows reasons and caveats, and can be turned off. Thresholds (decline size, 4-week window, 24 °C) are
  heuristics to replay on real histories before release, as in [ADR-0047](0047-muscle-balance-alerts.md).

## Limits of this research

Search date 2026-12-09, web summaries only: the IOC statement, the LEAF-Q review, the DLW reviews, the heat papers and
Simpson and Mazzeo were not read in full text, and the WBGT race analysis, the 2025 *Body Image* review and the 2024 CAT2
biomarker review were not opened. I found no recreational hybrid-athlete prevalence, no validated trend threshold for
body mass, no 2025 concurrent-training protein stand and no urine-colour or drink-to-thirst source. The ACSM 2007
statement predates the debate on drinking to thirst and is older than the five-year window; it is cited as a landmark
only.
