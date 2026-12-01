@echo off
rem Exports the project for the web into .\docs (single-threaded, GitHub Pages friendly).
rem Usage: tools\export_web.cmd   (set GODOT=C:\path\to\godot.exe to override)
setlocal
set "ROOT=%~dp0.."
cd /d "%ROOT%"

if "%GODOT%"=="" (
    where godot >nul 2>nul
    if errorlevel 1 (
        set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
    ) else (
        set "GODOT=godot"
    )
)

if not exist "docs" mkdir "docs"
"%GODOT%" --headless --path "%ROOT%" --export-release "Web" "docs/index.html"
if errorlevel 1 (
    echo Web export failed.
    exit /b 1
)

type nul > "docs\.nojekyll"
echo Web build exported to docs/.
