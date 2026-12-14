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

The [athlete benchmark specification](athlete-benchmark-specification.md) clears a limited set of reference ranges
for documented meet lifts and defers running comparisons pending an auditable race-finisher source.

The 2026-12-14 [road race dataset audit](running-benchmark-dataset-audit.md), completed for #706, found no source that clears the population, timing, provenance and reuse requirements. It approves no race or age/sex cells; #660 remains deferred until a source and supported cells are cleared.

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
- [#660 — Add optional age-aware recreational running reference bands](https://github.com/droidsam1/overreach/issues/660), deferred after #706 found no qualifying source; reopen after an eligible source and cells are cleared
- [#661 — Connect running goal progress to a practical training pathway](https://github.com/droidsam1/overreach/issues/661), coordinated with [#508](https://github.com/droidsam1/overreach/issues/508)

Parent issue: [#656](https://github.com/droidsam1/overreach/issues/656).

