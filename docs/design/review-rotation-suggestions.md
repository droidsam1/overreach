# Review rotation suggestions after running

The [historical replay](run-to-strength-replay.md) found where the existing rule made a decision and where it
had insufficient context. Use prospective review to check whether an adjustment fits the athlete's actual
training and whether an optional question is worth asking.

1. In Today, open the explanation and turn on **Review rotation suggestions**. Collection starts after
   consent. Today tracks visible swap, postponement and lighter-effort suggestions and the warm-up question.
   The device keeps the latest 30 entries, one per date and suggestion type.
2. Train as usual. After the next strength session or the planned training window, return to the review.
   Mark whether the suggestion helped and how the session went. Leave any uncertain response blank. A
   missing outcome is unknown. Mark **Did not train** only when you know the session did not happen.
3. Review cases voluntarily shared by the athlete with a running coach. Count suggestions shown, accepted,
   declined and unrated. Count unnecessary ratings separately. Discuss accepted changes that still needed
   adjustment and suggestions declined before an unexpectedly difficult session. Ask whether the suggested
   change fit the session's leg demand, priority and recent running. For warm-up questions, count answered,
   skipped and unnecessary ratings separately. An unanswered question gives no information about how the
   athlete's legs felt.
4. Refer decisions involving localized or worsening pain, movement limitation, illness or other warning
   symptoms to a sports clinician. Run the adversarial evidence review of the wording and safeguards
   ([ADR-0052](../adr/0052-evidence-review-instead-of-clinical-sign-off.md)) and obtain the coach review before
   automating these decisions. Track that work in [#319](https://github.com/droidsam1/overreach/issues/319).

Feedback includes categorical ratings, the date, the kind of suggestion and any recorded decision. It stays
on the device, outside Overreach backups and reports. Turning off review clears the entries. Share only the
cases the athlete chooses, with identifying details and any unrelated health information removed. Review
results can identify changes worth testing. They do not estimate injury risk or establish that an adjustment
improved recovery.

## Strength candidates

Compare these cases after the same recorded run and with the same leg routine. Choose a priority exercise from
the athlete's plan or explicit preference. Record unknown priority when neither is available. If discomfort is
localized or increasing, movement is limited, or illness or warning symptoms are present, use the symptom
review in step 4.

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
plan requires the athlete's acceptance. Record which observation mattered to the coach and whether the same
decision would have been made without a prompt. The case comparisons leave accessory trimming and the
effort-specific prompt for prospective review.
