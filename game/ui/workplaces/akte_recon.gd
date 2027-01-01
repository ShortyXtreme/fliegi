class_name AkteRecon
extends RefCounted
## M4.8 (Teil B Punkt 2 und 10a): Betriebsakte der Auswertung Aufklärung, „Formblatt A 2“, drei Blätter.
##  * Blatt „Leuchttisch“: je gemeldetes Feindziel ein Bild – Luftbild (Quelle Aufklärungsflug) bzw. Bleistiftskizze
##    (Sichtmeldung, Kolonnenspur, Funkhorchdienst). Die Lupe (Fokus oder Maus über dem Bild) zeigt Zustand, Füllstand,
##    Quelle und Güte. Unter dem Bild: „Stecken“ (= bestätigen, PIN_TARGET – erst dann sieht es der Stab am Lagetisch) und
##    bei unsicheren Meldungen „Verwerfen“ (DISCARD_REPORT). Darunter die Luftlage.
##  * Blatt „Horchfunk“: abgehörte Sammelmeldungen des Gegners (RadioIntercept) als Funkspruch-Streifen.
##  * Blatt „Zielkartei“: Karteikarte je bekanntem Ziel mit Alter, Zustand, Quelle, Güte und Stecknadel.
## Aufklärungsflug beim Einsatzleiter: Laufzettel in der Mappe („Laufzettel an Einsatzleiter: Aufklärungsflug“).
## Nur Daten der Aufklärung (Feindziele, Luftlage) – keine Lager, keine eigenen Maschinen.

const PAGES := ["Leuchttisch", "Horchfunk", "Zielkartei"]
const MAX_PHOTOS := 6
const MAX_CARDS := 10
const STATE_NAMES := ["intakt", "beschädigt", "zerstört"]
const STOCK_NAMES := ["leer", "knapp", "gut", "voll"]


