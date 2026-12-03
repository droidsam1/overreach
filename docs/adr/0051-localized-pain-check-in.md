# 0051 — Localized pain in the daily check-in

- **Status:** Accepted
- **Date:** 2026-12-02

## Context

[ADR-0049](0049-recovery-stress-and-check-in-questions.md) item 4 asked about soreness zone and type only when
soreness was 2 or more. Issue [#415](https://github.com/droidsam1/overreach/issues/415) and a physiotherapy and sports
science review of that proposal found four problems:

- **The trigger misses mild tendon pain.** Early tendon pain is often mild (1 of 3), stiff in the morning, eases when
  warm and returns later. The 0 to 3 scale measures muscle soreness; reusing it for joint pain mixes two ideas.
- **No alarm signs.** Pain at one point on a bone, not bearing weight, locking, numbness or weakness, night pain,
  fever with joint pain and extreme soreness with dark urine cannot wait seven days.
- **Zones too coarse.** "Legs" does not separate the knee, Achilles and foot, where runners get hurt.
- **Pain types a lay user cannot tell apart.** Joint against tendon is a clinical judgement; spread against one spot,
  and dull against sharp, are not.

## Decision

1. **A trigger that is always available.** A toggle "Pain in one specific area?" sits in the check-in at any soreness
   level. Soreness of 2 or more also opens it. The soreness scale stays 0 to 3.
2. **Nine zones and a side.** Neck or upper back, shoulder, elbow/wrist/hand, lower back, hip or groin, thigh, knee,
   shin/calf/Achilles, ankle or foot; left, right or both. A zone is required to save the block. Lower-limb zones are
   the hip or groin down.
3. **Extent and quality instead of joint or tendon.** Spread through the muscle or one specific spot; dull ache,
   sharp, tingling or numb, swollen. A focal spot or anything but a dull ache opens the follow-ups.
4. **Follow-ups use the pain-monitoring model of [ADR-0043](0043-running-dose-single-session-ceiling.md).**
   Severity during activity 0 to 10 (tolerated up to 3, the shared product default), settled overnight, morning
   stiffness over 30 minutes, limits movement, worse than yesterday, and onset (sudden during a session or gradual).
5. **Red flags escalate at once.** Cannot bear weight, pain at one point on the bone, night or rest pain,
   numbness or weakness, locking or giving way, dark urine after extreme soreness, fever with joint pain, numbness
   between the legs or bladder or bowel change. Any of them,
   a sudden onset that limits movement, or tingling in the lower back → see a clinician before training the area. Saddle numbness or bladder change, dark urine, cannot bear weight and
   fever with joint pain say to get medical care today (`needsCareToday`).
6. **Episodes and recurrence are computed, not stored.** Reports of the same zone at most 3 days apart form an episode;
   today is day 1. An episode of 7 days or more, or 3 reports of the zone in 30 days over more than one episode,
   escalates. Diffuse dull soreness that lasts 7 days escalates too, because soreness from hard work resolves in 5 to 7
   days. The 3, 7 and 3-in-30 values are product heuristics.
7. **Four levels of guidance.** See a clinician now; modify and see a clinician; modify the load; expected soreness.
   Advice follows pain monitoring: keep training the area while pain stays at 3/10 or less and settles by morning,
   adjusting range, load or tempo (Silbernagel 2007; Malliaras 2013). Soreness may be trained again, lighter.
   Running pauses for a lower-limb zone on an urgent red flag or worse, limiting, over-tolerance or unsettled pain,
   not for a long episode alone, with low-impact cardio as the pain-free option.
8. **Zero weight in the readiness colour.** Localized pain changes which exercise to do, not whether to train.
   `ReadinessRules` does not read it.
9. **Shared with the AI.** The context pack carries the block in `checkIns`, the app's guidance in `today.painGuidance`
   and each run's pain answers in `runs`; the Markdown report adds it to the check-in line; Ask AI has a "Review my
   pain or soreness" request. Fields are optional, so the pack stays version 1 ([ai-exchange](../ai-exchange.md)).
10. **Wording is plain and never diagnostic.** No "injury", "tendinitis" or "fracture". The card says it is a
    suggestion from published evidence and heuristics, not medical advice ([ADR-0052](0052-evidence-review-instead-of-clinical-sign-off.md)).

## Symptom precedence amendment

[#449](https://github.com/droidsam1/overreach/issues/449) keeps the 0–10 answer as a record and removes its role as a
generic threshold in the localized pain rule. Focal lower-limb pain pauses running. Caution or urgent guidance
replaces normal Today training suggestions without changing the readiness colour. Saddle numbness or bladder or
bowel changes route to emergency care. See the [adversarial evidence review](../evidence.md#localized-pain-guidance--limited).

## Consequences

- `CheckIn.localizedPain` is optional with tolerant decoding: an unknown value written by a newer version reads as
  absent, never failing the check-in (ADR-0018). Old backups decode unchanged.
- The check-in loader reads 30 days of check-ins so the episode can be counted.
- Evidence entry `localized-pain-guidance` (limited, with heuristic thresholds); `check-in-brief-questions` points to it.
- Amends item 4 of ADR-0049, which asked only when soreness was 2 or more.
