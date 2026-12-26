#!/usr/bin/env python3
"""Tests for scripts/device-checklist.py with synthetic issues."""
import contextlib
import importlib.util
import io
import json
import tempfile
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location("device_checklist", Path(__file__).with_name("device-checklist.py"))
checklist = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(checklist)


def issue(number, *minutes):
    items = "\n".join(f"- ({value} min) Do: Action {number}.{index}. Check: Result {number}.{index}."
                      for index, value in enumerate(minutes))
    return {"number": number, "body": f"Intro\n\n## Device check\n\n{items}\n\n## Notes\n\nNot an item.\n"}


class DeviceChecklistTests(unittest.TestCase):
    def test_numbers_items_by_issue_and_ignores_issues_without_a_section(self):
        output = checklist.build([issue(21, 2), {"number": 3, "body": None}, issue(11, 1, 3)])
        self.assertIn("(6 of 10 minutes)", output)
        self.assertIn("1. [#11, 1 min] Do: Action 11.0.\n   Check: Result 11.0.", output)
        self.assertIn("3. [#21, 2 min] Do: Action 21.0.", output)
        self.assertNotIn("#3,", output)

    def test_defers_a_whole_issue_that_does_not_fit(self):
        output = checklist.build([issue(1, 6), issue(2, 2, 3), issue(3, 4)])
        self.assertIn("(10 of 10 minutes)", output)
        self.assertNotIn("Action 2.", output)
        self.assertIn("- #2 (5 min)", output)

    def test_rejects_malformed_oversized_empty_and_repeated_sections(self):
        for body in ("## Device check\n- Open the app.", "## Device check\n- (11 min) Do: A. Check: B.",
                     "## Device check\n\n## Next", issue(1, 1)["body"] + "\n## Device check\n",
                     "### Device check", "## Device checks",
                     "## Device check\n- (1 min) Do: A. Check: B.\n---\n- (1 min) Do: C. Check: D.",
                     "## Device check:\n- (1 min) Do: A. Check: B."):
            with self.subTest(body=body), self.assertRaisesRegex(ValueError, "^#7: "):
                checklist.build([{"number": 7, "body": body}])

    def test_ignores_examples_comments_and_a_footer(self):
        body = ("```markdown\n## Device check\n- (9 min) Do: Example. Check: No.\n```\n"
                "## Device check\n<!-- note -->\n- (1 min) Do: Type <!-- or -->. Check: B.\n\n---\nFooter")
        self.assertEqual(checklist.parse_items(body), [(1, "Type <!-- or -->.", "B.")])

    def test_reads_an_issues_file_with_windows_newlines_and_selects_an_issue(self):
        issues = [issue(1, 10), issue(2, 5)]
        issues[1]["body"] = issues[1]["body"].replace("\n", "\r\n")
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "issues.json"
            path.write_text(json.dumps(issues), encoding="utf-8")
            with contextlib.redirect_stdout(io.StringIO()) as output:
                self.assertEqual(checklist.main(["--issues-file", str(path), "--issue", "2"]), 0)
            self.assertIn("(5 of 10 minutes)", output.getvalue())
            with contextlib.redirect_stderr(io.StringIO()) as errors:
                self.assertEqual(checklist.main(["--issues-file", str(path), "--issue", "9"]), 1)
            self.assertIn("#9", errors.getvalue())


if __name__ == "__main__":
    unittest.main()
