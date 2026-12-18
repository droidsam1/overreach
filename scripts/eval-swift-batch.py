"""Replay a batch of Swift function contracts in a disposable OverreachCore checkout."""
import argparse
import concurrent.futures
import hashlib
import json
import re
import shutil
import sqlite3
import subprocess
import tempfile
import textwrap
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "scripts/fixtures/swift-batch.json"
LUNA = "gpt-6-luna"
IMAGE = "swift:6.0"


def decode(answer):
    return json.loads(answer.strip().removeprefix("```json").removesuffix("```"))


def luna(prompt, folder, stage):
    answer = folder / (stage + ".txt")
    command = [
        "codex", "exec", "--ephemeral", "--ignore-user-config", "--no-subagents", "--skip-git-repo-check",
        "-s", "read-only", "-m", LUNA, "--json", "-o", str(answer), "-"
    ]
    with tempfile.TemporaryDirectory() as blank:
        result = subprocess.run(command, input="No tools. " + prompt, cwd=blank, capture_output=True,
                                encoding="utf-8", errors="replace", timeout=420)
    events = [json.loads(line) for line in result.stdout.splitlines() if line.startswith("{")]
    usage = [event["usage"] for event in events if event.get("usage")]
    if result.returncode or not usage or not answer.exists():
        raise RuntimeError(f"{stage} failed: {result.stderr[-500:]}")
    if any(event.get("item", {}).get("type") == "command_execution" for event in events):
        raise RuntimeError("Unexpected tool use")
    cost = sum(u["input_tokens"] - u["cached_input_tokens"] + u["output_tokens"] for u in usage)
    (folder / (stage + ".usage")).write_text(json.dumps(usage))
    print(stage, cost, "uncached tokens", flush=True)
    values = decode(answer.read_text(encoding="utf-8"))
    if not isinstance(values, dict) or not all(isinstance(value, str) for value in values.values()):
        raise ValueError(f"Expected a JSON object with string values in {answer}")
    return values, cost


def local(model, requests):
    answers = {}
    tokens = 0
    for name, request in requests.items():
        print(model, name, flush=True)
        prompt = "Swift 6 Linux. Foundation imported. Return only the complete function.\n" + json.dumps(request)
        payload = {"model": model, "messages": [{"role": "user", "content": prompt}], "stream": False,
                   "options": {"num_ctx": 8192, "temperature": 0, "num_predict": 3500}}
        if model.startswith("gpt-oss"):
            payload["think"] = "low"
        endpoint = "http://127.0.0.1:11434/api/chat"
        with urllib.request.urlopen(endpoint, json.dumps(payload).encode(), timeout=360) as response:
            result = json.load(response)
        answers[name] = result["message"]["content"]
        tokens += result["prompt_eval_count"] + result["eval_count"]
    return answers, tokens


def normalize(code):
    code = code.strip().removeprefix("```swift").removesuffix("```").strip()
    return code.removeprefix("import Foundation").strip()


def evaluate(task, code):
    if not code.startswith(task["sig"]) or not code.endswith("}"):
        return "Return just the requested function with the exact signature."
    source = "\n".join(["import Foundation", code, *task["tests"], *task["guard"], 'print("passed")'])
    command = ["docker", "run", "--rm", "--network=none", "--memory=1g", "--pids-limit=100",
               "-i", IMAGE, "timeout", "30", "swift", "-swift-version", "6", "-"]
    result = subprocess.run(command, input=source, capture_output=True, encoding="utf-8", errors="replace", timeout=90)
    if result.returncode == 0 and result.stdout.strip() == "passed":
        return ""
    match = re.search(r"<stdin>:(\d+): Precondition failed", result.stderr)
    if match:
        return "Failed: " + source.splitlines()[int(match[1]) - 1]
    return result.stderr[:500] or "Swift check failed"


def replace_function(source, signature, code):
    marker = signature + " {"
    if source.count(marker) != 1:
        raise ValueError(f"Expected exactly one definition of {signature}")
    start = source.index(marker)
    end = source.index("\n    }", start) + len("\n    }")
    return source[:start] + textwrap.indent(code, "    ").lstrip() + source[end:]


def package_check(tasks, answers, folder):
    core = folder / "core"
    shutil.copytree(ROOT / "Packages/OverreachCore", core, ignore=shutil.ignore_patterns(".build", ".swiftpm"))
    for name, code in answers.items():
        task = tasks[name]
        path = core / "Sources" / task["file"]
        source = path.read_text(encoding="utf-8")
        path.write_text(replace_function(source, task["sig"], code), encoding="utf-8")
    command = ["docker", "run", "--rm", "--network=none", "-v", f"{core}:/src/Packages/OverreachCore:ro",
               "-v", f"{ROOT / 'docs'}:/src/docs:ro",
               "-v", f"{ROOT / 'scripts/fixtures/run-walk'}:/src/scripts/fixtures/run-walk:ro",
               "-w", "/src/Packages/OverreachCore", IMAGE,
               "timeout", "1200", "swift", "test", "--scratch-path", "/tmp/build", "-j", "6"]
    with (folder / "package.log").open("wb") as log:
        return subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=1300).returncode == 0


