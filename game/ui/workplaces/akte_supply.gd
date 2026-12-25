class_name AkteSupply
extends RefCounted
## M4.8 (Teil B Punkt 1 und 10a): Betriebsakte der Schreibstube Nachschub, „Formblatt N 1“, zwei Blätter.
##  * Blatt „Lager“: Depot und Platz-Lager als Säulen mit Mindestmarke (Regler: ←/→, Mausrad oder Klick in die Säule
##    → SET_MIN_STOCK), Verlaufskurve der wichtigsten Waren auf Millimeterpapier (StockHistory, 30 min).
##  * Blatt „Fahrtenbrett“: je Platz-Lager eine Strecke vom Depot, Steckfähnchen je Kolonne an ihrer Stelle (Hinweg →,
##    Rückweg ←, Halt gesenkt mit „H“, Ankunft in Minuten). Fahrplan ziehen: ein Fähnchen aus dem Kasten „freie
##    Kolonnen“ auf eine Strecke legen = DISPATCH_CONVOY (Ladung nach Bedarf, RoleTabs.convoy_cmd). Fähnchen einer
##    fahrenden Kolonne anklicken = Wald-Halt, einer haltenden = weiterfahren. Darunter die Steckreihenfolge der Lager
##    (Karte auf eine andere Stelle legen = SET_STORE_PRIORITY; die Nachschub-KI fährt danach vorrangig) und die Betriebe.
## Nur Daten des Nachschubs (Workplaces.CATEGORIES: Lager, Kolonnen, Betriebe) – keine Feindlage. Bedienbar nur für den
## Inhaber der Rolle (opts.holder); alle Befehle laufen über Workplace.request → RoleService.submit.

const PAGES := ["Lager", "Fahrtenbrett"]
const PLATZ: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
## Vorgabe-Reihenfolge, wenn keine Steckreihenfolge gesetzt ist (wie SupplyBrain.PRIORITY).
const DEFAULT_ORDER: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
const FLAG_COLORS := [Color(0.70, 0.10, 0.10), Color(0.10, 0.30, 0.70), Color(0.10, 0.50, 0.20), Color(0.80, 0.65, 0.10),
	Color(0.45, 0.20, 0.50), Color(0.35, 0.35, 0.35)]
const CARRY_CONVOY := "kolonne"
const CURVE_COLORS := [Color(0.70, 0.13, 0.09), Color(0.18, 0.30, 0.55), Color(0.22, 0.42, 0.22), Color(0.16, 0.12, 0.08)]


