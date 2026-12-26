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
