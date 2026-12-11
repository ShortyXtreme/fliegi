class_name NationEconomy
extends RefCounted
## M4 (Paket W1, docs/m4_vertrag.md §3.1): Wirtschaft einer Nation: Gebäude (nach Id sortiert),
## Lager, Flugzeug-Kontingent, Forschung, Kriegskraft. tick() läuft im SimClock (Phase
## PRODUCTION) und ist deterministisch (feste Reihenfolge, kein randf, keine Uhrzeit).
## Lager sind die M3-Klassen (FuelDepot, AmmoBunker) bzw. GoodsStore.
##
## Ein Schritt (1 s Partiezeit):
##  1. Werksverkehr (abstrakt, EconomyRules.feeds): Ausgangspuffer -> Eingang des Abnehmers
##     (Sägewerk, Raffinerie) bzw. ins Depot. Zerstörter Absender/Abnehmer = kein Verkehr.
##  2. Produktion je Gebäude in Id-Reihenfolge: Rezept/60 × Tempo × Zustand (output_mul) ×
##     Sonderschicht × Forschung; begrenzt durch Eingang (input_missing) und Platz im Ausgang
##     (output_full). Genau ein Engpass-Grund je Gebäude (bottleneck()).
##  3. Institut -> Research.add_points, Flugzeugwerk -> AircraftPool.add_built (ganze Maschinen;
##     sie warten als Ware AIRCRAFT im Werk auf den Tieflader).
##  4. stock_changed nur beim Wechsel einer Füllstandsstufe (EconomyRules.stock_event_step).
## Mengen-Erhalt: Waren bewegen sich nur über Goods.take()/put(); Zähler produced/consumed/burned
## erlauben die Bilanz total_goods() = Start + produziert − verbraucht − verbrannt.

var nation_id: int = Nations.NONE
var structures: Array[Structure] = []
## Lager je Gebäude-Id: Structure.id -> FuelSource | AmmoStore | GoodsStore.
var stores := {}
var aircraft: AircraftPool
var research := Research.new()
## Letzte Kriegskraft und Höchstwert (Kapitulationsuhr in MatchDirector).
var war_power := 0.0
var war_power_peak := 0.0
## Waren mit Gewicht für den Lager-Anteil der Kriegskraft (Lager am Platz + Depot).
var key_goods: Array[StringName] = [Goods.AVGAS, Goods.AMMO_792, Goods.BOMB50, Goods.TIMBER]
var rules: EconomyRules = null
## Sonderschicht: Structure.id -> Startzeit (Partie-s).
var shifts := {}
## Nachschub-Vorgaben (SET_MIN_STOCK, SET_STORE_PRIORITY): store_id -> {ware: menge}, Rangfolge.
var min_stock := {}
var store_priority: Array[int] = []
## Bilanz je Ware (Mengen-Erhalt, Balance-Skript).
var produced := {}
var consumed := {}
var burned := {}
## Aktuelle Partie-s (vom letzten tick, für Sonderschicht ohne SimClock).
var now_s := 0.0
## Werksverkehr: Absender-Id -> Abnehmer-Id (aufgelöst bei add_structure) und
## [[Absender, Abnehmer, Waren]] in Id-Reihenfolge.
var _feed := {}
var _feed_plan: Array = []
## Gebäude mit Rezept (Id-Reihenfolge); Lager produzieren nicht.
var _producers: Array[Structure] = []
## Lagerstufen nur alle n Schritte prüfen (deterministisch, spart Rechenzeit).
const STOCK_EVENT_EVERY := 5
## Rezept-Cache je Gebäude: [schlüssel, [[ware, je_s]…] Eingang, [[ware, je_s]…] Ausgang].
var _recipes := {}
var _aircraft_reported := 0
var _stock_bucket := {}


func _init(nation := Nations.NONE) -> void:
	nation_id = nation
	aircraft = AircraftPool.new(nation)
	research.nation_id = nation


