#!/usr/bin/env python3
"""Exercise delivery metrics against simulated GitHub responses."""
import importlib.util
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("metrics", Path(__file__).with_name("agent-delivery-metrics.py"))
metrics = importlib.util.module_from_spec(spec)
spec.loader.exec_module(metrics)


class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.pr = {"number": 7, "created_at": "2026-01-01T00:00:00Z",
                   "head": {"ref": "task/7", "sha": "final"}, "base": {"ref": "main"}}
        self.timeline = []
        self.history = [{"id": 1, "workflow_id": 2, "head_sha": "initial",
                         "created_at": self.pr["created_at"], "pull_requests": [{"number": 7}]}]
        self.conclusion = "success"
        self.calls = []

    def response(self, path, paginate=False):
        self.calls.append(path)
        if "/timeline?" in path:
            return [self.timeline]
        if "/actions/runs?" in path:
            return [{"workflow_runs": self.history}]
        if "/commits?" in path:
            return [[{"sha": "initial"}]]
        if "/compare/" in path:
            return {"status": "ahead", "ahead_by": 3}
        if "/required_status_checks" in path:
            return {"contexts": ["test"]}
        if "/attempts/1/jobs?" in path:
            return [{"jobs": [{"name": "test", "conclusion": self.conclusion}]}]
        self.fail(path)

    def evaluate(self):
        with patch.object(metrics, "gh", side_effect=self.response):
            return metrics.evidence("owner/repo", self.pr)

    def test_green_and_red(self):
        self.assertEqual(self.evaluate(), (True, 3))
        self.conclusion = "failure"
        self.assertEqual(self.evaluate(), (False, 3))

    def test_missing_first_head(self):
        self.history[0]["created_at"] = "2026-01-01T00:01:00Z"
        self.history[0]["head_sha"] = "missing"
        self.assertEqual(self.evaluate(), (None, None))

    def test_delayed_first_run_matches_first_commit(self):
        self.history[0]["created_at"] = "2026-01-01T00:00:03Z"
        self.assertEqual(self.evaluate(), (True, 3))

    def test_compare_failure_preserves_ci_coverage(self):
        original = self.response
        def response(path, paginate=False):
            if "/compare/" in path:
                raise metrics.subprocess.CalledProcessError(1, "gh")
            return original(path, paginate)
        with patch.object(metrics, "gh", side_effect=response):
            self.assertEqual(metrics.evidence("owner/repo", self.pr), (True, None))

    def test_rerun_uses_first_attempt(self):
        self.conclusion = "failure"
        self.assertEqual(self.evaluate(), (False, 3))
        self.assertTrue(any("/attempts/1/jobs?" in path for path in self.calls))

    def test_deleted_branch_without_pr_associations(self):
        self.pr["merged_at"] = "2026-01-02T00:00:00Z"
        self.pr["head"]["repo"] = {"full_name": "owner/repo"}
        self.history[0]["pull_requests"] = []
        self.history[0]["head_repository"] = {"full_name": "owner/repo"}
        self.assertEqual(self.evaluate(), (True, 3))
        self.history[0]["head_repository"] = {"full_name": "other/repo"}
        self.assertEqual(self.evaluate(), (None, None))
        self.history[0]["head_repository"] = {"full_name": "owner/repo"}
        self.history[0]["created_at"] = "2026-01-03T00:00:00Z"
        self.assertEqual(self.evaluate(), (None, None))

    def test_force_push_is_unknown(self):
        self.timeline = [{"event": "head_ref_force_pushed"}]
        self.assertEqual(self.evaluate(), (None, None))

    def test_cancelled_and_pending_are_unknown(self):
        for conclusion in ("cancelled", None):
            self.conclusion = conclusion
            self.assertEqual(self.evaluate(), (None, 3))

    def test_ambiguous_opening_heads(self):
        self.history.append(dict(self.history[0], id=3, head_sha="other"))
        self.assertEqual(self.evaluate(), (None, None))

    def test_fix_titles(self):
        self.assertTrue(metrics.FIX.match("fix(plan): correct row"))
        self.assertFalse(metrics.FIX.match("fix: unscoped"))


if __name__ == "__main__":
    unittest.main()
