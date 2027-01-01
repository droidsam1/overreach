# 0083 — Store bounded volume trials as guarded week variants

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

An athlete needs to try one set change without editing the reusable routine or the rest of the block.
The existing week variants describe temporary exercise targets, but do not record ownership for undo or
protect a target when the underlying prescription changes.

## Decision

Store the confirmed variants in the selected future block weeks and retain the exact installed variants
in an optional profile trial record. Each set override records its expected base set count. If the base
changes, the override is ignored. The workout's existing recovery and maintenance caps still apply.

Offer an explicit user-selected increase or decrease of one working set for one routine occurrence per
week, for up to four full future weeks. Abstain when a week already has adjustments, mapping is incomplete,
or maintenance overlaps. Preview through the workout target resolver and recheck before saving. Undo removes
only unchanged owned variants in current or future weeks, preserving other edits and completed workouts.
The week variants expire naturally at the end of the selected window.

Backup version 15 adds the optional record and guarded override. Older backups migrate with no trial.
Local trials are omitted from AI plan context to preserve the published schema and the guard. This feature makes no claim that a chosen dose is optimal.
