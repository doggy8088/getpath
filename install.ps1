#Requires -Version 5.1
[CmdletBinding()]
param(
    [string] $InstallDir,
    [switch] $WithGp,
    [switch] $NoGp,
    [switch] $Uninstall
)

$ErrorActionPreference = 'Stop'
if (($WithGp -and $NoGp) -or ($Uninstall -and ($WithGp -or $NoGp))) {
    throw 'Use only one of -WithGp, -NoGp or -Uninstall.'
}
$defaultLocation = -not $PSBoundParameters.ContainsKey('InstallDir')
if ($defaultLocation) {
    if (-not $env:LOCALAPPDATA) { throw 'Run install.sh on macOS and Linux.' }
    $InstallDir = Join-Path $env:LOCALAPPDATA 'Programs\getpath'
}
if (-not $InstallDir -or $InstallDir.Contains(';')) {
    throw 'Specify a single installation directory.'
}
$folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallDir)
$source = Join-Path $PSScriptRoot 'getpath.ps1'
$dest = Join-Path $folder 'getpath.ps1'
if ($dest -eq $source) { throw 'The installation directory cannot be the source directory.' }

$file = Get-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
if ($file) {
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (Get-Content -LiteralPath $dest -TotalCount 1) -ne '# getpath - https://github.com/doggy8088/getpath') {
        throw "Refusing to replace or remove an unrecognized file: $dest"
    }
}

function Update-GpAlias {
    if ($NoGp) { return }
    $current = Get-Alias -Name gp -ErrorAction SilentlyContinue
    # Windows PowerShell 5.1 marks gp as AllScope. This flag cannot be removed.
    $options = if ($current) { $current.Options } else { 'ReadOnly' }
    $profileFile = $PROFILE.CurrentUserAllHosts
    if (-not $Uninstall) {
        if ($current -and $current.Definition -notin 'Get-ItemProperty', $dest) {
            Write-Warning "Leaving the existing gp alias for $($current.Definition) unchanged."
            return
        }
        if (-not $WithGp) {
            if ([Console]::IsInputRedirected -or -not [Environment]::UserInteractive) { return }
            $answer = Read-Host "Replace gp (Get-ItemProperty) with getpath in $profileFile? [y/N]"
            if ($answer -notmatch '^(y|yes)$') { return }
        }
    }

    # Store one exact, quoted line. Preserve the rest of the profile and its encoding.
    $quotedPath = $dest.Replace("'", "''")
    $line = "Set-Alias -Name gp -Value '$quotedPath' -Option '$options' -Force # getpath:gp"
    $entry = [Environment]::NewLine + $line + [Environment]::NewLine
    $text = ''
    $encoding = [Text.UTF8Encoding]::new($true)
    if ([IO.File]::Exists($profileFile)) {
        $reader = [IO.StreamReader]::new($profileFile, [Text.UTF8Encoding]::new($false, $true), $true)
        try {
            $text = $reader.ReadToEnd()
            $encoding = $reader.CurrentEncoding
        } finally {
            $reader.Dispose()
        }
    }
    if ($Uninstall) {
        if ($text.Contains($entry)) {
            [IO.File]::WriteAllText($profileFile, $text.Replace($entry, ''), $encoding)
        }
        if ($current -and $current.Definition -eq $dest) {
            Set-Alias -Name gp -Value Get-ItemProperty -Option $options -Scope 2 -Force
        }
        return
    }
    if (-not $text.Contains($entry)) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($profileFile))
        [IO.File]::WriteAllText($profileFile, $text + $entry, $encoding)
    }
    # Update the caller of install.ps1, which has its own copy of AllScope aliases.
    Set-Alias -Name gp -Value $dest -Option $options -Scope 2 -Force
    Write-Output "Installed gp in $profileFile"
}

if ($Uninstall) {
    if (-not $file) { return }
    Update-GpAlias
    Remove-Item -LiteralPath $dest
    Write-Output "Removed: $dest"
} else {
    [void][IO.Directory]::CreateDirectory($folder)
    Copy-Item -LiteralPath $source -Destination $dest -Force
    Write-Output "Installed: $dest"
    Update-GpAlias
}

# A custom location belongs to the caller. Only manage PATH for our own folder.
if (-not $defaultLocation) { return }

function Update-SearchPath([string] $Value) {
    $entries = $Value -split ';'
    if ($Uninstall) {
        return ($entries -ne $folder) -join ';'
    }
    if ($entries -contains $folder) { return $Value }
    if (-not $Value) { return $folder }
    return "$Value;$folder"
}

# Keep expandable entries such as %USERPROFILE% intact.
$key = Get-Item -LiteralPath 'HKCU:\Environment'
$oldPath = $key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
$newPath = Update-SearchPath $oldPath
if ($newPath -cne $oldPath) {
    if ($newPath) {
        $kind = if ($oldPath) { $key.GetValueKind('Path') } else { 'ExpandString' }
        Set-ItemProperty -LiteralPath 'HKCU:\Environment' -Name Path -Value $newPath -Type $kind
    } else {
        Remove-ItemProperty -LiteralPath 'HKCU:\Environment' -Name Path
    }
}
$env:Path = Update-SearchPath $env:Path
