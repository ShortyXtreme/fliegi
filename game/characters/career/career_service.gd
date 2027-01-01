class_name CareerService
extends Node
## Piloten-Karriere (docs/piloten_karriere_plan.md, PO 25.12.2026) – Server-Dienst einer Partie, für Spieler und
## KI-Kameraden gleich:
##  * Piloten = Personen: jede Person des CrewRoster hat einen PilotRecord (Name, Dienstgrad, Fähigkeiten); der
##    Spieler hat seinen eigenen (Name frei: [m4] pilotname / --pilotname=, sonst Vorschlag aus der Nationsliste;
##    Nachfolger „II“).
##  * Fähigkeiten nur durch Tun (PilotSkills): Flug wird mitgeschrieben (Sicht, G-Last, Treffer, Entfernung, Schaden),
##    gutgeschrieben bei der Landung am eigenen Platz. Wirkungen beim Einsteigen (G-Schwellen, Verwundung, KI-Werte).
##  * Abschuss: tot im Cockpit → gefallen (Ehrentafel), der Neue beginnt bei null. Fallschirm/Notlandung → vermisst:
##    eigenes Gebiet = Bergungsfahrzeug (Straße + Gelände, Sanitätswesen schneller; Arcade: Zeitsprung); Feindgebiet =
##    Rettungswettlauf (nur ≤ 3 km hinter der Front, höchstens 4 min, sonst gefangen). Gefangen = für die Partie
##    verloren, Austausch bei Waffenstillstand (nicht bei „Hart“), der Gegner bekommt Verhör-Forschung + einen Standort.
##    Verwundet → Lazarett. Wartezeit des Spielers: Angebot, als freier Kamerad weiterzufliegen (Tausch der Akten).
##  * Wrack nach Notlandung im eigenen Gebiet: nach ≥ 15 min per Tieflader geborgen (Maschine zurück ins Kontingent).
##  * Gegnerische Asse (Rang 5) werden beim ersten Sichtkontakt mit Namen im Funk gemeldet.
## Server-autoritativ. Entscheidungen im SimClock (Phase MATCH, Id 30) aus gesammelten Ereignissen, Zufall nur SimRng.

signal pilot_changed(nation: int, rec: PilotRecord)

static var current: CareerService = null

## nation -> Array[PilotRecord] (alle Piloten der Partie, auch gefallene; feste Reihenfolge)
var pilots := {}
## Spieler-Peer -> aktueller PilotRecord
var human := {}
## Persona-Schlüssel (nation*100000+id) -> PilotRecord
var by_persona := {}
var roster: CrewRoster = null
var dispatcher: SortieDispatcher = null
var radio: RadioReports = null
var player_aircraft: Aircraft = null
var player_peer := 1
var player_nation: int = Nations.BLUE
## Grund-Schwierigkeit der KI (Anker für ai_difficulty_for).
var ai_base: AIDifficulty = null
## Offene Fälle „vermisst“: [{rec, pos, kind, start_s, until_s, outcome}]
var cases: Array = []
## Wracks zum Bergen: [{nation, at_s}]
var salvage: Array = []
## Gefallene/Gefangene dieser Partie (Ehrentafel): [{nation, name, fate, s, sorties, kills}]
var honor: Array = []
## Flugbuch je Maschine (instance_id) während des Flugs.
var _flights := {}
var _events: Array = []
var _ace_said := {}
var _seen := {}
var _poll := 0.0
var _rng := {}
const POLL_S := 0.5
const LAND_R := 2500.0
const ACE_REPEAT_S := 600.0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(clock: SimClock, p_roster: CrewRoster, p_dispatcher: SortieDispatcher) -> void:
	roster = p_roster
	dispatcher = p_dispatcher
	radio = RadioReports.current
	for n in Nations.COUNT:
		pilots[n] = []
		_rng[n] = SimRng.make(&"career", n)
	if roster != null:
		for n in Nations.COUNT:
			for p in roster.persons(n):
				_record_for(p)
	var cb := CombatEvents.bus()
	if not cb.pilot_ejected.is_connected(_on_ejected):
		cb.pilot_ejected.connect(_on_ejected)
		cb.hit_confirmed.connect(_on_hit)
		cb.aircraft_damaged.connect(_on_damaged)
		cb.aircraft_destroyed.connect(_on_destroyed)
	if RequestBus.current != null and not RequestBus.current.resolved.is_connected(_on_request_resolved):
		RequestBus.current.resolved.connect(_on_request_resolved)
	if clock != null:
		clock.register(SimClock.Phase.MATCH, Nations.NONE, 30, tick)


