#!/usr/bin/env python3
# Usage:
#   python3 scripts/fit-run-walk.py analyze <activity.fit | example.json> [--gap 10] [--run-cadence 70] [--climb-grade 12] [--json]
#   python3 scripts/fit-run-walk.py extract <activity.fit> <example.json> [--description "..."]
# Reading .fit files needs Garmin's FIT SDK: python3 -m pip install --user garmin-fit-sdk
# Examples (.json) need only the standard library. Never commit raw .fit files: they hold GPS tracks and health data.
"""Where a recorded run was running, walking or standing, and its longest continuous running stretch.

Compares the signals a Garmin recording offers: the watch's run/walk detection (FIT split messages, the source of
the Garmin API's RWD_RUN, RWD_WALK and RWD_STAND summaries), laps (manual laps often mark the switch when the
athlete uses them for it), timer pauses, and a per-second reading of cadence and speed. Short breaks can be bridged
(`--gap`), and walking up a steep climb (`--climb-grade`) can count as part of a trail run.

`extract` turns a .fit file into an example without GPS, heart rate, device details or real times: seconds from the
start, distance, speed, cadence, altitude relative to the start, Garmin's per-second activity type, laps, timer
events and run/walk splits. See scripts/fixtures/run-walk/README.md."""
import argparse
import json
import sys
from pathlib import Path

FORMAT = "overreach.run-walk-example"
SPLITS = {"rwd_run": "run", "rwd_walk": "walk", "rwd_stand": "stand"}


# MARK: Reading

def decode_fit(path):
    try:
        from garmin_fit_sdk import Decoder, Stream
    except ImportError:
        sys.exit("Reading .fit files needs Garmin's FIT SDK: python3 -m pip install --user garmin-fit-sdk")
    messages, errors = Decoder(Stream.from_file(str(path))).read(convert_datetimes_to_dates=False)
    if errors:
        sys.exit(f"{path}: {errors}")
    return messages


def number(value, places=2):
    return None if value is None else round(float(value), places)


def example_from_fit(messages, description=""):
    """The parts of a FIT activity that matter for run/walk, without identifying data."""
    records = [r for r in messages.get("record_mesgs", []) if "timestamp" in r]
    if not records:
        sys.exit("The file has no records.")
    start = records[0]["timestamp"]
    base = next((r["enhanced_altitude"] for r in records if r.get("enhanced_altitude") is not None), None)
    session = (messages.get("session_mesgs") or [{}])[0]
    columns = {"t": [], "distance": [], "speed": [], "cadence": [], "altitude": [], "activityType": []}
    for r in records:
        altitude = r.get("enhanced_altitude")
        columns["t"].append(r["timestamp"] - start)
        columns["distance"].append(number(r.get("distance")))
        columns["speed"].append(number(r.get("enhanced_speed", r.get("speed")), 3))
        columns["cadence"].append(r.get("cadence"))
        columns["altitude"].append(None if altitude is None or base is None else number(altitude - base, 1))
        columns["activityType"].append(r.get("activity_type"))
    return {
        "format": FORMAT,
        "version": 1,
        "description": description,
        "source": "Garmin FIT decoded with garmin-fit-sdk; GPS, heart rate, device details and real times removed. "
                  "Cadence is the FIT value: strides per minute (double it for steps per minute).",
        "sport": session.get("sport"),
        "subSport": session.get("sub_sport"),
        "session": {
            "timerSeconds": number(session.get("total_timer_time")),
            "elapsedSeconds": number(session.get("total_elapsed_time")),
            "distanceMeters": number(session.get("total_distance")),
            "ascentMeters": session.get("total_ascent"),
            "descentMeters": session.get("total_descent"),
        },
        "events": [
            {"t": e["timestamp"] - start, "event": e.get("event"), "type": e.get("event_type"),
             "trigger": e.get("timer_trigger")}
            for e in messages.get("event_mesgs", []) if e.get("event") == "timer"
        ],
        "laps": [
            {"start": lap["start_time"] - start, "timerSeconds": number(lap.get("total_timer_time")),
             "elapsedSeconds": number(lap.get("total_elapsed_time")), "distanceMeters": number(lap.get("total_distance")),
             "trigger": lap.get("lap_trigger"), "averageCadence": lap.get("avg_running_cadence", lap.get("avg_cadence")),
             "ascentMeters": lap.get("total_ascent"), "descentMeters": lap.get("total_descent")}
            for lap in messages.get("lap_mesgs", [])
        ],
        "runWalkSplits": sorted(
            ({"type": SPLITS[s["split_type"]], "start": s["start_time"] - start,
              "timerSeconds": number(s.get("total_timer_time")), "distanceMeters": number(s.get("total_distance"))}
             for s in messages.get("split_mesgs", []) if s.get("split_type") in SPLITS),
            key=lambda s: s["start"],
        ),
        "runWalkSummaries": [
            {"type": SPLITS[s["split_type"]], "count": s.get("num_splits"), "timerSeconds": number(s.get("total_timer_time")),
             "distanceMeters": number(s.get("total_distance")), "longestMeters": number(s.get("max_distance"))}
            for s in messages.get("split_summary_mesgs", []) if s.get("split_type") in SPLITS
        ],
        "records": columns,
    }


