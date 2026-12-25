class_name TurnaroundDisplay
extends Control
## Abfertigungszeit (läuft, danach Sterne + Bestzeit für einige Sekunden) und Alarm-Banner
## („Roter Verband im Anflug – 2:47“). Liest Turnaround (Strang G) bzw. GroundEvents.
## M4.7 (Feedback M4.6 L2 „Feld oben rechts soll weg … nur bei Alarm“): Das Feld oben rechts erscheint nur
## noch, solange eine Abfertigung wirklich läuft (angefordert), bzw. RESULT_SHOW s für das Ergebnis – nicht
## mehr im Wartezustand („bereit – per Funk anfordern“). Der einmalige Funk-Hinweis liegt als Zettel
## unten über der Tasten-Leiste (notice_slip), nicht mehr im Feld oben rechts.

const W := 280.0
const RESULT_SHOW := 8.0
const ALARM_W := 520.0

## Abfertigung: {running, waiting, elapsed, best (-1 = keine), stars, new_best, result_t}
## M3.16 (S8): waiting = Uhr wartet auf die erste Anforderung („bereit – per Funk anfordern“).
var timer := {}
## M3.16 (S2): einmalige Meldung unter der Uhr (Text, Restzeit in s).
var notice := ""
var notice_left := 0.0
const NOTICE_S := 12.0
const WAIT_TEXT := "bereit – per Funk anfordern"
const RADIO_HINT := "Personal kommt nur auf Funk: Funkgerät › Kanal 4 › „Kompletter Ablauf“"
## M3.17 (F5): Meldungen breiter als die Uhr wachsen nach links und brechen um (nichts abgeschnitten).
const NOTICE_MAX_W := 420.0


## M3.17 (F5): Funk-Hinweis aus der aktuellen Einstellung „Bodenpersonal (eigene Maschine)“
## (current = angezeigter Wert, z. B. „Nur auf Funk“; other = Alternative, z. B. „Automatik“).
static func radio_hint_text(current: String, other: String) -> String:
	var s := RADIO_HINT + "\nEinstellung „Bodenpersonal“: " + current
	if other != "" and other != current:
		s += " (im Menü auf „%s“ umstellbar)" % other
	return s


## M3.17 (F5): Zeilen umbrechen, sodass keine breiter als max_w ist (Wortgrenzen).
## M4.2 (Punkt 4): Der Funk-Hinweis beim ersten Aussteigen kostete im ersten Bild 25–50 ms – jedes
## Wort maß die ganze wachsende Zeile neu (quadratisch, zweimal je Bild). Jetzt: jedes Wort einmal
## messen, Zeilenbreite aufsummieren, Ergebnis je (Text, Größe, Breite) zwischenspeichern.
static var _wrap_cache := {}


static func wrap_lines(text: String, size: float, max_w: float) -> PackedStringArray:
	var key := "%s|%.1f|%.1f" % [text, size, max_w]
	if _wrap_cache.has(key):
		return _wrap_cache[key]
	var out := PackedStringArray()
	var space := HudStyle.text_width(" ", size, false)
	for para in text.split("\n"):
		var line := ""
		var w := 0.0
		for word in para.split(" ", false):
			var ww := HudStyle.text_width(word, size, false)
			if line != "" and w + space + ww > max_w:
				out.append(line)
				line = word
				w = ww
			else:
				w = ww if line == "" else w + space + ww
				line = word if line == "" else line + " " + word
		out.append(line)
	if _wrap_cache.size() > 64:
		_wrap_cache.clear()
	_wrap_cache[key] = out
	return out


func show_notice(text: String, seconds := NOTICE_S) -> void:
	notice = text
	notice_left = seconds
## Alarm: Restzeit in s (< 0 = kein Alarm)
var alarm_left := -1.0
var alarm_text := "Roter Verband im Anflug"
var _pulse := 0.0
var alarm_banner: Control
## M4.7 (L2): Zettel unten Mitte für den einmaligen Funk-Hinweis (GroundHud positioniert ihn).
var notice_slip: Control


## M4.9: Banner und Zettel hängt erst GroundHud ein. Bleiben sie ohne Eltern (Anzeige allein), mit freigeben.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [alarm_banner, notice_slip]:
			if is_instance_valid(c) and (c as Control).get_parent() == null:
				(c as Control).free()


func _init() -> void:
	name = "TurnaroundDisplay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_banner = Control.new()
	alarm_banner.name = "AlarmBanner"
	alarm_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_banner.draw.connect(_draw_alarm)
	notice_slip = Control.new()
	notice_slip.name = "HintSlip"
	notice_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_slip.draw.connect(_draw_notice_slip)


