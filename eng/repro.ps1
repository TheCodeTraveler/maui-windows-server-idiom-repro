<#
.SYNOPSIS
    One command: publishes the app, runs it for a leg and asserts the result against eng/expected.json.
    Needs Windows, PowerShell 7, the .NET SDK from global.json and the MAUI Windows workload (dotnet workload install maui-windows).
.DESCRIPTION
    -Phase splits the work so CI can report a build failure, a run failure and a mismatch as separate steps.
    -RuntimeIdentifier is win-x64, or win-arm64 on an ARM machine. -Name labels the results folder (the leg plus the runner).
#>
param(
    [Parameter(Mandatory)][ValidateSet('bug', 'control', 'workaround')][string]$Leg,
    [string]$Name = $Leg,
    [ValidateSet('win-x64', 'win-arm64')][string]$RuntimeIdentifier = 'win-x64',
    [ValidateSet('All', 'Build', 'Run', 'Assert')][string]$Phase = 'All',
    [int]$TimeoutSeconds = 120
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$appDirectory = Join-Path $root 'out/app'
$resultsDirectory = Join-Path $root "results/$Name"
New-Item -ItemType Directory -Force -Path $resultsDirectory | Out-Null

if ($Phase -in 'All', 'Build') {
    dotnet publish (Join-Path $root 'IdiomRepro.csproj') -c Release -r $RuntimeIdentifier -o $appDirectory 2>&1 | Tee-Object -FilePath (Join-Path $resultsDirectory 'build.log')
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed with exit code $LASTEXITCODE" }

    $assets = Get-Content (Join-Path $root 'obj/project.assets.json') -Raw | ConvertFrom-Json
    $resolved = $assets.libraries.PSObject.Properties.Name | Where-Object { $_ -match '^(Microsoft\.Maui\.Controls|Microsoft\.WindowsAppSDK)/' }
    $versions = @("Runner OS: $env:ImageOS / $env:ImageVersion", "OS: $((Get-CimInstance Win32_OperatingSystem).Caption) $((Get-CimInstance Win32_OperatingSystem).Version)") + $resolved + @('', 'dotnet workload list:') + (dotnet workload list)
    $versions | Set-Content (Join-Path $resultsDirectory 'versions.txt')
    $versions | ForEach-Object { Write-Host $_ }
}

if ($Phase -in 'All', 'Run') {
    $exe = Join-Path $appDirectory 'IdiomRepro.exe'
    if (-not (Test-Path $exe)) { throw "The app was not built: $exe is missing." }
    $env:REPRO_LEG = $Leg
    $env:REPRO_OUT_DIR = $resultsDirectory
    Remove-Item (Join-Path $resultsDirectory 'results.json'), (Join-Path $resultsDirectory 'started.txt') -ErrorAction SilentlyContinue
    $process = Start-Process -FilePath $exe -PassThru
    # Reading Handle keeps the process handle so ExitCode stays readable after exit.
    $null = $process.Handle
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Host "Timed out after $TimeoutSeconds s; killing the app."
        $process.Kill($true)
        $process.WaitForExit()
    }
    $hex = if ($null -ne $process.ExitCode) { '0x{0:X8}' -f ([int64]$process.ExitCode -band 0xFFFFFFFFL) } else { 'unknown' }
    Write-Host "App exit code $hex"
    Set-Content (Join-Path $resultsDirectory 'exit-code.txt') $hex
}

if ($Phase -in 'All', 'Assert') {
    & (Join-Path $PSScriptRoot 'assert-results.ps1') -Leg $Leg -Name $Name -ResultsDirectory $resultsDirectory
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
