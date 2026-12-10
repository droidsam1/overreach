# 0050 — Strength targets that fit the available equipment

- **Status:** Proposed
- **Date:** 2026-12-02
- **Implementation:** [#418](https://github.com/droidsam1/overreach/issues/418)

## Context

A seated cable row target called for 47.5 kg × 8/8/8. The machine offered 45 and 50 kg. The athlete did
45 kg × 9/9/9, saw a missed target, and received 45 kg × 10/10/10 at RPE 8 for next time. The preceding
50 kg × 6 is an unverified recollection. Cable exercises default to a 2.5 kg increment, and Exercise Settings
already allows an override. The workout's target check requires both the prescribed load and reps for each set.

## Evidence

- Adding reps at a fixed load or adding load at fixed reps produced broadly similar adaptations over eight
  weeks in trained lifters. A ten-week trial in untrained adults also found similar quadriceps hypertrophy,
  with a larger leg-extension 1RM gain from adding load. This supports offering rep progression for
  hypertrophy when load is constrained. [Plotkin et al. 2022](https://doi.org/10.7717/peerj.14142) ·
  [Chaves et al. 2024](https://pubmed.ncbi.nlm.nih.gov/38286426/)
- The ACSM position stand supports progressive resistance training and identifies heavier training as favorable
  for maximal strength. It gives no universal session-to-session increment or plateau cutoff. Use the goal and
  the active prescription when deciding if more reps are an appropriate substitute. [ACSM 2026](https://pubmed.ncbi.nlm.nih.gov/41843416/)
- Lifters underestimated reps in reserve by about one rep on average, with substantial variation. Use the app's
  RPE-adjusted estimated 1RM as a rough comparison, and look for changes that repeat under comparable conditions.
  [Halperin et al. 2022](https://pubmed.ncbi.nlm.nih.gov/34542869/) · [Evidence register](../evidence.md#rir-estimation)

## Decision

1. **Offer two actions at the target.** From **Load unavailable**, the athlete can select a load for this
   workout or open **Edit load increment** for this exercise. Reuse the exercise settings flow and put the
   increment in focus. After a successful save, reload the stored setting and recalculate the affected
   recommendation on return in the same workout. Resolve the scheme through the existing precedence rules so a
   routine prescription still applies. Cancel or save failure keeps the current recommendation. Refresh only
   the affected exercise and guard the refresh against concurrent draft edits. Preserve completed sets and
   user-edited inputs. When work has begun, offer the new recommendation for the remaining sets.
2. **Generate an alternative within the prescription.** Use a load the athlete confirms is selectable, including
   for irregular stacks. Calculate candidate whole reps for each pending set using the existing
   [RPE-adjusted load model](../evidence.md#rir-based-rpe), keeping target RPE and the number of sets. Within an
   allowed rep range, choose the count with the closest estimated demand, preferring the lower count on a tie.
   Show when the closest result is at the range boundary and may be easier or harder than intended. For a fixed
   strength prescription or a load with no reasonable equivalent, offer a clearly marked adjustment for the
   workout. Keep routine edits explicit. Audit load changes against comparable working sets and use actual
   selectable weights when confirmed. An increment alone describes a step and can miss the starting offset or
   irregular spacing of the selector.
3. **Evaluate against the target used.** Save the effective target and availability decision with the draft and
   completed session. Score sets already completed against their prior effective targets and score later sets
   against the accepted targets. In history, prefer the recorded targets and keep legacy sessions readable.
   Show target attainment separately from performance. Compare reps at the same load and similar effort and
   give estimated strength trends only the weight that the underlying data supports.

### Progression and stall heuristics

- For hypertrophy, build reps at an available load within the range. Move to the next selectable load and the
  lower end of the range when working sets consistently reach the upper end at the intended effort. When the
  next step is too large, repeat, build reps within the prescription, or offer a range adjustment. Suggest
  microloading when the equipment supports it. An automatic recommendation to increase a positive working
  load requires logged effort for every set at that load (#432). The app can still offer reps at the same
  load. A missing effort value carries no evidence of capacity for a heavier set. Keep goal-specific progression and reset behavior explicit.
- Start from the existing stall heuristic. The best estimated 1RM from the latest three eligible exposures
  must fail to improve by more than 1% over the best of up to six earlier exposures, with at least two
  missed targets. These thresholds are product heuristics. Count misses against feasible effective targets.
  Explicitly unavailable targets contribute no miss. Use completed, comparable working sets for performance
  trends even when the prescribed load was unavailable. Where equipment changed or comparison data are
  insufficient, report the uncertainty and leave the stall label unset. A stall alone does not establish
  fatigue. [Evidence register](../evidence.md#stall-heuristics) · [ADR-0036](0036-deload-needs-fatigue.md)

### Example at RPE 8

| Set | Estimated 1RM |
| --- | ---: |
| 50 kg × 6 | 63.3 kg |
| 47.5 kg × 8 | 63.3 kg |
| 45 kg × 9 | 61.5 kg |
| 45 kg × 10 | 63.0 kg |
| 45 kg × 11 | 64.5 kg |

At equal RPE, 45 kg × 10 is the closest option to 47.5 kg × 8 within an 8–12 rep range. Treat it as an
approximate equivalent. Moving from 45 kg × 9/9/9 to 45 kg × 10/10/10 at similar effort is an observable
rep progression on the same equipment. The table illustrates the model and does not reconstruct the athlete's
performance without the original sets and effort.

## Consequences

The workout can stay open while the athlete corrects an exercise increment. A session-only alternative also
works at a different gym. Implementation must preserve targets through draft resume and history, handle older
data, and keep the recommendation and report consistent across both paths.

## Workout UX follow-ups

From **Load unavailable**, ask what the athlete can do now. Show the current exercise, available weight,
and **Apply to this workout** together. Keep **Change exercise** visible while the weight field is empty.
Put the persistent **Edit load increment** setting after the session actions.

- **Adjust the weight.** Default to **Same equipment**. Offer **Different setup for the same exercise**
  for a machine or setup whose results are hard to compare. When selected, explain immediately that the
  sets count toward today's workout and are excluded from future load progression comparisons. Show the
  pending-set preview once the weight is valid, including the existing demand caveat where applicable.
  Applying the adjustment uses the current workout's target and comparison rules. [#557](https://github.com/droidsam1/overreach/issues/557)
- **Change the exercise.** Open the exercise picker with similar movements first and the full catalogue
  searchable. Return to the load sheet with its input intact on cancel. Replace an untouched exercise in
  place. After any logged sets, keep the original entry and its logged sets, retire its pending work,
  and insert the substitute next. Start the substitute with the remaining working-set count and its own
  loading guidance. Record each set under the exercise performed. [#556](https://github.com/droidsam1/overreach/issues/556)

Example: if the prescribed dumbbells are unavailable, enter a selectable weight. If the same movement
uses a setup that changes how the weight feels, select the different setup. If the bench is occupied
and a cable row is the practical alternative, choose **Change exercise** and select the cable row.

Verify both paths on the active workout, through draft resume, and in the completed session. Check
localized decimal input and weight units, all three app languages, large text and VoiceOver. Use the
[iPhone UX guide](../design/iphone-ux.md#repeatable-beforeafter-check) for the device pass.
