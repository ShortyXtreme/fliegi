class_name IntelService
extends Node
## M4 (Paket 0b, docs/m4_vertrag.md §3.8; Inhalt Strang R, Paket R1): Entdeckung und Alterung.
## Hält je Nation ein Intel. Quellen (Source): Sichtmeldung beim Überflug (Pilot, Mensch oder
## KI: ≤ SIGHT_RANGE_M und ≤ SIGHT_MAX_AGL über Grund), Beobachtungsposten (Flugzeuge bis 8 km
## -> Plots), Aufklärungsflug, Kolonnenverfolgung, Startwissen (TerrainData.sites[].known_at_start).
## Die Wahrheit (Zustand) liest nur dieser Dienst aus GroundTargetRegistry/Structure; alle
## anderen bekommen nur das Intel. Nur der Server meldet. Läuft im SimClock (Phase INTEL).
##
## R1 (PO 05.12.: Startwissen nur grobe Richtung, auch für die KI):
##  * seed_start() legt je Nation einen groben Gebietshinweis über den Gegner an (hints(): Kreis um
##    das ungefähre Feindgebiet, Mitte unscharf) – keine Standorte. Dazu nur, was in
##    known_at_start steht (in den Kartendaten leer).
##  * tick(): alle Flugzeuge melden, was sie sehen (Bodenziele ≤ 3 km bei ≤ 1.500 m über Grund,
##    Sichtweite × Sichtbarkeit des Ziels, Wald-Halt ×0,3; Feindflugzeuge ≤ 5 km als Plot),
##    Aufklärungsflüge (Sortie RECON_FLIGHT) melden zusätzlich den Füllstand („Fotos“),
##    Beobachtungsposten (post_slot) sehen Flugzeuge bis 8 km und melden nach 20–40 s mit
##    unscharfer Anzahl (±50 %), 3 Höhenbändern und „kreist“; Kolonnenverfolgung: ein gesehener
##    Lkw verrät grob sein Ziel- bzw. Ladelager (Standort ohne Zustand). Bodentreffer frischen
##    beim Angreifer den Zustand auf. Plots verfallen nach PLOT_MAX_AGE_S, Lkw-Meldungen nach
##    TRUCK_FORGET_S; Gebäude bleiben bekannt, ihr Zustand altert (IntelRecord.state_age_s).
##  * Abdeckung: je Nation ein 2-km-Raster „wann zuletzt aus der Luft gesehen“ (Karte, Suche der KI).
## Flugzeuge kommen über observer_provider (Standard: aircraft_observers(), liest die Flugzeug-
## Knoten in absoluten Koordinaten). Tests setzen eigene Beobachter.

enum Source { START, PILOT_SIGHT, POST, RECON_FLIGHT, CONVOY_TRACE, PRISONER, RADIO_INTERCEPT }
const SOURCE_NAMES := ["Startwissen", "Sichtmeldung", "Posten", "Aufklärung", "Kolonnenspur", "Gefangener", "Funkhorchdienst"]