def load(path):
    path = Path(path)
    if path.suffix.lower() == ".fit":
        return example_from_fit(decode_fit(path))
    example = json.loads(path.read_text(encoding="utf-8"))
    if example.get("format") != FORMAT:
        sys.exit(f"{path} is not an {FORMAT} file.")
    return example


# MARK: Analysis

def samples(example):
    c = example["records"]
    return [dict(zip(c, row)) for row in zip(*c.values())]


def label(sample, run_cadence, stand_speed):
    speed, cadence = sample.get("speed") or 0, sample.get("cadence")
    if speed < stand_speed:
        return "stand"
    if cadence is None:
        return "run" if speed >= 2.0 else "walk"
    return "run" if cadence >= run_cadence else "walk"


def segments(points, kind_of, smooth):
    """Consecutive samples of the same kind. Runs of fewer than `smooth` seconds join the segment before them."""
    result = []
    for p in points:
        kind = kind_of(p)
        if result and result[-1]["kind"] == kind:
            result[-1]["points"].append(p)
        else:
            result.append({"kind": kind, "points": [p]})
    merged = []
    for s in result:
        if merged and (span(s) < smooth or merged[-1]["kind"] == s["kind"]):
            merged[-1]["points"] += s["points"]
        else:
            merged.append(s)
    return [describe(s) for s in merged]


def span(segment):
    return segment["points"][-1]["t"] - segment["points"][0]["t"] + 1


def describe(segment):
    pts = segment["points"]
    distance = (pts[-1].get("distance") or 0) - (pts[0].get("distance") or 0)
    climb = None
    altitudes = [p["altitude"] for p in pts if p.get("altitude") is not None]
    if len(altitudes) >= 2 and distance > 5:
        climb = round(100 * (altitudes[-1] - altitudes[0]) / distance, 1)
    cadences = [p["cadence"] for p in pts if p.get("cadence") is not None]
    return {"kind": segment["kind"], "start": pts[0]["t"], "seconds": span(segment), "meters": round(distance),
            "speed": round(distance / span(segment), 2), "cadence": round(sum(cadences) / len(cadences)) if cadences else None,
            "gradePercent": climb}


def longest_run(parts, gap, climb_grade=None):
    """Longest running stretch in metres, bridging breaks up to `gap` seconds and, with `climb_grade`, walking up
    climbs at least that steep."""
    best, current = 0, 0
    for p in parts:
        bridge = p["kind"] != "run" and (
            p["seconds"] <= gap
            or (climb_grade is not None and p["kind"] == "walk" and (p["gradePercent"] or 0) >= climb_grade)
        )
        if p["kind"] == "run" or (bridge and current > 0):
            current += p["meters"]
        else:
            current = 0
        best = max(best, current)
    return best


def garmin_parts(example):
    return [{"kind": s["type"], "start": s["start"], "seconds": s["timerSeconds"], "meters": s["distanceMeters"],
             "gradePercent": None} for s in example.get("runWalkSplits", [])]


