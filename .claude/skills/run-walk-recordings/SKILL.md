---
name: run-walk-recordings
description: Analyse recorded runs (Garmin .fit files or the anonymised examples) for running, walking and standing segments, pauses, laps and the longest continuous run. Use when working on run/walk detection, continuous-run goals, run-walk progression or Garmin laps and splits, or when the user shares a .fit file.
---

# Run/walk recordings

Tool: `scripts/fit-run-walk.py`. Examples and what they already show: `scripts/fixtures/run-walk/README.md`.

## Steps

1. Read the examples' README. Done when you know which findings already exist.
2. For a user's `.fit` file, install Garmin's SDK once (`python3 -m pip install --user garmin-fit-sdk`) and unzip
   it into a new scratch directory, outside the repository. Done when `analyze` runs on it.
3. Run `python3 scripts/fit-run-walk.py analyze <file> [--gap S] [--run-cadence N] [--climb-grade P] [--json]`.
   Compare `longestContinuousMeters` across sources and read the segments, laps and timer events. Done when each
   claim you make names the source it comes from (Garmin splits, cadence, laps or timer).
4. To keep a recording as an example, ask the user first, then `extract` it to
   `scripts/fixtures/run-walk/<name>.json` with a `--description`, add its row and findings to the README, and add
   a test to `scripts/test-agent-tools.py`. Done when `python3 scripts/test-agent-tools.py` passes and no `.fit`
   file is staged.

## Reference

- The app reads Garmin's run/walk detection through the API's `splitSummaries` (`RWD_RUN`, `RWD_WALK`,
  `RWD_STAND`; `GarminDecoding.runWalk`); `longestSegmentMeters` is `maxDistance`. FIT `split` messages are the
  same splits one by one.
- FIT running cadence is strides per minute; Garmin Connect shows steps per minute (double).
- Lap triggers: `manual` (the athlete pressed the button), `distance` (auto lap), `session_end`.
- Thresholds in the tool (`--gap`, `--run-cadence`, `--climb-grade`) are study settings, not evidence. Rules that
  reach the app go through `docs/evidence.md`.
