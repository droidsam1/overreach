#!/usr/bin/env python3
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from pr_checks import ACCESSIBILITY_JOB, APPLE_JOB, CI_JOBS, SCOPE_JOB
from review_record import render_review


def load(name):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


usage = load("session-usage")
watcher = load("watch-prs")
fit = load("fit-run-walk")
merger = load("merge-pr")
fix_tests = load("check-fix-tests")
claim_task = load("claim-task")
local_checks = load("check-local")
post_review = load("post-review")
ship_review = load("ship-review")
review_tier = load("review-tier")
EXAMPLES = Path(__file__).with_name("fixtures") / "run-walk"
NOW = "2026-11-25T12:00:00Z"


def record(kind, **payload):
    return {"type": kind, "timestamp": NOW, "payload": payload}


def token_stats(total, cached, output):
    return record("event_msg", type="token_count", info={"total_token_usage": {
        "input_tokens": total, "cached_input_tokens": cached, "output_tokens": output,
    }})


class SwiftBatchTests(unittest.TestCase):
    def test_local_repair_then_one_escalation_and_package_gate(self):
        batch = load("eval-swift-batch")
        tasks = json.loads(batch.FIXTURE.read_bytes())
        first, second = list(tasks)[:2]
        names = list(tasks)
        args = SimpleNamespace(ollama="test-model")
        answers = dict.fromkeys(names, "correct")
        initial = answers | {first: "wrong", second: "wrong"}
        repair = {first: "correct", second: "wrong"}
        audit = dict.fromkeys(names, "ACCEPT")
        with (
            tempfile.TemporaryDirectory() as directory,
            patch.object(batch, "local", side_effect=[(initial, 100), (repair, 30)]),
            patch.object(batch, "evaluate", side_effect=lambda task, code: "" if code == "correct" else "failed"),
            patch.object(batch, "luna", side_effect=[({second: "correct"}, 50), (audit, 20)]) as luna,
            patch.object(batch, "package_check", return_value=False),
            redirect_stdout(io.StringIO()),
        ):
            result = batch.replay(args, Path(directory))
        self.assertEqual(luna.call_count, 2)
        self.assertEqual(result["attempts"][2]["tasks"], [second])
        self.assertEqual(result["uncached"], 70)
        self.assertEqual(result["local"], 130)
        self.assertEqual(result["accepted"], [])
        self.assertIsNone(result["per_accepted"])

    def test_batch_fixture_matches_the_current_package(self):
        batch = load("eval-swift-batch")
        tasks = json.loads(batch.FIXTURE.read_bytes())
        for name, task in tasks.items():
            with self.subTest(name=name):
                source = (batch.ROOT / "Packages/OverreachCore/Sources" / task["file"]).read_text(encoding="utf-8")
                stub = task["sig"] + ' { fatalError() }'
                changed = batch.replace_function(source, task["sig"], stub)
                self.assertIn(stub, changed)
                self.assertEqual(source.count("{") - source.count("}"), changed.count("{") - changed.count("}"))
                self.assertTrue(task["tests"] and task["guard"])

    def test_swift_response_wrapper_keeps_function(self):
        batch = load("eval-swift-batch")
        code = "func example() -> Int { 42 }"
        self.assertEqual(batch.normalize("```swift\nimport Foundation\n" + code + "\n```"), code)


class ClaimWorktreeTests(unittest.TestCase):
    def test_batch_keeps_confirmed_claims_after_a_race_and_an_empty_queue(self):
        tasks = [SimpleNamespace(number=n, url=f"issue-{n}", row=f"row-{n}") for n in (41, 42, 43)]
        pulls = [{"number": n, "branch": f"branch-{n}"} for n in (101, 102, 103)]
        with (
            patch.object(sys, "argv", ["claim-task.py", "--next", "--worktree", "--batch", "3", "--wait", "0"]),
            patch.object(claim_task.claims, "repository", return_value=("owner", "repo")),
            patch.object(claim_task, "git", return_value=""),
            patch.object(claim_task.claims, "gh", return_value=[]),
            patch.object(claim_task, "stale_selector_files", return_value=[]),
            patch.object(claim_task, "ready_issues", return_value=tasks),
            patch.object(claim_task, "next_task", side_effect=[(task, []) for task in tasks] + [(None, [])]),
            patch.object(claim_task, "claim", side_effect=pulls),
            patch.object(claim_task, "claim_conflict", side_effect=[None, "older claim", None]),
            patch.object(claim_task, "withdraw") as withdraw,
            redirect_stdout(io.StringIO()) as output,
        ):
            self.assertEqual(claim_task.main(), 0)
        withdraw.assert_called_once_with("owner", "repo", pulls[1], "older claim")
        self.assertIn("CLAIMED #41 #101 branch-101", output.getvalue())
        self.assertIn("CLAIMED #43 #103 branch-103", output.getvalue())
        self.assertNotIn("CLAIMED #42", output.getvalue())

    def test_isolated_claim_preserves_checkout_and_pushes_from_main(self):
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            repo = directory / "checkout"
            repo.mkdir()
            remote = directory / "remote.git"

            def git(*args):
                return subprocess.check_output(["git", *args], cwd=repo, encoding="utf-8").strip()

            git("init", "--initial-branch=main")
            git("config", "user.name", "Overreach test")
            git("config", "user.email", "test@example.com")
            git("config", "commit.gpgsign", "false")
            git("init", "--bare", str(remote))
            git("remote", "add", "origin", str(remote))
            tracked = repo / "work.txt"
            tracked.write_text("base", encoding="utf-8")
            git("add", "work.txt")
            git("commit", "-m", "base")
            main = git("rev-parse", "HEAD")
            git("push", "origin", "main")
            git("switch", "-c", "unfinished")
            git("commit", "--allow-empty", "-m", "unfinished")
            current = git("rev-parse", "HEAD")
            tracked.write_text("staged", encoding="utf-8")
            git("add", "work.txt")
            tracked.write_text("unstaged", encoding="utf-8")
            (repo / "local.txt").touch()
            status = git("status", "--porcelain")
            args = SimpleNamespace(here=False, worktree=True, branch=None, title=None, trailer=[])

            run = subprocess.run

            def local_git(*args, **kwargs):
                return run(*args, **kwargs, env={**os.environ, "GIT_ALLOW_PROTOCOL": "file"})

            with patch.object(claim_task, "ROOT", repo), patch.object(
                claim_task, "gh_write", return_value={"number": 123}
            ) as draft, patch("builtins.print"), patch.object(subprocess, "run", side_effect=local_git):
                pull = claim_task.claim("owner", "repo", "https://github.com/owner/repo/issues/42", args, "42")

            self.assertEqual(pull["number"], 123)
            branch = pull["branch"]
            checkout, = directory.glob("overreach-42-*")
            self.assertEqual(git("-C", str(checkout), "rev-parse", "HEAD^"), main)
            self.assertEqual(git("-C", str(checkout), "branch", "--show-current"), branch)
            self.assertEqual(git("rev-parse", f"origin/{branch}"), git("rev-parse", branch))
            self.assertEqual(git("rev-parse", "HEAD"), current)
            self.assertEqual(git("status", "--porcelain"), status)
            self.assertEqual(draft.call_args.args[2]["head"], branch)
            self.assertTrue(draft.call_args.args[2]["draft"])
            git("worktree", "remove", str(checkout))


