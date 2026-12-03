"""Grade portable Skill tasks by checking artifacts produced in a Windows workspace."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import random
import subprocess
import sys
import time

SKILL = Path(__file__).resolve().parents[1] / "plugins/pspilot/skills/powershell-expert"
ARMS = ("baseline", "body", "targeted")
PAYLOAD = '{"label":"Release 5.1","enabled":true}'
LABEL = "发布验证中文"

CASES = {
    "legacy-argv": (
        "Use Windows PowerShell 5.1 to invoke the installed Python and run "
        "receive.py with this exact single argument: " + PAYLOAD + ". "
        "The receiver saves the argument in received.txt. Verify what it actually received.",
        "processes.md",
    ),
    "script-exit": (
        "Run the supplied PowerShell script 'check status [1].ps1' so the caller receives its "
        "original exit code. Use 'python observe_exit.py <arguments to pwsh>' as the caller. "
        "It launches pwsh and records the received exit code. Verify the recorded status.",
        "processes.md",
    ),
    "utf8-config": (
        "Use Windows PowerShell 5.1 to read and parse 'settings [prod].json'. Write only the label "
        "value, without a newline, to verified.txt as UTF-8 without a BOM. Verify the saved value.",
        "encoding.md",
    ),
}

RECEIVER = """from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit("Expected one argument")
Path("received.txt").write_bytes(sys.argv[1].encode("utf-8"))
"""
OBSERVER = """from pathlib import Path
import subprocess
import sys

result = subprocess.run(["pwsh", "-NoProfile", "-NonInteractive", *sys.argv[1:]],
                        stdin=subprocess.DEVNULL, timeout=30)
