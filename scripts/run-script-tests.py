"""Run discovered Python script tests, except those requiring the built coaching CLI."""

from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
# These run with the built overreach-coach executable in the Linux CI job.
CLI_TESTS = frozenset({
    "scripts/test-benchmark-checks.py",
    "scripts/test-coach-cli.py",
    "scripts/test-coaching-benchmark.py",
})


def main():
    tests = sorted(path for path in (ROOT / "scripts").rglob("test-*.py") if path.is_file())
    failures = []
    for path in tests:
        name = path.relative_to(ROOT).as_posix()
        if name in CLI_TESTS:
            print(f"SKIP {name} (requires coaching CLI)", flush=True)
            continue
        print(f"RUN {name}", flush=True)
        if subprocess.run([sys.executable, str(path)], cwd=ROOT, check=False).returncode:
            failures.append(name)
    if failures:
        print("Failed: " + ", ".join(failures), file=sys.stderr)
        return 1
    print(f"Passed {len(tests) - len(CLI_TESTS)} script tests.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
