#!/usr/bin/env bash
# Importa o projeto (registra classes novas) e mostra só os erros.
cd "$(dirname "$0")/.." || exit 2
G="${GODOT_BIN:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
"$G" --headless --path . --import 2>&1 | grep -E -A2 "SCRIPT ERROR|Parse Error|Compile Error" | head -30
