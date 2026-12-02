$script:UnixCommands = @{
    which = 'Use Get-Command -Name to inspect PowerShell command resolution.'
    grep = 'Check whether grep is installed, or use Select-String with the intended regex and input.'
    sed = 'Check whether sed is installed, or use an explicit PowerShell text transformation.'
    awk = 'Check whether awk is installed, or use PowerShell object processing.'
    touch = 'Choose an explicit create-file or update-timestamp operation.'
    chmod = 'Use the permission model of the target filesystem and shell.'
}
$script:AliasesWithNativeNames = @('curl', 'wget', 'rm', 'ls', 'cat', 'sort', 'tee', 'sc', 'where', 'sleep', 'cp', 'mv', 'diff', 'man')
$script:FileWriters = @('set-content', 'add-content', 'clear-content', 'out-file', 'copy-item', 'move-item', 'rename-item', 'new-item', 'remove-item', 'set-item', 'set-itemproperty', 'new-itemproperty', 'remove-itemproperty', 'clear-itemproperty', 'export-csv')
$script:RegistryMutators = @('reg', 'reg.exe')
$script:DownloadCommands = @('iwr','irm','invoke-webrequest','invoke-restmethod','curl','curl.exe','wget','wget.exe')
$script:KnownFileCommands = @('get-content', 'get-childitem', 'get-item', 'test-path', 'set-location') + $script:FileWriters
$script:SwitchParameters = @('force', 'recurse', 'whatif', 'confirm', 'verbose', 'debug', 'append', 'raw', 'asbyteStream', 'directory', 'file', 'name', 'noclobber', 'passthru')

function New-PSPilotFinding {
    param($Extent, [string]$Id, [string]$Message, [string]$Type = 'rule', [string]$Severity = 'warning',
          [string]$Suggestion, [switch]$Confirmation)
    [ordered]@{
        error_type = $Type
        severity = $Severity
        rule_id = $Id
        line = $Extent.StartLineNumber
        column = $Extent.StartColumnNumber
        explanation = $Message
        suggested_command = if ($Suggestion) { $Suggestion } else { $null }
        requires_confirmation = [bool]$Confirmation
    }
}

function Get-PSPilotTokenFindings {
    param($Tokens, $Ast, [version]$Target)
    $previous = $null
    foreach ($token in $Tokens) {
        $kind = [string]$token.Kind
        $value = $token.Text
        if ($previous -and $previous.Kind -eq 'StringExpandable' -and $previous.Text.EndsWith('\"') -and
            $previous.Extent.EndOffset -eq $token.Extent.StartOffset -and $kind -in 'Identifier', 'Generic') {
            New-PSPilotFinding $token.Extent 'BASH_BACKSLASH_QUOTE' 'A backslash does not escape a PowerShell quote. Use single quoting, a doubled quote, or the PowerShell escape character as appropriate.'
        }
        if ($kind -in 'StringLiteral', 'StringExpandable', 'HereStringLiteral', 'HereStringExpandable', 'Comment') {
            $previous = $token
            continue
        }
        if ($kind -in 'AndAnd', 'OrOr') {
            if ($Target.Major -lt 7) {
                New-PSPilotFinding $token.Extent 'PS51_CHAIN' 'Pipeline chains require PowerShell 7. Use an explicit conditional with an immediate status check.'
            }
        }
        if ($Target.Major -lt 7 -and $kind -in 'QuestionQuestion', 'QuestionQuestionEquals', 'Question') {
            New-PSPilotFinding $token.Extent 'PS51_NULL_OR_TERNARY' 'Null coalescing and ternary syntax require PowerShell 7.'
        }
        if ($kind -eq 'RedirectInStd') {
            $nextOffset = $token.Extent.EndOffset
            if ($nextOffset -lt $Ast.Extent.Text.Length -and $Ast.Extent.Text[$nextOffset] -eq '<') {
                New-PSPilotFinding $token.Extent 'BASH_HEREDOC' 'Use a PowerShell here-string and pass it explicitly as text or pipeline input.'
            } elseif (-not ($previous -and $previous.Kind -eq 'RedirectInStd' -and $previous.Extent.EndOffset -eq $token.Extent.StartOffset)) {
                New-PSPilotFinding $token.Extent 'BASH_INPUT_REDIRECT' 'PowerShell has no shell stdin redirect operator. Choose a native input flag or pipe the file explicitly.'
            }
        }
        if ($kind -eq 'Generic' -and $value -eq '\' -and $previous -and
            $previous.Extent.EndLineNumber -eq $token.Extent.StartLineNumber) {
            $offset = $token.Extent.EndOffset
            if ($offset -lt $Ast.Extent.Text.Length -and $Ast.Extent.Text.Substring($offset) -match '\A[ \t]*\r?\n') {
                New-PSPilotFinding $token.Extent 'BASH_CONTINUATION' 'A trailing backslash is an argument. Use natural PowerShell continuation or a .ps1 script.'
            }
        }
        $previous = $token
    }
    if ($Target.Major -lt 7) {
        foreach ($node in $Ast.FindAll({ param($n) $n.GetType().Name -eq 'TernaryExpressionAst' }, $true)) {
            if ($node.GetType().Name -eq 'TernaryExpressionAst') {
                # Question tokens are not exposed consistently across parser versions.
                if (-not @($Tokens | Where-Object { $_.Kind -eq 'Question' -and $_.Extent.StartOffset -ge $node.Extent.StartOffset -and $_.Extent.EndOffset -le $node.Extent.EndOffset }).Count) {
                    New-PSPilotFinding $node.Extent 'PS51_NULL_OR_TERNARY' 'Ternary syntax requires PowerShell 7.'
                }
            }
        }
    }
}