## Sichtmeldung beim Überflug (plan_m4 §4.3 Paket 14).
const SIGHT_RANGE_M := 3000.0
const SIGHT_MAX_AGL := 1500.0
## Beobachtungsposten: Flugzeuge bis 8 km, Meldung nach 20–40 s, Anzahl ±50 %.
const POST_RANGE_M := 8000.0
const POST_DELAY_S := Vector2(20.0, 40.0)
## Posten fassen alle POST_SWEEP_S zusammen; derselbe Verband wird höchstens alle POST_REPEAT_S gemeldet.
const POST_SWEEP_S := 5
const POST_REPEAT_S := 30.0
## M4.2 (Vertrag §10 R1 Nr. 3: „Posten nicht zerstörbar“): Posten sind weiche Bodenziele (Art CREW,
## Sandsack-Stellung) – 12 MG-Treffer oder eine Bombe in der Nähe setzen sie außer Gefecht; danach
## meldet der Posten nichts mehr, bis nach POST_REMAN_S eine neue Mannschaft da ist.
const POST_HP := 120.0
const POST_REMAN_S := 600.0
const POST_HALF := Vector3(2.5, 1.2, 2.5)
const POST_VISIBILITY := 0.5
## Flugzeuge in diesem Abstand bilden einen Verband (ein Plot).
const GROUP_RADIUS_M := 2000.0
## Pilot sieht Feindflugzeuge (Plot, sofort).
const AIR_SIGHT_M := 5000.0
## Plot gilt als derselbe Verband (Aktualisierung statt neuer Plot).
const PLOT_MERGE_M := 3000.0
const PLOT_MERGE_S := 90.0
const PLOT_MAX_AGE_S := 240.0
## Lkw/Kolonnen-Meldungen verfallen (die Kolonne ist längst weiter).
const TRUCK_FORGET_S := 900.0
## Füllstand sieht ein Pilot nur tief und nah (Fässer, Stapel); Aufklärungsflug immer.
const STOCK_SIGHT_AGL := 600.0
const STOCK_SIGHT_M := 1500.0
## Abdeckungsraster (m) und grobe Feindgebiets-Hinweise.
const COVER_CELL_M := 2000.0
const HINT_PAD_M := 3000.0
const HINT_JITTER := 0.35
## Kreisen: aufsummierte Kursänderung (Grad, abklingend) über dieser Schwelle.
const CIRCLE_DEG := 90.0
const TURN_DECAY := 0.97

static var current: IntelService = null

var intel_by_nation: Array[Intel] = []
## Beobachter je Schritt: Callable() -> Array[{id, nation, pos (absolut), vel, agl, recon: bool}].
var observer_provider: Callable = Callable()
## Je Nation: Gebietshinweise [{target_nation, center, radius, label}] (Startwissen „grobe Richtung“).
var _hints: Array = []
## Je Nation: Vector2i (Rasterzelle) -> zuletzt gesehen (s).
var _cover: Array = []
## Posten-Meldungen unterwegs: [{nation, due_s, plot: Plot, members: PackedInt64Array}]
var _pending: Array = []
## Je Nation: Flugzeug-Id -> zuletzt gemeldet (s) bzw. gerade unterwegs.
var _post_last: Array = []
## M4.2: Posten als Bodenziel: Ziel-Id -> {site: StringName, nation, hp, down_s (−1 = besetzt)}.
var posts := {}
var _posts_registered := false
## Flugzeug-Id -> [letzter Kurs (Grad), aufsummierte Drehung]
var _turn := {}
var _rngs: Array[RandomNumberGenerator] = []
var _economy: Economy = null
var _bus_connected := false


func _init() -> void:
	for n in Nations.COUNT:
		intel_by_nation.append(Intel.new(n))
		_hints.append([])
		_cover.append({})
		_post_last.append({})
		_rngs.append(null)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func intel(nation: int) -> Intel:
	return intel_by_nation[nation] if nation >= 0 and nation < intel_by_nation.size() else null


func _rng(nation: int) -> RandomNumberGenerator:
	if _rngs[nation] == null:
		_rngs[nation] = SimRng.make(&"intel", nation)
	return _rngs[nation]


## Kennt nation die Entität? Eigene immer; fremde nur nach Entdeckung.
func knows(nation: int, entity_id: int) -> bool:
	var reg := GroundTargetRegistry.current
	if reg != null:
		var t := reg.get_target(entity_id)
		if t != null and t.nation == nation:
			return true
	var i := intel(nation)
	return i != null and i.knows(entity_id)


## Sichtweite für ein Bodenziel aus Höhe über Grund (m). 0 = zu hoch.
static func sight_range(agl_m: float, visibility := 1.0) -> float:
	if agl_m > SIGHT_MAX_AGL:
		return 0.0
	return SIGHT_RANGE_M * clampf(visibility, 0.0, 2.0)


