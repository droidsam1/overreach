#!/usr/bin/env python3
"""Tests for the coaching manifest hook, run as Claude Code runs it: JSON on stdin."""

import json
from pathlib import Path
import subprocess
import sys
import unittest

HOOK = Path(__file__).with_name("protect-coaching-files.py")
ROOT = HOOK.resolve().parents[2]
FOLDER = "scripts/fixtures/coaching-benchmark"
MANIFEST = f"{FOLDER}/manifest.json"


def run(tool, cwd=ROOT, **arguments):
    event = {"tool_name": tool, "tool_input": arguments, "cwd": str(cwd)}
    return subprocess.run(
        [sys.executable, str(HOOK)], input=json.dumps(event), capture_output=True, text=True, check=False,
    )


class ProtectCoachingFilesTests(unittest.TestCase):
    def test_edit_tools_are_denied_for_every_spelling_of_the_manifest(self):
        for tool in ("Edit", "Write", "MultiEdit"):
            for path, cwd in (
                (MANIFEST, ROOT),
                (str(ROOT / MANIFEST), ROOT / "docs"),
                ("manifest.json", ROOT / FOLDER),
                (f"../{MANIFEST}", ROOT / "docs"),
            ):
                with self.subTest(tool=tool, path=path):
                    result = run(tool, cwd, file_path=path)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn("protected", result.stderr)

    def test_other_files_are_allowed(self):
        for path in ("docs/coaching/manifest.json", f"{FOLDER}/checks.json", "manifest.json"):
            with self.subTest(path=path):
                self.assertEqual(run("Write", file_path=path).returncode, 0)

    def test_bash_writes_are_denied(self):
        absolute = (ROOT / MANIFEST).as_posix()
        for command in (
            f"echo x > {MANIFEST}",
            f"echo x >>{MANIFEST}",
            f'echo x >| "{absolute}"',
            f"echo x &> {MANIFEST}",
            f"cat a.json | tee -a {MANIFEST}",
            f"sed -i 's/1/2/' {MANIFEST}",
            f"sed -E --in-place=.bak 's/1/2/' {MANIFEST}",
            f"cp a.json {MANIFEST}",
            f"cp /tmp/manifest.json {FOLDER}/",
            f"cp -t {FOLDER} /tmp/manifest.json",
            f"mv {MANIFEST} old.json",
            f"rm -f {MANIFEST}",
            f"truncate -s 0 {MANIFEST}",
            f"dd if=a.json of={MANIFEST}",
            f"cd {FOLDER} && echo x > manifest.json",
            f"true\necho x > {MANIFEST}",
            f"cat <<'EOF' > {MANIFEST}\n{{}}\nEOF",
        ):
            with self.subTest(command=command):
                self.assertEqual(run("Bash", command=command).returncode, 2)

    def test_reads_are_allowed(self):
        for command in (
            f"cat {MANIFEST}",
            f"jq .runs < {MANIFEST} > runs.txt",
            f"sed -n 1p {MANIFEST}",
            f"cp {MANIFEST} copy.json",
            f"git diff -- {MANIFEST} 2>&1",
            f"echo 'write > {MANIFEST}'",
            f"cat <<'EOF' > notes.md\necho x > {MANIFEST}\nEOF",
        ):
            with self.subTest(command=command):
                self.assertEqual(run("Bash", command=command).returncode, 0)

    def test_read_tool_is_allowed(self):
        self.assertEqual(run("Read", file_path=MANIFEST).returncode, 0)


if __name__ == "__main__":
    unittest.main()
