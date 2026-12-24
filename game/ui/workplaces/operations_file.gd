class_name OperationsFile
extends Control
## M4.7 (Feedback M4.6 L3 „Menü schöner … wie eine Akte mit Auflistungen, Diagrammen und Zahlen“, Empfehlung A):
## Betriebsakte am Arbeitsplatz – Manilamappe mit Heftklammer und Karteireiter, darin getippte Formblätter mit
## Diagrammen von Hand. Ersetzt die grüne Kreidetafel (vorher doppelte Überschrift, halber Bildschirm leer).
##  * data(place, view, now) liefert reine Daten (headless prüfbar) – nur die Kategorien des Ortes (Workplaces.CATEGORIES).
##  * Formblätter je Abschnitt (kind): &"tally" (Einsatzbereitschaft als Balken), &"aircraft" (Karteikarte je Maschine:
##    Draufsicht mit rot schraffierten Schäden, Balken Sprit/Munition, Ausrüstung), &"stocks" (Lagerbestand als Säulen mit
##    Mindestmarke), &"lines" (getippte Liste – Rückfall für Plätze ohne eigene Gestaltung).
##  * Muster ist das Werkstattbüro (WORKSHOP); die übrigen Plätze zeigen ihre Zeilen als getipptes Formblatt und
##    bekommen ihre Diagramme später über weitere Abschnittsarten (gleiche Zeichenroutinen).

const PAGE_W := 600.0
const MANILA := Color(0.80, 0.69, 0.48)
const MANILA_DARK := Color(0.60, 0.49, 0.31)
const PAPER := Color(0.965, 0.945, 0.885)
const INK := Color(0.16, 0.12, 0.08)
const INK_SOFT := Color(0.16, 0.12, 0.08, 0.55)
const RED := Color(0.70, 0.13, 0.09)
const BLUE_PENCIL := Color(0.18, 0.30, 0.55)
const GREEN_OK := Color(0.22, 0.42, 0.22)
const CARD_W := 268.0
const CARD_H := 118.0
const MAX_CARDS := 6
## Formblatt-Nummern je Ort (Zeitstil).
const FORMS := {&"werkstattbuero": "W 3", &"schreibstube": "N 1", &"auswertung": "A 2", &"flugleitung": "P 4",
	&"bereitschaft": "F 1"}

var place: StringName = Workplaces.WORKSHOP
var sheet := {}
var font_head: Font
var font_type: Font


func _init() -> void:
	name = "Betriebsakte"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_head = PeriodTheme.head_font()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Courier New", "Courier Prime", "Liberation Mono", "DejaVu Sans Mono", "Monospace"])
	sf.font_weight = 500
	font_type = sf


# --- Daten -------------------------------------------------------------------------------------------------------

## Inhalt der Akte: {title, form, stand, sections: [{kind, title, …}]}. Nur Daten des Ortes.
static func data(p_place: StringName, view: NationView, now_s: float) -> Dictionary:
	var out := {title = Workplaces.title(p_place), form = String(FORMS.get(p_place, "–")),
		stand = "Partiezeit %d:%02d" % [int(now_s / 3600.0), int(fmod(now_s / 60.0, 60.0))], sections = []}
	if view == null:
		return out
	if p_place == Workplaces.WORKSHOP:
		out.sections.append(_tally(view))
		out.sections.append(_aircraft_cards(view))
		out.sections.append(_stock_columns(view, [&"fuel_store", &"ammo_bunker"], "Platz-Lager (Abgabe an die Maschinen)"))
	else:
		out.sections.append({kind = &"lines", title = "Lagemeldung", lines = Workplaces.lines(p_place, view, now_s)})
	return out


## Einsatzbereitschaft aus dem Kontingent (AircraftPool): bereit / im Einsatz / unterwegs / verloren.
static func _tally(view: NationView) -> Dictionary:
	var ne := view.own()
	var t := {kind = &"tally", title = "Einsatzbereitschaft", ready = 0, in_use = 0, transit = 0, lost = 0}
	if ne != null and ne.aircraft != null:
		t.ready = ne.aircraft.ready
		t.in_use = ne.aircraft.in_use.size()
		t.transit = ne.aircraft.in_transit
		t.lost = ne.aircraft.lost
	return t