## Beobachter der Nation sieht vom Punkt pos (agl = Höhe über Grund) aus. Neue und aufgefrischte
## fremde Bodenziele gehen ins Intel (mit Zustand, wenn Structure). Rückgabe: neu entdeckte Ids.
func observe(nation: int, pos: Vector3, agl_m: float, source: int = Source.PILOT_SIGHT,
		quality := 1.0) -> PackedInt64Array:
	return observe_ex(nation, pos, agl_m, source, quality, false)


## R1: wie observe(); with_stock = Füllstand mit melden (Aufklärungsflug; Pilot nur tief und nah).
func observe_ex(nation: int, pos: Vector3, agl_m: float, source: int, quality: float,
		with_stock: bool) -> PackedInt64Array:
	var found := PackedInt64Array()
	var reg := GroundTargetRegistry.current
	var i := intel(nation)
	if not Authority.is_server() or reg == null or i == null:
		return found
	var r_max := sight_range(agl_m, 2.0)
	if r_max <= 0.0:
		return found
	var now := SimClock.now_s()
	_mark_cover(nation, pos, sight_range(agl_m), now)
	for id in reg.query_radius(pos, r_max):
		var t := reg.get_target(id)
		if t.nation == nation or t.nation < 0 or not t.enabled:
			continue
		var d := Vector2(t.position.x - pos.x, t.position.z - pos.z).length()
		if d > sight_range(agl_m, t.visibility):
			continue
		var st := -1
		var type: StringName = &""
		var stock: int = IntelRecord.Stock.UNKNOWN
		if t.owner is Structure:
			var s := t.owner as Structure
			st = s.state
			type = s.def.id if s.def != null else &""
			if with_stock or (agl_m <= STOCK_SIGHT_AGL and d <= STOCK_SIGHT_M):
				stock = stock_class(s)
		elif t.kind == DamageEvent.TargetKind.TRUCK:
			type = &"truck"
		elif posts.has(id):
			type = &"post"
		if i.report(id, t.kind, t.nation, type, t.position, source, quality, now, st, stock):
			found.append(id)
			EconomyEvents.bus().entity_discovered.emit(nation, id, source)
		else:
			EconomyEvents.bus().intel_updated.emit(nation, id, source)
		if t.kind == DamageEvent.TargetKind.TRUCK:
			_trace_convoy(nation, id, now)
	return found


## Grober Füllstand eines Lagers bzw. Werks (Wahrheit, nur dieser Dienst liest sie).
func stock_class(s: Structure) -> int:
	var eco := _eco()
	if eco == null or s == null:
		return IntelRecord.Stock.UNKNOWN
	var st: Object = eco.nation(s.nation_id).store(s.id) if eco.nation(s.nation_id) != null else null
	if st == null:
		st = s.output_store
	if st == null:
		return IntelRecord.Stock.UNKNOWN
	var sum := 0.0
	var n := 0
	for g in Goods.ALL:
		var cap := NationEconomy.capacity_of(st, g)
		if cap <= 0.0 or cap == INF:
			continue
		sum += clampf(Goods.available(st, g) / cap, 0.0, 1.0)
		n += 1
	if n == 0:
		return IntelRecord.Stock.UNKNOWN
	var f := sum / n
	if f <= 0.02:
		return IntelRecord.Stock.EMPTY
	if f < 0.3:
		return IntelRecord.Stock.LOW
	return IntelRecord.Stock.GOOD if f < 0.8 else IntelRecord.Stock.FULL


func _eco() -> Economy:
	return _economy if _economy != null and is_instance_valid(_economy) else Economy.current


