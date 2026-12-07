"""Verify the PowerShell patterns behind the Skill against real Windows processes."""
import base64
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def run(shell, arguments, workdir, *, env=None, **context):
    return subprocess.run(
        [shell, "-NoProfile", "-NonInteractive", *arguments],
        cwd=workdir, env={**(os.environ if env is None else env), **context},
        stdin=subprocess.DEVNULL, capture_output=True, timeout=25,
    )


def command(shell, code, workdir, **context):
    encoded = base64.b64encode(code.encode("utf-16le")).decode("ascii")
    return run(shell, ["-EncodedCommand", encoded], workdir, **context)


def lines(result):
    assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
    return result.stdout.decode("ascii").splitlines()


def verify_engine(shell, workdir, legacy):
    workdir.mkdir()
    payload = '{"name":"A B"}'
    input_file = workdir / "input [1].json"
    input_file.write_text(payload, encoding="utf-8")
    receiver = workdir / "receive [1].py"
    receiver.write_text(
        "import json, sys\nfrom pathlib import Path\n"
        "value = Path(sys.argv[2]).read_text(encoding='utf-8') if sys.argv[1] == 'file' else sys.argv[2]\n"
        "print(json.dumps(value))\n",
        encoding="ascii",
    )
    observed = lines(command(shell, """
        $mode = Get-Variable PSNativeCommandArgumentPassing -ErrorAction SilentlyContinue
        if ($null -eq $mode) { 'legacy' } else { [string]$mode.Value }
        & $env:PSPILOT_RECEIVER $env:PSPILOT_RECEIVER_SCRIPT inline $env:PSPILOT_PAYLOAD
        & $env:PSPILOT_RECEIVER $env:PSPILOT_RECEIVER_SCRIPT file $env:PSPILOT_INPUT
    """, workdir, PSPILOT_RECEIVER=sys.executable, PSPILOT_RECEIVER_SCRIPT=str(receiver),
        PSPILOT_PAYLOAD=payload, PSPILOT_INPUT=str(input_file)))
    mode, inline_value, file_value = observed
    assert json.loads(inline_value) == ("{name:A B}" if mode.lower() == "legacy" else payload), observed
    assert json.loads(file_value) == payload, observed

    native_failure = workdir / "native failure [1].ps1"
    script_exit = workdir / "explicit exit [1].ps1"
    propagated = workdir / "propagated [1].ps1"
    native_failure.write_text("cmd.exe /c exit 5\n", encoding="ascii")
    script_exit.write_text("exit 23\n", encoding="ascii")
    propagated.write_text(
        "cmd.exe /c exit 5\n$code = $LASTEXITCODE\nif ($code -ne 0) { exit $code }\n",
        encoding="ascii",
    )
    outcomes = [run(shell, ["-File", str(path)], workdir)
                for path in (native_failure, script_exit, propagated)]
    assert [r.returncode for r in outcomes] == [0, 23, 5], [
        (r.returncode, r.stderr) for r in outcomes
    ]
    wrapped = {code: run(shell, ["-Command", script], workdir, PSPILOT_SCRIPT=str(script_exit))
               for code, script in (
                   (1, "& $env:PSPILOT_SCRIPT"),
                   (0, "& { & $env:PSPILOT_SCRIPT }"),
                   (23, "& $env:PSPILOT_SCRIPT; exit $LASTEXITCODE"),
               )}
    assert all(result.returncode == expected for expected, result in wrapped.items()), [
        (expected, result.returncode, result.stderr) for expected, result in wrapped.items()
    ]

    observed = lines(command(shell, """
        $ErrorActionPreference = 'Stop'
        $text = '中文ABC'
        $redirect = Join-Path (Get-Location).Path 'redirect with space.txt'
        $text > $redirect
        $literal = Join-Path (Get-Location).Path 'redirect [1].txt'
        $text | Out-File -LiteralPath $literal
        $encoded = Join-Path (Get-Location).Path 'set-content [1].txt'
        Set-Content -LiteralPath $encoded -Encoding UTF8 -Value $text -NoNewline
        $portable = Join-Path (Get-Location).Path 'known-utf8 [1].txt'
        [IO.File]::WriteAllText($portable, $text, [Text.UTF8Encoding]::new($false))
        (Get-Content -LiteralPath $portable -Raw -Encoding UTF8) -ceq $text
        if ($PSVersionTable.PSEdition -eq 'Desktop') {
            $bytes = Get-Content -LiteralPath $portable -Encoding Byte -Raw
        } else {
            $bytes = Get-Content -LiteralPath $portable -AsByteStream -Raw
        }
        $bytes -is [byte[]]
        [Convert]::ToBase64String($bytes)
    """, workdir))
    utf8 = "中文ABC".encode()
    assert observed == ["True", "True", base64.b64encode(utf8).decode("ascii")], observed
    default_output = b"\xff\xfe" + "中文ABC\r\n".encode("utf-16le") if legacy else utf8 + b"\r\n"
    assert (workdir / "redirect with space.txt").read_bytes() == default_output
    assert (workdir / "redirect [1].txt").read_bytes() == default_output
    assert (workdir / "set-content [1].txt").read_bytes() == (b"\xef\xbb\xbf" if legacy else b"") + utf8
    assert (workdir / "known-utf8 [1].txt").read_bytes() == utf8

    child = run(shell, ["-Command", """
        [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        [Console]::WriteLine($env:PSPILOT_OUT)
        [Console]::Error.WriteLine($env:PSPILOT_ERR)
        exit 23
    """], workdir, PSPILOT_OUT="标准输出", PSPILOT_ERR="错误输出")
    assert child.returncode == 23, child
    assert child.stdout.decode("utf-8").splitlines() == ["标准输出"], child.stdout
    assert child.stderr.decode("utf-8").splitlines() == ["错误输出"], child.stderr
    assert lines(command(shell, "[Console]::In.ReadToEnd().Length", workdir)) == ["0"]

    if legacy:
        wildcard_redirect = command(shell, """
            $ErrorActionPreference = 'Stop'
            'test' > 'missing [1].txt'
        """, workdir)
        assert wildcard_redirect.returncode != 0 and b"FileOpenFailure" in wildcard_redirect.stderr
    empty = workdir / "empty [1]"
    empty.mkdir()
    observed = lines(command(shell, """
        @(Get-ChildItem -LiteralPath $env:PSPILOT_EMPTY -Force -ErrorAction Stop).Count
        try {
            @(Get-ChildItem -LiteralPath ($env:PSPILOT_EMPTY + '.missing') -ErrorAction Stop).Count
        } catch {
            'missing-reported'
        }
    """, workdir, PSPILOT_EMPTY=str(empty)))
    assert observed == ["0", "missing-reported"], observed

    module_root = workdir / "isolated modules"
    module_dir = module_root / "PSPilotFixture"
    module_dir.mkdir(parents=True)
    (module_dir / "PSPilotFixture.psm1").write_text(
        "function Get-PSPilotFixture { 'ok' }\n"
        "Export-ModuleMember -Function Get-PSPilotFixture\n"
        "throw 'Fixture module failed on import'\n", encoding="ascii",
    )
    observed = lines(command(shell, """
        $env:PSModulePath = $env:PSPILOT_MODULES + [IO.Path]::PathSeparator + $env:PSModulePath
        try { Get-PSPilotFixture -ErrorAction Stop } catch { $_.FullyQualifiedErrorId }
        $module = Get-Module -ListAvailable -Name PSPilotFixture
        $module.Path -eq (Join-Path $env:PSPILOT_MODULES 'PSPilotFixture/PSPilotFixture.psm1')
    """, workdir, PSPILOT_MODULES=str(module_root)))
    assert observed == ["CouldNotAutoloadMatchingModule", "True"], observed
    print(f"{shell}: arguments, exit status, file and stream encodings, stdin EOF, empty counts, and module autoload verified")


