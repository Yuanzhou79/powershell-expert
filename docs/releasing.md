# GitHub release procedure

## First repository upload

Create a public GitHub repository and import the PSPilot source directory with `main` as the default branch. Include the hidden `.github/` and `.agents/` directories. Commit source, the dependency lockfile and the license. The repository's [.gitignore](../.gitignore) excludes generated bundles, local dependencies, release artifacts, and common local state. Folder uploads should use the clean source export so files ignored by Git cannot be selected by mistake.

Enable private vulnerability reporting in the GitHub repository and verify that **Report a vulnerability** appears on its security page. [GitHub configuration guide](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository)

## Build and publish the release assets

1. Check that the package version, plugin manifest, MCP server version and changelog agree. For 2.0.0, tag the reviewed commit `v2.0.0`.
2. Open the **Windows checks** run for that tag. Wait for the job to pass, then download and extract the `PSPilot-release-assets` workflow artifact. The workflow verifies the tag, tests both PowerShell editions, and checks the ZIP contents and checksums.
3. Create a draft GitHub Release for the same tag with the corresponding [changelog](../CHANGELOG.md) entry. Attach the four files below from the artifact. Review the draft and publish it when ready. [GitHub release guide](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)

| File | Purpose |
| --- | --- |
| `PSPilot-Skill-2.0.0.zip` | Standalone Skill and references |
| `PSPilot-Skill-2.0.0.zip.sha256` | Standalone archive checksum |
| `PSPilot-2.0.0.zip` | Full local marketplace plugin, including the bundled MCP server |
| `PSPilot-2.0.0.zip.sha256` | Full plugin archive checksum |

GitHub also generates source archives for the tag. For installation, direct users to the named assets and the [installation guide](../README.md). The Actions workflow publishes workflow artifacts with read-only repository permissions. A maintainer creates and publishes the Release.

To reproduce the tagged build in a clean checkout with dependencies installed, run the [test suite](evaluation.md) and then build and package.

```powershell
npm.cmd run build
python ./scripts/package.py --tag v2.0.0
```