## Karteikarte je eigene Maschine in der Welt (Name, Lage, Sprit, Munition, Schäden je Zone, Ausrüstung).
static func _aircraft_cards(view: NationView) -> Dictionary:
	var cards: Array = []
	for a in own_aircraft(view.nation_id):
		var st := GroundHudData.aircraft_status(a)
		var ammo := 0.0
		var cap := 0.0
		for g in st.guns:
			ammo += float(g.ammo)
			cap += float(g.cap)
		var air: bool = a.has_method("seat_on_ground") and not a.seat_on_ground()
		var where := "in der Luft" if air else "am Platz"
		var hl: float = st.health
		cards.append({name = String(st.name), id = (a as Aircraft).entity_id, where = where,
			state = "Reparatur nötig" if hl < 0.85 else ("leichte Schäden" if hl < 0.999 else "klar"),
			fuel = float(st.fuel_frac), ammo = ammo / cap if cap > 0.0 else 0.0, health = hl, zones = st.zones,
			loadout = String(st.get("loadout", "")), wait = String(st.get("state", ""))})
	return {kind = &"aircraft", title = "Wartungskarten je Maschine", cards = cards}


## Eigene Flugzeuge der Nation in der Welt (angemeldete Ziele), nach Kennung.
static func own_aircraft(nation: int) -> Array:
	var out: Array = []
	for t in ProjectileSystem.targets():
		var n = t.get("node") if t is Object else null
		if n is Aircraft and is_instance_valid(n) and (n as Aircraft).nation_id == nation:
			out.append(n)
	out.sort_custom(func(a, b): return GroundHudData.aircraft_name(a).naturalnocasecmp_to(GroundHudData.aircraft_name(b)) < 0)
	return out


## Lagerbestand als Säulen: je Ware im Lager (Wert, Fassung, Mindestbestand falls gesetzt).
static func _stock_columns(view: NationView, ids: Array, title: String) -> Dictionary:
	var cols: Array = []
	var ne := view.own()
	if ne != null:
		for id in ids:
			var s := ne.first_of(id)
			if s == null:
				continue
			var st: Object = ne.store(s.id)
			for g in Goods.CARGO:
				var cap := NationEconomy.capacity_of(st, g)
				if cap > 0.0 and cap < INF:
					var mins: Dictionary = ne.min_stock.get(s.id, {})
					cols.append({label = Goods.display_name(g), value = Goods.available(st, g), cap = cap,
						unit = String(Goods.UNITS.get(g, "")), min = float(mins.get(g, -1.0))})
	return {kind = &"stocks", title = title, cols = cols}


# --- Bild --------------------------------------------------------------------------------------------------------

