#!/usr/bin/env bash
# Capturas (abre janela): tools/shot.sh <pasta> <cenario>... [-- args extras]
cd "$(dirname "$0")/.." || exit 2
G="${GODOT_BIN:-$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
dir="screenshots/$1"; shift
names=(); extra=()
while [ $# -gt 0 ]; do
	if [ "$1" = "--" ]; then shift; extra=("$@"); break; fi
	names+=("$1"); shift
done
for name in "${names[@]}"; do
	timeout 60 "$G" --path . -- --scenario="$name" --screenshot="$dir/$name.png" "${extra[@]}" 2>&1 | grep -E -A2 "ERROR|Captura" | head -12
done
