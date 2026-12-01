# Exports the project for the web into ./docs (single-threaded, GitHub Pages friendly).
#
# Usage:
#   ./tools/export_web.ps1
#   ./tools/export_web.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
#
# Set $env:GODOT to a Godot executable to avoid passing -Godot every time.

param(
    [string]$Godot = $env:GODOT
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $Godot) {
    $candidates = @(
        "godot",
        "godot4",
        "C:\Users\joppe\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
    )
    foreach ($candidate in $candidates) {
        $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
        if ($cmd) {
            $Godot = $cmd.Source
            break
        }
    }
}

if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    throw "Godot executable not found. Pass -Godot or set the GODOT environment variable."
}

New-Item -ItemType Directory -Force -Path "$root\docs" | Out-Null

& $Godot --headless --path $root --export-release "Web" "docs/index.html"
if ($LASTEXITCODE -ne 0) {
    throw "Web export failed (exit code $LASTEXITCODE)."
}

# Prevent GitHub Pages from running the files through Jekyll.
New-Item -ItemType File -Force -Path "$root\docs\.nojekyll" | Out-Null

Write-Host "Web build exported to docs/ (open docs/index.html through a local web server to test)."
