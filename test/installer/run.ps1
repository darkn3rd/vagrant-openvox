# Run the same dry-run fixtures against the Linux installer from PowerShell.
param([string]$Shell)

$ErrorActionPreference = 'Stop'
if (-not $Shell) {
    $command = Get-Command sh -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) {
        $Shell = $command.Source
    } else {
        foreach ($directory in ($env:ProgramW6432, $env:ProgramFiles | Where-Object { $_ })) {
            $gitShell = Join-Path $directory 'Git/usr/bin/sh.exe'
            if (Test-Path -LiteralPath $gitShell -PathType Leaf) {
                $Shell = $gitShell
                break
            }
        }
    }
}
if (-not $Shell) {
    throw 'A POSIX shell is required. Add sh to PATH, install Git for Windows, or use -Shell with a path to sh.'
}

# Add the shell's directory so its sibling tools (such as mktemp) are available.
$originalPath = $env:PATH
$shellPath = (Get-Command $Shell -CommandType Application).Source
Push-Location -LiteralPath (Join-Path $PSScriptRoot '../..')
try {
    $env:PATH = (Split-Path -Parent $shellPath) + [IO.Path]::PathSeparator + $originalPath
    & $shellPath test/installer/run.sh
    $exitCode = $LASTEXITCODE
} finally {
    $env:PATH = $originalPath
    Pop-Location
}
exit $exitCode
