"""Deterministic, offline acceptance checks for the synthetic coaching benchmark."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile

from jsonschema import Draft202012Validator


def main():
    root = Path(__file__).resolve().parents[1]
    fixture = root / "scripts" / "fixtures" / "coaching-benchmark"
    manifest = json.loads((fixture / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["format"] == "overreach.coaching-benchmark" and manifest["version"] == 1
    assert len(manifest["scenarios"]) == 11
    assert len({scenario["id"] for scenario in manifest["scenarios"]}) == 11

    executable = str(Path(sys.argv[1]).resolve())
    with tempfile.TemporaryDirectory() as directory:
        context_path = Path(directory) / "context.json"
        plan_path = Path(directory) / "plan.json"
        context = {
            "format": "overreach.context", "version": 1, "about": "Synthetic two-day hybrid athlete",
            "generatedAt": "2027-01-03T12:00:00Z", "app": {"name": "Overreach"},
            "units": {"weight": "kg", "distance": "m", "duration": "s", "heartRate": "bpm", "hrv": "ms"},
            "period": {"from": "2026-11-23", "to": "2027-01-03"},
            "athlete": {"goal": {"kind": "hybrid", "priorityLifts": [], "priority": "strength", "running": {
                "distanceMeters": 5000, "aimsForPainFree": True, "continuous": True}}, "declaredBlocks": []},
            "catalog": ["Synthetic Squat", "Synthetic Press"], "routines": [],
            "exercises": [
                {"name": "Synthetic Squat", "equipment": "barbell", "primaryMuscles": ["quadriceps"]},
                {"name": "Synthetic Press", "equipment": "barbell", "primaryMuscles": ["chest"]},
            ],
            "sessions": [], "exerciseTrends": [], "checkIns": [], "dailyMetrics": [], "runs": [],
        }
        context_path.write_text(json.dumps(context), encoding="utf-8")
        report_process = subprocess.run(
            [executable, "report", "--input", str(context_path), "--as-of", "2027-01-03"],
            capture_output=True, check=False, timeout=30,
        )
        assert report_process.returncode == 0, report_process.stderr
        report_envelope = json.loads(report_process.stdout)
        report = report_envelope["result"]
        assert report["format"] == "overreach.analysis" and report["asOf"] == "2027-01-03"
        assert report["source"]["period"] == {"from": "2026-11-23", "to": "2027-01-03"}

        plan = {
            "format": "overreach.plan", "version": 2, "mode": "extend", "startDate": "2027-01-03",
            "routines": [
                {"id": "synthetic-strength-a", "name": "Synthetic Strength A", "exercises": ["Synthetic Squat"]},
                {"id": "synthetic-strength-b", "name": "Synthetic Strength B", "exercises": ["Synthetic Press"]},
            ],
            "blocks": [{"id": "synthetic-six-week-block", "focus": "strength", "weeks": 6,
                        "sessionsPerWeek": 2, "minSessionsPerWeek": 2, "maxSessionsPerWeek": 3,
                        "optionalRoutines": [], "routines": ["synthetic-strength-a", "synthetic-strength-b"]}],
        }
        schema_process = subprocess.run([executable, "schema", "--plan-version", "2"],
                                       capture_output=True, check=True, timeout=30)
        Draft202012Validator(json.loads(schema_process.stdout)).validate(plan)
        plan_path.write_text(json.dumps(plan), encoding="utf-8")
        evaluation_process = subprocess.run(
            [executable, "compare", "--input", str(context_path), "--candidate", str(plan_path)],
            capture_output=True, check=False, timeout=30,
        )
        assert evaluation_process.returncode == 0, evaluation_process.stderr
        evaluation = json.loads(evaluation_process.stdout)["result"]
        assert evaluation["canImport"]
        assert evaluation["proposed"]["blocks"][0]["id"] == "synthetic-six-week-block"

        plan["routines"][0]["exercises"] = ["Invented Exercise"]
        plan_path.write_text(json.dumps(plan), encoding="utf-8")
        rejected = subprocess.run(
            [executable, "compare", "--input", str(context_path), "--candidate", str(plan_path)],
            capture_output=True, check=False, timeout=30,
        )
        assert rejected.returncode == 4
        diagnostics = json.loads(rejected.stdout)["result"]["errors"]
        assert any(item["code"] == "unknownExercise" for item in diagnostics)


if __name__ == "__main__":
    main()
