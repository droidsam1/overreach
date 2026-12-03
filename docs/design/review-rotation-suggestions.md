# Review rotation suggestions after running

## Complete the rule review

1. Replay the [paired cases](run-to-strength-replay.md#paired-synthetic-replay) before using a change in Today.
   Run the named Swift suites. For new rules, change one observation per pair and check both the recommendation
   and the calendar. A move requires acceptance. Check whether no suggestion, a useful explanation or an
   unnecessary suggestion or question is the expected result.
2. Record the scenario and coverage, expected and actual output, decision reason, evidence key or heuristic,
   disagreement and required revision. Treat a fixture's usefulness judgment as an expectation to validate.
   Resolve discrepancies affecting precedence, timing or plan state and rerun the affected cases.
3. For each new or changed health-facing rule and string, apply
   [ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md). Try to refute the action and wording
   with evidence and case pairs. Check that warning signs take precedence over favourable metrics and routine
   advice, prompt appropriate assessment and show the localized health advice notice. Record sources, changes and
   remaining uncertainty in the PR and evidence entry.
4. Record the passing replay and rule decisions in [#319](https://github.com/droidsam1/overreach/issues/319).
   Track candidates and unresolved questions as such. Opt-in feedback and outside expert input can refine later
   changes when available.

## Optional self-review after training

1. In Today, open the explanation and turn on **Review rotation suggestions**. Collection starts after opt-in.
   The device holds the latest 30 entries, one per date and suggestion type, for visible swap, postponement and
   lighter-effort suggestions and the warm-up question.
2. Return after the next strength session or intended training window. Mark how the session went and whether
   the suggestion or question helped. Use **Did not train** only when known. Leave missing choices, outcomes
   and ratings blank.
3. Count shown, accepted and declined (**Kept plan**) suggestions separately. For warm-up questions, count
   answered, explicitly skipped and unanswered separately when distinguishable. Where the app groups **Not warmed up**
   with **Skipped**, use that recorded count without inferring a movement response. Count **Unnecessary** as a
   separate usefulness rating. Keep unrated entries separate from both useful and unnecessary entries.
4. Compare ratings with the session's intended priority, actual exercise demands and recent running. Review
   accepted changes that needed a second adjustment, declines before unexpectedly difficult sessions and
   questions that changed neither action nor explanation. Keep athlete-reported usefulness separate from
   training outcomes, safety and effectiveness.

Entries stay on-device and outside backups and reports. Turning off review clears the entries. Share only
anonymized case summaries the athlete chooses. Keep raw histories, identifying dates, GPS and unrelated
health data on-device.

## Strength candidates

Compare these cases after the same recorded run and with the same leg routine. Choose a priority exercise from
the athlete's plan or explicit preference. Record unknown priority when neither is available. If discomfort is
localized or increasing, movement is limited, or illness or warning symptoms are present, use the symptom
review in step 3.

| Synthetic case | Current behavior or gap | Candidate to compare and observation driving it |
| --- | --- | --- |
| Heavy legs with usual warm-up movement and effort | Heavy legs can trigger an effort cap after a light run on green. | Keep the session. Heavy legs with unchanged function and effort give little reason to change it. |
| Same movement, unusually high effort at a familiar warm-up load | The current heavy response does not encode effort separately. | Keep the priority exercise and compare reduced effort with keeping the planned effort. The effort at the familiar load drives this comparison. |
| Same high effort across two leg sessions, each planned for 3 priority and 2 accessory sets | Current cap keeps the planned set count. | Compare keeping effort lower with trimming accessories. If 3 priority and 1 accessory set are completed each time, record 6 of 6 priority sets and 2 of 4 accessory sets. Look for repeated losses in the same muscle group. |
| Same high effort on the only leg day, with 3 priority and 2 accessory sets planned | The current advice does not compare the week's planned and completed sets. | Compare reduced effort at the planned volume with recording 3 of 3 priority and 1 of 2 accessory sets. Consider how dropping the sole session instead would affect the priority lift. |
| The suggested next day has an intervals session or another protected entry | The calendar excludes the conflicting postponement. | Compare keeping the priority exercise at a manageable effort with postponing to a different slot the athlete actually confirms. |
| The calendar is empty or the rotation has no dates | A stable projection can suggest a day. An undated rotation stays pending. | Count postponement as feasible only with explicit availability. Missing bookings leave availability unknown. |

These are comparison fixtures. Their set counts, RIR and timing serve as examples of coaching heuristics.
Check actual completed work separately from the suggestion and leave unreported effort unknown. Changing a
plan requires the athlete's acceptance. Record which observation drove the decision and whether the same
decision would have been made without a prompt. The case comparisons leave accessory trimming and the
effort-specific prompt for prospective review.
