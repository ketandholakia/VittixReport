<#
  Builds the Lazarus packages, the designer and the Lazarus demo, lets the demo export
  its reports, and opens and closes the designer. Uses its own Lazarus settings in build\lazarus, not yours, and does not
  install anything into the IDE.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File tools\fpc\build_packages.ps1
    ... -Lazarus D:\lazarus     (default: C:\lazarus)

  Exit codes: 0 = passed, 1 = build or check failure, 2 = environment error.
  PowerShell 5.1 compatible.
#>
[CmdletBinding()]
param([string]$Lazarus = 'C:\lazarus')

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$LazBuild = Join-Path $Lazarus 'lazbuild.exe'
if (-not (Test-Path $LazBuild)) {
  Write-Host "Environment error: $LazBuild not found; pass -Lazarus." -ForegroundColor Red
  exit 2
}

function Stop-Failed([string]$Message) {
  Write-Host "LAZARUS PACKAGES FAILED: $Message" -ForegroundColor Red
  exit 1
}

# A unit missing from the package would be compiled again into every project.
$Package = "$Root\packages\lazarus\VittixReport.lpk"
$Listed = @(([xml](Get-Content -Raw $Package)).SelectNodes('//Files/Item/UnitName') |
  ForEach-Object { $_.Value })
$Missing = @(Get-Content "$PSScriptRoot\units.txt" | Where-Object { $_ -and $_ -notin $Listed })
if ($Missing) { Stop-Failed "not in VittixReport.lpk: $($Missing -join ', ')" }

# The designer's .lfm files are made from its .dfm files.
$Stale = & python "$PSScriptRoot\dfm_to_lfm.py" --check
if ($LASTEXITCODE -ne 0) { Stop-Failed "$Stale" }

$Out = Join-Path $Root 'build\lazarus'
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }
New-Item -ItemType Directory -Force "$Out\config" | Out-Null

# The design package and the demo see only the compiled units of the runtime
# package, so this also shows that those can be used without the source.
foreach ($Item in 'packages\lazarus\VittixReport.lpk',
    'packages\lazarus\VittixReportDesign.lpk', 'demo\lazarus\VittixLazDemo.lpi',
    'vittixdesigner\lazarus\VittixDesigner.lpi') {
  $Log = & $LazBuild "--pcp=$Out\config" "--lazarusdir=$Lazarus" -B "$Root\$Item" 2>&1
  if ($LASTEXITCODE -ne 0) {
    $Log | Select-String 'Error|Fatal' | Select-Object -First 20 | ForEach-Object { Write-Host $_ }
    Stop-Failed $Item
  }
  Write-Host "Built $Item"
}

$Demo = Start-Process "$Root\demo\lazarus\VittixLazDemo.exe" -PassThru `
  -ArgumentList '--check', "`"$Out\exports`""
$null = $Demo.Handle # keeps ExitCode readable
if (-not $Demo.WaitForExit(60000)) { $Demo.Kill(); Stop-Failed 'the demo did not end' }
if ($Demo.ExitCode -ne 0) {
  Get-Content "$Out\exports\*.messages" -ErrorAction SilentlyContinue | Write-Host
  Stop-Failed 'the demo reported an error'
}
$Files = @(Get-ChildItem "$Out\exports" | Where-Object Length -gt 100)
if ($Files.Count -ne 10) { Stop-Failed "expected 10 exported files, found $($Files.Count)" }
# "Design Report..." starts the designer like this and waits for it to end.
$Settings = $env:APPDATA
$env:APPDATA = "$Out\config" # not the user's designer settings
try {
  $Designer = Start-Process "$Root\vittixdesigner\lazarus\VittixDesigner.exe" -PassThru `
    -ArgumentList "`"$Root\demo\vrt\simple_list.vrt`"", "`"$Out\designed.vrt`""
} finally {
  $env:APPDATA = $Settings
}
$null = $Designer.Handle
for ($I = 0; $I -lt 60 -and -not $Designer.HasExited; $I++) {
  Start-Sleep -Milliseconds 500
  $null = $Designer.CloseMainWindow() # does nothing until the window is there
}
if (-not $Designer.HasExited) { $Designer.Kill(); Stop-Failed 'the designer did not close' }
if ($Designer.ExitCode -ne 0) { Stop-Failed "the designer ended with code $($Designer.ExitCode)" }
if (-not (Test-Path "$Out\designed.vrt")) { Stop-Failed 'the designer did not save the report' }
Write-Host 'LAZARUS PACKAGES PASSED' -ForegroundColor Green