function Get-PSPilotCommandFindings {
    param($Node, $Name, $Resolved, [version]$Target, [bool]$CheckAvailability)
    $extent = $Node.Extent
    $short = ($Name -split '\\')[-1].ToLowerInvariant()
    $elements = @($Node.CommandElements | Select-Object -Skip 1)
    $arguments = @($elements | ForEach-Object { $_.Extent.Text })
    $parameterNodes = @($elements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] })
    $paramNames = @($parameterNodes | ForEach-Object { $_.ParameterName })
    $bare = $Node.CommandElements[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $Node.CommandElements[0].StringConstantType -eq 'BareWord'
    $boundName = $short
    if ($Resolved.resolution.type -eq 'Alias' -and $Resolved.resolution.alias_target) {
        $boundName = ($Resolved.resolution.alias_target -split '\\')[-1].ToLowerInvariant()
    } elseif ($short -in 'rm', 'ri', 'del', 'erase', 'rd', 'rmdir') {
        $boundName = 'remove-item'
    } elseif ($short -in 'iex', 'iwr', 'irm') {
        $boundName = @{ iex = 'invoke-expression'; iwr = 'invoke-webrequest'; irm = 'invoke-restmethod' }[$short]
    }

    if ($bare -and -not $Resolved.found) {
        if ($short -eq 'export' -and @($arguments -match '^[A-Za-z_]\w*=').Count) {
            New-PSPilotFinding $extent 'BASH_EXPORT' 'Set a process environment variable with $env:NAME = value.'
        } elseif ($script:UnixCommands.ContainsKey($short)) {
            if ($CheckAvailability) {
                if ($short -ne 'which' -or $arguments.Count -ne 1 -or $arguments[0] -notmatch '\A[A-Za-z0-9_.-]+\z') {
                    New-PSPilotFinding $extent 'UNIX_COMMAND_MISSING' $script:UnixCommands[$short] 'runtime' 'warning'
                }
            }
        } elseif ($short -in 'then', 'fi', 'do', 'done', 'elif', '[', '[[' -and $extent.Text -match '^(?:then\b|fi\b|do\b|done\b|elif\b|\[\[?\s)') {
            New-PSPilotFinding $extent 'BASH_CONTROL_FLOW' 'Use PowerShell control flow with parentheses and script blocks.'
        }
    }
    if ($CheckAvailability -and $short -eq 'which' -and -not $Resolved.found -and $arguments.Count -eq 1 -and $arguments[0] -match '\A[A-Za-z0-9_.-]+\z') {
        New-PSPilotFinding $extent 'BASH_WHICH' 'Inspect the resolved command using Get-Command.' -Suggestion ("Get-Command -Name '" + $arguments[0] + "'")
    }
    if ($short -eq 'mkdir' -and $paramNames -contains 'p' -and $Resolved.resolution.type -ne 'Application') {
        New-PSPilotFinding $extent 'BASH_MKDIR_P' 'Use New-Item -ItemType Directory with a verified Path and appropriate Force behavior.'
    }
    if ($Resolved.resolution.type -eq 'Alias' -and $short -in $script:AliasesWithNativeNames) {
        $nativeCandidate = @($Resolved.candidates | Where-Object { $_.type -eq 'Application' }).Count -gt 0
        if ($nativeCandidate -or @($arguments -match '^--').Count -or ($short -in 'curl', 'wget' -and @($arguments -match '^-[a-z]{1,2}$').Count)) {
            New-PSPilotFinding $extent 'ALIAS_NATIVE_COLLISION' 'This name resolves to an alias. If native flags were intended, verify and name the executable explicitly.'
        }
    }
    if ($boundName -in $script:KnownFileCommands) {
        $pathOperands = @(Get-PSPilotPathOperands $elements $boundName)
        if ($boundName -eq 'get-childitem' -and @($pathOperands | Where-Object { $_.node.Value -match '^env:(?:[\\/]*|\*)$' }).Count) {
            New-PSPilotFinding $extent 'SECRET_OUTPUT' 'An environment listing may reveal credentials. Report only the presence of the specific variables needed.' -Severity 'high' -Confirmation
        }
        foreach ($group in ($parameterNodes | Group-Object -Property ParameterName | Where-Object Count -gt 1)) {
            New-PSPilotFinding $group.Group[-1].Extent 'DUPLICATE_PARAMETER' 'The same named parameter appears more than once.'
        }
        foreach ($parameter in $parameterNodes) {
            if ($parameter.ParameterName -match '^(?:literalpah|litteralpath|recusr(e|ive)|recursive|eroraction|patth)$') {
                New-PSPilotFinding $parameter.Extent 'LIKELY_PARAMETER_TYPO' 'Check the parameter spelling against Get-Help or Get-Command. File cmdlets use -LiteralPath and -Recurse.'
            }
        }
        for ($i = 0; $i -lt $elements.Count; $i++) {
            $item = $elements[$i]
            if ($item -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $item -notin $pathOperands.node) { continue }
            if ($item.StringConstantType -eq 'BareWord' -and $item.Value -match '^(?:[A-Za-z]:[\\/]|\\\\|\.{1,2}[\\/])' -and
                $i + 1 -lt $elements.Count -and $elements[$i + 1] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $elements[$i + 1].StringConstantType -eq 'BareWord' -and $elements[$i + 1].Value -match '^[^\\/]+(?:[\\/][^\\/]+)*\.[A-Za-z0-9]{1,10}$') {
                New-PSPilotFinding $item.Extent 'POSSIBLE_SPLIT_PATH' 'If these arguments form one path, quote it and use -LiteralPath where supported.' 'runtime' 'warning'
            }
            if ($item.Value -match '^(?:/mnt/[a-z](?:/|$)|/[a-z](?:/|$)|/dev/null$)' -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
                New-PSPilotFinding $item.Extent 'WINDOWS_FOREIGN_PATH' 'Check whether the path is WSL/MSYS-specific. On Windows use a Windows path or $null for an output sink.' 'runtime' 'warning'
            }
        }
    }

    if ($short -match '^(?:rm|rmdir)(?:\.exe)?$' -and @($arguments -match '^--recursive$|^-[A-Za-z]*r[A-Za-z]*$').Count) {
        New-PSPilotFinding $extent 'RECURSIVE_DELETE' 'Review the resolved exact target and obtain any required confirmation before recursive deletion.' -Severity 'high' -Confirmation
    } elseif ($boundName -eq 'remove-item') {
        $recursive = @($parameterNodes | Where-Object {
            $_.ParameterName -match '^(?:rec(?:u(?:r(?:s(?:e)?)?)?)?|recursive)$' -and $_.Argument.Extent.Text -ne '$false'
        }).Count -gt 0
        $broad = @($pathOperands | Where-Object {
            ($_.glob -and $_.node.Extent.Text -match '[*?\[]') -or
            $_.node -is [System.Management.Automation.Language.VariableExpressionAst] -or
            $_.node -is [System.Management.Automation.Language.ArrayLiteralAst]
        }).Count -gt 0
        if ($Node.Parent -is [System.Management.Automation.Language.PipelineAst] -and $Node.Parent.PipelineElements[0] -ne $Node) {
            $broad = $true
        }
        if ($recursive -or $broad) {
            New-PSPilotFinding $extent $(if ($recursive) { 'RECURSIVE_DELETE' } else { 'BROAD_DELETE' }) 'Resolve the exact deletion targets and obtain any required confirmation before running.' -Severity 'high' -Confirmation
        }
    }
    if ($short -match '^(?:cmd|cmd\.exe)$' -and @($arguments -match '^/c$').Count -and
        @($arguments -match '(?i)\b(?:rd|rmdir|del|erase)\b[^|\r\n]*?/s\b').Count) {
        New-PSPilotFinding $extent 'RECURSIVE_DELETE' 'A nested CMD command appears to request recursive deletion. Verify the exact targets and required confirmation.' -Severity 'high' -Confirmation
    }
    if ($boundName -in $script:FileWriters) {
        if (@($pathOperands | Where-Object { $_.node.Extent.Text -match '(?i)^["'']?(?:HKLM:|HKCU:|Registry::|HKEY_LOCAL_MACHINE|HKEY_CURRENT_USER)' }).Count) {
            New-PSPilotFinding $extent 'REGISTRY_WRITE' 'Verify the registry key, intended value, and rollback before making a registry change.' -Severity 'high' -Confirmation
        }
        if (@($pathOperands | Where-Object { $_.node.Extent.Text -match '(?i)^(?:["'']?[A-Z]:[\\/](?:Windows|Program Files(?: \(x86\))?)(?:[\\/]|["'']?$)|"?\$env:(?:SystemRoot|windir|ProgramFiles)\b)' }).Count) {
            New-PSPilotFinding $extent 'SYSTEM_PATH_WRITE' 'Verify the system directory target and applicable approval before modifying it.' -Severity 'high' -Confirmation
        }
        if ($boundName -in 'set-content', 'out-file', 'copy-item', 'move-item', 'export-csv', 'clear-content' -and
            (@($pathOperands | Where-Object { ($_.glob -and $_.node.Extent.Text -match '[*?\[]') -or $_.node -is [System.Management.Automation.Language.ArrayLiteralAst] }).Count -or
             ($paramNames -contains 'Force' -and @($paramNames -match '^Rec(?:u(?:r(?:s(?:e)?)?)?)?$').Count))) {
            New-PSPilotFinding $extent 'BROAD_OVERWRITE' 'Check the full set of write targets and verify overwrite behavior before running.' -Severity 'high' -Confirmation
        }
    }
    if ($short -in $script:RegistryMutators -and $arguments.Count -and $arguments[0] -in 'add', 'delete', 'import', 'restore', 'copy', 'load', 'unload') {
        New-PSPilotFinding $extent 'REGISTRY_WRITE' 'Verify the registry target and rollback before making a registry change.' -Severity 'high' -Confirmation
    }
    if (($boundName -eq 'start-process' -and $paramNames -contains 'Verb' -and @($arguments -match '(?i)(?:^|:)[''"]?runas[''"]?$').Count) -or
        $short -in 'runas', 'runas.exe', 'sudo', 'sudo.exe') {
        New-PSPilotFinding $extent 'ELEVATION' 'Use the existing approval and OS permission flow for any required elevation.' -Severity 'high' -Confirmation
    }
    if ($boundName -eq 'invoke-expression') {
        New-PSPilotFinding $extent 'DYNAMIC_EVAL' 'Keep external input as data. If executing known code, review a concrete script and its arguments.' -Severity 'high' -Confirmation
        if ($Node.Parent -is [System.Management.Automation.Language.PipelineAst] -and
            @($Node.Parent.PipelineElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandAst] -and $_.GetCommandName() -in $script:DownloadCommands }).Count) {
            New-PSPilotFinding $extent 'DOWNLOAD_EXECUTION' 'Separate retrieval from execution and review the downloaded artifact and its integrity before use.' -Severity 'high' -Confirmation
        }
    }
    if ($short -in 'bash', 'bash.exe', 'sh', 'sh.exe', 'wsl', 'wsl.exe', 'cmd', 'cmd.exe', 'pwsh', 'pwsh.exe', 'powershell', 'powershell.exe' -and
        @($arguments -match '(?i)^(?:-c|-command|-encodedcommand|-enc|/c|/k|--exec|-e)$').Count) {
        New-PSPilotFinding $extent 'NESTED_SHELL' 'Review nested command text under its actual shell and quoting rules.' 'runtime' 'info'
    }
    if ($Target.Major -lt 7 -and $boundName -in 'foreach-object', '%' -and $paramNames -contains 'Parallel') {
        New-PSPilotFinding $extent 'PS51_PARALLEL' 'ForEach-Object -Parallel requires PowerShell 7.'
    }
    if ($Resolved.resolution.type -eq 'Application' -and ($Target.Major -lt 7 -or ($Target.Major -eq 7 -and $Target.Minor -lt 3)) -and
        @($elements | Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -and ($_.Value -eq '' -or $_.Value.Contains('"')) }).Count) {
        New-PSPilotFinding $extent 'PS73_NATIVE_ARGUMENTS' 'PowerShell versions before 7.3 can forward empty values and embedded quotes differently. Check the executable argument boundary.' 'runtime' 'info'
    }
}

