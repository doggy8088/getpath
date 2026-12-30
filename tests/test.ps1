#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $root 'install.ps1'
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$bin = Join-Path $work 'bin [1]'
$program = Join-Path $bin 'getpath.ps1'
$file = '規格 [1] & $HOME.txt'
$expected = Join-Path $work $file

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
    & $installer -InstallDir $bin
    & $installer -InstallDir $bin
    Test-Invocation @('--no-copy', $file) $expected 0
    Test-Invocation @('-n', '.') $work 0
    Test-Invocation @('-n', '..') (Split-Path $work -Parent) 0
    Test-Invocation @('-n', '--', '--help') (Join-Path $work '--help') 0
    Test-Invocation @('missing') $null 1 $true
    Test-Invocation @('Env:PATH') $null 1 $true
    Test-Invocation @() $null 2 $true
    Test-Invocation @('-n') $null 2 $true
    Test-Invocation @('.', '..') $null 2 $true
    Assert-Equal $clipboard.Text $null
    Test-Invocation @($expected) $expected 0
    Assert-Equal $clipboard.Text $expected
    $clipboard.Fail = $true
    Test-Invocation @('.') $work 0 $true
    & $installer -InstallDir $bin -Uninstall
    Assert-Equal (Test-Path -LiteralPath $program) $false

    [IO.File]::WriteAllText($program, 'unrelated')
    foreach ($remove in $true, $false) {
        $rejected = $false
        try { & $installer -InstallDir $bin -Uninstall:$remove } catch { $rejected = $true }
        Assert-Equal $rejected $true
        Assert-Equal ([IO.File]::ReadAllText($program)) 'unrelated'
    }
} finally {
    Pop-Location
    [IO.Directory]::Delete($work, $true)
}
Write-Output 'PowerShell tests passed.'
