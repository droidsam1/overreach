#!/usr/bin/env python3
"""Claude PreToolUse hook and shared coaching benchmark write checks.

Check Edit, Write and MultiEdit paths plus simple Bash commands with literal paths.
Cover output redirection, tee, cp destinations, mv, rm, touch and sed -i. This is
a guard against mistakes. Shell expansions, wrappers, scripts and changes of
directory within a command are outside its scope.
"""
import json
import re
import shlex
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BENCHMARK = ROOT / "scripts/fixtures/coaching-benchmark"


def protected_reason(path, cwd):
    target = (Path(cwd) / path).resolve()
    if target == BENCHMARK / "manifest.json":
        return "The coaching benchmark manifest.json is protected. Leave it unchanged."
    contexts = BENCHMARK / "contexts"
    if (target == contexts or contexts in target.parents) and (ROOT / "scripts/build-benchmark-contexts.py").is_file():
        return "Generated contexts are protected. Edit and run scripts/build-benchmark-contexts.py instead."
    return None


def write_arguments(words):
    """Distinguish source operands of cp and read-only sed from direct edits."""
    if not words:
        return
    name = Path(words[0]).name
    args = words[1:]
    if name == "cp" and len(args) >= 2:
        yield args[-1]
    elif name in {"tee", "mv", "rm", "touch"} or (
        name == "sed" and any(arg.startswith(("-i", "--in-place")) for arg in args)
    ):
        yield from (arg for arg in args if not arg.startswith("-"))


# Preserve quoting until operators and comments have been distinguished from literal arguments.
TOKEN = re.compile(
    r"""(?P<comment>\#[^\n]*)|(?P<operator>&>>?|>\||>&|>>?|<<<|<<|<&|[<;&|\n])"""
    r"""|(?P<word>(?:'[^']*'|"(?:\\.|[^"\\])*"|\\.|[^\s;&|<>'"\\])+)"""
)


def bash_targets(command):
    words = []
    redirect = None
    for token in TOKEN.finditer(command):
        if token.lastgroup == "comment":
            continue
        operator = token["operator"]
        if operator in {";", "&", "|", "\n"}:
            yield from write_arguments(words)
            words = []
            redirect = None
        elif operator:
            redirect = operator
        else:
            word = shlex.split(token["word"])[0]
            if redirect is None:
                words.append(word)
            elif ">" in redirect:
                yield word
            redirect = None
    yield from write_arguments(words)


def bash_reason(command, cwd):
    try:
        for path in bash_targets(command):
            reason = protected_reason(path, cwd)
            if reason:
                return reason
    except ValueError:
        # Incomplete shell quoting is outside the supported forms.
        pass
    return None


def main(event):
    tool = event.get("tool_name")
    inputs = event.get("tool_input", {})
    cwd = event.get("cwd", ROOT)
    reason = None
    if tool in {"Edit", "Write", "MultiEdit"}:
        reason = protected_reason(inputs["file_path"], cwd)
    elif tool == "Bash":
        reason = bash_reason(inputs["command"], cwd)
    if reason:
        print(reason, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(json.load(sys.stdin.buffer)))
