#!/usr/bin/env bash
# Uso: tools/build.sh <pasta em builds/>   (ex.: tools/build.sh m1)
set -e
cd "$(dirname "$0")/.."
G="${GODOT_BIN:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
mkdir -p "builds/$1"
touch builds/.gdignore
"$G" --headless --path . --import >/dev/null 2>&1 || true
"$G" --headless --path . --export-release "Windows Desktop" "builds/$1/LarDoceVida.exe"
ls -la "builds/$1"
