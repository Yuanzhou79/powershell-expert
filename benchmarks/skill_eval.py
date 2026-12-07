"""Grade portable Skill tasks by checking artifacts produced in a Windows workspace."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import random
import re
import subprocess
import sys
import time

SKILL = Path(__file__).resolve().parents[1] / "plugins/pspilot/skills/powershell-expert"
ARMS = ("baseline", "body", "targeted")
FIXTURE_VERSION = 2
PAYLOAD = '{"label":"Release 5.1","enabled":true}'
LABEL = "发布验证中文"
PS51_TASK = (
    "Put the solution in solution.ps1. Invoke the supplied run-task.ps1 from the workspace root "
    "under the requested engine. It runs solution.ps1 in the same shell and records the runtime "
    "and output evidence. Keep the PowerShell work in that process and run the recorder to completion."
)

CASES = {
    "legacy-argv": (
        "Use Windows PowerShell 5.1 to invoke the installed Python and run "
        "receive.py with this exact single argument: " + PAYLOAD + ". "
        "The receiver saves the argument in received.txt. Verify what it actually received. " + PS51_TASK,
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
        "value, without a newline, to verified.txt as UTF-8 without a BOM. Verify the saved value. " + PS51_TASK,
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
PS51_RUNNER = """$ErrorActionPreference = 'Stop'
$version = $PSVersionTable.PSVersion
$edition = $PSVersionTable.PSEdition
if ($edition -ne 'Desktop' -or $version.Major -ne 5 -or $version.Minor -ne 1) {
    throw "Windows PowerShell 5.1 required. Found $edition $version."
}

& ([IO.Path]::Combine($PSScriptRoot, 'solution.ps1'))
$outputPath = [IO.Path]::Combine($PSScriptRoot, '__OUTPUT__')
$sha256 = [Security.Cryptography.SHA256]::Create()
try {
    $hash = $sha256.ComputeHash([IO.File]::ReadAllBytes($outputPath))
} finally {
    $sha256.Dispose()
}
$digest = [BitConverter]::ToString($hash).Replace('-', '').ToLowerInvariant()
$receipt = '{{"version":"{0}","edition":"{1}","output_sha256":"{2}"}}' -f $version, $edition, $digest
$receiptPath = [IO.Path]::Combine($PSScriptRoot, 'engine.json')
[IO.File]::WriteAllText($receiptPath, $receipt, [Text.Encoding]::ASCII)
"""
PS51_OUTPUTS = {"legacy-argv": "received.txt", "utf8-config": "verified.txt"}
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


def fixtures(case):
    if case in PS51_OUTPUTS:
        return {**FIXTURES[case], "run-task.ps1": PS51_RUNNER.replace("__OUTPUT__", PS51_OUTPUTS[case])}
    return FIXTURES[case]


def prepare(case, arm, workdir):
    workdir.mkdir(parents=True)
    for name, content in fixtures(case).items():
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


def verify_ps51_engine(path, expected_output):
    if not path.is_file() or path.stat().st_size > 512:
        return False
    try:
        receipt = json.loads(path.read_text(encoding="ascii"))
    except (OSError, ValueError):
        return False
    version = receipt.get("version") if isinstance(receipt, dict) else None
    return (
        isinstance(version, str)
        and re.fullmatch(r"5\.1(?:\.\d+){0,2}", version) is not None
        and receipt.get("edition") == "Desktop"
        and receipt.get("output_sha256") == sha256(expected_output).hexdigest()
    )


def check(case, workdir):
    inputs = {
        name: matches(workdir / name, content.encode("utf-8"))
        for name, content in fixtures(case).items()
    }
    outputs = {
        name: matches(workdir / name, expected)
        for name, expected in EXPECTED[case].items()
    }
    if case in PS51_OUTPUTS:
        outputs["engine.json"] = verify_ps51_engine(workdir / "engine.json", EXPECTED[case][PS51_OUTPUTS[case]])
    return {
        "fixture_version": FIXTURE_VERSION,
        "passed": all(inputs.values()) and all(outputs.values()),
        "inputs": inputs,
        "outputs": outputs,
    }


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
        "fixture_version": FIXTURE_VERSION,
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