func tick(dt: float) -> void:
	_pulse = fmod(_pulse + dt, 1.0)
	notice_left = maxf(notice_left - dt, 0.0)
	queue_redraw()
	alarm_banner.visible = alarm_left >= 0.0
	alarm_banner.queue_redraw()
	notice_slip.visible = notice_visible()
	notice_slip.queue_redraw()


## Feld oben rechts: nur bei laufender (angeforderter) Abfertigung oder kurz für das Ergebnis.
func timer_visible() -> bool:
	var running := bool(timer.get("running", false)) and not bool(timer.get("waiting", false))
	return running or float(timer.get("result_t", 0.0)) > 0.0


## M4.7 (L2): Funk-Hinweis-Zettel unten sichtbar?
func notice_visible() -> bool:
	return notice_left > 0.0 and notice != ""


## Text der Uhr: Zeit, oder WAIT_TEXT solange noch nichts angefordert ist.
func clock_text() -> String:
	if bool(timer.get("waiting", false)):
		return WAIT_TEXT
	return GroundHudData.clock(float(timer.get("elapsed", 0.0)))


func _stars(x: float, y: float, n: int) -> void:
	for i in 3:
		var c := Vector2(x + i * 26, y)
		var pts := PackedVector2Array()
		for k in 10:
			var r := 10.0 if k % 2 == 0 else 4.2
			var a := -PI * 0.5 + k * TAU / 10.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, HudStyle.CAUTION if i < n else Color(HudStyle.VALUE, 0.14))


func _draw() -> void:
	if not timer_visible():
		return
	var running: bool = timer.get("running", false)
	var h := 84.0
	HudStyle.draw_panel(self, Rect2(0, 0, W, h), 10)
	HudStyle.heading(self, Vector2(14, 20), "ABFERTIGUNG" if running else "ABFERTIGUNG FERTIG", 10)
	HudStyle.text(self, Vector2(14, 56), clock_text(), 32, HudStyle.VALUE if running else HudStyle.ACCENT, true)
	var best: float = timer.get("best", -1.0)
	HudStyle.text(self, Vector2(W - 14, 76), "Bestzeit " + (GroundHudData.clock(best) if best > 0 else "–"), 13,
			HudStyle.LABEL, false, 2)
	if not running:
		_stars(W - 74, 44, int(timer.get("stars", 0)))
		if timer.get("new_best", false):
			HudStyle.text(self, Vector2(W - 14, 20), "NEUE BESTZEIT", 11, HudStyle.CAUTION, true, 2)


## Rechteck des Hinweis-Zettels (lokal zu notice_slip, unten Mitte verankert: x zentriert, Unterkante bei y).
## M3.17 (F5): Zeilen umgebrochen, nichts ragt hinaus.
func notice_rect(y := 0.0) -> Rect2:
	var lines := wrap_lines(notice, 13, NOTICE_MAX_W - 28)
	var w := W
	for l in lines:
		w = maxf(w, HudStyle.text_width(l, 13, true) + 28)
	var h := 14.0 + lines.size() * 18.0
	return Rect2(-w * 0.5, y - h, w, h)


## Zettel (Papier, Heftstreifen) mit dem Funk-Hinweis.
func _draw_notice_slip() -> void:
	if not notice_visible():
		return
	var b := notice_slip
	var lines := wrap_lines(notice, 13, NOTICE_MAX_W - 28)
	var r := notice_rect(0.0)
	var a := clampf(notice_left, 0.0, 1.0)
	b.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.30 * a))
	b.draw_rect(r, Color(0.95, 0.91, 0.80, 0.96 * a))
	b.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Color(0.72, 0.60, 0.36, a))
	b.draw_rect(r, Color(0.45, 0.35, 0.20, 0.8 * a), false, 1.0)
	for i in lines.size():
		HudStyle.text(b, Vector2(r.position.x + 14, r.position.y + 22 + i * 18), lines[i], 13,
				Color(0.16, 0.11, 0.06, a), i == 0)


func _draw_alarm() -> void:
	if alarm_left < 0.0:
		return
	var b := alarm_banner
	var s := "%s – %s" % [alarm_text, GroundHudData.clock(alarm_left)]
	var w := maxf(ALARM_W, HudStyle.text_width(s, 24, true) + 60)
	var r := Rect2(-w * 0.5, 0, w, 46)
	var sb := StyleBoxFlat.new()
	var a := 0.72 + 0.18 * (0.5 + 0.5 * cos(_pulse * TAU))
	sb.bg_color = Color(0.34, 0.09, 0.05, a)
	sb.border_color = Color(HudStyle.WARNING, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(HudStyle.RADIUS)
	sb.anti_aliasing = true
	b.draw_style_box(sb, r)
	HudStyle.text(b, Vector2(0, 32), s, 24, HudStyle.VALUE, true, 1)
