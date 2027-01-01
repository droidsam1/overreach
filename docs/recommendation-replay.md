# Next-set pilot report

Turns a backup into aggregate counts for the next-set pilot ([#520](https://github.com/droidsam1/overreach/issues/520)).
The command runs on your computer and sends nothing. Its output holds counts only: no IDs, dates, loads, exercise
names or notes. The counted columns are defined in [ADR-0073](adr/0073-recommendation-outcome-records.md#replay).

## Owner loop

1. On the iPhone, export a backup from Settings. Copy the file to your computer and keep it outside the repository.
2. Run the report from the repository root:

```bash
swift run --package-path Packages/OverreachCore recommendation-replay /path/to/backup.json
```

3. Read the output, then paste it as a comment on [#520](https://github.com/droidsam1/overreach/issues/520). Post the
   report only, never the backup.

Without a Swift toolchain (Windows), run it in Docker from PowerShell, with the backup alone in its own folder:

```powershell
docker run --rm -v "${PWD}:/src" -v "C:\path\to\backup-folder:/backup:ro" -v overreach-swift-build:/build -w /src swift:6.0 swift run --package-path Packages/OverreachCore --scratch-path /build recommendation-replay /backup/Overreach-backup.json
```

A backup made before outcomes were recorded also works: it reports `Recorded workouts: 0` of the saved workouts.

## Add the other replays

Save the output of the [muscle-balance](adr/0047-muscle-balance-alerts.md) and
[circadian](design/circadian-timing.md) replays, then pass either or both:

```bash
swift run --package-path Packages/OverreachCore muscle-balance-replay /path/to/backup.json > /path/to/muscle.csv
swift run --package-path Packages/OverreachCore circadian-replay Europe/Madrid /path/to/backup.json > /path/to/circadian.csv
swift run --package-path Packages/OverreachCore recommendation-replay /path/to/backup.json \
  --muscle-balance /path/to/muscle.csv --circadian /path/to/circadian.csv
```

In Windows PowerShell with Docker, the same three commands are:

```powershell
function Invoke-Replay { docker run --rm -v "${PWD}:/src" -v "C:\path\to\backup-folder:/backup:ro" -v overreach-swift-build:/build -w /src swift:6.0 swift run --package-path Packages/OverreachCore --scratch-path /build @args }
Invoke-Replay muscle-balance-replay /backup/Overreach-backup.json > C:\path\to\backup-folder\muscle.csv
Invoke-Replay circadian-replay Europe/Madrid /backup/Overreach-backup.json > C:\path\to\backup-folder\circadian.csv
Invoke-Replay recommendation-replay /backup/Overreach-backup.json --muscle-balance /backup/muscle.csv --circadian /backup/circadian.csv
```

A file that does not have the shape of a replay output is refused. The circadian output has one row per 28-day
window, newest first, without dates. It does summarise your sleep regularity, so leave it out if you do not want to
publish that.

## Reading the tables

- Each row is one rule revision, mode (manual or automatic) and direction. Rows marked `pooled` add groups together.
- `unknown` is a record without a rule revision. It is never assigned to the installed one.
- Exposures are counted by their first set. A suggestion applied to matching sets is one exposure and several sets.
- A set counts as followed when it was completed at the proposed weight. For a change of reps only, missed reps
  shows whether the proposed reps were reached.
- Discarded workouts leave no record, and one athlete's counts do not show cause.

## Optional prospective observations

The next-set report is unchanged unless you request the separate prospective section. Register the
question, policy revision, eligible routines, units, comparison conditions and four-week start locally
before observing. Use weeks 1–2 and 3–4 as fixed windows. Stop on withdrawal or an adverse report
requiring a stop. See the [prospective protocol](coaching-evals.md#prospective-coaching-outcomes).

```sh
swift run --package-path Packages/OverreachCore recommendation-replay /path/to/backup.json --prospective /path/to/protocol.json
```

The optional file is a local, explicitly consented record, kept outside the repository. It is not
part of the app backup. A minimal synthetic example follows. Dates are UTC calendar days in
`YYYY-MM-DD` format. A stop day is the first day excluded. The four weeks begin on `start`.

```json
{
  "consent": true,
  "start": "2026-01-01",
  "stoppedOn": null,
  "decisions": [
    {
      "id": "00000000-0000-0000-0000-000000000001",
      "policy": {"family": "example", "revision": 1},
      "sport": "strength",
      "exposure": "session",
      "day": "2026-01-02",
      "response": "accepted"
    }
  ],
  "followUps": [{
    "decisionID": "00000000-0000-0000-0000-000000000001",
    "policy": {"family": "example", "revision": 1},
    "measure": "strength",
    "day": "2026-01-04",
    "sessionID": "00000000-0000-0000-0000-000000000003",
    "comparable": true,
    "context": {
      "comparisonID": "00000000-0000-0000-0000-000000000004",
      "baselineSessionID": "00000000-0000-0000-0000-000000000002",
      "nextSessionID": "00000000-0000-0000-0000-000000000003",
      "confirmed": true,
      "decisionID": "00000000-0000-0000-0000-000000000001",
      "evidenceSessionID": "00000000-0000-0000-0000-000000000003",
      "evidenceTime": 789177600
    }
  }]
}
```

Replace the example IDs and times with matching saved records. `evidenceTime` is a JSON
number of seconds since 2001-01-01 00:00 UTC, as used by Swift's default `Date` decoding.
The example requires completed sessions with recorded first-set targets and values.

Sports are `strength` and `running`. Exposures are `nextSet`, `session`, `block`, `deload`
and `pairing`. Responses are `accepted`, `declined`, `overridden`, `unobserved`, `ignored`
and `unknown`. Saved next-set actions map applied to accepted, changed to overridden,
dismissed to declined, ignored to ignored, and unrecognized actions to unknown.
Omit `policy` when unknown. For a next-set exposure supply `recommendationID` from the saved
record. Its policy and UTC shown day must match. Other decisions and their IDs are explicitly
registered in the local file; they are never inferred from workout proximity or acceptance alone.

Each follow-up has `decisionID`, `policy` (the same family and revision), `measure`
(`strength`, `running` or `recovery`), `day`, `sessionID` and `comparable`.
The session ID is the saved strength UUID or source run ID. The linked session must occur after
the decision and no later than the follow-up day, within the observation period. Set `comparable`
only after checking the registered conditions locally. For strength, match exercise, load, target
and set order. For running, match purpose, route or grade, HR, weather and device. For recovery,
verify paired overnight readings from the same device with a positive baseline. These conditions
are locally attested, not inferred or validated from raw samples by this command. A decision
without a valid matched follow-up remains unavailable. Unknown policies cannot be matched.

Reports separate policy revisions, sport, exposure and windows. Policies are numbered
locally so free-text names never appear. The file may contain sensitive identifiers and dates.
Keep it private and share only aggregate output by choice. No data is uploaded. The report does
not infer block, deload or pairing effects from unrecorded decisions, and does not export the
local-only observations governed by ADR-0058.

The report derives `higher`, `same` or `lower` from recorded comparable values. Strength
requires a uniquely matched first working set with the same exercise, load and target.
Running requires recorded distance, duration and matched heart rate. Missing measurements
remain unavailable. These local observations do not establish causality. A policy change
starts a separate group.

### Comparison records and adherence

Follow-ups require a confirmed `context` with a unique `comparisonID`,
`baselineSessionID`, `nextSessionID`, and `confirmed` set to true.
The next session must be the next recorded session for that sport.
Supply `shownAt` on a decision to order a same-day follow-up. It uses the numeric date format
above. The saved next-set timestamp takes precedence for next-set offers.
Block and deload comparisons remain unavailable because backups do not retain verifiable
block or accepted-deload identities. Pairings require a decision `evidenceID`, matching
`blockID`, two ordered `timestamps` in the same numeric date format, `otherSessionID`,
`standaloneSessionID`, `pairingControlID`, `legDemand`, `runType` and `intervalSeconds`.
The protocol's `pairingControls` must contain the matching confirmed control with `id`,
`decisionID`, `pairedSessionID`, `standaloneSessionID`, `secondSport`, `legDemand` and `runType`.
The baseline must be the standalone control. The interval is measured from the preceding
partner's end to the paired session's start, within 48 hours. The standalone control must
have no other-sport activity in the preceding 48 hours or during the session.
Missing or ambiguous comparisons remain unavailable. Recovery pairs require locally attested
matching device IDs and adjacent recorded nights bracketing the session within 24 hours.
The report derives direction from the paired RMSSD values. The backup does not independently
verify device identity. Use `strength` for reps and `strengthRPE` for the separate RPE comparison.
An optional decision `measures` array specifies expected outcomes. By default, strength
expects reps and RPE, and running expects its performance measure. Missing expected outcomes
are counted individually even when another measure has a matched follow-up.

An optional `plan` array records sessions using stable UUIDs and
`originalDay`, `revisedDay`, `completedDay`, and `change` fields.
The change is one of `unchanged`, `cancelled`, `added`, or `rescheduled`.
Original adherence uses the original window even when a session moves.
Revised adherence uses the revised window. Omit the plan when its original
state was not recorded.
