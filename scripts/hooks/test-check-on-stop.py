#!/usr/bin/env python3
"""Exercise the Stop hook in a scratch checkout with a fake check-local.py."""
import json
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


class FastChecks(unittest.TestCase):
    def test_fast_only_runs_line_endings_and_repository_rules(self):
        script = Path(__file__).resolve().parents[1] / "check-local.py"
        checks = runpy.run_path(str(script))
        with patch.object(sys, "argv", [str(script), "--fast"]), patch.object(subprocess, "run") as run:
            run.side_effect = [
                subprocess.CompletedProcess([], 0, stdout=b""),
                subprocess.CompletedProcess([], 1),
            ]
            self.assertEqual(checks["main"](), 1)
            self.assertEqual([call.args[0] for call in run.call_args_list], [
                ["git", "ls-files", "--eol", "-z"],
                [sys.executable, "scripts/check-repo.py"],
            ])


class StopTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.hook = self.root / "scripts/hooks/check-on-stop.py"
        self.hook.parent.mkdir(parents=True)
        shutil.copyfile(Path(__file__).with_name(self.hook.name), self.hook)
        self.marker = self.root / "checked"

    def run_hook(self, status, active=False):
        (self.root / "scripts/check-local.py").write_text(
            "import sys\n"
            "from pathlib import Path\n"
            "Path('checked').write_text(' '.join(sys.argv[1:]))\n"
            "print('check output')\n"
            "print('broken link in AGENTS.md', file=sys.stderr)\n"
            f"sys.exit({status})\n",
            encoding="utf-8",
        )
        return subprocess.run(
            [sys.executable, self.hook], cwd=self.hook.parent, text=True, capture_output=True,
            input=json.dumps({"stop_hook_active": active}),
        )

    def test_green_is_quiet(self):
        result = self.run_hook(0)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout + result.stderr, "")
        self.assertEqual(self.marker.read_text(), "--fast")

    def test_failure_reports_diagnostics_and_command(self):
        result = self.run_hook(1)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("check output", result.stderr)
        self.assertIn("broken link in AGENTS.md", result.stderr)
        self.assertIn("check-local.py --fast", result.stderr)

    def test_retry_skips_the_check(self):
        result = self.run_hook(1, active=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.marker.exists())


if __name__ == "__main__":
    unittest.main()