func get_rules() -> EconomyRules:
	if rules == null:
		rules = EconomyRules.load_default()
	return rules


func add_structure(s: Structure) -> void:
	structures.append(s)
	structures.sort_custom(func(a: Structure, b: Structure) -> bool: return a.id < b.id)
	if s.def != null and s.mode == &"" and not s.def.modes.is_empty():
		s.mode = s.def.modes[0].get("id", &"")
	_resolve_feeds()


func structure(id: int) -> Structure:
	for s in structures:
		if s.id == id:
			return s
	return null


func structures_of(def_id: StringName) -> Array[Structure]:
	var out: Array[Structure] = []
	for s in structures:
		if s.def != null and s.def.id == def_id:
			out.append(s)
	return out


## Erstes Gebäude dieses Typs (Id-Reihenfolge) bzw. null.
func first_of(def_id: StringName) -> Structure:
	var a := structures_of(def_id)
	return a[0] if not a.is_empty() else null


func set_store(structure_id: int, store: Object) -> void:
	stores[structure_id] = store


func store(structure_id: int) -> Object:
	return stores.get(structure_id)


## Gesamtbestand einer Ware über alle Lager der Nation (Rollen-Tafeln, Kriegskraft, Tests).
func stock(good: StringName) -> float:
	var t := 0.0
	var keys := stores.keys()
	keys.sort()
	for k in keys:
		t += Goods.available(stores[k], good)
	return t


## Bestand inklusive Werkspuffer (Mengen-Erhalt). Kolonnen/Wracks rechnet ConvoyService.
func total_goods(good: StringName) -> float:
	var t := stock(good)
	for s in structures:
		if s.input_store != null:
			t += s.input_store.available(good)
		if s.output_store != null and not stores.has(s.id):
			t += Goods.available(s.output_store, good)
	return t


## Kapazität einer Ware in einem Lager (INF = unbegrenzt, 0 = passt nicht).
static func capacity_of(st: Object, good: StringName) -> float:
	if st is GoodsStore:
		return (st as GoodsStore).capacity(good)
	if st is FuelSource and Goods.FUELS.has(good):
		return (st as FuelSource).capacity(good)
	if st is AmmoBunker and Goods.AMMO.has(good):
		return (st as AmmoBunker).capacity(good)
	return 0.0


## Platz für eine Ware in einem Lager.
static func space_of(st: Object, good: StringName) -> float:
	var c := capacity_of(st, good)
	return maxf(c - Goods.available(st, good), 0.0) if c < INF else INF


## Lager-Anteil für die Kriegskraft je Schritt: höchstens alle STOCK_EVENT_EVERY Schritte neu
## gerechnet (Lager ändern sich langsam; der Industrie-Anteil bleibt sofort, siehe WarPower).
var _fill_cache := -1.0
var _fill_cache_s := -1.0e9


func stock_fill_cached() -> float:
	if _fill_cache < 0.0 or now_s - _fill_cache_s >= STOCK_EVENT_EVERY or now_s < _fill_cache_s:
		_fill_cache = stock_fill_fraction()
		_fill_cache_s = now_s
	return _fill_cache


## Mittlerer Füllstand der Schlüsselwaren (0..1) über alle Lager mit endlicher Kapazität.
func stock_fill_fraction() -> float:
	var n := 0
	var f := 0.0
	var keys := stores.keys()
	keys.sort()
	for k in keys:
		var st: Object = stores[k]
		var s := structure(k)
		if s != null and s.state == Structure.State.DESTROYED:
			continue
		for g in key_goods:
			var c := capacity_of(st, g)
			if c > 0.0 and c < INF:
				f += clampf(Goods.available(st, g) / c, 0.0, 1.0)
				n += 1
	return f / n if n > 0 else 0.0


