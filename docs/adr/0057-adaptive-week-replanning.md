# 0057 — Re-plan the rest of the week after missed sessions or low readiness

- **Status:** Accepted. Implemented in #516 and wired into Today and Plan in #521 (#517). Placement with the
  residual-fatigue model of ADR-0060: [#547](https://github.com/droidsam1/overreach/issues/547).
- **Date:** 2026-12-08

## Context

Overreach adjusts one day at a time: an easy-run or easy-strength example (`EasyRunAdvisor`,
`EasyStrengthAdjustment`), keep/swap/postpone of the next leg session after a run (ADR-0044) and run move offers in
Plan. Nothing looks at the rest of the week. A missed interval session is simply gone or collides with the next hard
day, and three amber days do not change Thursday's tempo run (#506).

What the evidence says (searched 2026-12-08, details in `week-replan` and `missed-session-handling`):

- **Missing a few sessions costs little; long gaps cost more.** In 300,000 recreational marathoners, breaks of 7 days
  or more went with 5–8 % slower finishes than the same runners' undisrupted marathons; most runners had shorter
  breaks (Feely et al. 2023, observational). Fitness is kept for weeks on reduced frequency and volume when intensity
  is kept (Spiering et al. 2021, narrative review: endurance with 2 sessions a week and 33–66 % less volume, strength
  with 1 session a week). No trial compares making up missed sessions with skipping them; coaching practice is to let
  easy sessions go and not to cram.
- **Readiness-guided training adjusts intensity, and the gain is small.** HRV-guided endurance training lowers
  intensity on low days and resumes hard sessions when values recover. Against predefined plans it has a medium effect
  on submaximal markers, a small non-significant effect on performance and fewer non-responders (Düking et al. 2021;
  Manresa-Rocamora et al. 2021). Trials adjust the coming days, not whole weeks.
- **After a respiratory illness the return is gradual and symptom-led** (IOC consensus, `illness-return`).
- **Spacing** between hard runs and heavy leg work and around races already has labelled heuristics in the app
  (`hybrid-priority-spacing`, `concurrent-lower-body-run`, `hybrid-race-taper`). #492, #493 and #507 refine them; this
  decision reuses them rather than adding new spacing rules.

## Decision

1. **Session priority.** Races are key. Quality runs (intervals, tempo, threshold, long) are key unless strength comes
   first, when they support. Dated strength is key unless running comes first. Easy runs support. Optional runs and
   rest entries are optional: never missed, never moved.
2. **Triggers.** A non-optional planned session in the last 6 days with no completion, no recording that day (runs)
   and no completed session of its routine on or after that day (strength); 3 or more consecutive amber or red days up
   to today (unknown days break the streak); a sick check-in in the last 7 days that has ended. While the athlete is
   sick today there is no proposal: the illness pathway decides.
3. **Proposal semantics.** Pure and deterministic (`WeekReplanner.propose`). It only moves, eases or postpones planned
   entries; it never adds sessions or volume.
   - A missed key run moves to the first day, from today, that `EasyRunAdvisor.canReschedule` accepts (two to seven
     days after its date, a free day around other quality runs, races and, unless running comes first, dated strength),
     that is not unavailable and that leaves a race ahead clear (no long run in its last 7 days, no quality run in its
     last 2). A supporting run on that day is postponed, so the day keeps one session.
   - A missed key strength session moves to the first day within 6 days of its date with no other dated strength or
     strength rest on or next to it and no quality run or race that day or the next.
   - Supporting sessions are let go. So is everything missed during an illness, a long run in a race week, and key
     sessions when the athlete reports unusual stress. Each one is listed with its reason.
   - After a low-readiness streak, a key quality run in the next 2 days moves to a fresher day when one fits, otherwise
     it becomes an easy run of at most 30 minutes. After an illness, quality runs in the 2 days after the last sick day
     become easy; nothing is made up.
4. **Conflicts.** Each entry changes at most once per proposal. Completed entries and entries before today (other than
   the missed ones being moved) are never touched. Races never move.
5. **Apply, decline, undo.** The proposal carries the whole schedule after the change. Applying replaces the goal's
   schedules with it; identities, first dates (`originalDay`) and recording links stay (ADR-0040), and no stored type
   changes (ADR-0018). Applying twice gives the same plan, and re-planning after applying proposes nothing. The
   proposal's `key` is stable for the same situation, so a declined proposal can be remembered without storing the
   proposal. Declining keeps the plan.
6. **Where it shows** (wiring, #517). `TrainingServices` gathers the inputs and answers for Today and Plan. Today
   offers it through ADR-0041's single pending prompt; Plan shows the diff (before → after) with each reason and the
   evidence level. Copy carries `HealthAdviceText.disclaimer` when the trigger is illness or readiness.

## Consequences

- Because the spacing comes from `canReschedule`, a week with strength every other day often has no free day for a
  missed quality run: the proposal says so instead of cramming. #492, #493 and #507 may widen or narrow those days;
  the planner follows.
- All thresholds are configurable heuristics (`WeekReplanner.Settings`). A notable unplanned run (`RunCarryover`) and
  travel as triggers stay out of week re-planning. The carryover evidence supports adjusting the next lift
  (`run-before-strength-carryover`). Travel context alone supplies no dates the athlete cannot train.
  When the athlete specifies those dates, the service can pass them as `unavailableDays`.
