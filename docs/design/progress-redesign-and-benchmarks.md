# Progress redesign and evidence-based benchmarks

Epic: [#656](https://github.com/droidsam1/overreach/issues/656)

## Product goal

Progress should help an athlete answer three questions in order:

1. **What has changed in my training and performance?**
2. **What is the next useful step toward my goal?**
3. **If I choose, how does a comparable result sit within a clearly described reference group?**

Personal history is the default and most prominent comparison. Peer standards are an optional supporting context, never a verdict on worth or potential. The tone rewards competence and continued learning without streaks, leaderboards, guilt or pressure. The app does not diagnose.

## Current product and problem framing

On `origin/main` at `500a99e`, the Trends root is titled “Recovery & Progress” and shows links for Recovery, Recent load and Progress. Progress opens `PerformanceProgressView` with personal strength and running trends and embedded Plan progress. Today and Plan can deep-link into sections. The current UX guide already requires section-based progressive disclosure, readable chart summaries, coverage/source context and direct deep links.

The redesign is not simply a chart refresh. It should make the order of interpretation explicit: personal change first, goal relevance next, optional reference population last. Each chart needs a plain-language interpretation, timeframe, comparable-data coverage and a useful route to the next action. Sparse data should explain how to unlock an insight without implying failure. Recovery and recent load remain distinct concepts and destinations.

### Proposed information hierarchy

1. **Personal progress summary:** one concise sentence about observed change, the window and data sufficiency; no synthetic score.
2. **Goal progress:** strength progression and running goal status shown in separate discipline sections, each with a next action only when a current deterministic rule supports one.
3. **Performance detail:** selected lift or running distance, personal trend and comparable sessions/results.
4. **Optional reference context:** clearly named source population and percentile/band, with methodology, limitations and input controls one level deeper.
5. **How this is calculated:** source, timeframe, coverage, excluded/incomplete records, uncertainty and evidence references.

The exact card order, chart choices and labels should be validated against the existing iPhone UX guide, Dynamic Type, VoiceOver and current component system in issue #657.

## Evidence review: peer benchmarks

### Strength

Van den Hoek et al. (2024) report normative squat, bench press and deadlift data from **809,986 competition entries** in global drug-tested, unequipped powerlifting federations. The paper stratifies results by sex, age classification and competitive weight class and reports distributions/percentiles. Its discussion explicitly cautions that competitors are strength-trained and the figures are unlikely to directly represent community-dwelling people, untrained populations or athletes in other sports. The cohort can support a narrowly labelled comparison for powerlifting-style results; it cannot establish a general “gym-goer average.”

“Drug-tested” describes federation/event testing rules, not independently verified lifetime abstinence for each competitor. It must not be presented as a census of natural athletes or a guarantee about an individual. Ordinary gym logging also differs from a judged competition attempt: lift variant, range/depth, pause, equipment, attempt selection and estimated versus tested 1RM can all break comparability. Age and body-mass strata should be used only where the source publishes adequate observations. If source cells or licensing do not support the user's case, suppress the comparison rather than extrapolate.

Source: [van den Hoek et al., Journal of Science and Medicine in Sport (2024), DOI 10.1016/j.jsams.2024.07.005](https://doi.org/10.1016/j.jsams.2024.07.005). Abstract and publisher-indexed methods/results/discussion metadata reviewed 2026-12-12; implementation research must verify the full paper, source data, cell counts and redistribution license.

### Running

Thuany et al. (2021) produced age- and sex-specific running-pace percentiles from **1,152 Brazilian non-professional runners**. The cohort used an online questionnaire and self-reported preferred running pace/distance. It is useful evidence that a specific recreational cohort can be described with age-specific percentile curves; it is not a worldwide standard, an all-runners average, or necessarily equivalent to a verified race result over a standardized course. Self-report, regional representation, distance/protocol differences and race-finisher selection limit generalization. A 2026 audit of redistributable race-result candidates found two CC BY 4.0 marathon datasets, but neither establishes recreational representativeness or comparable multi-distance race timing. #660 remains deferred; see the [road race benchmark dataset audit](running-benchmark-dataset-audit.md).

A future in-app comparison should use a verified or explicitly linked result at a supported race distance and only source strata that can be audited. It must display cohort geography and measurement basis. If the study's measure cannot be mapped to a user's result, do not show a percentile. Do not derive a peer percentile from easy-run pace, watch VO₂max or an unrelated predicted race time.

Source: [Thuany et al., Healthcare (2021), DOI 10.3390/healthcare9070829](https://doi.org/10.3390/healthcare9070829). Abstract and methods/limitations summaries reviewed 2026-12-12; the implementation research must inspect the full tables, sample sizes in strata and reuse terms.

### Meaning of “natural” and benchmark eligibility

No reviewed source provides a universal verified-natural label across gym and running populations. Testing protocols vary, and tested competition status cannot prove lifetime natural status. Therefore:

- Say **“results from drug-tested, unequipped powerlifting competitions”** when that is the data source.
- Never claim “natural athlete average,” infer drug use, or promise that the cohort excludes every athlete who has used prohibited substances.
- Do not create a “gym average” from competition data or app users. Self-selected app-user data would also require a privacy and representativeness basis that this single-user, offline app does not have.
- Keep lifting and running norms separate; no combined hybrid rank or score.
- Treat norms as descriptive context. A percentile does not prescribe load, volume, pace, bodyweight change or training frequency.

## Evidence review: turning progress into guidance

Overreach already has an exercise progression engine, next-session targets and stall/deload findings. Reuse those deterministic results instead of interpreting charts independently. Descriptive progress (e.g. estimated 1RM) should retain its estimation caveats and should not be confused with a tested maximum. A plateau should not be inferred from a missing or non-comparable record. Recommendations must include reasons and an evidence level, use the evidence register, and remain optional. See the [progression engine design](progression-engine.md) and `progression-load-or-reps` in `docs/evidence.md`.

For race-time goals, a separate open issue (#508) covers current running fitness estimation, intensity prescription, plan evaluation and goal realism. Progress should surface those results when available rather than inventing pace zones or duplicating a second training algorithm. Completion goals should reuse the existing run/walk progression. Sparse data should lead to an explanatory “not enough comparable results yet” state and an optional data-collection action.

The 2026 ACSM position stand synthesizes 137 systematic reviews and more than 30,000 participants to support progressive resistance training for healthy adults; it reports different findings by outcome and prescription variable. It supports the general principle that planned progressive resistance training can improve strength and function, but it does not supply a universal rate for increasing a particular user's load. The app should therefore present the existing individualized next-session target and its rationale rather than prescribe a fixed weekly increase from a peer percentile.

Source: [Currier et al., ACSM Position Stand, Medicine & Science in Sports & Exercise (2026), PMID 41843416](https://pubmed.ncbi.nlm.nih.gov/41843416/). Search current through October 2024; healthy adults aged 18+ in included training studies. This is prescription evidence, not a population benchmark and not a substitute for clinical context.

## Evidence review: motivation and comparison risks

Evidence does not support a blanket claim that comparisons always motivate or always harm. A 2023 series of daily-assessment studies found comparison preferences and responses vary, with day-level changes associated with motivation and activity; it argues for understanding an individual's preferred comparison target. A 2025 systematic review of 38 studies found diet/fitness app use associated with disordered-eating symptoms, body-image concerns and compulsive exercise, and qualitative work reported guilt or pressure; the authors explicitly could not infer causation. A 2024 systematic review/meta-analysis of 36 trials found app gamification produced a trivial average increase in steps, while interventions and outcomes varied and most targeted physical activity or weight loss. These results argue for optional, contextual, non-ranking comparisons and user control, not a conclusion that any comparison feature is inherently unsafe or effective.

Sources: [Arigo et al., JMIR Human Factors (2023), DOI 10.2196/41239](https://doi.org/10.2196/41239) · [Anderberg et al., Body Image (2025), DOI 10.1016/j.bodyim.2024.101836](https://doi.org/10.1016/j.bodyim.2024.101836) · [Nishi et al., systematic review and meta-analysis (2024), PMC11701442](https://pmc.ncbi.nlm.nih.gov/articles/PMC11701442/). Reviewed 2026-12-12. Populations and app interventions are heterogeneous; these sources do not establish the effect of Overreach's proposed comparison card.

## UX and implementation principles

- Keep personal progress visually primary and external comparisons explicitly optional.
- Use one sentence for chart accessibility and provide the actual values, units and period.
- Explain coverage, provenance, uncertainty and excluded records near the insight.
- Distinguish a missing metric from a flat trend and a declined optional comparison from missing profile data.
- Never infer sex, age, bodyweight, drug status, training intent or missing sessions.
- Ask for age/weight/category only in context and allow skip. Use them only for a source-backed comparison; do not make them prerequisites for seeing personal progress.
- Keep app data local. Static reference data may ship only after licensing is confirmed.
- Keep source populations and sport disciplines separate. Do not present percentiles as prescriptions.
- Advice is not medical diagnosis; existing illness, pain and recovery boundaries still apply.

These product choices also follow Overreach's existing progressive-disclosure and anti-compulsion principles in [the iPhone UX guide](iphone-ux.md): comparisons are available on request, personal improvement remains the default, and neither a percentile nor a missed target becomes a score, streak or guilt prompt.

## Delivery issues

- [#657 — Redesign Progress information architecture and screen hierarchy](https://github.com/droidsam1/overreach/issues/657)
- [#658 — Turn personal strength trends into next-session guidance](https://github.com/droidsam1/overreach/issues/658)
- [#662 — Research and specify safe, valid peer comparisons for strength and running](https://github.com/droidsam1/overreach/issues/662)
- [#659 — Add optional drug-tested powerlifting reference bands](https://github.com/droidsam1/overreach/issues/659), after #662
- [#660 — Add optional age-aware recreational running reference bands](https://github.com/droidsam1/overreach/issues/660), after #662
- [#661 — Connect running goal progress to a practical training pathway](https://github.com/droidsam1/overreach/issues/661), coordinated with [#508](https://github.com/droidsam1/overreach/issues/508)

Parent issue: [#656](https://github.com/droidsam1/overreach/issues/656).

## Open evidence questions before implementation

1. Verify complete source tables and whether published strata have enough observations for dependable display.
2. Confirm licensing for embedding derived values or distributing source-derived static tables.
3. Decide if gym-log estimated 1RM can be compared at all, or if the first version must require an explicit competition result/protocol confirmation.
4. **Resolved for #706 (2026-12-14):** defer the requested recreational, multi-distance running benchmark UI. The [road race dataset audit](running-benchmark-dataset-audit.md) records two licensed marathon-only candidates and why neither qualifies for #660. A separately labeled marathon-finisher study remains possible after provenance, timing, course, repeated-finisher and clustered-uncertainty checks.
5. Decide the least intrusive profile inputs and supported category language without inferring identity.
6. Document benchmark refresh cadence and source-version attribution.

No exact standards, minimum sample thresholds or progression rates are asserted here. The research issue must settle them from source data before implementation.
