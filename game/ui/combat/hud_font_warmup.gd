class_name HudFontWarmup
extends RefCounted
## M4.2 (Punkt 4, Einzelbild-Hänger beim Aussteigen, F8-Berichte M4.0 25–35 ms, headless gemessen
## 45–75 ms beim ersten Aussteigen): Die HUD-Schriften (Inter, Inter fett, Oswald) werden beim ersten
## Messen bzw. Zeichnen in einer neuen Größe eingerichtet (Schriftdatei, Formung) – 15–20 ms je Schrift
## und Größe. Das Boden-HUD benutzt beim Aussteigen auf einmal mehrere neue Größen (Funk-Hinweis,
## Statuspanel, Mannschaft). Hier wird jede Schrift einmal in den HUD-Größen geformt, im Ladebildschirm.

const SIZES := [11.0, 12.0, 13.0, 14.0, 16.0, 18.0, 19.0, 20.0, 22.0, 24.0]
const SAMPLE := "Abfertigung Tanken Munition Bomben Funk ÄÖÜ äöüß 0123456789 –·→ %/:.,()"


## Rückgabe: Dauer in ms. scale = HUD-Skalierung (HudStyle.ui_scale), Größen auch skaliert.
static func run(scale := 1.0) -> float:
	var t0 := Time.get_ticks_usec()
	for sz in SIZES:
		for s in ([sz, roundf(sz * scale)] if not is_equal_approx(scale, 1.0) else [sz]):
			HudStyle.text_width(SAMPLE, s, false)
			HudStyle.text_width(SAMPLE, s, true)
	return (Time.get_ticks_usec() - t0) / 1000.0
