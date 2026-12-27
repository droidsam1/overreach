#!/usr/bin/env python3
"""Exercise priority selection without making GitHub requests."""

import contextlib
import importlib.util
import io
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from priority_queue import ready_issues, unlisted_issues

spec = importlib.util.spec_from_file_location("claim_task", Path(__file__).with_name("claim-task.py"))
selector = importlib.util.module_from_spec(spec)
spec.loader.exec_module(selector)

ISSUES = "repos/droidsam1/overreach/issues"


def row(rank, issue):
    return f"{rank}. [#{issue}](https://github.com/droidsam1/overreach/issues/{issue}) — Build the feature."


def queue(*rows):
    return "\n".join(["# Priorities", "", "## Ready to implement", "", *rows])


class PriorityQueueTests(unittest.TestCase):
    def test_named_task_rejects_an_existing_open_claim(self):
        body = "Task: https://github.com/droidsam1/overreach/issues/808"
        with contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
            sys, "argv", ["claim-task.py", "#808", "--here"]
        ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
            selector, "git"
        ), patch.object(selector.claims, "gh", return_value=[{"number": 822, "body": body}]) as gh, patch.object(
            selector, "claim"
        ) as claim:
            self.assertEqual(selector.main(), 1)
        gh.assert_called_once_with("repos/droidsam1/overreach/pulls?state=open&per_page=100", paginate=True)
        claim.assert_not_called()
        self.assertIn("TAKEN - #822 already claims #808", output.getvalue())

    def test_named_task_can_be_claimed_after_a_partial_merge(self):
        body = "Task: https://github.com/droidsam1/overreach/issues/808"
        merged = {"number": 822, "body": body, "merged_at": "2026-12-17T00:00:00Z"}
        new = {"number": 823, "body": body, "branch": "codex/808", "created_at": "2026-12-18T00:00:00Z"}

        def github(path, **kwargs):
            return {
                f"{ISSUES}/808": {"state": "open"},
                "repos/droidsam1/overreach/pulls?state=closed&per_page=100": [merged],
                "repos/droidsam1/overreach/pulls?state=open&per_page=100": [],
            }[path]

        with contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
            sys, "argv", ["claim-task.py", "https://github.com/droidsam1/overreach/issues/808", "--here", "--wait", "0"]
        ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
            selector, "git"
        ), patch.object(selector.claims, "gh", side_effect=github) as gh, patch.object(
            selector, "claim", return_value=new
        ) as claim:
            self.assertEqual(selector.main(), 0)
        claim.assert_called_once()
        self.assertNotIn("state=closed", " ".join(call.args[0] for call in gh.call_args_list))
        self.assertIn("CLAIMED #808 #823 codex/808", output.getvalue())

    def test_next_refuses_to_run_from_a_stale_selector_checkout(self):
        with contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
            sys, "argv", ["claim-task.py", "--next", "--dry-run"]
        ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
            selector, "git", return_value=""
        ) as git, patch.object(selector, "stale_selector_files", return_value=["scripts/claim-task.py"]), patch.object(
            selector.claims, "gh"
        ) as gh, patch.object(selector, "claim") as claim:
            self.assertEqual(selector.main(), 1)
        self.assertIn("STALE - --next requires selector files from origin/main", output.getvalue())
        self.assertIn("no task or PR was created", output.getvalue())
        git.assert_called_once_with("fetch", "--quiet", "origin", "main")
        gh.assert_not_called()
        claim.assert_not_called()

    def test_stale_selector_files_compares_all_runtime_modules_with_origin_main(self):
        completed = lambda code: subprocess.CompletedProcess([], code, b"", b"")
        with patch.object(selector.subprocess, "run", side_effect=[completed(0), completed(1), completed(0)]) as run:
            self.assertEqual(selector.stale_selector_files(), ["scripts/check-task-claim.py"])
        self.assertEqual(run.call_count, len(selector.SELECTOR_FILES))
        self.assertEqual(run.call_args_list[1].args[0], [
            "git", "diff", "--quiet", "origin/main", "--", "scripts/check-task-claim.py"
        ])

    def test_open_issue_with_no_active_claim_is_eligible(self):
        priorities = ready_issues(queue(row(1, 508), row(2, 661)))
        with patch.object(selector, "open_pulls", return_value=[]), patch.object(
            selector.claims, "gh", side_effect=[{"state": "open"}, []]
        ) as request:
            task, skipped = selector.next_task("droidsam1", "overreach", priorities, set())
        self.assertEqual(task.number, "508")
        self.assertEqual(skipped, [])
        self.assertEqual(request.call_count, 2)

    def test_closed_issue_during_claim_withdraws_and_tries_next_priority(self):
        first, second = ready_issues(queue(row(1, 556), row(2, 579)))
        initial = {"number": 10, "created_at": "2026-12-10T00:00:00Z", "branch": "task/556"}
        next_claim = {**initial, "number": 12, "branch": "task/579"}
        with contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
            sys, "argv", ["claim-task.py", "--next", "--worktree", "--wait", "0"]
        ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
            selector, "git", return_value=queue(row(1, 556), row(2, 579))
        ), patch.object(selector, "stale_selector_files", return_value=[]), patch.object(
            selector, "next_task", side_effect=[(first, []), (second, [])]
        ), patch.object(selector, "claim", side_effect=[initial, next_claim]), patch.object(
            selector, "open_pulls", return_value=[]
        ), patch.object(selector.claims, "gh", side_effect=[[], {"state": "closed"}, {"state": "open"}]), patch.object(
            selector, "withdraw"
        ) as withdraw:
            self.assertEqual(selector.main(), 0)
        withdraw.assert_called_once_with("droidsam1", "overreach", initial, "Issue #556 is closed.")
        self.assertIn("CLAIMED #579 #12 task/579", output.getvalue())

    def test_ready_rows_keep_their_order_and_ignore_delivery_history(self):
        markdown = queue(row(1, 8), row(2, 2), "", "## Shipped", row(1, 9))
        self.assertEqual([task.number for task in ready_issues(markdown)], ["8", "2"])

    def test_unlisted_open_issues_follow_the_queue_unless_held(self):
        held = "- [#9](https://github.com/droidsam1/overreach/issues/9) - Later."
        markdown = queue(row(1, 8), "", "## Deferred", "", held)
        opened = [
            {"number": 12, "title": "Newer", "author_association": "COLLABORATOR"},
            {"number": 8, "title": "Queued", "author_association": "OWNER"},
            {"number": 9, "title": "Held", "author_association": "OWNER"},
            {"number": 10, "title": "Decide", "labels": [{"name": "question"}], "author_association": "OWNER"},
            {"number": 11, "title": "A pull", "pull_request": {}, "author_association": "OWNER"},
            {"number": 7, "title": "Older", "author_association": "OWNER"},
            {"number": 13, "title": "Outside", "author_association": "NONE"},
            {"number": 14, "title": "Device check: iPhone", "author_association": "OWNER"},
        ]
        self.assertEqual([issue.number for issue in unlisted_issues(markdown, opened)], ["7", "12"])

    def test_rejects_rows_with_ambiguous_or_duplicate_issues(self):
        invalid = (
            row(1, 8) + " [#9](https://github.com/droidsam1/overreach/issues/9)",
            row(1, 8).replace("[#8]", "[#9]"),
            row(1, 8) + "\n    See #9 for the rest.",
            row(1, 8) + "\n" + row(2, 8),
        )
        for invalid_rows in invalid:
            with self.subTest(rows=invalid_rows), self.assertRaisesRegex(ValueError, r"docs/priorities\.md:\d+:"):
                ready_issues(queue(invalid_rows))

    def test_selects_the_first_available_issue_and_reports_each_skip(self):
        priorities = ready_issues(queue(*(row(rank, rank) for rank in range(1, 7))))
        pulls = [
            {"number": 12, "body": "Task: #3", "created_at": "2026-11-24T10:00:01Z"},
            {"number": 11, "body": "Task: #3", "created_at": "2026-11-24T10:00:00Z"},
        ]
        responses = {
            (f"{ISSUES}/1", False): {"state": "closed"},
            (f"{ISSUES}/2", False): {"state": "open", "sub_issues_summary": {"total": 1}},
            (f"{ISSUES}/4", False): {"state": "open"},
            (f"{ISSUES}/4/dependencies/blocked_by?per_page=100", True): [
                {"number": 7, "state": "open"},
                {"number": 8, "state": "closed"},
            ],
            (f"{ISSUES}/6", False): {"state": "open"},
            (f"{ISSUES}/6/dependencies/blocked_by?per_page=100", True): [{"number": 8, "state": "closed"}],
        }
        with patch.object(selector, "open_pulls", return_value=pulls), patch.object(
            selector.claims, "gh", side_effect=lambda path, paginate=False: responses[path, paginate]
        ):
            task, skipped = selector.next_task("droidsam1", "overreach", priorities, {"#5"})
        self.assertEqual(task.number, "6")
        self.assertEqual(skipped, [
            "SKIP #1 - closed",
            "SKIP #2 - umbrella issue with sub-issues",
            "SKIP #3 - claimed by PR #11",
            "SKIP #4 - blocked by #7",
            "SKIP #5 - already attempted this run",
        ])

    def test_dry_run_prints_the_choice_or_reasons_without_claiming(self):
        task = ready_issues(queue(row(1, 8)))[0]
        for selection, status, first_line in ((task, 0, "NEXT #8"), (None, 1, "NONE -")):
            with self.subTest(status=status), contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
                sys, "argv", ["claim-task.py", "--next", "--dry-run"]
            ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
                selector.claims, "gh", return_value=[]
            ), patch.object(
                selector, "git", return_value=queue(row(1, 8))
            ), patch.object(selector, "stale_selector_files", return_value=[]), patch.object(
                selector, "next_task", return_value=(selection, ["SKIP #7 - closed"])
            ), patch.object(
                selector, "claim"
            ) as claim:
                self.assertEqual(selector.main(), status)
                self.assertTrue(output.getvalue().startswith(first_line))
                self.assertIn("SKIP #7 - closed", output.getvalue())
                claim.assert_not_called()

    def test_dry_run_offers_an_unlisted_issue_when_the_queue_is_empty(self):
        opened = [{"number": 7, "title": "Unlisted", "author_association": "OWNER"}]

        def github(path, paginate=False):
            if path == f"{ISSUES}/7":
                return {"state": "open"}
            return opened if path == "repos/droidsam1/overreach/issues?state=open&per_page=100" else []

        with contextlib.redirect_stdout(io.StringIO()) as output, patch.object(
            sys, "argv", ["claim-task.py", "--next", "--dry-run"]
        ), patch.object(selector.claims, "repository", return_value=("droidsam1", "overreach")), patch.object(
            selector, "git", return_value=queue()
        ), patch.object(selector, "stale_selector_files", return_value=[]), patch.object(
            selector, "open_pulls", return_value=[]
        ), patch.object(selector.claims, "gh", side_effect=github):
            self.assertEqual(selector.main(), 0)
        self.assertIn("NEXT #7", output.getvalue())

    def test_dry_run_rejects_an_explicit_claim_before_running_git(self):
        with patch.object(sys, "argv", ["claim-task.py", "--none", "maintenance", "--dry-run"]), patch.object(
            selector, "git"
        ) as git, contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            selector.main()
        self.assertEqual(error.exception.code, 2)
        git.assert_not_called()


if __name__ == "__main__":
    unittest.main()