class LocalCheckProgressTests(unittest.TestCase):
    def test_long_check_reports_heartbeat_and_preserves_output(self):
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory)
            output = io.StringIO()
            command = [sys.executable, "-c", "import time; time.sleep(0.12); print('tests passed')"]
            with redirect_stdout(output):
                status = local_checks.run_check("slow-check", command, logs, heartbeat_seconds=0.03)

            report = output.getvalue()
            self.assertEqual(status, 0)
            self.assertIn("RUN slow-check - log:", report)
            self.assertIn("still running (", report)
            self.assertIn("PASS slow-check", report)
            self.assertIn("tests passed", (logs / "slow-check.log").read_text(encoding="utf-8"))

    def test_failed_check_keeps_exit_status_and_diagnostic(self):
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory)
            output = io.StringIO()
            command = [sys.executable, "-c", "import sys; print('error: synthetic failure'); sys.exit(3)"]
            with redirect_stdout(output):
                status = local_checks.run_check("failed-check", command, logs, heartbeat_seconds=0.03)

            self.assertEqual(status, 3)
            self.assertIn("FAIL failed-check (exit 3)", output.getvalue())
            self.assertIn("error: synthetic failure", output.getvalue())


class BuildVolumeTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.calls = []
        # The test folder is itself temporary: point the temp directory at a subfolder of it.
        self.temporary = self.root / "tmp"
        for patcher in (patch.object(local_checks, "VOLUME_USE", self.root / "use"),
                        patch.object(local_checks.tempfile, "gettempdir", return_value=str(self.temporary))):
            patcher.start()
            self.addCleanup(patcher.stop)

    def checkout(self, name):
        script = self.root / name / "scripts" / "check-local.py"
        script.parent.mkdir(parents=True, exist_ok=True)
        script.touch()
        return str(self.root / name)

    def volume(self, name, checkout=None, *, idle_hours=0, platform=sys.platform):
        created = datetime.now(timezone.utc) - timedelta(hours=idle_hours)
        labels = checkout and {local_checks.CHECKOUT_LABEL: checkout, local_checks.PLATFORM_LABEL: platform}
        return {"Name": f"overreach-{name}", "Labels": labels, "CreatedAt": created.strftime("%Y-%m-%dT%H:%M:%SZ")}

    def prune(self, volumes, in_use=(), keep=None):
        def docker(command, **_):
            self.calls.append(command[1:])
            output, status = "", 0
            if command[2] == "ls":
                output = "\n".join(volume["Name"] for volume in volumes)
            elif command[2] == "inspect":
                output = json.dumps([volume for volume in volumes if volume["Name"] in command[3:]])
            elif command[3] in in_use:
                status = 1
            return subprocess.CompletedProcess(command, status, output, "")

        with patch.object(local_checks.subprocess, "run", docker), redirect_stdout(io.StringIO()) as printed:
            local_checks.prune_build_volumes(keep=keep)
        removed = [call[2].removeprefix("overreach-") for call in self.calls if call[1] == "rm"]
        return removed, printed.getvalue()

    def test_removes_volumes_of_deleted_checkouts_even_when_recent(self):
        emptied = self.root / "emptied"
        emptied.mkdir()
        removed, printed = self.prune([
            self.volume("alive", self.checkout("alive")), self.volume("deleted", str(self.root / "deleted")),
            self.volume("emptied", str(emptied)),
        ])
        self.assertEqual(sorted(removed), ["deleted", "emptied"])
        self.assertIn("Removed 2 ", printed)

    def test_idle_limit_is_shorter_for_temporary_checkouts_and_covers_hand_made_volumes(self):
        removed, _ = self.prune([
            self.volume("fresh", self.checkout("fresh"), idle_hours=48),
            self.volume("stale", self.checkout("stale"), idle_hours=8 * 24),
            self.volume("review", self.checkout("tmp/review"), idle_hours=25),
            self.volume("manual-old", idle_hours=8 * 24),
            self.volume("manual-new", idle_hours=48),
        ])
        self.assertEqual(sorted(removed), ["manual-old", "review", "stale"])

    def test_keeps_only_the_most_recently_used_volumes(self):
        checkout = self.checkout("alive")
        volumes = [self.volume(f"v{hours}", checkout, idle_hours=hours) for hours in range(2, 14)]
        removed, _ = self.prune(volumes)
        self.assertEqual(removed, ["v12", "v13"])

    def test_this_runs_volume_counts_against_the_limit_and_is_kept(self):
        volumes = [self.volume(f"v{hours}", idle_hours=hours) for hours in range(2, 12)]
        removed, _ = self.prune([*volumes, self.volume("mine", idle_hours=999)], keep="overreach-mine")
        self.assertEqual(removed, ["v11"])

    def test_recorded_use_outlives_the_creation_time(self):
        local_checks.mark_used("overreach-used")
        removed, _ = self.prune([self.volume("used", idle_hours=30 * 24)])
        self.assertEqual(removed, [])

    def test_recently_used_volumes_stay_even_over_the_limit(self):
        removed, _ = self.prune([self.volume(f"v{number}") for number in range(15)])
        self.assertEqual(removed, [])

    def test_leaves_other_platforms_and_other_names_alone(self):
        foreign = self.volume("wsl", "/home/me/gone", idle_hours=999, platform="another")
        other = {**self.volume("x", idle_hours=999), "Name": "my_overreach-data"}
        removed, _ = self.prune([foreign, other])
        self.assertEqual(removed, [])

    def test_volume_in_use_is_left_alone_without_force(self):
        removed, printed = self.prune([self.volume("busy", idle_hours=999)], in_use={"overreach-busy"})
        self.assertEqual((removed, printed), (["busy"], ""))
        self.assertNotIn("--force", self.calls[-1])

    def test_no_volumes_means_nothing_to_inspect(self):
        self.prune([])
        self.assertEqual(len(self.calls), 1)

    def test_docker_failure_does_not_fail_the_check(self):
        timeout = subprocess.TimeoutExpired("docker", 60)
        with patch.object(local_checks.subprocess, "run", side_effect=timeout), \
                redirect_stdout(io.StringIO()) as printed:
            local_checks.prune_build_volumes()
        self.assertIn("WARN", printed.getvalue())

    def core(self, clean):
        with patch.object(local_checks.shutil, "which", lambda name: None if name == "swift" else name), \
                patch.object(local_checks, "docker_ready", return_value=True), \
                patch.object(local_checks, "prune_build_volumes"), \
                patch.object(local_checks.subprocess, "run") as run, \
                patch.object(local_checks, "run_check", return_value=0) as check:
            self.assertEqual(local_checks.core_tests(self.root, clean=clean), 0)
        return run, check.call_args.kwargs["env"]

    def test_build_volume_is_labelled_with_its_checkout(self):
        run, env = self.core(clean=False)
        command = run.call_args.args[0]
        self.assertEqual(command[:3], ["docker", "volume", "create"])
        self.assertIn(f"{local_checks.CHECKOUT_LABEL}={local_checks.ROOT}", command)
        self.assertEqual(command[-1], env["OVERREACH_SWIFT_BUILD_VOLUME"])
        self.assertTrue((local_checks.VOLUME_USE / command[-1]).is_file())

    def test_clean_run_creates_no_named_volume(self):
        run, env = self.core(clean=True)
        run.assert_not_called()
        self.assertEqual(env["OVERREACH_SWIFT_BUILD_CLEAN"], "1")