function Get-PSPilotNamedArgument {
    param($CommandAst, [string[]]$Names)
    $elements = $CommandAst.CommandElements
    for ($index = 1; $index -lt $elements.Count; $index++) {
        $element = $elements[$index]
        if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $element.ParameterName -in $Names) {
            if ($element.Argument) { return $element.Argument }
            if ($index + 1 -lt $elements.Count) { return $elements[$index + 1] }
            return
        }
    }
}

function Get-PSPilotOperandText($Node) {
    if ($Node -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
        return $Node.Value -replace '^\.[\\/]', '' -replace '\\', '/'
    }
    if ($Node -is [System.Management.Automation.Language.VariableExpressionAst]) { return $Node.Extent.Text }
}

function Get-PSPilotAdjacentDownloadFindings($Ast) {
    foreach ($block in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.NamedBlockAst] -or $n -is [System.Management.Automation.Language.StatementBlockAst] }, $true)) {
        for ($index = 1; $index -lt $block.Statements.Count; $index++) {
            $download = $block.Statements[$index - 1]
            $execute = $block.Statements[$index]
            if ($download -isnot [System.Management.Automation.Language.PipelineAst] -or $execute -isnot [System.Management.Automation.Language.PipelineAst] -or
                $download.PipelineElements.Count -ne 1 -or $execute.PipelineElements.Count -ne 1) { continue }
            $download = $download.PipelineElements[0]
            $execute = $execute.PipelineElements[0]
            if ($download -isnot [System.Management.Automation.Language.CommandAst] -or $execute -isnot [System.Management.Automation.Language.CommandAst] -or
                $download.GetCommandName() -notin $script:DownloadCommands) { continue }
            $flags = if ($download.GetCommandName() -in 'curl', 'curl.exe') { @('o', '-output') } else { @('OutFile') }
            $file = Get-PSPilotOperandText (Get-PSPilotNamedArgument $download $flags)
            if (-not $file) { continue }
            $target = $execute.CommandElements[0]
            if ($execute.GetCommandName() -in 'powershell', 'powershell.exe', 'pwsh', 'pwsh.exe') {
                $target = Get-PSPilotNamedArgument $execute @('File')
            } elseif ($execute.InvocationOperator -notin 'Ampersand', 'Dot' -and $target.Extent.Text -notmatch '^[.]{1,2}[\\/]') {
                continue
            }
            if ($file -eq (Get-PSPilotOperandText $target)) {
                New-PSPilotFinding $execute.Extent 'DOWNLOAD_EXECUTION' 'This statement invokes the output of the immediately preceding download. Verify the artifact before executing it.' -Severity 'high' -Confirmation
            }
        }
    }
}