def replay(args, folder):
    fixture = FIXTURE.read_bytes()
    tasks = json.loads(fixture)
    remaining = {name: {k: task[k] for k in ("sig", "brief", "tests")} for name, task in tasks.items()}
    codes = {}
    cloud = 0
    offline = 0
    routes = {}
    attempts = []
    stages = ["luna", "repair"]
    if args.ollama:
        stages = ["local", "local-retry", "escalate", "repair"]
    for stage in stages:
        if not remaining:
            break
        if stage.startswith("local"):
            proposals, count = local(args.ollama, remaining)
            offline += count
        else:
            prompt = ("Swift 6 Linux, Foundation imported. Return only a JSON object keyed by function name. "
                      "Each value is the complete standalone function with exact signature. No tests or imports. ")
            proposals, count = luna(prompt + json.dumps(remaining), folder, stage)
            cloud += count
        candidates = {name: normalize(proposals.get(name, "")) for name in remaining}
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            jobs = {name: pool.submit(evaluate, tasks[name], code) for name, code in candidates.items()}
            for name, job in jobs.items():
                error = job.result()
                routes[name] = stage
                if error:
                    remaining[name].update(previous=candidates[name], failure=error)
                else:
                    codes[name] = candidates[name]
                    del remaining[name]
        attempts.append({"stage": stage, "tokens": count, "tasks": list(candidates), "failed": list(remaining)})
        (folder / (stage + ".json")).write_text(json.dumps(candidates))
        print(stage, "remaining", list(remaining), flush=True)
    package = package_check(tasks, codes, folder) if codes else False
    review = {k: [tasks[k]["brief"], code] for k, code in codes.items()}
    if review:
        prompt = ("Return JSON keyed by function name. Each value is ACCEPT or a concrete in-domain "
                  "counterexample with input, expected and actual output. Respect stated preconditions. ")
        audit, count = luna(prompt + json.dumps(review), folder, "audit")
        cloud += count
    else:
        audit = {}
    accepted = [k for k in codes if package and audit.get(k) == "ACCEPT"]
    cached = sum(u.get("cached_input_tokens", 0) for path in folder.glob("*.usage")
                 for u in json.loads(path.read_text()))
    record = {
        "cached_input": cached,
        "model": args.ollama or LUNA,
        "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "fixture": hashlib.sha256(fixture).hexdigest(),
        "attempts": attempts,
        "routes": routes,
        "failures": remaining,
        "package": package,
        "audit": audit,
        "accepted": accepted,
        "uncached": cloud,
        "local": offline,
        "per_accepted": cloud / len(accepted) if accepted else None,
    }
    (folder / "result.json").write_text(json.dumps(record, indent=2))
    print(json.dumps(record), flush=True)
    return record


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ollama", help="Opt-in comparison with an installed model before Luna escalation")
    parser.add_argument("--history", type=Path, default=Path.home() / ".overreach-evals")
    parser.add_argument("--list", action="store_true", help="Show completed trials without running a model")
    args = parser.parse_args()
    if args.list:
        database = args.history / "history.sqlite"
        if database.exists():
            with sqlite3.connect(database) as db:
                for folder, date, seconds, raw in db.execute("SELECT * FROM runs ORDER BY created"):
                    result = json.loads(raw)
                    print(date, folder, result["model"], round(seconds), "s", len(result["accepted"]),
                          "accepted", result["uncached"], "uncached", result["per_accepted"], "per accepted")
        return 0
    args.history.mkdir(exist_ok=True, parents=True)
    folder = Path(tempfile.mkdtemp(dir=args.history.resolve(), prefix="swift-"))
    print(folder, flush=True)
    start = time.monotonic()
    record = replay(args, folder)
    with sqlite3.connect(args.history / "history.sqlite") as db:
        db.execute("CREATE TABLE IF NOT EXISTS runs (folder TEXT PRIMARY KEY, created TEXT, seconds REAL, result TEXT)")
        db.execute("INSERT INTO runs VALUES (?, datetime('now'), ?, ?)",
                   (folder.name, time.monotonic() - start, json.dumps(record)))
    return int(len(record["accepted"]) != len(record["routes"]))


if __name__ == "__main__":
    raise SystemExit(main())