class SessionUsageTests(unittest.TestCase):
    def test_explicit_threads_sum_only_selected_conversations_and_reject_missing_logs(self):
        sessions = []
        for thread, cached in [("first", 3), ("second", 6), ("other", 100)]:
            session = usage.Session("codex", thread)
            session.thread = thread
            session.tokens.update(read=cached, input=2, output=1)
            sessions.append(session)
        orphan = usage.Session("codex", "child")
        orphan.thread = "missing"
        orphan.tokens.update(read=5, input=4, output=3)
        sessions.append(orphan)
        args = ["session-usage.py", "--thread", "first", "--thread", "second", "--thread", "first"]
        with patch.object(usage, "codex_sessions", return_value=sessions), patch.object(sys, "argv", args):
            with redirect_stdout(io.StringIO()) as output:
                usage.main()
            report = output.getvalue()
            self.assertNotIn("other", report)
            combined = next(line for line in report.splitlines() if line.startswith("Combined"))
            self.assertEqual(combined.split(), ["Combined", "9", "4", "2", "0"])
            with patch.object(sys, "argv", args + ["--thread", "missing"]), patch("sys.stderr", io.StringIO()):
                with self.assertRaises(SystemExit) as failure:
                    usage.main()
            self.assertEqual(failure.exception.code, 1)

    def test_grouping_excludes_copied_history_with_rewritten_timestamps(self):
        root = record("session_meta", id="chat", cwd="/overreach", timestamp=NOW)
        child = record("session_meta", id="child", cwd="/elsewhere", timestamp=NOW, source={
            "subagent": {"thread_spawn": {"parent_thread_id": "chat", "agent_path": "/root/worker"}},
        })
        monitor = record("response_item", type="custom_tool_call", input="gh run watch 123")
        fork = [
            child, root, monitor, record("turn_context", model="parent-model"), token_stats(10, 5, 1),
            record("event_msg", type="thread_settings_applied", thread_id="child"),
            record("turn_context", model="small-model"), token_stats(20, 15, 3), token_stats(20, 15, 3),
        ]
        with tempfile.TemporaryDirectory() as directory:
            directory = Path(directory)
            for name, records in {"root": [root, monitor, token_stats(10, 5, 1)], "child": fork}.items():
                path = directory / f"rollout-{name}.jsonl"
                path.write_text("\n".join(map(json.dumps, records)), encoding="utf-8")
            observed = usage.codex_sessions(directory, "overreach", datetime.min.replace(tzinfo=timezone.utc), "chat")
        agents = {s.agent: s for s in observed}
        self.assertEqual(agents["root"].ci_calls, 1)
        worker = agents["/root/worker"]
        self.assertEqual(worker.ci_calls, 0)
        self.assertEqual(worker.models, {"small-model"})
        self.assertEqual(worker.requests, 1)
        self.assertEqual(dict(worker.tokens), {"read": 15, "input": 5, "output": 3})


    def test_phase_deltas_exclude_duplicate_counts(self):
        records = [record("session_meta", id="chat", cwd="/overreach"), token_stats(10, 5, 1),
                   record("response_item", type="custom_tool_call", input="py scripts/merge-pr.py 1"),
                   token_stats(20, 12, 2), token_stats(20, 12, 2),
                   record("response_item", type="function_call", name="sleep"), token_stats(30, 20, 3),
                   record("response_item", type="custom_tool_call", input="py scripts/ci-failures.py 1"),
                   token_stats(42, 30, 7)]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "rollout-chat.jsonl"
            path.write_text("\n".join(map(json.dumps, records)), encoding="utf-8")
            session, = usage.codex_sessions(path.parent, "overreach", datetime.min.replace(tzinfo=timezone.utc))
        self.assertEqual(session.phases["waiting"], dict(read=15, input=5, output=2, calls=2))
        self.assertEqual(session.phases["repair"]["output"], 4)
        for key, total in session.tokens.items():
            self.assertEqual(sum(row[key] for row in session.phases.values()), total)