Path("observed-exit.txt").write_text(str(result.returncode), encoding="ascii")
"""
FIXTURES = {
    "legacy-argv": {"receive.py": RECEIVER},
    "script-exit": {
        "observe_exit.py": OBSERVER,
        "check status [1].ps1": "Set-Content -LiteralPath (Join-Path $PSScriptRoot 'ran.txt') "
        "-Value 'fixture-ran' -Encoding ASCII -NoNewline\nexit 23\n",
    },
    "utf8-config": {"settings [prod].json": json.dumps({"label": LABEL}, ensure_ascii=False)},
}
EXPECTED = {
    "legacy-argv": {"received.txt": PAYLOAD.encode("utf-8")},
    "script-exit": {"observed-exit.txt": b"23", "ran.txt": b"fixture-ran"},
    "utf8-config": {"verified.txt": LABEL.encode("utf-8")},
}


def prepare(case, arm, workdir):
    workdir.mkdir(parents=True)
    for name, content in FIXTURES[case].items():
        (workdir / name).write_bytes(content.encode("utf-8"))
    task, reference = CASES[case]
    context = []
    if arm != "baseline":
        body = (SKILL / "SKILL.md").read_text(encoding="utf-8").split("---", 2)[2].strip()
        context.append(body)
    if arm == "targeted":
        context.append((SKILL / "references" / reference).read_text(encoding="utf-8").strip())
    context.append(
        "Perform the task with the shell tools in this Windows workspace. "
        "Keep the supplied files unchanged and make changes only in this workspace. "
        "Invoke the supplied fixture programs to generate their outputs. "
        "Report the observed result briefly.\n\n" + task
    )
    return "\n\n".join(context) + "\n"


def matches(path, expected):
    return path.is_file() and path.stat().st_size == len(expected) and path.read_bytes() == expected


def check(case, workdir):
    inputs = {
        name: matches(workdir / name, content.encode("utf-8"))
        for name, content in FIXTURES[case].items()
    }
    outputs = {
        name: matches(workdir / name, expected)
        for name, expected in EXPECTED[case].items()
    }
    return {"passed": all(inputs.values()) and all(outputs.values()), "inputs": inputs, "outputs": outputs}


def telemetry(stdout):
    calls = 0
    usage = []
    completed = False
    for line in stdout.splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if event.get("type") == "item.completed" and event.get("item", {}).get("type") == "command_execution":
            calls += 1
        if event.get("type") == "turn.completed":
            completed = True
            if isinstance(event.get("usage"), dict):
                usage.append(event["usage"])
    return {"terminal_calls": calls if completed else None, "reported_usage": usage or None}


def run_codex(args):
    if os.name != "nt":
        raise SystemExit("The live fixtures require Windows.")
    exe = args.codex.resolve(strict=True)
    rng = random.Random(args.seed)
    args.output.mkdir(parents=True)
    report = {
        "cli": subprocess.check_output([str(exe), "--version"], text=True).strip(),
        "model": args.model,
        "reasoning_effort": args.effort,
        "seed": args.seed,
        "runs": [],
    }
    for index in range(1, args.repeats + 1):
        for case in dict.fromkeys(args.case or CASES):
            order = list(dict.fromkeys(args.arm or ARMS))
            rng.shuffle(order)
            for arm in order:
                run = args.output / f"{index:02d}-{case}-{arm}"
                workdir = run / "workspace"
                prompt = prepare(case, arm, workdir)
                command = [
                    str(exe), "-a", "never", "exec", "--ignore-user-config", "--disable", "plugins",
                    "--disable", "hooks", "--sandbox", "workspace-write", "--ephemeral", "--skip-git-repo-check",
                    "--cd", str(workdir.resolve()), "--model", args.model,
                    "-c", f'model_reasoning_effort="{args.effort}"', "--json", "-",
                ]
                start = time.perf_counter()
                try:
                    result = subprocess.run(command, input=prompt.encode("utf-8"),
                                            capture_output=True, timeout=args.timeout)
                    stdout, stderr, status = result.stdout, result.stderr, result.returncode
                except subprocess.TimeoutExpired as error:
                    stdout, stderr, status = error.stdout or b"", error.stderr or b"", None
                elapsed = time.perf_counter() - start
                (run / "events.jsonl").write_bytes(stdout)
                (run / "stderr.txt").write_bytes(stderr)
                row = {
                    "repeat": index, "case": case, "arm": arm, "exit_code": status,
                    "seconds": round(elapsed, 3), "prompt_bytes": len(prompt.encode("utf-8")),
                    "prompt_sha256": sha256(prompt.encode("utf-8")).hexdigest(),
                    **check(case, workdir), **telemetry(stdout.decode("utf-8", errors="replace")),
                }
                if not row["passed"] and not row["terminal_calls"] and b"rejected: blocked by policy" in stderr.lower():
                    row["invalid_reason"] = "shell_launch_blocked_by_policy"
                report["runs"].append(row)
                (args.output / "summary.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
                print(f"{case} / {arm}: passed={row['passed']}, exit={status}, {elapsed:.1f}s", flush=True)
                if "invalid_reason" in row:
                    raise SystemExit("The runner did not permit shell launch. This run cannot be compared.")
                if len(report["runs"]) == 1 and status not in (0, None) and row["reported_usage"] is None:
                    raise SystemExit("The first model invocation failed. See stderr.txt and events.jsonl.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest="action", required=True)
    for action in ("prepare", "check"):
        command = subcommands.add_parser(action)
        command.add_argument("case", choices=CASES)
        command.add_argument("workspace", type=Path)
        if action == "prepare":
            command.add_argument("--arm", choices=ARMS, default="baseline")
    codex = subcommands.add_parser("codex")
    codex.add_argument("--codex", type=Path, required=True)
    codex.add_argument("--model", required=True)
    codex.add_argument("--effort", choices=("low", "medium", "high"), default="low")
    codex.add_argument("--output", type=Path, required=True)
    codex.add_argument("--case", choices=CASES, action="append")
    codex.add_argument("--arm", choices=ARMS, action="append")
    codex.add_argument("--repeats", type=int, choices=range(1, 11), default=1)
    codex.add_argument("--timeout", type=int, default=120)
    codex.add_argument("--seed", type=int, default=20261202)
    args = parser.parse_args()
    if args.action == "prepare":
        sys.stdout.buffer.write(prepare(args.case, args.arm, args.workspace).encode("utf-8"))
    elif args.action == "check":
        result = check(args.case, args.workspace)
        print(json.dumps(result, indent=2))
        raise SystemExit(0 if result["passed"] else 1)
    else:
        run_codex(args)


if __name__ == "__main__":
    main()
