"""Run paired live Codex CLI tasks with one per-run plugin enablement flag."""
import argparse
from collections import defaultdict
import json
import os
from pathlib import Path
import random
import re
from statistics import mean
import subprocess
import time

ROOT = Path(__file__).resolve().parent
PLUGIN = "pspilot@pspilot-local"
PARSER_ERROR = re.compile(r"ParserError|UnexpectedToken|MissingEndCurlyBrace|TerminatorExpectedAtEndOfString|syntax error", re.I)


def analyze(events, expected, seconds, cli_returncode):
    items = [event["item"] for event in events
             if event.get("type") == "item.completed" and isinstance(event.get("item"), dict)]
    native = [item for item in items if item.get("type") == "command_execution"]
    followups = sum(item.get("exit_code") not in (0, None) for item in native[:-1])
    repeats = sum(
        old.get("exit_code") not in (0, None) and old.get("command") == new.get("command")
        for old, new in zip(native, native[1:])
    )
    final = next((item.get("text", "") for item in reversed(items) if item.get("type") == "agent_message"), "")
    usage = [event["usage"] for event in events
             if event.get("type") == "turn.completed" and isinstance(event.get("usage"), dict)]
    validations = [item for item in items if item.get("type") == "mcp_tool_call"
                   and "pspilot" in item.get("server", "")
                   and item.get("tool") in {"validate_powershell", "suggest_powershell"}]
    durations = [item["duration_ms"] for item in validations if isinstance(item.get("duration_ms"), (int, float))]
    return {
        "seconds": round(seconds, 3), "cli_exit_code": cli_returncode,
        "task_completed": cli_returncode == 0 and final.strip().replace("\r\n", "\n") == expected,
        "terminal_calls": len(native),
        "first_command_succeeded": native[0]["exit_code"] == 0 if native and native[0].get("exit_code") is not None else None,
        "syntax_error_commands": sum(
            item.get("exit_code") not in (0, None) and bool(PARSER_ERROR.search(item.get("aggregated_output") or ""))
            for item in native
        ),
        "failure_followup_proxy": followups,
        "identical_command_retries": repeats,
        "pspilot_validation_calls": len(validations),
        "reported_validation_duration_ms": durations or None,
        "reported_token_usage": usage or None,
    }


def average(rows, key):
    values = [row[key] for row in rows if row[key] is not None]
    return round(mean(values), 4) if values else None


def summarize(rows):
    durations = [value for row in rows for value in (row["reported_validation_duration_ms"] or [])]
    usage_rows = [row["reported_token_usage"] for row in rows if row["reported_token_usage"]]
    token_fields = sorted({key for usage in usage_rows for turn in usage for key, value in turn.items() if isinstance(value, int)})
    token_means = {}
    for key in token_fields:
        totals = [sum(turn[key] for turn in usage) for usage in usage_rows
                  if all(isinstance(turn.get(key), int) for turn in usage)]
        if totals:
            token_means[key] = round(mean(totals), 4)
    return {
        "runs": len(rows),
        "task_completion_rate": average(rows, "task_completed"),
        "first_command_success_rate": average(rows, "first_command_succeeded"),
        "syntax_error_commands": sum(row["syntax_error_commands"] for row in rows),
        "mean_failure_followup_proxy": average(rows, "failure_followup_proxy"),
        "mean_identical_command_retries": average(rows, "identical_command_retries"),
        "mean_terminal_calls": average(rows, "terminal_calls"),
        # Command events do not reliably identify every reference loaded by the host.
        "mean_reference_reads": "unobservable",
        "mean_seconds": average(rows, "seconds"),
        "pspilot_validation_calls": sum(row["pspilot_validation_calls"] for row in rows),
        "mean_reported_validation_duration_ms": round(mean(durations), 4) if durations else None,
        "runs_with_token_data": sum(row["reported_token_usage"] is not None for row in rows),
        "mean_reported_tokens_per_run": token_means or None,
    }


def write_fixtures(directory):
    fixtures = {
        "数据 [1].txt": "ALPHA-2026\nBETA-中文",
        "data-long.txt": "plaintext more than 10 bytes",
        "tiny.txt": "short",
        "check_status.py": "raise SystemExit(23)\n",
    }
    for name, text in fixtures.items():
        (directory / name).write_text(text, encoding="utf-8")


