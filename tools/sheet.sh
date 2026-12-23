#!/usr/bin/env bash
# Folha de contato: tools/sheet.sh saida.png colunas largura img...
cd "$(dirname "$0")/.." || exit 2
G="${GODOT_BIN:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
"$G" --headless --path . -s res://tools/sheet.gd -- "$@" 2>&1 | grep -E "folha|ERROR"
