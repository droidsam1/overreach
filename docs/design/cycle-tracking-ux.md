# Cycle tracking screens

How the cycle features of ADR-0078 and ADR-0079 appear on iPhone. The owner approved the sketches on 2026-12-29
([design canvas](https://claude.ai/artifact/HRQLvbRy25QsEKMSMwZKFp), private; this page is the source of truth).
Tasks: [#1102](https://github.com/droidsam1/overreach/issues/1102). The [iPhone UX guide](iphone-ux.md) applies.

## Who sees it

Everything below appears only with cycle tracking on, which is off by default.

| Profile | How tracking is turned on |
| --- | --- |
| Sex not set | Today asks once when there are recovery readings; Settings → Training profile |
| Female or "prefer not to say" | Settings → Training profile (and the setup question, where asked) |
| Male | Not offered; choosing it turns tracking off |

With tracking off there is no cycle row, prompt, note or calendar mark anywhere. The owner decided on 2026-12-29
that "prefer not to say" can turn it on. Exact rules and test values: [implementation](cycle-implementation.md).

## Routes

- **Recovery & Progress → Cycle** is the only home. There is no new tab.
- **Today** adds no block ([ADR-0041](../adr/0041-minimal-ui-progressive-disclosure.md)).
- **Settings → Training profile** holds the mode: natural cycle, hormonal contraception, menopause, and later
  pregnancy or postpartum.

From the cycle screen: Log today (sheet) · Calendar · This phase · Your patterns · History.

## Today

| Situation | What changes |
| --- | --- |
| Period day, or inside the predicted range | A one-tap flow question in the pending-prompt slot |
| Cramps or headache (severity 2–3) or fatigue in today's cycle log | Amber verdict naming the symptom, a button to train by effort and "Other options" |
| Any other day | Nothing |

The reason names the symptom, never the phase. Warning signs keep precedence. The athlete can keep the plan.
Your week states the period day or predicted range as text and marks no predicted day.

The symptoms come from today's cycle log. Exact rules: [implementation](cycle-implementation.md), S9.

## Screens

| Screen | Default view | Behind a tap |
| --- | --- | --- |
| Cycle | Cycle day and estimated phase with its method, next-period range, timeline, **Log today** | The four rows below it |
| Log (sheet) | Flow (with spotting) and symptoms on a four-step scale; all optional | LH test; bleeding signs, notes; delete all cycle data |
| Calendar | Month with logged period (filled), predicted range (dashed) and, after a positive LH test, fertile days (dotted, F) | Tap a day to log or correct |
| This phase | Estimated phase, plain description, one row per outcome with its evidence level | Your data, sources |
| Your patterns | Difference, probably no meaningful difference, cannot tell yet | The compared sessions |
| History | Regularity, cycle length bars, medians, range hits, symptom counts | Previous cycles, method |

First use asks the last period start and the situation, and says what unlocks: a range after 1 cycle,
regularity after 3, and patterns after two agreeing reviews (at the earliest after 9 cycles).

The main card changes for: a positive LH test (likely fertile that day and 2 more, not contraception), a late
period (suggest a test if pregnancy is possible), hormonal contraception (bleeding and symptoms only), and the
urgent and non-urgent referral notes.

## Rules

- A section appears only with enough data. General text and "your data" are never mixed.
- The cycle has no status colour: shape and text carry it. Green, amber and red stay readiness states.
- Fertile days appear only from an LH test; no day is ever marked safe.
- No cycle detail in notifications or widgets. No streaks.