## Kolonnenverfolgung: ein gesehener Lkw verrät grob, wohin bzw. woher er fährt (Standort, kein
## Zustand, Güte 0,5). Gilt nur für Lager/Werke, die die Nation noch nicht kennt.
func _trace_convoy(nation: int, truck_id: int, now: float) -> void:
	var cs := ConvoyService.current
	var eco := _eco()
	var reg := GroundTargetRegistry.current
	if cs == null or eco == null or reg == null:
		return
	var c := cs.convoy_of_truck(truck_id)
	if c == null:
		return
	var i := intel(nation)
	for sid in [c.to_store, c.from_store]:
		if sid == 0 or i.knows(sid):
			continue
		var s := eco.structure(sid)
		var t := reg.get_target(sid)
		if s == null or t == null:
			continue
		if i.report(sid, t.kind, s.nation_id, s.def.id if s.def != null else &"", s.position,
				Source.CONVOY_TRACE, 0.5, now):
			EconomyEvents.bus().entity_discovered.emit(nation, sid, Source.CONVOY_TRACE)


## Startwissen (PO 05.12.: nur grobe Richtung). Je Nation ein Gebietshinweis je Feindnation (Kreis um
## die feindlichen Standorte, Mitte unscharf aus SimRng) und nur die Standorte aus known_at_start.
func seed_start(terrain: TerrainData) -> void:
	if not Authority.is_server():
		return
	var src: Array = []
	if terrain != null and not terrain.sites.is_empty():
		src = terrain.sites
	elif _eco() != null:
		src = _eco().sites
	var now := SimClock.now_s()
	for n in Nations.COUNT:
		_hints[n] = []
		for m in Nations.COUNT:
			if m == n or not Nations.is_hostile(n, m):
				continue
			var pts: Array[Vector3] = []
			for s in src:
				if int(s.get("nation", -1)) == m and s.get("type", &"") != &"ford":
					pts.append(s.get("pos", Vector3.ZERO))
			if pts.is_empty():
				continue
			var c := Vector3.ZERO
			for p in pts:
				c += p
			c /= pts.size()
			var r := 0.0
			for p in pts:
				r = maxf(r, Vector2(p.x - c.x, p.z - c.z).length())
			r += HINT_PAD_M
			var rng := SimRng.make(&"intel_hint", n, m)
			var ang := rng.randf() * TAU
			var off := rng.randf_range(0.15, HINT_JITTER) * r
			var center := c + Vector3(cos(ang) * off, 0.0, sin(ang) * off)
			_hints[n].append({target_nation = m, center = Vector3(center.x, 0.0, center.z), radius = r + off,
				label = "Feindgebiet %s (vermutet)" % Nations.display_name(m)})
		# Ausnahmen aus den Kartendaten (Standort ohne Zustand).
		var reg := GroundTargetRegistry.current
		for s in src:
			if not (s.get("known_at_start", []) as Array).has(n) or _eco() == null:
				continue
			var st := _eco().structure_at(StringName(s.get("id", &"")))
			if st == null or st.nation_id == n:
				continue
			var kind := reg.get_target(st.id).kind if reg != null and reg.get_target(st.id) != null \
				else DamageEvent.TargetKind.STRUCTURE
			if intel(n).report(st.id, kind, st.nation_id, st.def.id if st.def != null else &"", st.position,
					Source.START, 0.6, now):
				EconomyEvents.bus().entity_discovered.emit(n, st.id, Source.START)


## Gebietshinweise einer Nation (grobe Richtung, Startwissen).
func hints(nation: int) -> Array:
	return _hints[nation] if nation >= 0 and nation < _hints.size() else []


## Wirtschaft und Uhr anhängen (Phase INTEL) und auf Bodentreffer hören.
func setup(eco: Economy, clock: SimClock = null) -> void:
	_economy = eco
	if clock != null:
		clock.register(SimClock.Phase.INTEL, Nations.NONE, 0, tick)
	var bus := EconomyEvents.bus()
	if not bus.damage_applied.is_connected(_on_damage):
		bus.damage_applied.connect(_on_damage)


