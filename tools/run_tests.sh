#!/usr/bin/env bash
# Importa o projeto e roda todos os testes. Saída diferente de 0 em qualquer falha.
# Uso: bash tools/run_tests.sh   (GODOT_BIN=/caminho/do/godot para trocar o executável)
set -u
cd "$(dirname "$0")/.." || exit 2

DEFAULT_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
GODOT="${GODOT_BIN:-$DEFAULT_GODOT}"
if [ ! -f "$GODOT" ]; then
	echo "Godot não encontrado em '$GODOT'. Defina GODOT_BIN." >&2
	exit 2
fi

mkdir -p reports screenshots
: > reports/.gdignore
: > screenshots/.gdignore
LOG="reports/run_tests.log"

# Erros de script não mudam o código de saída do Godot: procuramos no log.
fail_on_script_errors() {
	if grep -qE "SCRIPT ERROR|Parse Error|Compile Error|Failed to load script" "$LOG"; then
		echo "FALHOU: erros de script durante: $1" >&2
		grep -E -A2 "SCRIPT ERROR|Parse Error|Compile Error|Failed to load script" "$LOG" >&2
		exit 1
	fi
}

echo "== Importando o projeto =="
"$GODOT" --headless --path . --import >"$LOG" 2>&1 || { cat "$LOG"; echo "FALHOU: importação" >&2; exit 1; }
fail_on_script_errors "importação"

echo "== Rodando os testes =="
"$GODOT" --headless --path . -s -d --remote-debug tcp://127.0.0.1:0 \
	res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -c -a res://tests 2>&1 | tee "$LOG"
code=${PIPESTATUS[0]}
fail_on_script_errors "testes"
if [ "$code" -ne 0 ]; then
	echo "FALHOU: gdUnit4 saiu com código $code" >&2
	exit "$code"
fi

echo "== Abrindo o jogo em headless (fumaça) =="
"$GODOT" --headless --path . --quit-after 60 >"$LOG" 2>&1 || { cat "$LOG"; echo "FALHOU: o jogo não abriu" >&2; exit 1; }
if grep -qE "^(SCRIPT )?ERROR" "$LOG"; then
	cat "$LOG"
	echo "FALHOU: erros ao abrir o jogo" >&2
	exit 1
fi
echo "OK: tudo passou."