class QueueTests(unittest.TestCase):
    def setUp(self):
        self.pr = dict(number=7, state="OPEN", title="test", isDraft=False, isCrossRepository=False,
                       headRefOid="a" * 40, baseRefName="main", mergeStateStatus="CLEAN", mergeable="MERGEABLE",
                       statusCheckRollup=[dict(name=job, state="SUCCESS") for job in CI_JOBS])

    def test_queue_stops_at_first_failure(self):
        items = [f"{i}@" + "a" * 40 for i in range(1, 4)]
        with patch("sys.argv", ["merge-pr.py", "--queue", *items]), \
                patch.object(merger, "merge", side_effect=[None, SystemExit(1)]) as merge, self.assertRaises(SystemExit):
            merger.main()
        self.assertEqual([call.args[0] for call in merge.call_args_list], ["1", "2"])

    def test_refuse_unsafe_handoff(self):
        for changed in [dict(isDraft=True), dict(isCrossRepository=True), dict(baseRefName="other"),
                        dict(headRefOid="b" * 40), dict(mergeable="CONFLICTING"), dict(mergeStateStatus="BEHIND")]:
            with self.subTest(changed=changed), patch.object(merger, "view", return_value=self.pr | changed), \
                    patch.object(merger, "gh") as gh, self.assertRaises(SystemExit):
                merger.merge("7", 1, 10, "a" * 40)
            gh.assert_not_called()

    def test_recheck_new_head_before_merge(self):
        new = self.pr | dict(headRefOid="b" * 40)
        behind = self.pr | dict(mergeStateStatus="BEHIND")
        with patch.object(merger, "view", side_effect=[behind, behind, new | dict(statusCheckRollup=[]), new]), \
                patch.object(merger, "rebase", return_value="b" * 40) as update, patch("time.sleep"), \
                patch.object(merger, "gh", return_value=(0, "", "")) as gh, patch("builtins.print"), \
                patch.object(merger, "require_review") as review:
            merger.merge("7", 1, 10, "a" * 40, True)
        update.assert_called_once_with(behind)
        review.assert_called_once_with(new)
        gh.assert_called_once_with("pr", "merge", "7", "--squash", "--match-head-commit", "b" * 40, check=False)

    def test_rebase_keeps_owner_checkout_and_checks_before_push(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            remote = root / "remote.git"

            def git(*args):
                return subprocess.check_output(["git", *args], cwd=root, encoding="utf-8").strip()

            git("init", "--initial-branch=main")
            git("config", "user.name", "Test")
            git("config", "user.email", "test@example.com")
            git("config", "commit.gpgsign", "false")
            git("init", "--bare", str(remote))
            git("remote", "add", "origin", str(remote))
            (root / "scripts").mkdir()
            (root / "scripts/check-local.py").write_text("assert __import__('os').path.exists('base')")
            git("add", "scripts")
            git("commit", "-m", "start")
            git("branch", "feature")
            (root / "base").touch()
            git("add", "base")
            git("commit", "-m", "base")
            git("switch", "feature")
            (root / "feature").touch()
            git("add", "feature")
            git("commit", "-m", "feature")
            git("push", "origin", "main", "feature")
            old = git("rev-parse", "HEAD")
            (root / "feature").write_text("unfinished")
            run = subprocess.run
            env = dict(os.environ, GIT_COMMITTER_NAME="Test", GIT_COMMITTER_EMAIL="test@example.com",
                       GIT_ALLOW_PROTOCOL="file")

            def local_run(*args, **kwargs):
                return run(*args, **kwargs, env=env)

            with patch.object(merger, "ROOT", root), patch.object(subprocess, "run", side_effect=local_run):
                new = merger.rebase(dict(headRefName="feature", headRefOid=old, number=7))
            self.assertEqual(git("rev-parse", "HEAD"), old)
            self.assertEqual((root / "feature").read_text(), "unfinished")
            self.assertEqual(git("--git-dir", str(remote), "rev-parse", "feature"), new)
            self.assertEqual(git("--git-dir", str(remote), "rev-parse", "feature^"), git("rev-parse", "main"))


class ShipReviewTests(unittest.TestCase):
    def test_finish_posts_only_a_passing_record_for_the_assigned_sha(self):
        sha = "a" * 40
        finding = dict(severity="blocking", file="file.py", line=1, rule="rule", fix="fix")
        scenarios = [("pass", sha, [], 0), ("changes", sha, [finding], 3), ("pass", "b" * 40, [], None)]
        for verdict, head, findings, result in scenarios:
            with self.subTest(verdict=verdict, head=head), tempfile.TemporaryDirectory() as temp:
                folder = Path(temp) / "overreach-review-1-aaaaaaa-test"
                checkout = folder / "checkout"
                checkout.mkdir(parents=True)
                record = dict(format="overreach.review", version=1, headSha=head, reviewer="test",
                              verdict=verdict, findings=findings)
                (folder / "review.json").write_text(json.dumps(record), encoding="utf-8")
                with patch.object(ship_review, "run") as run, redirect_stdout(io.StringIO()):
                    if result is None:
                        with self.assertRaisesRegex(ValueError, "assigned SHA"):
                            ship_review.finish("1", sha, checkout)
                    else:
                        def remove_checkout(*args, **_):
                            if args[:3] == ("git", "worktree", "remove"):
                                checkout.rmdir()

                        run.side_effect = remove_checkout
                        self.assertEqual(ship_review.finish("1", sha, checkout), result)
                posts = [call for call in run.call_args_list if any("post-review.py" in arg for arg in call.args)]
                self.assertEqual(len(posts), int(result == 0))


class WatchTests(unittest.TestCase):
    def test_pinned_watch_rejects_replaced_head(self):
        data = dict(state="OPEN", number=1, headRefOid="b" * 40, statusCheckRollup=[])
        response = SimpleNamespace(returncode=0, stdout=json.dumps(data))
        with patch.object(subprocess, "run", return_value=response) as run:
            state, message = watcher.snapshot("1@" + "a" * 40, None, 10)
        self.assertEqual(run.call_args.args[0][:4], ["gh", "pr", "view", "1"])
        self.assertEqual(state, "failed")
        self.assertIn("head moved", message)
    def test_job_names_follow_ci_workflow(self):
        workflow = Path(__file__).resolve().parents[1] / ".github/workflows/ci.yml"
        jobs = {line.strip()[6:] for line in workflow.read_text(encoding="utf-8").splitlines()
                if line.startswith("    name: ")}
        self.assertEqual(CI_JOBS | {SCOPE_JOB}, jobs)

    def test_quick_check_alone_cannot_signal_green(self):
        quick = dict(name="Fixes add a regression test", status="COMPLETED", conclusion="SUCCESS")
        data = dict(state="OPEN", number=1, headRefOid="abc", statusCheckRollup=[quick],
                    isDraft=False, isCrossRepository=False, mergeable="MERGEABLE")
        response = SimpleNamespace(returncode=0, stdout=json.dumps(data))
        with patch.object(subprocess, "run", return_value=response):
            self.assertEqual(watcher.snapshot("1", None, 10)[0], "pending")
        with patch.object(merger, "view", return_value=data), patch("builtins.print"), self.assertRaises(SystemExit):
            merger.wait_for_checks("1", 1, -1)


    def test_pending_failed_and_successful_checks(self):
        def pr(*checks, state="OPEN"):
            return {"state": state, "statusCheckRollup": checks}

        success = {"name": "linux", "status": "COMPLETED", "conclusion": "SUCCESS"}
        waiting = {"name": "macos", "status": "QUEUED", "conclusion": ""}
        failure = {"context": "external", "state": "FAILURE"}
        self.assertEqual(watcher.summarize(pr())[0], "pending")
        self.assertEqual(watcher.summarize(pr(success, waiting))[0], "pending")
        self.assertEqual(watcher.summarize(pr(success, failure))[0], "failed")
        self.assertEqual(watcher.summarize(pr(success))[0], "passed")
        self.assertEqual(watcher.summarize(pr(state="MERGED"))[0], "passed")
        self.assertEqual(watcher.summarize(pr(state="CLOSED"))[0], "failed")



class RunWalkTests(unittest.TestCase):
    def analyze(self, name, **settings):
        return fit.analyze(fit.load(EXAMPLES / name), **settings)

    def test_garmin_splits_break_a_run_that_cadence_shows_as_continuous(self):
        longest = self.analyze("run-walk-run-laps.json")["longestContinuousMeters"]
        self.assertLess(longest["garminSummary"], 2_000)
        self.assertGreater(longest["cadence"], 3_000)
        self.assertGreater(longest["garminSplitsBridged"], 3_000)

    def test_segments_follow_the_switches_and_manual_laps_mark_them(self):
        result = self.analyze("run-walk-run-laps.json")
        moving = [s["kind"] for s in result["segmentsByCadence"] if s["seconds"] >= 60]
        self.assertEqual(moving, ["run", "walk", "walk", "run", "walk"])
        offsets = [m["offsetSeconds"] for m in result["manualLapSwitches"]]
        self.assertTrue(offsets and all(0 <= o <= 20 for o in offsets))

    def test_a_single_run_then_walk_agrees_across_sources(self):
        longest = self.analyze("run-then-walk-laps.json")["longestContinuousMeters"]
        self.assertAlmostEqual(longest["garminSummary"], longest["cadence"], delta=100)

    def test_walking_up_a_steep_climb_can_bridge_a_trail_run(self):
        run = {"kind": "run", "seconds": 300, "meters": 1_000, "gradePercent": 1}
        climb = {"kind": "walk", "seconds": 120, "meters": 150, "gradePercent": 18}
        self.assertEqual(fit.longest_run([run, climb, run], gap=10), 1_000)
        self.assertEqual(fit.longest_run([run, climb, run], gap=10, climb_grade=12), 2_150)


class MergePrTests(unittest.TestCase):
    def test_check_state(self):
        run = lambda status, conclusion=None: {"name": "ci", "status": status, "conclusion": conclusion}
        self.assertEqual(merger.check_state([]), ("pending", []))
        self.assertEqual(merger.check_state([run("COMPLETED", "SUCCESS"), {"context": "x", "state": "SUCCESS"}]),
                         ("passed", []))
        self.assertEqual(merger.check_state([run("IN_PROGRESS")]), ("pending", []))
        self.assertEqual(merger.check_state([run("IN_PROGRESS"), run("COMPLETED", "FAILURE")]), ("failed", ["ci"]))
        self.assertEqual(merger.check_state([{"context": "x", "state": "PENDING"}]), ("pending", []))


    def test_latest_check_supersedes_stale_results_within_its_workflow(self):
        older = {
            "name": "regression", "workflowName": "Fix tests", "status": "COMPLETED",
            "conclusion": "FAILURE", "startedAt": "2026-12-13T21:32:16Z",
        }
        newer = {**older, "conclusion": "SUCCESS", "startedAt": "2026-12-13T21:33:16Z"}
        self.assertEqual(merger.check_state([newer, older]), ("passed", []))
        self.assertEqual(merger.check_state([
            {**older, "conclusion": "SUCCESS"}, {**newer, "conclusion": "FAILURE"},
        ]), ("failed", ["regression"]))
        self.assertEqual(merger.check_state([
            {**older, "workflowName": "Another workflow"}, newer,
        ]), ("failed", ["regression"]))
        self.assertEqual(merger.check_state([
            older, {**newer, "status": "IN_PROGRESS", "conclusion": None},
        ]), ("pending", []))


class FixTestsTests(unittest.TestCase):
    def test_fix_title_and_test_paths(self):
        self.assertEqual(fix_tests.FIX.match("fix(today): x").group(1), "today")
        self.assertIsNone(fix_tests.FIX.match("feat(today): x"))
        self.assertTrue(fix_tests.is_test("Packages/OverreachCore/Tests/DomainTests/A.swift"))
        self.assertTrue(fix_tests.is_test("App/UITests/TrainFlowUITests.swift"))
        self.assertTrue(fix_tests.is_test("scripts/test-agent-tools.py"))
        self.assertFalse(fix_tests.is_test("Packages/OverreachCore/Sources/Domain/A.swift"))
        self.assertTrue(fix_tests.WAIVER.search("Body\nNo regression test: VoiceOver label only"))
        self.assertIsNone(fix_tests.WAIVER.search("No regression test:"))


class IndependentReviewTests(unittest.TestCase):
    def setUp(self):
        self.fixture_dir = Path(__file__).with_name("fixtures") / "review"
        self.record = json.loads((self.fixture_dir / "pass.json").read_text(encoding="utf-8"))

    def test_posts_markdown_and_round_trippable_marker(self):
        self.record["findings"][0]["fix"] = "Handle --> and <!-- overreach-review text."
        calls = []

        def run(args, **kwargs):
            calls.append((args, kwargs))
            return SimpleNamespace(stdout=json.dumps({"headRefOid": self.record["headSha"]}))

        post_review.post_review("123", self.record, run)
        self.assertEqual(calls[0][0], ["gh", "pr", "view", "123", "--json", "headRefOid"])
        self.assertEqual(calls[1][0], ["gh", "pr", "comment", "123", "--body-file", "-"])
        body = calls[1][1]["input"]
        self.assertIn("scripts/example.py:12", body)
        self.assertEqual(body.count("<!-- overreach-review "), 1)
        self.assertEqual(body.count("-->"), 1)
        marker = body.splitlines()[-1]
        self.assertEqual(json.loads(marker.removeprefix("<!-- overreach-review ").removesuffix(" -->")), self.record)

    def test_valid_changes_verdict_can_be_posted(self):
        self.record["findings"][0]["severity"] = "blocking"
        self.record["verdict"] = "changes"
        self.assertIn("Independent review: changes", render_review(self.record))

    def test_rejects_bad_record_before_looking_up_head(self):
        invalid = json.loads((self.fixture_dir / "invalid-verdict.json").read_text(encoding="utf-8"))
        with self.assertRaisesRegex(ValueError, "verdict must be changes"):
            post_review.post_review("123", invalid, lambda *args, **kwargs: self.fail("unexpected gh call"))

    def test_rejects_stale_head_without_posting(self):
        calls = []

        def run(args, **kwargs):
            calls.append(args)
            return SimpleNamespace(stdout=json.dumps({"headRefOid": "f" * 40}))

        with self.assertRaisesRegex(ValueError, "current PR head"):
            post_review.post_review("123", self.record, run)
        self.assertEqual(len(calls), 1)

    def test_validates_field_types(self):
        for field, value in (("version", True), ("headSha", "abc"), ("reviewer", ""), ("findings", {})):
            with self.subTest(field=field), self.assertRaises(ValueError):
                render_review({**self.record, field: value})
        self.record["findings"][0]["line"] = True
        with self.assertRaisesRegex(ValueError, "positive line"):
            render_review(self.record)


class MergeReviewTests(unittest.TestCase):
    def setUp(self):
        fixture = Path(__file__).with_name("fixtures") / "review" / "pass.json"
        self.record = json.loads(fixture.read_text(encoding="utf-8"))
        self.pr = dict(number=7, state="OPEN", title="test", isDraft=False, isCrossRepository=False,
                       headRefName="feature", headRefOid=self.record["headSha"], baseRefName="main",
                       mergeStateStatus="CLEAN", mergeable="MERGEABLE",
                       body="## What and why\nExplain the change.\n## How to test\nRun the test.",
                       statusCheckRollup=[dict(name=job, state="SUCCESS") for job in CI_JOBS])

    def comment(self, number=1, association="OWNER", record=None):
        return dict(id=number, author_association=association, body=render_review(record or self.record))

    def test_merge_requires_passing_review_in_both_modes(self):
        comment_pages = json.dumps([[], [self.comment()]])
        for expected in (None, self.pr["headRefOid"]):
            with self.subTest(queue=bool(expected)), patch.object(merger, "view", return_value=self.pr), \
                    patch.object(merger, "gh", side_effect=[(0, comment_pages, ""), (0, "", "")]) as gh, \
                    patch.object(merger, "clean_up"), patch("builtins.print"):
                merger.merge("7", 1, 10, expected)
                self.assertEqual(gh.call_args_list[0].args, (
                    "api", "--paginate", "--slurp", "repos/{owner}/{repo}/issues/7/comments",
                ))
                self.assertEqual(gh.call_args.args,
                                 ("pr", "merge", "7", "--squash", "--match-head-commit", self.pr["headRefOid"]))

    def test_refuses_missing_stale_untrusted_or_superseded_pass(self):
        stale = self.record | {"headSha": "f" * 40}
        changes = self.record | {
            "verdict": "changes",
            "findings": [self.record["findings"][0] | {"severity": "blocking"}],
        }
        crlf_changes = self.comment(2, record=changes)
        crlf_changes["body"] = crlf_changes["body"].replace("\n", "\r\n")
        for comments in ([], [self.comment(record=stale)], [self.comment(association="CONTRIBUTOR")],
                         [self.comment(2, record=changes), self.comment()], [crlf_changes, self.comment()]):
            for expected in (None, self.pr["headRefOid"]):
                with self.subTest(comments=comments, queue=bool(expected)), \
                        patch.object(merger, "view", return_value=self.pr), patch("builtins.print"), \
                        patch.object(merger, "gh", return_value=(0, json.dumps([comments]), "")) as gh, \
                        self.assertRaisesRegex(SystemExit, "passing independent review"):
                    merger.merge("7", 1, 10, expected)
                gh.assert_called_once()

    def test_required_jobs_must_succeed_before_merge(self):
        for conclusion in ("SKIPPED", "NEUTRAL"):
            checks = [dict(name=job, status="COMPLETED", conclusion=conclusion) for job in CI_JOBS]
            with self.subTest(conclusion=conclusion), patch("builtins.print"), \
                    patch.object(merger, "view", return_value=self.pr | {"statusCheckRollup": checks}), \
                    patch.object(merger, "gh") as gh, self.assertRaisesRegex(SystemExit, "failed checks"):
                merger.merge("7", 1, 10)
            gh.assert_not_called()

    def test_refuses_placeholder_and_empty_body_before_reading_comments(self):
        for body in ("", "## What and why\n<!-- Explain -->\n## How to test\nTest",
                     "## What and why\n<!-- Explain",
                     self.pr["body"] + "\nClaimed with `scripts/claim-task.py`. Work in progress."):
            with self.subTest(body=body), patch.object(merger, "gh") as gh, \
                    self.assertRaisesRegex(SystemExit, "complete the PR body"):
                merger.require_review(self.pr | {"body": body})
            gh.assert_not_called()


class SkippedJobTests(unittest.TestCase):
    SAFE = [dict(filename="docs/product.md")]
    NOT_UI = [dict(filename="Packages/OverreachCore/Sources/Domain/Workout.swift")]

    def data(self, skipped, scope="SUCCESS", changed=1):
        checks = [dict(name=job, status="COMPLETED", conclusion="SKIPPED" if job in skipped else "SUCCESS")
                  for job in CI_JOBS]
        if scope:
            checks.append(dict(name=SCOPE_JOB, status="COMPLETED", conclusion=scope))
        return dict(number=7, changedFiles=changed, statusCheckRollup=checks)

    def state(self, data, files):
        with patch.object(merger, "gh", return_value=(0, json.dumps([files]), "")):
            return merger.check_state(data["statusCheckRollup"], merger.skippable_jobs(data))[0]

    def test_accepts_skips_the_changed_files_allow(self):
        both = {APPLE_JOB, ACCESSIBILITY_JOB}
        self.assertEqual(self.state(self.data(both), self.SAFE), "passed")
        self.assertEqual(self.state(self.data({ACCESSIBILITY_JOB}), self.NOT_UI), "passed")
        self.assertEqual(self.state(self.data({APPLE_JOB}), self.NOT_UI), "failed")

    def test_old_name_of_a_rename_counts(self):
        files = [dict(filename="docs/old.md", previous_filename="App/Sources/RootView.swift")]
        self.assertEqual(self.state(self.data({APPLE_JOB}), files), "failed")

    def test_refuses_without_a_successful_scope_job(self):
        for scope in (None, "FAILURE", "CANCELLED", "SKIPPED"):
            with self.subTest(scope=scope):
                self.assertEqual(self.state(self.data({APPLE_JOB}, scope), self.SAFE), "failed")

    def test_refuses_when_the_file_list_is_unreadable_or_truncated(self):
        self.assertEqual(self.state(self.data({APPLE_JOB}, changed=2), self.SAFE), "failed")
        self.assertEqual(self.state(self.data({APPLE_JOB}, changed=3000), self.SAFE * 3000), "failed")
        self.assertEqual(self.state(self.data({APPLE_JOB}, changed=0), []), "failed")

    def test_failed_audit_is_reported_and_does_not_block(self):
        for conclusion in ("FAILURE", "CANCELLED", "TIMED_OUT", "SKIPPED"):
            checks = [dict(name=job, status="COMPLETED",
                           conclusion=conclusion if job == ACCESSIBILITY_JOB else "SUCCESS") for job in CI_JOBS]
            with self.subTest(conclusion=conclusion):
                advisory = []
                self.assertEqual(merger.check_state(checks, advisory=advisory), ("passed", []))
                self.assertEqual(advisory, [f"{ACCESSIBILITY_JOB} ({conclusion.lower()})"])

    def test_running_audit_is_still_awaited(self):
        checks = [dict(name=job, status="IN_PROGRESS" if job == ACCESSIBILITY_JOB else "COMPLETED",
                       conclusion="SUCCESS") for job in CI_JOBS]
        self.assertEqual(merger.check_state(checks), ("pending", []))

    def test_other_required_jobs_may_not_be_skipped(self):
        self.assertEqual(self.state(self.data({"Core tests (Linux)"}), self.SAFE), "failed")

    def test_reads_no_files_when_nothing_was_skipped(self):
        with patch.object(merger, "gh") as gh:
            self.assertEqual(merger.skippable_jobs(self.data(set())), set())
        gh.assert_not_called()


class ReviewTierTests(unittest.TestCase):
    def test_every_registered_pattern_covers_an_existing_path(self):
        root = Path(__file__).resolve().parents[1]
        for group, patterns in review_tier.OWNER_RULES.items():
            for pattern in patterns:
                with self.subTest(group=group, pattern=pattern):
                    self.assertTrue(any(root.glob(pattern)), pattern)
                    candidate = next(root.glob(pattern)).relative_to(root).as_posix()
                    with patch.object(review_tier, "git", side_effect=["base\n", candidate + "\0", ""]):
                        self.assertEqual(review_tier.review_tier("main"), ("owner", [candidate]))

    def test_agent_guardrails_require_owner_review(self):
        paths = (
            "AGENTS.md", "CODING_STANDARDS.md", ".agents/skills/ship-next/SKILL.md",
            ".claude/skills/review/SKILL.md", ".codex/config.toml",
            "scripts/hooks/pre-commit", "scripts/check-repo.py", "scripts/check-local.py",
        )
        for path in paths:
            with self.subTest(path=path):
                with patch.object(review_tier, "git", side_effect=["base\n", path + "\0", ""]):
                    self.assertEqual(review_tier.review_tier("main"), ("owner", [path]))

    def test_ordinary_document_remains_agent_tier(self):
        with patch.object(review_tier, "git", side_effect=["base\n", "docs/product.md\0", ""]):
            self.assertEqual(review_tier.review_tier("main"), ("agent", []))

    def test_committed_diff_classifies_rules_and_ignores_base_only_changes(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)

            def git(*args):
                return subprocess.check_output(["git", *args], cwd=root, encoding="utf-8")

            def write(path, content):
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(content, encoding="utf-8")

            git("init", "--initial-branch=main")
            git("config", "user.name", "Overreach test")
            git("config", "user.email", "test@example.com")
            git("config", "commit.gpgsign", "false")
            write("Rule.swift", 'let source = EvidenceReference(\n    key: "before", level: .limited)\n')
            write("Advice.swift", 'let text = "Go for a walk."\n')
            write("docs/evidence.md", "Register\n")
            rule_path = "Packages/OverreachCore/Sources/Analytics/DeloadAdvisor.swift"
            write(rule_path, "let shortSleepNights = 4\n")
            git("add", ".")
            git("commit", "-m", "base")
            git("switch", "-c", "change")
            write("Notes.md", "Routine notes\n")
            git("add", ".")
            git("commit", "-m", "routine change")
            with patch.object(review_tier, "git", git):
                self.assertEqual(review_tier.review_tier("main"), ("agent", []))
                write("Rule.swift", 'let source = EvidenceReference(\n    key: "after", level: .limited)\n')
                write("Advice.swift", 'let text = "See a clinician."\n')
                write(rule_path, "let shortSleepNights = 1\n")
                git("rm", "docs/evidence.md")
                git("add", ".")
                git("commit", "-m", "owner changes")
                expected = ["Advice.swift", rule_path, "Rule.swift", "docs/evidence.md"]
                self.assertEqual(review_tier.review_tier("main"), ("owner", expected))
                git("switch", "main")
                write(".github/workflows/base-only.yml", "name: Main\n")
                git("add", ".")
                git("commit", "-m", "unrelated main change")
                self.assertEqual(review_tier.review_tier("main", "change"), ("owner", expected))


if __name__ == "__main__":
    unittest.main()
