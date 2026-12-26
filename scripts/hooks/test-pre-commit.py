#!/usr/bin/env python3
"""Exercise the hook against staged and unstaged versions in a disposable repository."""
from pathlib import Path
import subprocess
import sys
import tempfile

HOOK = Path(__file__).resolve().with_name("pre-commit")


def main():
    with tempfile.TemporaryDirectory(prefix="overreach-hook-test-") as directory:
        root = Path(directory)

        def git(*args):
            return subprocess.check_output(["git", *args], cwd=root)

        git("init", "--quiet")
        scripts = root / "scripts"
        scripts.mkdir()
        (scripts / "check-repo.py").write_text(
            "from pathlib import Path\n"
            "import sys\n"
            "valid = Path('value.txt').read_text().strip() == 'valid'\n"
            "print('snapshot valid' if valid else 'invalid staged value')\n"
            "sys.exit(0 if valid else 1)\n", encoding="utf-8")
        value = root / "value.txt"
        value.write_text("valid\n", encoding="utf-8")
        git("add", "scripts/check-repo.py", "value.txt")

        def run_hook(expected):
            before = git("ls-files", "--stage")
            result = subprocess.run([sys.executable, str(HOOK)], cwd=root, capture_output=True, text=True)
            assert result.returncode == expected, (result.returncode, result.stdout, result.stderr)
            assert git("ls-files", "--stage") == before, "Hook changed the index"
            assert ("snapshot valid" if expected == 0 else "invalid staged value") in result.stdout

        run_hook(0)
        value.write_text("invalid\n", encoding="utf-8")
        run_hook(0)
        git("add", "value.txt")
        run_hook(1)
        value.write_text("valid\n", encoding="utf-8")
        run_hook(1)
        attributes = root / ".gitattributes"
        attributes.write_text("value.txt -text\n", encoding="utf-8")
        value.write_text("invalid\n", encoding="utf-8")
        git("add", ".gitattributes", "value.txt")
        executable = Path(sys.executable).as_posix()
        code = "import sys; sys.stdout.write(sys.stdin.read().replace('invalid', 'valid'))"
        git("config", "filter.test.smudge", f'"{executable}" -c "{code}"')
        attributes.write_text("value.txt filter=test\n", encoding="utf-8")
        run_hook(1)
        value.write_text("valid\n", encoding="utf-8")
        git("add", "value.txt")
        git("update-index", "--skip-worktree", "value.txt")
        value.unlink()
        run_hook(0)
    print("Pre-commit snapshot tests passed.")


if __name__ == "__main__":
    main()