## Pilot einer Person (anlegen, falls neu – Ersatzpersonen beginnen bei null).
func _record_for(p: Persona) -> PilotRecord:
	var k := p.nation_id * 100000 + p.id
	if by_persona.has(k):
		return by_persona[k]
	var r := PilotRecord.new()
	r.nation_id = p.nation_id
	r.surname = p.surname
	r.given = p.given
	r.rank = p.rank
	by_persona[k] = r
	(pilots[p.nation_id] as Array).append(r)
	return r


func record_of(p: Persona) -> PilotRecord:
	return _record_for(p) if p != null else null


func persona_of(rec: PilotRecord) -> Persona:
	if roster == null:
		return null
	for k in by_persona:
		if by_persona[k] == rec:
			return roster.get_person(int(k) / 100000, int(k) % 100000)
	return null


## Spieler: eigenen Piloten anlegen (Name aus den Einstellungen oder Vorschlag).
func make_human(peer: int, nation: int, wanted := "") -> PilotRecord:
	var r := PilotRecord.new()
	r.nation_id = nation
	r.human = true
	r.rank = 3
	var nm := wanted.strip_edges()
	var prev: PilotRecord = human.get(peer, null)
	if nm == "" and prev != null:
		nm = successor_name(prev.surname)       # Nachfolger „II“ (PO)
	if nm == "":
		var pick := CrewNames.pick(_rng[nation], nation, roster._used_names[nation] if roster != null else {})
		nm = pick[0]
		r.given = pick[1]
	r.surname = nm.left(24)
	human[peer] = r
	(pilots[nation] as Array).append(r)
	pilot_changed.emit(nation, r)
	return r


## „Brannak“ → „Brannak II“, „Brannak II“ → „Brannak III“ …
static func successor_name(s: String) -> String:
	var romans := ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
	for i in range(romans.size() - 1, -1, -1):
		var suf: String = " " + romans[i]
		if s.ends_with(suf):
			return s.substr(0, s.length() - suf.length()) + " " + (romans[i + 1] if i + 1 < romans.size() else romans[i])
	return s + " II"


static func load_pilot_name(path: String = MatchRules.CONFIG_PATH, args: PackedStringArray = OS.get_cmdline_user_args()) -> String:
	var v := ""
	var cf := ConfigFile.new()
	if cf.load(path) == OK and cf.has_section_key("m4", "pilotname"):
		v = str(cf.get_value("m4", "pilotname"))
	for a in args:
		if a.begins_with("--pilotname="):
			v = a.substr(12)
	return v


# --- Pilot an Bord: Wirkungen der Fähigkeiten ------------------------------------------------------------------

## Pilot in eine Maschine setzen: Akte, G-Schwellen, Verwundung, KI-Werte (nur Server).
func board(a: Aircraft, rec: PilotRecord) -> void:
	if a == null or rec == null or not is_instance_valid(a):
		return
	a.pilot = rec
	a.crew_level = 1                    # Rang wirkt nicht; nur Fähigkeiten (PO: verdienen nur durch Tun)
	if a.pilot_g != null:
		a.pilot_g.tol_mul = rec.g_tolerance_mul()
	if a.damage != null:
		a.damage.wound_mul = rec.wound_mul()
	var br := _brain_of(a)
	if br != null:
		if ai_base == null:
			ai_base = (br.difficulty as AIDifficulty) if br.difficulty is AIDifficulty else AIDifficulty.load_level("erfahren")
			if br.difficulty is AIDifficulty:
				ai_base = (br.difficulty as AIDifficulty).duplicate()
		br.difficulty = PilotSkills.ai_difficulty_for(ai_base, rec)
		if br.get("_diff") != null:
			br.set("_diff", br.difficulty)


func _brain_of(a: Aircraft) -> AIPilotBrain:
	if dispatcher == null:
		return null
	for e in dispatcher.entries(a.nation_id):
		if e.aircraft == a:
			return e.brain as AIPilotBrain
	return null


## Spieler bekommt seine Maschine (Neustart): eigener Pilot; ist er gefallen, ein neuer (bei null).
func on_respawned(a: Aircraft) -> void:
	if a == null:
		return
	if a == player_aircraft:
		var r: PilotRecord = human.get(player_peer, null)
		# M4.11 S5: auch nach Gefangenschaft fliegt ein Nachfolger („II“) mit neuer Akte, nicht die alte weiter.
		if r == null or r.status == PilotRecord.Status.KIA or r.status == PilotRecord.Status.CAPTURED or not r.alive:
			r = make_human(player_peer, a.nation_id, "" if r != null else load_pilot_name())
		board(a, r)
		return
	if roster != null:
		var p := roster.pilot_of(a.nation_id, a.entity_id)
		if p != null:
			board(a, record_of(p))