## Genau ein Engpass-Grund (EconomyEvents.STALL_REASONS) für ein Gebäude.
## Reihenfolge: destroyed > damaged > no_crew > output_full > input_missing > ok.
func bottleneck(structure_id: int) -> StringName:
	var s := structure(structure_id)
	if s == null:
		return &"ok"
	if s.state == Structure.State.DESTROYED:
		return &"destroyed"
	if s.state == Structure.State.DAMAGED:
		return &"damaged"
	return s.stall_reason


# --- Befehle (über RoleService-Handler in Economy) -----------------------------------------

## Sonderschicht starten (L4). Nur Werke mit Rezept, nicht in der Abklingzeit.
func start_shift(structure_id: int) -> bool:
	var s := structure(structure_id)
	if not Authority.is_server() or s == null or s.def == null or s.def.category != StructureDef.Category.PRODUCTION:
		return false
	if shifts.has(structure_id) and now_s - float(shifts[structure_id]) < get_rules().shift_cooldown_s:
		return false
	shifts[structure_id] = now_s
	return true


## Faktor der Sonderschicht zur Zeit t (1 ohne Schicht).
func shift_mul(structure_id: int, t: float = -1.0) -> float:
	if not shifts.has(structure_id):
		return 1.0
	var r := get_rules()
	var dt := (now_s if t < 0.0 else t) - float(shifts[structure_id])
	if dt < 0.0:
		return 1.0
	if dt < r.shift_boost_s:
		return 1.0 + r.shift_boost
	if dt < r.shift_boost_s + r.shift_penalty_s:
		return 1.0 - r.shift_penalty
	return 1.0


## Betriebsart umstellen (Munitionsfabrik).
func set_mode(structure_id: int, mode: StringName) -> bool:
	var s := structure(structure_id)
	if not Authority.is_server() or s == null or s.def == null:
		return false
	for m in s.def.modes:
		if m.get("id", &"") == mode:
			s.mode = mode
			return true
	return false


func set_min_stock(store_id: int, good: StringName, amount: float) -> bool:
	if not Authority.is_server() or not stores.has(store_id) or not Goods.ALL.has(good) or amount < 0.0:
		return false
	if not min_stock.has(store_id):
		min_stock[store_id] = {}
	min_stock[store_id][good] = amount
	return true


func min_stock_of(store_id: int, good: StringName) -> float:
	return float((min_stock.get(store_id, {}) as Dictionary).get(good, 0.0))


func set_store_priority(ids: Array) -> bool:
	if not Authority.is_server():
		return false
	for i in ids:
		if not stores.has(int(i)):
			return false
	store_priority.assign(ids.map(func(x): return int(x)))
	return true


# --- Folgeschaden -----------------------------------------------------------------------------

## Zerstörtes Gebäude: Anteil destroyed_stock_loss des Inhalts (Lager und Werkspuffer) verbrennt.
func burn_contents(s: Structure) -> void:
	if not Authority.is_server() or s == null or s.def == null:
		return
	var frac := s.def.destroyed_stock_loss
	for st in [s.input_store, s.output_store]:
		if st == null:
			continue
		for g in Goods.ALL:
			var a := Goods.available(st, g)
			if a <= 0.0:
				continue
			var l := a * frac
			if st is AmmoStore:
				l = floorf(l)
			var got := Goods.take(st, g, l)
			if got > 0.0:
				_add(burned, g, got)
				EconomyEvents.bus().stock_changed.emit(nation_id, s.id, g)


# --- Schritt ------------------------------------------------------------------------------------

## Ein Wirtschaftsschritt (1 s Partiezeit) im SimClock.
func tick(step_index: int) -> void:
	if not Authority.is_server():
		return
	step_raw(step_index)


## Schritt ohne Autoritätsprüfung (Economy.tick prüft einmal für alle Nationen).
func step_raw(step_index: int) -> void:
	now_s = float(step_index)
	var tm := MatchRules.tempo_mul()
	_factory_traffic()
	for s in _producers:
		_produce(s, tm)
	_report_aircraft()
	if step_index % STOCK_EVENT_EVERY == 0:
		_emit_stock_events()


