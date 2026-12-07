@echo off
setlocal enabledelayedexpansion

:: ---------------------------------------------------------------------------
:: Builds installer output: build\installer\VittixReport-<version>-setup.exe
::
:: Usage:
::   installer\build_installer.bat [version] [-build]
::
::   version   setup version string (default 1.0.0)
::   -build    run build.bat first to (re)build all installable artifacts
:: ---------------------------------------------------------------------------

pushd "%~dp0.."

set "VERSION=1.0.0"
set "DOBUILD=0"
:parse
if "%~1"=="" goto parsedone
if /i "%~1"=="-build" ( set "DOBUILD=1" ) else ( set "VERSION=%~1" )
shift
goto parse
:parsedone

:: Locate Inno Setup 6 command-line compiler
set "ISCC="
for %%V in (7 6) do if not defined ISCC (
    if exist "%ProgramFiles(x86)%\Inno Setup %%V\ISCC.exe" set "ISCC=%ProgramFiles(x86)%\Inno Setup %%V\ISCC.exe"
    if exist "%ProgramFiles%\Inno Setup %%V\ISCC.exe" set "ISCC=%ProgramFiles%\Inno Setup %%V\ISCC.exe"
)
if not defined ISCC (
    echo ERROR: Inno Setup 6 or 7 not found. Install it from https://jrsoftware.org/isdl.php
    goto :fail
)
echo Using compiler: %ISCC%

if "%DOBUILD%"=="1" (
    echo =======================================================
    echo Building VittixReport artifacts ^(build.bat^)...
    echo =======================================================
    call build.bat
    if errorlevel 1 (
        echo ERROR: build.bat failed.
        goto :fail
    )
)

echo =======================================================
echo Checking installable artifacts...
echo =======================================================
set "MISSING=0"
for %%F in (
    "build\bpl\VittixReportRuntime.bpl"
    "build\bpl\VittixReportDesign.bpl"
    "build\dcp\VittixReportRuntime.dcp"
    "build\dcp\VittixReportDesign.dcp"
    "vittixdesigner\VittixDesigner.exe"
    "demo\VittixReportDemo.exe"
) do (
    if not exist %%F (
        echo   MISSING: %%F
        set "MISSING=1"
    )
)
if "%MISSING%"=="1" (
    echo.
    echo ERROR: artifacts missing. Run build.bat first ^(or re-run this script
    echo with -build to compile everything automatically^).
    echo The demo exe is built by tools\ci_gate.ps1 -IncludePackages or from
    echo demo\VittixReportDemo.dproj.
    goto :fail
)

echo =======================================================
echo Compiling setup: VittixReport-%VERSION%-setup.exe
echo =======================================================
"%ISCC%" "installer\VittixReport.iss" /DAppVersion=%VERSION%
if errorlevel 1 goto :fail

echo.
echo =======================================================
echo Setup created: build\installer\VittixReport-%VERSION%-setup.exe
echo =======================================================
popd
exit /b 0

:fail
popd
exit /b 1
