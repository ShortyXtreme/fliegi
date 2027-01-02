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
## M4.8 (Teil B): Mehrere Blätter je Akte (pages, Reiter oben; Bild↑/↓, LB/RB, Klick) und bedienbare Stellen auf den
## Formblättern (AkteSpot: Befehl, in die Hand nehmen/ablegen, Regler) – nur für den Rolleninhaber (opts.holder).
## Je Ort eigene Blätter: AkteSupply (Schreibstube), AkteRecon (Auswertung), AkteField (Flugleitung), AkteWorkshop (Zeichenbrett), AkteBoard (Einsatztafel); Abschnitte tragen `page` (Index in pages).

const PAGE_W := 600.0
const MANILA := Color(0.80, 0.69, 0.48)
const MANILA_DARK := Color(0.60, 0.49, 0.31)
## M4.13 Büro 3D (Richtung A): Papier, Blauschwarz-Tinte, Stempelrot, Kopierstift-Violett als Markierung.
const PAPER := Color(0.925, 0.898, 0.824)
const INK := Color(0.114, 0.137, 0.188)
const INK_SOFT := Color(0.114, 0.137, 0.188, 0.66)
const RED := Color(0.64, 0.15, 0.11)
const BLUE_PENCIL := Color(0.29, 0.235, 0.56)
const GREEN_OK := Color(0.184, 0.365, 0.227)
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
## M4.8: aufgeschlagenes Blatt, bedienbare Stellen des letzten Bildes [{id, rect, item}], Knöpfe je Id, was in der Hand ist.
var page := 0
var spots: Array = []
var _spot_nodes := {}
var carry := {}
## M4.13: Pult-Rahmen (WorkplacePanel) zeigt Titel, Reiter und Kennzahlen selbst – die Akte lässt dann Titelreiter,
## Blattreiter und die große Überschrift weg und beginnt gleich mit dem Blatt (mehr Platz, keine Doppelung).
var frame := false
## M4.13 Büro 3D: Blatt liegt direkt auf dem Papier der 3D-Mappe – ohne gezeichnete Manilamappe, Lochrand, Heftklammer
## und Dienstsache-Stempel (die Mappe ist echt, das Papier kommt aus dem Shader).
var flat := false
## Kleinste Schriftgröße der Schreibmaschine (Lesbarkeit, docs/recherche_buero_ui.md Regel 15); kleinere Angaben
## werden angehoben, Nummern in Fähnchen (≤ 8) bleiben.
const MIN_FONT := 12
## M4.13 v2: Lageplan der Flugleitung (Kartenfläche mit Beschnitt über dem Blatt, unter den Stellen).
var map_rect := Rect2()
var map_sec := {}
var _map_view: AkteMapView = null
signal spot_map(spot: AkteSpot, kind: String, value: Variant)
signal spot_activated(spot: AkteSpot)
signal spot_dropped(spot: AkteSpot, key: String)
signal spot_adjusted(spot: AkteSpot, value: float)
signal spots_changed


func _init() -> void:
	name = "Betriebsakte"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_head = PeriodTheme.head_font()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Courier New", "Courier Prime", "Liberation Mono", "DejaVu Sans Mono", "Monospace"])
	sf.font_weight = 500
	font_type = sf


# --- Daten -------------------------------------------------------------------------------------------------------

