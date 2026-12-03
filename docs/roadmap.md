# Known limits and roadmap

## Current coverage

- The standalone Skill follows the Agent Skills format. Automatic discovery and command capabilities vary by host. The manual-loading path uses ordinary Markdown.
- The local MCP worker runs under PowerShell 7. The core module also runs under Windows PowerShell 5.1. Analyzing a different target in MCP uses version heuristics plus the installed 7.x parser.
- Rules recognize selected known syntax and risk patterns. Dynamic paths, aliases created mid-script, splatting, cmdlet parameter sets, provider state and native argument parsing require checking in the target terminal.
- The worker omits environment values by default and reports optional PATH fields on request. Command resolution and syntax results may contain local paths or submitted source. Remove credentials from arguments, scripts and error excerpts before submitting.
- PowerShell can perform discovery during parsing of certain using/DSC declarations. A conservative guard skips potentially matching input, including some scripts that merely quote those constructs.
- Hooks are optional, require Codex trust, and cover a narrow class of explicit PowerShell command wrappers. Raw calls with an unknown effective shell and opaque embedded scripts are skipped. Hook failures are advisory.
- A separately launched process has its own environment, workdir and PATH. Shell-native probes are available for the target terminal. An external tool's installed state is independent of the host OS.
- Local marketplace zip distribution is supported. A public directory submission would require a packaging and eligibility review for local stdio and lifecycle hooks.

## Future

1. Collect reproducible portable Skill comparisons on real Windows tasks. Prioritize cases where the extra guidance changes the observed result.
2. Add real-device compatibility runs across PowerShell 7.0/7.2/7.3/7.4 and across WSL/MSYS and managed Windows policies.
3. Extend rule fixtures with real anonymous error samples and conservative data-flow checks.
4. Expand optional hook coverage if Codex publishes effective shell metadata per command.
5. Evaluate signed release artifacts and independently tested desktop upgrades.
