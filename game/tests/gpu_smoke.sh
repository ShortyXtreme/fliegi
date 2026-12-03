#!/usr/bin/env bash
# M3.16 (Durchsicht: „Textur- und Himmels-Shader werden in keinem Test kompiliert“): GPU-Rauchtest.
# Headless (run_tests.sh) gibt es keinen Shader-Compiler; hier läuft die Hauptszene mit echtem
# Renderer (xvfb + Software-OpenGL bzw. eine vorhandene GPU) auf Texturqualität Hoch (tex_on = 1,
# Himmel mit Wolken) und rendert ein Bild. Jede Zeile „SHADER ERROR“ bzw. „Shader compilation
# failed“ ist ein Fehlschlag. Dauer mit Software-Renderer einige Minuten.
#   bash tests/gpu_smoke.sh [modus=himmel_boden] [driver=opengl3]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
MODE="${1:-himmel_boden}"
DRIVER="${2:-opengl3}"
OUT="$(mktemp -d -t flugkern_gpu.XXXXXX)"
LOG="$OUT/log.txt"
SHOT_PREFIX=gpu_ timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . --rendering-driver "$DRIVER" \
	--resolution 480x270 --script res://tools/screenshot_m3_13.gd -- "$OUT" "$MODE" hoch > "$LOG" 2>&1
CODE=$?
ERR=$(grep -cE "SHADER ERROR|Shader compilation failed|shader.*error" "$LOG" || true)
if [ "$ERR" -gt 0 ]; then
	grep -E -A3 "SHADER ERROR|Shader compilation failed" "$LOG" | head -40
	echo "ROT: $ERR Shader-Fehler (Log: $LOG)"
	exit 1
fi
if [ "$CODE" -ne 0 ] || ! ls "$OUT"/gpu_*.png >/dev/null 2>&1; then
	echo "ROT: kein Bild (Exit $CODE, Log: $LOG)"
	exit 1
fi
echo "GRÜN: Shader übersetzt, Bild $(ls "$OUT"/gpu_*.png)"
