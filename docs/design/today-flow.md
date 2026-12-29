# How Today decides

Where the Today recommendation is built, for anyone changing it. The rules are in `docs/evidence.md`; this is the
path from data to the screen.

1. `TodayModel.load` (`Presentation/TodayPresentation/TodayModel.swift`) reads sources once through
   `TrainingServices`, computes readiness, then calls `loadRecentTraining`.
2. `loadRunningPlan` asks `EasyRunAdvisor.advise` (`Analytics`) for a decision about an extra or planned run and wraps
   it in a `RunningOption`. Rules that hold a run back, such as a run already done today or lower-body work
   (`LowerBodyLoad`), live in `advise`, not in the view.
   On a rest day of the projected strength rotation (`RotationProjection.runWindows`), `TodayModel.runOffer` adds one
   secondary line under the hero ("Optional easy run"). Its reason describes projected strength sessions and any
   reported heavy legs. Calendar spacing does not establish recovery. When low energy or unusual fatigue
   occurs without a qualifying active recovery signal, the withheld example is explained in the hero.
   The offer needs `RunningOption.offersEasyRun`, so every
   guardrail of `advise` applies, and it never adds a block (ADR-0041). "Not today" hides it for the day, also after a
   relaunch (the day is kept on the device only, not in backups).
3. `trainingAction` turns the scheduled strength, scheduled runs, `RunningOption` and what is already done today
   into `heroTrainingAction`. Training already done today ends the recommendation unless the plan has another dated
   session. On the day of a projected leg-heavy session, a run within the last 48 hours can produce a rotation
   suggestion (ADR-0044). A swap or postponement uses the secondary action under the hero. Acceptance saves the
   change, and Keep plan is remembered on the device for the day. Why shows the inputs and the heuristic, including
   when the plan stands. A capped session carries its effort limit into the workout and is excluded from progression.
   Completed sessions are derived independently of that action. A run can remain visible in a completed summary
   while its link to one of several dated prescriptions is unresolved; when run review leads, the hero keeps that
   action and Today leaves each plan entry unchanged until the athlete confirms a link. A second unresolved entry
   stays available in the scheduled plan. Safety and active workout actions keep their hero copy and precedence;
   completed work appears as a secondary summary. Explicit unlinking suppresses automatic relinking, but does not
   hide the recorded activity.
4. `nextAction` (`baseAction`) orders the hero by urgency: safety advice, check-in, red light, deload proposal,
   then `heroTrainingAction`. `heroTitle` and `heroReason` are the texts for that action.
   Strength uses two week clocks for different decisions: block rotation, caps and eligibility use the seven-day
   window anchored to the block start; the “Weekly strength goal complete” headline follows the Monday–Sunday
   strength target shown by `WeekProgress` in the week card. Once that target is met, Today defers an undated lift
   even if the block still has one pending. An explicitly dated lift or run can still lead. A fulfilled block week can therefore still show
   strength remaining in the calendar-week card. The headline requires a positive target and a successful session
   read, and retains the existing rest/readiness precedence.
5. `FeatureToday` only renders: `TodayView` lays out the blocks and its `primaryAction` switch maps each `NextAction`
   to a button. `TodayHero` draws the card (ring, badge, `heroTitle`, `heroReason`, `signals`) around that button, or
   `TodayDoneSummary` once `doneToday` is set; `TodayHeroPlaceholder` while loading. `TodayWeekCard` draws `yourWeek`,
   `TodayPromptCard` the `pendingPrompt` (the last one, `profileQuestion`, asks the cycle or dog question once when it
   would change a recommendation, and "Later" brings it back tomorrow), and the link tiles open `TodayWhyView`
   (`why`), Other options, Recovery and History. `SectionAvailability` (PresentationKit) decides which exist:
   Recovery needs a reading and History a logged session or run; with neither there are no links (ADR-0041, rule 6).

## Recorded run consumer matrix

| Consumer | Shared input | What it shows during an unresolved plan match |
| --- | --- | --- |
| Today hero | `TodayModel.doneToday`, `nextAction` | Completed run totals and a review action at the same time |
| Today schedule card | `scheduledRunsToday` | Every unresolved dated run remains available; none is silently completed |
| History | Recorded `RunActivity` | The run remains in recorded history regardless of plan matching |

When adding another run consumer, use the same fixed run and plan snapshot in its presentation test. Assert the
recorded activity separately from plan completion, and cover a matching ambiguity, explicit unlink and failed source
read. Keep the final destination and localized accessibility label in a seeded UI test when a screen action opens it.

A new hero state is a `NextAction` case, its title in `NextAction.title`, its place in `baseAction` or
`trainingAction`, and one case in the view's switch. Tests in `Tests/TodayPresentationTests` build a `TodayModel` with
`TestStore` and a small `MetricsSource`, as `TrainedTodayTests` does.
