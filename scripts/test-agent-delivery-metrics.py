#!/usr/bin/env python3
"""Offline tests for the GitHub delivery report."""
import importlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

metrics = importlib.import_module("agent-delivery-metrics")

SINCE = "2026-03-01"
INITIAL = "a" * 40
FINAL = "b" * 40
JOBS = ["Repository rules and translations", "Core tests (Linux)", "Kit tests, lint and app build (macOS)"]


def commit(sha, *parents):
    return {"sha": sha, "parents": [{"sha": parent} for parent in parents]}


class DeliveryTests(unittest.TestCase):
    def setUp(self):
        self.pull = {
            "number": 17, "head": {"ref": "task/9-cafe", "repo": {"id": 8}, "sha": FINAL},
            "body": "Task: #9\n\nClaimed", "title": "fix(plan): restore workout",
            "created_at": "2026-02-28T23:59:50Z", "merged_at": "2026-03-01T00:01:00Z",
            "merge_commit_sha": "c" * 40,
        }
        self.first = {
            "id": 91, "head_sha": INITIAL, "event": "pull_request", "head_branch": "task/9-cafe",
            "head_repository": {"id": 8}, "pull_requests": [], "created_at": "2026-02-28T23:59:53Z",
            "check_suite_id": 41, "run_attempt": 1,
        }
        latest = dict(self.first, id=92, head_sha=FINAL, check_suite_id=42, created_at="2026-03-01T00:00:20Z")
        self.suite = {"before": "0" * 40, "after": INITIAL}
        self.events = [{"event": "merged"}]
        self.jobs = [
            {"name": name, "status": "completed", "conclusion": "success", "head_sha": INITIAL}
            for name in JOBS
        ]
        self.commits = [commit("prior"), commit(INITIAL, "prior"), commit("middle", INITIAL),
                        commit(FINAL, "middle", "main-update")]
        self.runs = "actions/workflows/ci.yml/runs?event=pull_request&branch=task%2F9-cafe&per_page=100"
        self.attempt = "actions/runs/91/attempts/1/jobs?per_page=100"
        self.pulls = "pulls?state=closed&per_page=100"
        self.responses = {
            self.pulls: [[{"merged_at": None}, {"merged_at": "2026-02-28T23:59:59Z"}], [self.pull]],
            self.runs: [{"workflow_runs": [latest], "total_count": 2},
                        {"workflow_runs": [self.first], "total_count": 2}],
            "check-suites/41": self.suite,
            "issues/17/events?per_page=100": [[], self.events],
            self.attempt: [{"jobs": self.jobs, "total_count": 3}],
            "pulls/17/commits?per_page=100": [self.commits],
        }
        mock = patch.object(metrics.subprocess, "run", side_effect=self.gh)
        mock.start()
        self.addCleanup(mock.stop)

    def gh(self, command, **kwargs):
        self.assertEqual(command[:2], ["gh", "api"])
        self.assertTrue(command[2].startswith("repos/{owner}/{repo}/"))
        path = command[2].split("/", 3)[-1]
        self.assertEqual(command[3:], [] if path.startswith("check-suites/") else ["--paginate", "--slurp"])
        response = self.responses[path]
        if response is None:
            return subprocess.CompletedProcess(command, 1, "", "gh: Not Found (HTTP 404)")
        return subprocess.CompletedProcess(command, 0, json.dumps(response), "")

    def test_green_cli_aggregates_only_merged_prs_since_utc_midnight(self):
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / "summary.json"
            with patch.object(sys, "argv", ["metrics", "--since", SINCE, "--out", str(out)]):
                metrics.main()
            report = json.loads(out.read_bytes())
        self.assertEqual(report, {
            "since": SINCE, "merged_prs": 1,
            "ci_first_pass": {"count": 1, "failed": 0, "denominator": 1, "missing": 0, "rate": 1},
            "follow_up_commits": {"total": 2, "denominator": 1, "missing": 0, "mean": 2},
            "claim_to_merge_seconds": {"total": 70, "denominator": 1, "missing": 0, "mean": 70},
            "fix_share": {"count": 1, "denominator": 1, "missing": 0, "rate": 1},
        })

    def test_red_first_attempt_even_when_rerun_succeeded(self):
        self.first.update(run_attempt=2, conclusion="success")
        self.jobs[0]["conclusion"] = "failure"
        result = metrics.collect(SINCE)["ci_first_pass"]
        self.assertEqual(result, {"count": 0, "failed": 1, "denominator": 1, "missing": 0, "rate": 0})

    def assert_missing_push(self):
        report = metrics.collect(SINCE)
        for key in ["ci_first_pass", "follow_up_commits"]:
            self.assertEqual(report[key]["missing"], 1)
            self.assertEqual(report[key]["denominator"], 0)
        self.assertIsNone(report["ci_first_pass"]["rate"])
        self.assertIsNone(report["follow_up_commits"]["total"])
        self.assertEqual(report["claim_to_merge_seconds"]["mean"], 70)

    def test_later_head_cannot_replace_missing_first_head(self):
        latest = self.responses[self.runs][0]["workflow_runs"][0]
        self.responses[self.runs] = [{"workflow_runs": [latest], "total_count": 1}]
        self.responses["check-suites/42"] = {"before": INITIAL, "after": FINAL}
        self.assert_missing_push()

    def test_missing_ambiguous_or_incomplete_head_history(self):
        for changes in ({"pull_requests": [{"number": 19}]}, {"head_repository": {"id": 22}},
                        {"created_at": "2026-02-25T10:00:00Z"}, {"created_at": "2026-03-01T00:00:20Z"}):
            with self.subTest(changes=changes), patch.dict(self.first, changes):
                self.responses["check-suites/42"] = None
                self.assert_missing_push()
        self.responses[self.runs][0]["total_count"] = 1001
        self.assert_missing_push()
        self.responses[self.runs] = []
        self.assert_missing_push()

    def test_force_push_taints_even_an_apparently_linear_history(self):
        self.events.append({"event": "head_ref_force_pushed"})
        self.assert_missing_push()

    def test_cancelled_pending_or_missing_checks_keep_follow_up_coverage(self):
        self.pull["head"]["sha"] = INITIAL
        for status, conclusion in [("completed", "cancelled"), ("queued", None), ("completed", "skipped")]:
            with self.subTest(status=status, conclusion=conclusion):
                self.jobs[1].update(status=status, conclusion=conclusion)
                report = metrics.collect(SINCE)
                self.assertEqual(report["ci_first_pass"]["missing"], 1)
                self.assertEqual(report["follow_up_commits"]["total"], 0)
        self.responses[self.attempt] = None
        self.assertIsNone(metrics.collect(SINCE)["ci_first_pass"]["rate"])

    def test_missing_required_job_even_with_other_green_checks(self):
        self.jobs[0]["name"] = "Optional job"
        self.assertIsNone(metrics.collect(SINCE)["ci_first_pass"]["rate"])

    def test_disconnected_history_cannot_rule_out_a_rewrite(self):
        self.commits[-1] = commit(FINAL, "unrelated")
        self.assert_missing_push()

    def test_unclaimed_and_non_scoped_titles(self):
        for number, title in enumerate(["fix: no scope", "fix(): empty", "docs(ci): fix(plan): example"]):
            pull = dict(self.pull, number=number, title=title, body="", head={"repo": None})
            self.responses[self.pulls][0].append(pull)
        report = metrics.collect(SINCE)
        self.assertEqual(report["merged_prs"], 4)
        self.assertEqual(report["fix_share"]["rate"], 0.25)
        self.assertEqual(report["claim_to_merge_seconds"]["missing"], 3)
        self.assertEqual(report["ci_first_pass"]["rate"], 1)
        self.assertEqual(report["ci_first_pass"]["missing"], 3)

    def test_empty_window_and_inaccessible_repository_are_distinct(self):
        self.responses[self.pulls] = [[]]
        report = metrics.collect(SINCE)
        self.assertEqual(report["merged_prs"], 0)
        self.assertIsNone(report["fix_share"]["rate"])
        self.responses[self.pulls] = None
        with self.assertRaises(RuntimeError):
            metrics.collect(SINCE)


if __name__ == "__main__":
    unittest.main()