static func fill(out: Dictionary, view: NationView, now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	out.pages = PAGES.duplicate()
	var dep := _columns(view, [&"depot"], false)
	dep.title = "Depot (Hauptlager)"
	out.sections.append(dep)
	var pl := _columns(view, PLATZ, holder)
	pl.title = "Platz-Lager · rote Marke = Mindestbestand" + (" (←/→, Klick)" if holder else "")
	out.sections.append(pl)
	var hist: StockHistory = opts.get("history", null)
	out.sections.append({kind = &"history", title = "Verlauf der letzten 30 Minuten", page = 0,
		series = hist.series(view) if hist != null else [], span_s = hist.span_s() if hist != null else 0.0})
	out.sections.append(convoys(view, holder))
	out.sections.append(priority(view, holder))
	out.sections.append({kind = &"lines", title = "Betriebe und Engpässe", page = 1,
		lines = Workplaces.category_lines(Workplaces.FACTORIES, view, now_s)})


## Lagersäulen (wie OperationsFile._stock_columns) mit Lagernamen; holder: Mindestmarke als Regler.
static func _columns(view: NationView, ids: Array, holder: bool) -> Dictionary:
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
				if cap <= 0.0 or cap == INF:
					continue
				var m := float((ne.min_stock.get(s.id, {}) as Dictionary).get(g, -1.0))
				var c := {label = Goods.display_name(g), value = Goods.available(st, g), cap = cap,
					unit = String(Goods.UNITS.get(g, "")), min = m, group = s.def.display_name, key = "%d:%s" % [s.id, g]}
				if holder:
					c.slider = {cmd = RoleCommand.make(RoleCommand.SET_MIN_STOCK, {store_id = s.id, good = g}), key = "amount",
						value = maxf(m, 0.0), lo = 0.0, hi = cap, step = step_of(g, cap)}
				cols.append(c)
	return {kind = &"stocks", title = "", cols = cols, page = 0}


## Schrittweite der Mindestmarke: 5 % der Fassung, Stückgut ganzzahlig, Flüssiges auf 100 l.
static func step_of(g: StringName, cap: float) -> float:
	if Goods.AMMO.has(g):
		return maxf(1.0, roundf(cap * 0.05))
	return maxf(100.0, snappedf(cap * 0.05, 100.0))


## Fahrtenbrett: Strecken Depot → Platz-Lager, Fähnchen je Kolonne, Kasten mit freien Kolonnen.
static func convoys(view: NationView, holder: bool) -> Dictionary:
	var sec := {kind = &"convoys", title = "Fahrtenbrett – Fahrplan: Fähnchen aus dem Kasten auf eine Strecke ziehen" if holder \
		else "Fahrtenbrett – Kolonnen Depot → Platz", page = 1, rows = [], free = [], holder = holder}
	var ne := view.own()
	var cs := ConvoyService.current
	if ne == null:
		return sec
	var n := view.nation_id
	var depot := ne.first_of(&"depot")
	sec.depot = depot.def.display_name if depot != null else "Depot"
	for id in PLATZ:
		var s := ne.first_of(id)
		if s == null:
			continue
		var row := {store_id = s.id, name = s.def.display_name, flags = [], on_drop = {}, note = ""}
		if holder and cs != null:
			var c := RoleTabs.convoy_cmd(n, ne, id)
			if not c.is_empty():
				row.on_drop = {CARRY_CONVOY: c}
			else:
				row.note = "nichts zu laden"
		if s.state == Structure.State.DESTROYED:
			row.note = "zerstört"
			row.on_drop = {}
		sec.rows.append(row)
	if cs == null:
		return sec
	for c in cs.convoys(n):
		if c.kind != Convoy.Kind.TRUCKS or c.state == Convoy.State.LOST or c.alive_trucks().is_empty():
			continue
		if c.state == Convoy.State.IDLE:
			sec.free.append(c.number)
			continue
		var row: Dictionary = {}
		for r in sec.rows:
			if int(r.store_id) == c.to_store:
				row = r
		if row.is_empty():
			var t := ne.structure(c.to_store)
			row = {store_id = c.to_store, name = t.def.display_name if t != null and t.def != null else "anderes Ziel",
				flags = [], on_drop = {}, note = ""}
			sec.rows.append(row)
		var eta := cs.eta(c.id)
		var flag := {id = c.id, number = c.number, frac = progress(cs, c), back = is_back(c),
			halted = c.state == Convoy.State.HALT, eta_min = ceili(eta / 60.0) if eta < INF else -1,
			label = "Kolonne %d" % c.number}
		if holder:
			if c.is_moving():
				flag.cmd = RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true})
				flag.label = "Kolonne %d: Wald-Halt" % c.number
			elif c.state == Convoy.State.HALT:
				flag.cmd = RoleCommand.make(RoleCommand.CONVOY_RESUME, {convoy_id = c.id})
				flag.label = "Kolonne %d: weiterfahren" % c.number
		row.flags.append(flag)
	return sec


static func is_back(c: Convoy) -> bool:
	return c.leg == Convoy.Leg.BACK or c.state == Convoy.State.RETURNING


## Stelle der Kolonne auf der Strecke Depot (0) → Lager (1).
static func progress(cs: ConvoyService, c: Convoy) -> float:
	match c.state:
		Convoy.State.LOADING:
			return 0.0
		Convoy.State.UNLOADING:
			return 1.0
	if c.leg == Convoy.Leg.APPROACH or c.route == null or c.route.is_empty() or cs.net == null:
		return 0.0
	var l := c.route.start_of_edge(cs.net, c.route.edges.size())
	var p := clampf(c.progress_m / l, 0.0, 1.0) if l > 0.0 else 0.0
	return 1.0 - p if is_back(c) else p


