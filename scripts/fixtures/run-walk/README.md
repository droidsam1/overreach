# Run/walk examples

Anonymised Garmin recordings for studying how a run splits into running, walking and standing. Read them with
`scripts/fit-run-walk.py` (standard library only); `scripts/test-agent-tools.py` checks the findings below.

| File | Session | Laps |
|---|---|---|
| `run-walk-run-laps.json` | 6.5 km road: ~17 min run, ~14 min walk with two stops, ~11.5 min run, walk to finish; one 3 s timer pause | 1 km auto laps + manual laps at the switches |
| `run-then-walk-laps.json` | 3.3 km road: ~17 min continuous run, short stop, walk to finish | 1 km auto laps + a manual lap at the switch |

What they show:

- Cadence separates running from walking: about 83–87 strides/min running, 38–63 walking. Speed agrees
  (~3.1 m/s against 1.1–1.6 m/s).
- Garmin's run/walk detection splits a run at 1–4 s blips. In `run-walk-run-laps.json` its longest running
  segment (the API's `maxDistance` of `RWD_RUN`) is 1,986 m; cadence gives 3,086 m for the first stretch.
- Manual laps land 6–13 s before the switch the cadence shows, and auto laps cut through stretches, so a lap is
  a hint of intent, not a segment.
- The per-second activity type stays `running` throughout; the athlete walked with the timer running.
- Both are flat road runs: they cannot test walking up steep trail climbs.

Each file holds seconds from the start, distance, speed, cadence, altitude relative to the start and Garmin's
activity type per record, plus laps, timer events and run/walk splits. GPS, heart rate, device details and real
times are removed. To add one: `python3 scripts/fit-run-walk.py extract <activity.fit> <name>.json --description
"..."`, then add a row above. Never commit the `.fit` file.
