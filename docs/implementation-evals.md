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
