@echo off
rem ==========================================================================
rem  NIGHT VAULT - command line build
rem  Needs: Visual Studio (C++ workload, includes MASM) and Irvine32 in C:\Irvine
rem  Output: bin\NightVault.exe   (SDL2.dll + SDL2_mixer.dll are already in bin)
rem ==========================================================================
setlocal enabledelayedexpansion
cd /d "%~dp0"

if "%IRVINE%"=="" set IRVINE=C:\Irvine
if not exist "%IRVINE%\Irvine32.inc" (
    echo [ERROR] Irvine32 not found in %IRVINE%  ^(set IRVINE=your\path^)
    exit /b 1
)

rem ---- find Visual Studio and load the 32-bit build environment ----
where ml.exe >nul 2>nul
if errorlevel 1 (
    set VSWHERE="%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
    if not exist !VSWHERE! (
        echo [ERROR] Visual Studio not found.
        exit /b 1
    )
    for /f "usebackq delims=" %%i in (`!VSWHERE! -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set VSDIR=%%i
    call "!VSDIR!\VC\Auxiliary\Build\vcvars32.bat" >nul 2>nul
)

if not exist build\obj mkdir build\obj

set MODULES=main engine font sprites rng level procgen pathfind guards player world light hack audio scores game ui launcher devconsole
set OBJS=
for %%m in (%MODULES%) do (
    echo   assembling %%m.asm
    ml /nologo /c /coff /Zi /W3 /Iinclude /I"%IRVINE%" /Fobuild\obj\%%m.obj src\%%m.asm >build\ml.log
    if errorlevel 1 (
        type build\ml.log
        echo [ERROR] %%m.asm failed
        exit /b 1
    )
    set OBJS=!OBJS! build\obj\%%m.obj
)

echo   linking bin\NightVault.exe
link /nologo /subsystem:console /SAFESEH:NO /DYNAMICBASE:NO /DEBUG /MAP:build\NightVault.map /OUT:bin\NightVault.exe ^
     /LIBPATH:"%IRVINE%" /LIBPATH:lib %OBJS% ^
     Irvine32.lib kernel32.lib user32.lib SDL2.lib SDL2_mixer.lib
if errorlevel 1 (
    echo [ERROR] link failed
    exit /b 1
)
echo.
echo   BUILD OK  -  run bin\NightVault.exe
endlocal