static func fill(out: Dictionary, view: NationView, now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	out.pages = PAGES.duplicate()
	var recs := records(view, now_s)
	var photos: Array = []
	for r in recs:
		if int(r.kind) == DamageEvent.TargetKind.STRUCTURE and photos.size() < MAX_PHOTOS:
			var p: Dictionary = r.duplicate()
			if holder:
				if not bool(r.pinned):
					p.pin = RoleCommand.make(RoleCommand.PIN_TARGET, {target_id = r.id})
				if bool(r.unsure) and not bool(r.pinned):
					p.discard = RoleCommand.make(RoleCommand.DISCARD_REPORT, {target_id = r.id})
			photos.append(p)
	out.sections.append({kind = &"photos", title = "Leuchttisch – Lupe: Bild markieren · Stecken = bestätigen" if holder \
		else "Leuchttisch – Luftbilder und Skizzen", page = 0, photos = photos, more = maxi(0, recs.filter(
			func(x): return int(x.kind) == DamageEvent.TargetKind.STRUCTURE).size() - photos.size())})
	out.sections.append({kind = &"lines", title = "Luftlage", page = 0,
		lines = Workplaces.category_lines(Workplaces.PLOTS, view, now_s) if not view.plots().is_empty() else ["Keine Feindverbände gemeldet."]})
	var heard: Array = []
	var ri := RadioIntercept.current
	if ri != null:
		var l := ri.log_of(view.nation_id)
		for i in range(l.size() - 1, -1, -1):
			var e: Dictionary = l[i]
			heard.append({t = float(e.t), text = String(e.text), kind = StringName(e.kind)})
	out.sections.append({kind = &"intercepts", title = "Horchfunk – abgehörte Sammelmeldungen des Gegners", page = 1, entries = heard})
	var cards: Array = []
	for r in recs:
		if cards.size() >= MAX_CARDS:
			break
		cards.append(r)
	out.sections.append({kind = &"targetcards", title = "Zielkartei (%d Ziele)" % recs.size(), page = 2, cards = cards})


## Bekannte Feindziele der Nation, zuletzt gesehen zuerst (Id als zweiter Schlüssel – deterministisch).
static func records(view: NationView, now_s: float) -> Array:
	var out: Array = []
	var it := view.intel()
	if it == null:
		return out
	var rp := ReconPins.current
	for r in view.enemy_known():
		var unsure := r.quality < ReconPins.UNSURE_Q
		out.append({id = r.entity_id, kind = r.kind, name = Knowledge.target_name(r), type = String(r.type),
			grid = TableView.grid_ref(r.position), age_min = int(r.age_s(now_s) / 60.0),
			state = STATE_NAMES[r.state] if r.state >= 0 and r.state < STATE_NAMES.size() else "unbekannt",
			state_age_min = int(r.state_age_s(now_s) / 60.0) if r.state_seen_s >= 0.0 else -1,
			stock = STOCK_NAMES[r.stock] if r.stock >= 0 and r.stock < STOCK_NAMES.size() else "unbekannt",
			source = IntelService.SOURCE_NAMES[r.source] if r.source >= 0 and r.source < IntelService.SOURCE_NAMES.size() else "?",
			photo = r.source == IntelService.Source.RECON_FLIGHT, quality = r.quality, unsure = unsure,
			pinned = rp == null or rp.is_pinned(view.nation_id, r.entity_id), seen_s = r.seen_s})
	out.sort_custom(func(a, b): return a.seen_s > b.seen_s if a.seen_s != b.seen_s else int(a.id) < int(b.id))
	return out


## M4.13: Detailkarte eines Ziels (Wichtigstes zuerst: gesteckt?, Zustand, Alter, Güte).
static func record_detail(p: Dictionary) -> Dictionary:
	var lines: Array = []
	lines.append(("" if bool(p.get("pinned", false)) else "!") + ("gesteckt – steht auf dem Lagetisch" if bool(p.get("pinned", false)) else "noch nicht gesteckt – der Stab sieht es nicht"))
	lines.append("Zustand: %s%s" % [p.state, (" (vor %d min gesehen)" % int(p.state_age_min)) if int(p.get("state_age_min", -1)) >= 0 else ""])
	lines.append("Füllstand: %s" % p.stock)
	lines.append("Quelle: %s · Güte %d %%%s" % [p.source, roundi(float(p.quality) * 100.0), " · unsicher" if bool(p.get("unsure", false)) else ""])
	lines.append("zuletzt gesehen vor %d min" % int(p.age_min))
	return {kind = &"lines", title = String(p.name), sub = "Planquadrat %s" % p.grid, lines = lines}


# --- Zeichnen ------------------------------------------------------------------------------------------------

static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	match StringName(sec.get("kind", &"")):
		&"photos":
			return _draw_photos(f, sec, x, y, w, y_max)
		&"intercepts":
			return _draw_intercepts(f, sec, x, y, w, y_max)
		&"targetcards":
			return _draw_cards(f, sec, x, y, w, y_max)
	return y


static func _draw_photos(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var photos: Array = sec.get("photos", [])
	if photos.is_empty():
		f.txt(f.font_type, Vector2(x, y + 20), "Keine Meldungen auf dem Leuchttisch – Aufklärungsflug anfordern (Laufzettel).",
			HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return y + 30.0
	# Leuchttisch: Milchglas, von unten beleuchtet
	var rows := ceili(photos.size() / 3.0)
	var pw := (w - 24.0) / 3.0
	var ph := minf(pw * 0.68, 118.0)
	var cell_h := ph + 50.0
	var table := Rect2(Vector2(x - 4, y + 4), Vector2(w + 8, rows * cell_h + 8))
	f.draw_rect(table, Color(0.93, 0.95, 0.94))
	f.draw_rect(table, Color(0.55, 0.58, 0.60), false, 2.0)
	var lupe := {}
	for i in photos.size():
		var p: Dictionary = photos[i]
		var cx := x + (i % 3) * (pw + 12.0)
		var cy := y + 10.0 + (i / 3) * cell_h
		if cy + cell_h > y_max:
			break
		var r := Rect2(Vector2(cx, cy), Vector2(pw, ph))
		_photo(f, r, p, false)
		var sid := "bild:%d" % int(p.id)
		f.spot(sid, r, {label = "%s (%s) – Lupe" % [p.name, p.grid], photo = true, detail = record_detail(p),
			hint = "%s – Bild unter der Lupe%s" % [p.name, " · rechts daneben: Stecken = bestätigen" if p.has("pin") else ""]})
		var sp := f.spot_by_id(sid)
		if sp != null and (sp.has_focus() or sp.is_hovered()):
			lupe = {p = p, r = r}
		var cap := "%s · %s · vor %d min" % [String(p.name), String(p.grid), int(p.age_min)]
		f.txt(f.font_type, Vector2(cx, cy + ph + 13), cap, HORIZONTAL_ALIGNMENT_LEFT, pw, 10, OperationsFile.INK)
		var bx := cx
		var by := cy + ph + 18
		if bool(p.pinned):
			f.draw_circle(Vector2(bx + 6, by + 8), 4.0, OperationsFile.RED)
			f.txt(f.font_type, Vector2(bx + 14, by + 12), "gesteckt", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.GREEN_OK)
		if p.has("pin"):
			var br := Rect2(Vector2(bx, by), Vector2(62, 18))
			_stamp_btn(f, br, "STECKEN", OperationsFile.GREEN_OK)
			f.spot("stecken:%d" % int(p.id), br, {cmd = p.pin, label = "Stecken: %s" % p.name, detail = record_detail(p),
				hint = "Stecken: %s erscheint auf dem Lagetisch – der Stab kann es dann angreifen" % p.name})
			bx += 68.0
		if p.has("discard"):
			var br := Rect2(Vector2(bx, by), Vector2(70, 18))
			_stamp_btn(f, br, "VERWERFEN", OperationsFile.RED)
			f.spot("verwerfen:%d" % int(p.id), br, {cmd = p.discard, label = "Verwerfen: %s (unsicher)" % p.name, detail = record_detail(p),
				hint = "Verwerfen: die unsichere Meldung %s wird gestrichen (sichere Meldungen bleiben)" % p.name})
			bx += 76.0
		if bool(p.unsure):
			f.txt(f.font_type, Vector2(bx, by + 12), "unsicher", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.RED)
	var end := y + 12.0 + rows * cell_h
	if int(sec.get("more", 0)) > 0:
		f.txt(f.font_type, Vector2(x, end + 6), "… weitere %d Meldungen in der Zielkartei" % int(sec.more), HORIZONTAL_ALIGNMENT_LEFT, w, 11, OperationsFile.INK_SOFT)
		end += 14.0
	if not lupe.is_empty():
		_lupe(f, lupe.r, lupe.p, Rect2(Vector2(x, y), Vector2(w, end - y)))
	return end


static func _stamp_btn(f: OperationsFile, r: Rect2, text: String, col: Color) -> void:
	f.draw_rect(r, Color(col, 0.08))
	f.draw_rect(r, col, false, 1.5)
	f.txt(f.font_type, r.position + Vector2(0, 13), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, col)


## Pseudozufall je Bild (deterministisch, nur Darstellung).
static func _h(seed: int, k: int) -> float:
	return float(hash(seed * 7919 + k * 104729) % 10000) / 10000.0


## Luftbild (grau, Körnung, Felder, Anlage von oben) bzw. Bleistiftskizze. zoom = Ausschnitt für die Lupe.
static func _photo(f: OperationsFile, r: Rect2, p: Dictionary, zoom: bool) -> void:
	var seed := int(p.id)
	var photo := bool(p.photo)
	f.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.18))
	if photo:
		f.draw_rect(r.grow(3.0), Color(0.97, 0.97, 0.95))                 # weißer Rand
		f.draw_rect(r, Color(0.46, 0.47, 0.44))
		for k in 7:                                                          # Felder
			var fx := r.position.x + _h(seed, k) * r.size.x * 0.8
			var fy := r.position.y + _h(seed, k + 20) * r.size.y * 0.8
			var g := 0.36 + 0.25 * _h(seed, k + 40)
			f.draw_rect(Rect2(Vector2(fx, fy), Vector2(r.size.x * (0.2 + 0.3 * _h(seed, k + 60)), r.size.y * (0.15 + 0.3 * _h(seed, k + 80)))).intersection(r),
				Color(g, g, g * 0.97))
		f.draw_line(Vector2(r.position.x, r.position.y + r.size.y * (0.3 + 0.4 * _h(seed, 99))),
			Vector2(r.end.x, r.position.y + r.size.y * (0.2 + 0.6 * _h(seed, 98))), Color(0.78, 0.78, 0.74), 2.0 if not zoom else 4.0)
		for k in (90 if not zoom else 160):                                  # Körnung
			var gp := r.position + Vector2(_h(seed, k + 200) * r.size.x, _h(seed, k + 500) * r.size.y)
			f.draw_rect(Rect2(gp, Vector2(1, 1)), Color(1, 1, 1, 0.25) if k % 2 == 0 else Color(0, 0, 0, 0.25))
	else:
		f.draw_rect(r, Color(0.99, 0.98, 0.94))
		f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
		f.txt(f.font_type, r.position + Vector2(4, 11), "Skizze nach %s" % String(p.source), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, 9, OperationsFile.INK_SOFT)
	# Anlage in der Mitte (Umriss nach Art)
	var c := r.get_center() + Vector2(0, 4)
	var s := minf(r.size.x, r.size.y) * (0.2 if not zoom else 0.32)
	var ink := Color(0.10, 0.10, 0.10) if photo else Color(0.25, 0.25, 0.30)
	var t := String(p.type)
	var shapes: Array = []
	if t.contains("store") or t.contains("depot") or t.contains("bunker") or t.contains("yard"):
		shapes = [Rect2(-1.0, -0.5, 0.9, 1.0), Rect2(0.1, -0.5, 0.9, 1.0)]
	elif t.contains("bridge"):
		shapes = [Rect2(-1.4, -0.15, 2.8, 0.3)]
	elif t.contains("flak") or t == "post":
		shapes = [Rect2(-0.25, -0.25, 0.5, 0.5)]
	elif t == "truck":
		shapes = [Rect2(-0.9, -0.12, 0.4, 0.24), Rect2(-0.3, -0.12, 0.4, 0.24), Rect2(0.3, -0.12, 0.4, 0.24)]
	else:
		shapes = [Rect2(-1.0, -0.6, 1.4, 0.9), Rect2(0.5, -0.6, 0.5, 1.3), Rect2(-1.0, 0.4, 0.8, 0.4)]
	for sh in shapes:
		var rr := Rect2(c + (sh as Rect2).position * s, (sh as Rect2).size * s)
		if photo:
			f.draw_rect(Rect2(rr.position + Vector2(s * 0.12, s * 0.12), rr.size), Color(0, 0, 0, 0.35))   # Schatten
			f.draw_rect(rr, Color(0.80, 0.80, 0.76))
			f.draw_rect(rr, ink, false, 1.0)
		else:
			f.draw_rect(rr, ink, false, 1.2)
			for k in int(rr.size.x / 4.0):
				f.draw_line(Vector2(rr.position.x + k * 4.0, rr.end.y), Vector2(minf(rr.position.x + k * 4.0 + rr.size.y, rr.end.x), rr.position.y), Color(ink, 0.35), 1.0)
	if String(p.state) == "beschädigt" or String(p.state) == "zerstört":
		for k in (3 if String(p.state) == "beschädigt" else 7):            # Krater/Trümmer
			f.draw_circle(c + Vector2((_h(seed, k + 700) - 0.5) * s * 2.4, (_h(seed, k + 800) - 0.5) * s * 1.6), s * 0.12,
				Color(0.05, 0.05, 0.05, 0.75))
	if photo and not zoom:
		f.txt(f.font_type, r.position + Vector2(4, r.size.y - 4), "LUFTBILD", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.8))


