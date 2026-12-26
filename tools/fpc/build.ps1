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
  [string]$OutDir,
  [int]$Processes = 6 # that share the tests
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
$Printers = ($Lcl -replace 'lcl\\units', 'components\printers\lib') + '\win32'
$Qr = "$Root\source\ThirdParty\QRCodeGenLib\src"
if (-not (Test-Path "$Lcl\win32\interfaces.ppu")) {
  Write-Host "Environment error: LCL units not found under $Lcl." -ForegroundColor Red
  exit 2
}
$Common = @('-Mdelphiunicode', '-CF64', '-FcUTF8', '-gl', '-v0e', "-Fu$Root\source", "-Fu$Root\vittixdesigner",
  "-Fu$Lcl", "-Fu$Lcl\win32", "-Fu$LazUtils", "-Fu$Printers",
  "-Fu$Qr\QRCodeGen", "-Fu$Qr\Interfaces", "-Fu$Qr\Utils", "-Fi$Qr\Include")

Write-Host "Compiler: $Fpc ($(& $Fpc -iV))"
if (-not $Program) {
  & python "$PSScriptRoot\port_tests.py" $Gen
  if ($LASTEXITCODE -ne 0) { exit 1 }
  $Program = "$Gen\FpcTests.lpr"
  $RunTests = $true
  $Common += '-dVITTIX_REPORT_TESTS' # the PDF writer's failure hooks
  $Common += '-Cr' # range checks, in the tests only: Delphi builds have none
}

# One compiler run for everything: FPC 3.2.4 stops with internal error 200510011
# when units that use each other are rebuilt in separate runs.
function Invoke-Fpc($Units, $Target, $Extra) {
  New-Item -ItemType Directory -Force -Path $Units, $Target | Out-Null
  $Text = & $Fpc @Common @Extra "-FU$Units" "-Fu$Gen" "-Fu$PSScriptRoot" "-FE$Target" $Program 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) {
    Write-Host $Text
    Write-Host 'FPC BUILD FAILED' -ForegroundColor Red
    exit 1
  }
}
Invoke-Fpc $Obj $Out @('-gh', '-dTRACE_LEAKS')
if (-not $RunTests) { exit 0 }
# The stress tests, without leak tracing (see STRESS_TESTS in port_tests.py).
Invoke-Fpc "$Out\stress\units" "$Out\stress" @('-O2')

# Leak tracing is slow, so several processes share the tests. Each has its
# own temporary folder, because some tests count the files in it. The last
# process runs the stress tests.
$OldTemp = $env:TEMP, $env:TMP
$Running = for ($I = 1; $I -le $Processes + 1; $I++) {
  $Temp = Join-Path $Out "temp$I"
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  $env:TEMP = $Temp
  $env:TMP = $Temp
  $env:HEAPTRC = "log=$Out\heap$I.txt"
  $Exe = "$Out\FpcTests.exe"
  $Share = "$I $Processes"
  if ($I -gt $Processes) {
    $Exe = "$Out\stress\FpcTests.exe"
    $Share = '1 1'
  }
  $P = Start-Process $Exe $Share -PassThru -NoNewWindow `
    -RedirectStandardOutput "$Out\tests$I.txt" -RedirectStandardError "$Out\errors$I.txt"
  $null = $P.Handle # keeps ExitCode readable
  $P
}
$env:TEMP, $env:TMP = $OldTemp
$env:HEAPTRC = $null
$Running | Wait-Process
$Total = 0
for ($I = 1; $I -le $Processes + 1; $I++) {
  $Lines = @(Get-Content "$Out\tests$I.txt", "$Out\errors$I.txt")
  $Lines | Where-Object { $_ -and $_ -notmatch '^Tests run' } | Write-Host
  if (($Lines -join "`n") -match 'Tests run: (\d+)') { $Total += [int]$Matches[1] }
}
if ($Running | Where-Object { $_.ExitCode -ne 0 }) {
  Write-Host 'FPC TESTS FAILED' -ForegroundColor Red
  exit 1
}
for ($I = 1; $I -le $Processes; $I++) {
  if ((Get-Content "$Out\heap$I.txt" -Raw) -notmatch '(?m)^0 unfreed memory blocks') {
    Get-Content "$Out\heap$I.txt" -TotalCount 40 | Write-Host
    Write-Host 'FPC TESTS LEAK MEMORY' -ForegroundColor Red
    exit 1
  }
}
Write-Host "Tests passed: $Total"
Write-Host 'FPC build and tests passed; no leaks.' -ForegroundColor Green
exit 0
