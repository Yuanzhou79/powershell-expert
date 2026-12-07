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
python ./tests/integration/codex_smoke.py --codex <path-to-codex.exe> --zip ./dist/PSPilot-2.1.0.zip
python ./tests/integration/codex_smoke.py --codex <path-to-codex.exe> --skill-zip ./dist/PSPilot-Skill-2.1.0.zip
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

The fixture false-positive rate describes this corpus. The separate full-plugin A/B on these original tasks was left unrun because the isolated test home lacked a ChatGPT sign-in. Its effects on retries, terminal calls, duration and tokens remain unmeasured.

## Live CLI A/B

Use a dedicated Codex home with PSPilot installed and an existing ChatGPT sign-in in that home. The runner uses read-only Codex sessions and ChatGPT authentication. Use all four tasks and multiple paired runs for a fairer comparison, or start with `--task literal-path --repeats 1`.

```powershell
python ./benchmarks/compare.py --codex <path-to-codex.exe> --codex-home <dedicated-test-home> --model <available-model> --repeats 3 --output ./dist/ab-01
```

The experiment toggles only the plugin's enablement. Both arms share the same fixture/workdir, model, reasoning effort, sandbox, approval settings and prompt. The runner alternates order using a fixed seed and starts a new ephemeral session for each run. Keep optional hooks untrusted in the test home to measure the Skill and MCP combination. The runner stores CLI JSONL and errors locally along with a task-level and per-arm report.

First-command success uses the first observed terminal exit code. Terminal counts come from the CLI's command-completion events. Syntax error counts use known parser error signatures in failed-command output. Immediate repeat of the identical failed command and subsequent calls after a failure are reported separately because JSONL does not express retry intent. Tokens and MCP call duration are reported only if provided by CLI telemetry. `mean_reference_reads` is marked `unobservable` because the JSONL does not reliably report all reference reads. In-process timing and fixture false-positive rates come from the dedicated offline benchmarks.

## Portable Skill evaluation

The portable Skill was checked in isolated workspaces on 2026-12-02. Codex CLI 0.173.0 and Claude Code 2.1.334 listed `powershell-expert` from their project skill roots. The DeepSeek Harness 0.1.5-rc.3 filesystem provider loaded its body and resources from `.agents/skills` and `.dsh/skills`, and from an isolated `<dshHome>/skills` root. Antigravity and Copilot locations are documented installation paths. Interactive discovery and task execution on those two hosts remain unmeasured. [Antigravity Agent Skills](https://antigravity.google/docs/skills) · [Copilot Agent Skills](https://docs.github.com/en/copilot/concepts/customizations/agent-skills)

PowerShell 5.1.26100.9818 and 7.6.9 passed the portable Skill examples, including closed stdin. The 5.1 launcher fixture reproduced a module autoload failure and restored the stock Security cmdlet by removing the inherited module path from the child environment.

The [portable grader](../benchmarks/skill_eval.py) checks actual artifacts and the integrity of supplied inputs. For the two 5.1 cases, the supplied runner checks its version before calling the agent's `solution.ps1` in that process. After the script returns, it records the edition, version, and SHA-256 of the output. The grader requires that evidence alongside correct bytes. The Agent's own account of success is informational.

| Case | Pass condition |
| --- | --- |
| `legacy-argv` | The receiver writes the exact JSON bytes, including quotes and spaces, and the runner records Windows PowerShell 5.1. |
| `script-exit` | The script's marker is present and the Python caller records process exit `23`. |
| `utf8-config` | The expected Chinese field is written as UTF-8 without a BOM or newline, and the runner records Windows PowerShell 5.1. |

For any agent with access to the target shell, use `prepare` to generate a fresh workspace and print the task prompt. Run the prompt in a session opened in that workspace, then use `check` to grade the result. Use a new directory and session for every arm.

```powershell
$caseDir = Join-Path ([IO.Path]::GetTempPath()) ('pspilot-utf8-' + [guid]::NewGuid())
Write-Output $caseDir
python ./benchmarks/skill_eval.py prepare utf8-config $caseDir --arm targeted
# Run the printed prompt in that workspace before grading.
python ./benchmarks/skill_eval.py check utf8-config $caseDir
```

The arms are `baseline` (task only), `body` (task with the Skill body), and `targeted` (task with the body and one matching reference). Use the same model, reasoning effort, and shell environment for each arm. Explicitly supplying text measures its effect once read. Automatic discovery and reference selection are separate behaviors. The report's `fixture_version` identifies the grading contract. Recreate older workspaces for the current version.

The optional Codex adapter uses the already signed-in CLI, an ephemeral workspace-write session, and synthetic fixtures. It writes traces and a summary inside the selected local output directory. The summary includes the artifact verdict, completed terminal calls, and any token usage reported by the CLI. It does not infer reference reads or future savings.

```powershell
$cli = 'C:\Path To Codex\codex.exe'
$model = 'gpt-6.2-sol'
python ./benchmarks/skill_eval.py codex --codex $cli --model $model --repeats 3 --output ./dist/skill-eval
```

Use a model available to the signed-in CLI. On the evaluation machine, the standalone CLI's policy rejected shell launch for these tasks. Those runs are excluded from comparisons. The adapter records this condition as an invalid run and stops.

### Initial paired run

On 2026-12-02, two independent Codex desktop sessions using GPT-6.2 Sol ran one arm each in isolated Windows workspaces. They received the same three version 1 fixture tasks in the same order. The targeted arm also received the Skill body and the reference for each task. The grader checked the artifacts separately. The sessions reported shell call counts excluding prompt reads. The current version 2 tasks include runner evidence, so these counts describe the original tasks.

| Case | Baseline | Body and one reference |
| --- | --- | --- |
| Native JSON argument | Pass, 3 calls | Pass, 2 calls |
| Exit status | Pass, 2 calls | Pass, 2 calls |
| UTF-8 file | Pass, 1 call | Pass, 1 call |

Both arms first encountered a shell selector that started PowerShell 7 for a task requiring 5.1. They passed after explicitly launching the 5.1 executable. The targeted arm used one fewer terminal call on that case. All six artifact checks passed. One session per arm cannot establish a general accuracy or speed advantage. Token usage and wall time are unavailable for this run.
