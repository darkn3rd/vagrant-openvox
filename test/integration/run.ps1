# Run the example VMs using isolated Vagrant state, then check their provisioning.
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Examples = @('apply', 'agent')
)

$ErrorActionPreference = 'Stop'
# Handle native exit codes ourselves, including when called from PowerShell 7.
$PSNativeCommandUseErrorActionPreference = $false
foreach ($example in $Examples) {
    if ($example -cnotin @('apply', 'agent')) {
        throw "Unknown example '$example'. Choose apply or agent."
    }
}
$null = Get-Command vagrant -ErrorAction Stop
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$provider = if ($env:PROVIDER) { $env:PROVIDER } else { 'virtualbox' }
$failures = 0

function Invoke-Vagrant {
    # On Windows PowerShell, redirecting native stderr with 2>&1 emits error records.
    $ErrorActionPreference = 'Continue'
    $lines = @(& vagrant @args 2>&1 | ForEach-Object { $_.ToString() })
    [pscustomobject]@{ ExitCode = $LASTEXITCODE; Lines = $lines }
}

function Write-Failure([string]$Check, $Result) {
    Write-Host "FAIL $Check"
    $Result.Lines | Select-Object -Last 8 | ForEach-Object { Write-Host "     $_" }
    $script:failures++
}

function Test-Output([string]$Check, $Result, [string]$Expected, [switch]$ExactLine) {
    $found = if ($ExactLine) {
        @($Result.Lines | ForEach-Object { $_.Trim() }) -ccontains $Expected
    } else {
        ($Result.Lines -join "`n").Contains($Expected)
    }
    if ($Result.ExitCode -eq 0 -and $found) {
        Write-Host "ok   $Check"
    } else {
        Write-Failure "$Check (expected '$Expected', exit $($Result.ExitCode))" $Result
    }
}

function Test-Apply {
    foreach ($machine in 'debian', 'rocky') {
        $result = Invoke-Vagrant ssh $machine -c 'sudo cat /etc/motd.d/openvox'
        Test-Output "apply/${machine}: puppet apply wrote the motd file" $result 'Configured by OpenVox'
        Test-Output "apply/${machine}: fact from Vagrant reached the catalog" $result 'role: demo'

        $result = Invoke-Vagrant provision $machine
        Test-Output "apply/${machine}: re-provision skips the install" $result 'is already installed'
    }

    if ($env:OPENVOX_PIN) {
        $originalVersion = $env:OPENVOX_VERSION
        try {
            $env:OPENVOX_VERSION = $env:OPENVOX_PIN
            $pinned = Invoke-Vagrant provision
            if ($pinned.ExitCode -ne 0) {
                Write-Failure "apply: provision with version $env:OPENVOX_PIN" $pinned
                return
            }
            foreach ($machine in 'debian', 'rocky') {
                $result = Invoke-Vagrant ssh $machine -c 'sudo /opt/puppetlabs/bin/puppet --version'
                Test-Output "apply/${machine}: pinned to $env:OPENVOX_PIN" $result $env:OPENVOX_PIN -ExactLine
            }
        } finally {
            $env:OPENVOX_VERSION = $originalVersion
        }
    }
}

function Test-Agent {
    $result = Invoke-Vagrant ssh openvox -c 'sudo systemctl is-active puppetserver'
    Test-Output 'agent/openvox: puppetserver is running' $result 'active' -ExactLine

    $result = Invoke-Vagrant ssh agent1 -c 'sudo cat /etc/openvox-agent-was-here'
    Test-Output 'agent/agent1: catalog from the server was applied' $result 'Managed by openvox.openvox.test'

    $result = Invoke-Vagrant provision agent1
    Test-Output 'agent/agent1: re-provision skips the install' $result 'is already installed'
    Test-Output 'agent/agent1: re-provision runs the agent again' $result 'Applied catalog'
}

$originalCwd = $env:VAGRANT_CWD
$originalState = $env:VAGRANT_DOTFILE_PATH
foreach ($example in $Examples) {
    $directory = Join-Path $root "examples/$example"
    Push-Location -LiteralPath $directory
    try {
        $env:VAGRANT_CWD = $directory
        $env:VAGRANT_DOTFILE_PATH = Join-Path $root ".vagrant-integration/$example"
        Write-Host "==> ${example}: vagrant up --provider $provider"
        & vagrant up --provider $provider
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FAIL ${example}: vagrant up (exit $LASTEXITCODE)"
            $failures++
        } elseif ($example -eq 'apply') {
            Test-Apply
        } else {
            Test-Agent
        }
    } finally {
        try {
            if ($env:KEEP -eq '1') {
                Write-Host "==> KEEP=1: leaving the $example VMs running"
            } else {
                Write-Host "==> destroying the $example VMs"
                $result = Invoke-Vagrant destroy -f
                if ($result.ExitCode -ne 0) {
                    Write-Failure "${example}: vagrant destroy (exit $($result.ExitCode))" $result
                }
            }
        } finally {
            $env:VAGRANT_CWD = $originalCwd
            $env:VAGRANT_DOTFILE_PATH = $originalState
            Pop-Location
        }
    }
}

if ($failures -ne 0) {
    Write-Host "$failures failure(s)"
    exit 1
}
Write-Host 'all integration checks passed'
exit 0