## Aktuelle Rangfolge der Platz-Lager (Steckreihenfolge, sonst Vorgabe).
static func order_of(ne: NationEconomy) -> Array[int]:
	var out: Array[int] = []
	for id in ne.store_priority:
		if ne.structure(id) != null and not out.has(id):
			out.append(id)
	for d in DEFAULT_ORDER:
		var s := ne.first_of(d)
		if s != null and not out.has(s.id):
			out.append(s.id)
	return out


## Steckreihenfolge: Karte je Lager; Karte auf eine andere Stelle legen = SET_STORE_PRIORITY.
static func priority(view: NationView, holder: bool) -> Dictionary:
	var sec := {kind = &"priority", title = "Vorrang der Lager (Steckreihenfolge)%s" % (" – Karte auf eine andere Stelle legen" if holder else ""),
		page = 1, cards = [], set = false}
	var ne := view.own()
	if ne == null:
		return sec
	sec.set = not ne.store_priority.is_empty()
	var order := order_of(ne)
	for i in order.size():
		var s := ne.structure(order[i])
		var card := {store_id = order[i], name = s.def.display_name if s != null and s.def != null else "?", rank = i + 1,
			label = "%d. %s" % [i + 1, s.def.display_name if s != null and s.def != null else "?"]}
		if holder:
			card.carry = "prio:%d" % order[i]
			card.on_drop = {}
			for other in order:
				if other == order[i]:
					continue
				var ids := order.duplicate()
				ids.erase(other)
				ids.insert(i, other)
				card.on_drop["prio:%d" % other] = RoleCommand.make(RoleCommand.SET_STORE_PRIORITY, {store_ids = ids})
		sec.cards.append(card)
	return sec


# --- Zeichnen (auf der Akte f) --------------------------------------------------------------------------------