## Darf der Spieler gerade fliegen? (Spawn-Sperre: vermisst/Lazarett ohne Tausch). Arcade: immer.
func player_can_fly() -> bool:
	var r: PilotRecord = human.get(player_peer, null)
	return r == null or r.available() or r.status == PilotRecord.Status.KIA or r.status == PilotRecord.Status.CAPTURED


# --- Flugbuch (Physik-Takt) --------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not Authority.is_server() or not CareerRules.enabled:
		return
	_poll += dt
	if _poll < POLL_S:
		return
	var step := _poll
	_poll = 0.0
	var all: Array = []
	for a in _aircraft_list():
		if a is Aircraft and is_instance_valid(a) and a.is_inside_tree():
			all.append(a)
	for a: Aircraft in all:
		_track(a, step, all)
	_aces(all)


func _aircraft_list() -> Array:
	var out: Array = []
	if dispatcher != null:
		for n in Nations.COUNT:
			for e in dispatcher.entries(n):
				out.append(e.aircraft)
	if player_aircraft != null and is_instance_valid(player_aircraft):
		out.append(player_aircraft)
	return out


func _track(a: Aircraft, dt: float, all: Array) -> void:
	var rec: PilotRecord = a.pilot
	if rec == null or rec.surname == "" or a.damage == null or a.damage.outcome != DamageModel.Outcome.FLYING:
		return
	var key := a.get_instance_id()
	var f: Dictionary = _flights.get(key, {})
	var ground := a.seat_on_ground()
	var home := home_of(a.nation_id)
	if f.is_empty():
		if ground:
			return
		f = {rec = rec, far = 0.0, hits_taken = 0, airborne = 0.0}
		_flights[key] = f
	if f.rec != rec:
		f.rec = rec
	if not ground:
		f.airborne = float(f.airborne) + dt
		f.far = maxf(float(f.far), Vector2(a.global_position.x - home.x, a.global_position.z - home.z).length())
		# G-Toleranz: hohe Last ohne Blackout
		var pg = a.pilot_g
		if pg != null and float(pg.g_eff) > 4.2 * float(pg.tol_mul) and float(pg.black) < 0.1:
			rec.add_skill(PilotSkills.G_TOL, PilotSkills.XP_G_PER_S * dt)
		# Beobachtung: Feindmaschine als Erster der eigenen Nation in Sichtweite
		for b: Aircraft in all:
			if b == a or not Nations.is_hostile(a.nation_id, b.nation_id) or b.damage == null or b.damage.is_destroyed:
				continue
			var sk := "%d:%d" % [a.nation_id, b.get_instance_id()]
			if _seen.has(sk) and SimClock.now_s() - float(_seen[sk]) < 300.0:
				continue
			if Spotting.can_spot(a, b):
				_seen[sk] = SimClock.now_s()
				rec.add_skill(PilotSkills.OBSERVE, PilotSkills.XP_SPOT)
		return
	# am Boden: gelandet am eigenen Platz?
	if float(f.airborne) > 45.0 and a.linear_velocity.length() < 3.0 \
			and Vector2(a.global_position.x - home.x, a.global_position.z - home.z).length() < LAND_R:
		_flights.erase(key)
		_events.append([&"landed", a, f])


## Platzmitte der Nation (Sim-Lage des Tanklagers am Flugplatz).
func home_of(n: int) -> Vector3:
	var eco := Economy.current
	var ne = eco.nation(n) if eco != null else null
	if ne != null:
		var s: Structure = ne.first_of(&"fuel_store")
		if s != null:
			return s.position
	return Vector3.ZERO


func _on_hit(shooter: Node, target: Node, _zone: int, _damage: float) -> void:
	var a := shooter as Aircraft
	if a != null and target is Aircraft and a.pilot is PilotRecord:
		(a.pilot as PilotRecord).add_skill(PilotSkills.GUNNERY, PilotSkills.XP_HIT)


func _on_damaged(aircraft: Node, _zone: int, _damage: float, _attacker: Node) -> void:
	var f: Dictionary = _flights.get(aircraft.get_instance_id(), {})
	if not f.is_empty():
		f.hits_taken = int(f.hits_taken) + 1