func _factory_traffic() -> void:
	for fp in _feed_plan:
		var src: Structure = fp[0]
		var t: Structure = fp[1]
		if src.output_store == null or src.state == Structure.State.DESTROYED or t.state == Structure.State.DESTROYED:
			continue
		var dst: Object = t.input_store if t.input_store != null else t.output_store
		if dst == null:
			continue
		var so: GoodsStore = src.output_store as GoodsStore
		for g in fp[2]:
			var a: float = so.available(g) if so != null else Goods.available(src.output_store, g)
			if a <= 0.0:
				continue
			var room := (dst as GoodsStore).space(g) if dst is GoodsStore else space_of(dst, g)
			if room <= 0.0:
				continue
			var mv := minf(a, room)
			if dst is AmmoStore:
				mv = floorf(mv)
			if so != null and dst is GoodsStore:
				(dst as GoodsStore).put_raw(g, so.take_raw(g, mv))
				continue
			var got := Goods.take(src.output_store, g, mv)
			var acc := Goods.put(dst, g, got)
			if acc < got:
				Goods.put(src.output_store, g, got - acc)


## Rezept je Sekunde (ohne Zustand/Tempo/Schicht) für Betriebsart und Forschungsstand, gecacht.
func _recipe(s: Structure) -> Array:
	var nd := research.done.size()
	var c: Array = _recipes.get(s.id, [])
	if not c.is_empty() and c[0] == s.mode and c[3] == nd:
		return c
	var ins := []
	var outs := []
	var di: Dictionary = s.def.input_of(s.mode)
	var do_: Dictionary = s.def.output_of(s.mode)
	for g in _sorted(di):
		if float(di[g]) > 0.0:
			ins.append([g, float(di[g]) / 60.0])
	for g in _sorted(do_):
		var m := float(do_[g]) / 60.0 * research.mul(s.def.id, StringName("output." + String(g))) \
			* research.mul(s.def.id, &"output")
		if m > 0.0:
			outs.append([g, m])
	c = [s.mode, ins, outs, nd]
	_recipes[s.id] = c
	return c


func _produce(s: Structure, tm: float) -> void:
	if s.def == null:
		return
	var rc := _recipe(s)
	var ins: Array = rc[1]
	var outs: Array = rc[2]
	if outs.is_empty():
		_set_reason(s, &"ok")
		return
	var f := s.output_mul() * tm * shift_mul(s.id)
	var lim_in := 1.0
	var lim_out := 1.0
	var has_research := false
	var so: GoodsStore = s.output_store as GoodsStore
	if f > 0.0:
		for e in ins:
			var n: float = e[1] * f
			var av := s.input_store.available(e[0]) if s.input_store != null else 0.0
			lim_in = minf(lim_in, av / n)
		for e in outs:
			if e[0] == Goods.RESEARCH:
				has_research = true
				continue
			var sp: float = so.space(e[0]) if so != null else (space_of(s.output_store, e[0]) if s.output_store != null else 0.0)
			lim_out = minf(lim_out, sp / (e[1] * f))
	else:
		for e in outs:
			has_research = has_research or e[0] == Goods.RESEARCH
	var k := clampf(minf(lim_in, lim_out), 0.0, 1.0) * f if f > 0.0 else 0.0
	if k > 0.0:
		for e in ins:
			_add(consumed, e[0], s.input_store.take_raw(e[0], e[1] * k))
		for e in outs:
			var amt: float = e[1] * k
			if e[0] == Goods.RESEARCH:
				research.add_points_raw(amt)
				_add(produced, e[0], amt)
				continue
			_add(produced, e[0], so.put_raw(e[0], amt) if so != null else Goods.put(s.output_store, e[0], amt))
	var reason := &"ok"
	if s.state == Structure.State.DESTROYED:
		reason = &"destroyed"
	elif s.state == Structure.State.DAMAGED:
		reason = &"damaged"
	elif lim_out < 1.0 - 1e-6:
		reason = &"output_full"
	elif lim_in < 1.0 - 1e-6:
		reason = &"input_missing"
	elif has_research and research.current == &"":
		reason = &"research_idle"
	_set_reason(s, reason)


