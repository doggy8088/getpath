# getpath - https://github.com/doggy8088/getpath
#Requires -Version 5.1
$usage = @'
Usage: getpath [-n|--no-copy] [--] <path>
Print the absolute path of an existing file or directory.
  -n, --no-copy  Do not copy the path to the clipboard.
  -h, --help     Show this help.
'@

if ($args.Count -gt 0 -and $args[0] -in '-h', '--help') {
    $usage
    exit 0
}

$copy = $args.Count -eq 0 -or $args[0] -notin '-n', '--no-copy'
$index = if ($copy) { 0 } else { 1 }
if ($args.Count -gt $index -and $args[$index] -eq '--') { $index++ }
if ($args.Count -ne ($index + 1) -or [string]::IsNullOrEmpty($args[$index])) {
    [Console]::Error.WriteLine($usage)
    exit 2
}

$target = [string]$args[$index]
try {
    $item = Resolve-Path -LiteralPath $target -ErrorAction Stop
    if ($item.Provider.Name -ne 'FileSystem') {
        throw 'Expected a file or directory.'
    }
} catch {
    [Console]::Error.WriteLine("getpath: cannot resolve '$target': $($_.Exception.Message)")
    exit 1
}

$item.ProviderPath
if ($copy) {
    try {
        Set-Clipboard -Value $item.ProviderPath -ErrorAction Stop
    } catch {
        [Console]::Error.WriteLine('getpath: clipboard unavailable; use --no-copy to print only.')
    }
}
exit 0
