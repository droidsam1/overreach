# 0052 — Evidence review instead of clinical sign-off

- **Status:** Accepted
- **Date:** 2026-12-02

## Context

Several decisions waited for a clinical review of symptom, pain and stress wording before release
([ADR-0048](0048-training-load-immunity-and-soreness.md), [ADR-0049](0049-recovery-stress-and-check-in-questions.md),
the `readiness-reported-symptoms` evidence entry and the hybrid planning backlog). Overreach is a personal-use app and
its owner has no clinician to ask. A gate that can never be passed blocks the roadmap and leaves the wording
unreviewed in practice.

## Decision

Health-facing rules and wording ship without a human clinical sign-off. Two safeguards replace it:

1. **A disclaimer on advice cards.** Cards that advise on pain, symptoms, illness or recovery show: "Suggestion based
   on published evidence and coaching heuristics. Not a diagnosis or medical advice." The string lives in
   `HealthAdviceText.disclaimer` (PresentationKit) and is localized in en, es and gl.
2. **An adversarial evidence review before merging.** A reviewer tries to refute each rule and wording against robust
   sources: meta-analyses, systematic reviews, RCTs, position stands, consensus statements and expert committees (IOC,
   ACSM, ECSS, IFOMPT, BJSM consensus) and recognised practitioner guidance. The outcome (sources checked, what
   changed, residual uncertainty) goes in the PR and in the "Reviewed" line of the evidence entry. A threshold with no
   evidence behind it is labelled a heuristic.

Red flags still escalate to "see a clinician". The app does not diagnose.

## Consequences

- Supersedes the clinical-review gates in ADR-0048 (item 6), ADR-0049 (items 4 and 5), the `readiness-reported-symptoms`
  entry, the hybrid planning backlog and [priorities](../priorities.md). Those records keep their text; each now points here.
- The review skill checks the evidence review for any diff that adds or changes a recommendation rule or health wording.
- Risk: no human catches an error the sources do not. Keep wording conservative, escalate on red flags, show the disclaimer.