func _on_destroyed(victim: Node, killer: Node, _cause: int) -> void:
	var k := killer as Aircraft
	if k != null and victim is Aircraft and k.pilot is PilotRecord and Nations.is_hostile(k.nation_id, (victim as Aircraft).nation_id):
		(k.pilot as PilotRecord).kills_pending += 1


func _on_ejected(aircraft: Node, rec: RefCounted) -> void:
	var a := aircraft as Aircraft
	if a == null or not (rec is PilotRecord):
		return
	_flights.erase(a.get_instance_id())
	(rec as PilotRecord).forget_flight()
	_events.append([&"ejected", a, rec, a.damage.parachute if a.damage != null else null])


## Verlust einer Maschine (MatchSetup._on_lost): tot im Cockpit → gefallen; Bauchlandung → vermisst + Wrack.
func on_lost(a: Aircraft) -> void:
	if a == null:
		return
	_flights.erase(a.get_instance_id())
	var rec: PilotRecord = a.pilot
	if rec == null or rec.surname == "":
		return
	if rec.ejected:
		return                        # läuft über den Fallschirm
	if a.damage != null and a.damage.outcome == DamageModel.Outcome.BELLY_LANDED and rec.alive:
		rec.forget_flight()
		_events.append([&"belly", a, rec, a.global_position])
	else:
		_events.append([&"kia", a, rec, a.global_position])


## KI-Maschinen: die Person, die sie gerade fliegt (bzw. der sie gehört), sitzt mit ihrer Akte darin.
func _sync_pilots() -> void:
	if roster == null or dispatcher == null:
		return
	for n in Nations.COUNT:
		for e in dispatcher.entries(n):
			var a: Aircraft = e.aircraft
			if a == null or not is_instance_valid(a) or a == player_aircraft:
				continue
			var p := roster.pilot_of(n, a.entity_id)
			if p == null:
				continue
			var rec := record_of(p)
			if a.pilot != rec and (a.seat_on_ground() or a.pilot == null or (a.pilot as PilotRecord).surname == ""):
				board(a, rec)


# --- SimClock: Fälle entscheiden ----------------------------------------------------------------------------------

func tick(_step := 0) -> void:
	if not Authority.is_server() or not CareerRules.enabled:
		return
	var now := SimClock.now_s()
	var ev := _events
	_events = []
	for e in ev:
		_handle(e, now)
	_sync_pilots()
	_resolve(now)
	_process_returns(now)
	_salvage(now)
	_exchange(now)


func _handle(e: Array, now: float) -> void:
	match e[0]:
		&"landed":
			var a: Aircraft = e[1]
			var f: Dictionary = e[2]
			var rec: PilotRecord = f.rec
			if float(f.far) > PilotSkills.NAV_FAR_M:
				rec.add_skill(PilotSkills.NAV, PilotSkills.XP_NAV)
			if is_instance_valid(a) and a.damage != null and (a.damage.hp_fraction(DamageModel.Zone.ENGINE) < 0.8 or a.damage.oil_leaking()):
				rec.add_skill(PilotSkills.MECH, PilotSkills.XP_MECH)
			if int(f.hits_taken) > 0:
				rec.add_skill(PilotSkills.NERVE, PilotSkills.XP_NERVE_PER_HIT * int(f.hits_taken))
			var ups := rec.bank_flight(now)
			for s in ups:
				_post(rec.nation_id, &"pilot_skill", {name = rec.display_name, skill = PilotSkills.NAMES[s]}, 0)
			if is_instance_valid(a) and a.damage != null and a.damage.pilot_state == DamageModel.PilotState.WOUNDED:
				_hospital(rec, now, a.damage.hp_fraction(DamageModel.Zone.COCKPIT))
		&"ejected":
			var rec: PilotRecord = e[2]
			if not rec.alive:
				_kia(rec, now, "Fallschirm versagt")
				return
			var a: Aircraft = e[1]
			var pos: Vector3 = a.global_position if is_instance_valid(a) else Vector3.ZERO
			report_down(rec, pos, &"chute", is_instance_valid(a) and a.damage != null
				and a.damage.pilot_state == DamageModel.PilotState.WOUNDED, e[3])
		&"belly":
			var rec: PilotRecord = e[2]
			var pos: Vector3 = e[3]
			var a: Aircraft = e[1]
			report_down(rec, pos, &"belly", is_instance_valid(a) and a.damage != null
				and a.damage.pilot_state == DamageModel.PilotState.WOUNDED)
		&"kia":
			_kia(e[2], now, "abgeschossen")
		&"swap":
			swap_with(int(e[3]), int(e[1]), int(e[2]))


