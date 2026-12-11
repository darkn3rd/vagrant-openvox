# The cmd entry point also supports running the doctor outside mise.
if ($env:OPENVOX_CALLER_PATH) { $env:Path = $env:OPENVOX_CALLER_PATH }
$errorsFound = 0
$warningsFound = 0
$colorEnabled = -not ([Console]::IsOutputRedirected -or $env:NO_COLOR -or $env:TERM -eq 'dumb')
$width = if ($env:COLUMNS -match '^[1-9][0-9]*$') { [int]$env:COLUMNS } elseif ($colorEnabled) { [Console]::WindowWidth }
if (-not $width) { $width = 80 }

function Write-Line($Text, $Color) {
    if ($colorEnabled -and $Color) { Write-Host $Text -ForegroundColor $Color }
    else { Write-Output $Text }
}

function Format-Path($Path) {
    if ($HOME -and $Path.StartsWith("$HOME\", [StringComparison]::OrdinalIgnoreCase)) {
        return '~' + $Path.Substring($HOME.Length)
    }
    return $Path
}

function Write-Hint($Text) {
    foreach ($paragraph in ($Text -split '\r?\n')) {
        if ($paragraph.Trim() -match '^(mise (activate|which|use|run) |choco install )') {
            Write-Line ('           ' + $paragraph.Trim()) Cyan
            continue
        }
        $line = ''
        foreach ($word in ($paragraph.Trim() -split '\s+')) {
            if ($line -and $line.Length + $word.Length + 10 -gt $width) {
                Write-Line "         $line"
                $line = ''
            }
            $line = ("$line $word").TrimStart()
        }
        if ($line) { Write-Line "         $line" }
    }
}

function Report($Level, $Message, $Hint) {
    switch ($Level) {
        'FAIL' { $script:errorsFound++; $color = 'Red' }
        'WARN' { $script:warningsFound++; $color = 'Yellow' }
        'OK'   { $color = 'Green' }
    }
    Write-Line "  [$Level] $Message" $color
    if ($Hint) { Write-Hint $Hint }
}

function Check-Tool($Name, $Hint) {
    $tool = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $tool) { Report FAIL "$Name is not on PATH" $Hint; return }
    $display = Format-Path $tool.Source
    Report OK "$Name is on PATH ($display)"
    $output = & $tool.Source --version 2>&1
    if ($LASTEXITCODE) {
        $detail = ($output | ForEach-Object { $_.ToString() }) -join "`n"
        if ($detail -notmatch 'mise use ') { $detail = "$detail`n$Hint" }
        Report WARN "$Name --version failed at $display" $detail
    }
}

Write-Line "OpenVox host doctor (Windows $env:PROCESSOR_ARCHITECTURE)"
if (Get-Command mise -CommandType Application -ErrorAction SilentlyContinue) {
    Write-Line "`n=== mise shims ===" Cyan
    $dir = if ($env:MISE_SHIMS_DIR) { $env:MISE_SHIMS_DIR }
           elseif ($env:MISE_DATA_DIR) { Join-Path $env:MISE_DATA_DIR shims }
           else { Join-Path $env:LOCALAPPDATA 'mise\shims' }
    $dir = [IO.Path]::GetFullPath($dir).TrimEnd('\')
    $entries = $env:Path.Split(';') | ForEach-Object { $_.Trim('"').Replace('/', '\').TrimEnd('\') }
    if ($entries -contains $dir) { Report OK "mise shims are on PATH ($(Format-Path $dir))" }
    else {
        Report WARN "mise shims directory is not on PATH ($(Format-Path $dir))" "Run this line in PowerShell. To enable shims in new tabs, add the same line to your PowerShell profile:`nmise activate pwsh --shims | Out-String | Invoke-Expression"
    }
}
Write-Line "`n=== Development tools ===" Cyan
Check-Tool vagrant "Install Vagrant with Chocolatey:`nmise run deps"
Check-Tool make "Install GNU Make with Chocolatey:`nchoco install make -y"
foreach ($name in 'shellcheck', 'gh') {
    Check-Tool $name "For a mise installation, select a shell default and enable activation or shims:`nmise use --global ${name}@latest"
}
$shellOnPath = Get-Command sh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($shellOnPath) {
    Report OK "sh is on PATH ($(Format-Path $shellOnPath.Source))"
} else {
    $installerShell = & "$PSScriptRoot/find-installer-shell.ps1"
    if ($installerShell) {
        Report OK "Installer tests can use Git for Windows sh ($(Format-Path $installerShell))"
        Write-Hint 'sh is absent from the calling PATH. The installer tests use this executable directly.'
    } else {
        Report FAIL 'No sh found for installer dry-run tests' 'Add sh to PATH, install Git for Windows, or pass -Shell to test/installer/run.ps1.'
    }
}
$embedded = if ($env:VAGRANT_EMBEDDED) { $env:VAGRANT_EMBEDDED }
            elseif ($env:ProgramW6432) { Join-Path $env:ProgramW6432 'Vagrant\embedded' }
            else { Join-Path $env:ProgramFiles 'Vagrant\embedded' }
if (-not (Test-Path -LiteralPath (Join-Path $embedded 'mingw64\bin\ruby.exe'))) {
    Report FAIL "Vagrant's embedded Ruby was not found for the unit tests" 'Set VAGRANT_EMBEDDED to the embedded directory of your Vagrant installation.'
}
Write-Line "`n=== Integration provider ===" Cyan
if (-not $env:PROVIDER -or $env:PROVIDER -eq 'virtualbox') {
    Check-Tool VBoxManage "Install VirtualBox and add VBoxManage to PATH:`nchoco install virtualbox -y"
} else { Report WARN "Provider $env:PROVIDER selected" 'This doctor only checks VirtualBox.' }
Write-Line "`n$errorsFound error(s), $warningsFound warning(s)"
exit [int]($errorsFound -gt 0)
