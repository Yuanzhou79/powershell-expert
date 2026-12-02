function Resolve-PSPilotCommand {
    param([Parameter(Mandatory)][string]$Name)
    if ($Name -notmatch '\A(?:[A-Za-z0-9_.-]{1,96}\\)?[A-Za-z0-9_][A-Za-z0-9_.-]{0,95}\z') {
        throw 'Pass a command name or a module-qualified name without wildcards or paths.'
    }

    $PSModuleAutoLoadingPreference = 'None'
    $items = @(Get-Command -Name $Name -All -ErrorAction SilentlyContinue)
    $matchesFound = @(
        foreach ($item in $items) {
            $aliasTarget = $null
            $applicationPath = $null
            if ($item.CommandType -eq 'Alias') {
                if ($item.Definition -match '\A[A-Za-z0-9_.\\-]{1,128}\z') {
                    $aliasTarget = $item.Definition
                }
            }
            if ($item.CommandType -eq 'Application' -or $item.CommandType -eq 'ExternalScript') {
                $applicationPath = $item.Source
            }
            [pscustomobject]@{
                name = $item.Name
                type = [string]$item.CommandType
                source = $item.ModuleName
                alias_target = $aliasTarget
                path = $applicationPath
            }
        }
    )

    [pscustomobject]@{
        name = $Name
        found = $matchesFound.Count -gt 0
        resolution = if ($matchesFound.Count) { $matchesFound[0] } else { $null }
        candidates = $matchesFound
        scope = 'Current PowerShell process and PATH, with module autoload disabled'
    }
}

function Get-PSPilotEnvironment {
    param(
        [ValidateSet('powershell', 'bash', 'git-bash', 'wsl-bash', 'cmd', 'unknown')][string]$Shell = 'unknown',
        [switch]$IncludePaths,
        [string[]]$CommandNames = @('pwsh', 'powershell', 'cmd', 'bash', 'wsl', 'git', 'python', 'node', 'java', 'docker', 'curl', 'grep', 'sed', 'awk')
    )
    if ($CommandNames.Count -gt 32) { throw 'Pass at most 32 command names.' }
    $windows = [Environment]::OSVersion.Platform -eq 'Win32NT'
    $wsl = $false
    if (-not $windows -and $PSVersionTable.OS -match 'Microsoft|WSL') { $wsl = $true }

    $envFlags = [ordered]@{}
    foreach ($name in 'PATH', 'PATHEXT', 'PSModulePath', 'SystemRoot', 'TEMP', 'COMSPEC', 'MSYSTEM', 'WSL_DISTRO_NAME', 'WSL_INTEROP') {
        $envFlags[$name] = -not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($name))
    }
    $available = @(
        foreach ($name in $CommandNames) {
            $result = Resolve-PSPilotCommand $name
            [pscustomobject]@{
                name = $name
                type = $result.resolution.type
                external = @($result.candidates | Where-Object { $_.type -in 'Application', 'ExternalScript' }).Count -gt 0
                path = if ($IncludePaths) { $result.resolution.path } else { $null }
            }
        }
    )
    $osVersion = [Environment]::OSVersion.Version
    $osName = [Environment]::OSVersion.Platform.ToString()
    if ($windows -and $osVersion.Build -ge 22000 -and [Environment]::OSVersion.Version.Major -eq 10) {
        $osName = 'Windows NT (build in Windows 11 range)'
    } elseif ($PSVersionTable.OS) {
        $osName = [string]$PSVersionTable.OS
    }

    [pscustomobject]@{
        observer = 'powershell'
        shell = 'powershell'
        shell_evidence = 'Current process and PSVersionTable'
        requested_shell = $Shell
        requested_shell_evidence = if ($Shell -eq 'unknown') { 'unspecified' } else { 'caller-declared, unverified' }
        rule_set = if ($Shell -in 'unknown', 'powershell') { 'powershell' } else { $null }
        executable_name = [IO.Path]::GetFileName((Get-Process -Id $PID).Path)
        os = $osName
        os_version = $osVersion.ToString()
        wsl_kernel = $wsl
        powershell_version = $PSVersionTable.PSVersion.ToString()
        edition = $PSVersionTable.PSEdition
        cwd = (Get-Location).Path
        scope = 'Observer process only. Probe the target terminal for its shell, cwd, profile and PATH.'
        encoding = @{ input = [Console]::InputEncoding.WebName; output = [Console]::OutputEncoding.WebName; native_stdin = $OutputEncoding.WebName }
        environment_presence = $envFlags
        system_paths = if ($IncludePaths) {
            @{ path = @($env:PATH -split [regex]::Escape([IO.Path]::PathSeparator)); pathext = $env:PATHEXT; system_root = $env:SystemRoot }
        } else { $null }
        commands = $available
        shell_notes = @{
            powershell = 'Object pipeline, PowerShell providers and $env:NAME.'
            'git-bash' = 'MSYS paths such as /c and possible native argument conversion.'
            'wsl-bash' = 'Linux PATH, typically /mnt/c for Windows drives, and explicit interop.'
            cmd = 'Text pipeline, percent expansion and caret escapes.'
        }
    }
}
