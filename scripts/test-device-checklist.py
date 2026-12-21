#!/usr/bin/env python3
"""Offline contract checks for device-checklist.py."""

import importlib.util
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("device-checklist.py")
SPEC = importlib.util.spec_from_file_location("device_checklist", SCRIPT)
module = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(module)


class DeviceChecklistTests(unittest.TestCase):
    def test_extracts_steps_sorts_issues_and_caps_at_ten_minutes(self):
        issues = [
            {"number": 21, "body": "## Device check\n- Action: Log a first set one-handed. | Observe: Record time and hesitation. | Minutes: 6"},
            {"number": 11, "body": "## Device check\n- Action: Re-sign with the same bundle ID. | Observe: Confirm the saved workout remains. | Minutes: 6"},
            {"number": 90, "body": "No device check"},
        ]
        rows = module.checklist(issues)
        self.assertEqual([row[0] for row in rows], [11])
        self.assertLessEqual(sum(row[3] for row in rows), module.MAX_MINUTES)

    def test_skips_closed_and_pull_requests(self):
        issues = [
            {"number": 1, "state": "closed", "body": "## Device check\n- Action: A. | Observe: B. | Minutes: 1"},
            {"number": 2, "pull_request": {}, "body": "## Device check\n- Action: A. | Observe: B. | Minutes: 1"},
            {"number": 3, "pull_request": None, "body": "## Device check\n- Action: A. | Observe: B. | Minutes: 1"},
        ]
        self.assertEqual(len(module.checklist(issues)), 1)

    def test_checked_in_synthetic_example_generates_all_four_steps(self):
        fixture = SCRIPT.parent / "fixtures" / "device-check-issues.json"
        result = subprocess.run([sys.executable, str(SCRIPT), str(fixture)], capture_output=True, text=True, check=True)
        self.assertEqual(result.stdout.count(". [ ] Issue #"), 5)
        self.assertIn("10 minutes maximum", result.stdout)

    def test_documented_actions_match_fixture_and_fit_budget(self):
        fixture_path = SCRIPT.parent / "fixtures" / "device-check-issues.json"
        fixture_rows = module.checklist(module.load_issues(fixture_path))
        docs_path = SCRIPT.parents[1] / "docs" / "design" / "device-checklist.md"
        docs = docs_path.read_text(encoding="utf-8")
        documented_rows = []
        for issue_number, heading in ((11, "## Ready to paste into #11"), (21, "## Ready to paste into #21")):
            section = docs[docs.index(heading):]
            fenced = re.search(r"```markdown\n(.*?)```", section, flags=re.DOTALL).group(1)
            body = fenced
            documented_rows.extend(module.checklist([{"number": issue_number, "body": body}]))
        self.assertEqual(fixture_rows, documented_rows)
        self.assertEqual(len(fixture_rows), 5)
        self.assertEqual(sum(row[3] for row in fixture_rows), 10)

    def test_loads_bom_prefixed_powershell_json(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "issues.json"
            body = "## Device check\n- Action: A. | Observe: B. | Minutes: 1"
            path.write_bytes(bytes((0xEF, 0xBB, 0xBF)) + json.dumps([{"number": 1, "body": body}]).encode())
            self.assertEqual(len(module.checklist(module.load_issues(path))), 1)

    def test_form_sample_covers_all_statuses_and_additional_origins(self):
        fixtures = SCRIPT.parent / "fixtures"
        sample = json.loads((fixtures / "device-check-report-sample.json").read_text(encoding="utf-8"))
        statuses = {step["status"] for step in sample["steps"]}
        self.assertEqual(statuses, {"Pass", "Fail", "Unsure / not run"})
        self.assertTrue(all(step["origin"].startswith("#") and step["note"] for step in sample["steps"]))
        form = (SCRIPT.parents[1] / ".github" / "ISSUE_TEMPLATE" / "device-check.yml").read_text(encoding="utf-8")
        for field in ("resign_result", "backup_result", "reinstall_result", "health_signing_result", "first_set_result", "additional_steps"):
            self.assertIn(f"id: {field}", form)
        for status in statuses:
            self.assertIn(f"- {status}", form)

    def test_rejects_malformed_action(self):
        with self.assertRaises(ValueError):
            module.checklist([{"number": 1, "body": "## Device check\n- Action: A. | Minutes: 2"}])


if __name__ == "__main__":
    unittest.main()