## Pilot ist unten (Fallschirm gelandet bzw. Notlandung) – Fall anlegen (öffentlich für Tests/Werkzeuge).
## chute: Fallschirm-Knoten (Ort erst nach der Landung fest) oder null. Notlandung im eigenen Gebiet: Wrack bergen.
func report_down(rec: PilotRecord, pos: Vector3, kind: StringName = &"chute", wounded := false, chute = null) -> void:
	var now := SimClock.now_s()
	cases.append({rec = rec, chute = chute, pos = pos, kind = kind, start_s = now, until_s = -1.0, outcome = &"",
		wounded = wounded})
	_set_status(rec, PilotRecord.Status.MISSING, -1.0, now)
	if kind == &"belly" and Territory.behind_m(rec.nation_id, pos) <= 0.0:
		salvage.append({nation = rec.nation_id, at_s = now + CareerRules.SALVAGE_S})
		_post(rec.nation_id, &"wreck_salvage", {}, 0)


## Fälle „vermisst“: Ort bestimmen (Fallschirm gelandet), dann Bergung/Wettlauf ansetzen, bei Ablauf entscheiden.
func _resolve(now: float) -> void:
	for c in cases:
		if c.outcome != &"" and now < float(c.until_s):
			continue
		if c.outcome == &"":
			var ch = c.chute
			if ch != null and is_instance_valid(ch) and not bool(ch.on_ground):
				c.pos = (ch as Node3D).global_position
				continue                  # Schirm noch in der Luft
			if ch != null and is_instance_valid(ch):
				c.pos = (ch as Node3D).global_position
			# M4.11 S6: harte Landung (Parachute.survives = false, Akte schon on_killed) – Tod verbuchen
			# (Ehrentafel, Ersatz), Fall schließen statt Bergung/Wettlauf für einen Toten.
			if not _case_alive(c, ch):
				_kia(c.rec, now, "harte Landung am Fallschirm")
				c.outcome = &"kia"
				c.until_s = now
				continue
			_plan(c, now)
			continue
	var rest: Array = []
	for c in cases:
		if c.outcome != &"" and now >= float(c.until_s):
			_finish(c, now)
		else:
			rest.append(c)
	cases = rest


static func _case_alive(c: Dictionary, ch) -> bool:
	var rec: PilotRecord = c.rec
	if not rec.alive or rec.status == PilotRecord.Status.KIA:
		return false
	return not (ch != null and is_instance_valid(ch) and ch.get("survives") == false)


func _plan(c: Dictionary, now: float) -> void:
	var rec: PilotRecord = c.rec
	var n := rec.nation_id
	var pos: Vector3 = c.pos
	var behind := Territory.behind_m(n, pos)
	var hard := CareerRules.hardness
	if hard == CareerRules.Hardness.ARCADE:
		c.outcome = &"rescued"
		c.until_s = now + (CareerRules.ARCADE_RETURN_S if behind <= 0.0 else CareerRules.ARCADE_ENEMY_RETURN_S)
		_post(n, &"pilot_missing", {name = rec.display_name, own = behind <= 0.0}, 1)
		return
	var own_eta := rescue_eta(n, pos)
	if behind <= 0.0:
		c.outcome = &"rescued"
		c.until_s = now + own_eta
		_post(n, &"pilot_missing", {name = rec.display_name, own = true}, 1)
		_offer_swap(rec, now)
		return
	# Feindgebiet: Wettlauf (PO: nur ≤ 3 km hinter der Front, höchstens 4 min, sonst gefangen)
	var enemy := _enemy_of(n)
	var known := enemy_sees(enemy, pos)
	# Wer zuerst beim Piloten ist: eigener Rettungstrupp von der nächsten eigenen Stellung (Posten/Anlage) gegen den
	# Suchtrupp des Gegners (nur wenn er den Absprung gesehen hat); spätestens nach RACE_MAX_S melden ihn Einheimische.
	var own_arrival := race_arrival(n, pos)
	var enemy_arrival := CareerRules.SEARCH_REACT_S + race_arrival(enemy, pos) if known else INF
	var deadline := CareerRules.RACE_MAX_S
	var can_rescue := behind <= CareerRules.RESCUE_BEHIND_M
	c.race = [own_arrival if can_rescue else INF, enemy_arrival, deadline]
	if can_rescue and own_arrival < minf(enemy_arrival, deadline):
		c.outcome = &"rescued"
		c.until_s = now + own_arrival * 2.0      # zurück über die Front
	else:
		c.outcome = &"captured"
		c.until_s = now + minf(enemy_arrival, deadline)
	c.enemy = enemy
	_post(n, &"pilot_enemy_land", {name = rec.display_name, rescue = can_rescue}, 1)
	if known:
		_post(enemy, &"enemy_pilot_down", {}, 1)
	_offer_swap(rec, now)


