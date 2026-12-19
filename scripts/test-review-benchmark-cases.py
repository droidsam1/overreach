#!/usr/bin/env python3
"""Validate deterministic review benchmark patches and their post-image anchors."""

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "scripts" / "fixtures" / "review-benchmark" / "cases"
EXPECTED_SCHEMA = {
    "type": "object",
    "required": ["baseCommit", "defects"],
    "additionalProperties": False,
    "properties": {
        "baseCommit": {"type": "string", "pattern": "^[0-9a-f]{40}$"},
        "defects": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["rule", "file", "startLine", "endLine"],
                "additionalProperties": False,
                "properties": {
                    "rule": {"type": "string", "minLength": 1},
                    "file": {"type": "string", "minLength": 1},
                    "startLine": {"type": "integer", "minimum": 1},
                    "endLine": {"type": "integer", "minimum": 1},
                },
            },
        },
        "pullRequest": {
            "type": "object",
            "required": ["title", "body"],
            "additionalProperties": False,
            "properties": {"title": {"type": "string"}, "body": {"type": "string"}},
        },
    },
}


def git(*args, env=None):
    return subprocess.run(
        ["git", *args], cwd=ROOT, env=env, check=True, capture_output=True, text=True
    ).stdout


def validate_schema(value, schema, where="$"):
    """Small JSON Schema subset for the deliberately closed expected.json schema."""
    assert isinstance(value, dict), f"{where}: expected object"
    assert set(schema["required"]) <= value.keys(), f"{where}: missing required field"
    assert not (value.keys() - schema["properties"].keys()), f"{where}: unexpected field"
    for key, rule in schema["properties"].items():
        if key not in value:
            continue
        item = value[key]
        if rule["type"] == "string":
            assert isinstance(item, str), f"{where}.{key}: expected string"
            assert len(item) >= rule.get("minLength", 0), f"{where}.{key}: empty string"
            if "pattern" in rule:
                assert re.fullmatch(rule["pattern"], item), f"{where}.{key}: invalid format"
        elif rule["type"] == "integer":
            assert isinstance(item, int) and not isinstance(item, bool), f"{where}.{key}: expected integer"
            assert item >= rule.get("minimum", 0), f"{where}.{key}: below minimum"
        elif rule["type"] == "array":
            assert isinstance(item, list), f"{where}.{key}: expected array"
            for index, child in enumerate(item):
                validate_schema(child, rule["items"], f"{where}.{key}[{index}]")
        elif rule["type"] == "object":
            validate_schema(item, rule, f"{where}.{key}")


def main():
    schema = EXPECTED_SCHEMA
    cases = sorted(path for path in FIXTURES.iterdir() if path.is_dir())
    assert 8 <= len(cases) <= 10, f"expected 8–10 cases, found {len(cases)}"
    assert len({path.name for path in cases}) == len(cases)
    clean_count = 0
    fix_metadata_count = 0

    with tempfile.TemporaryDirectory() as temporary:
        index = Path(temporary) / "index"
        for case in cases:
            patch_path = case / "diff.patch"
            expected_path = case / "expected.json"
            assert patch_path.is_file() and expected_path.is_file(), f"{case.name}: missing files"
            expected = json.loads(expected_path.read_text(encoding="utf-8"))
            validate_schema(expected, schema, case.name)
            base = expected["baseCommit"]
            git("cat-file", "-e", f"{base}^{{commit}}")
            env = {**os.environ, "GIT_INDEX_FILE": str(index)}
            git("read-tree", base, env=env)
            subprocess.run(
                ["git", "apply", "--cached", "--check", str(patch_path)],
                cwd=ROOT,
                env=env,
                check=True,
                capture_output=True,
                text=True,
            )
            subprocess.run(
                ["git", "apply", "--cached", str(patch_path)], cwd=ROOT, env=env,
                check=True, capture_output=True, text=True,
            )

            defects = expected["defects"]
            clean_count += not defects
            for defect in defects:
                assert defect["startLine"] <= defect["endLine"], f"{case.name}: reversed anchor"
                post_image = git("show", f":{defect['file']}", env=env).splitlines()
                assert defect["endLine"] <= len(post_image), f"{case.name}: anchor outside post-image"
                added_lines = git(
                    "diff", "--cached", "--unified=0", base, "--", defect["file"], env=env
                ).splitlines()
                added = {line[1:] for line in added_lines if line.startswith("+") and not line.startswith("+++")}
                anchored = post_image[defect["startLine"] - 1 : defect["endLine"]]
                assert any(line in added for line in anchored), f"{case.name}: anchor is not on added post-image lines"

            metadata = expected.get("pullRequest")
            if metadata:
                fix_metadata_count += 1
                assert re.match(r"^fix(?:\([^)]*\))?!?:", metadata["title"]), (
                    f"{case.name}: PR metadata must exercise the fix-test rule"
                )
                assert "No regression test:" not in metadata["body"], (
                    f"{case.name}: waiver makes the fix-test defect inapplicable"
                )

    assert clean_count >= 2, f"expected at least two clean controls, found {clean_count}"
    assert fix_metadata_count == 1, f"expected exactly one fix metadata case, found {fix_metadata_count}"
    print(f"PASS review benchmark cases: {len(cases)} cases, {clean_count} clean controls")


if __name__ == "__main__":
    main()
