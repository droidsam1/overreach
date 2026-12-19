# Implementation model evaluations

[ADR-0071](adr/0071-batch-implementation.md) records the current routing decision. These experiments
concern coding agents. Each row represents a different workload or harness revision.

## December 2026 replays

| Workload | Result | What we learned |
| --- | --- | --- |
| #691, one local attempt | 801 input and 2,446 output tokens, 86 s. Broken test import, silent-child progress and byte preservation. | Check behavior during execution and exact log bytes. |
| #691, common check and one retry | GPT-OSS exhausted two 5,500-token output budgets. Luna passed the supplied check twice but its tests referenced an undefined variable. | Send the failing line and exception to the worker. |
| #691, split implementation and tests | 1,121 local tokens. Invalid indentation, wrong log type and invented return fields. | Supply the real interface and keep the acceptance test with the planner. |
| Three Python tooling replays | #719 latest checks, #689 stale selector, #692 progress. Hybrid passed 2/3 generated suites and 1/3 independent checks. Luna passed 3/3 independently. | A selector lost invalid UTF-8 errors. A test missed the silent child. |
| Ten Swift functions | Both workflows passed 10/10 visible suites. Independent checks accepted 7/10 hybrid and 10/10 Luna. | Batch related work and test numerical boundaries independently. |

The initial comparison used GPT-6 Luna through Codex CLI and gpt-oss:20b through Ollama on a
16 GB RTX 4070 Ti SUPER with 32 GB system RAM. Token counts are uncached input plus output from
worker calls. Charge shared planning to each alternative. Include failed attempts, repairs, escalation
and audit. Exclude local inference from Codex totals. Exclude the outer coordinator conversation,
harness construction and discarded debugging runs. These are workflow estimates, not billing figures.

| Workload | Hybrid Codex | Luna Codex | Additional hybrid local tokens |
| --- | ---: | ---: | ---: |
| Python | 70,715 | 104,141 | 5,944 |
| Swift planning and tests | 13,646 | 13,646 | |
| Swift implementation and repairs | 0 | 15,424 | 6,036 |
| Swift escalation | 11,750 | 0 | |
| Swift audit | 3,783 | 3,356 | |
| Swift total | 29,179 | 32,426 | 6,036 |
| Swift Codex per independently accepted function | 4,168 | 3,243 | |

The Swift sample used extracted functions from ten merged PRs. The [fixture](../scripts/fixtures/swift-batch.json)
identifies each PR, file, signature, contract and examples. Luna prepared one batch of tests. We removed
five assertions outside the specified domains after checking against historical code. Missing functions
failed to compile. Both workflows used those same tests. We repeated the hybrid arm after correcting
an import parser defect. Eight local attempts passed immediately, clock formatting passed on retry,
and tolerance matching escalated to Luna. Luna alone repaired one compile error in circular mean.

Independent review found three hybrid defects. Dew point ignored humidity and passed at saturation.
Clock formatting rounded the representable value just below 0.5 upward. The median of two largest
finite doubles overflowed. That last check also fails the historical implementation. Excluding that
stricter requirement gives 8/10 and 3,647 Codex tokens per hybrid acceptance. The audit alone raised
false objections including requests to support empty inputs outside a nonempty contract.

Each comparison used a small selected sample, a single run and uneven cache hits. The Python and Swift
workloads differ. These figures cannot isolate a causal batching effect or predict full-feature quality.

## Package replay on 2026-12-18

We replayed all 20 saved Swift answers with the stronger checks. They reproduced precisely the
three known hybrid failures. We then used the same prepared contracts and examples for two fresh
implementation runs. Each worker saw the examples. The runner checked the additional guards before
repair. The full package ran with all ten replacement functions in their owning modules.

| Route | First pass | Recovered locally | Escalated | Package and audit | Uncached Codex | Per accepted |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Luna | 10/10 | n/a | 0 | 10/10 | 15,751 | 1,575.1 |
| Gemma 4 12B IT QAT then Luna | 3/10 | 0 | 7 | 10/10 | 15,270 | 1,527.0 |