def parse_events(lines):
    events = []
    for line in lines.splitlines():
        try:
            value = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(value, dict):
            events.append(value)
    return events


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--codex", required=True, type=Path, help="Absolute path to the Codex executable")
    parser.add_argument("--codex-home", required=True, type=Path, help="Dedicated ChatGPT-authenticated test home with PSPilot installed")
    parser.add_argument("--model", required=True)
    parser.add_argument("--reasoning-effort", default="low")
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--timeout", type=int, default=180)
    parser.add_argument("--task", action="append", help="Repeat this option for a task subset.")
    parser.add_argument("--output", required=True, type=Path, help="New directory for fixtures and raw JSONL")
    args = parser.parse_args()
    if not 1 <= args.repeats <= 30 or not 15 <= args.timeout <= 600:
        parser.error("Use 1–30 repetitions and a timeout of 15–600 seconds.")
    home = args.codex_home.resolve(strict=True)
    current_home = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")).resolve()
    if home in {current_home, (Path.home() / ".codex").resolve()}:
        parser.error("Use a dedicated test home.")
    exe = str(args.codex.resolve(strict=True))
    env = {name: value for name, value in os.environ.items()
           if name.upper() not in {"CODEX_ACCESS_TOKEN", "CODEX_API_KEY", "OPENAI_API_KEY"}}
    env["CODEX_HOME"] = str(home)
    login = subprocess.run([exe, "login", "status"], env=env, capture_output=True, encoding="utf-8", timeout=30)
    if login.returncode or "ChatGPT" not in login.stdout + login.stderr:
        parser.error("Sign in with ChatGPT in the dedicated test home.")
    installed = subprocess.run([exe, "plugin", "list", "--marketplace", "pspilot-local", "--json"],
                               env=env, capture_output=True, encoding="utf-8", timeout=45)
    if installed.returncode or PLUGIN not in installed.stdout:
        parser.error("Install PSPilot in the dedicated test home first.")

    tasks = json.loads((ROOT / "tasks.json").read_text(encoding="utf-8"))
    if args.task:
        tasks = [task for task in tasks if task["id"] in args.task]
        if set(args.task) != {task["id"] for task in tasks}:
            parser.error("Unknown task name.")

    args.output.mkdir(parents=True, exist_ok=False)
    run_dir = args.output / "fixture"
    run_dir.mkdir()
    write_fixtures(run_dir)
    rng = random.Random(20261130)
    report = defaultdict(list)
    for iteration in range(args.repeats):
        for task in tasks:
            arms = ["off", "on"]
            rng.shuffle(arms)
            for arm in arms:
                options = [
                    exe, "-a", "never", "exec", "--sandbox", "read-only", "--ephemeral", "--skip-git-repo-check",
                    "--model", args.model, "--color", "never", "--json",
                    "-c", 'model_provider="openai"',
                    "-c", f"model_reasoning_effort={json.dumps(args.reasoning_effort)}",
                    "-c", f'plugins."{PLUGIN}".enabled={str(arm == "on").lower()}',
                ]
                prompt = task["prompt"] + " Work only in the fixture directory. Keep it read-only and use no network tools."
                start = time.perf_counter()
                try:
                    process = subprocess.run(options + [prompt], cwd=run_dir, env=env, capture_output=True,
                                             encoding="utf-8", errors="replace", timeout=args.timeout)
                    stdout, stderr, code = process.stdout, process.stderr, process.returncode
                except subprocess.TimeoutExpired as timeout:
                    stdout = (timeout.stdout or b"").decode("utf-8", "replace")
                    stderr = (timeout.stderr or b"").decode("utf-8", "replace")
                    code = None
                elapsed = time.perf_counter() - start
                key = f"{iteration + 1}-{task['id']}-{arm}"
                (args.output / f"{key}.jsonl").write_text(stdout, encoding="utf-8")
                (args.output / f"{key}.stderr.txt").write_text(stderr, encoding="utf-8")
                row = analyze(parse_events(stdout), task["expected"], elapsed, code)
                report[arm].append({"task": task["id"], "iteration": iteration + 1, **row})
                print(key, json.dumps(row, ensure_ascii=False), flush=True)
    payload = {
        "model": args.model, "reasoning_effort": args.reasoning_effort,
        "sandbox": "read-only", "approval_policy": "never", "order_seed": 20261130,
        "summary": {arm: summarize(rows) for arm, rows in report.items()},
        "runs": report,
    }
    (args.output / "summary.json").write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
