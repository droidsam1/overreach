"""Send synthetic events through the Codex adapter. Never execute proposed commands."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


HOOKS = Path(__file__).resolve().parent
ROOT = HOOKS.parents[1]
MANIFEST = "scripts/fixtures/coaching-benchmark/manifest.json"


class CodexTests(unittest.TestCase):
    def invoke(self, event, expected, root=ROOT):
        hook = root / "scripts/hooks/codex-hooks.py"
        result = subprocess.run([sys.executable, hook], input=json.dumps(event), cwd=root,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, expected, result.stderr)
        return result.stderr

    def tool(self, tool, command, expected):
        event = {"hook_event_name": "PreToolUse", "tool_name": tool, "cwd": str(ROOT),
                 "tool_input": {"command": command}}
        return self.invoke(event, expected)

    def test_patch_targets_and_moves(self):
        for header in ("Add File", "Update File", "Delete File", "Move to"):
            patch = f"*** Begin Patch\n*** Update File: a\n*** {header}: {MANIFEST}\n*** End Patch"
            self.assertIn("manifest.json", self.tool("apply_patch", patch, 2))
        unrelated = f"*** Begin Patch\n*** Add File: a\n+*** Update File: {MANIFEST}\n*** End Patch"
        self.tool("apply_patch", unrelated, 0)

    def test_bash_reads_and_writes(self):
        self.tool("Bash", f"cat {MANIFEST}", 0)
        self.tool("Bash", f"echo hello > {MANIFEST}", 2)

    def test_generated_context_patch_and_generator(self):
        target = "scripts/fixtures/coaching-benchmark/contexts/example.json"
        patch = f"*** Begin Patch\n*** Add File: {target}\n+{{}}\n*** End Patch"
        self.assertIn("build-benchmark-contexts.py", self.tool("apply_patch", patch, 2))
        self.tool("Bash", f"cat {target}", 0)
        self.tool("Bash", "python3 scripts/build-benchmark-contexts.py", 0)

    def test_stop_failure_and_retry(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            hooks = root / "scripts/hooks"
            hooks.mkdir(parents=True)
            for name in ("codex-hooks.py", "check-on-stop.py"):
                shutil.copyfile(HOOKS / name, hooks / name)
            (root / "scripts/check-local.py").write_text(
                "import sys\nassert sys.argv[1:] == ['--fast']\nsys.exit('synthetic rule failure')\n",
                encoding="utf-8",
            )
            event = {"hook_event_name": "Stop", "cwd": directory, "stop_hook_active": False}
            self.assertIn("synthetic rule failure", self.invoke(event, 2, root))
            self.invoke({**event, "stop_hook_active": True}, 0, root)


if __name__ == "__main__":
    unittest.main()