## Treffer auf ein feindliches Bodenziel: Der Angreifer sieht die Wirkung (Zustand frisch).
func _on_damage(ev: DamageEvent) -> void:
	if ev == null or not Authority.is_server() or not Nations.is_valid(ev.attacker_nation):
		return
	var reg := GroundTargetRegistry.current
	var t := reg.get_target(ev.target_id) if reg != null else null
	if t == null or t.nation == ev.attacker_nation or t.nation < 0:
		return
	var st := -1
	var type: StringName = &""
	if t.owner is Structure:
		st = (t.owner as Structure).state
		type = (t.owner as Structure).def.id if (t.owner as Structure).def != null else &""
	elif t.kind == DamageEvent.TargetKind.TRUCK:
		type = &"truck"
	elif posts.has(ev.target_id):
		type = &"post"
		st = Structure.State.DESTROYED if float(posts[ev.target_id].down_s) >= 0.0 else Structure.State.DAMAGED
	var now := SimClock.now_s()
	if intel(ev.attacker_nation).report(ev.target_id, t.kind, t.nation, type, t.position, Source.PILOT_SIGHT, 0.9, now, st):
		EconomyEvents.bus().entity_discovered.emit(ev.attacker_nation, ev.target_id, Source.PILOT_SIGHT)
	else:
		EconomyEvents.bus().intel_updated.emit(ev.attacker_nation, ev.target_id, Source.PILOT_SIGHT)


## Ein Schritt (SimClock Phase INTEL): Sichtmeldungen aller Flugzeuge, Posten, Alterung.
func tick(step_index: int) -> void:
	if not Authority.is_server():
		return
	var now := float(step_index)
	if not _posts_registered:
		_register_posts()
	elif step_index % 10 == 0:
		_reman_posts(now)
	var obs: Array = observer_provider.call() if observer_provider.is_valid() else aircraft_observers()
	_track_turns(obs)
	for o in obs:
		var n := int(o.nation)
		if not Nations.is_valid(n):
			continue
		var p: Vector3 = o.pos
		var agl := float(o.agl)
		if agl > 15.0:
			var recon := bool(o.get("recon", false))
			observe_ex(n, p, agl, Source.RECON_FLIGHT if recon else Source.PILOT_SIGHT, 1.0 if recon else 0.7, recon)
			_air_sight(n, o, obs, now)
	if step_index % POST_SWEEP_S == 0:
		_post_sweep(obs, now)
	_deliver_pending(now)
	if step_index % 10 == 0:
		_age(now)


## Feindflugzeuge, die ein Pilot sieht (≤ 5 km): Plot sofort (Sichtmeldung, genaue Anzahl).
func _air_sight(n: int, o: Dictionary, obs: Array, now: float) -> void:
	var seen: Array = []
	for e in obs:
		if Nations.is_hostile(n, int(e.nation)) and (e.pos as Vector3).distance_to(o.pos) <= AIR_SIGHT_M:
			seen.append(e)
	if seen.is_empty():
		return
	for g in _groups(seen):
		var p := _plot_of(g, now, Source.PILOT_SIGHT)
		_merge_plot(n, p)


## Posten (post_slot) als Bodenziele anmelden (einmal, sobald Wirtschaft und Register da sind).
func _register_posts() -> void:
	var eco := _eco()
	var reg := GroundTargetRegistry.current
	if eco == null or reg == null:
		return
	_posts_registered = true
	for n in Nations.COUNT:
		for ps in eco.sites_of(&"post_slot", n):
			var pos: Vector3 = ps.get("pos", Vector3.ZERO)
			var t := reg.register_box(0, DamageEvent.TargetKind.CREW, n, GroundTargetRegistry.Armor.SOFT, pos,
				float(ps.get("yaw", 0.0)), POST_HALF)
			t.visibility = POST_VISIBILITY
			t.receiver = _on_post_hit.bind(t.id)
			posts[t.id] = {site = StringName(ps.id), nation = n, hp = POST_HP, down_s = -1.0}