## Inhalt der Akte: {title, form, stand, pages: [Titel], sections: [{kind, title, page, …}]}. Nur Daten des Ortes.
## opts: {holder: bool (Rolleninhaber – nur dann bedienbare Stellen), history: StockHistory, …} je Ort.
static func data(p_place: StringName, view: NationView, now_s: float, opts := {}) -> Dictionary:
	var out := {title = Workplaces.title(p_place), form = String(FORMS.get(p_place, "–")),
		stand = "Partiezeit %d:%02d" % [int(now_s / 3600.0), int(fmod(now_s / 60.0, 60.0))], sections = [], pages = []}
	if view == null:
		return out
	match p_place:
		Workplaces.WORKSHOP:
			out.sections.append(_tally(view))
			out.sections.append(_aircraft_cards(view))
			out.sections.append(_stock_columns(view, [&"fuel_store", &"ammo_bunker"], "Platz-Lager (Abgabe an die Maschinen)"))
			AkteWorkshop.fill(out, view, now_s, opts)        # M4.8: Blatt „Zeichenbrett“
		Workplaces.SUPPLY:
			AkteSupply.fill(out, view, now_s, opts)
		Workplaces.RECON:
			AkteRecon.fill(out, view, now_s, opts)
		Workplaces.FIELD:
			AkteField.fill(out, view, now_s, opts)
		Workplaces.PILOTS:
			AkteBoard.fill(out, view, now_s, opts)
		_:
			out.sections.append({kind = &"lines", title = "Lagemeldung", lines = Workplaces.lines(p_place, view, now_s)})
	AkteMail.append(out, opts)              # M4.13 v2: Blatt „Laufzettel“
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
		var rep := repair_estimate(a)
		var state_t := "Reparatur nötig" if hl < 0.85 else ("leichte Schäden" if hl < 0.999 else "klar")
		if bool(rep.unrepairable):
			state_t = "nicht reparierbar"
		elif float(rep.seconds) > 0.0:
			state_t += " · ~%d min" % ceili(float(rep.seconds) / 60.0)
		cards.append({name = String(st.name), id = (a as Aircraft).entity_id, where = where, repair_s = float(rep.seconds),
			unrepairable = bool(rep.unrepairable), state = state_t,
			fuel = float(st.fuel_frac), ammo = ammo / cap if cap > 0.0 else 0.0, health = hl, zones = st.zones,
			loadout = String(st.get("loadout", "")), wait = String(st.get("state", ""))})
	return {kind = &"aircraft", title = "Wartungskarten je Maschine", cards = cards}


## M4.8 (Teil B Punkt 4): Reparaturzeit einer Maschine – fehlende Festigkeit je Zone / Reparaturleistung der
## Bodenregeln (RepairJob: rules.repair_hps, ein Mechaniker), Zonen ohne Reparatur (Bruch, Brand) melden „nicht reparierbar“.
static func repair_estimate(a: Node) -> Dictionary:
	var out := {seconds = 0.0, unrepairable = false}
	var dm = a.get("damage") if a != null else null
	if not dm is DamageModel:
		return out
	var rules: GroundRules = JobBoard.current.rules if JobBoard.current != null and JobBoard.current.rules != null else null
	var hps := rules.repair_hps if rules != null else 6.0
	var m := dm as DamageModel
	for z in m.hp.size():
		var miss := maxf(m.hp_max[z] - m.hp[z], 0.0)
		if miss <= 0.001:
			continue
		if not m.can_repair(z):
			out.unrepairable = true
			continue
		out.seconds += miss / maxf(hps, 0.01)
	return out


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
	page = clampi(page, 0, maxi((sheet.get("pages", []) as Array).size() - 1, 0))
	queue_redraw()


## Blatt umschlagen (d = ±1, rundum). Rückgabe: true, wenn es mehrere Blätter gibt.
func turn_page(d: int) -> bool:
	var n := (sheet.get("pages", []) as Array).size()
	if n <= 1:
		return false
	page = posmod(page + d, n)
	carry = {}
	queue_redraw()
	return true


## Bedienbare Stelle anmelden (beim Zeichnen). Ziele für das, was in der Hand ist, bekommen einen gestrichelten Rahmen.
func spot(id: String, r: Rect2, item: Dictionary) -> void:
	spots.append({id = id, rect = r, item = item})
	if not carry.is_empty():
		if (item.get("on_drop", {}) as Dictionary).has(String(carry.key)):
			var g := r.grow(2.0)
			for e in [[g.position, Vector2(g.end.x, g.position.y)], [Vector2(g.end.x, g.position.y), g.end],
					[g.end, Vector2(g.position.x, g.end.y)], [Vector2(g.position.x, g.end.y), g.position]]:
				draw_dashed_line(e[0], e[1], Color(0.78, 0.55, 0.15), 2.0, 4.0)     # Ziel: Bernstein (Papier und Blaupause)
		if String(item.get("carry", "")) == String(carry.key):
			draw_rect(r.grow(1.0), Color(BLUE_PENCIL, 0.18))
			draw_string(font_type, Vector2(r.position.x, r.position.y - 3), "in der Hand", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BLUE_PENCIL)


