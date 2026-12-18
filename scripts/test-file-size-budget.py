#!/usr/bin/env python3
"""Exercise the file-size budget CLI in temporary repositories without network access."""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SOURCE = "Packages/Example/Sources/Example/Large.swift"
APP_SOURCE = "App/Sources/New.swift"
BUDGET = "scripts/file-size-budget.json"
SCRIPT = Path(__file__).with_name("file-size-budget.py")


class FileSizeBudgetTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.git("init", "--quiet")
        (self.root / "scripts").mkdir()
        shutil.copyfile(SCRIPT, self.root / "scripts" / SCRIPT.name)
        self.source(SOURCE, 510)
        self.budget({SOURCE: 510})
        self.commit_baseline()

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True, capture_output=True)

    def commit_baseline(self):
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Baseline")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")

    def source(self, path, lines):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(b"// line\r\n" * (lines - 1) + b"// final line")

    def budget(self, entries):
        (self.root / BUDGET).write_text(json.dumps(entries), encoding="utf-8")

    def run_script(self, mode="--check", expected=0):
        result = subprocess.run([sys.executable, f"scripts/{SCRIPT.name}", mode], cwd=self.root,
                                capture_output=True, text=True)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, expected, output)
        return output

    def test_existing_budget_and_new_file_at_limit(self):
        self.source(APP_SOURCE, 500)
        self.run_script()

    def test_budgeted_file_grows(self):
        self.source(SOURCE, 511)
        self.assertIn(f"{SOURCE}: 511 lines exceeds the 510-line limit", self.run_script(expected=1))

    def test_unlisted_source_exceeds_limit(self):
        self.source(APP_SOURCE, 501)
        self.assertIn(f"{APP_SOURCE}: 501 lines exceeds the 500-line limit", self.run_script(expected=1))

    def test_raised_budget_fails_even_when_source_fits(self):
        self.budget({SOURCE: 511})
        self.assertIn("budget increased from 510 to 511", self.run_script(expected=1))

    def test_new_budget_cannot_grandfather_a_file(self):
        self.source(APP_SOURCE, 501)
        self.budget({SOURCE: 510, APP_SOURCE: 501})
        self.assertIn("budget increased from 500 to 501", self.run_script(expected=1))

    def test_shrink_fails_with_command_and_regenerating_lowers_budget(self):
        self.source(SOURCE, 505)
        output = self.run_script(expected=1)
        self.assertIn(f"{SOURCE}: budget exceeds current file size (505 lines, budget 510)", output)
        self.assertIn("python3 scripts/file-size-budget.py --write", output)
        self.run_script("--write")
        self.assertEqual(json.loads((self.root / BUDGET).read_bytes()), {SOURCE: 505})
        self.assertEqual(self.run_script(), "")

    def test_deleted_budgeted_file_fails_with_command(self):
        (self.root / SOURCE).unlink()
        output = self.run_script(expected=1)
        self.assertIn(f"{SOURCE}: budget exceeds current file size (0 lines, budget 510)", output)
        self.assertIn("python3 scripts/file-size-budget.py --write", output)

    def test_write_removes_deleted_and_under_limit_entries_and_ignores_tests(self):
        self.source(SOURCE, 500)
        self.source("Packages/Example/Tests/LargeTests.swift", 600)
        self.source("App/Tests/LargeTests.swift", 600)
        self.run_script("--write")
        self.assertEqual(json.loads((self.root / BUDGET).read_bytes()), {})
        self.run_script()
        (self.root / SOURCE).unlink()
        self.budget({SOURCE: 510})
        self.assertIn("python3 scripts/file-size-budget.py --write", self.run_script(expected=1))
        self.run_script("--write")
        self.assertEqual(json.loads((self.root / BUDGET).read_bytes()), {})

    def test_initial_budget_compares_to_main_source_sizes(self):
        (self.root / BUDGET).unlink()
        self.commit_baseline()
        self.budget({SOURCE: 510})
        self.run_script()
        self.budget({SOURCE: 511})
        self.assertIn("budget increased from 510 to 511", self.run_script(expected=1))


if __name__ == "__main__":
    unittest.main()
