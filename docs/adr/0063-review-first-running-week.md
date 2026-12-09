# 0063 — Review the first planned running week against recorded time

- Status: accepted
- Date: 2026-12-09
- Amends: [ADR-0061](0061-race-based-running-intensities.md)

## Context

Plan and AI plan evaluation already flag big jumps between consecutive planned weeks. The first seven days
can also be a jump for someone replacing or extending their schedule.

## Decision

- Compare the seven days starting today with the preceding seven calendar days of recorded running.
  Use deduplicated durations and require a positive baseline with known durations.
- Plan uses a successful run-history read. Offline evaluation requires a snapshot with running records covering
  the preceding week. With insufficient history, review progression between consecutive planned weeks only.
- Use the existing configurable weekly time increase heuristic and evidence label. Weeks containing a race
  keep the existing exemption.

## Consequences

The shared assessment can flag the first week using the same advisory text and diagnostic. The comparison
describes scheduled and recorded running time and does not estimate injury risk.
