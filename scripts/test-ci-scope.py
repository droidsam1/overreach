#!/usr/bin/env python3
import importlib.util
import io
import os
import re
import subprocess
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

import ci_scope

ROOT = Path(__file__).resolve().parents[1]


class SafeListTests(unittest.TestCase):
    def test_only_listed_paths_skip_the_macos_job(self):
        for path in ("docs/product.md", "docs/adr/0001-x.md", "README.md", "CHANGELOG.md", ".agents/skills/a/SKILL.md",
                     ".claude/settings.json", ".codex/hooks.json", "scripts/merge-pr.py",
                     "scripts/fixtures/review/pass.json"):
            with self.subTest(path=path):
                self.assertEqual(ci_scope.scope([path]), (False, False))

    def test_unknown_and_macos_inputs_run_it(self):
        for path in (".swiftlint.yml", ".github/workflows/ipa.yml", "Makefile", "docs/evidence.md",
                     "docs/examples/a.json", "docs/fixtures/plan-validation/a.json", "docs/schemas/a.json",
                     "scripts/new-lint-warnings.py", "scripts/fixtures/run-walk/a.json", "App/README.md",
                     "Packages/OverreachCore/Sources/Domain/Workout.swift"):
            with self.subTest(path=path):
                self.assertTrue(ci_scope.scope(["docs/product.md", path])[0])

    def test_repository_files_named_by_swift_code_are_not_safe(self):
        literal = re.compile(r'"((?:docs|scripts|\.agents|\.claude|\.codex)/[^"]*)"')
        named = {match for folder in ("App", "Packages") for path in (ROOT / folder).rglob("*.swift")
                 if ".build" not in path.parts for match in literal.findall(path.read_text(encoding="utf-8"))}
        self.assertIn("docs/evidence.md", named)
        self.assertEqual([path for path in sorted(named) if ci_scope.is_safe(path)], [])

    def test_local_imports_of_the_macos_scripts_are_not_safe(self):
        for script in ("scripts/new-lint-warnings.py", "scripts/test-ui.sh"):
            text = (ROOT / script).read_text(encoding="utf-8")
            for module in re.findall(r"^\s*(?:from|import) (\w+)", text, re.MULTILINE):
                path = f"scripts/{module}.py"
                if (ROOT / path).is_file():
                    self.assertFalse(ci_scope.is_safe(path), path)

    def test_nothing_to_judge_runs_everything(self):
        self.assertEqual(ci_scope.scope([]), (True, True))
        self.assertEqual(ci_scope.scope(None), (True, True))


class UITests(unittest.TestCase):
    def test_ui_paths(self):
        for path in ("App/Sources/RootView.swift", "App/UITests/A.swift",
                     "Packages/OverreachKit/Sources/FeatureToday/A.swift",
                     "Packages/OverreachKit/Sources/DesignSystem/A.swift",
                     "Packages/OverreachKit/Sources/DomainDisplay/A.swift",
                     "Packages/OverreachCore/Sources/Presentation/TodayPresentation/A.swift",
                     "Packages/OverreachCore/Package.swift", ".github/workflows/ci.yml", "scripts/test-ui.sh",
                     "scripts/ci_scope.py"):
            with self.subTest(path=path):
                self.assertEqual(ci_scope.scope([path]), (True, True))

    def test_other_code_skips_only_the_audit(self):
        for path in ("Packages/OverreachCore/Sources/Analytics/A.swift",
                     "Packages/OverreachKit/Sources/Persistence/A.swift"):
            with self.subTest(path=path):
                self.assertEqual(ci_scope.scope([path]), (True, False))


class EventTests(unittest.TestCase):
    def test_push_runs_the_build_and_leaves_the_audit_to_the_nightly(self):
        self.assertEqual(ci_scope.event_scope("push", ""), (True, False))
        self.assertEqual(ci_scope.event_scope("workflow_dispatch", ""), (True, True))
        self.assertEqual(ci_scope.event_scope("pull_request", ""), (True, True))

    def test_unreadable_diff_runs_everything(self):
        with redirect_stderr(io.StringIO()):
            self.assertEqual(ci_scope.event_scope("pull_request", "origin/no-such-branch"), (True, True))

    def test_diff_includes_both_names_of_a_rename_and_writes_outputs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)

            def git(*args):
                subprocess.run(["git", *args], cwd=root, capture_output=True, check=True)

            git("init", "--initial-branch=main")
            git("config", "user.name", "Test")
            git("config", "user.email", "test@example.com")
            git("config", "commit.gpgsign", "false")
            (root / "App").mkdir()
            (root / "docs").mkdir()
            (root / "App/a.swift").write_text("let a = 1\n" * 10)
            git("add", ".")
            git("commit", "-m", "start")
            git("switch", "-c", "feature")
            git("mv", "App/a.swift", "docs/a.md")
            git("commit", "-m", "move")
            output = root / "output"
            with patch.object(ci_scope, "ROOT", root):
                self.assertEqual(sorted(ci_scope.changed_paths("main")), ["App/a.swift", "docs/a.md"])
                with patch("sys.argv", ["ci_scope.py", "--event", "pull_request", "--base", "main"]), \
                        patch.dict(os.environ, GITHUB_OUTPUT=str(output)), redirect_stdout(io.StringIO()):
                    self.assertEqual(ci_scope.main(), 0)
            self.assertEqual(output.read_text(encoding="utf-8"), "apple=true\nui=true\n")


if __name__ == "__main__":
    unittest.main()
