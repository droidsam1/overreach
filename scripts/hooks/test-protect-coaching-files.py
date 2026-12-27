#!/usr/bin/env python3
"""Tests for the coaching manifest hook, run as Claude Code runs it: JSON on stdin."""

import json
from pathlib import Path
import subprocess
import sys
import shutil
import tempfile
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

    def test_the_manifest_of_another_checkout_is_denied(self):
        sibling = f"{ROOT.parent.as_posix()}/sibling-checkout"
        self.assertEqual(run("Write", file_path=f"{sibling}/{MANIFEST}").returncode, 2)
        self.assertEqual(run("Bash", command=f"cd {sibling} && echo x > {MANIFEST}").returncode, 2)

    def test_other_files_are_allowed(self):
        for path in ("docs/coaching/manifest.json", f"{FOLDER}/checks.json", "manifest.json"):
            with self.subTest(path=path):
                self.assertEqual(run("Write", file_path=path).returncode, 0)

    def test_generated_contexts_are_protected(self):
        context = f"{FOLDER}/contexts/example.json"
        sibling = ROOT.parent / "sibling-checkout" / context
        for path, cwd in ((context, ROOT), (str(sibling), ROOT / "docs"),
                          ("contexts/nested/example.json", ROOT / FOLDER)):
            for tool in ("Edit", "Write", "MultiEdit"):
                with self.subTest(path=path, tool=tool):
                    result = run(tool, cwd, file_path=path)
                    self.assertEqual(result.returncode, 2)
                    self.assertIn("build-benchmark-contexts.py", result.stderr)
        for command in (f"echo x > {context}", f"cp a.json {context}",
                        f"cd {FOLDER}/contexts && rm example.json"):
            with self.subTest(command=command):
                self.assertEqual(run("Bash", command=command).returncode, 2)

    def test_generator_and_unrelated_paths_are_allowed(self):
        for path in (f"{FOLDER}/availability/example.json", "docs/contexts/example.json",
                     "scripts/build-benchmark-contexts.py"):
            self.assertEqual(run("Write", file_path=path).returncode, 0)
        for command in ("py -3 scripts/build-benchmark-contexts.py",
                        "python3 scripts/build-benchmark-contexts.py",
                        f"cat {FOLDER}/contexts/example.json"):
            self.assertEqual(run("Bash", command=command).returncode, 0)

    def test_contexts_are_not_protected_without_generator(self):
        with tempfile.TemporaryDirectory() as directory:
            hooks = Path(directory) / "scripts/hooks"
            hooks.mkdir(parents=True)
            hook = hooks / HOOK.name
            shutil.copy(HOOK, hook)
            for path, expected in ((f"{FOLDER}/contexts/example.json", 0), (MANIFEST, 2)):
                event = {"tool_name": "Write", "tool_input": {"file_path": path}, "cwd": directory}
                result = subprocess.run([sys.executable, str(hook)], input=json.dumps(event),
                                        capture_output=True, text=True, check=False)
                self.assertEqual(result.returncode, expected)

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
            f"cp a.json {MANIFEST} 2>/dev/null",
            f"cp a.json {MANIFEST} 2>&1",
            f"install a.json {MANIFEST} 2>errors",
            f"cp /tmp/manifest.json {FOLDER}/ 2>/dev/null",
            f"cp -ft {FOLDER} /tmp/manifest.json",
            f"cp --target-directory {FOLDER} /tmp/manifest.json",
            f"echo x > {MANIFEST} # it's fine",
            f"ls # don't\nrm {MANIFEST}",
            f'echo "<<EOF"\nrm {MANIFEST}',
            f"echo $((1<<2))\nrm {MANIFEST}",
            f"{{ rm {MANIFEST}; }}",
            f"if true; then rm {MANIFEST}; fi",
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
            f"cat <<\\EOF > notes.md\nrm {MANIFEST}\nEOF",
            f"grep '>' {MANIFEST}",
            f'grep -c ">" {MANIFEST}',
            f"echo ok # > {MANIFEST}",
        ):
            with self.subTest(command=command):
                self.assertEqual(run("Bash", command=command).returncode, 0)

    def test_read_tool_is_allowed(self):
        self.assertEqual(run("Read", file_path=MANIFEST).returncode, 0)


if __name__ == "__main__":
    unittest.main()
