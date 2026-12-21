# Coaching evaluation results

**Status: pending #794.** No provider evaluation or judge call has been made, and no benchmark
results are reported here. The approved publication run must use at most two model IDs, all
scenarios, and one run per scenario. Stop before the authorized request or spending cap.

After #794 records the approved models, request limit, spending cap and stop procedure, run the
approved model commands with `--judge on --runs 1`, then generate the table directly from their
JSONL files:

```sh
python3 scripts/eval_coaching.py --coach "${coach:?}" --model "${model:?}" --judge on \
    --judge-model "${judge_model:?}" --runs 1 --out "eval-results/$model.jsonl"
python3 scripts/eval_coaching.py --report "eval-results/$model.jsonl"
```

Paste the exact `--report` output here after the authorized run. This file intentionally contains
no synthetic or fabricated result table.
