"""Build versioned Codex marketplace and portable Agent Skill ZIPs with SHA-256 sidecars."""
import argparse
from hashlib import sha256
from pathlib import Path
import json
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = ROOT / "plugins" / "pspilot"
MANIFEST = PLUGIN / ".codex-plugin" / "plugin.json"
SKILL = PLUGIN / "skills" / "powershell-expert"
SKILL_FILES = (
    "SKILL.md",
    "references/commands.md", "references/encoding.md",
    "references/processes.md", "references/recovery.md",
    "references/launcher.md",
    "references/hosts/index.md", "references/hosts/antigravity.md",
    "references/hosts/claude-code.md", "references/hosts/codex.md", "references/hosts/copilot.md",
    "references/hosts/dsh.md",
    "scripts/probe-bash.sh", "scripts/probe-cmd.cmd",
)
PLUGIN_FILES = (
    ".codex-plugin/plugin.json", ".mcp.json", "LICENSE", "THIRD-PARTY-NOTICES.txt",
    "hooks/dispatch.mjs", "hooks/hooks.json",
    "mcp-server/server.bundle.mjs", "mcp-server/worker.mjs", "mcp-server/worker.ps1",
    "src/Diagnostics.ps1", "src/Environment.ps1", "src/PSPilot.psm1",
    "src/Rules.ps1", "src/Validation.ps1",
)
REPOSITORY_FILES = (
    ".agents/plugins/marketplace.json", ".gitignore", "LICENSE", "CHANGELOG.md",
    "README.md", "README.zh-CN.md", "CONTRIBUTING.md", "SECURITY.md",
    "scripts/install.ps1", "scripts/uninstall.ps1",
    "benchmarks/compare.py", "benchmarks/skill_eval.py", "benchmarks/tasks.json",
    "docs/architecture.md", "docs/evaluation.md", "docs/releasing.md", "docs/roadmap.md",
)


def write_archive(filename, members):
    for path, _ in members:
        if not path.is_file() or not path.resolve().is_relative_to(ROOT):
            raise ValueError(f"Unexpected package input: {path}")
    output = ROOT / "dist" / filename
    output.parent.mkdir(exist_ok=True)
    with ZipFile(output, "w", compression=ZIP_DEFLATED, compresslevel=9) as archive:
        for path, name in sorted(members):
            member = ZipInfo(name)
            member.compress_type = ZIP_DEFLATED
            archive.writestr(member, path.read_bytes(), compresslevel=9)
    digest = sha256(output.read_bytes()).hexdigest()
    output.with_suffix(".zip.sha256").write_text(f"{digest}  {output.name}\n", encoding="ascii")
    print(f"{output} ({output.stat().st_size:,} bytes)\nSHA-256 {digest}")


def build(tag=None):
    version = json.loads(MANIFEST.read_text(encoding="utf-8"))["version"]
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?", version):
        raise ValueError(f"Invalid plugin version: {version}")
    package = json.loads((ROOT / "package.json").read_text(encoding="utf-8"))
    lock = json.loads((ROOT / "package-lock.json").read_text(encoding="utf-8"))
    if any(metadata["version"] != version for metadata in (package, lock, lock["packages"][""])):
        raise ValueError("The plugin manifest, package.json and package-lock.json must agree.")
    if tag is not None and tag != f"v{version}":
        raise ValueError(f"Release tag {tag!r} must match v{version}.")

    skill_paths = [SKILL / name for name in SKILL_FILES]
    paths = [*(ROOT / name for name in REPOSITORY_FILES), *(PLUGIN / name for name in PLUGIN_FILES),
             *skill_paths]
    write_archive(f"PSPilot-{version}.zip",
                  [(path, "PSPilot/" + path.relative_to(ROOT).as_posix()) for path in paths])
    skill_members = [(path, path.relative_to(SKILL.parent).as_posix()) for path in skill_paths]
    write_archive(f"PSPilot-Skill-{version}.zip", [*skill_members, (ROOT / "LICENSE", "LICENSE")])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="Require the Git tag to match the plugin version.")
    args = parser.parse_args()
    try:
        build(tag=args.tag)
    except ValueError as error:
        parser.error(str(error))