## Bergungsfahrzeug vom eigenen Platz zum Ort und zurück (s): Straße (RoadNet) + Gelände, Aufsitzen.
func rescue_eta(n: int, pos: Vector3) -> float:
	var home := home_of(n)
	var mul := 1.0
	var eco := Economy.current
	if eco != null and eco.nation(n) != null:
		mul = eco.nation(n).research.mul(&"career", &"rescue_speed")
	var road := 0.0
	var off := Vector2(pos.x - home.x, pos.z - home.z).length()
	var cs := ConvoyService.current
	if cs != null and cs.net != null:
		var a := cs.net.nearest_node(home)
		var b := cs.net.nearest_node(pos)
		if a >= 0 and b >= 0 and a != b:
			var r := cs.net.route(a, b)
			if r != null and r.length_m > 0.0:
				road = r.length_m
				var nb: Vector3 = cs.net.nodes[b]
				off = Vector2(pos.x - nb.x, pos.z - nb.z).length()
	var one_way := road / (CareerRules.RESCUE_ROAD_MPS * mul) + off / (CareerRules.RESCUE_FIELD_MPS * mul)
	return one_way * 2.0 + CareerRules.RESCUE_PICKUP_S


## Rettungs-/Suchtrupp: Ankunft (s) von der nächsten eigenen Stellung (Anlage oder Beobachtungsposten) – Geländewagen,
## Umweg-Faktor 1,3, Sanitätswesen schneller; Aufsitzen eingerechnet.
func race_arrival(n: int, pos: Vector3) -> float:
	var d := Territory.nearest(n, pos)
	var eco := Economy.current
	var mul := 1.0
	if eco != null:
		for ps in eco.sites_of(&"post_slot", n):
			var pp: Vector3 = ps.get("pos", Vector3.INF)
			if pp != Vector3.INF:
				d = minf(d, Vector2(pp.x - pos.x, pp.z - pos.z).length())
		if eco.nation(n) != null:
			mul = eco.nation(n).research.mul(&"career", &"rescue_speed")
	if d == INF:
		return INF
	return d * 1.3 / (CareerRules.RESCUE_ROAD_MPS * mul) + CareerRules.RESCUE_PICKUP_S


## Sieht der Gegner den Ort? (eigene Maschine ≤ 4 km oder besetzter Posten ≤ 8 km) – Fairness: nur echte Sicht.
func enemy_sees(enemy: int, pos: Vector3) -> bool:
	for a in _aircraft_list():
		if a is Aircraft and is_instance_valid(a) and a.nation_id == enemy and a.global_position.distance_to(pos) < 4000.0:
			return true
	var iv := IntelService.current
	if iv != null:
		for ps in iv.manned_posts(enemy):
			var pp: Vector3 = ps.get("pos", Vector3.INF)
			if pp != Vector3.INF and Vector2(pp.x - pos.x, pp.z - pos.z).length() < 8000.0:
				return true
	return false


static func _enemy_of(n: int) -> int:
	for k in Nations.COUNT:
		if k != n and Nations.is_hostile(n, k):
			return k
	return Nations.RED if n == Nations.BLUE else Nations.BLUE


func _finish(c: Dictionary, now: float) -> void:
	var rec: PilotRecord = c.rec
	if rec.status != PilotRecord.Status.MISSING:
		return
	if c.outcome == &"rescued":
		_post(rec.nation_id, &"pilot_rescued", {name = rec.display_name}, 1)
		if bool(c.wounded):
			_hospital(rec, now, 0.3)
		else:
			_set_status(rec, PilotRecord.Status.ACTIVE, -1.0, now)
	else:
		_capture(rec, int(c.get("enemy", _enemy_of(rec.nation_id))), now)


