#!/usr/bin/env python3
"""Check claim diagnostics without contacting GitHub."""
import importlib.util
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("claim_task", Path(__file__).with_name("claim-task.py"))
selector = importlib.util.module_from_spec(spec)
spec.loader.exec_module(selector)
NOW = datetime(2027, 1, 1, 12, tzinfo=timezone.utc)


class ClaimDetailsTests(unittest.TestCase):
    def details(self, updated, draft, runs, status):
        pull = {"draft": draft, "updated_at": updated, "head": {"sha": "abc"}}
        with patch.object(selector.claims, "gh", side_effect=[pull, {"check_runs": runs}, status]):
            return selector.claim_details("owner", "repo", "12", NOW)

    def test_active_ready_claim(self):
        self.assertEqual(self.details("2027-01-01T11:30:00Z", False,
                                      [{"status": "in_progress", "conclusion": None}],
                                      {"total_count": 0, "state": "pending"}),
                         "ready, 0h without activity, CI pending")

    def test_stalled_draft_with_passing_checks(self):
        self.assertEqual(self.details("2026-12-30T12:00:00Z", True,
                                      [{"status": "completed", "conclusion": "success"}],
                                      {"total_count": 0, "state": "pending"}),
                         "draft, 48h without activity, CI passing")

    def test_failing_claim(self):
        self.assertEqual(self.details("2027-01-01T10:00:00Z", True,
                                      [{"status": "completed", "conclusion": "failure"}],
                                      {"total_count": 0}),
                         "draft, 2h without activity, CI failing")

    def test_unavailable_details_do_not_hide_the_claim(self):
        with patch.object(selector.claims, "gh", side_effect=RuntimeError("offline")):
            self.assertEqual(selector.describe_skip("SKIP #5 - claimed by PR #12", "o", "r"),
                             "SKIP #5 - claimed by PR #12 (state unknown, inactivity unknown, CI unknown)")
        self.assertEqual(selector.describe_skip("SKIP #5 - closed", "o", "r"), "SKIP #5 - closed")

    def test_future_update_and_pending_status(self):
        self.assertEqual(self.details("2027-01-01T13:00:00Z", False,
                                      [{"status": "completed", "conclusion": "success"}],
                                      {"total_count": 1, "state": "pending"}),
                         "ready, 0h without activity, CI pending")


if __name__ == "__main__":
    unittest.main()
