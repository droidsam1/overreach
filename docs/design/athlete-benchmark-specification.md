# Athlete benchmark specification

Audit date: 2026-12-13. Decisions for [#662](https://github.com/droidsam1/overreach/issues/662).
The [Progress design](progress-redesign-and-benchmarks.md) owns the broader screen and coaching work.

**Strength:** use a historical, bodyweight-normalized reference for documented meet lifts in a limited set of
published age and sex strata. **Running:** defer the comparison until an auditable race-finisher source is cleared.

## Strength source audit

- **Van den Hoek et al. (2024), version of record, methods and main tables.** The retrospective archive contains 809,986
  entries (571,650 male, 238,336 female) from 15 testing federations across five world regions, 1968–2022.
  Each result uses the heaviest successful judged attempt for that lift divided by the recorded meet weigh-in mass.
  Individuals can contribute repeatedly, and valid counts vary by lift. The paper publishes P10–P90 and 95% confidence
  intervals by sex and UN age group (Tables 3–4), by assigned IPF class (Tables 5–6), and reports joint age-by-class
  tables S1–S3 in the supplement. We could verify the main tables. The supplementary tables and their cell-level
  terms remain unverified. CC BY 4.0 applies to the version of record. Credit the authors and source, link the
  license, and identify any extraction or adaptation. Label: “Results from drug-tested, unequipped powerlifting
  competitions, 1968–2022.” The population is selected by meet participation, archival coverage and successful
  attempts. Rules, competition access and athlete mix vary across place and time. Frequent competitors can carry
  more weight, and the published intervals do not account for all sources of bias.
  [Article](https://doi.org/10.1016/j.jsams.2024.07.005) ·
  [Published PDF and license](https://research.usc.edu.au/esploro/outputs/journalArticle/Normative-data-for-the-squat-bench/991048879502621).
- **OpenPowerlifting, data service snapshot 01868f5d (2026-12-11).** The complete export lists 4,091,797 rows and the
  IPF-affiliate extract lists 1,549,151. These are archive rows across sex/competition categories, age, weigh-in mass,
  equipment, event and federation; counts are prior to any cohort filtering. Age may be absent or approximate.
  Meet entries recur across events and divisions, and identifiers can require reconciliation. The public-domain waiver
  covers the service's competition data, with attribution requested. Aggregate only and credit the project. A derived
  cohort would need its own reproducible eligibility and deduplication audit, including an entry-weighted versus
  lifter-weighted sensitivity check. Possible label: “Recorded [eligible category] results from [federations, years]
  in OpenPowerlifting.” No derived cell was approved here.
  [Snapshot](https://openpowerlifting.gitlab.io/opl-csv/bulk-csv.html) ·
  [License](https://openpowerlifting.gitlab.io/opl-csv/#data-licensing) ·
  [Field definitions](https://openpowerlifting.gitlab.io/opl-csv/bulk-csv-docs.html).
- **Perna et al. (2016), NHANES 2011–2012.** A weighted US population survey analysis of 6,897 participants
  (3,497 male, 3,400 female), ages 6+, with sex and age strata. The measure is the sum of peak standing dynamometer
  readings from both hands. The analysis excluded participants measured seated or using one hand, including some
  older participants. The public survey file is available. Rights to redistribute the journal tables were not verified.
  Label supported by the study: “US population handgrip strength, NHANES 2011–2012.” Grip strength cannot stand in
  for a barbell lift. The older non-athlete squat and bench norms discussed by van den Hoek have no deadlift
  comparison and were not cleared for reuse. General gym-user and general-population lift cells are suppressed.
  [Full study](https://pmc.ncbi.nlm.nih.gov/articles/PMC7197498/) ·
  [NHANES measurement file](https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2011/DataFiles/MGX_G.htm).

OpenPowerlifting's Tested field identifies the category, and federations do not report which individual lifters
were sampled in that field. Federation programs can test in and out of competition. **Drug-tested does not mean
individually verified lifetime drug-free.** Use the cohort label above and explain that it concerns competition
testing rules. Avoid “natural” labels and any individual inference. Judging typically checks squat depth, a
controlled paused bench with commands, and a deadlift lockout. Equipment and technical rules differ by federation
and era. IPF's March 2026 v3 rulebook illustrates the protocol, while Table 1 in the paper describes the historical
cohort's typical requirements. The rulebook and testing page are cited for context only, with no material bundled.
[OpenPowerlifting Tested field](https://openpowerlifting.gitlab.io/opl-csv/bulk-csv-docs.html#tested) ·
[IPF technical rules](https://www.powerlifting.sport/rules/codes/info/technical-rules) ·
[IPF testing](https://www.powerlifting.sport/anti-doping/testing).

### Strength eligibility and display

| Cell or measurement | Decision |
| --- | --- |
| Female or male source category × ages 18–35, 36–59 or 60–79 × squat, bench press or deadlift | Eligible reference set, 18 cells from Tables 3–4, pooled across weight classes. Use the central 60% range specified below. |
| Ages under 18 | Suppress. Adult-only product scope for optional comparisons. |
| Ages 80+ | Defer this stratum for the first release. Coverage falls sharply and varies by lift and sex. For example, Table 3 reports 103 female squat, 36 female bench and 96 female deadlift entries, with wide intervals for several boundaries. Reassess per lift with repeat-entry sensitivity. |
| Weight-class-only or joint age and class cells | Suppress. The marginal tables answer different questions and cannot be intersected. The joint supplement needs a separate audit. The paper reports only medians and intervals for joint cells with fewer than 20 entries. That reporting convention provides no general release threshold. |
| Totals, points, other lifts, other sports and unmatched categories | Suppress. |
| Gym sets, estimated 1RM, unjudged or failed singles, equipped attempts, or lifts with unknown provenance | Suppress. Preserve those values for personal trends where applicable. |

Use **P20–P80, the central 60% of published meet entries**, with the user's observed ratio and an accessible
summary. The two deciles are a descriptive display choice supported by directly published boundaries, with no
training target or individual percentile inferred. Use unrounded input ratios and the source's published precision.
Show the entry count for the selected lift and age/sex cell, period, geographic scope, pooled weight classes and
both published 95% intervals in detail. If the ratio falls inside either boundary's closed confidence interval,
report “Near the edge of the reference range.” Else describe the result relative to the range without grading it.
Suppress if count or interval metadata are missing or bounds are invalid or overlap. Confidence intervals describe
uncertainty in the estimated sample boundaries, with no guarantee of an individual's placement, measurement
equivalence or population representativeness. No universal minimum count is supported by this audit.

Require an official or explicitly confirmed official unequipped competition result for the chosen lift, the
heaviest successful attempt for that meet, age on the meet date, the result's matching published category,
and same-meet weigh-in bodyweight. Convert positive finite lift and bodyweight values into the same unit before
division. Reject estimated or missing values and results outside source coverage where it can be
verified. Keep the table keyed by source lift, age band and sex category. Bodyweight supplies the denominator.
The reference pools weight classes and relative strength still varies by class, so disclose that limitation.
A lift name and reps alone do not establish range of motion, equipment or judging. Even a logged single
provides insufficient evidence without meet provenance. The Epley-style estimate in Overreach is a model of
training performance with no validated mapping to judged meet outcomes for this feature.
[StrengthMetrics](../../Packages/OverreachCore/Sources/Analytics/StrengthMetrics.swift).

## Running source audit

- **Thuany et al. (2021), full article and Tables 1–3.** InTrack online convenience survey from five Brazilian regions:
  1,152 adults aged 18–72 (712 male, 440 female). Respondents recalled their best pace in seconds/km over their
  preferred distance. Table 2 groups by age and sex with distance pooled; Table 3 groups by sex and distance
  with age pooled. Table 3 male/female counts are 166/134 at 5 km, 216/161 at 10 km, 229/109 at half marathon,
  and 64/22 at marathon. The age curves also pool distances. Geography is uneven, the oldest cells have gaps,
  and there is no verified common road course, official timing or standardized race effort. CC BY 4.0 allows attributed
  reuse of the article. Supported label: “Self-reported best pace over preferred distance among surveyed Brazilian
  non-professional road runners.” No race-finisher or joint age/sex/distance cell is supported.
  [Full article and license](https://doi.org/10.3390/healthcare9070829).
- **RunRepeat finish-time calculator (updated 2024-03-01).** Reports 35 million results from over 28,000 races
  over about two decades for 5K, 10K, half marathon and marathon, and offers age and gender comparisons.
  The public commentary and tables do not establish the per-joint-cell counts, precise snapshot years, event
  selection, timing protocol, geography, course/surface mix, repeat finishers or reuse terms for its calculator
  data. Label if someday cleared: “Finish times from races in RunRepeat's [dated, scoped] result sample.”
  Suppress all app cells from this source. [Calculator and methods summary](https://runrepeat.com/how-do-you-masure-up-the-runners-percentile-calculator).
- **RunRepeat State of Running 2019 (updated 2024-03-25).** Separately reports 107.9 million results from more
  than 70,000 events in 1986–2018, with race-distance, geography, age and gender analyses. Race coverage is
  uneven and conditioned on finishing. Published aggregate trends do not supply a verified joint reference table
  with counts and consistent course and timing metadata. The page permits reuse of report material with attribution.
  That statement does not confirm rights to calculator data or underlying race records. Label for research only:
  “Recorded finishes in RunRepeat’s State of Running sample, 1986–2018.”
  [Report and reuse statement](https://runrepeat.com/uk/state-of-running).

All **5K, 10K, half-marathon and marathon × age × sex** race benchmark cells are suppressed in this audit.
An eligible future record must explicitly link a completed, officially timed result to the supported distance,
road surface, course eligibility, timing basis (chip or gun), event date, age at the event and source-compatible
race category. No bodyweight input. Require source permission, documented geography and race selection,
per-cell counts, timing and course rules, and a sensitivity analysis for repeated finishers and sparse strata.
Record the age boundary convention explicitly. Time runs in the opposite direction to lifted load: a shorter
official finish time is faster. Never turn GPS splits, moving time, trail or treadmill pace, workouts, estimated race
times or watch VO₂max into race percentiles. Finisher-only data omit non-starters and non-finishers, and qualifying
standards, cutoffs, elevation, weather and field mix affect applicability.

## Consent, privacy and coaching

Personal progress appears first. Reveal reference context only on explicit request. Explain each requested field
before selection. Ask for age band at the performance date where sufficient, without collecting date of birth.
For strength, ask for meet weight and the source's competition category. Choose “Female category,” “Male
category,” or skip for any reason, including a different category or no suitable match. For future race cohorts use
their own published category choices. This selection serves the source lookup and never sets a profile identity.
Do not infer data from name, appearance, HealthKit, prior results, or the user's performance. Cancelling leaves
the comparison off. Allow hiding it and clearing any saved comparison inputs. Keep inputs on device and out of
analytics telemetry, Assistant sharing and reports. Session-only inputs are sufficient for the reference lookup.
Any later optional persistence needs explicit consent and the repository's backup compatibility review.

Use neutral ranges and show where the source comes from. Offer a specific unavailable reason only after
the user opens reference context. Avoid red/green grades, rank badges, prompts to retest or weigh in, and goals
based on changing category. No combining sports or creating athlete rankings.

- **Arigo et al. (2023), full text, CC BY 4.0.** Three short digital daily-assessment studies of 112 US undergraduates
  (5/53/54). The studies measured choices among step-count profiles and, in the larger studies, motivation and
  recorded steps. Comparison preferences and associations differed across people and days. The exploratory samples
  do not represent hybrid athletes or validate a passive benchmark card. Design rationale only, with no reference
  strata or UI benchmark label. [Article](https://doi.org/10.2196/41239).
- **Anderberg et al. (2025), full text, CC BY 4.0.** A systematic review of 38 studies of fitness and diet monitoring
  and measures of body image, disordered eating and compulsive exercise. Populations and app exposures varied,
  with mostly cross-sectional evidence and limited intervention data. It supports care with bodyweight prompts
  and optionality, with no causal conclusion for this feature, reference strata or UI benchmark label.
  [Article](https://doi.org/10.1016/j.bodyim.2024.101836).
- **Currier et al. (2026), ACSM position stand, CC BY-NC-ND 4.0.** 137 systematic reviews, over 30,000 participants, healthy
  adults 18+, progressive resistance training trials. Outcomes include strength, hypertrophy and physical
  performance. Evidence addresses prescription variables by outcome. It supplies no athlete reference strata or benchmark label. Link to the article and summarize,
  without copying its tables. [Full text](https://pmc.ncbi.nlm.nih.gov/articles/PMC12965823/).

A band's useful next action is to view the personal trend or existing goal guidance. A band position or distance
from its boundary must never generate a target for load, volume, pace, frequency, bodyweight or recovery. The
reviews and position stand support prescription through the evidence-backed rules in [the evidence register](../evidence.md)
and [ADR-0012](../adr/0012-evidence-based-rules.md). [ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md)
applies when introducing health-facing advice. No benchmark-specific coaching threshold was substantiated.

## Bundled strength table

The optional Progress comparison adapts the 18 age/category/lift rows listed above from van den Hoek et al. (2024),
version of record, Tables 3–4. The bundled values, lift-specific sample counts and both published 95% confidence
intervals are recorded in [`PowerliftingReference.swift`](../../Packages/OverreachCore/Sources/Analytics/PowerliftingReference.swift).
The table is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); Overreach attributes the authors,
links the DOI and labels its P20–P80 display as an adaptation. The ratio is successful single load in kilograms divided
by same-meet body mass in kilograms. User-entered loads and body mass are converted from the selected display unit.

One source value needs special handling: Table 4 prints the male 36–59 bench-press P20 as 1.26 with a 95% interval
of 1.29–1.27. The cell is retained verbatim for auditability and unavailable in the app because its interval is
reversed. It is not reordered or estimated. All other supported rows use the source's two-decimal precision. The
lookup asks for age at the meet and the source category explicitly; it does not read those values or body mass from
the profile and does not save comparison inputs.

## Release and follow-up

Pin each bundled table to a DOI or dataset revision with extraction date, units, cohort, source table, row counts,
intervals, license attribution and transformation notes. Publish corrections or a re-audited snapshot through an
app release. No evidence supports a time-based refresh schedule. Re-audit on material source, protocol, cohort or
license changes. Verify displayed values directly against the version of record before bundling.

[#659](https://github.com/droidsam1/overreach/issues/659) can take the meet-result strength scope after #662 and
the Progress screen structure in [#657](https://github.com/droidsam1/overreach/issues/657). Cover age boundaries,
unit conversion, event and category provenance, interval edges, missing fields and decline/clear behavior.
[#660](https://github.com/droidsam1/overreach/issues/660) depends on #662, #657 and a cleared race source with
the evidence above. Keep the running comparison hidden until then. Open gaps include the powerlifting joint
supplement, representativeness and clustered precision in older lifters, any validated gym-to-meet mapping, a
redistributable race cohort, and the effects of optional bands in this app's audience.
