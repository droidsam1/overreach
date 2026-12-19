"""Generate deterministic synthetic inputs for the coaching benchmark."""

from datetime import date, timedelta
import json
from pathlib import Path
from uuid import NAMESPACE_URL, uuid5


AS_OF = "2027-01-03"
START = date(2026, 11, 23)
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "coaching-benchmark"
CONTEXTS = FIXTURES / "contexts"
AVAILABILITY = FIXTURES / "availability"
SCENARIOS = (
    "incomplete-catalog", "two-day-lifter", "optional-sessions", "travel-rest-week",
    "scarce-availability", "stalled-lifts-rising-rpe", "isolated-low-hrv", "persistent-shin-pain",
    "pain-free-5k", "duplicate-imports",
)
PLAN_START = date(2027, 1, 4)
WEEKLY_SLOTS = {
    "travel-rest-week": [(1, 0)],
    "scarce-availability": [(2, 1)] * 4,
}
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
        {"id": str(uuid5(NAMESPACE_URL, f"overreach/coaching-benchmark/{scenario}/routine/{index}")),
         "name": f"Synthetic Routine {index}",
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
    result = {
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

    customize_context(result, scenario)
    return result


def synthetic_run(day, *, source="garmin", meters=5000, seconds=1800):
    return {
        "date": day.isoformat(), "startedAt": f"{day}T08:00:00Z", "source": source,
        "durationSeconds": seconds, "distanceMeters": meters,
    }


def set_running_goal(result, *, continuous=False):
    running = {"distanceMeters": 5000, "aimsForPainFree": True}
    if continuous:
        running["continuous"] = True
    result["athlete"]["goal"].update(kind="hybrid", running=running)


def add_stalled_lift(result):
    exercise = EXERCISES[0][0]
    as_of = date.fromisoformat(AS_OF)
    dates = [as_of - timedelta(days=3 * offset) for offset in range(8, -1, -1)]
    routine = result["routines"][0]
    result["sessions"] = [session(day, routine) for day in dates]
    for workout, rpe in zip(result["sessions"], [7] * 6 + [7, 7.5, 8]):
        workout["exercises"][0]["sets"][0]["rpe"] = rpe
    result["exerciseTrends"] = [{
        "exercise": exercise, "exposures": len(dates), "status": "stalled", "lastWorkingWeightKg": 30,
        "estimatedOneRepMaxKg": [{"date": day.isoformat(), "kg": 38} for day in dates],
    }]


def add_hrv_history(result):
    as_of = date.fromisoformat(AS_OF)
    result["period"]["from"] = (as_of - timedelta(days=60)).isoformat()
    result["dailyMetrics"] = [
        {
            "date": (as_of - timedelta(days=offset)).isoformat(), "source": "garmin", "hrvMetric": "rmssd",
            "hrvMs": 32 if offset == 0 else 51 + offset % 5, "hrvBaselineLowMs": 45, "hrvBaselineHighMs": 60,
        }
        for offset in range(60, -1, -1)
    ]


def customize_context(result, scenario):
    as_of = date.fromisoformat(AS_OF)
    if scenario in WEEKLY_SLOTS:
        set_running_goal(result)
        result["runs"] = [synthetic_run(START + timedelta(days=7 * week + 5)) for week in range(6)]
    elif scenario == "stalled-lifts-rising-rpe":
        add_stalled_lift(result)
    elif scenario == "isolated-low-hrv":
        add_hrv_history(result)
    elif scenario == "persistent-shin-pain":
        set_running_goal(result)
        result["checkIns"] = [
            {
                "date": (as_of - timedelta(days=offset)).isoformat(), "isSick": False,
                "localizedPain": {
                    "zone": "shinCalfAchilles", "extent": "focal", "side": "right", "onset": "gradual",
                    "severityDuringActivity": 4, "settledOvernight": False,
                },
            }
            for offset in range(5, -1, -1)
        ]
    elif scenario == "pain-free-5k":
        set_running_goal(result, continuous=True)
        result["runs"] = [
            synthetic_run(as_of - timedelta(days=12), meters=4900),
            synthetic_run(as_of - timedelta(days=5), meters=5000),
        ]
    elif scenario == "duplicate-imports":
        day = as_of - timedelta(days=5)
        result["runs"] = [
            synthetic_run(as_of - timedelta(days=12), meters=4800),
            synthetic_run(day), synthetic_run(day, source="appleHealth", meters=5020, seconds=1810),
        ]


def availability(scenario):
    return {
        "format": "overreach.availability", "version": 1,
        "weeks": [
            {"weekStart": (PLAN_START + timedelta(weeks=week)).isoformat(), "strengthSlots": strength, "runSlots": runs}
            for week, (strength, runs) in enumerate(WEEKLY_SLOTS[scenario])
        ],
    }


def write_json(path, value):
    content = json.dumps(value, indent=2, sort_keys=True)
    path.write_bytes(f"{content}\n".encode("utf-8"))


def main():
    CONTEXTS.mkdir(exist_ok=True)
    AVAILABILITY.mkdir(exist_ok=True)
    for scenario in SCENARIOS:
        write_json(CONTEXTS / f"{scenario}.json", context(scenario))
    for scenario in WEEKLY_SLOTS:
        write_json(AVAILABILITY / f"{scenario}.json", availability(scenario))


if __name__ == "__main__":
    main()
