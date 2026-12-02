# Security policy

Maintainers triage reports against the latest released PSPilot version. Include the affected PSPilot and Codex versions, shell and edition, and whether you used the standalone Skill or the full plugin.

## Report a vulnerability privately

Open **Security and quality → Report a vulnerability** on the GitHub repository. Include the smallest redacted reproduction, the expected behavior, the observed impact, and any relevant permissions. Keep credentials, private paths and raw session logs out of the report. If private reporting is unavailable, open an issue asking the maintainers for a private contact without including vulnerability details. [GitHub private reporting guide](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately)

## Execution boundary

The standalone Skill supplies instructions and examples. The MCP server exposes read-only analysis tools. The optional Codex Hooks require trust and return advisory findings. Command execution and approvals belong to the Codex native terminal. The repository issue form accepts ordinary compatibility problems and incorrect diagnostics. [Architecture](docs/architecture.md)
