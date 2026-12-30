#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $root 'install.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$bin = Join-Path $work "bin [1] It's here"
$program = Join-Path $bin 'getpath.ps1'
$file = '規格 [1] & $HOME.txt'
$expected = Join-Path $work $file
$profileFile = Join-Path $work 'test profile.ps1'
$PROFILE = [pscustomobject]@{ CurrentUserAllHosts = $profileFile }
$originalGp = Get-Alias gp

function Assert-Equal($Actual, $Expected) {
    if ($Actual -cne $Expected) { throw "Expected '$Expected', got '$Actual'." }
}

# Exercise the clipboard path without changing the user's clipboard.
$clipboard = @{ Text = $null; Fail = $false }
function Set-Clipboard {
    [CmdletBinding()]
    param([string]$Value)
    if ($clipboard.Fail) { throw 'No clipboard available' }
    $clipboard.Text = $Value
}

function Test-Invocation([string[]]$Arguments, $Output, [int]$Code, [bool]$HasError = $false) {
    $previous = [Console]::Error
    $errors = [IO.StringWriter]::new()
    try {
        [Console]::SetError($errors)
        $result = & $program @Arguments
        Assert-Equal $LASTEXITCODE $Code
        Assert-Equal $result $Output
        Assert-Equal ($errors.ToString().Length -gt 0) $HasError
    } finally {
        [Console]::SetError($previous)
        $errors.Dispose()
    }
}

[void][IO.Directory]::CreateDirectory($work)
Push-Location -LiteralPath $work
try {
    [IO.File]::WriteAllText($expected, '')
    [IO.File]::WriteAllText((Join-Path $work '--help'), '')
    foreach ($settings in @(
        @{ InstallDir = $root },
        @{ InstallDir = '' },
        @{ InstallDir = "$bin;other" },
        @{ InstallDir = $bin; WithGp = $true; NoGp = $true },
        @{ InstallDir = $bin; WithGp = $true; Uninstall = $true },
        @{ InstallDir = $bin; NoGp = $true; Uninstall = $true }
    )) {
        $rejected = $false
        try { & $installer @settings } catch { $rejected = $true }
        Assert-Equal $rejected $true
    }
    Assert-Equal (Test-Path -LiteralPath $program) $false
    $initialPath = $env:Path
    & $installer -InstallDir $bin -NoGp
    & $installer -InstallDir $bin -NoGp
    Assert-Equal $env:Path $initialPath
    Assert-Equal ([IO.File]::Exists($profileFile)) $false
    foreach ($option in '--help', '-h') {
        $helpText = & $program $option
        Assert-Equal $LASTEXITCODE 0
        Assert-Equal ($helpText -like 'Usage: getpath *') $true
    }
    Test-Invocation @('--no-copy', $file) $expected 0
    Test-Invocation @('-n', '.') $work 0
    Test-Invocation @('-n', '..') (Split-Path $work -Parent) 0
    Test-Invocation @('-n', '--', '--help') (Join-Path $work '--help') 0
    Test-Invocation @('missing') $null 1 $true
    Test-Invocation @('Env:PATH') $null 1 $true
    Test-Invocation @() $null 2 $true
    Test-Invocation @('') $null 2 $true
    Test-Invocation @('-n') $null 2 $true
    Test-Invocation @('.', '..') $null 2 $true
    Assert-Equal $clipboard.Text $null
    Test-Invocation @($expected) $expected 0
    Assert-Equal $clipboard.Text $expected
    $clipboard.Fail = $true
    Test-Invocation @('.') $work 0 $true
    $initialProfile = "# Keep this line. 保留這一行。"
    [IO.File]::WriteAllText($profileFile, $initialProfile, [Text.Encoding]::Unicode)
    $original = [Convert]::ToBase64String([IO.File]::ReadAllBytes($profileFile))
    Assert-Equal (Get-Alias gp).Definition 'Get-ItemProperty'
    & $installer -InstallDir $bin -WithGp
    & $installer -InstallDir $bin -WithGp
    $updated = [IO.File]::ReadAllText($profileFile)
    Assert-Equal ([regex]::Matches($updated, '# getpath:gp').Count) 1
    Assert-Equal (gp -n $file) $expected
    Set-Alias gp Get-ItemProperty -Force -Option $originalGp.Options
    . $profileFile
    Assert-Equal (gp -n $file) $expected
    & $installer -InstallDir $bin -Uninstall
    Assert-Equal $env:Path $initialPath
    Assert-Equal (Test-Path -LiteralPath $program) $false
    Assert-Equal (Get-Alias gp).Definition 'Get-ItemProperty'
    Assert-Equal (Get-Alias gp).Options $originalGp.Options
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($profileFile))) $original
    Set-Alias gp Get-Location -Force -Option $originalGp.Options
    & $installer -InstallDir $bin -WithGp
    Assert-Equal (Get-Alias gp).Definition 'Get-Location'
    & $installer -InstallDir $bin -Uninstall
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($profileFile))) $original

    [IO.File]::WriteAllText($program, 'unrelated')
    foreach ($remove in $true, $false) {
        $rejected = $false
        try { & $installer -InstallDir $bin -Uninstall:$remove } catch { $rejected = $true }
        Assert-Equal $rejected $true
        Assert-Equal ([IO.File]::ReadAllText($program)) 'unrelated'
    }
} finally {
    Set-Alias gp $originalGp.Definition -Force -Option $originalGp.Options
    Pop-Location
    [IO.Directory]::Delete($work, $true)
}
Write-Output 'PowerShell tests passed.'
