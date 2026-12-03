#!/usr/bin/env bash
# Startet alle Headless-Tests. Exit-Code 0 = alle grün.
# Optional: GODOT=/pfad/zu/godot ./tests/run_tests.sh [--only=takeoff]
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
# M3.5: Boden-Texturen aus den .glb extrahieren (siehe tools/build_windows.sh)
python3 tools/extract_glb_images.py assets/ground/*.glb >/dev/null || true
# Import (Klassen-Cache, Ressourcen) sicherstellen
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
# M3.16 (Durchsicht S13): Ergebnis aus der Zeile „x/y Tests bestanden“ UND dem Exit-Code werten.
# Ein Fehlschlag (x < y) oder ein abgebrochener Lauf (keine Zeile) ist immer rot; ein Absturz beim
# Beenden nach grünen Tests wird eigens gemeldet (und bleibt rot), statt Fehlschläge zu überdecken.
LOG="$(mktemp -t flugkern_tests.XXXXXX)"
trap 'rm -f "$LOG"' EXIT
set +e
"$GODOT" --headless --path . --fixed-fps 60 --script res://tests/test_runner.gd -- "$@" 2>&1 | tee "$LOG"
CODE=${PIPESTATUS[0]}
set -e
SUMMARY="$(grep -E '^[0-9]+/[0-9]+ Tests bestanden' "$LOG" | tail -n 1 || true)"
if [ -z "$SUMMARY" ]; then
	if grep -q -- '--list' <<<"$*"; then exit "$CODE"; fi
	echo "FEHLER: Testlauf ohne Ergebnis abgebrochen (Exit $CODE)" >&2
	exit $(( CODE == 0 ? 1 : CODE ))
fi
PASSED="${SUMMARY%%/*}"
TOTAL="${SUMMARY#*/}"; TOTAL="${TOTAL%% *}"
if [ "$PASSED" != "$TOTAL" ]; then
	echo "ROT: $((TOTAL - PASSED)) von $TOTAL Tests fehlgeschlagen (Exit $CODE)" >&2
	exit 1
fi
if [ "$CODE" -ne 0 ]; then
	echo "WARNUNG: alle $TOTAL Tests grün, aber Godot endete mit Exit $CODE (Absturz beim Beenden? siehe core/app_shutdown.gd)" >&2
	exit "$CODE"
fi
exit 0
