#!/usr/bin/env python3
"""Exercise the local PreToolUse contract without executing any proposed command."""
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HOOK = Path(__file__).resolve().with_name("protect-coaching-files.py")
ROOT = HOOK.parents[2]
MANIFEST = "scripts/fixtures/coaching-benchmark/manifest.json"


class ProtectionTests(unittest.TestCase):
    def check(self, tool, denied, *, cwd=ROOT, **inputs):
        event = {"cwd": str(cwd), "tool_name": tool, "tool_input": inputs}
        result = subprocess.run([sys.executable, HOOK], input=json.dumps(event), text=True, capture_output=True)
        self.assertEqual(result.returncode, 2 if denied else 0, (inputs, result.stderr))
        if denied:
            self.assertIn("protected", result.stderr)
        else:
            self.assertEqual(result.stderr, "")

    def test_edit_targets(self):
        self.check("Edit", True, file_path=str(ROOT / MANIFEST))
        self.check("Write", True, file_path="./" + MANIFEST)
        self.check("MultiEdit", True, cwd=ROOT / "scripts", file_path="../" + MANIFEST)
        self.check("Write", False, file_path="manifest.json")
        self.check("Read", False, file_path=MANIFEST)

    def test_direct_writes(self):
        for command in [
            f'echo x >"{MANIFEST}"', f"cat >> {MANIFEST} <<'EOF'\nx\nEOF",
            f"echo x | tee -a '{MANIFEST}'", f"cp -f new.json {MANIFEST}",
            f"mv {MANIFEST} other.json", f"sed -i '' 's/a/b/' {MANIFEST}",
            f"pwd && rm -- {MANIFEST}", f"touch {MANIFEST}",
        ]:
            with self.subTest(command=command):
                self.check("Bash", True, command=command)

    def test_shell_comments_and_quoted_operators(self):
        self.check("Bash", True, command=f"echo ok # note\nrm {MANIFEST}")
        self.check("Bash", False, command=f"printf '%s' '>' {MANIFEST}")
        self.check("Bash", False, command=f'printf "%s" ">>" {MANIFEST}')
        self.check("Bash", False, command=f"echo ok # rm {MANIFEST}")

    def test_reads_and_unrelated_writes(self):
        for command in [
            f"cat {MANIFEST} > copy", f"cp {MANIFEST} copy", f"sed -n '1p' {MANIFEST}",
            f"echo 'rm {MANIFEST}'", f"wc -l < {MANIFEST}", "echo ok > manifest.json",
        ]:
            with self.subTest(command=command):
                self.check("Bash", False, command=command)

    def test_context_descendants_and_generator(self):
        context = "scripts/fixtures/coaching-benchmark/contexts/subdir/example.json"
        self.check("Write", True, file_path=context)
        self.check("Bash", True, command=f"echo sample > {context}")
        self.check("Bash", False, command="python3 scripts/build-benchmark-contexts.py")
        self.check("Edit", False, file_path=context.replace("contexts/", "contexts-old/"))

    def test_checkout_without_generator(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            hooks = root / "scripts/hooks"
            hooks.mkdir(parents=True)
            shutil.copyfile(HOOK, hooks / HOOK.name)
            target = "scripts/fixtures/coaching-benchmark/contexts/sample.json"
            event = {"cwd": directory, "tool_name": "Write", "tool_input": {"file_path": target}}
            result = subprocess.run([sys.executable, hooks / HOOK.name], input=json.dumps(event),
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
