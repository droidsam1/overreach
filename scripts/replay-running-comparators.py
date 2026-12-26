"""Offline comparisons for docs/running-replay.md with the pinned engine on PYTHONPATH."""

import hashlib
import sys
from datetime import date
from pathlib import Path
from statistics import median

import openpyxl
from garmin_plan.planner.periodize import build_plan
from garmin_plan.planner.plan import Paces
from garmin_plan.planner.vdot import estimate_vdot_from_easy_pace, training_paces


def ordinary_distance_goal():
    fitness = estimate_vdot_from_easy_pace(360, unit="km")
    plan = build_plan(
        race_distance_key="10k", race_distance_m=10_000, race_date=date(2026, 11, 15),
        start_date=date(2026, 9, 21), goal_time_s=None, current_weekly_volume_m=24_000,
        longest_run_m=10_000, vdot=fitness, paces=Paces("km", training_paces(fitness, unit="km")),
        days_per_week=3, available_days=["Mon", "Wed", "Sat"], long_run_day="Sat",
        units="km", level="intermediate",
    )
    for session in plan.weeks[0].sessions:
        if session.distance_m:
            print(session.date, session.type, session.distance_m)
    print(plan.warnings)


def marathon_schedules(workbook):
    if hashlib.md5(workbook.read_bytes()).hexdigest() != "25b9b1d3e93d48f39056bcbb92657421":
        raise ValueError("Expected Figshare file 48558121 v1")
    sheet = openpyxl.load_workbook(workbook, read_only=True, data_only=True)["SupplementalData"]
    rows = list(sheet.values)[1:]
    print("All weeks", len(rows), "plan labels", len({row[0] for row in rows}))
    for week in (11, 2, 1, 0):
        group = [row for row in rows if row[1] == week]
        print(week, len(group), len({row[0] for row in group}),
              "median km, long km, rest days", *(median(row[i] for row in group) for i in (2, 4, 15)))


if __name__ == "__main__":
    ordinary_distance_goal()
    marathon_schedules(Path(sys.argv[1]))