func _hospital(rec: PilotRecord, now: float, cockpit_frac: float) -> void:
	var t := float(CareerRules.HOSPITAL_S[1] if cockpit_frac < 0.25 else CareerRules.HOSPITAL_S[0])
	var eco := Economy.current
	if eco != null and eco.nation(rec.nation_id) != null:
		t *= eco.nation(rec.nation_id).research.mul(&"career", &"hospital")
	if CareerRules.hardness == CareerRules.Hardness.ARCADE:
		t = CareerRules.ARCADE_RETURN_S * 2.0
	_set_status(rec, PilotRecord.Status.HOSPITAL, now + t, now)
	_post(rec.nation_id, &"pilot_hospital", {name = rec.display_name}, 0)


func _capture(rec: PilotRecord, enemy: int, now: float) -> void:
	_set_status(rec, PilotRecord.Status.CAPTURED, -1.0, now)
	rec.fate_s = now
	rec.fate_text = "in Gefangenschaft"
	honor.append({nation = rec.nation_id, name = rec.full_name(), fate = "gefangen", s = now, sorties = rec.sorties, kills = rec.kills})
	_post(rec.nation_id, &"pilot_captured", {name = rec.display_name}, 1)
	# Verhör: kleine Forschung + ein eigener Standort, den der Gegner noch nicht kennt
	var eco := Economy.current
	if eco != null and eco.nation(enemy) != null:
		eco.nation(enemy).research.add_points_raw(CareerRules.INTERROGATION_FP)
	var iv := IntelService.current
	if iv != null and eco != null and eco.nation(rec.nation_id) != null:
		for s: Structure in eco.nation(rec.nation_id).structures:
			if not iv.knows(enemy, s.id):
				iv.observe_ex(enemy, s.position + Vector3(0, 600, 0), 600.0, IntelService.Source.PRISONER, 0.6, false)
				_post(enemy, &"prisoner_talks", {}, 1)
				break
	_persona_lost(rec, now, true)


func _kia(rec: PilotRecord, now: float, why: String) -> void:
	if rec.status == PilotRecord.Status.KIA and rec.fate_s >= 0.0:
		return
	rec.alive = false
	rec.status = PilotRecord.Status.KIA
	rec.fate_s = now
	rec.fate_text = why
	honor.append({nation = rec.nation_id, name = rec.full_name(), fate = "gefallen", s = now, sorties = rec.sorties, kills = rec.kills})
	_post(rec.nation_id, &"pilot_kia", {name = rec.display_name}, 1)
	_persona_lost(rec, now, false)
	pilot_changed.emit(rec.nation_id, rec)


## Austausch bei Waffenstillstand (nicht bei „Hart“): alle Gefangenen zurück.
func _exchange(now: float) -> void:
	var co := Council.current
	if co == null or CareerRules.hardness == CareerRules.Hardness.HARD or co.ceasefire_until_s <= now:
		return
	for n in Nations.COUNT:
		for rec: PilotRecord in pilots.get(n, []):
			if rec.status == PilotRecord.Status.CAPTURED:
				_set_status(rec, PilotRecord.Status.ACTIVE, -1.0, now)
				rec.history.append([now, "Austausch beim Waffenstillstand"])
				_post(n, &"pilot_exchanged", {name = rec.display_name}, 1)
				var p := persona_of(rec)
				if p != null and roster != null:
					roster.career_return(n, p.id, now)


func _salvage(now: float) -> void:
	var rest: Array = []
	for s in salvage:
		if now < float(s.at_s):
			rest.append(s)
			continue
		var eco := Economy.current
		var ne = eco.nation(int(s.nation)) if eco != null else null
		if ne != null and ne.aircraft.ready < AircraftPool.HANGAR_MAX:
			ne.aircraft.add_built(1)
			ne.aircraft.deliver(1)
			_post(int(s.nation), &"wreck_salvaged", {}, 1)
	salvage = rest


func _set_status(rec: PilotRecord, st: int, until: float, now: float) -> void:
	rec.status = st
	rec.status_until_s = until
	rec.ejected = false
	rec.history.append([now, PilotRecord.STATUS_NAMES[st]])
	var p := persona_of(rec)
	if p != null and roster != null:
		if st == PilotRecord.Status.ACTIVE:
			roster.career_return(p.nation_id, p.id, now)
		elif st == PilotRecord.Status.MISSING or st == PilotRecord.Status.HOSPITAL:
			roster.career_away(p.nation_id, p.id, now)
	pilot_changed.emit(rec.nation_id, rec)


