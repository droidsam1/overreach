# 0066 — Optional follow-through after accepted deloads

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

Accepting a reduced-stress week records intent, not completed training or recovery. Old accepted dates and
imported history should not create retrospective questions. Neither logs nor subjective feedback establish
that the deload caused improvement (#586).

## Decision

Add optional `DeloadRecord.followUp` containing the in-app acceptance day, first answer and answer day.
Only new acceptances populate it; older records decode to nil. Answers are fresher, about the same, still
unusually tired or skipped. The first answer wins, including decline/skip, and only a successful save hides
the question. This is local subjective context, not a success verdict, recovery diagnosis or scheduling input.
Backup format 6 adds a migration step from 5 that leaves old eligibility absent. No historical data is rewritten.

Analytics supplies the eligibility window and raw logged dose; TrainingServices shares the assessment.
Consider only the latest accepted week, after its end and before 14 more days elapse, when a familiar
strength session is due. These are configurable usability heuristics, not recovery deadlines. An ongoing
deload, rest, red readiness, symptom precautions or an active workout suppress the prompt. Today asks at
most one prompt: safety/source and recent-run questions and the daily check-in precede this question.

Working sets exclude warm-ups and duplicate set/session IDs. Watch recordings are matched/deduplicated,
never converted to sets; unmatched recordings have unknown sets. Valid set RPE coverage is explicit;
missing/invalid RPE never becomes zero. Runs remain a separate count, unknown on read failure. Compare
with the equal-length preceding period only if both contain the same exercise/source distribution and
session counts, all exercise IDs are known and neither has unmatched strength recordings. This compares
recorded counts, not load, adherence or physiological effect. The intended standard/stress-aware reduction
is shown separately; no fixed weekly set target was captured at acceptance.

Still-unusually-tired offers a recovery review with the existing disclaimer and symptom guidance. Answers
do not change targets, add a deload, override restrictions or establish a new interval. The athlete can leave
the detail without answering, or explicitly skip permanently. All feedback stays in the profile/backup.

## Consequences

Logs can be incomplete even with apparently comparable records; copy says so. Running and life stress
prevent causal attribution. No efficacy score or pressure to report improvement. Evidence and independent
refutation are recorded under `deload-follow-through`; the display/scheduling choices remain heuristics.
