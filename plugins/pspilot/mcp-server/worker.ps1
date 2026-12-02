# Worker protocol: one UTF-8 JSON request on stdin and one JSON result on stdout.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'
$encodingBefore = @{ input = [Console]::InputEncoding.WebName; output = [Console]::OutputEncoding.WebName; native_stdin = $OutputEncoding.WebName }
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Invoke-PSPilotRequest($request) {
    switch -CaseSensitive ($request.operation) {
        'detect_shell' {
            $options = @{ IncludePaths = [bool]$request.include_paths }
            if ($request.shell) { $options.Shell = $request.shell }
            if ($null -ne $request.command_names) { $options.CommandNames = @($request.command_names) }
            $result = Get-PSPilotEnvironment @options
            $result.encoding = $encodingBefore
            $result | Add-Member -NotePropertyName transport_encoding -NotePropertyValue 'UTF-8'
        }
        'resolve_command' { $result = Resolve-PSPilotCommand -Name $request.name }
        'validate_powershell' {
            $options = @{ Command = $request.command }
            if ($request.shell) { $options.Shell = $request.shell }
            if ($request.target_version) { $options.TargetVersion = $request.target_version }
            if ($request.skip_discovery -eq $true) { $options.SkipDiscovery = $true }
            $result = Test-PSPilotCommand @options
        }
        'diagnose_error' {
            $result = Get-PSPilotDiagnosis -ErrorText ([string]$request.error_text) -ErrorId ([string]$request.error_id) -ExitCode $request.exit_code -TimedOut:($request.timed_out -eq $true)
        }
        default { throw 'Unknown worker operation.' }
    }
    return $result
}

try {
    Import-Module (Join-Path $PSScriptRoot '../src/PSPilot.psm1') -Force
    while ($null -ne ($line = [Console]::In.ReadLine())) {
        $result = Invoke-PSPilotRequest (ConvertFrom-Json -InputObject $line -AsHashtable)
        [Console]::Out.WriteLine((ConvertTo-Json -InputObject $result -Compress -Depth 10))
    }
} catch {
    [Console]::Error.WriteLine('PSPilot worker could not complete the request.')
    exit 1
}