static func draw(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	match StringName(sec.get("kind", &"")):
		&"history":
			return _draw_history(f, sec, x, y, w, y_max)
		&"convoys":
			return _draw_convoys(f, sec, x, y, w, y_max)
		&"priority":
			return _draw_priority(f, sec, x, y, w)
	return y


## Millimeterpapier mit Kurven je Ware (Tinte je Farbe) und gestrichelter Mindestmarke.
static func _draw_history(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var h := clampf(y_max - y - 40.0, 60.0, 130.0)
	var r := Rect2(Vector2(x, y + 8), Vector2(w, h))
	f.draw_rect(r, Color(0.93, 0.95, 0.88))
	var mm := 4.0
	var i := 0
	var gx := r.position.x
	while gx <= r.end.x + 0.1:
		var a := 0.45 if i % 10 == 0 else (0.22 if i % 5 == 0 else 0.09)
		f.draw_line(Vector2(gx, r.position.y), Vector2(gx, r.end.y), Color(0.25, 0.55, 0.35, a), 1.0)
		gx += mm
		i += 1
	i = 0
	var gy := r.end.y
	while gy >= r.position.y - 0.1:
		var a := 0.45 if i % 10 == 0 else (0.22 if i % 5 == 0 else 0.09)
		f.draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(0.25, 0.55, 0.35, a), 1.0)
		gy -= mm
		i += 1
	f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
	f.draw_string(f.font_type, Vector2(r.position.x + 2, r.position.y + 10), "100 %", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.INK_SOFT)
	f.draw_string(f.font_type, Vector2(r.position.x + 2, r.end.y - 3), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.INK_SOFT)
	var series: Array = sec.get("series", [])
	var span := float(sec.get("span_s", 0.0))
	var ly := r.end.y + 14.0
	if series.is_empty() or (series[0].values as PackedFloat32Array).size() < 2:
		f.draw_string(f.font_type, Vector2(r.position.x + 30, r.position.y + h * 0.5), "Aufzeichnung läuft – alle 30 s ein Wert",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, OperationsFile.INK_SOFT)
	var lx := x
	for s in series:
		var v: PackedFloat32Array = s.values
		var col: Color = CURVE_COLORS[int(s.color) % CURVE_COLORS.size()]
		if v.size() >= 2:
			var pts := PackedVector2Array()
			for k in v.size():
				pts.append(Vector2(r.end.x - (v.size() - 1 - k) * r.size.x / float(StockHistory.KEEP - 1), r.end.y - r.size.y * maxf(v[k], 0.0)))
			f.draw_polyline(pts, col, 1.8, true)
			f.draw_circle(pts[pts.size() - 1], 2.5, col)
		if float(s.min_frac) > 0.0:
			var my := r.end.y - r.size.y * float(s.min_frac)
			f.draw_dashed_line(Vector2(r.position.x, my), Vector2(r.end.x, my), Color(col, 0.6), 1.0, 5.0)
		var t := "%s %d %%" % [String(s.label), roundi(maxf(v[v.size() - 1], 0.0) * 100.0)] if not v.is_empty() else String(s.label)
		f.draw_line(Vector2(lx, ly - 4), Vector2(lx + 14, ly - 4), col, 2.0)
		f.draw_string(f.font_type, Vector2(lx + 18, ly), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK)
		lx += f.font_type.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 34.0
		if lx > x + w - 120.0:
			lx = x
			ly += 14.0
	f.draw_string(f.font_type, Vector2(r.position.x, r.end.y + 28 + (ly - r.end.y - 14.0)), "− %d min" % roundi(span / 60.0) if span > 0.0 else "",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
	f.draw_string(f.font_type, Vector2(r.position.x, r.end.y + 28 + (ly - r.end.y - 14.0)), "jetzt", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, 10, OperationsFile.INK_SOFT)
	return ly + 22.0


## Fahrtenbrett: Kasten mit freien Kolonnen (links), je Lager eine Strecke mit Steckfähnchen.
static func _draw_convoys(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var rows: Array = sec.get("rows", [])
	var free: Array = sec.get("free", [])
	var board := Rect2(Vector2(x, y + 6), Vector2(w, 34.0 + maxf(rows.size(), 1) * 40.0))
	board.size.y = minf(board.size.y, y_max - y - 10.0)
	f.draw_rect(board, Color(0.80, 0.66, 0.45))                     # Holzbrett
	for k in 6:
		f.draw_line(Vector2(board.position.x, board.position.y + 7 + k * board.size.y / 6.0),
			Vector2(board.end.x, board.position.y + 7 + k * board.size.y / 6.0), Color(0.55, 0.40, 0.24, 0.25), 1.0)
	f.draw_rect(board, Color(0.45, 0.30, 0.17), false, 2.0)
	# Kasten „freie Kolonnen“ (in die Hand nehmen)
	var box := Rect2(board.position + Vector2(8, 8), Vector2(96, board.size.y - 16))
	f.draw_rect(box, Color(0.62, 0.48, 0.30))
	f.draw_rect(box, Color(0.35, 0.22, 0.12), false, 1.5)
	f.draw_string(f.font_type, box.position + Vector2(6, 14), String(sec.get("depot", "Depot")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 11, OperationsFile.INK)
	f.draw_string(f.font_type, box.position + Vector2(6, 28), "freie Kolonnen", HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 10, OperationsFile.INK)
	for k in free.size():
		_pennant(f, box.position + Vector2(14 + (k % 4) * 20, 44 + (k / 4) * 26), int(free[k]), false, false)
	if free.is_empty():
		f.draw_string(f.font_type, box.position + Vector2(6, 52), "alle unterwegs", HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 10, OperationsFile.INK_SOFT)
	elif bool(sec.get("holder", false)):
		f.spot("kasten", box, {carry = CARRY_CONVOY, label = "freie Kolonne (%d im Kasten)" % free.size()})
	# Strecken
	var x0 := box.end.x + 16.0
	var x1 := board.end.x - 128.0
	for i in rows.size():
		var row: Dictionary = rows[i]
		var ry := board.position.y + 26.0 + i * 40.0
		if ry > board.end.y - 8.0:
			break
		var line_r := Rect2(Vector2(x0 - 6, ry - 16), Vector2(x1 - x0 + 12, 30))
		f.draw_line(Vector2(x0, ry), Vector2(x1, ry), Color(0.20, 0.14, 0.08), 2.0)
		for k in 5:
			var tx := lerpf(x0, x1, k / 4.0)
			f.draw_line(Vector2(tx, ry - 4), Vector2(tx, ry + 4), Color(0.20, 0.14, 0.08), 1.2)
		f.draw_circle(Vector2(x1, ry), 4.0, Color(0.20, 0.14, 0.08))
		f.draw_string(f.font_type, Vector2(x1 + 10, ry + 4), String(row.name), HORIZONTAL_ALIGNMENT_LEFT, 118, 12, OperationsFile.INK)
		if String(row.get("note", "")) != "":
			f.draw_string(f.font_type, Vector2(x1 + 10, ry + 16), String(row.note), HORIZONTAL_ALIGNMENT_LEFT, 118, 10, OperationsFile.INK_SOFT)
		if not (row.get("on_drop", {}) as Dictionary).is_empty():
			f.spot("strecke:%d" % int(row.store_id), line_r, {on_drop = row.on_drop, label = "Fahrplan: Kolonne Depot → %s" % row.name})
		for fl in row.flags:
			var px := lerpf(x0, x1, float(fl.frac))
			var top := Vector2(px, ry - 4)
			_pennant(f, top, int(fl.number), bool(fl.back), bool(fl.halted))
			var info := ("H" if bool(fl.halted) else ("%d min" % int(fl.eta_min) if int(fl.eta_min) >= 0 and not bool(fl.back) else ("zurück" if bool(fl.back) else "")))
			f.draw_string(f.font_type, Vector2(px - 30, ry + 15), info, HORIZONTAL_ALIGNMENT_CENTER, 60, 10, OperationsFile.INK)
			if fl.has("cmd"):
				f.spot("fahne:%d" % int(fl.id), Rect2(top - Vector2(10, 22), Vector2(22, 26)), {cmd = fl.cmd, label = String(fl.label)})
	return board.end.y + 6.0


## Steckfähnchen: Nadel, Wimpel mit Nummer; back = Wimpel nach links; halted = gesenkt mit „H“.
static func _pennant(f: OperationsFile, foot: Vector2, number: int, back: bool, halted: bool) -> void:
	var col: Color = FLAG_COLORS[(number - 1) % FLAG_COLORS.size()]
	var hgt := 12.0 if halted else 20.0
	f.draw_line(foot, foot - Vector2(0, hgt), Color(0.30, 0.30, 0.32), 1.5)
	f.draw_circle(foot - Vector2(0, hgt), 2.0, Color(0.85, 0.80, 0.55))
	var dx := -12.0 if back else 12.0
	var tri := PackedVector2Array([foot - Vector2(0, hgt), foot - Vector2(-dx, hgt - 5), foot - Vector2(0, hgt - 10)])
	f.draw_colored_polygon(tri, col)
	f.draw_string(f.font_type, foot - Vector2(-dx * 0.35 + 4, hgt - 8), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1))


## Steckreihenfolge: Karten nebeneinander (1 = zuerst beliefert).
static func _draw_priority(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float) -> float:
	var cards: Array = sec.get("cards", [])
	if cards.is_empty():
		return y + 10.0
	var cw := minf(132.0, (w - 8.0 * (cards.size() - 1)) / cards.size())
	for i in cards.size():
		var c: Dictionary = cards[i]
		var r := Rect2(Vector2(x + i * (cw + 8.0), y + 8), Vector2(cw, 38))
		f.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.10))
		f.draw_rect(r, Color(0.99, 0.98, 0.94))
		f.draw_rect(r, OperationsFile.INK_SOFT, false, 1.0)
		f.draw_circle(r.position + Vector2(r.size.x * 0.5, 0), 3.0, OperationsFile.RED)       # Stecknadel
		f.draw_string(f.font_head, r.position + Vector2(6, 17), "%d." % int(c.rank), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, OperationsFile.INK)
		f.draw_string(f.font_type, r.position + Vector2(26, 17), String(c.name), HORIZONTAL_ALIGNMENT_LEFT, cw - 30, 11, OperationsFile.INK)
		if c.has("carry"):
			f.spot("prio:%d" % int(c.store_id), r, {carry = c.carry, on_drop = c.on_drop, label = String(c.label)})
	var note := "gesteckt" if bool(sec.get("set", false)) else "Vorgabe (Benzin vor Munition vor Flak vor Bauholz)"
	f.draw_string(f.font_type, Vector2(x, y + 62), note, HORIZONTAL_ALIGNMENT_LEFT, w, 11, OperationsFile.INK_SOFT)
	return y + 68.0
