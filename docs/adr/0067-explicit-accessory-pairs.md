# 0067 — Explicit accessory pairs

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

Issue #582 adds an optional time-efficiency tool. Serial rest and alternating timestamps cannot represent
paired sets reliably. Zhang 2025 supports shorter sessions but reports higher perceived exertion; chronic
estimates are imprecise (only two hypertrophy studies). Neither equivalence nor a fixed time saving follows.

## Decision

Record this design before implementation. A pair has a stable UUID, ordered exercise IDs A and B, transition
rest A→B, between-round rest B→A, and a separate recovery reference for each exercise. Pair members must be
adjacent, unique and in the recorded order. One exercise belongs to at most one pair. First scope is explicitly
selected, non-competing accessories: known accessory profiles and non-overlapping primary/secondary mappings.
Unknown, inconsistent or broad mappings, power/heavy work, and declared strength priorities are ineligible.
The athlete confirms accessory intent and practical equipment access; no automatic pairing or suggestions.

Working sets alternate A1 B1 A2 B2. With unequal counts the remaining sets run solo. Warm-ups stay serial and
are never rounds. Completed/skipped sets leave the next-set queue; undo returns a set to its original round.
The logger exposes the next exercise and round without forcing completion order. Removing a set changes only
pending work. Reordering members apart, removing/substituting a member or choosing Unpair explicitly breaks
the pair and returns to each exercise's normal rest. A newly declared priority, strength focus or ineligible
mapping also breaks the pair, with a visible explanation. Completed sets and typed values survive these actions.
Skipped sets are not performed and remain separately undoable. Finish saves performed sets only; no fabricated
sets or rounds, and no completion merely because one member finished.

Normal exercise rest (including a routine override) initializes each editable recovery reference. Transition
starts at 30 seconds; between-round rest starts at the longer reference. These defaults are product heuristics,
not evidence thresholds. After a working set, wait at least the relevant transition/round rest AND the next
exercise's remaining recovery since its last completed set. Actual elapsed time, including the other exercise,
counts toward recovery. Solo tails use their own reference. Timer +/- and Skip are explicit athlete overrides,
not edits to the saved pair prescription. No halving rest. The preview and plan estimator simulate this same
schedule with 20–45 seconds per set, show a duration range and a possible saving range including no saving;
equipment delays, warm-ups and setup are excluded and can erase savings. Shorter-session budgets use the same
paired schedule at their shared 30-second allowance, retain pending round order and reject stale pair edits.

Only explicitly entered, local set RPE/RIR feeds existing set autoregulation. Session breathlessness, lactate,
pairing and overall effort do not establish missed muscular RIR, change targets or add recovery days. Explain
this beside pair controls. Advice shows evidence level, heuristic limitations and the shared disclaimer.

Routine pairs and completed-session pair metadata are additive optional/default-empty fields. Backup v7
migrates v4 by retaining absent pairs as empty; v1–v4 remain readable. Old apps reject v5 before losing rest
semantics. Invalid pair payloads fail decoding rather than silently becoming serial. Device draft v2 stores
pairs, per-set completion times/skips and timer explanation; v1 drafts remain readable. Resume uses persisted
state, never timestamp pattern inference. Unsupported future draft versions are refused.

AI Exchange does not expose pairs in this change. Its existing versions retain their serial semantics; imports
with pair/group/superset fields are rejected explicitly, never flattened. Existing imports remain readable.
A future exposure needs a new message version, dedicated wire types, schema, template and compatibility tests.

## Consequences

Pairing remains optional and may save no time at the chosen recovery settings. Equipment unavailability has an
immediate unpair fallback. Evidence and adversarial review are recorded under `paired-set-efficiency` and
`paired-set-policy` in the evidence register. Pure schedule/duration rules live in Analytics; views only render
presentation state. No additional source composition is needed.
