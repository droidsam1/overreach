"""Integration checks for generated coaching context protection."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
HOOK = ROOT / "scripts/hooks/protect-coaching-files.py"
GENERATOR = ROOT / "scripts/build-benchmark-contexts.py"


class CoachingContextProtectionTests(unittest.TestCase):
    def test_generated_files_can_be_written_by_generator_but_not_edited_directly(self):
        with tempfile.TemporaryDirectory() as directory:
            scripts = Path(directory) / "scripts"
            scripts.mkdir()
            generator = scripts / GENERATOR.name
            generator.write_bytes(GENERATOR.read_bytes())
            fixtures = scripts / "fixtures/coaching-benchmark"
            fixtures.mkdir(parents=True)
            subprocess.run([sys.executable, str(generator)], check=True)
            generated = next((fixtures / "contexts").glob("*.json"))
            event = {"tool_name": "Write", "tool_input": {"file_path": str(generated)}, "cwd": directory}
            result = subprocess.run([sys.executable, str(HOOK)], input=json.dumps(event),
                                    capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 2, result.stderr)
            event["tool_name"] = "Bash"
            event["tool_input"] = {"command": f"python3 {generator.as_posix()}"}
            result = subprocess.run([sys.executable, str(HOOK)], input=json.dumps(event),
                                    capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
