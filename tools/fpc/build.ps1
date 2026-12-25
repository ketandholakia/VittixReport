<#
  Builds the portable VittixReport units with Free Pascal and runs the tests
  they share with the Delphi suite. Nothing is written outside build\fpc.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\build.ps1
    ... -Fpc C:\path\to\fpc.exe     (default: newest under C:\lazarus\fpc)

  Exit codes: 0 = passed, 1 = build or test failure, 2 = environment error.
  PowerShell 5.1 compatible.
#>
[CmdletBinding()]
param([string]$Fpc)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

if (-not $Fpc) {
  $Found = Get-Item 'C:\lazarus\fpc\*\bin\x86_64-win64\fpc.exe' -ErrorAction SilentlyContinue |
    Sort-Object { [version]($_.FullName -replace '^.*\\fpc\\([\d.]+)\\.*$', '$1') } | Select-Object -Last 1
  if ($Found) { $Fpc = $Found.FullName }
}
if (-not $Fpc -or -not (Test-Path $Fpc)) {
  Write-Host 'Environment error: fpc.exe not found; pass -Fpc.' -ForegroundColor Red
  exit 2
}
if ($null -eq (Get-Command python -ErrorAction SilentlyContinue)) {
  Write-Host 'Environment error: Python is needed to generate the shared tests.' -ForegroundColor Red
  exit 2
}

# Units that need neither the LCL nor Windows. Later phases extend this list.
$Units = @(
  'Vittix.Report.Context', 'Vittix.Report.DataSources', 'Vittix.Report.Export.Grid',
  'Vittix.Report.Export.VectorPDF.Subset', 'Vittix.Report.Expression.Diagnostics',
  'Vittix.Report.Expression.Evaluator', 'Vittix.Report.Expression.Language',
  'Vittix.Report.Expression.Mode', 'Vittix.Report.Expression.Tokenizer',
  'Vittix.Report.LayoutPagination', 'Vittix.Report.PageSettings',
  'Vittix.Report.TraversalDiagnostics', 'Vittix.Report.UserDataSet')

$Out = Join-Path $Root 'build\fpc'
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
$Obj = Join-Path $Out 'units'
$Gen = Join-Path $Out 'tests'
New-Item -ItemType Directory -Force -Path $Obj, $Gen | Out-Null

# UTF-16 strings as in Delphi; UTF-8 source; debug info and leak tracing.
$Common = @('-Mdelphiunicode', '-FcUTF8', '-Cr', '-gl', '-gh', '-v0e', "-FU$Obj", "-Fu$Root\source")

function Invoke-Fpc([string]$File, [string[]]$Extra) {
  $Text = & $Fpc @Common @Extra $File 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) {
    Write-Host $Text
    Write-Host "FPC FAILED: $File" -ForegroundColor Red
    exit 1
  }
}

Write-Host "Compiler: $Fpc ($(& $Fpc -iV))"
foreach ($Unit in $Units) { Invoke-Fpc "$Root\source\$Unit.pas" @() }
Write-Host "Units built: $($Units.Count)"

& python "$PSScriptRoot\port_tests.py" $Gen
if ($LASTEXITCODE -ne 0) { exit 1 }
Invoke-Fpc "$Gen\FpcTests.lpr" @("-Fu$Gen", "-Fu$PSScriptRoot", "-FE$Out")

$HeapLog = Join-Path $Out 'heap.txt'
$env:HEAPTRC = "log=$HeapLog"
& "$Out\FpcTests.exe"
$TestExit = $LASTEXITCODE
$env:HEAPTRC = $null
if ($TestExit -ne 0) {
  Write-Host 'FPC TESTS FAILED' -ForegroundColor Red
  exit 1
}
if ((Get-Content $HeapLog -Raw) -notmatch '(?m)^0 unfreed memory blocks') {
  Get-Content $HeapLog -TotalCount 40 | Write-Host
  Write-Host 'FPC TESTS LEAK MEMORY' -ForegroundColor Red
  exit 1
}
Write-Host 'FPC build and tests passed; no leaks.' -ForegroundColor Green
exit 0