## Lupe: großes rundes Glas über dem Bild mit Ausschnitt und den Angaben (getippt).
static func _lupe(f: OperationsFile, r: Rect2, p: Dictionary, area: Rect2) -> void:
	var rad := 92.0
	var c := Vector2(clampf(r.get_center().x, area.position.x + rad, area.end.x - rad - 150.0), clampf(r.get_center().y, area.position.y + rad, area.end.y - rad))
	f.draw_circle(c + Vector2(4, 5), rad + 6, Color(0, 0, 0, 0.25))
	f.draw_circle(c, rad + 6, Color(0.20, 0.16, 0.10))                        # Fassung
	f.draw_circle(c, rad, Color(0.95, 0.95, 0.93))
	var inner := Rect2(c - Vector2(rad * 0.72, rad * 0.62), Vector2(rad * 1.44, rad * 1.24))
	_photo(f, inner, p, true)
	f.draw_arc(c, rad, 0.0, TAU, 64, Color(0.20, 0.16, 0.10), 3.0, true)
	f.draw_arc(c + Vector2(-rad * 0.3, -rad * 0.3), rad * 0.55, PI * 1.05, PI * 1.45, 16, Color(1, 1, 1, 0.55), 3.0, true)  # Glanz
	var hd := c + Vector2(rad * 0.68, rad * 0.68)
	f.draw_line(hd, hd + Vector2(42, 42), Color(0.20, 0.16, 0.10), 9.0)          # Griff
	# Angaben neben der Lupe
	var tx := c.x + rad + 14.0
	var lines := ["%s" % p.name, "Planquadrat %s" % p.grid, "Zustand: %s%s" % [p.state, " (vor %d min)" % int(p.state_age_min) if int(p.state_age_min) >= 0 else ""],
		"Füllstand: %s" % p.stock, "Quelle: %s" % p.source, "Güte: %d %%%s" % [roundi(float(p.quality) * 100.0), " – unsicher" if bool(p.unsure) else ""],
		"gesteckt" if bool(p.pinned) else "noch nicht gesteckt"]
	var card := Rect2(Vector2(tx - 6, c.y - rad * 0.8), Vector2(160, lines.size() * 15.0 + 10.0))
	f.draw_rect(card, Color(0.99, 0.98, 0.94))
	f.draw_rect(card, OperationsFile.INK_SOFT, false, 1.0)
	for i in lines.size():
		f.txt(f.font_head if i == 0 else f.font_type, Vector2(tx, card.position.y + 17 + i * 15), String(lines[i]),
			HORIZONTAL_ALIGNMENT_LEFT, 150, 13 if i == 0 else 11, OperationsFile.RED if (i == 5 and bool(p.unsure)) else OperationsFile.INK)


