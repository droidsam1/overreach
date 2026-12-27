"""Run repository rules on a disposable checkout of Git's active index."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def main():
    root = Path(git("rev-parse", "--show-toplevel"))
    env = dict(os.environ)
    env["GIT_DIR"] = git("rev-parse", "--absolute-git-dir")
    # Git can supply an alternate index, for example when committing selected paths.
    env["GIT_INDEX_FILE"] = str(Path(git("rev-parse", "--git-path", "index")).resolve())
    with tempfile.TemporaryDirectory(prefix="overreach-staged-") as directory:
        snapshot = Path(directory)
        subprocess.run(["git", "checkout-index", "--all", f"--prefix={snapshot.as_posix()}/"],
                       cwd=root, env=env, check=True)
        env["GIT_WORK_TREE"] = directory
        return subprocess.call([sys.executable, "-B", "scripts/check-repo.py"], cwd=snapshot, env=env)


if __name__ == "__main__":
    sys.exit(main())