function Get-PSPilotPathOperands {
    param($Elements, $CommandName)
    $pathCount = if ($CommandName -in 'copy-item', 'move-item') { 2 } else { 1 }
    $position = 0
    for ($index = 0; $index -lt $Elements.Count; $index++) {
        $element = $Elements[$index]
        if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
            $name = $element.ParameterName
            $isPath = $name -in 'path', 'literalpath', 'pspath', 'lp', 'filepath', 'destination', 'p'
            if ($isPath) { $position++ }
            $operand = $element.Argument
            if (-not $operand -and ($isPath -or $name -notin $script:SwitchParameters -or ($name -eq 'Name' -and $CommandName -ne 'get-childitem')) -and
                $index + 1 -lt $Elements.Count -and $Elements[$index + 1] -isnot [System.Management.Automation.Language.CommandParameterAst]) {
                $index++
                $operand = $Elements[$index]
            }
            if ($isPath -and $operand) {
                @{ node = $operand; glob = $name -notin 'literalpath', 'pspath', 'lp', 'destination' }
            }
        } elseif ($position -lt $pathCount) {
            @{ node = $element; glob = $position -eq 0 }
            $position++
        }
    }
}

function Get-PSPilotAstFindings {
    param($Ast, [version]$Target, [bool]$CheckAvailability)
    $cache = @{}
    $localFunctions = @($Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object Name)
    foreach ($node in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $name = $node.GetCommandName()
        if (-not $name) {
            if ($node.InvocationOperator -in 'Ampersand', 'Dot' -and $node.CommandElements[0] -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) {
                New-PSPilotFinding $node.Extent 'DYNAMIC_COMMAND' 'Runtime values determine the command. Verify the source and use separate arguments.' 'runtime' 'info'
            }
            continue
        }
        if ($node.CommandElements[0].StringConstantType -eq 'BareWord' -and $name -match '\A[A-Za-z_]\w*=') {
            New-PSPilotFinding $node.CommandElements[0].Extent 'BASH_ENV_PREFIX' 'Set $env:NAME explicitly in the intended scope, then run the command.'
            continue
        }
        if ($name -notmatch '\A(?:[A-Za-z0-9_.-]{1,96}\\)?(?:[A-Za-z0-9_][A-Za-z0-9_.-]{0,95}|%|\[\[?)\z') { continue }
        if (-not $cache.ContainsKey($name)) {
            $cache[$name] = @{ found = $false; resolution = $null; candidates = @() }
            if ($localFunctions -contains $name) {
                $cache[$name] = @{ found = $true; resolution = @{ type = 'Function' }; candidates = @() }
            } elseif ($CheckAvailability -and $name -notin '[', '[[', '%') {
                $cache[$name] = Resolve-PSPilotCommand $name
            }
        }
        Get-PSPilotCommandFindings $node $name $cache[$name] $Target $CheckAvailability
    }
    $variableNodes = $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)
    foreach ($node in $variableNodes) {
        if ($node.VariablePath.UserPath -match '^[A-Za-z_]\w*:(?:-|=|\+|\?)') {
            New-PSPilotFinding $node.Extent 'BASH_PARAMETER_EXPANSION' 'Use an explicit PowerShell variable or environment variable and a conditional default.'
        }
        $outputParent = if ($node.Parent -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) { $node.Parent.Parent } else { $node.Parent }
        if ($node.VariablePath.UserPath -match '^env:(?:.*(?:TOKEN|SECRET|PASSWORD|CREDENTIAL|PRIVATE_KEY|API_KEY).*)$' -and
            $outputParent -is [System.Management.Automation.Language.CommandAst] -and $outputParent.GetCommandName() -in 'echo','write-output','write-host','write-verbose') {
            New-PSPilotFinding $node.Extent 'SECRET_OUTPUT' 'Report only whether the credential is set.' -Severity 'high' -Confirmation
        }
    }
    foreach ($node in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) {
        if ($node.Static -and $node.Expression -is [System.Management.Automation.Language.TypeExpressionAst] -and
            $node.Expression.TypeName.FullName -in 'IO.Directory', 'System.IO.Directory' -and
            $node.Member.Value -eq 'Delete' -and @($node.Arguments).Count -eq 2 -and $node.Arguments[1].Extent.Text -ne '$false') {
            New-PSPilotFinding $node.Extent 'RECURSIVE_DELETE' 'The Directory.Delete overload accepts a recursive flag. Verify the flag, target and approval.' -Severity 'high' -Confirmation
        }
    }
    foreach ($node in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FileRedirectionAst] }, $true)) {
        if ($node.Location.Extent.Text -match '^\s*[''"]?/dev/null[''"]?\s*$' -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
            New-PSPilotFinding $node.Extent 'BASH_NULL_REDIRECT' 'Use > $null to discard PowerShell success output on Windows.'
        } elseif ($node.Location.Extent.Text -match '(?i)^(?:["'']?[A-Z]:[\\/](?:Windows|Program Files(?: \(x86\))?)(?:[\\/]|["'']?$)|"?\$env:(?:SystemRoot|windir|ProgramFiles)\b)') {
            New-PSPilotFinding $node.Extent 'SYSTEM_PATH_WRITE' 'Verify the system directory target and applicable approval before redirecting output.' -Severity 'high' -Confirmation
        }
    }
    Get-PSPilotAdjacentDownloadFindings $Ast
}
