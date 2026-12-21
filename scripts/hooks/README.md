# Repository hooks

## Optional Git pre-commit check

Install from a trusted checkout in a POSIX shell or Git Bash. First review the hook and the staged
repository checks. They execute local code. Git needs a shell and Python 3 (`py -3` on Windows).

```sh
hook=$(git rev-parse --git-path hooks/pre-commit)
if git config --get core.hooksPath >/dev/null || [ -e "$hook" ] || [ -L "$hook" ]; then
    echo "Existing hook configuration found. Keep it and call scripts/hooks/pre-commit from it."
else
    mkdir -p "$(dirname "$hook")" && cp -n scripts/hooks/pre-commit "$hook" && chmod +x "$hook"
fi
```

This installs a local launcher. Linked worktrees normally share the same Git hooks directory.
Only remove the launcher if it is still the copy you installed. To run it once without installing,
use `sh scripts/hooks/pre-commit` at the repository root. CI continues to run independently.

The hook checks out the active index in a temporary directory, runs that snapshot's
`scripts/check-repo.py` and returns its exit status. Stage any fixes before retrying.
Working tree changes outside the index cannot repair a staged error. To test the hook without
changing your checkout, run `python3 scripts/hooks/test-pre-commit.py`.

## Agent checks

Review the project commands before trusting a checkout. The [Codex project configuration](../../.codex/hooks.json)
uses Git and Python 3 (`py -3` on Windows). The [Claude Code configuration](../../.claude/settings.json)
requires `python3` on PATH. The clients control trust and activation. See the
[Codex hooks reference](https://developers.openai.com/codex/hooks/) and
[Claude Code hooks reference](https://code.claude.com/docs/en/hooks).

Before a tool runs, both adapters check literal targets against the coaching manifest. When the
generator exists they also protect the generated `contexts/` tree. Change and run
[`build-benchmark-contexts.py`](../build-benchmark-contexts.py) to regenerate it. Claude covers
Edit, Write and MultiEdit. Codex covers patch additions, updates, moves and deletions. The shared
Bash check recognizes literal output redirects, tee, cp destinations, mv, rm, touch and in-place sed.
It cannot inspect arbitrary scripts, expansions, wrappers or changes of directory inside a command.

On Stop both adapters run `scripts/check-local.py --fast` once for line endings and repository rules.
The retry guard skips a repeated Stop. Use the optional Git hook above for staged content and the
full local checks before opening a PR.
