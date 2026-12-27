#!/usr/bin/env python3
"""Claude Code PreToolUse hook: deny direct writes to protected coaching benchmark files.

Covered: Edit, Write and MultiEdit; in Bash, output redirections, tee, cp, mv, rm, truncate, dd, install
and in-place sed, including after a literal `cd`. Not covered: the PowerShell tool, git, scripts and
interpreters (`python -c`), globs, variables, substitutions, wrappers such as `xargs` or `bash -c`, and
removing or renaming a parent folder, quotes nested inside `$(...)` or `$'...'`, and a `cd` inside a
subshell is not undone at `)`. It guards against slips and is not a sandbox.
"""

import json
import os
from pathlib import Path
import re
import shlex
import sys

PROTECTED = Path(__file__).resolve().parents[2] / "scripts/fixtures/coaching-benchmark/manifest.json"
REASON = ("Denied: coaching benchmark files are protected from direct edits. "
          "For contexts, edit and run scripts/build-benchmark-contexts.py. "
          "Ask the user before changing the benchmark manifest.")
GENERATOR = PROTECTED.parents[2] / "build-benchmark-contexts.py"
PUNCTUATION = "();<>|&\n"
KEYWORDS = {"{", "!", "if", "then", "elif", "else", "while", "until", "do"}


def resolve(path, cwd):
    if os.name == "nt":
        path = re.sub(r"^/([A-Za-z])(?=/|$)", r"\1:", path)  # Git Bash drive paths.
    return (Path(cwd) / Path(path).expanduser()).resolve()


def protected(path, cwd):
    target = resolve(path, cwd)
    # Any checkout: sessions often work in sibling worktrees of the one that registered the hook.
    tail = PROTECTED.parts[-4:]
    if os.path.normcase(Path(*target.parts[-4:])) == os.path.normcase(Path(*tail)):
        return True
    # Match contexts in any checkout, but only when this hook's generator exists.
    parts = tuple(os.path.normcase(part) for part in target.parts)
    contexts = tuple(os.path.normcase(part) for part in (*PROTECTED.parts[-4:-1], "contexts"))
    if GENERATOR.is_file() and any(
        parts[index:index + len(contexts)] == contexts
        for index in range(len(parts) - len(contexts))
    ):
        return True
    try:
        return target.samefile(PROTECTED)
    except OSError:
        return False


def mask(text):
    """Hide quoted or escaped punctuation from the lexer."""
    return "".join(chr(0xE000 + PUNCTUATION.index(char)) if char in PUNCTUATION else char for char in text)


def unmask(token):
    return "".join(PUNCTUATION[ord(char) - 0xE000] if "\ue000" <= char < "\ue020" else char for char in token)


def prepare(command):
    """Drop comments, heredoc bodies and descriptor numbers, and mask quoted punctuation."""
    text = command.replace("\r\n", "\n").replace("\\\n", "")
    output, heredocs, position, quote = [], [], 0, ""
    while position < len(text):
        char = text[position]
        rest = text[position:]
        word_start = position == 0 or text[position - 1] in " \t" + PUNCTUATION
        if char == "\\" and quote != "'":
            following = text[position + 1:position + 2]
            output.append(mask(following) if following and following in PUNCTUATION else char + following)
            position += 2
            continue
        if quote:
            quote = "" if char == quote else quote
            output.append(mask(char))
        elif char in "'\"":
            quote = char
            output.append(char)
        elif char == "#" and word_start:
            position += len(rest.split("\n", 1)[0])
            continue
        elif word_start and (descriptor := re.match(r"\d+(?=[<>])", rest)):
            position += descriptor.end()
            continue
        elif arithmetic := re.match(r"\(\(.*?\)\)", rest):
            output.append(mask(arithmetic[0]))
            position += arithmetic.end()
            continue
        elif heredoc := re.match(r"<<(?!<)-?[ \t]*\\?(['\"]?)([\w.-]+)\1", rest):
            heredocs.append(heredoc[2])
            position += heredoc.end()
            continue
        elif rest.startswith("<<<"):
            output.append("<<<")
            position += 3
            continue
        elif char == "\n" and heredocs:
            output.append(char)
            position += 1
            while heredocs and position < len(text):
                line = text[position:].split("\n", 1)[0]
                position += len(line) + 1
                if line.strip() == heredocs[0]:
                    heredocs.pop(0)
            continue
        else:
            output.append(char)
        position += 1
    return "".join(output)


def commands(command):
    """Yield (words, redirection targets) for each simple command."""
    lexer = shlex.shlex(prepare(command), posix=True, punctuation_chars=PUNCTUATION)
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
                targets.append(unmask(token))
            redirect = None
        else:
            words.append(unmask(token))
    yield words, targets


def written_paths(words, cwd):
    while words and (words[0] in KEYWORDS or re.match(r"\w+=", words[0])):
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
            elif (arg == "--target-directory" or re.match(r"-[a-zA-Z]*t$", arg)) and index + 1 < len(args):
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
    if denied(json.loads(sys.stdin.buffer.read().decode("utf-8"))):
        print(REASON, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
