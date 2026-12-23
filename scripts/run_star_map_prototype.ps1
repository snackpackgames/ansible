# THROWAWAY PROTOTYPE LAUNCHER — Ticket #20 (Map #16)
# Runs the interactive Fog-of-War Star Map UI prototype in Godot 4.
# Usage:
#   .\scripts\run_star_map_prototype.ps1
#   .\scripts\run_star_map_prototype.ps1 -Variant B -Ship 1 -Phone
param(
    [ValidateSet("A", "B", "C", "D")]
    [string]$Variant = "D",
    [int]$Ship = 0,
    [switch]$Jury,
    [switch]$Phone
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$ClientDir = Join-Path $RepoRoot "client"

$Godot = @(
    $env:GODOT_BIN,
    $env:GODOT_PATH,
    "C:\Program Files\Godot\Godot_v4.5.1-stable_win64.exe",
    "C:\Program Files\Godot\Godot_v4.5.1-stable_win64_console.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

if (-not $Godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $Godot = $cmd.Source }
}

if (-not $Godot) {
    Write-Error "Could not locate Godot 4.5+ binary. Set GODOT_BIN or install to C:\Program Files\Godot\"
    exit 1
}

$UserArgs = @("--variant=$Variant", "--ship=$Ship")
if ($Jury) { $UserArgs += "--jury" }
if ($Phone) { $UserArgs += "--phone" }

if (-not (Test-Path (Join-Path $ClientDir ".godot\global_script_class_cache.cfg"))) {
    Write-Host "First run in this checkout: importing Godot assets and class cache..."
    & $Godot --headless --path $ClientDir --import --quit | Out-Null
}

Write-Host "Launching Star Map UI Prototype (Variant $Variant) via $Godot"
& $Godot --path $ClientDir "res://scenes/prototype_star_map.tscn" -- @UserArgs
