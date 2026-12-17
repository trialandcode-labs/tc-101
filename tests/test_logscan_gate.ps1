<#
Negative tests for the SAS log gate in rebuild.ps1 (-LogscanOnly).

  powershell -NoProfile -File tests\test_logscan_gate.ps1

Each case points the gate at a temporary folder holding every log run_all.sas
writes and at a stand-in scanner, then checks the exit code: the gate must
fail when the scanner is unavailable, crashes, returns bad JSON or JSON
without counts, or reports a finding, and when a log is missing; it passes
only when every log comes back with all counts 0. Nothing in output/ is used.
#>
$ErrorActionPreference = 'Stop'
$tc101 = Split-Path $PSScriptRoot -Parent
$rebuild = Join-Path $tc101 'rebuild.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("tc101-logscan-test-" + [guid]::NewGuid().ToString('N'))

function New-Logs {
  $d = Join-Path $tmp ("logs-" + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force (Join-Path $d 'sas') | Out-Null
  $block = [regex]::Match((Get-Content (Join-Path $tc101 'run_all.sas') -Raw), '(?s)%let programs =(.*?);')
  foreach ($m in [regex]::Matches($block.Groups[1].Value, '[\w/]+\.sas')) {
    $name = ($m.Value -replace '\.sas$', '' -replace '/', '_') + '.log'
    Set-Content (Join-Path $d "sas\$name") 'NOTE: stand-in log'
  }
  Set-Content (Join-Path $d 'run_all_sas.log') 'NOTE: stand-in log'
  $d
}

function New-Scanner($name, [string[]]$lines) {
  $f = Join-Path $tmp "$name.cmd"
  Set-Content $f (@('@echo off') + $lines) -Encoding ascii
  $f
}

New-Item -ItemType Directory -Force $tmp | Out-Null
$clean = '{"counts": {"errors": 0, "warnings": 0, "serious": 0, "other": 0}}'
$cases = @(
  @{ name = 'scanner not installed';  python = (Join-Path $tmp 'no-such-python.exe'); expect = 1 },
  @{ name = 'scanner exits nonzero';  python = (New-Scanner 'crash' @('echo Traceback: boom', 'exit /b 3')); expect = 1 },
  @{ name = 'scanner prints no JSON'; python = (New-Scanner 'notjson' @('echo not json', 'exit /b 0')); expect = 1 },
  @{ name = 'JSON without counts';    python = (New-Scanner 'nocounts' @('echo {"files": 1}', 'exit /b 0')); expect = 1 },
  @{ name = 'counts incomplete';      python = (New-Scanner 'partial' @('echo {"counts": {"errors": 0}}', 'exit /b 0')); expect = 1 },
  @{ name = 'a warning found';        python = (New-Scanner 'warn' @('echo {"counts": {"errors": 0, "warnings": 1, "serious": 0, "other": 0}}', 'exit /b 0')); expect = 1 },
  @{ name = 'a log missing';          python = (New-Scanner 'clean1' @("echo $clean", 'exit /b 0')); expect = 1; drop = 'sas\tlg_sas_t_ae.log' },
  @{ name = 'all logs clean';         python = (New-Scanner 'clean2' @("echo $clean", 'exit /b 0')); expect = 0 }
)

$failed = 0
try {
  foreach ($c in $cases) {
    $logs = New-Logs
    if ($c.drop) { Remove-Item (Join-Path $logs $c.drop) }
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $rebuild -LogscanOnly -LogDir $logs -Python $c.python 2>&1 | Out-String
    $rc = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $ok = $rc -eq $c.expect
    if (-not $ok) { $failed++ }
    '{0,-24} exit {1} (expected {2}) {3}' -f $c.name, $rc, $c.expect, $(if ($ok) { 'ok' } else { "FAILED`n$out" })
  }
} finally {
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed logscan gate test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host "logscan gate: all $($cases.Count) cases behave as expected" -ForegroundColor Green
exit 0
