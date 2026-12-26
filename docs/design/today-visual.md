# Visual Today

The layout and tokens behind [ADR-0042](../adr/0042-visual-today.md). Tasks:
[#211](https://github.com/droidsam1/overreach/issues/211). The approved mock-ups are on the owner's design canvas
(<https://claude.ai/artifact/5CQuDjZDbAvQZYFH4wda6D>); this page is the source of truth for agents.

## Tokens

Dark values are from the mock-ups; light values are chosen in #212 with the same roles and at least 4.5:1 for text.

| Role | Green | Amber | Red | Done (mixed day) | Neutral |
| --- | --- | --- | --- | --- | --- |
| Accent (ring, badge, button) | `#4ADE80` | `#F5A524` | `#F87171` | `#F3F4F6` | `#9CA3AF` |
| Surface (hero card) | `#13261B` | `#2A1F0C` | `#2A1212` | `#1A1D22` | `#1A1D22` |
| Border | `#1F4A31` | `#5A4116` | `#5A1E1E` | `#374151` | none |
| Symbol | âœ“ | â€“ | âœ• | âœ“ | ? |

Other colours: page `#0E1013`, card `#1A1D22`, inner tile `#2A2E35`, secondary text `#A1A7B0`. Typography uses the
system font, with a large title for "Today", heavy title2 for the verdict and heavy title3 for values.

### Activity palette

One colour per activity, app-wide (`ActivityPalette` and `ActivityKind` in DesignSystem; History, Plan, Trends,
Today and the charts all read it). Green, amber and red are states and never mean an activity.

| Role | Strength | Run | Walk / steps | Rest / sleep |
| --- | --- | --- | --- | --- |
| Accent, dark / light | `#A78BFA` / `#6D28D9` | `#5AA9FF` / `#1D5FC4` | `#F472B6` / `#BE185D` | `#2DD4BF` / `#0F766E` |
| Done surface, dark / light | `#1E1836` / `#EEE9FD` | `#0F1E33` / `#E8F0FC` | `#2A1424` / `#FCE7F3` | `#0F2624` / `#E0F5F2` |
| Done border, dark / light | `#3A2E66` / `#CFC2F6` | `#1E3F66` / `#B5CDF2` | `#5C2A4A` / `#F5B8D9` | `#1E4F4A` / `#A7DDD5` |

**One vocabulary for days.** Every surface that draws a week (Today, Plan, any future one) uses `WeekDayState`
(Domain), decided by `WeekProgress.Day.displayState` and drawn through `WeekDayKind(_:)` (`DomainDisplay`): filled =
done, solid outline = required planned, dashed outline and faded symbol = optional, neutral outline = missed, a quiet
labelled outline = implied rest, teal = logged rest, a tiny dot = empty. The symbol and colour name the activity (a
planned run is a blue runner, a planned lift a violet dumbbell). Today is a separate halo and bold weekday initial
around the day's state. On a day with a lift and a run, the circle shows the lift and a `WeekRunBadge` the run (filled =
done, solid ring = required, dashed ring = optional, neutral ring = missed). A one-line legend under the strip names the
encodings. Never add a per-screen day enum or map a state in a feature.
`scripts/check-repo.py` and the tests in `DomainDisplayTests` and `DesignSystemTests` enforce it.

Done takes the colour of what was done (`StatusTone.completed(_:)`): strength violet, run blue, walk pink, rest teal.
A mixed day, or one the model cannot classify, uses the neutral ink `StatusTone.done` (light values: accent
`#111827`, surface `#F1F2F4`, border `#D1D5DB`). `StatusTone.color` equals `accent`: no system `.green`, `.orange`,
`.red` or `.purple` stands for a state.

### Tint and brand

The app tint (`AccentColor`) is a neutral ink: `#F3F4F6` dark, `#111827` light. The tab bar, `LinkTile` icons,
calendar selection and toolbar items follow it, so nothing navigational reads as a caution. `PrimaryButtonStyle()` draws
black text on the near-white dark tint and white text on the near-black light tint (at least 4.5:1). The brand orange
(`BrandPalette.color`, `#C2410C` light, `#FF8A4C` dark) appears only in the app icon and onboarding. Primary buttons
take their tone or activity colour (#440).

| Role | DesignSystem token | Points |
| --- | --- | --- |
| Hero and week card corners | `Radius.card` | 24 |
| Compact card and tile corners | `Radius.tile` | 16 |
| Card padding | `Spacing.medium` by default | 16 |
| Gap between blocks | `Spacing.large` | 24 |

## Hero

Ring (88 pt) Â· badge "Green Â· Ready" Â· verdict Â· one reason line. Below: three signal tiles in a row, then the full-width
accent button with the verb. Deload, safety and loading states use the same card.

Pain guidance never adds a block (#441). When the check-in reports pain or soreness, the reason line states it
(`PainGuidanceCard.reason`, one sentence) and a text link under it, "What to do about the pain" (or "â€¦the soreness"),
opens the full guidance under Why. The guidance does not change the readiness light, so the hero keeps its verdict and
tone; the reason line and the link carry it. Urgent guidance (a red flag, "Get medical care today") is the reason in
every state, also on a done day, and its link takes the critical tone. The link is at least 44 pt high.

## Signal tiles

Title, value + unit, compact trend (7â€“14 days) over the shaded personal band, status line. The tile behind an amber or
red verdict has an accent border and the status in the accent colour with an arrow. Order: leading reason, then HRV,
sleep, resting HR; ACWR ("Load") replaces one when it is a reason. Missing data hides a tile. Tap opens Why.

## Your week

Header "Your week" + block week on the right. Seven-day strip: filled circle for done (strength, run), teal
circle for rest logged, solid outline for required planned, dashed outline for optional, muted outline for missed,
quiet labelled outline for implied rest, tiny dot for empty, halo for today. Progress bar with
strength and run segments and one summary line. Divider, then today's session: icon tile, title, one detail line,
tag "Today" or "Adjusted" (the planned run struck through when the advice changed it).

## Pending prompt

Card with title, why it matters, dismiss (Ã—). The check-in shows five options (symbol + word, a battery family for
energy, never weather) answered with one tap, and "More: sleep, stress, painâ€¦".

The full sheet asks the same questions with the same `AnswerScale`. Order, decided by `CheckInModel.visibleSections`:
context, HRV or resting HR deviation and leg response questions when they apply, then energy and soreness, then
"Do you have pain?" (No/Yes), then "More details" (stress, sleep quality, note) and "Anything else?" (sick, warning
signs). "More details" starts open when a deviation question shows or one of its values is filled; "Anything else?"
starts open when sick or warning signs are on. Yes opens a guided flow of pushed steps with "Step N of M" and a
Next button that waits for the step's answer: area and side; type, extent and onset; severity (a 0 to 10 row, one tap per value, "None" and "Worst" at the ends) and the follow-up questions.
The red flags always sit below the questions of the last step. Step 3 exists only when the pain needs follow-up questions (a focal spot, or a sharp,
tingling or swollen feeling). Other prompts keep their content in the same card.

There is at most one prompt. The strength rotation offer, the run pain question and the soft run offer are prompts
too and go through the same priority rule (`TodayPrompt.next`): rotation offer, source failure, break confirmation,
run pain, recent run question, check-in, run offer, connect Health, connect Garmin, dog walk, profile question.

## Link tiles

Grid of 3â€“4 tiles (Why Â· Options Â· Recovery Â· History): icons align in a fixed-height top slot, labels share the lower edge and wrap to at most two lines, 70â€“76 pt high. Recovery and History switch to their tab; Why and Options push level-2
screens inside Today. Every icon uses one neutral token, `LinkTile.iconColor` (the app tint). The tiles are routes,
not statuses, so none takes a `StatusTone` (orange on Why read as a caution), and the activity colours (strength violet,
run blue, walk pink, rest teal) keep their one meaning. Section hints for newly unlocked sections render inside the link row.

## Options

Level 2 behind the Options tile: one `Card` per alternative (run, lift, easy strength comparison) with a title, one
summary line and one bordered verb button ("Show the run", "Show the session"). The verb opens the details inside the
same card; there is no third level and no disclosure group. `TodayModel.optionCards` decides which cards exist.

## Why

Use a short Why navigation title. Show the full action in the card with a summary of compared readings,
reported reasons and the shared disclaimer. Clinical guidance replaces the summary. Keep pain guidance first
(`PainGuidanceView`:
title, body and the evidence disclaimer; the urgent emphasis keeps the critical tone). "What weighs" segmented bar with legend. One card per reason with a signal:
value, 14-night chart over the band with out-of-band points in the accent, one sentence, evidence pill and source
link; ACWR as a gauge with its usual zone. Normal signals as two small cards. Rows: training that counts, sources and
coverage, further reading.

## After training

Hero in the colour of what was done: full ring with âœ“, "Push A completed", "Recovery is part of the plan". Three totals, a record
row with a trophy when the session set one, then Your week with tomorrow's session. "Log another activity" as a
secondary button. Rest logged uses the same layout in teal.

## Session detail

One layout for a session from Today, Plan and History (#441), top to bottom:

1. `SessionDetailHeader` (DesignSystem, display values only): a card with the activity `IconTile` in its colour, the
   title, the date or plan day, up to three totals as `SummaryTiles` and a `TrainingRecordRow` when the session set a
   record. VoiceOver reads the card as one sentence ("Push A, Tuesday 3 November, Sets 18, Volume 9,400 kg").
   A planned session has no totals.
2. The details: sets, splits, weather, movement, run advice.
3. Sources and provenance last, as a footer row or a `NavigationCardRow`.

History keeps its `List` where rows are swipeable or editable (the header is a clear, separator-free row); Today's run
details and Plan's next-session card use the same header in a `ScrollView`. The header replaces `HistorySummaryCard`.

## Buttons

One primary and one secondary style (`DesignSystem/Buttons.swift`); no `.bordered` or `.borderedProminent`.

- `PrimaryButtonStyle`: filled tile, `Radius.tile` (16), at least 50 pt high, `.headline` bold, text wraps, pressed
  overlay, 50 % opacity when disabled. The fill is a parameter: `PrimaryButtonStyle(tone:)` (Today's hero keeps its
  readiness tone), `PrimaryButtonStyle(activity:)` (Train's start and resume buttons use `.strength`) or
  `PrimaryButtonStyle()` for the neutral tint on plain screens. Text on the fill passes 4.5:1 in both appearances.
- `SecondaryButtonStyle`: transparent, a 1.5 pt neutral border, same radius and height, primary text. Use it for an
  action of the same weight as the primary one (answers, "Try again", "Clear filters").

## Plan level 2: Current block

A `ScrollView` of cards, in this order: the summary card (block name, "Block: week N of M", this week's bar in the
strength and run colours, the week line, "Since <date>"; read as one sentence), "Recent break" when a question is
pending, "Worth a look" (findings with the caution symbol), "Muscle balance", then one `NavigationCardRow` each for
"Next block and plan" (next block, coming months, start a block), "Goal", "Muscle priorities" and "Priority lifts".
Ask AI is a row on the Plan screen, after "View progress", and also an icon-only toolbar button here.

## Navigation rows

`NavigationCardRow` is the one "go to another screen" row: a 44 pt `IconTile`, the title in `.headline`, an optional
one-line detail in `.footnote` secondary, a chevron and at least 44 pt of height, read as one accessibility element.
The icon takes an activity colour (`activity:`) when the destination is about one activity and the neutral tint
otherwise; never a status tone (the Plan tiles were green and read as "ready"). Plan, Recovery & Progress and the
progress-to-plan link use it. `LinkTile` stays only for Today's grid. Rows inside a list card with dividers (the Why
rows) and plain `NavigationLink("title")` rows in forms keep their own look.

## Symbols

One SF Symbol per concept, as constants in `DesignSystem/Symbols.swift`. Use the constant, never the literal.

| Concept | Constant | Symbol |
| --- | --- | --- |
| Strength | `Symbols.strength` | `dumbbell.fill` |
| Run | `Symbols.run` | `figure.run` |
| Walk and steps | `Symbols.walk` | `figure.walk` |
| Rest | `Symbols.rest` | `figure.mind.and.body` |
| Sleep | `Symbols.sleep` | `bed.double.fill` |
| History | `Symbols.history` | `calendar` |
| Recovery | `Symbols.recovery` | `heart.text.square` |
| Plan | `Symbols.plan` | `list.bullet.clipboard` |
| Why | `Symbols.why` | `questionmark.circle` |
| Options | `Symbols.options` | `arrow.triangle.branch` |
| Settings | `Symbols.settings` | `gearshape` |

Exceptions: `figure.strengthtraining.traditional` labels the Exercises library (Settings row) and
`ExerciseArtwork` keeps one glyph per piece of equipment; those describe equipment, not the strength concept. Energy
symbols belong to the check-in (#444). `StatusTone.neutral` keeps `questionmark.circle` as its own status glyph.