func _on_post_hit(ev: DamageEvent, id: int) -> void:
	var p: Dictionary = posts.get(id, {})
	if p.is_empty() or float(p.down_s) >= 0.0:
		return
	ev.applied = minf(ev.amount, float(p.hp))
	p.hp = float(p.hp) - ev.applied
	if float(p.hp) <= 0.0:
		p.down_s = SimClock.now_s()
		if GroundTargetRegistry.current != null:
			GroundTargetRegistry.current.set_enabled(id, false)
		if RadioReports.current != null:
			RadioReports.current.post(int(p.nation), 7, &"post_lost", {}, 1)


func _reman_posts(now: float) -> void:
	for id in posts:
		var p: Dictionary = posts[id]
		if float(p.down_s) >= 0.0 and now - float(p.down_s) >= POST_REMAN_S:
			p.down_s = -1.0
			p.hp = POST_HP
			if GroundTargetRegistry.current != null:
				GroundTargetRegistry.current.set_enabled(id, true)


## Besetzte Posten einer Nation (Standorte wie Economy.sites_of; ohne Ziel-Anmeldung alle).
func manned_posts(n: int) -> Array:
	var eco := _eco()
	if eco == null:
		return []
	var all := eco.sites_of(&"post_slot", n)
	if posts.is_empty():
		return all
	var down := {}
	for id in posts:
		if int(posts[id].nation) == n and float(posts[id].down_s) >= 0.0:
			down[posts[id].site] = true
	return all.filter(func(ps): return not down.has(StringName(ps.id)))


## Posten: Feindflugzeuge ≤ 8 km um die eigenen post_slot-Standorte; Meldung nach 20–40 s.
func _post_sweep(obs: Array, now: float) -> void:
	var eco := _eco()
	if eco == null:
		return
	for n in Nations.COUNT:
		var posts := manned_posts(n)
		if posts.is_empty():
			continue
		var seen: Array = []
		for e in obs:
			if not Nations.is_hostile(n, int(e.nation)):
				continue
			for ps in posts:
				var pp: Vector3 = ps.get("pos", Vector3.ZERO)
				if Vector2(pp.x - e.pos.x, pp.z - e.pos.z).length() <= POST_RANGE_M:
					seen.append(e)
					break
		var last: Dictionary = _post_last[n]
		for g in _groups(seen):
			var due := false
			for e in g:
				if now - float(last.get(int(e.id), -1.0e9)) >= POST_REPEAT_S:
					due = true
			if not due:
				continue
			var p := _plot_of(g, now, Source.POST)
			_fuzz(p, g.size(), _rng(n))
			var members := PackedInt64Array()
			for e in g:
				members.append(int(e.id))
				last[int(e.id)] = now
			_pending.append({nation = n, due_s = now + _rng(n).randf_range(POST_DELAY_S.x, POST_DELAY_S.y),
				plot = p, members = members})


func _deliver_pending(now: float) -> void:
	var keep: Array = []
	for e in _pending:
		if now >= float(e.due_s):
			(e.plot as Plot).seen_s = now
			_merge_plot(int(e.nation), e.plot)
		else:
			keep.append(e)
	_pending = keep


## Plot einarbeiten: derselbe Verband (nah, kürzlich) wird aktualisiert, sonst neu. plot_report.
func _merge_plot(n: int, p: Plot) -> int:
	var i := intel(n)
	for q in i.plots:
		if q.owner_nation == p.owner_nation and p.seen_s - q.seen_s <= PLOT_MERGE_S \
				and Vector2(q.position.x - p.position.x, q.position.z - p.position.z).length() <= PLOT_MERGE_M:
			var keep_src := q.source == Source.PILOT_SIGHT and p.source == Source.POST and p.seen_s - q.seen_s < 20.0
			if keep_src:
				return q.id
			q.position = p.position
			q.heading_deg = p.heading_deg
			q.count_min = p.count_min
			q.count_max = p.count_max
			q.alt_band = p.alt_band
			q.seen_s = p.seen_s
			q.source = p.source
			q.circling = p.circling
			EconomyEvents.bus().plot_report.emit(n, q.id)
			return q.id
	p.first_s = p.seen_s
	var id := i.add_plot(p)
	EconomyEvents.bus().plot_report.emit(n, id)
	return id


