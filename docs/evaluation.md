# Verification and evaluation

## Reproduce the offline checks

Run the commands in the source repository root after building the Node bundle.

```powershell
pwsh -NoProfile -File ./tests/unit/run.ps1
powershell.exe -NoProfile -File ./tests/unit/run.ps1
npm.cmd test
python ./tests/integration/skill_examples.py
pwsh -NoProfile -File ./benchmarks/validate.ps1 -Iterations 10
node ./benchmarks/stdio.mjs 20
python ./scripts/package.py
python ./tests/integration/codex_smoke.py --codex <path-to-codex.exe> --zip ./dist/PSPilot-2.0.0.zip
python ./tests/integration/codex_smoke.py --codex <path-to-codex.exe> --skill-zip ./dist/PSPilot-Skill-2.0.0.zip
```

Unit tests pass command strings to the parser. MCP security tests use temporary fixtures and verify that submitted writes, removals, scripts and modules leave the sentinel files untouched. Smoke tests create a fresh local Codex home and install the release there. The tests retain their fixtures for inspection.

The Skill checks run real Windows PowerShell 5.1 and PowerShell 7 processes. They verify the receiver's JSON argument, outer process exit status, file bytes and decoded text, separate stdout and stderr encodings, empty versus missing directories, module autoload diagnosis, and search scope. The standalone smoke test checks Skill registration without loading the plugin. These checks cover command behavior and discovery. Measuring model decisions, tool counts, or task latency requires a live model evaluation.

On 2026-12-02 the Skill examples passed on Windows PowerShell 5.1.26100.9818 and PowerShell 7.6.9. The standalone package was discovered as `powershell-expert` in Codex CLI 0.173.0 and the desktop-bundled Codex 0.171.0-alpha.13.2.

## Local measurements

Measured on 2026-11-30 under Windows 11 x64 with PowerShell 7.6.9 and Node.js 24.14.0.

| Check | Observed result |
|---|---|
| In-process static validation | 1,520 measurements across 152 cases. Median 8.33 ms, p95 16.34 ms. Discovery disabled. |
| Accuracy against the checked-in labels | 0 of 81 clean cases flagged. All 55 expected rule cases matched their labeled rule. |
| MCP via the official SDK and stdio | 20 requests. Cold validation 1,185.11 ms. Warm median 50.28 ms and p95 77.25 ms over 19 requests. SDK handshake 154.44 ms. |

PowerShell 7.6.9 passed 170 checks and Windows PowerShell 5.1.26100.9818 passed 160. Both run against 157 validation fixtures, with version-specific skips on 5.1. Codex CLI 0.167.0 and the desktop-bundled 0.171.0-alpha.13.2 both discovered the installed Skill, listed all five MCP tools after handshake, and reported both optional hooks as untrusted. Hook handlers were also exercised with recorded-shape payloads through their actual launcher command. Upgrade, rollback and uninstall paths were tested with a CLI mock because the official commands can remove prior managed cache contents.

The fixture false-positive rate describes this corpus. A real Codex model A/B was not run because the isolated test home had no ChatGPT sign-in. The plugin's effect on retries, terminal calls, first-command success, task duration and tokens remains unmeasured.

## Live CLI A/B

Use a dedicated Codex home with PSPilot installed and an existing ChatGPT sign-in in that home. The runner uses read-only Codex sessions and ChatGPT authentication. Use all four tasks and multiple paired runs for a fairer comparison, or start with `--task literal-path --repeats 1`.

```powershell
python ./benchmarks/compare.py --codex <path-to-codex.exe> --codex-home <dedicated-test-home> --model <available-model> --repeats 3 --output ./dist/ab-01
```

The experiment toggles only the plugin's enablement. Both arms share the same fixture/workdir, model, reasoning effort, sandbox, approval settings and prompt. The runner alternates order using a fixed seed and starts a new ephemeral session for each run. Keep optional hooks untrusted in the test home to measure the Skill and MCP combination. The runner stores CLI JSONL and errors locally along with a task-level and per-arm report.

First-command success uses the first observed terminal exit code. Terminal counts come from the CLI's command-completion events. Syntax error counts use known parser error signatures in failed-command output. Immediate repeat of the identical failed command and subsequent calls after a failure are reported separately because JSONL does not express retry intent. Tokens and MCP call duration are reported only if provided by CLI telemetry. In-process timing and fixture false-positive rates come from the dedicated offline benchmarks.