## Knöpfe der Stellen von oben nach unten (Fokuskette).
func spot_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for c in get_children():
		if c is AkteSpot and not c.is_queued_for_deletion() and (c as AkteSpot).visible \
				and (c as AkteSpot).focus_mode != Control.FOCUS_NONE:
			out.append(c)
	return out


func spot_by_id(id: String) -> AkteSpot:
	var n: AkteSpot = _spot_nodes.get(id, null)
	return n if n != null and is_instance_valid(n) and not n.is_queued_for_deletion() else null


## Knöpfe an die gezeichneten Stellen legen (gleiche Id = gleicher Knopf, der Fokus bleibt).
func _sync_spots() -> void:
	var seen := {}
	var i := 0
	for s in spots:
		var id := String(s.id)
		if seen.has(id):
			continue
		seen[id] = true
		var n := spot_by_id(id)
		if n == null:
			n = AkteSpot.new()
			n.name = "Stelle_%d" % _spot_nodes.size()
			n.activated.connect(func(x): spot_activated.emit(x))
			n.dropped.connect(func(x, k): spot_dropped.emit(x, k))
			n.adjusted.connect(func(x, v): spot_adjusted.emit(x, v))
			n.map_event.connect(func(x, k, v): spot_map.emit(x, k, v))
			add_child(n)
			_spot_nodes[id] = n
		n.set_item(id, s.item)
		# Reiter der Blätter nur mit der Maus (Tastatur/Controller blättern mit Bild↑/↓ bzw. LB/RB)
		n.focus_mode = Control.FOCUS_NONE if (s.item as Dictionary).has("page") or bool((s.item as Dictionary).get("mouse_only", false)) \
			else Control.FOCUS_ALL
		n.position = (s.rect as Rect2).position
		n.size = (s.rect as Rect2).size
		move_child(n, i + (1 if _map_view != null else 0))
		i += 1
	for id in _spot_nodes.keys():
		if not seen.has(id):
			var n: Node = _spot_nodes[id]
			_spot_nodes.erase(id)
			if is_instance_valid(n):
				if n is Control and (n as Control).has_focus():
					(n as Control).release_focus()
				n.queue_free()
	spots_changed.emit()