func _persona_lost(rec: PilotRecord, now: float, captured: bool) -> void:
	var p := persona_of(rec)
	if p == null or roster == null:
		return
	var school := 1.0
	var eco := Economy.current
	if eco != null and eco.nation(rec.nation_id) != null:
		school = eco.nation(rec.nation_id).research.mul(&"career", &"replace")
	var r := roster.career_lost(p.nation_id, p.id, now, CareerRules.REPLACE_S * school, captured)
	if r != null:
		_record_for(r)                   # Ersatz von der Schule: beginnt bei null


## Lazarett-Ende und Rückkehr (SimClock).
func _process_returns(now: float) -> void:
	for n in Nations.COUNT:
		for rec: PilotRecord in pilots.get(n, []):
			if rec.status == PilotRecord.Status.HOSPITAL and rec.status_until_s >= 0.0 and now >= rec.status_until_s:
				_set_status(rec, PilotRecord.Status.ACTIVE, -1.0, now)
				_post(n, &"pilot_back", {name = rec.display_name}, 0)


# --- Spieler: Wartezeit → als Kamerad weiterfliegen -----------------------------------------------------------------

func _offer_swap(rec: PilotRecord, now: float) -> void:
	if not rec.human or CareerRules.hardness == CareerRules.Hardness.ARCADE or RequestBus.current == null:
		return
	var p := free_comrade(rec.nation_id)
	if p == null:
		return
	RequestBus.current.post(rec.nation_id, RoleService.Role.PILOT, RoleService.Role.PILOT, &"career_swap",
		{persona = p.id, label = "Als %s weiterfliegen?" % p.display_name(), peer = player_peer}, 120.0, 0, &"decline")
	rec.history.append([now, "Angebot: als %s weiterfliegen" % p.display_name()])


## Freier KI-Pilot am Platz (nicht in der Luft, im Dienst).
func free_comrade(n: int) -> Persona:
	if roster == null:
		return null
	for p in roster.persons(n):
		if p.post == Persona.Post.PILOT and p.status == Persona.Status.ACTIVE and p.flying_aircraft == 0 \
				and record_of(p).available():
			return p
	return null


func _on_request_resolved(r: RequestBus.Request, choice: StringName) -> void:
	if r.kind != &"career_swap" or choice != &"accept":
		return
	_events.append([&"swap", r.nation, int(r.payload.get("persona", 0)), int(r.payload.get("peer", player_peer))])


## Tausch der Akten: der Spieler fliegt als Kamerad weiter; die Person übernimmt die Akte des Vermissten.
func swap_with(peer: int, nation: int, persona_id: int) -> bool:
	var mine: PilotRecord = human.get(peer, null)
	var p := roster.get_person(nation, persona_id) if roster != null else null
	if mine == null or p == null:
		return false
	var theirs := record_of(p)
	if not theirs.available() or mine.available():
		return false
	var k := nation * 100000 + p.id
	by_persona[k] = mine
	mine.human = false
	theirs.human = true
	human[peer] = theirs
	roster.career_away(nation, p.id, SimClock.now_s())
	p.surname = mine.surname
	p.given = mine.given
	p.rank = mine.rank
	if player_aircraft != null:
		board(player_aircraft, theirs)
	theirs.history.append([SimClock.now_s(), "übernimmt den Platz des Spielers"])
	pilot_changed.emit(nation, theirs)
	return true


# --- Asse im Funk --------------------------------------------------------------------------------------------------

func _aces(all: Array) -> void:
	var now := SimClock.now_s()
	for b: Aircraft in all:
		var rec = b.pilot
		if not (rec is PilotRecord) or (rec as PilotRecord).rank_level() < 5 or b.seat_on_ground():
			continue
		for a: Aircraft in all:
			if not Nations.is_hostile(a.nation_id, b.nation_id) or a.seat_on_ground():
				continue
			var key := "%d:%d" % [a.nation_id, (rec as PilotRecord).id]
			if _ace_said.has(key) and now - float(_ace_said[key]) < ACE_REPEAT_S:
				continue
			if Spotting.can_spot(a, b):
				_ace_said[key] = now
				_post(a.nation_id, &"enemy_ace", {name = (rec as PilotRecord).display_name}, 1)


# --- Funk --------------------------------------------------------------------------------------------------------

func _post(n: int, key: StringName, args: Dictionary, prio: int) -> void:
	if radio == null:
		radio = RadioReports.current
	if radio != null:
		radio.post(n, 0, key, args, prio)


func to_array() -> Array:
	var out := []
	for n in Nations.COUNT:
		out.append((pilots.get(n, []) as Array).map(func(r: PilotRecord): return r.to_array()))
	return [out, cases.size(), salvage.size(), honor.size()]
