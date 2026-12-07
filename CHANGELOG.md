# Changelog

## Unreleased

- Name the requested PowerShell executable explicitly for version-sensitive work and verify the engine in that same process.
- Require output-bound evidence from Windows PowerShell 5.1 for the two portable compatibility tasks.

## 2.1.0

- Make the standalone Skill portable across Agent Skills hosts. Keep installation and host-specific tool names in optional guides, with manual file-based loading for other agents.
- Route focused PowerShell failures to a single reference. Add runner guidance for module path inheritance, noninteractive stdin, output decoding, and exit status.
- Add host-neutral correctness tasks with independent checks for the received argument, child exit status, and UTF-8 output bytes.

## 2.0.0

- Make the PowerShell Skill the primary entry point. Use the native terminal for routine commands and load targeted guidance for uncertain or cross-process tasks.
- Add case-driven guidance for argument fidelity, exit status propagation, file and process encoding, module autoload failures, search scope, and empty results.
- Add a standalone Skill ZIP and reproducible Windows checks for the documented command patterns.

## 0.1.0

- Add the Windows PowerShell skill and shell-native probe guidance.
- Add profile-free environment inspection, command resolution, and static AST analysis.
- Add read-only local MCP tools for validation, suggestions and error diagnosis.
- Add opt-in Codex diagnostic hooks, CLI installation scripts and a local marketplace release.
- Add versioned fixtures, protocol smoke tests, and performance evaluation tooling.
