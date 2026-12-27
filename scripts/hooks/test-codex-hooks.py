#!/usr/bin/env python3
"""Offline tests for Codex events and the shared checks."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

HOOK = Path(__file__).resolve().with_name("codex-hooks.py")
MANIFEST = "scripts/fixtures/coaching-benchmark/manifest.json"


class CodexHooksTests(unittest.TestCase):
    def run_event(self, event, hook=HOOK):
        return subprocess.run([sys.executable, str(hook)], input=json.dumps(event),
                              capture_output=True, text=True, check=False)

    def test_patch_targets_and_bash(self):
        for command, expected in (
            (f"*** Begin Patch\n*** Update File: {MANIFEST}\n*** End Patch", 2),
            (f"*** Add File: other.json\n*** Move to: {MANIFEST}", 2),
            (f"*** Delete File: {MANIFEST}", 2),
            ("*** Update File: scripts/fixtures/coaching-benchmark/contexts/test.json", 2),
            ("*** Add File: docs/example.md\n+hello", 0),
        ):
            with self.subTest(command=command):
                result = self.run_event({"tool_name": "apply_patch", "tool_input": {"command": command}})
                self.assertEqual(result.returncode, expected, result.stderr)
        for command, expected in ((f"echo x > {MANIFEST}", 2), (f"cat {MANIFEST}", 0),
                                  ("echo x > scripts/fixtures/coaching-benchmark/contexts/test.json", 2),
                                  ("python3 scripts/build-benchmark-contexts.py", 0)):
            result = self.run_event({"tool_name": "Bash", "tool_input": {"command": command}})
            self.assertEqual(result.returncode, expected, result.stderr)

    def test_stop_failure_and_retry(self):
        with tempfile.TemporaryDirectory() as directory:
            scripts = Path(directory) / "scripts"
            hooks = scripts / "hooks"
            hooks.mkdir(parents=True)
            for name in ("codex-hooks.py", "protect-coaching-files.py", "check-on-stop.py"):
                shutil.copy(HOOK.with_name(name), hooks / name)
            (scripts / "check-local.py").write_text(
                "import sys\nassert sys.argv[1:] == ['--fast']\nprint('broken rule')\nsys.exit(1)\n",
                encoding="utf-8")
            event = {"hook_event_name": "Stop", "stop_hook_active": False}
            result = self.run_event(event, hooks / "codex-hooks.py")
            self.assertEqual(result.returncode, 2)
            self.assertIn("broken rule", result.stderr)
            event["stop_hook_active"] = True
            result = self.run_event(event, hooks / "codex-hooks.py")
            self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))


if __name__ == "__main__":
    unittest.main()
