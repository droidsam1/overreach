"""Exercise the actual CLI with synthetic context and backup data."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile

from jsonschema import Draft202012Validator


def write_json(path, value):
    path.write_text(json.dumps(value), encoding="utf-8")


def main():
    executable = str(Path(sys.argv[1]).resolve())
    root = Path(__file__).resolve().parents[1]

    def run(*args, status=0, stdin=None):
        completed = subprocess.run(
            [executable, *map(str, args)], input=stdin, capture_output=True, check=False, timeout=30
        )
        assert completed.returncode == status, completed
        if status in (0, 4):
            assert not completed.stderr, completed
            assert len(completed.stdout.splitlines()) == 1, completed
            return json.loads(completed.stdout)
        assert not completed.stdout and completed.stderr, completed
        assert b"Synthetic" not in completed.stderr, completed

    capabilities = run("capabilities")
    for version in capabilities["planVersions"]:
        published = root / "docs" / "schemas" / f"overreach.plan.v{version}.schema.json"
        if version == 2:
            published = published.parent / "v2-routine-variants" / published.name
        assert run("schema", "--plan-version", version) == json.loads(published.read_text(encoding="utf-8"))

    with tempfile.TemporaryDirectory() as directory:
        folder = Path(directory)
        context_file = folder / "context.json"
        candidate = folder / "candidate.json"
        artifact = folder / "import.json"
        context = {
            "format": "overreach.context", "version": 1, "about": "Synthetic fixture",
            "generatedAt": "2027-01-04T12:00:00Z", "app": {"name": "Overreach"},
            "units": {"weight": "kg", "distance": "m", "duration": "s", "heartRate": "bpm", "hrv": "ms"},
            "period": {"from": "2026-12-01", "to": "2027-01-04"},
            "athlete": {"declaredBlocks": []}, "catalog": ["Synthetic Press"], "routines": [],
            "exercises": [{"name": "Synthetic Press", "equipment": "barbell", "primaryMuscles": ["chest"]}],
            "sessions": [], "exerciseTrends": [], "checkIns": [], "dailyMetrics": [], "runs": [],
        }
        write_json(context_file, context)
        options = ("--input", context_file)
        assert run("catalog", "--input", "-", stdin=context_file.read_bytes())["result"] == ["Synthetic Press"]
        report = run("report", *options)["result"]
        assert report["format"] == "overreach.analysis" and report["asOf"] == "2027-01-04"
        assert run("current", *options)["result"]["blocks"] == []

        plan = {
            "format": "overreach.plan", "version": 2, "mode": "extend", "startDate": report["asOf"],
            "routines": [{"id": "test-day", "name": "Synthetic Day", "exercises": ["Synthetic Typo"]}],
            "blocks": [{"id": "test-block", "focus": "strength", "weeks": 2, "routines": ["test-day"]}],
        }
        schema = Draft202012Validator(run("schema", "--plan-version", 2))
        schema.validate(plan)
        write_json(candidate, plan)
        evaluation = ("--candidate", candidate, *options)
        export = (*evaluation, "--output", artifact, "--plan-version", 2)
        rejected = run("simulate", *evaluation, status=4)["result"]
        assert rejected["readable"] and not rejected["canImport"]
        assert rejected["errors"][0]["code"] == "unknownExercise"
        run("export", *export, status=4)
        assert not artifact.exists()

        plan["routines"][0]["exercises"] = ["Synthetic Press"]
        plan["blocks"][0]["weekAdjustments"] = [{"week": 1, "routineVariants": [{
            "routine": "test-day", "reason": "returnAfterBreak", "exercises": [{
                "exercise": "Synthetic Press", "workingSets": 2, "reps": 5, "targetRPE": 6,
            }],
        }]}]
        schema.validate(plan)
        write_json(candidate, plan)
        accepted = run("compare", *evaluation)["result"]
        assert accepted["canImport"] and accepted["proposed"]["blocks"][0]["id"] == "test-block"
        assert run("validate", *evaluation)["result"] == accepted
        run("export", *evaluation, "--output", artifact, "--plan-version", 1, status=3)
        assert not artifact.exists()
        assert run("export", *export)["result"]["planVersion"] == 2
        assert artifact.read_bytes() == candidate.read_bytes()
        assert json.loads(artifact.read_bytes()) == plan
        assert run("validate", "--candidate", "-", *options, stdin=artifact.read_bytes())["result"] == accepted
        run("export", *export, status=5)
        assert artifact.read_bytes() == candidate.read_bytes()

        candidate.write_text("{", encoding="utf-8")
        assert not run("validate", *evaluation, status=4)["result"]["readable"]
        with candidate.open("wb") as stream:
            stream.truncate(capabilities["planLimitBytes"] + 1)
        run("validate", *evaluation, status=3)
        with context_file.open("wb") as stream:
            stream.truncate(capabilities["sourceLimitBytes"] + 1)
        run("report", *options, status=3)
        for catalog in ([], None):
            context["catalog"] = catalog
            write_json(context_file, context)
            run("validate", *evaluation, status=3)

        backup = {"formatVersion": 3, "createdAt": 820972800}
        write_json(context_file, backup)
        assert run("catalog", *options, "--source", "backup")["result"]
        assert run("report", *options, "--source", "backup")["source"] == "backupWithBundledCatalog"
        run("catalog", *options, status=3)


if __name__ == "__main__":
    main()
