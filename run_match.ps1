# Runs the headless match simulator.
# Usage:  .\run_match.ps1 --seed=42
#         .\run_match.ps1 --series=200 --blue=70 --red=60
# Set $env:GODOT to override the Godot executable path.

$godot = $env:GODOT
if (-not $godot) {
    $godot = Join-Path $HOME "Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
}
if (-not (Test-Path $godot)) {
    Write-Error "Godot not found at '$godot'. Set `$env:GODOT to your Godot console executable."
    exit 1
}

& $godot --headless --path $PSScriptRoot --script res://sim/cli/run_match.gd "--" @args