Gemma used Ollama with an 8,192-token context and 3,500 generated tokens per attempt. It ran fully
on the GPU. Five first attempts returned empty answers. Only precipitation validation, run tolerance
and maximum heart rate passed locally. One Luna batch solved the remaining seven. Local work took
roughly 14 minutes and 54,111 local tokens to save 481 uncached Codex tokens (3.1%). Each route reused
11,136 cached input tokens, at different stages. The small saving is sensitive to cache variation.

The initial package runs failed six checks because the temporary checkout omitted documentation and
recorded-run fixtures. With the mounts corrected, both sets of byte-identical candidate files passed
all 2,074 OverreachCore tests. We kept both the failed and corrected records. This comparison excludes
the cost of preparing the frozen examples. Compare runs using the same fixture and accounting boundary.

### Hardware limits for future trials

These are size estimates from the listed artifacts, not Overreach scores. The test machine had
16 GB VRAM, 32 GB RAM and about 14.2 GiB free GPU memory before inference. Allow room for the context
cache and runtime buffers. Measure actual placement and elapsed time alongside a Swift build.

- [Devstral Small 2 24B IQ4_XS](https://huggingface.co/unsloth/Devstral-Small-2-24B-Instruct-2512-GGUF/blob/main/Devstral-Small-2-24B-Instruct-2512-IQ4_XS.gguf)
  was 12.8 GB. Try a short context first if evaluating another local model.
- [Qwen 3.6 35B](https://ollama.com/library/qwen3.6/tags) was 23 GB. Expect partial CPU offload.
- [Qwen 4 35B-A3B](https://ollama.com/library/qwen4/tags) was 37 GB. Its weights alone exceed
  available GPU memory and put substantial pressure on system RAM alongside Docker.

## Repeat the package benchmark

Run `python3 scripts/eval-swift-batch.py` from the repository with an authenticated Codex CLI and Docker
running with the Swift 6.0 image. Windows uses `py -3`. The command spends Codex tokens. It uses the
frozen contracts and examples, so recurring results exclude test generation. Independent guards now
run before repair. They include the three previous counterexamples. Keep fresh unseen cases for
routing decisions.

The default sends all contracts to Luna, collects failures and makes one repair batch. For an explicit
comparison add `--ollama MODEL` with an installed tag. Each local task gets one retry, then all failures
go to Luna together. Both paths audit the accepted candidates in one call. Inspect any disputed audit
with a reproducer. A failed package run blocks acceptance for the batch. The benchmark scores an
automatic pass only when function checks, package and reviewer agree.

The runner prints its artifact directory under `~/.overreach-evals`. Use `--history PATH` for another
location. Use `--list` to compare completed runs in history.sqlite. Each run also writes result.json. Preserve the logs for
review. Check endpoint model tags, wall time and cache counts before comparing runs. Keep generated
code and logs outside the source tree. The runner mounts a disposable package copy read-only in a
network-disabled container. The candidates replace the named functions in that copy.

## Two-task workflow comparison

Compare one fresh Luna-coordinated [batch](../.agents/skills/ship-next-batch/SKILL.md) of two tasks
with two fresh Luna [ship-next](../.agents/skills/ship-next/SKILL.md) sessions, one per task. Stop
both routes at reviewed green PRs. Use the same acceptance criteria, reasoning effort for implementers,
local checks, CI jobs and independent review model for each task's risk tier. Count all repairs and
escalations. If the task pairs differ, match scope, modules and risk and report the result as an
observational comparison. For a matched replay, freeze the same issues and base SHAs and run both
routes in isolated evaluation repositories to avoid duplicate live claims.

For each route record issue and base SHAs, root session IDs, actual models by role, PRs accepted,
review findings, failures, retries, escalations and elapsed wall time. Record cached input, new
input and output separately. After sessions finish, run `python3 scripts/session-usage.py --phases
--thread BATCH_ID` and `python3 scripts/session-usage.py --phases --thread FIRST_ID --thread SECOND_ID`.
Add a `--thread` for each separately launched review or escalation conversation. Include the
launcher if it used another model. The report already includes descendant agents. Mark missing
logs as incomplete.

When the target is subscription usage, capture the account's five-hour and weekly used percentages
and reset times immediately before and after each route. Use an otherwise idle account and compare
only deltas within the same quota window per route. Mark resets, concurrent usage and deltas below
the meter's resolution. Compare quota percentage points and tokens per accepted PR alongside
quality and elapsed time. Token totals alone do not measure quota when models or cache usage differ.
