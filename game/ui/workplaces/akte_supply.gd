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

const PAGES := ["Lager", "Fahrplan", "Kolonne anlegen", "Betriebe"]
## M4.13 (docs/recherche_buero_ui.md Regeln 11–13): Fahrplan als Zeilen (Start → Ziel, Ladung, Lkw, Ankunft, Risiko),
## Kolonne in drei Schritten (Vorlage → Ziel → Ladung per Regler → Abfahrt), Engpass-Warnungen aus dem gemessenen
## Verbrauch („Flugbenzin Tanklager in ≈ 12 min leer“). Vorlage/Ziel/Menge sind nur Oberfläche (opts.ui).
const TEMPLATES := [
	["bedarf", "Nach Bedarf", [], &"truck"],
	["benzin", "Flugbenzin", [&"aviation"], &"engine"],
	["munition", "Munition", [&"7.92mm", &"20mm"], &"belt"],
	["bomben", "Bomben", [&"bomb50", &"bomb250"], &"stairs"],
	["bauholz", "Bauholz", [&"timber"], &"crane"],
]
const STATE_TEXT := ["lädt", "fährt", "Wald-Halt", "entlädt", "zurück", "verloren", "frei"]
const ALERT_RED_MIN := 15.0
const ALERT_WARN_MIN := 30.0
const MAX_ALERTS := 5
static var _eta_cache := {}
static var _eta_t := -INF
const PLATZ: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
## Vorgabe-Reihenfolge, wenn keine Steckreihenfolge gesetzt ist (wie SupplyBrain.PRIORITY).
const DEFAULT_ORDER: Array[StringName] = [&"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
const FLAG_COLORS := [Color(0.70, 0.10, 0.10), Color(0.10, 0.30, 0.70), Color(0.10, 0.50, 0.20), Color(0.80, 0.65, 0.10),
	Color(0.45, 0.20, 0.50), Color(0.35, 0.35, 0.35)]
const CARRY_CONVOY := "kolonne"
const CURVE_COLORS := [Color(0.70, 0.13, 0.09), Color(0.18, 0.30, 0.55), Color(0.22, 0.42, 0.22), Color(0.16, 0.12, 0.08)]


static func fill(out: Dictionary, view: NationView, now_s: float, opts: Dictionary) -> void:
	var holder := bool(opts.get("holder", false))
	var ui: Dictionary = opts.get("ui", {})
	out.pages = PAGES.duplicate()
	var hist: StockHistory = opts.get("history", null)
	out.sections.append(alerts(view, hist))
	var dep := _columns(view, [&"depot"], false, hist)
	dep.title = "Depot (Hauptlager)"
	out.sections.append(dep)
	var pl := _columns(view, PLATZ, holder, hist)
	pl.title = "Platz-Lager · rote Marke = Mindestbestand" + (" (←/→, Klick)" if holder else "")
	out.sections.append(pl)
	out.sections.append({kind = &"history", title = "Verlauf der letzten 30 Minuten", page = 0,
		series = hist.series(view) if hist != null else [], span_s = hist.span_s() if hist != null else 0.0})
	out.sections.append(timetable(view, holder, now_s))
	out.sections.append(convoys(view, holder))
	out.sections.append(priority(view, holder))
	out.sections.append(new_convoy(view, holder, ui, now_s))
	out.sections.append(factories(view, holder))


## Lagersäulen (wie OperationsFile._stock_columns) mit Lagernamen; holder: Mindestmarke als Regler.
static func _columns(view: NationView, ids: Array, holder: bool, hist: StockHistory = null) -> Dictionary:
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
					unit = String(Goods.UNITS.get(g, "")), min = m, group = s.def.display_name, key = "%d:%s" % [s.id, g],
					reach = hist.reach_min(id, g) if hist != null else INF}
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
	var sec := {kind = &"convoys", title = "Fahrtenbrett – Fähnchen aus dem Kasten auf eine Strecke ziehen" if holder \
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


## Engpässe: Platz-Lager (und Depot) mit Reichweite unter ALERT_WARN_MIN beim gemessenen Verbrauch oder unter der
## Mindestmarke – rot zuerst, dann nach Reichweite. Nur Anzeige.
static func alerts(view: NationView, hist: StockHistory) -> Dictionary:
	var sec := {kind = &"alerts", title = "Engpässe – was zuerst leer läuft", page = 0, items = [], measured = hist != null and hist.times.size() >= 3}
	var ne := view.own()
	if ne == null:
		return sec
	var items: Array = []
	for id in PLATZ + [&"depot"]:
		var s := ne.first_of(id)
		if s == null or s.state == Structure.State.DESTROYED:
			continue
		var st: Object = ne.store(s.id)
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap <= 0.0 or cap == INF:
				continue
			var v := Goods.available(st, g)
			var reach := hist.reach_min(id, g) if hist != null else INF
			var mn := ne.min_stock_of(s.id, g)
			var level := 0
			var text := ""
			if v <= 0.0 and (reach < INF or (mn > 0.0)):
				level = 2
				text = "%s im %s ist leer" % [Goods.display_name(g), s.def.display_name]
			elif reach < ALERT_WARN_MIN:
				level = 2 if reach < ALERT_RED_MIN else 1
				text = "%s im %s in ≈ %d min leer" % [Goods.display_name(g), s.def.display_name, maxi(1, roundi(reach))]
			elif mn > 0.0 and v < mn:
				level = 1
				text = "%s im %s unter der Mindestmarke (%s von %s %s)" % [Goods.display_name(g), s.def.display_name,
					OperationsFile._num(v), OperationsFile._num(mn), String(Goods.UNITS.get(g, ""))]
			if level > 0:
				items.append({text = text, level = level, reach = reach, store_id = s.id, good = String(g), store_def = String(id)})
	items.sort_custom(func(a, b): return a.level > b.level if a.level != b.level else (a.reach < b.reach if a.reach != b.reach else a.text < b.text))
	sec.items = items.slice(0, MAX_ALERTS)
	return sec


## Fahrplan: je Kolonne eine Zeile Start → Ziel, Stand, Ladung, Lkw, Ankunft, Risiko (aus eigenen Daten: Verluste,
## Schäden, Begleitschutz). Der Rolleninhaber kann je Zeile Wald-Halt bzw. Weiterfahren befehlen.
static func timetable(view: NationView, holder: bool, _now_s: float) -> Dictionary:
	var sec := {kind = &"timetable", title = "Fahrplan – Kolonnen in Fahrt", page = 1, rows = []}
	var ne := view.own()
	var cs := ConvoyService.current
	if ne == null or cs == null:
		return sec
	for c in cs.convoys(view.nation_id):
		if c.kind != Convoy.Kind.TRUCKS or c.state == Convoy.State.LOST or c.alive_trucks().is_empty():
			continue
		var fs := ne.structure(c.from_store)
		var ts := ne.structure(c.to_store)
		var alive := c.alive_trucks().size()
		var lost := c.trucks.size() - alive
		var hp_min := 1.0
		for t in c.alive_trucks():
			hp_min = minf(hp_min, t.hp / Convoy.TRUCK_HP)
		var idle := c.state == Convoy.State.IDLE
		var eta := cs.eta(c.id) if not idle else INF
		var risk := "gering"
		var why := "am Lager" if idle or c.state in [Convoy.State.LOADING, Convoy.State.UNLOADING] else "im Wald-Halt"
		if lost > 0 or hp_min < 0.5:
			risk = "hoch"
			why = ("%d Lkw verloren" % lost) if lost > 0 else "Lkw schwer beschädigt"
		elif c.is_moving():
			risk = "mittel" if c.escort_request == 0 else "gering"
			why = "unterwegs ohne Begleitschutz" if c.escort_request == 0 else "Begleitschutz angefordert"
		var cargo := cargo_text(c.order if not c.order.is_empty() else _loaded(c))
		var row := {id = c.id, number = c.number, from = "im Depot" if idle else (fs.def.display_name if fs != null and fs.def != null else "–"),
			to = "bereit" if idle else (ts.def.display_name if ts != null and ts.def != null else "–"),
			state = STATE_TEXT[clampi(c.state, 0, STATE_TEXT.size() - 1)], cargo = cargo if not idle else "–",
			trucks = "%d/%d" % [alive, c.trucks.size()], eta_min = ceili(eta / 60.0) if eta < INF else -1, risk = risk, why = why,
			back = is_back(c), idle = idle}
		if holder:
			if c.is_moving():
				row.cmd = RoleCommand.make(RoleCommand.CONVOY_HALT, {convoy_id = c.id, forest = true})
				row.act = "Wald-Halt"
			elif c.state == Convoy.State.HALT:
				row.cmd = RoleCommand.make(RoleCommand.CONVOY_RESUME, {convoy_id = c.id})
				row.act = "weiterfahren"
		sec.rows.append(row)
	sec.rows.sort_custom(func(a, b): return int(a.number) < int(b.number))
	return sec


static func _loaded(c: Convoy) -> Dictionary:
	var out := {}
	for t in c.alive_trucks():
		for e in t.cargo:
			out[e.good] = float(out.get(e.good, 0.0)) + float(e.amount)
	return out


## M4.13 v2: Betriebe als Tabelle (statt sieben Sonderschicht-Knöpfen in der Mappe): Werk, Betrieb/Engpass, Ausstoß,
## Sonderschicht als Stempel je Zeile; Munitionsfabrik mit Betriebsart-Wahl. Befehle EXTRA_SHIFT/SET_FACTORY_MODE.
static func factories(view: NationView, holder: bool) -> Dictionary:
	var sec := {kind = &"factories", title = "Betriebe – Ausstoß und Engpässe", page = 3, rows = [], modes = []}
	var ne := view.own()
	if ne == null:
		return sec
	for s in ne.structures:
		if s.def == null or (s.def.outputs.is_empty() and s.def.modes.is_empty()):
			continue
		var b := ne.bottleneck(s.id)
		var row := {id = s.id, name = s.def.display_name, state = s.state, reason = Bottleneck.text(b), ok = b == &"ok",
			output = AkteFieldMap.output_text(ne, s) if s.state != Structure.State.DESTROYED else "–", shift = ne.shift_mul(s.id) > 1.0}
		if holder and s.state != Structure.State.DESTROYED:
			row.cmd = RoleCommand.make(RoleCommand.EXTRA_SHIFT, {structure_id = s.id})
		sec.rows.append(row)
	var f := ne.first_of(&"ammo_factory")
	if f != null:
		for m in f.def.modes:
			var e := {id = String(m.id), name = Bottleneck.mode_text(StringName(m.id)), sel = StringName(m.id) == f.mode}
			if holder and not bool(e.sel):
				e.cmd = RoleCommand.make(RoleCommand.SET_FACTORY_MODE, {structure_id = f.id, mode = StringName(m.id)})
			sec.modes.append(e)
	return sec


static func _draw_factories(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var yy := y + 8.0
	var cols := [[0.0, "Werk"], [0.27, "Betrieb"], [0.47, "Ausstoß je Minute"], [0.82, ""]]
	for c in cols:
		f.txt(f.font_type, Vector2(x + w * float(c[0]), yy + 8), String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
	yy += 13.0
	f.draw_line(Vector2(x, yy), Vector2(x + w, yy), OperationsFile.INK_SOFT, 1.0)
	for r in sec.get("rows", []):
		if yy + 30.0 > y_max:
			break
		var col := OperationsFile.INK if bool(r.ok) else OperationsFile.RED
		f.txt(f.font_head, Vector2(x, yy + 19), String(r.name), HORIZONTAL_ALIGNMENT_LEFT, w * 0.26, 13, OperationsFile.INK)
		f.txt(f.font_type, Vector2(x + w * 0.27, yy + 19), String(r.reason), HORIZONTAL_ALIGNMENT_LEFT, w * 0.19, 11, col)
		f.txt(f.font_type, Vector2(x + w * 0.47, yy + 19), String(r.output), HORIZONTAL_ALIGNMENT_LEFT, w * 0.34, 10, OperationsFile.INK)
		var br := Rect2(Vector2(x + w * 0.82, yy + 5), Vector2(w * 0.18, 20))
		if bool(r.shift):
			f.txt(f.font_head, br.position + Vector2(0, 15), "SCHICHT LÄUFT", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 11, OperationsFile.BLUE_PENCIL)
		elif r.has("cmd"):
			f.draw_rect(br, OperationsFile.PAPER)
			f.draw_rect(br, OperationsFile.INK_SOFT, false, 1.0)
			f.txt(f.font_head, br.position + Vector2(0, 15), "SONDERSCHICHT", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 11, OperationsFile.INK)
			f.spot("schicht:%d" % int(r.id), br, {cmd = r.cmd, label = "Sonderschicht: %s" % r.name,
				hint = "Sonderschicht %s – Ausstoß kurz erhöht, danach eine Zeit lang gesenkt" % r.name,
				detail = {kind = &"lines", title = String(r.name), sub = String(r.reason), lines = ["Ausstoß: %s" % r.output,
					"Sonderschicht: erst mehr, danach eine Erholungszeit mit weniger Ausstoß", "Enter / A: Sonderschicht anordnen"]}})
		yy += 30.0
		f.draw_line(Vector2(x, yy), Vector2(x + w, yy), Color(OperationsFile.BLUE_PENCIL, 0.12), 1.0)
	var modes: Array = sec.get("modes", [])
	if modes.is_empty() or yy + 50.0 > y_max:
		return yy
	yy += 16.0
	f.txt(f.font_head, Vector2(x, yy + 10), "MUNITIONSFABRIK – BETRIEBSART", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OperationsFile.INK)
	yy += 20.0
	var mw := (w - 6.0 * (modes.size() - 1)) / modes.size()
	for i in modes.size():
		var m: Dictionary = modes[i]
		var r := Rect2(Vector2(x + i * (mw + 6.0), yy), Vector2(mw, 26))
		f.draw_rect(r, OperationsFile.PAPER if bool(m.sel) else OperationsFile.MANILA)
		f.draw_rect(r, OperationsFile.INK if bool(m.sel) else OperationsFile.MANILA_DARK, false, 1.5 if bool(m.sel) else 1.0)
		f.txt(f.font_head, r.position + Vector2(0, 18), String(m.name), HORIZONTAL_ALIGNMENT_CENTER, mw, 11, OperationsFile.INK)
		if m.has("cmd"):
			f.spot("betriebsart:%s" % m.id, r, {cmd = m.cmd, label = "Munitionsfabrik: %s" % m.name, hint = "Munitionsfabrik umstellen auf „%s“" % m.name})
	return yy + 34.0


## Passende Vorlage für eine Ware (Engpass → Kolonne anlegen).
static func tpl_for(g: StringName) -> String:
	for t in TEMPLATES:
		if (t[2] as Array).has(g):
			return String(t[0])
	return "bedarf"


static func cargo_text(cargo: Dictionary) -> String:
	if cargo.is_empty():
		return "leer"
	var keys := cargo.keys()
	keys.sort()
	var bits := PackedStringArray()
	for g in keys:
		bits.append("%s %s %s" % [Goods.display_name(g), OperationsFile._num(float(cargo[g])), String(Goods.UNITS.get(g, ""))])
	return ", ".join(bits)


## Ladung einer neuen Kolonne nach Vorlage (Waren-Filter) für ein Ziellager: wie ConvoyService.special_cargo nach
## Bedarf (Mindestmarke, sonst Fassung), höchstens eine volle Kolonne, × Anteil frac, höchstens was das Depot hat.
static func plan_cargo(ne: NationEconomy, goods: Array, to_store: int, frac: float) -> Dictionary:
	var cs := ConvoyService.current
	var depot := ne.first_of(&"depot")
	var dst: Object = cs.receiver_of(ne.nation_id, to_store) if cs != null else null
	if dst == null or depot == null:
		return {}
	var rules: EconomyRules = Economy.current.rules if Economy.current != null else null
	var pallets := Goods.TRUCK_PALLETS * ((rules.trucks_per_convoy if rules != null else 2) + int(ne.research.add_of(&"convoy", &"trucks")))
	var out := {}
	for g in Goods.CARGO:
		if pallets <= 0:
			break
		if not goods.is_empty() and not goods.has(g):
			continue
		var cap := NationEconomy.capacity_of(dst, g)
		if cap <= 0.0:
			continue
		var goal := ne.min_stock_of(to_store, g)
		if goal <= 0.0 or not goods.is_empty():
			goal = cap if cap < INF else 0.0
		var need := goal - Goods.available(dst, g)
		var ps := Goods.pallet_size(g)
		if need <= 0.0 or ps <= 0.0:
			continue
		var np := mini(ceili(need / ps), pallets)
		var amt := floorf(minf(minf(need, np * ps) * clampf(frac, 0.0, 1.0), Goods.available(ne.store(depot.id), g)))
		if amt > 0.0:
			out[g] = amt
			pallets -= np
	return out


## Fahrzeit Depot → Ziel (s, Straße), gecacht für 30 s Partiezeit.
static func route_eta(from_store: int, to_store: int) -> float:
	var cs := ConvoyService.current
	if cs == null or cs.net == null:
		return INF
	var now := SimClock.now_s()
	if now - _eta_t > 30.0 or now < _eta_t:
		_eta_cache.clear()
		_eta_t = now
	var key := "%d>%d" % [from_store, to_store]
	if not _eta_cache.has(key):
		var a := cs.node_of(from_store)
		var b := cs.node_of(to_store)
		var t := INF
		if a >= 0 and b >= 0:
			var r := cs.net.route(a, b)
			if r != null and (not r.is_empty() or a == b):
				t = cs.net.eta(r)
		_eta_cache[key] = t
	return float(_eta_cache[key])


## Kolonne anlegen in drei Schritten: 1. Vorlage, 2. Ziel, 3. Ladung (Regler 25–100 %), dann Abfahrt (Stempel).
static func new_convoy(view: NationView, holder: bool, ui: Dictionary, _now_s: float) -> Dictionary:
	var tpl := String(ui.get("tpl", "bedarf"))
	var to := int(ui.get("to", 0))
	var amount := clampf(float(ui.get("amount", 100.0)), 25.0, 100.0)
	var sec := {kind = &"newconvoy", title = "Kolonne anlegen – Vorlage, Ziel, Ladung, Abfahrt", page = 2, holder = holder,
		templates = [], targets = [], tpl = tpl, to = to, amount = amount, cargo = {}, summary = [], free = 0, cmd = {}, cmd_escort = {}}
	var ne := view.own()
	var cs := ConvoyService.current
	if ne == null or cs == null:
		return sec
	for c in cs.convoys(view.nation_id):
		if c.kind == Convoy.Kind.TRUCKS and c.state == Convoy.State.IDLE and not c.alive_trucks().is_empty():
			sec.free += 1
	var goods: Array = []
	for t in TEMPLATES:
		sec.templates.append({key = t[0], name = t[1], sketch = t[3], sel = String(t[0]) == tpl})
		if String(t[0]) == tpl:
			goods = t[2]
	var depot := ne.first_of(&"depot")
	for id in PLATZ:
		var s := ne.first_of(id)
		if s == null:
			continue
		var full := plan_cargo(ne, goods, s.id, 1.0)
		var st: Object = ne.store(s.id)
		var fills: Array = []
		for g in Goods.CARGO:
			var cap := NationEconomy.capacity_of(st, g)
			if cap > 0.0 and cap < INF:
				fills.append({good = String(g), label = Goods.display_name(g), frac = clampf(Goods.available(st, g) / cap, 0.0, 1.0),
					min = clampf(ne.min_stock_of(s.id, g) / cap, 0.0, 1.0)})
		var eta := route_eta(depot.id, s.id) if depot != null else INF
		sec.targets.append({id = s.id, name = s.def.display_name, destroyed = s.state == Structure.State.DESTROYED,
			need = cargo_text(full) if not full.is_empty() else "nichts zu laden", can = not full.is_empty() and s.state != Structure.State.DESTROYED,
			fills = fills, eta_min = ceili(eta / 60.0) if eta < INF else -1, sel = s.id == to})
	if to != 0 and depot != null:
		var cargo := plan_cargo(ne, goods, to, amount / 100.0)
		sec.cargo = cargo
		var pallets := 0
		for g in cargo:
			pallets += ceili(float(cargo[g]) / maxf(Goods.pallet_size(g), 0.001))
		var trucks := ceili(pallets / float(Goods.TRUCK_PALLETS))
		var eta2 := route_eta(depot.id, to)
		sec.summary = ["Ladung: %s" % cargo_text(cargo), "%d Paletten auf %d Lkw" % [pallets, trucks],
			("Fahrzeit ≈ %d min, dazu Laden ≈ %d min" % [ceili(eta2 / 60.0), ceili(trucks * Convoy.LOAD_S_PER_TRUCK / 60.0)]) if eta2 < INF else "kein Weg auf der Straße",
			"freie Kolonnen im Depot: %d" % int(sec.free)]
		if holder and not cargo.is_empty() and int(sec.free) > 0:
			sec.cmd = RoleCommand.make(RoleCommand.DISPATCH_CONVOY, {from_store = depot.id, to_store = to, cargo = cargo, escort = false})
			sec.cmd_escort = RoleCommand.make(RoleCommand.DISPATCH_CONVOY, {from_store = depot.id, to_store = to, cargo = cargo, escort = true})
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
		&"alerts":
			return _draw_alerts(f, sec, x, y, w)
		&"timetable":
			return _draw_timetable(f, sec, x, y, w, y_max)
		&"newconvoy":
			return _draw_new(f, sec, x, y, w, y_max)
		&"factories":
			return _draw_factories(f, sec, x, y, w, y_max)
	return y


const RISK_COLORS := {"gering": Color(0.22, 0.42, 0.22), "mittel": Color(0.80, 0.52, 0.06), "hoch": Color(0.70, 0.13, 0.09)}


## Engpass-Zettel: je Warnung eine Zeile mit Dreieck (rot/gelb), sonst grüne Entwarnung.
static func _draw_alerts(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float) -> float:
	var items: Array = sec.get("items", [])
	var yy := y + 6.0
	if items.is_empty():
		var t := "Alle Lager reichen über %d min." % int(ALERT_WARN_MIN) if bool(sec.get("measured", false)) else "Verbrauch wird noch gemessen (alle 30 s ein Wert)."
		BueroDraw.arrow(f, Vector2(x + 6, yy + 7), 0, OperationsFile.GREEN_OK, 4.5)
		f.txt(f.font_type, Vector2(x + 16, yy + 12), t, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 12, OperationsFile.GREEN_OK)
		return yy + 20.0
	for i in items.size():
		var it: Dictionary = items[i]
		var col := OperationsFile.RED if int(it.level) >= 2 else Color(0.70, 0.45, 0.05)
		var r := Rect2(Vector2(x, yy), Vector2(w, 18))
		f.draw_rect(r, Color(col, 0.10))
		f.draw_colored_polygon(PackedVector2Array([Vector2(x + 7, yy + 3), Vector2(x + 13, yy + 15), Vector2(x + 1, yy + 15)]), col)
		f.txt(f.font_type, Vector2(x + 20, yy + 13), String(it.text), HORIZONTAL_ALIGNMENT_LEFT, w - 24, 12, col)
		f.spot("engpass:%d" % i, r, {label = String(it.text), hint = "%s – Kolonne auf Blatt „Kolonne anlegen“ schicken oder Mindestmarke anpassen" % it.text,
			ui = {to = int(it.store_id), tpl = tpl_for(StringName(it.good))}, goto_page = 2, detail = {kind = &"lines", title = "Engpass", sub = String(it.text),
				lines = ["Reichweite aus dem gemessenen Verbrauch der letzten 10 min (Anlieferungen nicht mitgerechnet).",
					"Enter / A: Blatt „Kolonne anlegen“ mit diesem Lager als Ziel aufschlagen."]}})
		yy += 21.0
	return yy + 2.0


## Fahrplan als Tabelle: Nr. · Start → Ziel · Stand · Ladung · Lkw · Ankunft · Risiko.
static func _draw_timetable(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var rows: Array = sec.get("rows", [])
	var cols := [[0.0, "Nr."], [0.07, "Start → Ziel"], [0.42, "Stand"], [0.56, "Ladung"], [0.80, "Lkw"], [0.87, "an"], [0.94, "Risiko"]]
	var yy := y + 8.0
	for c in cols:
		f.txt(f.font_type, Vector2(x + w * float(c[0]), yy + 8), String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
	yy += 12.0
	f.draw_line(Vector2(x, yy), Vector2(x + w, yy), OperationsFile.INK_SOFT, 1.0)
	if rows.is_empty():
		f.txt(f.font_type, Vector2(x, yy + 16), "Keine Kolonne unterwegs.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 24.0
	for r in rows:
		if yy + 22.0 > y_max:
			break
		var rr := Rect2(Vector2(x, yy + 1), Vector2(w, 21))
		var col := OperationsFile.INK_SOFT if bool(r.idle) else OperationsFile.INK
		AkteSupply._pennant(f, Vector2(x + 6, yy + 20), int(r.number), bool(r.back), String(r.state) == "Wald-Halt")
		f.txt(f.font_type, Vector2(x + w * 0.07, yy + 15), "%s → %s" % [r.from, r.to], HORIZONTAL_ALIGNMENT_LEFT, w * 0.34, 11, col)
		f.txt(f.font_type, Vector2(x + w * 0.42, yy + 15), String(r.state), HORIZONTAL_ALIGNMENT_LEFT, w * 0.13, 11, col)
		f.txt(f.font_type, Vector2(x + w * 0.56, yy + 15), String(r.cargo), HORIZONTAL_ALIGNMENT_LEFT, w * 0.23, 10, col)
		f.txt(f.font_type, Vector2(x + w * 0.80, yy + 15), String(r.trucks), HORIZONTAL_ALIGNMENT_LEFT, w * 0.07, 11, col)
		f.txt(f.font_type, Vector2(x + w * 0.87, yy + 15), ("%d'" % int(r.eta_min)) if int(r.eta_min) >= 0 else "–", HORIZONTAL_ALIGNMENT_LEFT, w * 0.07, 11, col)
		var rc: Color = RISK_COLORS.get(String(r.risk), OperationsFile.INK)
		f.draw_circle(Vector2(x + w * 0.94 + 6, yy + 11), 5.0, rc)
		f.draw_line(Vector2(x, yy + 22), Vector2(x + w, yy + 22), Color(OperationsFile.BLUE_PENCIL, 0.15), 1.0)
		var lines := ["Strecke: %s → %s" % [r.from, r.to], "Stand: %s%s" % [r.state, (" · Ankunft in ≈ %d min" % int(r.eta_min)) if int(r.eta_min) >= 0 else ""],
			"Ladung: %s" % r.cargo, "Lkw: %s (fahrbereit/gesamt)" % r.trucks,
			("!" if String(r.risk) == "hoch" else "") + "Risiko %s: %s" % [r.risk, r.why]]
		var item := {label = "Kolonne %d: %s → %s, %s" % [int(r.number), r.from, r.to, r.state],
			detail = {kind = &"lines", title = "Kolonne %d" % int(r.number), sub = "%s → %s" % [r.from, r.to], lines = lines}}
		if r.has("cmd"):
			item.cmd = r.cmd
			item.hint = "Kolonne %d – Enter / A: %s" % [int(r.number), r.act]
			lines.append("Enter / A: %s" % r.act)
		f.spot("linie:%d" % int(r.id), rr, item)
		yy += 23.0
	# Legende
	var lx := x
	for k in ["gering", "mittel", "hoch"]:
		f.draw_circle(Vector2(lx + 5, yy + 9), 4.5, RISK_COLORS[k])
		f.txt(f.font_type, Vector2(lx + 13, yy + 13), "Risiko %s" % k, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
		lx += 118.0
	f.txt(f.font_type, Vector2(lx, yy + 13), "an = Ankunft in min", HORIZONTAL_ALIGNMENT_LEFT, x + w - lx, 10, OperationsFile.INK_SOFT)
	return yy + 20.0


## Kolonne anlegen: Schritt 1 Vorlagen (Karten mit Skizze), Schritt 2 Ziele (Lager mit Füllbalken und Bedarf),
## Schritt 3 Ladung (Regler 25–100 %) und Zusammenfassung mit Abfahrt-Stempel.
static func _draw_new(f: OperationsFile, sec: Dictionary, x: float, y: float, w: float, y_max: float) -> float:
	var holder := bool(sec.get("holder", false))
	var yy := y + 8.0
	f.txt(f.font_head, Vector2(x, yy + 12), "1  VORLAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OperationsFile.INK)
	yy += 20.0
	var tl: Array = sec.get("templates", [])
	var gap := 6.0
	var tw := (w - gap * (tl.size() - 1)) / maxf(tl.size(), 1)
	for i in tl.size():
		var t: Dictionary = tl[i]
		var r := Rect2(Vector2(x + i * (tw + gap), yy), Vector2(tw, 50))
		f.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.12))
		f.draw_rect(r, OperationsFile.PAPER if bool(t.sel) else OperationsFile.MANILA)
		f.draw_rect(r, OperationsFile.RED if bool(t.sel) else OperationsFile.MANILA_DARK, false, 2.0 if bool(t.sel) else 1.0)
		ResearchSketch.draw(f, Rect2(r.position + Vector2(4, 3), Vector2(r.size.x - 8, 28)), StringName(t.sketch), OperationsFile.INK, 1.0)
		f.txt(f.font_head, Vector2(r.position.x + 4, r.end.y - 6), String(t.name), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 8, 12, OperationsFile.INK)
		if holder:
			f.spot("vorlage:%s" % t.key, r, {ui = {tpl = String(t.key)}, label = "Vorlage %s" % t.name,
				hint = "Vorlage „%s“ – lädt %s" % [t.name, "was am Ziel bis zur Mindestmarke fehlt" if String(t.key) == "bedarf" else "nur diese Ware bis zur Fassung"]})
	yy += 58.0
	f.txt(f.font_head, Vector2(x, yy + 12), "2  ZIEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OperationsFile.INK)
	yy += 20.0
	var tg: Array = sec.get("targets", [])
	var cw := (w - 8.0) * 0.5
	for i in tg.size():
		var t: Dictionary = tg[i]
		var r := Rect2(Vector2(x + (i % 2) * (cw + 8.0), yy + (i / 2) * 64.0), Vector2(cw, 58))
		var sel := bool(t.sel)
		f.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.12))
		f.draw_rect(r, Color(0.99, 0.98, 0.94) if bool(t.can) or sel else Color(0.93, 0.92, 0.89))
		f.draw_rect(r, OperationsFile.RED if sel else OperationsFile.INK_SOFT, false, 2.0 if sel else 1.0)
		f.txt(f.font_head, r.position + Vector2(6, 15), String(t.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, cw - 70, 13, OperationsFile.INK)
		f.txt(f.font_type, r.position + Vector2(6, 15), ("≈ %d min" % int(t.eta_min)) if int(t.eta_min) >= 0 else "", HORIZONTAL_ALIGNMENT_RIGHT, cw - 12, 10, OperationsFile.INK_SOFT)
		# Füllbalken je Ware (klein) mit Mindestmarke
		var fl: Array = t.fills
		var bw := (cw - 12.0) / maxf(fl.size(), 1)
		for k in fl.size():
			var b := Rect2(Vector2(r.position.x + 6 + k * bw, r.position.y + 22), Vector2(bw - 3, 8))
			var fr := float(fl[k].frac)
			f.draw_rect(Rect2(b.position, Vector2(b.size.x * fr, b.size.y)), OperationsFile.RED if fr < 0.25 else OperationsFile.GREEN_OK)
			f.draw_rect(b, OperationsFile.INK_SOFT, false, 1.0)
			if float(fl[k].min) > 0.0:
				var mx := b.position.x + b.size.x * float(fl[k].min)
				f.draw_line(Vector2(mx, b.position.y - 2), Vector2(mx, b.end.y + 2), OperationsFile.RED, 1.5)
		f.txt(f.font_type, r.position + Vector2(6, 44), "braucht: %s" % String(t.need) if not bool(t.destroyed) else "zerstört",
			HORIZONTAL_ALIGNMENT_LEFT, cw - 12, 10, OperationsFile.INK if bool(t.can) else OperationsFile.INK_SOFT)
		if holder and not bool(t.destroyed):
			var fills_txt := PackedStringArray()
			for e in fl:
				fills_txt.append("%s %d %%" % [e.label, roundi(float(e.frac) * 100.0)])
			f.spot("ziel:%d" % int(t.id), r, {ui = {to = int(t.id)}, label = "Ziel %s" % t.name,
				hint = "Ziel %s – braucht %s" % [t.name, t.need],
				detail = {kind = &"lines", title = "Ziel %s" % t.name, sub = "braucht: %s" % t.need, lines = Array(fills_txt)}})
	yy += ceili(tg.size() / 2.0) * 64.0 + 4.0
	f.txt(f.font_head, Vector2(x, yy + 12), "3  LADUNG UND ABFAHRT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OperationsFile.INK)
	yy += 20.0
	if int(sec.to) == 0:
		f.txt(f.font_type, Vector2(x, yy + 12), "Erst ein Ziel wählen.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.INK_SOFT)
		return yy + 20.0
	# Regler (waagerecht) 25–100 %
	var bar := Rect2(Vector2(x, yy + 4), Vector2(w * 0.45, 14))
	var fr2 := (float(sec.amount) - 25.0) / 75.0
	f.draw_rect(bar, Color(1, 1, 1, 0.6))
	f._hatch(Rect2(bar.position, Vector2(bar.size.x * (0.25 + 0.75 * fr2), bar.size.y)), OperationsFile.BLUE_PENCIL, 4.0)
	for k in 4:
		var tx := bar.position.x + bar.size.x * (0.25 + 0.25 * k)
		f.draw_line(Vector2(tx, bar.position.y - 3), Vector2(tx, bar.end.y + 3), OperationsFile.INK_SOFT, 1.0)
	f.draw_rect(bar, OperationsFile.INK, false, 1.0)
	f.txt(f.font_type, Vector2(bar.end.x + 8, yy + 16), "Ladung %d %% des Bedarfs" % int(sec.amount), HORIZONTAL_ALIGNMENT_LEFT, w - bar.size.x - 10, 12, OperationsFile.INK)
	if holder:
		f.spot("ladung", bar.grow(4), {slider = {key = "amount", value = float(sec.amount), lo = 25.0, hi = 100.0, step = 25.0, cmd = {}},
			ui_key = "amount", horizontal = true, label = "Ladung %d %% – ←/→ ändern" % int(sec.amount)})
	yy += 26.0
	for l in sec.get("summary", []):
		f.txt(f.font_type, Vector2(x, yy + 12), String(l), HORIZONTAL_ALIGNMENT_LEFT, w, 11, OperationsFile.INK)
		yy += 16.0
	if not (sec.get("cmd", {}) as Dictionary).is_empty():
		var b1 := Rect2(Vector2(x, yy + 4), Vector2(w * 0.42, 26))
		var b2 := Rect2(Vector2(x + w * 0.46, yy + 4), Vector2(w * 0.54, 26))
		for pair in [[b1, "ABFAHRT", sec.cmd, "abfahrt"], [b2, "ABFAHRT MIT BEGLEITSCHUTZ", sec.cmd_escort, "abfahrt_schutz"]]:
			var br: Rect2 = pair[0]
			f.draw_rect(br, Color(0.99, 0.93, 0.90))
			f.draw_rect(br, OperationsFile.RED, false, 2.0)
			f.txt(f.font_head, br.position + Vector2(0, 18), String(pair[1]), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 14, OperationsFile.RED)
			f.spot(String(pair[3]), br, {cmd = pair[2], label = "Kolonne abfertigen" if pair[3] == "abfahrt" else "Kolonne abfertigen, Begleitschutz beim Einsatzleiter anfordern",
				hint = "Enter / A: Kolonne fährt ab (Depot → Ziel) – Stempel bestätigt"})
		yy += 34.0
	elif holder:
		f.txt(f.font_type, Vector2(x, yy + 12), "Keine freie Kolonne oder nichts zu laden.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, OperationsFile.RED)
		yy += 18.0
	return yy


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
	f.txt(f.font_type, Vector2(r.position.x + 2, r.position.y + 10), "100 %", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.INK_SOFT)
	f.txt(f.font_type, Vector2(r.position.x + 2, r.end.y - 3), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, OperationsFile.INK_SOFT)
	var series: Array = sec.get("series", [])
	var span := float(sec.get("span_s", 0.0))
	var ly := r.end.y + 14.0
	if series.is_empty() or (series[0].values as PackedFloat32Array).size() < 2:
		f.txt(f.font_type, Vector2(r.position.x + 30, r.position.y + h * 0.5), "Aufzeichnung läuft – alle 30 s ein Wert",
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
		f.txt(f.font_type, Vector2(lx + 18, ly), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, OperationsFile.INK)
		lx += f.font_type.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 34.0
		if lx > x + w - 120.0:
			lx = x
			ly += 14.0
	f.txt(f.font_type, Vector2(r.position.x, r.end.y + 28 + (ly - r.end.y - 14.0)), "− %d min" % roundi(span / 60.0) if span > 0.0 else "",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, OperationsFile.INK_SOFT)
	f.txt(f.font_type, Vector2(r.position.x, r.end.y + 28 + (ly - r.end.y - 14.0)), "jetzt", HORIZONTAL_ALIGNMENT_RIGHT, r.size.x, 10, OperationsFile.INK_SOFT)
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
	f.txt(f.font_type, box.position + Vector2(6, 14), String(sec.get("depot", "Depot")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 11, OperationsFile.INK)
	f.txt(f.font_type, box.position + Vector2(6, 28), "freie Kolonnen", HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 10, OperationsFile.INK)
	for k in free.size():
		_pennant(f, box.position + Vector2(14 + (k % 4) * 20, 44 + (k / 4) * 26), int(free[k]), false, false)
	if free.is_empty():
		f.txt(f.font_type, box.position + Vector2(6, 52), "alle unterwegs", HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 8, 10, OperationsFile.INK_SOFT)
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
		f.txt(f.font_type, Vector2(x1 + 10, ry + 4), String(row.name), HORIZONTAL_ALIGNMENT_LEFT, 118, 12, OperationsFile.INK)
		if String(row.get("note", "")) != "":
			f.txt(f.font_type, Vector2(x1 + 10, ry + 16), String(row.note), HORIZONTAL_ALIGNMENT_LEFT, 118, 10, OperationsFile.INK_SOFT)
		if not (row.get("on_drop", {}) as Dictionary).is_empty():
			f.spot("strecke:%d" % int(row.store_id), line_r, {on_drop = row.on_drop, label = "Fahrplan: Kolonne Depot → %s" % row.name})
		for fl in row.flags:
			var px := lerpf(x0, x1, float(fl.frac))
			var top := Vector2(px, ry - 4)
			_pennant(f, top, int(fl.number), bool(fl.back), bool(fl.halted))
			var info := ("H" if bool(fl.halted) else ("%d min" % int(fl.eta_min) if int(fl.eta_min) >= 0 and not bool(fl.back) else ("zurück" if bool(fl.back) else "")))
			f.txt(f.font_type, Vector2(px - 30, ry + 15), info, HORIZONTAL_ALIGNMENT_CENTER, 60, 10, OperationsFile.INK)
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
	f.txt(f.font_type, foot - Vector2(-dx * 0.35 + 4, hgt - 8), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1))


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
		f.txt(f.font_head, r.position + Vector2(6, 17), "%d." % int(c.rank), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, OperationsFile.INK)
		f.txt(f.font_type, r.position + Vector2(26, 17), String(c.name), HORIZONTAL_ALIGNMENT_LEFT, cw - 30, 11, OperationsFile.INK)
		if c.has("carry"):
			f.spot("prio:%d" % int(c.store_id), r, {carry = c.carry, on_drop = c.on_drop, label = String(c.label)})
	var note := "gesteckt" if bool(sec.get("set", false)) else "Vorgabe (Benzin vor Munition vor Flak vor Bauholz)"
	f.txt(f.font_type, Vector2(x, y + 62), note, HORIZONTAL_ALIGNMENT_LEFT, w, 11, OperationsFile.INK_SOFT)
	return y + 68.0
