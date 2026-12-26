#!/usr/bin/env python3
"""Claude Code PreToolUse hook: deny direct writes to the coaching benchmark manifest.

Covered: Edit, Write and MultiEdit; in Bash, output redirections, tee, cp, mv, rm, truncate, dd, install
and in-place sed, including after a literal `cd`. Not covered: the PowerShell tool, git, scripts and
interpreters (`python -c`), globs, variables, substitutions, wrappers such as `xargs` or `bash -c`, and
removing or renaming a parent folder. It guards against slips and is not a sandbox.
"""

import json
import os
from pathlib import Path
import re
import shlex
import sys

PROTECTED = Path(__file__).resolve().parents[2] / "scripts/fixtures/coaching-benchmark/manifest.json"
REASON = ("Denied: scripts/fixtures/coaching-benchmark/manifest.json is protected from direct edits. "
          "Ask the user before changing the benchmark manifest.")
PUNCTUATION = "();<>|&\n"


def resolve(path, cwd):
    if os.name == "nt":
        path = re.sub(r"^/([A-Za-z])(?=/|$)", r"\1:", path)  # Git Bash drive paths.
    return (Path(cwd) / Path(path).expanduser()).resolve()


def protected(path, cwd):
    target = resolve(path, cwd)
    if os.path.normcase(target) == os.path.normcase(PROTECTED):
        return True
    try:
        return target.samefile(PROTECTED)
    except OSError:
        return False


def strip_heredocs(command):
    lines, ends = [], []
    for line in command.replace("\\\n", "").split("\n"):
        if ends:
            if line.strip() == ends[0]:
                ends.pop(0)
        elif not line.lstrip().startswith("#"):
            lines.append(line)
            ends = re.findall(r"(?<!<)<<(?!<)-?\s*['\"]?([\w.-]+)", line)
    return "\n".join(lines)


def commands(command):
    """Yield (words, redirection targets) for each simple command."""
    lexer = shlex.shlex(strip_heredocs(command), posix=True, punctuation_chars=PUNCTUATION)
    lexer.whitespace = " \t\r"
    lexer.whitespace_split = True
    lexer.commenters = ""
    words, targets, redirect = [], [], None
    for token in lexer:
        if token and set(token) <= set(PUNCTUATION):
            if ">" in token or "<" in token:
                redirect = token
            else:
                yield words, targets
                words, targets, redirect = [], [], None
        elif redirect:
            if ">" in redirect:
                targets.append(token)
            redirect = None
        else:
            words.append(token)
    yield words, targets


def written_paths(words, cwd):
    while words and re.match(r"\w+=", words[0]):
        words = words[1:]
    if not words:
        return []
    name, args = Path(words[0]).name, words[1:]
    operands = [arg for arg in args if not arg.startswith("-")]
    if name in {"tee", "rm", "truncate"}:
        return operands
    if name == "dd":
        return [arg[3:] for arg in args if arg.startswith("of=")]
    if name == "sed":
        in_place = any(arg.startswith("--in-place") or re.match(r"-[nErsz]*i", arg) for arg in args)
        return operands if in_place else []
    if name in {"cp", "mv", "install"} and operands:
        *sources, destination = operands
        for index, arg in enumerate(args):
            if arg.startswith("--target-directory="):
                sources, destination = operands, arg.split("=", 1)[1]
            elif arg == "-t" and index + 1 < len(args):
                destination = args[index + 1]
                sources = [operand for operand in operands if operand != destination]
        written = [destination]
        if resolve(destination, cwd).is_dir():
            written += [str(Path(destination) / Path(source).name) for source in sources]
        return written + (sources if name == "mv" else [])
    return []


def bash_writes(command, cwd):
    try:
        for words, targets in commands(command):
            if any(protected(path, cwd) for path in targets + written_paths(words, cwd)):
                return True
            if words[:1] == ["cd"] and len(words) == 2:
                cwd = resolve(words[1], cwd)
    except ValueError:  # Unbalanced quoting: Bash will reject it, or it is beyond this check.
        return False
    return False


def denied(event):
    tool, arguments = event.get("tool_name"), event.get("tool_input") or {}
    cwd = event.get("cwd") or os.getcwd()
    if tool in {"Edit", "Write", "MultiEdit"}:
        path = arguments.get("file_path")
        return bool(path) and protected(path, cwd)
    return tool == "Bash" and bash_writes(arguments.get("command") or "", cwd)


def main():
    if denied(json.load(sys.stdin)):
        print(REASON, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
