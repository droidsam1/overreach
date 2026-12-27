#!/usr/bin/env python3
"""Tests for the Stop hook, run as Claude Code runs it: JSON on stdin, with a fake check-local.py."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

HOOK = Path(__file__).with_name("check-on-stop.py")


class CheckOnStopTests(unittest.TestCase):
    def run_hook(self, status, *, active=False):
        """Run a copy of the hook next to a fake check that records its arguments and exits with `status`."""
        with tempfile.TemporaryDirectory() as directory:
            scripts = Path(directory) / "scripts"
            (scripts / "hooks").mkdir(parents=True)
            hook = shutil.copy(HOOK, scripts / "hooks")
            (scripts / "check-local.py").write_text(
                "import pathlib, subprocess, sys\n"
                "pathlib.Path(__file__).with_name('called').write_text(' '.join(sys.argv[1:]))\n"
                # Printed by a child process, as check-repo.py is: its encoding comes from the hook's environment.
                f"message = 'FAIL repository - broken rule → é' if {status} else 'PASS repository'\n"
                "subprocess.run([sys.executable, '-c', f'print({message!a})'], check=True)\n"
                f"sys.exit({status})\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                [sys.executable, str(hook)], input=json.dumps({"stop_hook_active": active}),
                capture_output=True, encoding="utf-8", check=False,
            )
            called = scripts / "called"
            return result, called.read_text() if called.exists() else None

    def test_success_is_silent(self):
        result, called = self.run_hook(0)
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))
        self.assertEqual(called, "--fast")

    def test_failure_returns_the_check_output(self):
        result, called = self.run_hook(1)
        self.assertEqual(result.returncode, 2)
        self.assertIn("FAIL repository - broken rule → é", result.stderr)
        self.assertIn("check-local.py --fast", result.stderr)
        self.assertEqual(called, "--fast")

    def test_active_retry_passes_without_running_the_checks(self):
        result, called = self.run_hook(1, active=True)
        self.assertEqual(result.returncode, 0)
        self.assertIsNone(called)


if __name__ == "__main__":
    unittest.main()
