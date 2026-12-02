"""Check PSPilot discovery as a standalone Skill or full plugin in a fresh Codex home."""
import argparse
import json
import os
from pathlib import Path
import queue
import subprocess
import tempfile
from threading import Thread
from zipfile import ZipFile

PLUGIN = "pspilot@pspilot-local"
TOOLS = {"detect_shell", "diagnose_error", "resolve_command", "suggest_powershell", "validate_powershell"}


def read_jsonl(stream, messages):
    try:
        for line in stream:
            messages.put(json.loads(line))
    finally:
        messages.put(None)


def app_checks(exe, env, workdir, standalone=False):
    messages = queue.Queue()
    with subprocess.Popen(
        [exe, "app-server", "--listen", "stdio://"], cwd=workdir, env=env,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, encoding="utf-8",
    ) as process:
        Thread(target=read_jsonl, args=(process.stdout, messages), daemon=True).start()

        def send(method, params=None, request_id=None):
            message = {"method": method}
            if params is not None:
                message["params"] = params
            if request_id is not None:
                message["id"] = request_id
            process.stdin.write(json.dumps(message) + "\n")
            process.stdin.flush()
            if request_id is None:
                return None
            while True:
                decoded = messages.get(timeout=40)
                if decoded is None:
                    raise RuntimeError(f"App server exited before {method}")
                if decoded.get("id") == request_id:
                    if "error" in decoded:
                        raise RuntimeError(f"{method}: {decoded['error']}")
                    return decoded["result"]

        try:
            send("initialize", {"clientInfo": {"name": "PSPilot smoke", "version": "2.0.0"}}, 1)
            send("initialized")
            skills = send("skills/list", {"cwds": [str(workdir)], "forceReload": True}, 2)
            skill = next((skill["name"]
                          for item in skills["data"] for skill in item.get("skills", [])
                          if skill["name"].split(":")[-1] == "powershell-expert"), None)
            assert skill, "PSPilot skill was not reported by skills/list."
            status = send("mcpServerStatus/list", {"detail": "toolsAndAuthOnly"}, 3)
            addon = next((item for item in status["data"] if "pspilot" in item["name"]), None)
            hooks = send("hooks/list", {"cwds": [str(workdir)]}, 4)
            records = [item for group in hooks["data"] for item in group.get("hooks", []) if "pspilot" in json.dumps(item).lower()]
            if standalone:
                assert skill == "powershell-expert" and not addon and not records, (skill, addon, records)
                return {"skill": skill, "mcp_tools": [], "hooks": {}}
            assert addon and set(addon["tools"]) == TOOLS, status
            assert len(records) == 2, "Expected the plugin's two diagnostic hooks."
            hook_states = {record["eventName"]: record["trustStatus"] for record in records}
            assert hook_states == {"preToolUse": "untrusted", "postToolUse": "untrusted"}, hook_states
            return {"skill": skill, "mcp_server": addon["name"], "mcp_tools": sorted(TOOLS),
                    "hooks": hook_states}
        finally:
            process.stdin.close()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(timeout=10)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--codex", required=True, help="Absolute path to the real Codex executable")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--marketplace", type=Path)
    source.add_argument("--zip", type=Path)
    source.add_argument("--skill-zip", type=Path)
    args = parser.parse_args()
    exe = str(Path(args.codex).resolve(strict=True))
    fixture = Path(tempfile.mkdtemp(prefix="PSPilot smoke 中文 "))
    # A new home is kept for inspection. No profile or real user config is copied.
    home = fixture / "codex-home"
    workdir = fixture / "workspace"
    home.mkdir()
    workdir.mkdir()
    os.chmod(home, 0o700)
    if args.zip or args.skill_zip:
        with ZipFile(args.zip or args.skill_zip) as archive:
            root = (workdir / ".agents" / "skills" if args.skill_zip else fixture).resolve()
            for name in archive.namelist():
                if not (root / name).resolve().is_relative_to(root):
                    raise ValueError(f"Invalid ZIP member: {name}")
            if args.skill_zip:
                members = [name for name in archive.namelist() if name.startswith("powershell-expert/")]
                assert "powershell-expert/SKILL.md" in members
                archive.extractall(root, members=members)
            else:
                archive.extractall(root)
        marketplace = fixture / "PSPilot"
    else:
        marketplace = args.marketplace.resolve(strict=True)
    env = {k: v for k, v in os.environ.items() if k not in {"CODEX_ACCESS_TOKEN", "CODEX_API_KEY", "OPENAI_API_KEY"}}
    env["CODEX_HOME"] = str(home)

    def cli(*command):
        result = subprocess.run([exe, *command], cwd=workdir, env=env, capture_output=True,
                                encoding="utf-8", timeout=45)
        if result.returncode:
            raise RuntimeError(f"{command}: {result.stderr}")
        return result.stdout.strip()

    print("Isolated fixture:", fixture, flush=True)
    version = cli("--version")
    if args.skill_zip:
        result = app_checks(exe, env, workdir, standalone=True)
        print(json.dumps({"codex_version": version, **result}, ensure_ascii=False, indent=2))
        return
    installer = marketplace / "scripts" / "install.ps1"
    install = subprocess.run(
        ["pwsh", "-NoProfile", "-NonInteractive", "-File", str(installer), "-Codex", exe, "-Apply", "-Confirm:$false"],
        cwd=workdir, env=env, capture_output=True, encoding="utf-8", errors="replace", timeout=90,
    )
    if install.returncode:
        raise RuntimeError(f"Installer failed: {install.stdout}\n{install.stderr}")
    inventory = cli("plugin", "list", "--marketplace", "pspilot-local", "--json")
    assert "pspilot" in inventory.lower(), inventory
    result = app_checks(exe, env, workdir)
    print(json.dumps({"codex_version": version, **result}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
