<#
TC-101 full rebuild, from pharmaverseraw to the compare report, in one go.

  .\rebuild.ps1            delete raw/*.csv, sdtm/data, adam/data and output/, then rebuild
  .\rebuild.ps1 -Verify    the same, but first save the current build and afterwards
                           check that the rebuild reproduces it (output/compare/rerun.md)
  .\rebuild.ps1 -LogscanOnly
                           only the SAS log gate, on the logs already in output/logs
                           (-LogDir and -Python point it elsewhere; tests/ uses them)

Steps: Rscript run_all.R (R side) -> sas.exe run_all.sas (SAS side + PROC COMPARE)
-> Rscript run_all.R compare (diffdf, report) -> saskit logscan on every SAS log.
R logs are checked by run_all.R itself (logrx Errors and Warnings must be empty).
#>
param(
  [switch]$Verify,
  [switch]$LogscanOnly,
  [string]$Sas = "C:\Program Files\SASHome\SASFoundation\9.4\sas.exe",
  [string]$Rscript = "C:\Program Files\R\R-4.6.0\bin\Rscript.exe",
  [string]$Python = "py",
  [string]$LogDir = ""
)
$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
Set-Location $root

function Fail($msg) { Write-Host "FAILED: $msg" -ForegroundColor Red; exit 1 }
if (-not $LogDir) { $LogDir = Join-Path $root 'output\logs' }

# The SAS log gate. Every log run_all.sas writes must be scanned, the scanner
# must exit 0 and return JSON with a counts object, and every count must be 0.
# Anything else (no Python, no saskit, a crash, bad JSON, a missing log) fails.
function Test-SasLogs {
  $block = [regex]::Match((Get-Content (Join-Path $root 'run_all.sas') -Raw), '(?s)%let programs =(.*?);')
  if (-not $block.Success) { Fail 'could not read the program list from run_all.sas' }
  $names = @([regex]::Matches($block.Groups[1].Value, '[\w/]+\.sas') |
    ForEach-Object { ($_.Value -replace '\.sas$', '' -replace '/', '_') + '.log' })
  $expected = @($names | ForEach-Object { Join-Path $LogDir "sas\$_" }) + @(Join-Path $LogDir 'run_all_sas.log')
  $absent = @($expected | Where-Object { -not (Test-Path $_) })
  if ($absent.Count) { Fail ("SAS log(s) missing: " + ($absent -join ', ')) }

  $bad = 0
  $scan = foreach ($log in $expected) {
    $name = Split-Path $log -Leaf
    try {
      $raw = & $Python -m saskit logscan $log --no-text 2>$null | Out-String
      $rc = $LASTEXITCODE
    } catch {
      Fail "saskit logscan could not run ($Python): $($_.Exception.Message)"
    }
    if ($rc -ne 0) { Fail "saskit logscan exited $rc on $name`n$raw" }
    try { $j = $raw | ConvertFrom-Json -ErrorAction Stop } catch { Fail "saskit logscan returned no valid JSON for $name`n$raw" }
    $c = $j.counts
    foreach ($k in 'errors', 'warnings', 'serious', 'other') {
      if ($null -eq $c -or $null -eq $c.$k -or -not ("$($c.$k)" -match '^\d+$')) {
        Fail "saskit logscan JSON for $name has no valid counts.$k`n$raw"
      }
    }
    if ([int]$c.errors + [int]$c.warnings + [int]$c.serious + [int]$c.other -gt 0) { $bad++ }
    [pscustomobject]@{ log = $name; errors = [int]$c.errors; warnings = [int]$c.warnings;
                       serious = [int]$c.serious; other = [int]$c.other }
  }
  $scan | Format-Table -AutoSize | Out-String | Write-Host
  $scan | ConvertTo-Json | Set-Content (Join-Path $LogDir 'logscan_sas.json')
  if ($bad -gt 0) { Fail "$bad SAS log(s) with findings ($LogDir\logscan_sas.json)" }
  Write-Host "saskit logscan: all $($expected.Count) SAS logs clean"
}

if ($LogscanOnly) {
  Write-Host "== saskit logscan ($LogDir)"
  Test-SasLogs
  exit 0
}

$built = @('sdtm\data', 'adam\data', 'output')
if ($Verify) {
  if (-not (Test-Path 'sdtm\data\r\dm.xpt')) { Fail 'nothing to verify against: run .\rebuild.ps1 once first' }
  $snap = Join-Path ([IO.Path]::GetTempPath()) ("tc101-snapshot-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
  foreach ($d in $built) {
    Get-ChildItem $d -Recurse -Filter *.xpt | ForEach-Object {
      $rel = $_.FullName.Substring($root.Length + 1)
      $dest = Join-Path $snap $rel
      New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
      Copy-Item $_.FullName $dest
    }
  }
  Write-Host "Saved the current build to $snap"
}

Write-Host 'Cleaning raw/*.csv, sdtm/data, adam/data, output/'
Remove-Item 'raw\*.csv' -ErrorAction SilentlyContinue
foreach ($d in $built) { if (Test-Path $d) { Remove-Item $d -Recurse -Force } }

Write-Host "`n== R side (run_all.R)"
& $Rscript run_all.R
if ($LASTEXITCODE -ne 0) { Fail 'run_all.R (build)' }

Write-Host "`n== SAS side (run_all.sas)"
New-Item -ItemType Directory -Force 'output\logs' | Out-Null
$p = Start-Process -FilePath $Sas -Wait -PassThru -ArgumentList @(
  '-sysin', "`"$root\run_all.sas`"", '-log', "`"$root\output\logs\run_all_sas.log`"",
  '-nosplash', '-noterminal', '-nostatuswin', '-noicon')
Write-Host "sas.exe exit code $($p.ExitCode)"
if ($p.ExitCode -ne 0) { Fail 'run_all.sas (see output\logs\run_all_sas.log and output\logs\sas\)' }

Write-Host "`n== Compare (run_all.R compare)"
if ($Verify) { $env:TC101_SNAPSHOT = $snap }
& $Rscript run_all.R compare
$rc = $LASTEXITCODE
Remove-Item Env:\TC101_SNAPSHOT -ErrorAction SilentlyContinue
if ($rc -ne 0) { Fail 'run_all.R compare' }

Write-Host "`n== saskit logscan"
Test-SasLogs

Write-Host "`nTC-101 rebuilt. SAS and R agree; see output\compare\README.md" -ForegroundColor Green
exit 0
