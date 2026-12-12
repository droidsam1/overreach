# 0069 — Confirmed marathon return review

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

A long recorded run, a trail marathon, and an unconfirmed calendar event must not trigger the same return advice as a
completed road marathon. The app has no separate race-event service, so the existing running calendar and its linked
recording are the local source of truth. Any schedule edit must remain optional, replay-safe and undoable.

## Decision

Only a planned race linked by the athlete to a recording, explicitly marked as a completed road marathon, and in the
40–44.5 km distance band qualifies. The marker is optional in stored plans so older backups decode with no inferred
confirmation. Review context uses the actual elapsed finish time when recorded and labels its calendar-day estimate
when it is absent.

The seven-day period is a review window, not a recovery deadline. Early options are rest or comfortable walking.
An easy return is offered only after a same-day report of normal leg movement and zero or decreasing soreness; its
example duration uses recent linked easy runs when available. The athlete may accept an easier version or postpone a
hard run, or keep the current schedule. Races and explicit rest days stay protected. Accepted edits are stored with a
separate undo record; accepted or declined reviews do not repeat for that finish unless the athlete undoes the change.

## Consequences

The explicit toggle makes trail/road classification an athlete-confirmed value, not an inference from distance or
wearable labels. The distance band is still a heuristic boundary. The app offers no hard-training clearance and does
not promise injury prevention. Optional fields in the plan and profile retain ADR-0018 backup compatibility.