func _draw() -> void:
	spots.clear()
	map_sec = {}
	var r := Rect2(Vector2.ZERO, size)
	if flat:
		_draw_flat()
		return
	# Mappe (Manila) mit Karteireiter und Schatten
	draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35))
	var tab_text := "BETRIEBSAKTE · %s" % String(sheet.get("title", "")).to_upper()
	var tab := Rect2(Vector2(22, -26), Vector2(clampf(font_head.get_string_size(tab_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 28.0, 250.0, 340.0), 30))
	if not frame:
		draw_rect(tab, MANILA_DARK)
		draw_string(font_head, tab.position + Vector2(12, 21), tab_text, HORIZONTAL_ALIGNMENT_LEFT, tab.size.x - 20, 15, INK)
	# M4.8: weitere Blätter als Reiter rechts neben dem Titelreiter
	var pages: Array = sheet.get("pages", [])
	if pages.size() > 1 and not frame:
		var px := tab.end.x + 10.0
		for i in pages.size():
			var tw := font_type.get_string_size(String(pages[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 22.0
			var pr := Rect2(Vector2(px, -22), Vector2(tw, 26))
			draw_rect(pr, PAPER if i == page else MANILA_DARK.lightened(0.15))
			draw_rect(pr, MANILA_DARK, false, 1.0)
			draw_string(font_type, pr.position + Vector2(11, 17), String(pages[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
			spot("page:%d" % i, pr, {page = i, label = "Blatt %s" % pages[i]})
			px += tw + 4.0
	draw_rect(r, MANILA)
	draw_rect(r, MANILA_DARK, false, 2.0)
	# Blatt (Formular) mit Lochrand
	var pg := Rect2(Vector2(16, 14), size - Vector2(32, 26))
	draw_rect(Rect2(pg.position + Vector2(3, 3), pg.size), Color(0, 0, 0, 0.12))
	draw_rect(pg, PAPER)
	for i in 2:
		draw_circle(Vector2(pg.position.x + 14, pg.position.y + pg.size.y * (0.3 + 0.4 * i)), 5.0, MANILA)
	# Heftklammer oben links
	var clip := Rect2(Vector2(pg.position.x + 30, pg.position.y - 10), Vector2(16, 44))
	draw_rect(clip, Color(0.55, 0.56, 0.58), false, 2.5)
	draw_rect(clip.grow(-4), Color(0.70, 0.71, 0.73), false, 1.5)
	var x0 := pg.position.x + 34.0
	var w := pg.size.x - 52.0
	var y := pg.position.y + 30.0
	# Kopf des Formblatts
	if frame:
		var pn: String = String(pages[page]) if page < pages.size() else String(sheet.get("title", ""))
		txt(font_head, Vector2(x0 + 26, y + 2), "%s" % pn.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w * 0.55, 20, INK)
		txt(font_type, Vector2(x0, y), "Formblatt %s · %s" % [String(sheet.get("form", "")), String(sheet.get("stand", ""))], HORIZONTAL_ALIGNMENT_RIGHT, w, 12, INK_SOFT)
		y += 10.0
		draw_line(Vector2(x0, y), Vector2(x0 + w, y), INK, 1.5)
		draw_line(Vector2(x0, y + 3), Vector2(x0 + w, y + 3), INK, 0.8)
		y += 20.0
	else:
		draw_string(font_type, Vector2(x0 + 26, y), "Formblatt %s" % String(sheet.get("form", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_SOFT)
		draw_string(font_type, Vector2(x0, y), "Stand: %s" % String(sheet.get("stand", "")), HORIZONTAL_ALIGNMENT_RIGHT, w, 13, INK_SOFT)
		y += 26.0
		draw_string(font_head, Vector2(x0, y), String(sheet.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w, 24, INK)
		y += 8.0
		draw_line(Vector2(x0, y), Vector2(x0 + w, y), INK, 1.5)
		draw_line(Vector2(x0, y + 3), Vector2(x0 + w, y + 3), INK, 0.8)
		y += 18.0
	for sec in sheet.get("sections", []):
		if int(sec.get("page", 0)) != page:
			continue
		if y > pg.end.y - 30.0:
			break
		y = _section(sec, x0, y, w, pg.end.y - 14.0)
		y += 20.0                           # M4.13 v2: mehr Luft zwischen den Abschnitten (8-px-Raster)
	# Stempel „DIENSTSACHE“ unten rechts (Zeitstil); M4.8: ist das Blatt voll, sitzt er oben rechts neben dem Titel
	var sp := Vector2(pg.end.x - 150, pg.end.y - 34) if y < pg.end.y - 70.0 else Vector2(pg.end.x - 160, pg.position.y + 64)
	if not frame or y < pg.end.y - 70.0:                # M4.13: nie über den Inhalt stempeln
		draw_set_transform(sp, deg_to_rad(-8.0))
		draw_rect(Rect2(Vector2(-6, -20), Vector2(132, 28)), Color(RED, 0.55), false, 2.0)
		draw_string(font_head, Vector2(0, 0), "DIENSTSACHE", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(RED, 0.55))
		draw_set_transform(Vector2.ZERO)
	# M4.8: was in der Hand ist (Fußzeile)
	if not carry.is_empty():
		draw_string(font_type, Vector2(x0, pg.end.y - 8), "In der Hand: %s – gelb markiertes Ziel wählen, Esc/B legt zurück" % String(carry.get("label", "")),
			HORIZONTAL_ALIGNMENT_LEFT, w - 150.0, 11, BLUE_PENCIL)
	_sync_map_view()
	_sync_spots.call_deferred()


## M4.13 Büro 3D: Blatt ohne gezeichnete Mappe. Kopf: Blattname groß (Oswald, Satzanfang groß), klein darunter
## Formblatt und Stand; dann die Abschnitte wie gehabt.
func _draw_flat() -> void:
	var pages: Array = sheet.get("pages", [])
	var x0 := 14.0
	var w := size.x - 28.0
	var y := 44.0
	var pn: String = String(pages[page]) if page < pages.size() else String(sheet.get("title", ""))
	txt(font_head, Vector2(x0, y), pn, HORIZONTAL_ALIGNMENT_LEFT, w * 0.7, 34, INK)
	txt(font_type, Vector2(x0, y - 2), "Formblatt %s, %s" % [String(sheet.get("form", "")), String(sheet.get("stand", ""))],
		HORIZONTAL_ALIGNMENT_RIGHT, w, 11, INK_SOFT)
	y += 12.0
	draw_line(Vector2(x0, y), Vector2(x0 + w, y), INK, 1.5)
	y += 26.0
	for sec in sheet.get("sections", []):
		if int(sec.get("page", 0)) != page:
			continue
		if y > size.y - 30.0:
			break
		y = _section(sec, x0, y, w, size.y - 10.0)
		y += 20.0
	if not carry.is_empty():
		draw_string(font_type, Vector2(x0, size.y - 6), "In der Hand: %s – markiertes Ziel wählen, Esc / B legt zurück" % String(carry.get("label", "")),
			HORIZONTAL_ALIGNMENT_LEFT, w, 12, BLUE_PENCIL)
	_sync_map_view()
	_sync_spots.call_deferred()


## M4.13 v2: Kartenfläche des Lageplans nachführen (anlegen, Lage/Größe, Daten) bzw. verbergen, wenn das Blatt keine hat.
func _sync_map_view() -> void:
	if map_sec.is_empty():
		if _map_view != null:
			_map_view.visible = false
		return
	if _map_view == null:
		_map_view = AkteMapView.new()
		_map_view.font_type = font_type
		_map_view.font_head = font_head
		add_child(_map_view)
	_map_view.visible = true
	_map_view.position = map_rect.position
	_map_view.size = map_rect.size
	_map_view.sec = map_sec
	_map_view.carry = carry
	_map_view.queue_redraw()
	move_child(_map_view, 0)


## M4.13: Schrift auf dem Blatt – hebt kleine Größen auf MIN_FONT an (Fähnchen-Nummern ≤ 8 bleiben) und kürzt auf die
## angegebene Breite („…“), damit größere Schrift nirgends aus Karten und Feldern läuft.
func txt(font: Font, pos: Vector2, text: String, align: int, width: float, fsize: int, col: Color, fit_w := -1.0) -> void:
	var fs := fsize if fsize <= 8 else maxi(fsize + (2 if flat else 1), MIN_FONT + (2 if flat else 0))
	var t := text
	if (width > 0.0 or fit_w > 0.0) and font != null:
		t = BueroDraw.fit(font, text, fs, fit_w if fit_w > 0.0 else width)
	draw_string(font, pos, t, align, width, fs, col)


func _section(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	# M4.13 v2: klare Rangfolge – Blatt (Oswald 20) → Abschnitt (Oswald 14, feine Linie) → Inhalt (Schreibmaschine)
	if flat:
		txt(font_head, Vector2(x, y + 4), String(sec.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, w, 18, INK)
		draw_line(Vector2(x, y + 10), Vector2(x + w, y + 10), Color(INK, 0.18), 1.0)
		y += 22.0
	else:
		txt(font_head, Vector2(x, y), String(sec.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w, 13, INK)
		draw_line(Vector2(x, y + 5), Vector2(x + w, y + 5), Color(INK, 0.25), 1.0)
		y += 14.0
	match StringName(sec.get("kind", &"")):
		&"tally":
			return _draw_tally(sec, x, y, w)
		&"aircraft":
			return _draw_cards(sec, x, y, w, y_max)
		&"stocks":
			return _draw_stocks(sec, x, y, w, y_max)
		&"history", &"convoys", &"priority", &"alerts", &"timetable", &"newconvoy", &"factories":
			return AkteSupply.draw(self, sec, x, y, w, y_max)
		&"photos", &"intercepts", &"targetcards":
			return AkteRecon.draw(self, sec, x, y, w, y_max)
		&"plan", &"buildlist", &"flak", &"posts":
			return AkteField.draw(self, sec, x, y, w, y_max)
		&"mail":
			return AkteMail.draw(self, sec, x, y, w, y_max)
		&"drafting":
			return AkteWorkshop.draw(self, sec, x, y, w, y_max)
		&"wishes":
			return AkteWorkshop.draw_wishes(self, sec, x, y, w, y_max)
		&"chalkboard", &"requests", &"report":
			return AkteBoard.draw(self, sec, x, y, w, y_max)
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
		txt(font_type, Vector2(lx + 14, y + 48), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		lx += font_type.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 32.0
	return y + 58.0


## Karteikarten (2 Spalten): Draufsicht mit Schäden, Balken Sprit/Munition, Lage und Ausrüstung.
func _draw_cards(sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var cards: Array = sec.get("cards", [])
	if cards.is_empty():
		txt(font_type, Vector2(x, y + 18), "Keine Maschine am Platz gemeldet.", HORIZONTAL_ALIGNMENT_LEFT, w, 13, INK_SOFT)
		return y + 26.0
	var cw := (w - 12.0) * 0.5
	var shown := 0
	for i in cards.size():
		var row := i / 2
		var cy := y + 6.0 + row * (CARD_H + 10.0)
		if cy + CARD_H > y_max - 120.0 or shown >= MAX_CARDS:
			break
		var cr := Rect2(Vector2(x + (i % 2) * (cw + 12.0), cy), Vector2(cw, CARD_H))
		_card(cards[i], cr)
		var c: Dictionary = cards[i]
		spot("maschine:%d" % int(c.id), cr, {label = "%s: %s" % [c.name, c.state], hint = "Wartungskarte %s – %s, %s" % [c.name, c.where, c.state],
			detail = {kind = &"lines", title = "Wartungskarte %s" % c.name, sub = "%s · %s" % [c.where, c.loadout if String(c.loadout) != "" else "Jäger"],
				lines = machine_lines(c)}})
		shown += 1
	var rows := ceili(shown / 2.0)
	var yy := y + 6.0 + rows * (CARD_H + 10.0)
	if shown < cards.size():
		txt(font_type, Vector2(x, yy + 12), "… weitere %d Karten im Kasten" % (cards.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, w, 12, INK_SOFT)
		yy += 18.0
	return yy


## M4.13: Zeilen der Detailkarte einer Maschine (Wichtigstes zuerst: Zustand und Reparaturzeit).
static func machine_lines(c: Dictionary) -> Array:
	var out: Array = []
	out.append(("!" if float(c.health) < 0.85 or bool(c.unrepairable) else "") + "Zustand: %s" % String(c.state))
	out.append("Zelle %d %% · Sprit %d %% · Munition %d %%" % [roundi(float(c.health) * 100.0), roundi(float(c.fuel) * 100.0), roundi(float(c.ammo) * 100.0)])
	var names := {DamageModel.Zone.ENGINE: "Motor", DamageModel.Zone.COCKPIT: "Kanzel", DamageModel.Zone.FUEL_L: "Tank links",
		DamageModel.Zone.FUEL_R: "Tank rechts", DamageModel.Zone.WING_L: "Fläche links", DamageModel.Zone.WING_R: "Fläche rechts", DamageModel.Zone.TAIL: "Leitwerk"}
	var z = c.get("zones", null)
	if z is PackedFloat32Array:
		for k in names:
			if int(k) < (z as PackedFloat32Array).size() and (z as PackedFloat32Array)[int(k)] < 0.98:
				out.append("!%s: %d %%" % [names[k], roundi((z as PackedFloat32Array)[int(k)] * 100.0)])
	if String(c.wait) != "":
		out.append("Stand: %s" % String(c.wait))
	return out


func _card(c: Dictionary, r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.10))
	draw_rect(r, Color(0.99, 0.98, 0.94))
	draw_line(Vector2(r.position.x, r.position.y + 24), Vector2(r.end.x, r.position.y + 24), Color(RED, 0.6), 1.0)
	for k in 4:
		var ly := r.position.y + 44 + k * 18
		draw_line(Vector2(r.position.x + 4, ly), Vector2(r.end.x - 4, ly), Color(BLUE_PENCIL, 0.15), 1.0)
	draw_rect(r, INK_SOFT, false, 1.0)
	txt(font_head, r.position + Vector2(8, 19), String(c.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 110, 16, INK)
	var stc := RED if float(c.health) < 0.85 else (INK if float(c.health) < 0.999 else GREEN_OK)
	txt(font_type, r.position + Vector2(8, 19), String(c.where), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16, 11, INK_SOFT)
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
	var st_w := minf(font_type.get_string_size(String(c.state), HORIZONTAL_ALIGNMENT_LEFT, -1, MIN_FONT).x, bw * 0.62)
	txt(font_type, Vector2(bx, r.end.y - 6), lo, HORIZONTAL_ALIGNMENT_LEFT, bw - st_w - 8.0, 11, INK_SOFT)
	txt(font_type, Vector2(bx, r.end.y - 6), String(c.state), HORIZONTAL_ALIGNMENT_RIGHT, bw, 11, stc, st_w)


## Balken mit Beschriftung und Prozentzahl (getippt), Füllung schraffiert (Bleistift).
func _meter(p: Vector2, w: float, label: String, f: float) -> void:
	var lw := 44.0
	txt(font_type, p + Vector2(0, 11), label, HORIZONTAL_ALIGNMENT_LEFT, lw, 12, INK)
	var bar := Rect2(p + Vector2(lw, 1), Vector2(w - lw - 40.0, 12))
	var col := RED if f < 0.25 else (INK if f < 0.6 else GREEN_OK)
	_hatch(Rect2(bar.position, Vector2(bar.size.x * clampf(f, 0.0, 1.0), bar.size.y)), col, 4.0)
	draw_rect(bar, INK, false, 1.0)
	txt(font_type, Vector2(bar.end.x + 4, p.y + 11), "%d %%" % roundi(f * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 40, 12, col)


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
		txt(font_type, Vector2(x, y + 18), "Kein Lager gemeldet.", HORIZONTAL_ALIGNMENT_LEFT, w, 13, INK_SOFT)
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
		var reach := float(c.get("reach", INF))
		if reach < 30.0:                  # M4.13: Warnung am Balken – Reichweite beim gemessenen Verbrauch
			col = RED if reach < 15.0 else Color(0.70, 0.45, 0.05)
			draw_rect(frame.grow(2.0), col, false, 2.0)
			txt(font_type, Vector2(cx - step * 0.5, base - h * f - 18), "leer" if float(c.value) <= 0.0 else "≈%d min" % maxi(1, roundi(reach)), HORIZONTAL_ALIGNMENT_CENTER, step, 10, col)
		txt(font_type, Vector2(cx - step * 0.5, base - h * f - 4), "%d %%" % roundi(f * 100.0), HORIZONTAL_ALIGNMENT_CENTER, step, 11, col)
		var words := String(c.label).split(" ", false, 1)
		var fs := 11 if step >= 95.0 else 10
		for k in words.size():
			txt(font_type, Vector2(cx - step * 0.5, base + 14 + k * 13), words[k], HORIZONTAL_ALIGNMENT_CENTER, step - 2, fs, INK)
		txt(font_type, Vector2(cx - step * 0.5, base + 42), "%s %s" % [_num(float(c.value)), String(c.unit)],
			HORIZONTAL_ALIGNMENT_CENTER, step - 2, 10, INK_SOFT)
		if c.has("slider"):            # M4.8: Mindestmarke als Regler (Schreibstube)
			spot("min:%s" % String(c.get("key", str(i))), Rect2(frame.position - Vector2(6, 0), frame.size + Vector2(12, 0)),
				{slider = c.slider, label = "Mindestbestand %s %s: %s %s" % [String(c.get("group", "")), String(c.label),
					_num(float(c.slider.value)), String(c.unit)]})
	# M4.8: Lagernamen als Klammer unter den Säulen (mehrere Lager in einem Abschnitt)
	var gy := base + 54.0
	var g0 := 0
	var any_group := false
	for i in n + 1:
		var gname := String((cols[i] as Dictionary).get("group", "")) if i < n else "§"
		var prev := String((cols[g0] as Dictionary).get("group", ""))
		if i == n or gname != prev:
			if prev != "":
				any_group = true
				var xa := x + step * g0 + 4.0
				var xb := x + step * i - 4.0
				draw_line(Vector2(xa, gy - 6), Vector2(xa, gy - 2), INK_SOFT, 1.0)
				draw_line(Vector2(xb, gy - 6), Vector2(xb, gy - 2), INK_SOFT, 1.0)
				draw_line(Vector2(xa, gy - 2), Vector2(xb, gy - 2), INK_SOFT, 1.0)
				txt(font_type, Vector2(xa, gy + 10), prev, HORIZONTAL_ALIGNMENT_CENTER, xb - xa, 11, INK)
			g0 = i
	return base + (68.0 if any_group else 50.0)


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
				txt(font_type, Vector2(x, y), "–", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
			txt(font_type, Vector2(x + 16, y), parts[k], HORIZONTAL_ALIGNMENT_LEFT, w - 16, 13, INK)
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
