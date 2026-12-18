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

    portable_fixtures = root / "docs" / "fixtures" / "plan-validation"
    catalog_snapshot = root / "docs" / "plan-exercise-catalog.json"
    assert run("exercise-catalog") == json.loads(catalog_snapshot.read_text(encoding="utf-8"))

    with tempfile.TemporaryDirectory() as directory:
        folder = Path(directory)
        fixture_expectations = {
            "valid-v1.json": True,
            "valid-v2.json": True,
            "invalid-unknown-exercise.json": False,
            "invalid-duplicate-id.json": False,
        }
        for filename, expected in fixture_expectations.items():
            source = portable_fixtures / filename
            output = folder / f"{filename}.overreach"
            result = run("package-plan", "--input", source, "--output", output, status=0 if expected else 4)
            assert result["ok"] is expected
            assert bool(result["issues"]) is (not expected)
            if expected:
                assert output.read_bytes()[:3] != b"\xef\xbb\xbf"
                first = output.read_bytes()
                second = folder / f"repeat-{filename}.overreach"
                run("package-plan", "--input", source, "--output", second)
                assert second.read_bytes() == first
                assert json.loads(first)["format"] == "overreach.plan"
            else:
                assert not output.exists()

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
        plan["blocks"][0]["sessionsPerWeek"] = 2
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
        availability = folder / "availability.json"
        week = {"weekStart": plan["startDate"], "strengthSlots": 1, "runSlots": 0}
        document = {"format": "overreach.availability", "version": 1, "weeks": [week]}
        write_json(availability, document)
        assert "strengthAvailability" not in {warning["code"] for warning in accepted["warnings"]}
        for command in ("simulate", "compare", "validate"):
            constrained = run(command, *evaluation, "--availability", availability)["result"]
            assert "strengthAvailability" in {warning["code"] for warning in constrained["warnings"]}
        run("current", *options, "--availability", availability, status=2)
        for weeks in ([week, week], [dict(week, weekStart="2027-02-29")],
                      [dict(week, runSlots=True)], [dict(week, strengthSlots=15)],
                      [dict(week, strengthSlots=1.5)], [dict(week, extra=0)]):
            write_json(availability, dict(document, weeks=weeks))
            run("validate", *evaluation, "--availability", availability, status=3)
        encoded = json.dumps(document)
        for malformed in (encoded[:-1] + ",}", encoded[:-1] + ",\r\n}",
                          encoded.replace('"runSlots": 0', '"runSlots": 14.00000000000000001')):
            availability.write_text(malformed, encoding="utf-8")
            run("validate", *evaluation, "--availability", availability, status=3)
        write_json(availability, document)
        run("export", *evaluation, "--output", artifact, "--plan-version", 1, status=3)
        assert not artifact.exists()
        assert run("export", *export, "--availability", availability)["result"]["planVersion"] == 2
        assert artifact.read_bytes() == candidate.read_bytes()
        assert json.loads(artifact.read_bytes()) == plan
        check_mcp(root / "scripts" / "overreach-mcp.py", executable, context_file, dict(context), plan, run)
        write_json(context_file, context)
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
        backup_plan = dict(plan, routines=[dict(plan["routines"][0], exercises=["Bench Press (Barbell)"])],
                           blocks=[dict(plan["blocks"][0], weekAdjustments=[])])
        write_json(candidate, backup_plan)
        result = run("validate", *evaluation, "--source", "backup", "--as-of", plan["startDate"],
                     "--availability", availability)["result"]
        assert "strengthAvailability" in {warning["code"] for warning in result["warnings"]}
        run("catalog", *options, status=3)



