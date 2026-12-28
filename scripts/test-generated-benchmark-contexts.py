"""Ensure committed coaching contexts and availability match the generator."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GENERATOR = ROOT / "scripts/build-benchmark-contexts.py"
FIXTURES = ROOT / "scripts/fixtures/coaching-benchmark"


class GeneratedContextsTests(unittest.TestCase):
    def test_committed_fixtures_match_generator(self):
        with tempfile.TemporaryDirectory() as directory:
            scripts = Path(directory) / "scripts"
            scripts.mkdir()
            generator = scripts / GENERATOR.name
            generator.write_bytes(GENERATOR.read_bytes())
            fixtures = scripts / "fixtures/coaching-benchmark"
            fixtures.mkdir(parents=True)
            subprocess.run([sys.executable, str(generator)], check=True)
            for section in ("contexts", "availability"):
                expected = {p.relative_to(fixtures / section): p.read_bytes()
                            for p in (fixtures / section).rglob("*.json")}
                actual = {p.relative_to(FIXTURES / section): p.read_bytes()
                          for p in (FIXTURES / section).rglob("*.json")}
                self.assertTrue(expected, f"No generated {section}")
                self.assertEqual(expected.keys(), actual.keys(), f"Different {section} files")
                for path, content in expected.items():
                    self.assertEqual(content, actual[path], f"Regenerate {section}/{path}")


if __name__ == "__main__":
    unittest.main()
