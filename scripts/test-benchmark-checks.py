"""Offline checks for the benchmark manifest, fixtures and computed scenario facts."""

import json
from pathlib import Path
import re
import subprocess
import sys
import unittest


ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "scripts" / "fixtures" / "coaching-benchmark"
SCENARIOS = {"incomplete-catalog", "two-day-lifter", "optional-sessions"}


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


if __name__ == "__main__":
    EXECUTABLE = str(Path(sys.argv.pop(1)).resolve())
    unittest.main()