def check_mcp(script, executable, context_file, context, plan, run):
    def send(message):
        line = json.dumps(message).encode("utf-8") + b"\n"
        process.stdin.write(line)
        process.stdin.flush()

    def request(method, params=None, request_id=1):
        send({"jsonrpc": "2.0", "id": request_id, "method": method, "params": params or {}})
        response = json.loads(process.stdout.readline())
        assert response["jsonrpc"] == "2.0" and response["id"] == request_id, response
        return response

    def call(name, **args):
        return request("tools/call", {"name": name, "arguments": args})["result"]

    launch = [sys.executable, str(script), "--coach", executable, "--snapshot", str(context_file)]
    availability = context_file.with_name("availability.json")
    availability_args = ("--availability", str(availability))
    options = ("--input", context_file)
    candidate_file = context_file.with_name("candidate.json")
    context["sessions"] = [{
        "id": "test-session", "date": "2027-01-03", "startedAt": "2027-01-03T12:00:00Z",
        "name": "Training", "source": "manual", "notes": "PRIVATE_NOTE",
        "exercises": [{"exercise": "Synthetic Press", "notes": "PRIVATE_NOTE", "sets": [{"reps": 5, "weightKg": 40}]}],
    }]
    context["checkIns"] = [{"date": "2027-01-03", "isSick": False, "note": "PRIVATE_NOTE"}]
    context["apiKey"] = "PRIVATE_CREDENTIAL"
    context["gpsRoute"] = [{"latitude": 51.123456, "longitude": -0.123456}]
    write_json(context_file, context)
    expected_results = {
        "get_training_summary": run("report", *options),
        "get_current_plan": run("current", *options),
        "get_exercise_catalog": run("catalog", *options),
        "get_plan_schema": run("schema", "--plan-version", 2),
        "evaluate_plan": run("validate", *options, "--plan-version", 2, "--candidate", candidate_file, *availability_args),
    }
    with subprocess.Popen([*launch, *availability_args], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
        try:
            assert request("tools/list")["error"]["code"] == -32002
            assert request("ping", request_id="ping")["result"] == {}
            initialized = request("initialize", {"protocolVersion": "2025-11-25",
                                                 "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}})
            assert initialized["result"]["protocolVersion"] == "2025-11-25"
            assert initialized["result"]["capabilities"] == {"tools": {}}
            send({"jsonrpc": "2.0", "method": "notifications/initialized"})
            definitions = request("tools/list")["result"]["tools"]
            assert {item["name"] for item in definitions} == expected_results.keys()
            # Changing the file after initialization cannot switch the athlete in a running process.
            write_json(context_file, dict(context, catalog=["Other athlete"]))
            for definition in definitions:
                name = definition["name"]
                args = {"planVersion": 2} if name in ("get_plan_schema", "evaluate_plan") else {}
                if name == "evaluate_plan":
                    args["candidate"] = plan
                Draft202012Validator(definition["inputSchema"]).validate(args)
                assert definition["annotations"]["readOnlyHint"]
                result = call(name, **args)
                assert not result["isError"], result
                assert result["structuredContent"] == json.loads(result["content"][0]["text"]) == expected_results[name]
                Draft202012Validator(definition.get("outputSchema", {})).validate(result["structuredContent"])
                assert all(secret not in str(result) for secret in ("PRIVATE_", "51.123456", "Other athlete"))

            assert request("tools/call", {"name": "export_plan"})["error"]["code"] == -32602
            for extra in ("path", "snapshot", "command", "output"):
                args = {"name": "get_training_summary", "arguments": {extra: "../private.json"}}
                assert request("tools/call", args)["error"]["code"] == -32602
            assert request("tools/call", {"name": "evaluate_plan", "arguments": {"planVersion": True}})["error"]
            assert call("evaluate_plan", planVersion=2, candidate={})["isError"]
            oversized = call("evaluate_plan", planVersion=2, candidate={"padding": "x" * (1024 * 1024)})
            assert oversized == {"content": [{"type": "text", "text": "Could not evaluate the scoped input."}],
                                 "isError": True}
            process.stdin.write(b"{" + b"x" * (2 * 1024 * 1024) + b"\n")
            process.stdin.flush()
            assert json.loads(process.stdout.readline())["error"]["code"] == -32700
            assert request("ping")["result"] == {}
            process.stdin.close()
            assert process.wait(timeout=10) == 0
            assert not process.stderr.read()
        finally:
            if process.poll() is None:
                process.kill()

    # Older clients negotiate their version and use the text result.
    messages = [
        {"id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05"}},
        {"method": "notifications/initialized"},
        {"id": 2, "method": "tools/call", "params": {"name": "get_exercise_catalog"}},
    ]
    completed = subprocess.run(
        launch, input=b"".join(json.dumps(dict(message, jsonrpc="2.0")).encode() + b"\n" for message in messages),
        capture_output=True, timeout=30, check=True,
    )
    initialized, called = map(json.loads, completed.stdout.splitlines())
    assert initialized["result"]["protocolVersion"] == "2024-11-05"
    assert "structuredContent" not in called["result"]
    assert json.loads(called["result"]["content"][0]["text"])["result"] == ["Other athlete"]

    symlink = context_file.with_name("symlink.json")
    symlink.symlink_to(context_file)
    oversized = context_file.with_name("oversized.json")
    with oversized.open("wb") as stream:
        stream.truncate(32 * 1024 * 1024 + 1)
    backup = context_file.with_name("backup.json")
    write_json(backup, {"formatVersion": 3, "createdAt": 820972800})
    for path in (symlink, oversized, backup):
        failed = subprocess.run([*launch[:-1], str(path)], input=b"", capture_output=True, timeout=10)
        assert failed.returncode == 2 and not failed.stdout
        assert failed.stderr == b"Could not open the configured executable or context.\n"

if __name__ == "__main__":
    main()
