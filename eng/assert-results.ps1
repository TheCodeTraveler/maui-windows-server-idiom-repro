<#
.SYNOPSIS
    Compares results.json of a leg with eng/expected.json, writes a verdict and a table to the step summary and
    exits 1 on any mismatch. A missing results.json (the app did not run or crashed) is a mismatch, never a pass.
#>
param(
    [Parameter(Mandatory)][ValidateSet('bug', 'control', 'fix')][string]$Leg,
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][string]$ResultsDirectory
)

$ErrorActionPreference = 'Stop'
$expected = (Get-Content (Join-Path $PSScriptRoot 'expected.json') -Raw | ConvertFrom-Json).$Leg
$resultsPath = Join-Path $ResultsDirectory 'results.json'
$rows = @('| Check | Expected | Observed | Result |', '| --- | --- | --- | --- |')
$failures = 0

if (-not (Test-Path $resultsPath)) {
    $started = Test-Path (Join-Path $ResultsDirectory 'started.txt')
    $verdict = "MISMATCH on $Name`: no results.json ($(if ($started) { 'the app started but did not finish' } else { 'the app never started' }))."
    $failures = 1
} else {
    $results = Get-Content $resultsPath -Raw | ConvertFrom-Json
    Write-Host "REPRO-RESULT leg=$Leg name=$Name file=$resultsPath"
    if ($results.leg -ne $Leg) { $failures++; $rows += "| leg | $Leg | $($results.leg) | FAIL |" }
    if ($results.error) { $failures++; $rows += "| app error | none | $($results.error.Split("`n")[0]) | FAIL |" }
    foreach ($check in $expected.PSObject.Properties) {
        if ($check.Name -eq 'productNameContains') {
            $ok = ([string]$results.productName).Contains($check.Value)
            $shown = "ProductName contains '$($check.Value)'"
            $observed = [string]$results.productName
        } else {
            $observed = "$($results.$($check.Name))"
            $ok = $observed -eq "$($check.Value)"
            $shown = "$($check.Value)"
        }
        if (-not $ok) { $failures++ }
        $rows += "| $($check.Name) | $shown | $observed | $(if ($ok) { 'PASS' } else { 'FAIL' }) |"
    }

    $verdict = if ($failures -gt 0) {
        "MISMATCH on $Name`: $failures check(s) did not match eng/expected.json."
    } elseif ($Leg -eq 'bug') {
        "BUG REPRODUCED on $Name`: DeviceFamily is Windows.Server, so DeviceInfo.Idiom is Unknown, OnIdiom skips its Desktop value and the password Entry delays obfuscation."
    } elseif ($Leg -eq 'control') {
        "CONTROL CLEAN on $Name`: client Windows reports Windows.Desktop, Idiom Desktop, OnIdiom Desktop and immediate obfuscation."
    } else {
        "FIX VERIFIED on $Name`: resetting IsObfuscationDelayed in user code removes the Entry symptom (Idiom itself stays Unknown)."
    }
}

$summary = @("### $Name (leg $Leg)", '', "**$verdict**", '') + $rows
$summary | ForEach-Object { Write-Host $_ }
if ($env:GITHUB_STEP_SUMMARY) { $summary | Add-Content -Path $env:GITHUB_STEP_SUMMARY; '' | Add-Content -Path $env:GITHUB_STEP_SUMMARY }
if ($failures -gt 0) { Write-Error $verdict; exit 1 }
Write-Host $verdict
