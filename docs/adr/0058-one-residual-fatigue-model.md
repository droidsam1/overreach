# 0058 — One residual-fatigue model for strength and running

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

How strength and running sessions affect each other was decided by separate rules written at different times:
`LowerBodyLoad` (heavy legs hold back an unplanned run), `RotationProjection` (rest days scored for a run, with its own
copy of the heavy-legs thresholds plus a low-rep rule `LowerBodyLoad` lacked), the rotation ladder after a run
(ADR-0044, its own 48 h gap), `RunSessionPlacement` (a plan's run session avoids the day after leg strength) and
nothing at all in the AI plan evaluator. `docs/product.md` also promised per-muscle fatigue with recovery decay
(48–72 h legs/back, 24–48 h shoulders/arms) and a "what if I run X km today?" simulation (#507).

What the evidence says (searched 2026-12-09, details in `concurrent-residual-fatigue`):

- **Chronic interference is small and specific.** Concurrent training does not blunt hypertrophy or maximal strength
  on average; explosive strength is the outcome most affected, mostly when both are in one session (Schumann et al.
  2022). Lower-limb maximal strength is slightly lower with most endurance modes, and interval running did not hurt
  more than other modes (Chen et al. 2024, network meta-analysis, confidence intervals cross zero).
- **Acute residual fatigue is real, outcome-specific and individual.** One lower-body strength session lowers peak
  torque and raises soreness and CK in runners for 24–48 h, with little effect on submaximal running (de Carvalho e
  Silva et al. 2022, meta-analysis); running economy was impaired up to 48 h in some trials and not at 24 h in highly
  trained runners. Recovery lengthens with volume, proximity to failure, lower-body, multi-joint and eccentric work,
  and varies widely between people (Sousa et al. 2024, narrative review of 24 studies). Repeated bouts shrink the
  effect on submaximal running, but maximal running stays reduced (Doma et al. 2017). After a marathon, strength and
  jump recover in 48–72 h; downhill and unaccustomed running damage muscle more.
- **No study validates numeric per-muscle recovery curves.** The 48–72 h and 24–48 h windows come from small
  single studies with different protocols; no trial derives a decay constant a wearable-free logger could apply.

## Decision

1. **One pure API.** `Analytics/ConcurrentFatigue` answers "how compatible is session X on day D, given the recorded
   and planned sessions around it?" with a verdict (`compatible`, `caution`, `conflict`), reasons and the evidence
   reference. Systems: the legs (lower-body strength, hard runs) and running; upper-body strength never limits a run.
2. **Rule-based windows, not decay curves.** Heavy legs then a hard run the next day is a conflict; an easy run is a
   caution. Moderate legs then a hard run, or a hard run then heavy legs, is a caution. Two heavy-leg sessions less
   than 2 days apart conflict. Same-day pairs are a caution, with the order and the gap as reasons and a gap under
   3 h called out. All are labelled heuristics in `ConcurrentFatigue.Settings`.
3. **One definition of heavy legs.** 8 or more lower-body working sets, a set at RPE ≥ 9, or 3 or more loaded sets of
   ≤ 5 reps (heavy relative loads on multi-joint leg work recover more slowly). This changes Today: such a session now
   counts as heavy for the unplanned-run and soreness notes, as it already did for the rotation projection.
4. **Habituation comes from the run.** A recorded run is hard when `RunCarryover` finds a notable carry-over, so an
   unaccustomed run is hard for a novice and the same run is easy for someone who runs regularly (repeated-bout
   effect). No separate training-status switch.
5. **Callers.** `LowerBodyLoad` (Today), `RotationProjection` run windows (Today and Plan), the rotation ladder's gaps,
   `RunSessionPlacement` (plan import) and the AI plan evaluator (#472, new non-blocking warning
   `hardRunAfterLegStrength`) all use it. Dated leg strength in a plan counts as moderate because its load is not
   known yet.
6. **Product definition.** Per-muscle fatigue with recovery decay is removed from `docs/product.md`. The "what if"
   preview is not built: the rules are conservative coaching defaults, not a model accurate enough to simulate with.

## Consequences

- Thresholds live in one place; changing the gap or the heavy rule changes Today, Plan and the evaluator together.
- Plans with a hard run the day after a leg day now get a warning in the import preview and the evaluation; the import
  is not blocked and the athlete's own plan stands.
- Revisit when trials test easy runs after leg work or individual recovery can be learned from the athlete's own data
  (#509).