def analyze(example, gap=10, run_cadence=70, stand_speed=0.5, climb_grade=12):
    points = samples(example)
    by_cadence = segments(points, lambda p: label(p, run_cadence, stand_speed), smooth=gap)
    by_watch = segments(points, lambda p: p.get("activityType") or "unknown", smooth=gap)
    splits = garmin_parts(example)
    summary = next((s for s in example.get("runWalkSummaries", []) if s["type"] == "run"), None)
    switches = []
    for lap in example.get("laps", []):
        if lap["trigger"] != "manual":
            continue
        end = lap["start"] + (lap["elapsedSeconds"] or 0)
        change = min((s["start"] for s in by_cadence if s["start"] > 0), key=lambda t: abs(t - end), default=None)
        switches.append({"lapEnd": round(end), "nearestChange": change,
                         "offsetSeconds": None if change is None else round(change - end)})
    return {
        "session": example.get("session"),
        "longestContinuousMeters": {
            "garminSummary": summary and summary.get("longestMeters"),
            "garminSplits": longest_run(splits, 0),
            "garminSplitsBridged": longest_run(splits, gap),
            "cadence": longest_run(by_cadence, 0),
            "cadenceBridged": longest_run(by_cadence, gap),
            "cadenceBridgedWithClimbs": longest_run(by_cadence, gap, climb_grade),
        },
        "segmentsByCadence": by_cadence,
        "segmentsByWatchActivityType": by_watch,
        "garminSplits": splits,
        "laps": example.get("laps", []),
        "manualLapSwitches": switches,
        "timerEvents": example.get("events", []),
        "settings": {"gapSeconds": gap, "runCadence": run_cadence, "standSpeed": stand_speed, "climbGrade": climb_grade},
    }


def report(result):
    lines = []
    s = result["session"] or {}
    lines.append(f"Session: {s.get('distanceMeters')} m, timer {s.get('timerSeconds')} s, elapsed {s.get('elapsedSeconds')} s")
    lines.append("Longest continuous running (m):")
    lines += [f"  {k:26} {v}" for k, v in result["longestContinuousMeters"].items()]
    lines.append("Segments by cadence and speed:")
    lines += [f"  {p['kind']:5} from {p['start']:5} s  {p['seconds']:5} s  {p['meters']:5} m  {p['speed']:.2f} m/s  "
              f"cadence {p['cadence']}  grade {p['gradePercent']}%" for p in result["segmentsByCadence"]]
    lines.append("Segments by the watch's activity type per second:")
    lines += [f"  {p['kind']:8} from {p['start']:5} s  {p['seconds']:5} s  {p['meters']:5} m"
              for p in result["segmentsByWatchActivityType"]]
    lines.append("Garmin run/walk splits:")
    lines += [f"  {p['kind']:5} from {p['start']:5} s  {p['seconds']:6} s  {p['meters']:7} m" for p in result["garminSplits"]]
    lines.append("Laps:")
    lines += [f"  {lap['trigger']:9} from {lap['start']:5} s  {lap['timerSeconds']:6} s  {lap['distanceMeters']:7} m  "
              f"cadence {lap['averageCadence']}" for lap in result["laps"]]
    lines.append("Manual laps against the nearest cadence change (offset s):")
    lines += [f"  lap ends {m['lapEnd']} s, change at {m['nearestChange']} s ({m['offsetSeconds']:+})"
              for m in result["manualLapSwitches"] if m["offsetSeconds"] is not None]
    lines.append("Timer events: " + ", ".join(f"{e['type']}@{e['t']}s" for e in result["timerEvents"]))
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    a = sub.add_parser("analyze", help="segments and longest continuous run of a .fit file or example")
    a.add_argument("path")
    a.add_argument("--gap", type=int, default=10, help="bridge breaks up to this many seconds (default 10)")
    a.add_argument("--run-cadence", type=int, default=70, help="running at or above, strides/min (default 70)")
    a.add_argument("--climb-grade", type=float, default=12, help="walking up this grade %% or steeper bridges (default 12)")
    a.add_argument("--json", action="store_true")
    e = sub.add_parser("extract", help="write an anonymised example from a .fit file")
    e.add_argument("fit")
    e.add_argument("output")
    e.add_argument("--description", default="")
    args = parser.parse_args(argv)
    if args.command == "extract":
        example = example_from_fit(decode_fit(args.fit), args.description)
        with open(args.output, "w", encoding="utf-8", newline="\n") as file:
            file.write(json.dumps(example, separators=(",", ":")) + "\n")
        print(f"Wrote {args.output}: {len(example['records']['t'])} records, {len(example['laps'])} laps")
        return
    result = analyze(load(args.path), args.gap, args.run_cadence, climb_grade=args.climb_grade)
    print(json.dumps(result, indent=1) if args.json else report(result))


if __name__ == "__main__":
    main()
