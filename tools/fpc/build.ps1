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
param(
  [string]$Fpc,
  # Compile only this program, into OutDir (used by compare_vrt.ps1).
  [string]$Program,
  [string]$OutDir
)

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

$Out = Join-Path $Root 'build\fpc'
if ($Program) { $Out = $OutDir }
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
$Obj = Join-Path $Out 'units'
$Gen = Join-Path $Out 'tests'
New-Item -ItemType Directory -Force -Path $Obj, $Gen | Out-Null

# UTF-16 strings as in Delphi; 64-bit constants, because FPC would evaluate
# 6.25 / 3 in single precision; UTF-8 source; debug info and leak tracing.
$Lcl = Join-Path (Split-Path (Split-Path (Split-Path (Split-Path (Split-Path $Fpc))))) 'lcl\units\x86_64-win64'
$LazUtils = $Lcl -replace 'lcl\\units', 'components\lazutils\lib'
$Qr = "$Root\source\ThirdParty\QRCodeGenLib\src"
if (-not (Test-Path "$Lcl\win32\interfaces.ppu")) {
  Write-Host "Environment error: LCL units not found under $Lcl." -ForegroundColor Red
  exit 2
}
$Common = @('-Mdelphiunicode', '-CF64', '-FcUTF8', '-gl', '-gh', '-v0e', "-FU$Obj", "-Fu$Root\source",
  "-Fu$Lcl", "-Fu$Lcl\win32", "-Fu$LazUtils",
  "-Fu$Qr\QRCodeGen", "-Fu$Qr\Interfaces", "-Fu$Qr\Utils", "-Fi$Qr\Include")

Write-Host "Compiler: $Fpc ($(& $Fpc -iV))"
if (-not $Program) {
  & python "$PSScriptRoot\port_tests.py" $Gen
  if ($LASTEXITCODE -ne 0) { exit 1 }
  $Program = "$Gen\FpcTests.lpr"
  $RunTests = $true
  $Common += '-Cr' # range checks, in the tests only: Delphi builds have none
}

# One compiler run for everything: FPC 3.2.4 stops with internal error 200510011
# when units that use each other are rebuilt in separate runs.
$Text = & $Fpc @Common "-Fu$Gen" "-Fu$PSScriptRoot" "-FE$Out" $Program 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
  Write-Host $Text
  Write-Host 'FPC BUILD FAILED' -ForegroundColor Red
  exit 1
}

if (-not $RunTests) { exit 0 }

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
