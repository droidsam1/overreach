#!/usr/bin/env python3
"""Keep the ship-next workflow guard present in both agent skill copies."""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class ShipNextSkillTests(unittest.TestCase):
    def test_skill_copies_match_and_revalidate_claims_before_implementation(self):
        codex = (ROOT / ".agents/skills/ship-next/SKILL.md").read_text(encoding="utf-8")
        claude = (ROOT / ".claude/skills/ship-next/SKILL.md").read_text(encoding="utf-8")
        self.assertEqual(codex, claude)
        self.assertIn("scripts/claim-task.py --next --dry-run", codex)
        self.assertIn("no merged PR already implements it", codex)
        self.assertIn("remove the", codex)
        self.assertIn("completed row from `docs/priorities.md`", codex)
        self.assertIn("close the issue", codex)


if __name__ == "__main__":
    unittest.main()