## Funkspruch-Streifen (Fernschreiber) mit Uhrzeit.
static func _draw_intercepts(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	# Empfänger mit Skala (Zeichnung)
	var rx := Rect2(Vector2(x, y + 6), Vector2(w, 54))
	f.draw_rect(rx, Color(0.22, 0.20, 0.17))
	var dial := Rect2(rx.position + Vector2(10, 8), Vector2(w * 0.55, 22))
	f.draw_rect(dial, Color(0.90, 0.80, 0.55))
	for k in 21:
		var dx := dial.position.x + 6 + k * (dial.size.x - 12) / 20.0
		f.draw_line(Vector2(dx, dial.end.y - (8 if k % 5 == 0 else 4)), Vector2(dx, dial.end.y), OperationsFile.INK, 1.0)
	var needle := dial.position.x + 6 + (dial.size.x - 12) * 0.62
	f.draw_line(Vector2(needle, dial.position.y + 2), Vector2(needle, dial.end.y), OperationsFile.RED, 2.0)
	f.txt(f.font_type, dial.position + Vector2(4, 11), "Kurzwelle · Feindfrequenz", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.INK)
	for k in 2:
		var kc := Vector2(rx.end.x - 40 - k * 50, rx.position.y + 27)
		f.draw_circle(kc, 16.0, Color(0.12, 0.10, 0.08))
		f.draw_line(kc, kc + Vector2(cos(0.8 + k), sin(0.8 + k)) * 13.0, Color(0.85, 0.80, 0.70), 2.0)
	f.txt(f.font_type, Vector2(dial.position.x, rx.end.y - 6), "Horchfunk", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.80, 0.70))
	var yy := rx.end.y + 12.0
	var entries: Array = sec.get("entries", [])
	if entries.is_empty():
		f.txt(f.font_type, Vector2(x, yy + 14), "Noch nichts abgehört – der Funkhorchdienst meldet alle anderthalb Minuten, was er auffängt.",
			HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 24.0
	for e in entries:
		var parts := TurnaroundDisplay.wrap_lines(String(e.text), 12, w - 90.0)
		var hgt := 10.0 + parts.size() * 15.0
		if yy + hgt > y_max:
			break
		var strip := Rect2(Vector2(x, yy), Vector2(w, hgt))
		f.draw_rect(strip, Color(0.98, 0.95, 0.80))                           # Fernschreibstreifen
		f.draw_rect(strip, Color(0.75, 0.66, 0.40), false, 1.0)
		var tt := float(e.t)
		f.txt(f.font_type, Vector2(x + 6, yy + 16), "%d:%02d" % [int(tt / 3600.0), int(fmod(tt / 60.0, 60.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			OperationsFile.RED if StringName(e.kind) == &"kolonne" else OperationsFile.BLUE_PENCIL)
		for k in parts.size():
			f.txt(f.font_type, Vector2(x + 60, yy + 16 + k * 15), parts[k].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w - 66, 12, OperationsFile.INK)
		yy += hgt + 6.0
	return yy


## Zielkartei: Karteikarten in zwei Spalten.
static func _draw_cards(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var cards: Array = sec.get("cards", [])
	if cards.is_empty():
		f.txt(f.font_type, Vector2(x, y + 20), "Kartei leer – noch keine Feindziele bekannt.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return y + 30.0
	var cw := (w - 12.0) * 0.5
	var ch := 74.0
	var yy := y + 6.0
	for i in cards.size():
		var c: Dictionary = cards[i]
		var r := Rect2(Vector2(x + (i % 2) * (cw + 12.0), y + 6.0 + (i / 2) * (ch + 8.0)), Vector2(cw, ch))
		if r.end.y > y_max:
			break
		f.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.10))
		f.draw_rect(r, Color(0.99, 0.98, 0.94))
		f.draw_line(Vector2(r.position.x, r.position.y + 20), Vector2(r.end.x, r.position.y + 20), Color(OperationsFile.RED, 0.6), 1.0)
		f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
		f.txt(f.font_head, r.position + Vector2(8, 16), String(c.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 14, OperationsFile.INK)
		f.txt(f.font_type, r.position + Vector2(8, 16), String(c.grid), HORIZONTAL_ALIGNMENT_RIGHT, cw - 16, 11, OperationsFile.INK_SOFT)
		f.txt(f.font_type, r.position + Vector2(8, 36), "gesehen vor %d min · Zustand %s" % [int(c.age_min), c.state], HORIZONTAL_ALIGNMENT_LEFT, cw - 16, 11, OperationsFile.INK)
		f.txt(f.font_type, r.position + Vector2(8, 52), "Quelle %s · Güte %d %%" % [c.source, roundi(float(c.quality) * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, cw - 16, 11,
			OperationsFile.RED if bool(c.unsure) else OperationsFile.INK)
		f.txt(f.font_type, r.position + Vector2(8, 68), "gesteckt" if bool(c.pinned) else "nicht gesteckt", HORIZONTAL_ALIGNMENT_LEFT, cw - 16, 11,
			OperationsFile.GREEN_OK if bool(c.pinned) else OperationsFile.INK_SOFT)
		if bool(c.pinned):
			f.draw_circle(r.position + Vector2(cw - 10, 6), 4.0, OperationsFile.RED)
		f.spot("karte:%d" % int(c.id), r, {label = "Zielkarte %s" % c.name, detail = record_detail(c),
			hint = "Zielkarte %s – %s, gesehen vor %d min" % [c.name, "gesteckt" if bool(c.pinned) else "nicht gesteckt", int(c.age_min)]})
		yy = r.end.y + 8.0
	return yy
