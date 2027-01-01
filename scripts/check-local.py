#!/usr/bin/env python3
"""Run local Overreach checks for the changes since a branch diverged.

Also fails on CRLF working copies (fix with --fix-eol), warns when HEAD is far behind the base, checks that no other
PR claims this branch's task (scripts/check-task-claim.py) and stops early when Docker is needed but not running.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LINT_CONFIG = ".swiftlint.yml"
LINT_IMAGE = "ghcr.io/realm/swiftlint:0.57.0"
# Keep long check output in its log; surface progress every half minute.
CHECK_HEARTBEAT_SECONDS = 30
ERROR = re.compile(r"::error\b|\berror:|expectation failed|recorded an issue", re.I)
BEHIND_LIMIT = 10
# Labels on the Docker build volumes, so a later run can tell which checkout each one belongs to.
CHECKOUT_LABEL = "overreach.checkout"
PLATFORM_LABEL = "overreach.platform"
# Limits for build volumes whose checkout still exists and for `overreach-*` volumes made by hand, which have no
# label. All of them are SwiftPM caches: removing one only costs a cold build.
BUILD_VOLUME_PREFIX = "overreach-"
MAX_BUILD_VOLUMES = 10
MAX_IDLE_SECONDS = 7 * 24 * 3600
MAX_TEMPORARY_IDLE_SECONDS = 24 * 3600  # checkouts under the temp directory, such as review copies
# A volume used this recently may belong to a run that has not started its container yet.
RECENT_USE_SECONDS = 3600
# Docker does not record when a volume was last used, so each run touches a file named after its volume.
VOLUME_USE = Path.home() / ".cache" / "overreach" / "volume-use"
_docker_ready = None


def crlf_paths():
    """Tracked text files whose working copy has CRLF although the repository stores LF (.gitattributes)."""
    output = subprocess.run(["git", "ls-files", "--eol", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
    paths = []
    for entry in output.split(b"\0"):
        if b"\t" not in entry:
            continue
        info, path = entry.split(b"\t", 1)
        fields = info.split()
        if fields[:2] == [b"i/lf", b"w/crlf"] or (fields[:1] == [b"i/lf"] and b"w/mixed" in fields):
            paths.append(os.fsdecode(path))
    return paths


def line_endings(fix):
    """Older checkouts keep CRLF working copies after the switch to LF; edits and tests expect LF."""
    paths = crlf_paths()
    if not paths:
        return 0
    if fix:
        for path in paths:
            file = ROOT / path
            file.write_bytes(file.read_bytes().replace(b"\r\n", b"\n"))
        print(f"FIXED line endings - {len(paths)} files rewritten with LF", flush=True)
        return 0
    print(f"FAIL line-endings - {len(paths)} files have CRLF in this working copy (e.g. {paths[0]}). "
          "Run again with --fix-eol to rewrite them with LF; the content does not change.", flush=True)
    return 1


def behind(base):
    if base == "HEAD":
        return
    count = int(subprocess.check_output(["git", "rev-list", "--count", f"HEAD..{base}"], cwd=ROOT).decode())
    if count > BEHIND_LIMIT:
        print(f"WARN HEAD is {count} commits behind {base}. Rebase, or start new work from a fresh {base} "
              "(git fetch first).", flush=True)


def docker_ready(name, quiet=False):
    global _docker_ready
    if _docker_ready is None:
        try:
            result = subprocess.run(["docker", "info"], capture_output=True, timeout=30)
            _docker_ready = result.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            _docker_ready = False
    if not _docker_ready and not quiet:
        print(f"FAIL {name} - Docker is not running. Start Docker Desktop (or ask the user to) and run again; "
              "the Docker installation itself needs no debugging.", flush=True)
    return _docker_ready


def git_paths(*args):
    result = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, check=True)
    return set(os.fsdecode(path) for path in result.stdout.split(b"\0") if path)


def changes(base):
    common = subprocess.check_output(["git", "merge-base", base, "HEAD"], cwd=ROOT).decode().strip()
    tracked = git_paths("diff", "--name-only", "--no-renames", "-z", common, "--")
    return tracked | git_paths("ls-files", "--others", "--exclude-standard", "-z")


def is_swift_source(path):
    return path.endswith(".swift") and path.startswith(("App/Sources/", "Packages/"))


def affects_localization(path):
    return (
        path in {"scripts/check-localization.py", "App/Resources/Localizable.xcstrings", "App/Resources/InfoPlist.xcstrings"}
        or path.endswith(".swift") and path.startswith((
            "App/Sources/",
            "Packages/OverreachCore/Sources/Presentation/",
            "Packages/OverreachKit/Sources/DesignSystem/",
            "Packages/OverreachKit/Sources/Feature",
        ))
    )


def run_check(name, command, logs, *, cwd=ROOT, env=None, heartbeat_seconds=CHECK_HEARTBEAT_SECONDS):
    log = logs / (name + ".log")
    print(f"RUN {name} - log: {log}", flush=True)
    with log.open("wb") as output:
        try:
            child = subprocess.Popen(command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT)
            started = time.monotonic()
            next_heartbeat = started + heartbeat_seconds
            while True:
                try:
                    status = child.wait(timeout=max(0, next_heartbeat - time.monotonic()))
                    break
                except subprocess.TimeoutExpired:
                    now = time.monotonic()
                    elapsed = int(now - started)
                    print(f"RUN {name} - still running ({elapsed}s elapsed; log: {log})", flush=True)
                    intervals = int((now - started) / heartbeat_seconds) + 1
                    next_heartbeat = started + intervals * heartbeat_seconds
        except OSError as error:
            output.write(f"{error}\n".encode())
            status = 127
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    if status == 0:
        markers = ("tests passed", "strings translated", "rules hold", "new lint warnings")
        summary = next((line for line in reversed(lines) if any(marker in line for marker in markers)), "")
        if "Test run with" in summary:
            summary = summary[summary.index("Test run with"):]
        if name == "swiftlint":
            summary = f"{sum(line.startswith('::warning ') for line in lines)} warnings"
        print(f"PASS {name}" + (f" - {summary.strip()}" if summary else ""), flush=True)
    else:
        print(f"FAIL {name} (exit {status})")
        diagnostics = [line for line in lines if ERROR.search(line)]
        for line in dict.fromkeys((diagnostics or lines[-6:])[:6]):
            print(line[:400])
        print(f"Full log: {log}", flush=True)
    return status if status >= 0 else 128 - status


def lint(paths, logs, image, base):
    with tempfile.TemporaryDirectory(prefix="lint-", dir=logs) as directory:
        staging = Path(directory)
        configuration = [LINT_CONFIG] if (ROOT / LINT_CONFIG).is_file() else []
        for path in [*configuration, *paths]:
            destination = staging / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            # SwiftLint reads LF files in CI. Normalize working copies without touching the checkout.
            destination.write_text((ROOT / path).read_text(encoding="utf-8-sig"), encoding="utf-8", newline="\n")
        options = ["--quiet", "--no-cache", "--reporter", "github-actions-logging"]
        if shutil.which("swiftlint"):
            status = run_check("swiftlint", ["swiftlint", *options], logs, cwd=staging)
        elif not docker_ready("swiftlint", quiet=True):
            # Without SwiftLint or Docker only line length can be checked; CI runs the full rules.
            script = [sys.executable, "scripts/new-lint-warnings.py", "--line-length", "--base", base]
            status = run_check("line-length", script, logs)
            print("WARN swiftlint - not run: only line length on changed lines was checked; CI runs the full rules.")
            return status
        else:
            command = ["docker", "run", "--rm", "-v", f"{staging}:/src:ro", "-w", "/src", image, "swiftlint"]
            status = run_check("swiftlint", [*command, *options], logs)
    # Lines this branch changed must not add warnings; older warnings are only counted.
    script = [sys.executable, "scripts/new-lint-warnings.py", "--base", base, str(logs / "swiftlint.log")]
    return status or run_check("new-lint-warnings", script, logs)


def checkout_gone(path):
    try:
        return not (Path(path) / "scripts" / "check-local.py").is_file()
    except OSError:
        return False


def mark_used(volume):
    try:
        VOLUME_USE.mkdir(parents=True, exist_ok=True)
        (VOLUME_USE / volume).touch()
    except OSError:
        pass  # Then the volume's creation time counts as its last use.


def last_used(volume):
    times = []
    try:
        times.append((VOLUME_USE / volume["Name"]).stat().st_mtime)
    except OSError:
        pass
    try:
        times.append(datetime.fromisoformat(volume["CreatedAt"].replace("Z", "+00:00")).timestamp())
    except (KeyError, ValueError):
        pass
    return max(times, default=time.time())


def idle_limit(checkout):
    temporary = checkout and Path(checkout).resolve().is_relative_to(Path(tempfile.gettempdir()).resolve())
    return MAX_TEMPORARY_IDLE_SECONDS if temporary else MAX_IDLE_SECONDS


def prune_build_volumes(keep=None):
    """Remove build volumes that are orphaned, idle or over the limit. Best effort: it never fails the check.

    A volume goes when its checkout no longer exists, when it has been idle too long, or when MAX_BUILD_VOLUMES
    more recently used ones exist. `keep` is this run's volume. Labelled volumes of another platform are left
    alone (a path from WSL means nothing on Windows), and Docker refuses to remove a volume a container is using.
    """
    def docker(*args):
        return subprocess.run(["docker", *args], capture_output=True, encoding="utf-8", errors="replace", timeout=60)

    try:
        names = docker("volume", "ls", "--quiet", "--filter", f"name={BUILD_VOLUME_PREFIX}").stdout.split()
        names = [name for name in names if name.startswith(BUILD_VOLUME_PREFIX) and name != keep]
        if not names:
            return
        # A volume removed by a parallel run makes inspect fail, but it still describes the others.
        volumes = json.loads(docker("volume", "inspect", *names).stdout or "[]")
        allowed = MAX_BUILD_VOLUMES - (keep is not None)
        present = removed = 0
        for volume in sorted(volumes, key=last_used, reverse=True):
            labels = volume.get("Labels") or {}
            checkout = labels.get(CHECKOUT_LABEL)
            if checkout and labels.get(PLATFORM_LABEL) != sys.platform:
                continue
            if not (checkout and checkout_gone(checkout)):
                present += 1
                # Read again here: a parallel run may have started using it since the sort.
                idle = time.time() - last_used(volume)
                if idle < RECENT_USE_SECONDS or (present <= allowed and idle <= idle_limit(checkout)):
                    continue
            if docker("volume", "rm", volume["Name"]).returncode == 0:
                removed += 1
                (VOLUME_USE / volume["Name"]).unlink(missing_ok=True)
        if removed:
            print(f"Removed {removed} old Docker build volumes.", flush=True)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        print(f"WARN could not clean old Docker build volumes: {error}", flush=True)


def core_tests(logs, clean=False):
    if shutil.which("swift"):
        command = ["swift", "test", "--package-path", "Packages/OverreachCore"]
        if not clean:
            return run_check("core", command, logs)
        with tempfile.TemporaryDirectory(prefix="overreach-core-") as scratch:
            return run_check("core", [*command, "--scratch-path", scratch], logs)
    if not docker_ready("core"):
        return 1

    env = {**os.environ}
    volume = None
    if clean:
        prune_build_volumes()
        # An anonymous volume: `docker run --rm` removes it, even if this script is killed.
        env["OVERREACH_SWIFT_BUILD_CLEAN"] = "1"
    else:
        # Each checkout gets its own SwiftPM build products. Creating an existing volume changes nothing.
        checkout = hashlib.sha256(os.fsencode(ROOT)).hexdigest()[:12]
        volume = f"overreach-swift-build-{checkout}"
        # Marked before cleaning and creating, so that parallel runs leave it alone.
        mark_used(volume)
        prune_build_volumes(keep=volume)
        labels = [f"{CHECKOUT_LABEL}={ROOT}", f"{PLATFORM_LABEL}={sys.platform}"]
        options = [option for label in labels for option in ("--label", label)]
        subprocess.run(["docker", "volume", "create", *options, volume], check=True, stdout=subprocess.DEVNULL)
        env.pop("OVERREACH_SWIFT_BUILD_CLEAN", None)
        env["OVERREACH_SWIFT_BUILD_VOLUME"] = volume
    if os.name == "nt":
        shell = shutil.which("pwsh") or "powershell"
        command = [shell, "-NoProfile", "-File", str(ROOT / "scripts/test-core.ps1")]
    else:
        command = ["sh", "scripts/test-core.sh"]
    status = run_check("core", command, logs, env=env)
    if volume:
        mark_used(volume)
    return status


def configure_merge_drivers():
    """Repository-local git settings that .gitattributes refers to; shared by every worktree."""
    driver = f'"{Path(sys.executable).as_posix()}" scripts/merge-xcstrings.py %O %A %B'
    subprocess.run(["git", "config", "merge.xcstrings.name", "String Catalog merge per key"], cwd=ROOT, check=True)
    subprocess.run(["git", "config", "merge.xcstrings.driver", driver], cwd=ROOT, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", help="Base ref to compare against (origin/main, or HEAD if unavailable)")
    parser.add_argument("--lint-image", default=LINT_IMAGE, help="Docker image to use when SwiftLint is unavailable locally")
    parser.add_argument("--fix-eol", action="store_true", help="Rewrite CRLF working copies of tracked files with LF")
    parser.add_argument("--clean-core", action="store_true", help="Run Core tests with temporary build products")
    parser.add_argument("--fast", action="store_true", help="Only check line endings and repository rules")
    args = parser.parse_args()
    if args.fast:
        logs = Path(tempfile.mkdtemp(prefix="overreach-check-"))
        statuses = [line_endings(args.fix_eol),
                    run_check("repository", [sys.executable, "scripts/check-repo.py"], logs)]
        return next((status for status in statuses if status != 0), 0)
    configure_merge_drivers()

    base = args.base
    if base is None:
        exists = subprocess.run(
            ["git", "rev-parse", "--verify", "--quiet", "origin/main"], cwd=ROOT, stdout=subprocess.DEVNULL
        ).returncode == 0
        base = "origin/main" if exists else "HEAD"
    paths = changes(base)
    lint_candidates = paths
    if LINT_CONFIG in paths:
        lint_candidates = git_paths("ls-files", "--cached", "--others", "--exclude-standard", "-z")
    lint_paths = sorted(path for path in lint_candidates if is_swift_source(path) and (ROOT / path).is_file())
    translation_check = any(affects_localization(path) for path in paths)
    core_check = any(path.startswith("Packages/OverreachCore/") or path in {
        "scripts/test-core.sh", "scripts/test-core.ps1",
    } for path in paths)
    apple_check = any(path.startswith(("App/", "Packages/OverreachKit/")) for path in paths)

    logs = Path(tempfile.mkdtemp(prefix="overreach-check-"))
    print(f"Base: {base} | {len(paths)} changed paths | Logs: {logs}", flush=True)
    behind(base)
    statuses = [line_endings(args.fix_eol), run_check("repository", [sys.executable, "scripts/check-repo.py"], logs)]
    budget_check = [sys.executable, "scripts/file-size-budget.py", "--check"]
    statuses.append(run_check("file-size-budget", budget_check, logs))
    if any(path.startswith("scripts/") and path.endswith(".py") or path.startswith(
            "scripts/fixtures/coaching-benchmark/") for path in paths):
        statuses.append(run_check("script-tests", [sys.executable, "scripts/run-script-tests.py"], logs))
    if paths & {"scripts/file-size-budget.py", "scripts/test-file-size-budget.py"}:
        statuses.append(run_check("file-size-budget-tests", [sys.executable, "scripts/test-file-size-budget.py"], logs))
    if paths & {"scripts/priority_queue.py", "scripts/claim-task.py", "scripts/check-task-claim.py",
                "scripts/test-priority-queue.py"}:
        statuses.append(run_check("priority-queue", [sys.executable, "scripts/test-priority-queue.py"], logs))
    if paths & {"scripts/device-checklist.py", "scripts/test-device-checklist.py"}:
        statuses.append(run_check("device-checklist", [sys.executable, "scripts/test-device-checklist.py"], logs))
    agent_tool_paths = {
        "scripts/check-local.py", "scripts/pr_checks.py", "scripts/session-usage.py", "scripts/watch-prs.py",
        "scripts/test-agent-tools.py", "scripts/fit-run-walk.py", "scripts/merge-pr.py",
        "scripts/check-fix-tests.py", "scripts/eval-swift-batch.py", "scripts/ci_scope.py", "scripts/fixtures/swift-batch.json",
    }
    if paths & agent_tool_paths or any(
            p.startswith("scripts/fixtures/run-walk/") for p in paths):
        statuses.append(run_check("agent-tools", [sys.executable, "scripts/test-agent-tools.py"], logs))
    if paths & {"scripts/hooks/pre-commit", "scripts/hooks/test-pre-commit.py"}:
        statuses.append(run_check("pre-commit-hook", [sys.executable, "scripts/hooks/test-pre-commit.py"], logs))
    if paths & {".claude/settings.json", "scripts/hooks/protect-coaching-files.py",
                "scripts/hooks/test-protect-coaching-files.py"}:
        statuses.append(run_check("hooks", [sys.executable, "scripts/hooks/test-protect-coaching-files.py"], logs))
    if paths & {".codex/hooks.json", "scripts/hooks/codex-hooks.py", "scripts/hooks/test-codex-hooks.py"}:
        statuses.append(run_check("codex-hooks", [sys.executable, "scripts/hooks/test-codex-hooks.py"], logs))
    if paths & {".claude/settings.json", "scripts/hooks/check-on-stop.py", "scripts/hooks/test-check-on-stop.py"}:
        statuses.append(run_check("stop-hook", [sys.executable, "scripts/hooks/test-check-on-stop.py"], logs))
    fix_tests = [sys.executable, "scripts/check-fix-tests.py", "--base", base]
    statuses.append(subprocess.run(fix_tests, cwd=ROOT).returncode)
    # Its own PASS/WARN/FAIL lines: another agent working on the same task stops this one early.
    statuses.append(subprocess.run([sys.executable, "scripts/check-task-claim.py"], cwd=ROOT).returncode)
    if translation_check:
        statuses.append(run_check("localization", [sys.executable, "scripts/check-localization.py"], logs))
    if lint_paths:
        statuses.append(lint(lint_paths, logs, args.lint_image, base))
    if core_check or args.clean_core:
        statuses.append(core_tests(logs, clean=args.clean_core))
    if apple_check:
        print("Apple package tests and the iOS simulator build run in CI.")
    return next((status for status in statuses if status != 0), 0)


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as error:
        sys.exit(error.stderr.decode(errors="replace").strip() if error.stderr else str(error))
    except OSError as error:
        sys.exit(str(error))