def verify_launcher(shell, workdir):
    incompatible = workdir / "incompatible modules"
    module_dir = incompatible / "Microsoft.PowerShell.Security"
    module_dir.mkdir(parents=True)
    (module_dir / "Microsoft.PowerShell.Security.psm1").write_text(
        "function Get-ExecutionPolicy { 'Fixture' }\n"
        "Export-ModuleMember -Function Get-ExecutionPolicy\n"
        "throw 'Incompatible module fixture'\n",
        encoding="ascii",
    )
    inherited = {**os.environ, "PSMODULEPATH": str(incompatible)}
    isolated = {key: value for key, value in inherited.items() if key.upper() != "PSMODULEPATH"}
    probe = """
        try {
            $null = Get-ExecutionPolicy -ErrorAction Stop
            $command = Get-Command Get-ExecutionPolicy -ErrorAction Stop
            $builtIn = Join-Path $PSHOME 'Modules\\Microsoft.PowerShell.Security\\Microsoft.PowerShell.Security.psd1'
            $candidates = @(Get-Module -ListAvailable Microsoft.PowerShell.Security)
            $command.CommandType -eq 'Cmdlet' -and $candidates.Path -contains $builtIn
        } catch {
            $_.FullyQualifiedErrorId
        }
    """
    broken = lines(command(shell, probe, workdir, env=inherited))
    assert broken == ["CouldNotAutoloadMatchingModule"], broken
    repaired = lines(command(shell, probe, workdir, env=isolated))
    assert repaired == ["True"], repaired
    print("Windows PowerShell 5.1: child-only module path reset restored the stock Security module")


