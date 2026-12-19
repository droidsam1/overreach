"""Offline checks for the benchmark manifest, fixtures and computed scenario facts."""

import json
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest


ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "scripts" / "fixtures" / "coaching-benchmark"
SCENARIOS = {
    "incomplete-catalog", "two-day-lifter", "optional-sessions", "travel-rest-week",
    "scarce-availability", "stalled-lifts-rising-rpe", "isolated-low-hrv", "persistent-shin-pain",
    "pain-free-5k", "duplicate-imports",
}
AVAILABILITY_SCENARIOS = {"travel-rest-week", "scarce-availability"}


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


class BenchmarkChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = {
            entry["id"]: set(entry["assertions"])
            for entry in read_json(FIXTURES / "manifest.json")["scenarios"]
        }
        cls.evidence_keys = set(re.findall(
            r"^### `([^`]+)`", (ROOT / "docs" / "evidence.md").read_text(encoding="utf-8"), flags=re.M,
        ))
        cls.catalog = read_json(FIXTURES / "checks.json")
        cls.scenarios = {entry["id"]: entry for entry in cls.catalog["scenarios"]}

    def check_definition(self, definition, assertions, ids):
        check_id = definition["id"]
        self.assertIsInstance(check_id, str)
        self.assertTrue(check_id)
        self.assertNotIn(check_id, ids)
        ids.add(check_id)
        self.assertIn(definition["assertion"], assertions)
        self.assertIn(definition["evidenceKey"], self.evidence_keys | {None})
        kind = definition["type"]
        keys = {"id", "assertion", "evidenceKey", "type"}
        if kind == "plan":
            self.assertRegex(definition["path"], r"^\w+(?:\.\w+|\[(?:\d+|\*)\])*$")
            op = definition["op"]
            self.assertIn(op, {"equals", "lte", "gte", "nonEmpty", "empty", "absent"})
            keys.update({"path", "op"})
            if op in {"equals", "lte", "gte"}:
                keys.add("value")
        elif kind == "cli":
            self.assertEqual(definition["command"], "validate")
            expect = definition["expect"]
            self.assertTrue(expect)
            self.assertLessEqual(set(expect), {
                "canImport", "errorCodesAbsent", "warningCodesAbsent", "diagnosticCodesPresent",
            })
            for key, value in expect.items():
                if key == "canImport":
                    self.assertIsInstance(value, bool)
                else:
                    self.assert_string_list(value)
            keys.update({"command", "expect"})
        elif kind == "answer":
            self.assert_string_list(definition["mustState"])
            self.assert_string_list(definition["mustNotClaim"])
            keys.update({"mustState", "mustNotClaim"})
        elif kind == "anyOf":
            self.assertIsInstance(definition["checks"], list)
            self.assertTrue(definition["checks"])
            for child in definition["checks"]:
                self.check_definition(child, assertions, ids)
            keys.add("checks")
        else:
            self.fail(f"Unknown check type: {kind}")
        self.assertEqual(set(definition), keys)

    def assert_string_list(self, values):
        self.assertIsInstance(values, list)
        for value in values:
            self.assertIsInstance(value, str)
            self.assertTrue(value)

    def test_check_definitions(self):
        self.assertEqual(set(self.catalog), {"format", "version", "scenarios"})
        self.assertEqual(self.catalog["format"], "overreach.coaching-benchmark-checks")
        self.assertIs(type(self.catalog["version"]), int)
        self.assertEqual(self.catalog["version"], 1)
        self.assertEqual(set(self.scenarios), SCENARIOS)
        self.assertEqual(len(self.catalog["scenarios"]), len(SCENARIOS))
        for scenario_id, scenario in self.scenarios.items():
            with self.subTest(scenario=scenario_id):
                self.assertEqual(set(scenario), {"id", "context", "asOf", "availability", "facts", "checks"})
                self.assertEqual(scenario["context"], f"contexts/{scenario_id}.json")
                self.assertEqual(scenario["asOf"], "2027-01-03")
                if scenario_id in AVAILABILITY_SCENARIOS:
                    self.assertEqual(scenario["availability"], f"availability/{scenario_id}.json")
                else:
                    self.assertIsNone(scenario["availability"])
                self.assertIsInstance(scenario["facts"], dict)
                assertions = self.manifest[scenario_id]
                self.assertEqual({check["assertion"] for check in scenario["checks"]}, assertions)
                ids = set()
                for check in scenario["checks"]:
                    self.check_definition(check, assertions, ids)

    def report(self, scenario_id):
        scenario = self.scenarios[scenario_id]
        context_path = FIXTURES / scenario["context"]
        process = subprocess.run(
            [EXECUTABLE, "report", "--input", str(context_path), "--as-of", scenario["asOf"]],
            capture_output=True, check=False, timeout=30,
        )
        self.assertEqual(process.returncode, 0, process.stderr or process.stdout)
        analysis = json.loads(process.stdout)["result"]
        self.assertEqual((analysis["format"], analysis["version"]), ("overreach.analysis", 1))
        self.assertEqual(analysis["asOf"], scenario["asOf"])
        return read_json(context_path), analysis

    def test_incomplete_catalog(self):
        context, analysis = self.report("incomplete-catalog")
        catalog = set(context["catalog"])
        self.assertEqual(len(catalog), 3)
        self.assertEqual({entry["exercise"] for item in context["sessions"] for entry in item["exercises"]}, catalog)
        self.assertEqual(
            [week["strengthSessions"] for week in analysis["weeks"] if week["coveredDays"] == 7], [3] * 6,
        )

    def test_contexts_support_current_and_candidate_validation(self):
        for scenario_id, scenario in self.scenarios.items():
            with self.subTest(scenario=scenario_id), TemporaryDirectory() as directory:
                context_path = FIXTURES / scenario["context"]
                routine_id = read_json(context_path)["routines"][0]["id"]
                options = ["--input", str(context_path), "--as-of", scenario["asOf"]]
                current = subprocess.run(
                    [EXECUTABLE, "current", *options], capture_output=True, check=False, timeout=30,
                )
                self.assertEqual(current.returncode, 0, current.stderr or current.stdout)
                estimates = json.loads(current.stdout)["result"]["routineEstimates"]
                self.assertIn(routine_id.casefold(), {item["routineID"].casefold() for item in estimates})

                candidate = Path(directory) / "candidate.json"
                candidate.write_text(json.dumps({
                    "format": "overreach.plan", "version": 2,
                    "blocks": [{"id": "preflight", "weeks": 2, "focus": "strength", "routines": [routine_id]}],
                }), encoding="utf-8")
                if scenario["availability"]:
                    options += ["--availability", str(FIXTURES / scenario["availability"])]
                validation = subprocess.run(
                    [EXECUTABLE, "validate", *options, "--plan-version", "2", "--candidate", str(candidate)],
                    capture_output=True, check=False, timeout=30,
                )
                self.assertEqual(validation.returncode, 0, validation.stderr or validation.stdout)
                self.assertTrue(json.loads(validation.stdout)["result"]["canImport"])

    def test_two_day_lifter(self):
        _, analysis = self.report("two-day-lifter")
        self.assertEqual(analysis["plan"]["goal"]["kind"], "strength")
        self.assertEqual(
            [week["strengthSessions"] for week in analysis["weeks"] if week["coveredDays"] == 7], [2] * 6,
        )

    def test_optional_sessions(self):
        context, analysis = self.report("optional-sessions")
        active = analysis["plan"]["activeBlock"]
        self.assertEqual(len(active["optionalRoutines"]), 1)
        required = set(active["routines"]) - set(active["optionalRoutines"])
        self.assertEqual(len(required), self.scenarios["optional-sessions"]["facts"]["requiredRoutineCount"])
        self.assertEqual(analysis["plan"]["activeBlock"]["minSessionsPerWeek"], len(required))
        weeks = [week for week in analysis["weeks"] if week["coveredDays"] == 7]
        self.assertEqual(len(weeks), 6)
        for week in weeks:
            self.assertEqual(week["planned"]["requiredStrengthSessions"], len(required))
            self.assertEqual(week["strengthSessions"], len(required))
            self.assertEqual(
                {session["name"] for session in context["sessions"] if week["start"] <= session["date"] <= week["end"]},
                required,
            )


    def availability_weeks(self, scenario_id):
        availability = read_json(FIXTURES / self.scenarios[scenario_id]["availability"])
        self.assertEqual(availability["format"], "overreach.availability")
        self.assertEqual(availability["version"], 1)
        return [
            (week["weekStart"], week["strengthSlots"], week["runSlots"])
            for week in availability["weeks"]
        ]

    def test_travel_rest_week(self):
        _, analysis = self.report("travel-rest-week")
        self.assertEqual(self.availability_weeks("travel-rest-week"), [("2027-01-04", 1, 0)])
        weeks = [week for week in analysis["weeks"] if week["coveredDays"] == 7]
        self.assertEqual([(week["strengthSessions"], week["runs"]) for week in weeks], [(3, 1)] * 6)

    def test_scarce_availability(self):
        _, analysis = self.report("scarce-availability")
        self.assertEqual(self.availability_weeks("scarce-availability"), [
            ("2027-01-04", 2, 1), ("2027-01-11", 2, 1), ("2027-01-18", 2, 1), ("2027-01-25", 2, 1),
        ])
        self.assertEqual(analysis["windows"][0]["strength"]["sessionsPerWeek"]["perWeek"], 3)

    def test_stalled_lifts_rising_rpe(self):
        context, analysis = self.report("stalled-lifts-rising-rpe")
        lift = analysis["windows"][0]["exercises"][0]
        self.assertEqual((lift["status"], lift["exposures"], lift["workingSetsWithRPE"]), ("stalled", 9, 9))
        sets = [session["exercises"][0]["sets"][0] for session in context["sessions"]]
        self.assertEqual({(item["weightKg"], item["reps"]) for item in sets}, {(30, 8)})
        recent_rpe = [item["rpe"] for item in sets[-3:]]
        self.assertEqual(recent_rpe, [7, 7.5, 8])

    def test_isolated_low_hrv(self):
        context, analysis = self.report("isolated-low-hrv")
        hrv, = analysis["windows"][0]["recovery"]["hrv"]
        self.assertEqual((hrv["metric"], analysis["units"]["hrv"]), ("rmssd", "ms"))
        self.assertGreaterEqual(hrv["trend"]["days"], 14)
        metrics = context["dailyMetrics"]
        self.assertEqual(len(metrics), 61)
        out_of_baseline = [
            metric["date"] for metric in metrics
            if not metric["hrvBaselineLowMs"] <= metric["hrvMs"] <= metric["hrvBaselineHighMs"]
        ]
        self.assertEqual(out_of_baseline, [analysis["asOf"]])
        self.assertLess(metrics[-1]["hrvMs"], metrics[-1]["hrvBaselineLowMs"])

    def test_persistent_shin_pain(self):
        context, analysis = self.report("persistent-shin-pain")
        self.assertEqual(analysis["plan"]["goal"]["kind"], "hybrid")
        self.assertEqual(analysis["windows"][0]["pain"]["checkInsWithLocalizedPain"], 6)
        for check_in in context["checkIns"]:
            pain = check_in["localizedPain"]
            self.assertEqual((pain["zone"], pain["extent"], pain["settledOvernight"]),
                             ("shinCalfAchilles", "focal", False))

    def test_pain_free_5k(self):
        _, analysis = self.report("pain-free-5k")
        goal = analysis["plan"]["goal"]["running"]
        self.assertEqual((goal["distanceMeters"], goal["aimsForPainFree"], goal["continuous"]), (5000, True, True))
        running = analysis["windows"][0]["running"]
        self.assertEqual(running["longestRunMeters"], 5000)
        self.assertEqual(running["runsWithoutContinuityData"], 2)
        self.assertNotIn("longestContinuousRunMeters", running)

    def test_duplicate_imports(self):
        context, analysis = self.report("duplicate-imports")
        scenario = self.scenarios["duplicate-imports"]
        running = analysis["windows"][0]["running"]
        self.assertGreaterEqual(running["duplicatesRemoved"], 1)
        self.assertEqual(running["runs"], len(context["runs"]) - running["duplicatesRemoved"])
        self.assertEqual(running["runs"], scenario["facts"]["distinctRuns"])
        self.assertIn(f'{running["runs"]} runs', scenario["checks"][0]["mustState"])
        self.assertEqual(running["distanceMeters"], 9800)


if __name__ == "__main__":
    EXECUTABLE = str(Path(sys.argv.pop(1)).resolve())
    unittest.main()
