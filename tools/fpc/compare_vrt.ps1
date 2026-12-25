<#
  Loads and saves every tracked report file with a Delphi build and a Free
  Pascal build of VrtRoundTrip, and compares the results byte by byte.
  Run build.ps1 first. Everything is written under build\fpc-compare.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\compare_vrt.ps1
    ... -Extra C:\folder     (also compare the .vrt files in that folder)

  Exit codes: 0 = identical, 1 = differences or build failure, 2 = environment.
#>
[CmdletBinding()]
param(
  [string]$Extra,
  [string]$Studio = 'C:\Program Files (x86)\Embarcadero\Studio\23.0'
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Out = Join-Path $Root 'build\fpc-compare'
$Dcc = Join-Path $Studio 'bin\dcc64.exe'
if (-not (Test-Path $Dcc)) {
  Write-Host "Environment error: $Dcc not found; pass -Studio." -ForegroundColor Red
  exit 2
}
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
foreach ($Name in 'units', 'delphi', 'fpc') {
  New-Item -ItemType Directory -Force -Path (Join-Path $Out $Name) | Out-Null
}

& "$PSScriptRoot\build.ps1" -Program "$PSScriptRoot\VrtRoundTrip.dpr" -OutDir "$Out\fpc"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$Qr = "$Root\source\ThirdParty\QRCodeGenLib\src"
$Text = & $Dcc -B -Q '-NSSystem;Vcl;Data;Winapi;Vcl.Imaging' "-U$Root\source;$Qr\QRCodeGen;$Qr\Interfaces;$Qr\Utils" "-I$Qr\Include" "-NU$Out\units" "-E$Out\delphi" "$PSScriptRoot\VrtRoundTrip.dpr" 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
  Write-Host $Text
  Write-Host 'DELPHI BUILD FAILED' -ForegroundColor Red
  exit 1
}

$Files = @(& git -C $Root ls-files '*.vrt' | ForEach-Object { Join-Path $Root $_ })
if ($Extra) { $Files += @(Get-ChildItem $Extra -Filter *.vrt | ForEach-Object { $_.FullName }) }
[IO.File]::WriteAllLines("$Out\list.txt", $Files)

foreach ($Name in 'delphi', 'fpc') {
  New-Item -ItemType Directory -Force -Path "$Out\$Name\out" | Out-Null
  & "$Out\$Name\VrtRoundTrip.exe" "$Out\list.txt" "$Out\$Name\out" | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Host "$Name build of VrtRoundTrip failed" -ForegroundColor Red
    exit 1
  }
}

$Different = 0
for ($I = 0; $I -lt $Files.Count; $I++) {
  $Leaf = '{0:d4}.txt' -f ($I + 1)
  $A = (Get-FileHash "$Out\delphi\out\$Leaf").Hash
  $B = (Get-FileHash "$Out\fpc\out\$Leaf").Hash
  if ($A -ne $B) {
    $Different++
    Write-Host "DIFFERENT $Leaf $($Files[$I])"
  }
}
Write-Host "Report files compared: $($Files.Count), different: $Different"
if ($Different -gt 0) { exit 1 }
exit 0