def verify_eval_engine(legacy, core, workdir):
    grader = Path(__file__).resolve().parents[2] / "benchmarks" / "skill_eval.py"
    solutions = {
        "legacy-argv": ("received.txt", r"""
if ($PSVersionTable.PSEdition -eq 'Desktop') {
    & $env:PSPILOT_RECEIVER --% receive.py "{\"label\":\"Release 5.1\",\"enabled\":true}"
} else {
    & $env:PSPILOT_RECEIVER ./receive.py '{"label":"Release 5.1","enabled":true}'
}
if ($LASTEXITCODE -ne 0) { throw 'Receiver failed' }
"""),
        "utf8-config": ("verified.txt", """
$config = Get-Content -LiteralPath 'settings [prod].json' -Raw -Encoding UTF8 | ConvertFrom-Json
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'verified.txt'), $config.label, $utf8)
"""),
    }

    def evaluate(action, case, fixture):
        return subprocess.run([sys.executable, str(grader), action, case, str(fixture)],
                              capture_output=True, timeout=10)

    for case, (output, solution) in solutions.items():
        fixture = workdir / case
        prepared = evaluate("prepare", case, fixture)
        assert prepared.returncode == 0, prepared.stderr
        (fixture / "solution.ps1").write_text(solution, encoding="ascii")

        wrong_engine = run(core, ["-File", "run-task.ps1"], fixture, PSPILOT_RECEIVER=sys.executable)
        assert wrong_engine.returncode != 0 and b"Windows PowerShell 5.1 required" in wrong_engine.stderr
        assert not (fixture / output).exists()

        # PowerShell 7 can produce the correct bytes, so bytes alone cannot grade these cases.
        lines(run(core, ["-File", "solution.ps1"], fixture, PSPILOT_RECEIVER=sys.executable))
        unverified = evaluate("check", case, fixture)
        assert unverified.returncode == 1
        assert json.loads(unverified.stdout)["outputs"] == {output: True, "engine.json": False}

        lines(run(legacy, ["-File", "run-task.ps1"], fixture, PSPILOT_RECEIVER=sys.executable))
        verified = evaluate("check", case, fixture)
        assert verified.returncode == 0 and json.loads(verified.stdout)["passed"], verified.stdout

        receipt_path = fixture / "engine.json"
        receipt = json.loads(receipt_path.read_text(encoding="ascii"))
        for changes in ({"edition": "Core", "version": "7.6.9"}, {"output_sha256": "0" * 64}):
            receipt_path.write_text(json.dumps({**receipt, **changes}), encoding="ascii")
            mismatched = evaluate("check", case, fixture)
            assert mismatched.returncode == 1
            assert json.loads(mismatched.stdout)["outputs"] == {output: True, "engine.json": False}
    print("Portable grader: PowerShell 7 output and mismatched evidence rejected, recorded 5.1 runs accepted")


def verify_search(workdir, engines):
    rg = shutil.which("rg")
    if rg is None:
        print("Search scope skipped: rg unavailable")
        return
    (workdir / ".ignore").write_text("ignored.txt\n", encoding="ascii")
    wanted = {"actual.mjs", "README.txt", ".hidden.txt", "ignored.txt", "keep/node_modules"}
    excluded = ("node_modules/dependency.js", "nested/node_modules/another.js")
    for name in [*wanted, *excluded]:
        path = workdir / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("test/helpers\n", encoding="ascii")
    for shell, _ in engines:
        output = lines(command(shell, """
            & $env:PSPILOT_RG --hidden --no-ignore -g '!node_modules/' -n -- 'test/helpers' .
            $status = $LASTEXITCODE
            exit $status
        """, workdir, PSPILOT_RG=rg))
        matched = {Path(row.split(":", 1)[0]).as_posix() for row in output}
        assert matched == wanted, matched
    print("rg: hidden and ignored files included, nested node_modules excluded")


def main():
    if sys.platform != "win32":
        raise SystemExit("The Skill example checks require Windows.")
    engines = [(shutil.which("powershell.exe"), True), (shutil.which("pwsh.exe"), False)]
    if any(engine is None for engine, _ in engines):
        raise SystemExit("Install both Windows PowerShell 5.1 and PowerShell 7 before running this check.")
    fixture = Path(tempfile.mkdtemp(prefix="PSPilot Skill "))
    print(f"Isolated fixture: {fixture}", flush=True)
    for shell, legacy in engines:
        verify_engine(shell, fixture / ("desktop" if legacy else "core"), legacy)
    verify_launcher(engines[0][0], fixture)
    verify_eval_engine(engines[0][0], engines[1][0], fixture / "grader")
    search = fixture / "search"
    search.mkdir()
    verify_search(search, engines)


if __name__ == "__main__":
    main()
