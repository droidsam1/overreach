"""Generate deterministic synthetic inputs for the coaching benchmark."""

from datetime import date, timedelta
import json
from pathlib import Path


AS_OF = "2027-01-03"
START = date(2026, 11, 23)
CONTEXTS = Path(__file__).resolve().parent / "fixtures" / "coaching-benchmark" / "contexts"
EXERCISES = (
    ("Synthetic Squat", "quadriceps"),
    ("Synthetic Press", "chest"),
    ("Synthetic Row", "upperBack"),
)


def session(day, routine):
    return {
        "id": f"synthetic-{day}", "date": day.isoformat(), "startedAt": f"{day}T12:00:00Z",
        "name": routine["name"], "focus": "strength", "source": "manual", "durationSeconds": 1800,
        "exercises": [
            {"exercise": exercise, "sets": [{"weightKg": 30, "reps": 8, "rpe": 7}]}
            for exercise in routine["exercises"]
        ],
    }


def context(scenario):
    catalog_size = 2 if scenario == "two-day-lifter" else 3
    exercises = EXERCISES[:catalog_size]
    routines = [
        {"id": f"synthetic-routine-{index}", "name": f"Synthetic Routine {index}",
         "focus": "strength", "exercises": [name]}
        for index, (name, _) in enumerate(exercises, start=1)
    ]
    blocks = []
    scheduled = routines
    if scenario == "optional-sessions":
        scheduled = routines[:2]
        blocks.append({
            "id": "synthetic-optional-block", "name": "Synthetic Optional Block", "focus": "strength",
            "start": START.isoformat(), "plannedWeeks": 6, "sessionsPerWeek": 2,
            "minSessionsPerWeek": 2, "maxSessionsPerWeek": 3,
            "routines": [routine["name"] for routine in scheduled],
            "optionalRoutines": [routines[2]["name"]],
        })
    return {
        "format": "overreach.context", "version": 1, "about": f"Synthetic benchmark scenario {scenario}",
        "generatedAt": f"{AS_OF}T12:00:00Z", "app": {"name": "Overreach"},
        "units": {"weight": "kg", "distance": "m", "duration": "s", "heartRate": "bpm", "hrv": "ms"},
        "period": {"from": START.isoformat(), "to": AS_OF},
        "athlete": {"goal": {"kind": "strength", "priorityLifts": []}, "declaredBlocks": blocks},
        "catalog": [name for name, _ in exercises], "routines": routines,
        "exercises": [
            {"name": name, "equipment": "barbell", "primaryMuscles": [muscle]}
            for name, muscle in exercises
        ],
        "sessions": [
            session(START + timedelta(days=7 * week + 2 * slot), routine)
            for week in range(6)
            for slot, routine in enumerate(scheduled)
        ],
        "exerciseTrends": [], "checkIns": [], "dailyMetrics": [], "runs": [],
    }


def main():
    CONTEXTS.mkdir(exist_ok=True)
    for scenario in ("incomplete-catalog", "two-day-lifter", "optional-sessions"):
        content = json.dumps(context(scenario), indent=2, sort_keys=True)
        (CONTEXTS / f"{scenario}.json").write_bytes(f"{content}\n".encode("utf-8"))


if __name__ == "__main__":
    main()
