# 0081 — Record a set's different execution standard

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

An athlete may change range of motion or technique between sets while recording the same exercise,
weight and repetitions. Those numbers alone do not describe the execution standard.

## Decision

Store an optional athlete-reported `differentExecutionStandard` on each `WorkoutSet`. True records a
reported change, false records an explicit unchanged answer, and nil means unspecified. The value
contains no health details and makes no automatic judgment about comparability. Drafts preserve it
through recovery and completed sessions preserve it through edits and backups.

Older sets decode with nil. This additive optional field requires no backup migration. Weight and
repetitions retain their original values. Existing analytics and AI exports remain unchanged until
a separate task defines their use of the report.
