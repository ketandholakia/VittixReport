<#
  Prepares and exports every tracked report file with a Delphi build and a Free
  Pascal build of RenderDump, and compares page counts, export commands, the
  exported files and the recorded pages. Written under build\fpc-render.
  Needs Python with Pillow.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\compare_render.ps1

  Exit codes: 0 = identical, 1 = differences or build failure, 2 = environment.
#>
[CmdletBinding()]
param(
  [string]$Studio = 'C:\Program Files (x86)\Embarcadero\Studio\23.0',
  [int]$Processes = 4 # for each compiler
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$Out = Join-Path $Root 'build\fpc-render'
$Dcc = Join-Path $Studio 'bin\dcc64.exe'
if (-not (Test-Path $Dcc)) {
  Write-Host "Environment error: $Dcc not found; pass -Studio." -ForegroundColor Red
  exit 2
}
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
foreach ($Name in 'units', 'delphi') {
  New-Item -ItemType Directory -Force -Path (Join-Path $Out $Name) | Out-Null
}

& "$PSScriptRoot\build.ps1" -Program "$PSScriptRoot\RenderDump.dpr" -OutDir "$Out\fpc"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$Qr = "$Root\source\ThirdParty\QRCodeGenLib\src"
$Text = & $Dcc -B -Q '-NSSystem;Vcl;Data;Winapi;Vcl.Imaging;Xml;Datasnap' "-U$Root\source;$Qr\QRCodeGen;$Qr\Interfaces;$Qr\Utils" "-I$Qr\Include" "-NU$Out\units" "-E$Out\delphi" "$PSScriptRoot\RenderDump.dpr" 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) {
  Write-Host $Text
  Write-Host 'DELPHI BUILD FAILED' -ForegroundColor Red
  exit 1
}

$Files = @(& git -C $Root ls-files 'reports/*.vrt' 'demo/*.vrt' | ForEach-Object { Join-Path $Root ($_ -replace '/', '\') })
[IO.File]::WriteAllLines("$Out\list.txt", $Files)

$Running = foreach ($Name in 'delphi', 'fpc') {
  New-Item -ItemType Directory -Force -Path "$Out\$Name\out" | Out-Null
  for ($I = 1; $I -le $Processes; $I++) {
    $P = Start-Process "$Out\$Name\RenderDump.exe" -PassThru -NoNewWindow -ArgumentList `
      "`"$Out\list.txt`" `"$Root\reports\sample_data.json`" `"$Out\$Name\out`" $I $Processes"
    $null = $P.Handle # keeps ExitCode readable
    $P
  }
}
$Running | Wait-Process
if ($Running | Where-Object { $_.ExitCode -ne 0 }) {
  Write-Host 'RenderDump failed' -ForegroundColor Red
  exit 1
}

Write-Host "Reports rendered: $($Files.Count)"
& python -B "$PSScriptRoot\compare_render.py" "$Out\delphi\out" "$Out\fpc\out"
exit $LASTEXITCODE