func set_sheet(d: Dictionary) -> void:
	sheet = d
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# Mappe (Manila) mit Karteireiter und Schatten
	draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35))
	var tab := Rect2(Vector2(22, -26), Vector2(250, 30))
	draw_rect(tab, MANILA_DARK)
	draw_string(font_head, tab.position + Vector2(12, 21), "BETRIEBSAKTE · %s" % String(sheet.get("title", "")).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, tab.size.x - 20, 15, INK)
	draw_rect(r, MANILA)
	draw_rect(r, MANILA_DARK, false, 2.0)
	# Blatt (Formular) mit Lochrand
	var page := Rect2(Vector2(16, 14), size - Vector2(32, 26))
	draw_rect(Rect2(page.position + Vector2(3, 3), page.size), Color(0, 0, 0, 0.12))
	draw_rect(page, PAPER)
	for i in 2:
		draw_circle(Vector2(page.position.x + 14, page.position.y + page.size.y * (0.3 + 0.4 * i)), 5.0, MANILA)
	# Heftklammer oben links
	var clip := Rect2(Vector2(page.position.x + 30, page.position.y - 10), Vector2(16, 44))
	draw_rect(clip, Color(0.55, 0.56, 0.58), false, 2.5)
	draw_rect(clip.grow(-4), Color(0.70, 0.71, 0.73), false, 1.5)
	var x0 := page.position.x + 34.0
	var w := page.size.x - 52.0
	var y := page.position.y + 30.0
	# Kopf des Formblatts
	draw_string(font_type, Vector2(x0 + 26, y), "Formblatt %s" % String(sheet.get("form", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_SOFT)
	draw_string(font_type, Vector2(x0, y), "Stand: %s" % String(sheet.get("stand", "")), HORIZONTAL_ALIGNMENT_RIGHT, w, 13, INK_SOFT)
	y += 26.0
	draw_string(font_head, Vector2(x0, y), String(sheet.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w, 24, INK)
	y += 8.0
	draw_line(Vector2(x0, y), Vector2(x0 + w, y), INK, 1.5)
	draw_line(Vector2(x0, y + 3), Vector2(x0 + w, y + 3), INK, 0.8)
	y += 18.0
	for sec in sheet.get("sections", []):
		if y > page.end.y - 30.0:
			break
		y = _section(sec, x0, y, w, page.end.y - 14.0)
		y += 14.0
	# Stempel „GEPRÜFT“ unten rechts (Zeitstil)
	var sp := Vector2(page.end.x - 150, page.end.y - 34)
	draw_set_transform(sp, deg_to_rad(-8.0))
	draw_rect(Rect2(Vector2(-6, -20), Vector2(132, 28)), Color(RED, 0.55), false, 2.0)
	draw_string(font_head, Vector2(0, 0), "DIENSTSACHE", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(RED, 0.55))
	draw_set_transform(Vector2.ZERO)


func _section(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	draw_string(font_type, Vector2(x, y), String(sec.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w, 14, INK)
	draw_line(Vector2(x, y + 4), Vector2(x + w, y + 4), INK_SOFT, 1.0)
	y += 14.0
	match StringName(sec.get("kind", &"")):
		&"tally":
			return _draw_tally(sec, x, y, w)
		&"aircraft":
			return _draw_cards(sec, x, y, w, y_max)
		&"stocks":
			return _draw_stocks(sec, x, y, w, y_max)
		_:
			return _draw_lines(sec, x, y, w, y_max)


## Gestapelter Balken: bereit (grün) / im Einsatz (blau) / unterwegs (Bleistift) / verloren (rot), Zahlen getippt.
func _draw_tally(sec: Dictionary, x: float, y: float, w: float) -> float:
	var parts := [[int(sec.ready), GREEN_OK, "bereit"], [int(sec.in_use), BLUE_PENCIL, "im Einsatz"],
		[int(sec.transit), INK_SOFT, "unterwegs"], [int(sec.lost), RED, "verloren"]]
	var total := 0
	for p in parts:
		total += int(p[0])
	var bar := Rect2(Vector2(x, y + 6), Vector2(w, 22))
	draw_rect(bar, Color(1, 1, 1, 0.5))
	var cx := bar.position.x
	for p in parts:
		if total <= 0 or int(p[0]) <= 0:
			continue
		var pw := bar.size.x * float(p[0]) / float(total)
		_hatch(Rect2(Vector2(cx, bar.position.y), Vector2(pw, bar.size.y)), p[1], 6.0)
		cx += pw
	draw_rect(bar, INK, false, 1.2)
	var lx := x
	for p in parts:
		var t := "%s %d" % [p[2], int(p[0])]
		draw_rect(Rect2(Vector2(lx, y + 38), Vector2(10, 10)), p[1])
		draw_string(font_type, Vector2(lx + 14, y + 48), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		lx += font_type.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 32.0
	return y + 58.0


## Karteikarten (2 Spalten): Draufsicht mit Schäden, Balken Sprit/Munition, Lage und Ausrüstung.
func _draw_cards(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var cards: Array = sec.get("cards", [])
	if cards.is_empty():
		draw_string(font_type, Vector2(x, y + 18), "Keine Maschine am Platz gemeldet.", HORIZONTAL_ALIGNMENT_LEFT, w, 13, INK_SOFT)
		return y + 26.0
	var cw := (w - 12.0) * 0.5
	var shown := 0
	for i in cards.size():
		var row := i / 2
		var cy := y + 6.0 + row * (CARD_H + 10.0)
		if cy + CARD_H > y_max - 120.0 or shown >= MAX_CARDS:
			break
		_card(cards[i], Rect2(Vector2(x + (i % 2) * (cw + 12.0), cy), Vector2(cw, CARD_H)))
		shown += 1
	var rows := ceili(shown / 2.0)
	var yy := y + 6.0 + rows * (CARD_H + 10.0)
	if shown < cards.size():
		draw_string(font_type, Vector2(x, yy + 12), "… weitere %d Karten im Kasten" % (cards.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, w, 12, INK_SOFT)
		yy += 18.0
	return yy


func _card(c: Dictionary, r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.10))
	draw_rect(r, Color(0.99, 0.98, 0.94))
	draw_line(Vector2(r.position.x, r.position.y + 24), Vector2(r.end.x, r.position.y + 24), Color(RED, 0.6), 1.0)
	for k in 4:
		var ly := r.position.y + 44 + k * 18
		draw_line(Vector2(r.position.x + 4, ly), Vector2(r.end.x - 4, ly), Color(BLUE_PENCIL, 0.15), 1.0)
	draw_rect(r, INK_SOFT, false, 1.0)
	draw_string(font_head, r.position + Vector2(8, 19), String(c.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 110, 16, INK)
	var stc := RED if float(c.health) < 0.85 else (INK if float(c.health) < 0.999 else GREEN_OK)
	draw_string(font_type, r.position + Vector2(8, 19), String(c.where), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16, 11, INK_SOFT)
	# Draufsicht mit Schäden (links)
	_plane(Rect2(r.position + Vector2(6, 30), Vector2(78, 80)), c.zones)
	# Balken rechts
	var bx := r.position.x + 92.0
	var bw := r.size.x - 100.0
	_meter(Vector2(bx, r.position.y + 38), bw, "Sprit", float(c.fuel))
	_meter(Vector2(bx, r.position.y + 62), bw, "Mun.", float(c.ammo))
	_meter(Vector2(bx, r.position.y + 86), bw, "Zelle", float(c.health))
	var lo := String(c.loadout) if String(c.loadout) != "" else "Jäger"
	if String(c.wait) != "":
		lo += " · " + String(c.wait)
	draw_string(font_type, Vector2(bx, r.end.y - 6), lo, HORIZONTAL_ALIGNMENT_LEFT, bw * 0.45, 11, INK_SOFT)
	draw_string(font_type, Vector2(bx, r.end.y - 6), String(c.state), HORIZONTAL_ALIGNMENT_RIGHT, bw, 11, stc)


## Balken mit Beschriftung und Prozentzahl (getippt), Füllung schraffiert (Bleistift).
func _meter(p: Vector2, w: float, label: String, f: float) -> void:
	var lw := 44.0
	draw_string(font_type, p + Vector2(0, 11), label, HORIZONTAL_ALIGNMENT_LEFT, lw, 12, INK)
	var bar := Rect2(p + Vector2(lw, 1), Vector2(w - lw - 40.0, 12))
	var col := RED if f < 0.25 else (INK if f < 0.6 else GREEN_OK)
	_hatch(Rect2(bar.position, Vector2(bar.size.x * clampf(f, 0.0, 1.0), bar.size.y)), col, 4.0)
	draw_rect(bar, INK, false, 1.0)
	draw_string(font_type, Vector2(bar.end.x + 4, p.y + 11), "%d %%" % roundi(f * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 40, 12, col)


## Draufsicht (Nase oben) mit Zonen: Umriss Tinte, Schaden rot schraffiert (dichter = schlimmer).
func _plane(r: Rect2, zones) -> void:
	var Z := DamageModel.Zone
	var s := minf(r.size.x / 110.0, r.size.y / 112.0)
	var o := r.position + Vector2((r.size.x - 110.0 * s) * 0.5, 0)
	var shapes := [
		[Z.ENGINE, [Vector2(49, 0), Vector2(61, 0), Vector2(61, 22), Vector2(49, 22)]],
		[Z.COCKPIT, [Vector2(50, 24), Vector2(60, 24), Vector2(60, 40), Vector2(50, 40)]],
		[Z.FUEL_L, [Vector2(30, 40), Vector2(49, 40), Vector2(49, 55), Vector2(30, 55)]],
		[Z.FUEL_R, [Vector2(61, 40), Vector2(80, 40), Vector2(80, 55), Vector2(61, 55)]],
		[Z.WING_L, [Vector2(2, 47), Vector2(28, 40), Vector2(28, 56), Vector2(4, 56)]],
		[Z.WING_R, [Vector2(82, 40), Vector2(108, 47), Vector2(106, 56), Vector2(82, 56)]],
		[Z.TAIL, [Vector2(52, 90), Vector2(58, 90), Vector2(58, 100), Vector2(76, 104), Vector2(76, 111), Vector2(34, 111),
			Vector2(34, 104), Vector2(52, 100)]],
	]
	var body := PackedVector2Array([o + Vector2(51, 40) * s, o + Vector2(59, 40) * s, o + Vector2(59, 90) * s, o + Vector2(51, 90) * s])
	draw_colored_polygon(body, Color(INK, 0.08))
	body.append(body[0])
	draw_polyline(body, INK_SOFT, 1.0, true)
	for sh in shapes:
		var pts := PackedVector2Array()
		for p in sh[1]:
			pts.append(o + p * s)
		var hp := 1.0
		if zones is PackedFloat32Array and int(sh[0]) < (zones as PackedFloat32Array).size():
			hp = (zones as PackedFloat32Array)[int(sh[0])]
		if hp < 0.98:
			draw_colored_polygon(pts, Color(RED, 0.15 + 0.45 * (1.0 - hp)))
			var bb := Rect2(pts[0], Vector2.ZERO)
			for p in pts:
				bb = bb.expand(p)
			_hatch(bb, Color(RED, 0.9), lerpf(7.0, 2.5, 1.0 - hp), true)
		var ol := pts.duplicate()
		ol.append(pts[0])
		draw_polyline(ol, INK, 1.0, true)


## Lagerbestand als Säulen (Füllung schraffiert, Fassung als Rahmen, Mindestbestand als rote Strichmarke).
func _draw_stocks(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var cols: Array = sec.get("cols", [])
	if cols.is_empty():
		draw_string(font_type, Vector2(x, y + 18), "Kein Lager gemeldet.", HORIZONTAL_ALIGNMENT_LEFT, w, 13, INK_SOFT)
		return y + 26.0
	var h := clampf(y_max - y - 60.0, 50.0, 110.0)
	var n := cols.size()
	var step := w / float(n)
	var cw := minf(34.0, step * 0.5)
	var base := y + 8.0 + h
	draw_line(Vector2(x, base), Vector2(x + w, base), INK, 1.2)
	for i in n:
		var c: Dictionary = cols[i]
		var cx := x + step * (i + 0.5)
		var f := clampf(float(c.value) / maxf(float(c.cap), 1.0), 0.0, 1.0)
		var frame := Rect2(Vector2(cx - cw * 0.5, base - h), Vector2(cw, h))
		var col := RED if f < 0.25 else GREEN_OK
		_hatch(Rect2(Vector2(frame.position.x, base - h * f), Vector2(cw, h * f)), col, 4.0)
		draw_rect(frame, INK_SOFT, false, 1.0)
		if float(c.min) > 0.0:
			var my := base - h * clampf(float(c.min) / float(c.cap), 0.0, 1.0)
			draw_dashed_line(Vector2(frame.position.x - 5, my), Vector2(frame.end.x + 5, my), RED, 1.5, 3.0)
		draw_string(font_type, Vector2(cx - step * 0.5, base - h * f - 4), "%d %%" % roundi(f * 100.0), HORIZONTAL_ALIGNMENT_CENTER, step, 11, col)
		var words := String(c.label).split(" ", false, 1)
		for k in words.size():
			draw_string(font_type, Vector2(cx - step * 0.5, base + 14 + k * 13), words[k], HORIZONTAL_ALIGNMENT_CENTER, step - 2, 11, INK)
		draw_string(font_type, Vector2(cx - step * 0.5, base + 42), "%s %s" % [_num(float(c.value)), String(c.unit)],
			HORIZONTAL_ALIGNMENT_CENTER, step - 2, 10, INK_SOFT)
	return base + 50.0


func _draw_lines(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var lines: Array = Array(sec.get("lines", []))
	if lines.is_empty():
		lines = ["Keine Meldungen."]
	y += 6.0
	for l in lines:
		var parts := TurnaroundDisplay.wrap_lines(String(l), 13, w - 24.0)
		for k in parts.size():
			if y > y_max - 18.0:
				return y
			y += 18.0
			if k == 0:
				draw_string(font_type, Vector2(x, y), "–", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
			draw_string(font_type, Vector2(x + 16, y), parts[k], HORIZONTAL_ALIGNMENT_LEFT, w - 16, 13, INK)
		y += 3.0
	return y + 6.0


static func _num(v: float) -> String:
	var s := str(roundi(v))
	var out := ""
	var n := s.length()
	for i in n:
		out += s[i]
		if (n - 1 - i) % 3 == 0 and i < n - 1:
			out += "."
	return out


## Schraffur (45°) in einem Rechteck – Bleistift-Optik.
func _hatch(r: Rect2, col: Color, gap: float, sparse := false) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	if not sparse:
		draw_rect(r, Color(col, 0.22))
	var d := -r.size.y
	while d < r.size.x:
		var a := Vector2(r.position.x + maxf(d, 0.0), r.position.y + maxf(-d, 0.0))
		var bx := minf(d + r.size.y, r.size.x)
		var b := Vector2(r.position.x + bx, r.position.y + (bx - d))
		draw_line(a, b, Color(col, 0.75), 1.0, true)
		d += gap
