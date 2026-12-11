# Return the shell the Windows installer dry-run tests can actually use.
$command = Get-Command sh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($command) { return $command.Source }

$git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$roots = @(
    if ($git) { Split-Path -Parent (Split-Path -Parent $git.Source) }
    foreach ($directory in $env:ProgramW6432, $env:ProgramFiles) {
        if ($directory) { Join-Path $directory 'Git' }
    }
)
foreach ($root in $roots) {
    $shell = Join-Path $root 'usr\bin\sh.exe'
    if (Test-Path -LiteralPath $shell -PathType Leaf) { return $shell }
}