func _set_reason(s: Structure, reason: StringName) -> void:
	if s.stall_reason != reason:
		s.stall_reason = reason
		EconomyEvents.bus().production_stalled.emit(s.id, reason)


## Ganze fertige Maschinen an das Kontingent melden (in_transit bis der Tieflader liefert).
func _report_aircraft() -> void:
	var n := int(floor(float(produced.get(Goods.AIRCRAFT, 0.0)) + 1e-6))
	if n > _aircraft_reported:
		aircraft.add_built(n - _aircraft_reported)
		_aircraft_reported = n


func _emit_stock_events() -> void:
	var step := maxf(get_rules().stock_event_step, 1e-3)
	var keys := stores.keys()
	keys.sort()
	for k in keys:
		var st: Object = stores[k]
		if not _stock_bucket.has(k):
			var init := {}
			for g in Goods.ALL:
				var c0 := capacity_of(st, g)
				if c0 > 0.0:
					init[g] = _bucket(Goods.available(st, g), c0, step)
			_stock_bucket[k] = init
			continue
		var bk: Dictionary = _stock_bucket[k]
		var gs: GoodsStore = st as GoodsStore
		for g in bk:
			var b := _bucket(gs.available(g), gs.capacity(g), step) if gs != null \
				else _bucket(Goods.available(st, g), capacity_of(st, g), step)
			if int(bk[g]) != b:
				bk[g] = b
				EconomyEvents.bus().stock_changed.emit(nation_id, k, g)


static func _bucket(a: float, c: float, step: float) -> int:
	return int(floor(a / c / step + 1e-9)) if c < INF else int(floor(log(1.0 + a) * 4.0))


func _resolve_feeds() -> void:
	_feed.clear()
	var feeds: Dictionary = get_rules().feeds
	for s in structures:
		if s.def == null or not feeds.has(s.def.id):
			continue
		var best: Structure = null
		var bd := INF
		for t in structures_of(feeds[s.def.id]):
			var d := t.position.distance_squared_to(s.position)
			if d < bd:
				bd = d
				best = t
		if best != null:
			_feed[s.id] = best.id
	_producers.clear()
	for s in structures:
		if s.def != null and (not s.def.outputs.is_empty() or not s.def.modes.is_empty()):
			_producers.append(s)
	_feed_plan.clear()
	for s in structures:
		if not _feed.has(s.id):
			continue
		var gs := []
		var caps: Dictionary = s.def.output_buffer
		for g in Goods.ALL:
			if caps.has(g):
				gs.append(g)
		_feed_plan.append([s, structure(_feed[s.id]), gs])


## Abnehmer im Werksverkehr (0 = keiner).
func feed_target(structure_id: int) -> int:
	return int(_feed.get(structure_id, 0))


static func _sorted(d: Dictionary) -> Array:
	var ks := d.keys()
	ks.sort_custom(func(a, b) -> bool: return Goods.ALL.find(a) < Goods.ALL.find(b))
	return ks


static func _add(d: Dictionary, g: StringName, v: float) -> void:
	d[g] = float(d.get(g, 0.0)) + v


func to_array() -> Array:
	var a := [nation_id, war_power, war_power_peak]
	for s in structures:
		a.append(s.to_array())
	a.append(aircraft.to_array())
	a.append(research.to_array())
	var keys := stores.keys()
	keys.sort()
	for k in keys:
		var st: Object = stores[k]
		var row := [k]
		for g in Goods.ALL:
			row.append(snappedf(Goods.available(st, g), 0.001))
		a.append(row)
	return a
