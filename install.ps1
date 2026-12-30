#Requires -Version 5.1
[CmdletBinding()]
param(
    [string] $InstallDir,
    [switch] $Uninstall
)

$ErrorActionPreference = 'Stop'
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

if ($Uninstall) {
    if (-not $file) { return }
    Remove-Item -LiteralPath $dest
    Write-Output "Removed: $dest"
} else {
    [void][IO.Directory]::CreateDirectory($folder)
    Copy-Item -LiteralPath $source -Destination $dest -Force
    Write-Output "Installed: $dest"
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
