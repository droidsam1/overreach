#!/usr/bin/env python3
import importlib.util
import json
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path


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
EXAMPLES = Path(__file__).with_name("fixtures") / "run-walk"
NOW = "2026-11-25T12:00:00Z"


def record(kind, **payload):
    return {"type": kind, "timestamp": NOW, "payload": payload}


def token_stats(total, cached, output):
    return record("event_msg", type="token_count", info={"total_token_usage": {
        "input_tokens": total, "cached_input_tokens": cached, "output_tokens": output,
    }})


class SessionUsageTests(unittest.TestCase):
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


class WatchTests(unittest.TestCase):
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


if __name__ == "__main__":
    unittest.main()