## Verbände bilden (gierig nach Id): Flugzeuge ≤ GROUP_RADIUS_M zum ersten des Verbands.
func _groups(list: Array) -> Array:
	var sorted := list.duplicate()
	sorted.sort_custom(func(a, b): return int(a.id) < int(b.id))
	var used := {}
	var out: Array = []
	for a in sorted:
		if used.has(int(a.id)):
			continue
		var g: Array = [a]
		used[int(a.id)] = true
		for b in sorted:
			if not used.has(int(b.id)) and int(b.nation) == int(a.nation) \
					and (b.pos as Vector3).distance_to(a.pos) <= GROUP_RADIUS_M:
				g.append(b)
				used[int(b.id)] = true
		out.append(g)
	return out


func _plot_of(g: Array, now: float, source: int) -> Plot:
	var p := Plot.new()
	var c := Vector3.ZERO
	var v := Vector3.ZERO
	var circ := 0
	for e in g:
		c += e.pos
		v += e.get("vel", Vector3.ZERO)
		if _is_circling(int(e.id)):
			circ += 1
	c /= g.size()
	p.position = c
	p.heading_deg = fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0) if Vector2(v.x, v.z).length() > 1.0 else 0.0
	p.count_min = g.size()
	p.count_max = g.size()
	p.alt_band = Plot.band_of(c.y)
	p.seen_s = now
	p.source = source
	p.circling = circ * 2 >= g.size()
	p.owner_nation = int(g[0].nation)
	return p


## Unscharfe Anzahl (±50 %): Schätzung aus SimRng, Spanne enthält die wahre Zahl.
static func _fuzz(p: Plot, n: int, rng: RandomNumberGenerator) -> void:
	var est := maxf(1.0, n * rng.randf_range(0.6, 1.4))
	p.count_min = maxi(1, mini(n, roundi(est * 0.6)))
	p.count_max = maxi(maxi(n, roundi(est * 1.5)), p.count_min + 1)
	# Kurs auf 10° gerundet (Posten schätzt).
	p.heading_deg = fposmod(roundf(p.heading_deg / 10.0) * 10.0, 360.0)


func _track_turns(obs: Array) -> void:
	var seen := {}
	for o in obs:
		var id := int(o.id)
		seen[id] = true
		var v: Vector3 = o.get("vel", Vector3.ZERO)
		if Vector2(v.x, v.z).length() < 1.0:
			continue
		var h := rad_to_deg(atan2(v.x, -v.z))
		var st: Array = _turn.get(id, [h, 0.0])
		var dh := absf(wrapf(h - float(st[0]), -180.0, 180.0))
		_turn[id] = [h, float(st[1]) * TURN_DECAY + dh]
	for id in _turn.keys():
		if not seen.has(id):
			_turn.erase(id)


func _is_circling(id: int) -> bool:
	return _turn.has(id) and float(_turn[id][1]) >= CIRCLE_DEG


## Alterung: alte Plots weg, Lkw-Meldungen verfallen (Gebäude bleiben bekannt).
func _age(now: float) -> void:
	for n in Nations.COUNT:
		var i := intel(n)
		i.prune_plots(now, PLOT_MAX_AGE_S)
		for id in i.known_ids(Nations.NONE, DamageEvent.TargetKind.TRUCK):
			if i.record(id).age_s(now) > TRUCK_FORGET_S:
				i.forget(id)


# --- Abdeckung (aus der Luft gesehene Gebiete) ---------------------------------------------------

