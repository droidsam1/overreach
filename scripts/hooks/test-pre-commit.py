"""Exercise the actual hook using an isolated Git index and a minimal repository rule."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


HOOKS = Path(__file__).resolve().parent
RULE = """
from pathlib import Path
import subprocess
import sys
if subprocess.check_output(["git", "ls-files", "policy"], text=True).strip() != "policy":
    sys.exit("staged path missing")
if Path("policy").read_text() != "valid":
    sys.exit("invalid staged policy")
"""


class StagedTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name) / "test checkout"
        hooks = self.root / "scripts/hooks"
        hooks.mkdir(parents=True)
        for name in ("pre-commit", "check-staged.py"):
            shutil.copy2(HOOKS / name, hooks)
        (self.root / "scripts/check-repo.py").write_text(RULE, encoding="utf-8")
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.git("init", "--quiet")
        self.git("config", "core.autocrlf", "false")
        self.policy = self.root / "policy"

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, env=self.env)

    def check(self, staged, working, *, alternate=False):
        if alternate:
            self.env["GIT_INDEX_FILE"] = ".git/alternate-index"
        self.policy.write_text(staged, encoding="utf-8")
        self.git("add", "--all")
        before = self.git("ls-files", "--stage")
        self.policy.write_text(working, encoding="utf-8")
        shell = shutil.which("sh")
        if not shell and os.name == "nt":
            shell = str(Path(shutil.which("git")).parents[1] / "bin/sh.exe")
        result = subprocess.run([shell, "scripts/hooks/pre-commit"], cwd=self.root, env=self.env,
                                text=True, capture_output=True)
        self.assertEqual(self.git("ls-files", "--stage"), before)
        self.assertEqual(self.policy.read_text(), working)
        return result

    def test_valid_snapshot_ignores_unstaged_error(self):
        result = self.check("valid", "bad")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_invalid_staged_content_blocks_commit(self):
        result = self.check("bad", "bad")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("invalid staged policy", result.stderr)

    def test_unstaged_fix_does_not_hide_error_in_active_index(self):
        result = self.check("bad", "valid", alternate=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("invalid staged policy", result.stderr)


if __name__ == "__main__":
    unittest.main()
