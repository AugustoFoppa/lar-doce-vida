#!/usr/bin/env bash
# Uso: tools/test_one.sh res://tests/sim/test_x.gd [...] — só o resumo e as falhas.
cd "$(dirname "$0")/.." || exit 2
G="${GODOT_BIN:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
"$G" --headless --path . --import >reports/import.log 2>&1
grep -E -A2 "SCRIPT ERROR|Parse Error|Compile Error" reports/import.log | head -30
args=()
for t in "$@"; do args+=(-a "$t"); done
"$G" --headless --path . -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
	--ignoreHeadlessMode -c "${args[@]}" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' \
	| grep -E -A6 "FAILED|SCRIPT ERROR|Parse Error|Overall|ERROR:" | grep -v -E "STARTED|^--$|Remote Debugger|remote port|at: connect|at: create_tcp|PASSED" | head -80