static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / COVER_CELL_M), floori(p.z / COVER_CELL_M))


static func cell_center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * COVER_CELL_M, 0.0, (c.y + 0.5) * COVER_CELL_M)


func _mark_cover(n: int, p: Vector3, r: float, now: float) -> void:
	if r <= 0.0 or n < 0 or n >= _cover.size():
		return
	var c0 := cell_of(p - Vector3(r, 0, r))
	var c1 := cell_of(p + Vector3(r, 0, r))
	var cov: Dictionary = _cover[n]
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			var cc := cell_center(Vector2i(x, y))
			if Vector2(cc.x - p.x, cc.z - p.z).length() <= r:
				cov[Vector2i(x, y)] = now


## Wann wurde das Gebiet um pos zuletzt aus der Luft gesehen? INF = nie.
func cover_age(nation: int, pos: Vector3, now_s: float) -> float:
	var cov: Dictionary = _cover[nation] if nation >= 0 and nation < _cover.size() else {}
	var c := cell_of(pos)
	return now_s - float(cov[c]) if cov.has(c) else INF


func covered_cells(nation: int) -> Dictionary:
	return _cover[nation] if nation >= 0 and nation < _cover.size() else {}


## Noch nicht (oder vor max_age_s nicht mehr) gesehene Rasterpunkte in einem Gebietshinweis,
## nach Abstand zu from plus Abstand zur vermuteten Mitte sortiert (Suchmuster der Aufklärung).
func unexplored_points(nation: int, hint: Dictionary, from: Vector3, now_s: float, max_age_s := INF, limit := 6) -> Array[Vector3]:
	var out: Array = []
	var c: Vector3 = hint.get("center", Vector3.ZERO)
	var r := float(hint.get("radius", 0.0))
	var c0 := cell_of(c - Vector3(r, 0, r))
	var c1 := cell_of(c + Vector3(r, 0, r))
	# jede zweite Zelle (Sichtweite 3 km deckt die Nachbarn ab)
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			if (x + y) % 2 != 0:
				continue
			var cc := cell_center(Vector2i(x, y))
			if Vector2(cc.x - c.x, cc.z - c.z).length() > r:
				continue
			if cover_age(nation, cc, now_s) < max_age_s:
				continue
			# nah am Weg und nah an der vermuteten Mitte zuerst
			out.append([Vector2(cc.x - from.x, cc.z - from.z).length() + Vector2(cc.x - c.x, cc.z - c.z).length(), x, y, cc])
	out.sort()
	var res: Array[Vector3] = []
	for e in out:
		if res.size() >= limit:
			break
		res.append(e[3])
	return res


## Standard-Beobachter: alle angemeldeten Flugzeuge (nicht zerstört), absolute Lage, Höhe über Grund,
## Aufklärungsflug, wenn der KI-Pilot eine Sortie RECON_FLIGHT fliegt. Sortiert nach Id.
static func aircraft_observers() -> Array:
	var out: Array = []
	for t in ProjectileSystem.targets():
		var node: Node = t.node
		if node == null or not is_instance_valid(node) or not (node is Aircraft):
			continue
		var a := node as Aircraft
		if a.damage != null and a.damage.is_destroyed:
			continue
		var p := WorldOrigin.to_abs(a.global_position)
		var recon := false
		if a.pilot_seat != null and a.pilot_seat.controller != null:
			var s: Variant = a.pilot_seat.controller.get("sortie")
			recon = s is Sortie and (s as Sortie).kind == Sortie.Kind.RECON_FLIGHT
		out.append({id = a.entity_id, nation = a.nation_id, pos = p, vel = a.linear_velocity,
			agl = p.y - WorldGround.height_at(p.x, p.z), recon = recon})
	out.sort_custom(func(x, y): return int(x.id) < int(y.id))
	return out


func to_array() -> Array:
	return intel_by_nation.map(func(x: Intel) -> Array: return x.to_array())
