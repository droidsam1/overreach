# 0077 — Optional feedback prompts

- **Status:** Accepted
- **Date:** 2026-12-28

## Context

People reported that the app never asked how they felt or how hard a session was. The check-in card kept Today's
single prompt slot after it was answered, so later prompts never showed. Nothing asked for session effort after a
strength workout, although load and deload rules prefer it. There was no reminder to check in.

## Decision

- The check-in card applies only while an answer is missing (today's energy, a context question or the warm-up leg
  response). A toolbar button keeps the check-in editable.
- The session report, after finishing and when reopened, asks for effort (1–10) and notes. It stores them in the
  existing session fields and writes only what the user chooses. Soreness and pain use the daily check-in, which the
  App composes into the report, so no feature imports another and no new stored type is needed.
- A daily check-in reminder is a repeating local notification, off by default. Permission is asked only when it is
  turned on. The preference stays on the device and is not part of backups.

## Consequences

- Prompts below the check-in can now appear once it is answered.
- A restored iPhone starts with the reminder off.
- Notification taps are routed through one delegate; another notification that needs routing extends it.
