# Contributing to PSPilot

English and Chinese reports and pull requests are welcome. Use the PowerShell case form for reproducible failures, missed diagnostics, false positives, and installation problems. For a security vulnerability, follow the [security policy](SECURITY.md).

## Report a reproducible case

Include the actual shell and version, the shortest command that exhibits the problem, and the expected and observed results. An error ID, a rule ID, or the status received by the caller is often more useful than a full session transcript. Redact identifiers and secrets while preserving the quotes, whitespace, and characters that trigger the behavior. A similar command that should succeed helps prevent false positives. Label deliberately constructed examples and describe the versions you actually tested.

## Build and check changes

Use a clean source checkout with PowerShell 7, Windows PowerShell 5.1, Node.js 20+, and Python 3.10+. The Windows workflow uses Node.js 24 and Python 3.11. Install ripgrep to exercise the search-scope example.

```powershell
npm.cmd ci
npm.cmd run build
pwsh -NoProfile -NonInteractive -File ./tests/unit/run.ps1
powershell.exe -NoProfile -NonInteractive -File ./tests/unit/run.ps1
python ./tests/integration/skill_examples.py
npm.cmd test
python ./scripts/package.py
```

- Keep the Skill entry point concise and add task-specific detail to the linked references. Exercise changed examples in the shell or process where the behavior occurs.
- For validator changes, add the failing command and a valid comparison to `tests/unit/cases.json`. Treat submitted commands and output as data. Use isolated fixtures for tests that touch the filesystem.
- Update the English and Chinese READMEs together when an installation step or user-facing capability changes. Keep generated bundles, release archives, and local logs out of the commit.

See the [architecture](docs/architecture.md), [test guide](docs/evaluation.md), and [release procedure](docs/releasing.md).
