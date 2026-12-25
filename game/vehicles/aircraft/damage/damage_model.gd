class_name DamageModel
extends RefCounted
## Schadensmodell eines Flugzeugs (Pakete 4 und 6, Agent B).
## Vom Flugzeug an festen Stellen aufgerufen (aircraft.gd, jeden Physik-Tick):
##   filter_intent(intent, dt)  -> verwundeter/toter/ausgestiegener Pilot
##   tick(dt)                   -> Brand, Lecks, Treibstoff, Festfress-Timer; schreibt modifiers
##   can_eject()                -> Notausstieg erlaubt? (beim Drücken von "eject")
##   on_impact(body, velocity)  -> Bodenberührung/Kollision (Bauchlandung vs. Absturz)
##   reset()                    -> Aircraft.place() (Neustart/Respawn)
## Treffer kommen über apply_hit() (ProjectileSystem/HitValidator, nur Server).
## Zustandsänderungen nur wenn Authority.is_server(); Zustand kompakt über to_array().
##
## Wirkungen (Werte im DamageProfile, Plan §3):
##   engine  < 70 %: Leistung ×0,85, Ölspur, Festfressen nach 90 s; < 30 %: ×0,5, Brandrisiko; 0: Stillstand
##   tanks   Leck proportional zum Schaden (FuelSystem), Brandrisiko je Treffer
##   wings   Auftrieb sinkt, < 50 % Querruder aus, 0 = Flügelbruch = Abschuss
##   tail    Höhen-/Seitenruder schwächer, Chance auf klemmendes Ruder
##   cockpit < 60 % verwundet (Eingabe gedämpft + verrauscht), 0 = Pilot tot = Abschuss
## Brand: fire_dps auf die Zone, nach fire_spread_time Tank -> Flügel, Sturzflug löscht.
##
## Schadensmodell P2/P3 (docs/recherche_schadensmodell.md §4): unter der Fassade aus 7 Zonen
## liegen Bauteile (DamageLayout.Part: Haut = Lochfläche, Holm = Bruchlast, Abtrennung mit
## Kaskade) und Systeme (Kühler, Öl, Steuerseile je Achse, Fahrwerk, Waffen; Motor/Pilot/Tanks
## sind die Zonen-HP). apply_projectile() rechnet die Durchdringungskette je Geschossart.
## Zonen-HP von Flügel und Leitwerk werden aus den Bauteilen abgeleitet (_sync_facade); alte
## Zonen-Treffer (apply_hit) verteilen sich auf die tragenden Bauteile. Die Summenregel
## structure_hp entfällt; das 90-s-Festfressen ist durch Öl-/Kühlmittelverlust ersetzt.

enum Zone { ENGINE, FUEL_L, FUEL_R, WING_L, WING_R, TAIL, COCKPIT, COUNT }
const ZONE_NAMES := ["engine", "fuel_tank_L", "fuel_tank_R", "wing_L", "wing_R", "tail", "cockpit"]

## Stub-Startwerte (Plan §3); das echte Profil kommt aus damage_profile_t1.tres.
const DEFAULT_HP := [120.0, 80.0, 80.0, 200.0, 200.0, 120.0, 100.0]

enum PilotState { OK, WOUNDED, DEAD, EJECTED }
const Sys := DamageLayout.Sys
## Wie der Flug geendet hat (für SpawnManager/XP).
enum Outcome { FLYING, BELLY_LANDED, CRASHED }

signal zone_changed(zone: int, hp_fraction: float)
signal destroyed(cause: int, killer: Node)
## Pilot ist ausgestiegen (Fallschirm-Knoten oder null).
signal ejected(parachute: Node)
## Flug zu Ende am Boden (Bauchlandung oder Absturz), auch ohne Abschuss.
signal grounded(outcome: int)
## reset() wurde aufgerufen (Neustart, auch über Debugtaste R).
signal was_reset()
## Schadensmodell: jeder Geschosstreffer als DamageEvent (M4-Vertrag §2.2), nur Server.
signal damage_event(ev: DamageEvent)
## Schadensmodell P3: Bauteil abgetrennt (Server und Client über set_state/from_array).
signal part_detached(part_id: StringName)
## Schadensmodell P2: System ausgefallen (DamageLayout.Sys).
signal system_failed(sys: int)
## Schadensmodell P5/P7: sichtbare Treffer-Spur (Ein-/Austrittsloch) für HoleSkin und das Netz.
signal hit_mark(mark: HitMark)

var aircraft: Node3D
var modifiers: FlightModifiers
var hitboxes: HitboxSet
var profile: DamageProfile
var fuel := FuelSystem.new()
var hp: PackedFloat32Array = []
var hp_max: PackedFloat32Array = []
var is_destroyed := false
var destroy_cause: int = CombatEvents.Cause.UNKNOWN
var killer: Node = null
var last_attacker: Node = null
## Simulationszeit (s) des letzten Treffers, -1 = nie. Zeitbasis: elapsed.
var last_hit_time := -1.0
## Simulationszeit seit reset() (Summe der dt aus tick()).
var elapsed := 0.0
var pilot_state: int = PilotState.OK
var outcome: int = Outcome.FLYING
## M4.7 (Feedback M4.6 L21 „mich hat es einfach zurückgesetzt“): Grund des letzten Bodenkontakts als Absturz,
## z. B. „zu schnell (260 km/h, Bauchlandung bis 180 km/h)“ – für die Meldung an den Spieler. "" = keiner.
var crash_reason := ""
## Brennzeit je Zone (s), -1 = kein Brand.
var fire_time: PackedFloat32Array = []
## Festfress-Timer Motor (s bis Stillstand), -1 = inaktiv.
var seize_timer := -1.0
var engine_dead := false
## Mitwirkende: Angreifer -> letzte Trefferzeit (Beteiligung).
var contributors := {}
## Deterministischer Zufall (Brand, klemmendes Ruder, Zittern). Seed aus entity_id.
var rng := RandomNumberGenerator.new()
## Letzter Fallschirm (characters/parachute.gd) oder null.
var parachute: Node = null

var _wound_noise := Vector3.ZERO
## Zufall je Treffer (Seed aus Schütze/Schuss, Schadensmodell §4.9).
var _hrng := RandomNumberGenerator.new()
## Schadensmodell P2/P3: Aufbau (Bauteile/Systeme) und Zustand.
var layout: DamageLayout
var part_skin := PackedFloat32Array()     # Haut 0..1 (1 = heil)
var part_spar := PackedFloat32Array()     # Holm-HP
var part_holes := PackedFloat32Array()    # Lochfläche m²
var part_off := PackedByteArray()      # 1 = abgetrennt
var _part_overload := PackedFloat32Array()
var sys_hp := PackedFloat32Array()        # HP je System (ENGINE/PILOT/FUEL: Zonen-HP)
var coolant := 0.0
var coolant_leak := 0.0
## Piloten-Karriere: Fähigkeit „Ruhe unter Beschuss“ (PilotRecord.wound_mul) – Verwundungsschwelle ×, Standard 1,0.
var wound_mul := 1.0
var oil := 0.0
var oil_leak := 0.0
## Festfressen nach Ölverlust (s), −1 = inaktiv.
var oil_seize := -1.0
## Verzögert kritisch (War-Thunder-Muster [S6]): Schütze, der Kühler/Öl/Brand/Seil verursacht
## hat, behält den Kredit, bis das Flugzeug fällt (auch nach kill_credit_window).
var critical_attacker: Node = null
var _cur_ev: DamageEvent = null
## Lochflächen des laufenden Treffers [Bauteil, Fläche] (Eintritt zuerst, dann Austritt).
var _mark_holes: Array = []
var _cable_cache := {}
## Zeit über der Bruchlast je Flügel (s), Index 0 = links, 1 = rechts.
var _overload := PackedFloat32Array([0.0, 0.0])
var _fire_acc: PackedFloat32Array = []
var _surf_wing := {Zone.WING_L: [], Zone.WING_R: []}   # [index, ist_aussen, ist_querruder]
var _surf_tail: Array[int] = []
var _surf_htail: Array[int] = []
var _resets := 0
## Schadenszustand geändert -> FlightModifiers neu berechnen. Ohne Änderung schreibt das
## Modell die Modifier nicht (intakt = unberührt, Vertragstest setzt sie direkt).
var _dirty := false
var _fuel_empty := false
## M3: zuletzt in die Modifier eingerechneter Sortenanteil (Änderung -> neu berechnen).
var _power_mix := 0.0


func _init(a: Node3D, mods: FlightModifiers) -> void:
	aircraft = a
	modifiers = mods
	var d: Resource = a.get("data")
	profile = DamageProfile.load_for(d)
	hp_max = profile.hp.duplicate() if profile.hp.size() == Zone.COUNT else PackedFloat32Array(DEFAULT_HP)
	hitboxes = HitboxSet.from_aircraft_data(d)
	layout = DamageLayout.build(d, profile)
	fuel.setup(profile.tank_capacity_l, profile.burn_full_lps, profile.burn_idle_lps)
	fire_time.resize(Zone.COUNT)
	_fire_acc.resize(Zone.COUNT)
	_index_surfaces(d)
	if a.has_signal("eject_requested"):
		a.eject_requested.connect(_on_eject_requested)
	reset()


func _index_surfaces(d: Resource) -> void:
	var surfaces = d.get("surfaces") if d != null else null
	if not (surfaces is Array):
		return
	for i in surfaces.size():
		var s = surfaces[i]
		var nm: String = s.name
		if nm.begins_with("wing"):
			var z := Zone.WING_L if s.position.x < 0.0 else Zone.WING_R
			var outer := not nm.ends_with("root")
			var aileron: bool = s.control_axis == AeroSurfaceDef.ControlAxis.ROLL
			_surf_wing[z].append([i, outer, aileron])
		elif nm.contains("tail"):
			_surf_tail.append(i)
			if nm.begins_with("htail"):
				_surf_htail.append(i)


func reset() -> void:
	hp = hp_max.duplicate()
	is_destroyed = false
	destroy_cause = CombatEvents.Cause.UNKNOWN
	killer = null
	last_attacker = null
	last_hit_time = -1.0
	elapsed = 0.0
	pilot_state = PilotState.OK
	outcome = Outcome.FLYING
	crash_reason = ""
	fire_time.fill(-1.0)
	_fire_acc.fill(0.0)
	seize_timer = -1.0
	engine_dead = false
	contributors.clear()
	_wound_noise = Vector3.ZERO
	_overload.fill(0.0)
	parachute = null
	var eid = aircraft.get("entity_id")
	rng.seed = hash([eid if eid is int else 0, _resets])
	_resets += 1
	fuel.refill()
	modifiers.reset()
	_dirty = false
	_fuel_empty = false
	_power_mix = 0.0
	_reset_parts()
	was_reset.emit()


## M3 (Paket 0b): Reparatur light (RepairJob, nur Server). Füllt die Zone um bis zu hp auf,
## höchstens bis hp_max. Nicht reparierbar: zerstörte Zonen (0 HP, z. B. Flügelbruch),
## brennende Zonen und abgeschossene Maschinen. Einschusslöcher (Strukturschaden,
## extra_drag_area) bauen sich anteilig mit ab. Rückgabe: tatsächlich reparierte HP.
func repair(zone: int, hp_amount: float) -> float:
	if not Authority.is_server() or zone < 0 or zone >= Zone.COUNT or hp_amount <= 0.0:
		return 0.0
	if not can_repair(zone):
		return 0.0
	var before := hp[zone]
	if zone == Zone.WING_L or zone == Zone.WING_R or zone == Zone.TAIL:
		# Schadensmodell P3: Flicken (Haut) und Holm anteilig, abgetrennte Teile bleiben ab
		var f := hp_amount / maxf(hp_max[zone], 1e-3)
		for p in layout.parts.size():
			if layout.parts[p].zone != zone or part_off[p] != 0:
				continue
			part_skin[p] = minf(part_skin[p] + f, 1.0)
			part_holes[p] = maxf(part_holes[p] - f * layout.parts[p].hole_cap, 0.0)
			part_spar[p] = minf(part_spar[p] + f * layout.parts[p].spar_hp, layout.parts[p].spar_hp)
		if zone != Zone.TAIL:
			var k := Sys.CABLE_ROLL_L if zone == Zone.WING_L else Sys.CABLE_ROLL_R
			sys_hp[k] = layout.systems[k].hp
		_sync_facade()
		hp[zone] = minf(hp[zone], before + hp_amount)
	else:
		hp[zone] = minf(hp[zone] + hp_amount, hp_max[zone])
		if zone == Zone.ENGINE:
			# Werkstatt: Kühler/Öl mit dem Motor
			for k in [Sys.RADIATOR, Sys.OIL]:
				sys_hp[k] = minf(sys_hp[k] + hp_amount * 0.25, layout.systems[k].hp)
			if sys_hp[Sys.RADIATOR] >= layout.systems[Sys.RADIATOR].hp:
				coolant_leak = 0.0
				coolant = profile.coolant_l
			if sys_hp[Sys.OIL] >= layout.systems[Sys.OIL].hp and hp_fraction(Zone.ENGINE) >= profile.engine_light_below:
				oil_leak = 0.0
				oil = profile.oil_l
	var done := hp[zone] - before
	if done > 0.0:
		zone_changed.emit(zone, hp_fraction(zone))
		_apply_modifiers()
	return done


## Ist die Zone mit Reparatur light zu flicken (beschädigt, > 0 HP, kein Brand)?
func can_repair(zone: int) -> bool:
	return not is_destroyed and hp[zone] > 0.0 and hp[zone] < hp_max[zone] \
		and not is_burning(zone)


# --- Treffer ------------------------------------------------------------------

## Treffer anwenden (nur Server). local_point im Flugzeug-Koordinatensystem.
## Zonen-Treffer ohne Geschossart (alte Schnittstelle: Bomben, Zusammenstoß, Tests, Vorschau).
func apply_hit(zone: int, damage: float, attacker: Node, _local_point := Vector3.ZERO) -> void:
	if not _accept_hit(zone, damage, attacker):
		return
	_hit_zone(zone, damage, attacker, -1.0)


func _accept_hit(zone: int, damage: float, attacker: Node) -> bool:
	if not Authority.is_server() or zone < 0 or zone >= Zone.COUNT or damage <= 0.0:
		return false
	if outcome != Outcome.FLYING and is_destroyed:
		return false
	if _is_friendly(attacker) and not MatchRules.friendly_fire_damage:
		return false
	if attacker != null and attacker != aircraft:
		last_attacker = attacker
		last_hit_time = elapsed
		contributors[attacker] = elapsed
	return true


## Schadensmodell: Treffer eines Geschosses mit Geschossart (ProjectileSystem, TtkSim; nur Server).
## hit = Ergebnis von HitboxSet.intersect_segment (zone, point, p0, p1, damage_mul, armor).
## seed = hash(Schütze, Schuss) -> Zufall unabhängig von der Reihenfolge der Treffer (Netz).
## speed = Auftreffgeschwindigkeit relativ zum Ziel (m/s, ≤ 0 = Bezugswert der Geschossart).
## Rückgabe: DamageEvent (M4-Vertrag §2.2, target_kind AIRCRAFT) oder null (abgewiesen).
func apply_projectile(hit: Dictionary, ammo: AmmoDef, attacker: Node, seed := 0,
		speed := -1.0) -> DamageEvent:
	var zone := int(hit.get("zone", -1))
	if ammo == null or not _accept_hit(zone, 1.0, attacker):
		return null
	_hrng.seed = hash([aircraft.get("entity_id"), seed]) if seed != 0 else rng.randi()
	var explosive := ammo.is_explosive()
	var ev := _event(attacker, DamageEvent.Kind.BLAST if explosive else DamageEvent.Kind.BULLET,
			ammo.impact_at(speed), ammo.id, hit.get("point", Vector3.ZERO))
	_cur_ev = ev
	var before := hp.duplicate()
	var burning_before := is_burning()
	var entry: Vector3 = hit.get("point", Vector3.ZERO)
	var p0: Vector3 = hit.get("p0", entry + Vector3(0, 0, -1))
	var p1: Vector3 = hit.get("p1", entry + Vector3(0, 0, 1))
	var dir := (p1 - p0).normalized()
	var part := layout.part_for_hit(zone, entry, float(hit.get("damage_mul", 1.0)) < 1.0)
	ev.part = layout.parts[part].id if part >= 0 else StringName(ZONE_NAMES[zone])
	ev.part_index = part
	var fabric := part >= 0 and layout.parts[part].material == DamageLayout.Mat.FABRIC
	if explosive and ammo.fuse == AmmoDef.Fuse.CONTACT and fabric and _hrng.randf() < profile.fabric_dud_chance:
		explosive = false   # Stoff: Kontaktzünder spricht nicht an, Geschoss geht durch [S5]
	_mark_holes.clear()
	if explosive:
		_resolve_blast(ammo, speed, part, entry, dir, p0, p1, attacker)
	else:
		_resolve_kinetic(ammo, speed, part, entry, dir, p0, p1, attacker)
	if not _mark_holes.is_empty() and part >= 0:
		var mk := HitMark.Kind.BLAST if explosive else (HitMark.Kind.INCENDIARY \
				if ammo.fire_mul >= 0.1 else HitMark.Kind.KINETIC)
		hit_mark.emit(HitMark.make(part, entry, dir, HitMark.radius_of(_mark_holes[0][1]),
				HitMark.radius_of(_mark_holes[1][1]) if _mark_holes.size() > 1 else 0.0, mk, _hrng.randi()))
	_sync_facade()
	var applied := 0.0
	for z in Zone.COUNT:
		var dz: float = before[z] - hp[z]
		if dz > 0.0:
			applied += dz
			CombatEvents.bus().aircraft_damaged.emit(aircraft, z, dz, attacker)
	ev.applied = applied
	if is_burning() and not burning_before:
		ev.flags |= DamageEvent.FLAG_FIRE
	_on_struct_hit(zone)
	_apply_modifiers()
	_check_destroyed()
	if is_destroyed:
		ev.flags |= DamageEvent.FLAG_KILL
	_cur_ev = null
	damage_event.emit(ev)
	return ev


## Wuchtgeschoss: Loch, Holm (falls die Bahn ihn kreuzt), dann Systeme entlang der Bahn mit
## Durchschlag (Panzerplatte/Motorblock bremsen), höchstens 3 Objekte, Austrittsloch.
func _resolve_kinetic(ammo: AmmoDef, speed: float, part: int, entry: Vector3, dir: Vector3,
		p0: Vector3, p1: Vector3, attacker: Node) -> void:
	var pen := ammo.pen_at(speed)
	var e := ammo.impact_at(speed)
	_hole(part, ammo.hole_area(true))
	_spar_hit(part, p0, p1, e * profile.spar_k_kinetic)
	var t_entry := _t_of(p0, p1, entry)
	var objs := _path_objects(p0, p1, t_entry - 0.02)
	var n := 0
	var stopped := false
	var seg_len := maxf(p0.distance_to(p1), 1e-3)
	var pen0 := pen
	var e0 := e
	for o in objs:
		if n >= 3:
			break
		var k: int = o[1]
		# Weg im Inneren (Spanten, Stringer, Ausrüstung) bremst: Durchschlag −mm/m, Wucht exp(−s/λ)
		var depth := maxf((float(o[0]) - t_entry) * seg_len, 0.0)
		pen = minf(pen, pen0 - depth * profile.pen_loss_per_m)
		e = minf(e, e0 * exp(-depth / profile.energy_decay_m))
		if pen <= 0.0:
			stopped = true
			break
		if k < 0:
			# Panzerplatte: wirksame Dicke = d / cos θ
			var cosv := maxf(absf(dir.dot(layout.plate_normal)), 0.2)
			var cost := profile.rear_plate_mm / cosv
			if pen < cost:
				stopped = true
				break
			pen -= cost
			e *= 0.4
			continue
		n += 1
		var fire_p := ammo.fire_mul * (0.5 + _vapor(Zone.FUEL_L if k == Sys.FUEL_L else Zone.FUEL_R)) \
				if k == Sys.FUEL_L or k == Sys.FUEL_R else ammo.fire_mul
		_damage_system(k, e, attacker, fire_p)
		var absorb := layout.systems[k].absorb_mm
		if pen <= absorb:
			stopped = true
			break
		pen -= absorb
		e *= 0.75
	if not stopped:
		_hole(part, ammo.hole_area(false))


## Spreng-/Minengeschoss: Zündung an der Haut (bzw. fuse_delay_m dahinter), großes Loch,
## Holme im Umkreis 2 r, Systeme im Umkreis 3 r, Splitter entlang der Bahn.
func _resolve_blast(ammo: AmmoDef, speed: float, part: int, entry: Vector3, dir: Vector3,
		p0: Vector3, p1: Vector3, attacker: Node) -> void:
	var b := entry + dir * (ammo.fuse_delay_m if ammo.fuse == AmmoDef.Fuse.DELAY else 0.0)
	var r := ammo.blast_radius()
	# Splitterkegel: Hauptwirkung bis 2 r vor dem Sprengpunkt in Schussrichtung
	var bf := b + dir * (2.0 * r)
	# Sprengwirkung auf die Umgebung ∝ √Ladung (Mine 18 g ≈ 1,7 × HE 6 g; Zieltabelle §4.12:
	# Mine 2–3 statt HE 3–5 Treffer); der größere Radius der Mine kommt dazu.
	var base := profile.blast_damage_per_g * sqrt(ammo.he_g)
	if ammo.fuse == AmmoDef.Fuse.DELAY:
		base *= profile.blast_inside_mul
	var mat_mul := 1.0
	if part >= 0 and layout.parts[part].material == DamageLayout.Mat.FABRIC:
		mat_mul = 0.6
	_hole(part, ammo.hole_area(true) * (1.0 if mat_mul == 1.0 else 1.5))
	# Holme: Bauteile mit Holm-Box im Umkreis 2 r; ohne Box nur das getroffene Teil
	for q in layout.parts.size():
		if part_off[q] != 0:
			continue
		var lp := layout.parts[q]
		if lp.spar_box.size != Vector3.ZERO:
			var d := minf(_dist_box(b, lp.spar_box), _dist_box(bf, lp.spar_box))
			var amt := 0.0
			if d < 2.0 * r:
				amt = base * profile.spar_k_blast * mat_mul * pow(1.0 - d / (2.0 * r), 2.0)
			if q == part:
				# Hilfsholm, Rippen, Hinterkante: auch fern vom Hauptholm schwächt die Explosion
				amt = maxf(amt, base * profile.spar_k_blast * mat_mul * profile.blast_spar_rear)
			_spar(q, amt)
		elif q == part:
			_spar(q, base * profile.spar_k_blast * mat_mul * profile.blast_spar_nobox)
		elif part >= 0 and q == layout.parts[part].parent:
			# Ruder -> Flosse/Höhenleitwerk, Leitwerk -> Heckrumpf: Nachbarteil am Beschlag
			_spar(q, base * profile.spar_k_blast * profile.blast_spar_nobox * profile.blast_spar_parent)
	# Systeme im Umkreis (Splitterkegel in Flugrichtung: auch um bf)
	for k in Sys.COUNT:
		var d := minf(_dist_box(b, layout.systems[k].box), _dist_box(bf, layout.systems[k].box) + r * 0.5)
		if d < 3.0 * r:
			var fire_p := ammo.fire_mul * (0.5 + _vapor(Zone.FUEL_L if k == Sys.FUEL_L else Zone.FUEL_R)) \
					if k == Sys.FUEL_L or k == Sys.FUEL_R else ammo.fire_mul
			# Splitter treffen Systeme; den Piloten trifft auch der Druck (Mine im Cockpit tödlich)
			var fm := maxf(ammo.frag_mul, profile.pilot_pressure_mul) if k == Sys.PILOT else ammo.frag_mul
			var amt := base * profile.sys_k_blast * fm * mat_mul * pow(1.0 - d / (3.0 * r), 1.5)
			amt *= layout.systems[k].blast_vuln
			if k == Sys.PILOT and b.z > layout.plate.position.z:
				amt *= 0.5   # Rückenpanzer schirmt Sprengwirkung von hinten teilweise ab
			_damage_system(k, amt, attacker, fire_p, true)
	# Splitter/Geschossrest: erstes System hinter dem Sprengpunkt (bis 0,8 m)
	var e := ammo.impact_at(speed)
	var tb := _t_of(p0, p1, b)
	var seg_len := maxf(p0.distance_to(p1), 1e-3)
	for o in _path_objects(p0, p1, tb):
		if (float(o[0]) - tb) * seg_len > 0.8:
			break
		if int(o[1]) >= 0:
			_damage_system(int(o[1]), e, attacker, -1.0)
			break


## Holmtreffer eines Wuchtgeschosses: Bahn durch die Holm-Box bzw. Zufall (Teile ohne Box).
func _spar_hit(part: int, p0: Vector3, p1: Vector3, amount: float) -> void:
	if part < 0:
		return
	var lp := layout.parts[part]
	if lp.spar_box.size != Vector3.ZERO:
		if DamageLayout.seg_box(p0, p1, lp.spar_box) >= 0.0:
			_spar(part, amount)
	elif _hrng.randf() < lp.spar_hit_share:
		_spar(part, amount)


func _t_of(p0: Vector3, p1: Vector3, pt: Vector3) -> float:
	var d := p1 - p0
	return clampf((pt - p0).dot(d) / maxf(d.length_squared(), 1e-9), 0.0, 1.0)


## Systeme (Index ≥ 0) und Panzerplatte (−1) entlang der Bahn ab t_min, sortiert: [[t, k], …].
func _path_objects(p0: Vector3, p1: Vector3, t_min: float) -> Array:
	var out := []
	for k in Sys.COUNT:
		var sd := layout.systems[k]
		if sd.part >= 0 and part_off[sd.part] != 0:
			continue
		var t := DamageLayout.seg_box(p0, p1, sd.box)
		if t >= t_min:
			out.append([t, k])
	var tp := DamageLayout.seg_box(p0, p1, layout.plate)
	if tp >= t_min:
		out.append([tp, -1])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## Nach einem Strukturtreffer: Chance auf klemmendes Ruder (wie bisher am Leitwerk).
func _on_struct_hit(zone: int) -> void:
	if zone == Zone.TAIL:
		var f := hp_fraction(zone)
		if not _surf_tail.is_empty() and rng.randf() < profile.tail_stuck_chance * (1.0 - f) * 0.5:
			var i: int = _surf_tail[rng.randi_range(0, _surf_tail.size() - 1)]
			if modifiers.stuck.size() > i and modifiers.stuck[i] == 0:
				modifiers.set_stuck(i, rng.randf_range(-0.4, 0.4))
				# P8: klemmendes Ruder = verzögert kritisch (Aufschlag zählt für den Schützen)
				_mark_critical(last_attacker)


## M4-Vertrag §2.2: Schadensereignis als Eingang (Bomben-Sprengwirkung, Splitter, Brand).
## part = Zonenname (leer = Rumpf/Cockpit-Füllung), amount = Nennschaden. Nur Server.
func apply_damage_event(ev: DamageEvent, attacker: Node = null) -> void:
	if ev == null:
		return
	var zone := ZONE_NAMES.find(String(ev.part))
	if zone < 0:
		zone = Zone.COCKPIT if ev.part_index < 0 or ev.part_index >= Zone.COUNT else ev.part_index
	var before := hp[zone]
	apply_hit(zone, ev.amount, attacker)
	ev.applied = before - hp[zone]
	ev.target_kind = DamageEvent.TargetKind.AIRCRAFT
	ev.target_id = int(aircraft.get("entity_id")) if aircraft.get("entity_id") is int else 0
	if is_destroyed:
		ev.flags |= DamageEvent.FLAG_KILL


func _event(attacker: Node, kind: int, amount: float, weapon: StringName, local_point: Vector3) -> DamageEvent:
	var an = attacker.get("nation_id") if attacker != null else null
	var ev := DamageEvent.make(int(aircraft.get("entity_id")) if aircraft.get("entity_id") is int else 0,
			kind, amount, weapon, ProjectileSystem.id_of(attacker) if attacker != null else 0,
			an if an is int else Nations.NONE)
	ev.target_kind = DamageEvent.TargetKind.AIRCRAFT
	ev.world_point = aircraft.global_transform * local_point if aircraft.is_inside_tree() else local_point
	return ev


## Dampfanteil eines Tanks (1 − Füllstand): leere Tanks mit Dampf brennen leichter (§4.3).
func _vapor(zone: int) -> float:
	if zone == Zone.FUEL_L or zone == Zone.FUEL_R:
		var k := zone - Zone.FUEL_L
		return 1.0 - fuel.liters[k] / maxf(fuel.capacity[k], 1e-3)
	return 0.5


## fire_p < 0: Brandchance aus dem Profil (alte Regel), sonst diese Wahrscheinlichkeit.
func _hit_zone(zone: int, damage: float, attacker: Node, fire_p: float) -> void:
	var before := hp[zone]
	_damage_zone(zone, damage)
	CombatEvents.bus().aircraft_damaged.emit(aircraft, zone, before - hp[zone], attacker)
	_on_hit_effects(zone, fire_p)
	_apply_modifiers()
	_check_destroyed()


func _damage_zone(zone: int, damage: float) -> void:
	if zone == Zone.WING_L or zone == Zone.WING_R or zone == Zone.TAIL:
		_legacy_struct(zone, damage)
		_sync_facade()
		return
	var before := hp[zone]
	hp[zone] = maxf(hp[zone] - damage, 0.0)
	if hp[zone] != before:
		_dirty = true
		zone_changed.emit(zone, hp_fraction(zone))


## Zufallswirkungen eines Treffers (Brand, klemmendes Ruder, Festfress-Timer).
func _on_hit_effects(zone: int, fire_p := -1.0) -> void:
	var f := hp_fraction(zone)
	match zone:
		Zone.ENGINE:
			# Schadensmodell P2: statt festem 90-s-Festfressen leckt der Block Öl
			if f < profile.engine_light_below and not engine_dead:
				oil_leak = maxf(oil_leak, profile.engine_oil_leak_lps)
			if f < profile.engine_heavy_below and f > 0.0 and rng.randf() < profile.engine_fire_chance:
				start_fire(Zone.ENGINE)
		Zone.FUEL_L, Zone.FUEL_R:
			if rng.randf() < (profile.tank_fire_chance if fire_p < 0.0 else fire_p):
				start_fire(zone)
		Zone.TAIL:
			if not _surf_tail.is_empty() and rng.randf() < profile.tail_stuck_chance * (1.0 - f):
				var i: int = _surf_tail[rng.randi_range(0, _surf_tail.size() - 1)]
				if modifiers.stuck.size() > i and modifiers.stuck[i] == 0:
					modifiers.set_stuck(i, rng.randf_range(-0.4, 0.4))


func hp_fraction(zone: int) -> float:
	return hp[zone] / maxf(hp_max[zone], 1e-3)


## Kompakter Zustand für KI/HUD: kleinster HP-Anteil aller Zonen (1 = heil, Paket 14).
func health_fraction() -> float:
	var m := 1.0
	for z in Zone.COUNT:
		m = minf(m, hp_fraction(z))
	return m


## Kritisch: brennt, Motor aus, Pilot verwundet oder eine Zone unter 35 %.
func is_critical() -> bool:
	return is_burning() or is_engine_failed() or pilot_state == PilotState.WOUNDED \
		or health_fraction() < 0.35


func is_burning(zone := -1) -> bool:
	if zone >= 0:
		return fire_time[zone] >= 0.0
	for z in Zone.COUNT:
		if fire_time[z] >= 0.0:
			return true
	return false


## Brand in einer Zone auslösen (nur Server).
func start_fire(zone: int) -> void:
	if Authority.is_server() and fire_time[zone] < 0.0 and hp[zone] > 0.0:
		fire_time[zone] = 0.0


func extinguish(zone := -1) -> void:
	for z in Zone.COUNT:
		if zone < 0 or z == zone:
			fire_time[z] = -1.0


func oil_leaking() -> bool:
	return (oil_leak > 0.0 and oil > 0.0) or hp_fraction(Zone.ENGINE) < profile.engine_light_below


func is_wing_broken(zone: int) -> bool:
	if zone != Zone.WING_L and zone != Zone.WING_R:
		return false
	var sd := "L" if zone == Zone.WING_L else "R"
	return hp[zone] <= 0.0 or part_off[layout.idx(StringName("wing_outer_" + sd))] != 0


func is_engine_failed() -> bool:
	return modifiers.engine_failed


# --- Tick ---------------------------------------------------------------------

func tick(dt: float) -> void:
	if not Authority.is_server():
		return
	elapsed += dt
	var t = _telemetry()
	# Treibstoff und Lecks
	for k in 2:
		var z := Zone.FUEL_L + k
		fuel.leak_lps[k] = profile.leak_max_lps * (1.0 - hp_fraction(z))
	# M3.11: Verbrauch nach abgegebener Wellenleistung (Anteil der Nennleistung) statt nach
	# Gashebel: über der Volldruckhöhe, mit Motorschaden oder Überhitzung weniger.
	var load: float = t.engine_power_fraction if t != null else 0.0
	fuel.tick(dt, load, not modifiers.engine_failed)
	# M3.11: Überhitzung -> Motorschaden (Zone Motor verliert HP je K über der Grenze)
	if t != null and aircraft != null and aircraft.get("data") != null:
		var ad = aircraft.data
		var over: float = float(t.coolant_temp) - float(ad.coolant_damage)
		if over > 0.0 and hp[Zone.ENGINE] > 0.0:
			_damage_zone(Zone.ENGINE, over * float(ad.coolant_damage_rate) * dt)
	# Schadensmodell P2: Kühlmittel- und Ölverlust
	if coolant_leak > 0.0 and coolant > 0.0:
		coolant = maxf(coolant - coolant_leak * dt, 0.0)
		_dirty = true
	if oil_leak > 0.0 and oil > 0.0:
		oil = maxf(oil - oil_leak * dt, 0.0)
		if oil <= 0.0 and oil_seize < 0.0 and not engine_dead:
			oil_seize = rng.randf_range(profile.oil_seize_min, profile.oil_seize_max)
	if oil_seize >= 0.0:
		oil_seize -= dt
		if oil_seize <= 0.0:
			oil_seize = -1.0
			engine_dead = true
			_dirty = true
	if profile.self_sealing_tanks:
		for k in 2:
			fuel.leak_lps[k] *= 1.0 - minf(dt / 20.0, 1.0) * 0.8
	# Festfressen
	if seize_timer >= 0.0:
		seize_timer -= dt
		if seize_timer <= 0.0:
			seize_timer = -1.0
			engine_dead = true
			_dirty = true
	if fuel.is_empty() != _fuel_empty:
		_fuel_empty = fuel.is_empty()
		_dirty = true
	if fuel.grade_mix != _power_mix:
		_dirty = true
	# Brand
	if is_burning():
		_tick_fire(dt, t)
	if pilot_state == PilotState.WOUNDED:
		# Tiefpass zeitbasiert (τ ≈ 0,33 s; bei 60 Hz wie vorher 0,95/0,05)
		var al := 1.0 - exp(-dt / 0.325)
		_wound_noise = _wound_noise * (1.0 - al) + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * al
	if t != null and not is_destroyed:
		_tick_overload(dt, float(t.g_load))
	if _dirty:
		_apply_modifiers()
		_check_destroyed()
	# M3.5: Sicherung für fallende Wracks – unter der Geländehöhe (Kachel ohne Kollision,
	# Tunneln bei hoher Fahrt) zählt als Aufschlag.
	if is_destroyed and outcome == Outcome.FLYING and aircraft is RigidBody3D and aircraft.is_inside_tree():
		var gp: Vector3 = aircraft.global_position
		if gp.y < WorldGround.height_at(gp.x, gp.z) + 0.3:
			_evaluate_ground_contact((aircraft as RigidBody3D).linear_velocity)
	# Bauchlandung ohne Kollisionsereignis (Kufenpunkte sind Strahlen, keine Körper)
	if outcome == Outcome.FLYING and t != null and t.belly_contact and t.gear_extension < 0.5:
		_evaluate_ground_contact((aircraft as RigidBody3D).linear_velocity if aircraft is RigidBody3D else Vector3.ZERO)


func _tick_fire(dt: float, t) -> void:
	var speed_kmh: float = t.airspeed * 3.6 if t != null else 0.0
	var p_out := 0.0
	if speed_kmh > profile.fire_extinguish_speed_kmh:
		p_out = 1.0 - pow(1.0 - profile.fire_extinguish_rate, dt)
	for z in Zone.COUNT:
		if fire_time[z] < 0.0:
			continue
		if p_out > 0.0 and rng.randf() < p_out:
			fire_time[z] = -1.0
			continue
		fire_time[z] += dt
		var dmg := profile.fire_dps * dt
		_damage_zone(z, dmg)
		_fire_acc[z] += dmg
		if _fire_acc[z] >= profile.fire_dps:   # gebündelt ~1×/s ins Ereignis-Log
			CombatEvents.bus().aircraft_damaged.emit(aircraft, z, _fire_acc[z], null)
			_fire_acc[z] = 0.0
		if fire_time[z] >= profile.fire_spread_time:
			if z == Zone.FUEL_L:
				start_fire(Zone.WING_L)
			elif z == Zone.FUEL_R:
				start_fire(Zone.WING_R)
		if hp[z] <= 0.0 and z != Zone.WING_L and z != Zone.WING_R:
			# Zone ausgebrannt; Tank: Treibstoff verloren
			if z == Zone.FUEL_L or z == Zone.FUEL_R:
				fuel.liters[z - Zone.FUEL_L] = 0.0
			fire_time[z] = -1.0


## Bruchlast beschädigter Flügel (Prüfung Waffen, Werte im DamageProfile).
func _tick_overload(dt: float, g: float) -> void:
	var ge := g if g >= 0.0 else -2.0 * g
	for p in layout.parts.size():
		if not layout.parts[p].load_bearing:
			continue
		var lim := part_break_g(p)
		if lim > 0.0 and ge > lim:
			_part_overload[p] += dt
			if _part_overload[p] >= profile.wing_overload_time:
				_part_overload[p] = 0.0
				detach_part(p)
				_sync_facade()
				_apply_modifiers()
				_check_destroyed()
				return
		else:
			_part_overload[p] = 0.0


## g-Last, bei der der Flügel bricht (0 = kein Bruch, intakt oder schon ab).
func wing_break_g(zone: int) -> float:
	if zone != Zone.WING_L and zone != Zone.WING_R:
		return 0.0
	return part_break_g(layout.idx(StringName("wing_root_" + ("L" if zone == Zone.WING_L else "R"))))


## Wirkung aller Zonen auf die FlightModifiers (vollständig neu berechnet, nur geklemmte
## Ruder bleiben erhalten). Intakt = exakt neutral.
func _apply_modifiers() -> void:
	_dirty = false
	var n := modifiers.lift.size()
	if n == 0:
		return
	for i in n:
		modifiers.lift[i] = 1.0
		modifiers.drag[i] = 0.0
		modifiers.control[i] = 1.0
	var holes := 0.0
	var miss_m := 0.0
	var miss_p := Vector3.ZERO
	# Bauteile -> Auftrieb/Widerstand (Lochfläche, Riss, abgetrennt)
	for p in layout.parts.size():
		var lp := layout.parts[p]
		holes += part_holes[p] if part_off[p] == 0 else 0.0
		if part_off[p] != 0:
			miss_m += lp.mass_kg
			miss_p += lp.center * lp.mass_kg
		for e in lp.surfaces:
			var i: int = e[0]
			if i >= n:
				continue
			var sh: float = e[1]
			if lp.is_control:
				if part_off[p] != 0:
					modifiers.control[i] = 0.0
				else:
					var lo := profile.tail_control_min if lp.zone == Zone.TAIL else 0.5
					modifiers.control[i] *= lerpf(lo, 1.0, part_integrity(p))
					var k := sh * 0.2 * (1.0 - part_skin[p])
					modifiers.lift[i] -= k * profile.wing_lift_loss
					modifiers.drag[i] += k * profile.wing_drag_max
				continue
			if part_off[p] != 0:
				modifiers.lift[i] -= sh
				continue
			var loss := 1.0 - part_skin[p]
			modifiers.lift[i] -= sh * profile.wing_lift_loss * loss
			modifiers.drag[i] += sh * profile.wing_drag_max * loss
			if lp.load_bearing and spar_fraction(p) < profile.crack_below:
				modifiers.lift[i] -= sh * 0.1
	for i in n:
		modifiers.lift[i] = maxf(modifiers.lift[i], 0.0)
		if modifiers.lift[i] <= 0.0:
			modifiers.drag[i] = 0.0
	# Steuerseile
	for k in [Sys.CABLE_PITCH, Sys.CABLE_YAW, Sys.CABLE_ROLL_L, Sys.CABLE_ROLL_R]:
		if sys_hp[k] <= 0.0:
			for i in _cable_surfaces(k):
				if i < n:
					modifiers.control[i] = 0.0
	# Motor
	var fe := hp_fraction(Zone.ENGINE)
	var pm := 1.0
	if fe < profile.engine_heavy_below:
		pm = profile.engine_heavy_power
	elif fe < profile.engine_light_below:
		pm = profile.engine_light_power
	modifiers.engine_power_mul = pm * fuel.power_mul()   # M3: Ersatzbenzin
	_power_mix = fuel.grade_mix
	modifiers.engine_failed = engine_dead or hp[Zone.ENGINE] <= 0.0 or fuel.is_empty() \
		or outcome == Outcome.CRASHED
	# Kühlmittel (Schadensmodell P2)
	var cf := coolant_fraction()
	modifiers.cooling_mul = clampf((cf - profile.cooling_zero_frac)
			/ maxf(profile.cooling_full_frac - profile.cooling_zero_frac, 1e-3), 0.0, 1.0)
	modifiers.coolant_mass_mul = 0.3 + 0.7 * cf
	modifiers.gear_failed[0] = 1 if gear_failed(true) else 0
	modifiers.gear_failed[1] = 1 if gear_failed(false) else 0
	modifiers.missing_mass_kg = miss_m
	modifiers.missing_mass_pos = miss_p / miss_m if miss_m > 0.0 else Vector3.ZERO
	# Einschusslöcher: echte Lochfläche + alter Zonen-Anteil (Zonen-Treffer ohne Geschossart)
	var zones := 0.0
	for z in Zone.COUNT:
		zones += 1.0 - hp_fraction(z)
	var extra := profile.hole_cd * holes + profile.hole_drag_area * zones
	modifiers.extra_drag_area = extra if extra > 0.0 else 0.0
	# Pilot
	if pilot_state == PilotState.OK and hp_fraction(Zone.COCKPIT) < profile.wounded_below * wound_mul and hp[Zone.COCKPIT] > 0.0:
		pilot_state = PilotState.WOUNDED


func _check_destroyed() -> void:
	if is_destroyed:
		return
	if hp[Zone.WING_L] <= 0.0 or hp[Zone.WING_R] <= 0.0 \
			or is_part_detached(&"wing_outer_L") or is_part_detached(&"wing_outer_R"):
		_destroy(CombatEvents.Cause.WING_BROKEN)
	elif hp[Zone.COCKPIT] <= 0.0 and pilot_state != PilotState.EJECTED:
		pilot_state = PilotState.DEAD
		_set_pilot_alive(false)
		_destroy(CombatEvents.Cause.PILOT_KILLED)
	elif hp[Zone.TAIL] <= 0.0:
		# Paket 14: Leitwerk/Heck ab zählt als Abschuss (Flugzeug nicht mehr steuerbar).
		_destroy(CombatEvents.Cause.UNKNOWN)
	elif pitch_control_lost() or (is_part_detached(&"stab_L") and is_part_detached(&"stab_R")):
		# Schadensmodell P2/P3: Höhensteuerung weg (Seil, beide Ruder/Höhenleitwerkshälften ab)
		_destroy(CombatEvents.Cause.CONTROLS)
	elif outcome == Outcome.FLYING and (engine_dead or hp[Zone.ENGINE] <= 0.0 or (fuel.is_empty() and _tank_shot())) \
			and credited_attacker() != null:
		# Schadensmodell P2 (§4.12 „kampfunfähig“): Motor durch Feindeinwirkung fest/zerstört ->
		# Abschuss (Ursache Motor). Gleitflug und Bauchlandung bleiben möglich.
		# P8: auch Motorstillstand, weil der Treibstoff aus zerschossenen Tanks ausgelaufen ist
		# (vorher kein Abschuss: das antriebslose Wrack glitt in den Boden und zählte im
		# KI-Duell als Bodenkollision, Seed 1009).
		_destroy(CombatEvents.Cause.ENGINE)
	elif profile.structure_hp > 0.0 and total_damage() >= profile.structure_hp:
		_destroy(CombatEvents.Cause.WING_BROKEN)


## Ein Tank hat Treffer abbekommen (Leck durch Feindeinwirkung).
func _tank_shot() -> bool:
	return hp[Zone.FUEL_L] < hp_max[Zone.FUEL_L] or hp[Zone.FUEL_R] < hp_max[Zone.FUEL_R]


## Summe des Schadens über alle Zonen (HP).
func total_damage() -> float:
	var s := 0.0
	for z in Zone.COUNT:
		s += hp_max[z] - hp[z]
	return s


## Abschuss melden (nur einmal je Flug). Kredit: letzter Schütze im Zeitfenster.
func _destroy(cause: int) -> void:
	if is_destroyed or not Authority.is_server():
		return
	is_destroyed = true
	killer = credited_attacker()
	if killer != null and _is_friendly(killer):
		cause = CombatEvents.Cause.FRIENDLY
	destroy_cause = cause
	destroyed.emit(cause, killer)
	CombatEvents.bus().aircraft_destroyed.emit(aircraft, killer, cause)


## Letzter Schütze, wenn sein Treffer höchstens MatchRules.kill_credit_window zurückliegt.
func credited_attacker() -> Node:
	if last_attacker == null or not is_instance_valid(last_attacker) or last_hit_time < 0.0:
		return null
	if elapsed - last_hit_time > MatchRules.kill_credit_window:
		# Schadensmodell P2: verzögert kritisch (Kühler/Öl/Brand/Seil) behält den Kredit
		if critical_attacker != null and is_instance_valid(critical_attacker):
			return critical_attacker
		return null
	return last_attacker


## Mitwirkende im Kreditfenster ohne den Abschießenden (Beteiligung).
func assists() -> Array:
	var out := []
	for a in contributors:
		if is_instance_valid(a) and a != killer and elapsed - float(contributors[a]) <= MatchRules.kill_credit_window:
			out.append(a)
	return out


# --- Schadensmodell P2/P3: Bauteile und Systeme ----------------------------------

func _reset_parts() -> void:
	var n := layout.parts.size()
	part_skin.resize(n)
	part_skin.fill(1.0)
	part_spar.resize(n)
	for i in n:
		part_spar[i] = layout.parts[i].spar_hp
	part_holes.resize(n)
	part_holes.fill(0.0)
	part_off.resize(n)
	part_off.fill(0)
	_part_overload.resize(n)
	_part_overload.fill(0.0)
	sys_hp.resize(Sys.COUNT)
	for k in Sys.COUNT:
		sys_hp[k] = layout.systems[k].hp
	coolant = profile.coolant_l
	coolant_leak = 0.0
	oil = profile.oil_l
	oil_leak = 0.0
	oil_seize = -1.0
	critical_attacker = null


func part_id(i: int) -> StringName:
	return layout.parts[i].id


func is_part_detached(id: StringName) -> bool:
	var i := layout.idx(id)
	return i >= 0 and part_off[i] != 0


func spar_fraction(i: int) -> float:
	return part_spar[i] / maxf(layout.parts[i].spar_hp, 1e-3)


## Bauteil-Unversehrtheit 0..1 (0 = ab).
func part_integrity(i: int) -> float:
	if part_off[i] != 0:
		return 0.0
	return minf(part_skin[i], spar_fraction(i))


func system_ok(k: int) -> bool:
	match k:
		Sys.ENGINE:
			return hp[Zone.ENGINE] > 0.0 and not engine_dead
		Sys.PILOT:
			return hp[Zone.COCKPIT] > 0.0
		Sys.FUEL_L:
			return hp[Zone.FUEL_L] > 0.0
		Sys.FUEL_R:
			return hp[Zone.FUEL_R] > 0.0
	return sys_hp[k] > 0.0


## Waffe an der Einbaulage x (lokal; links < 0) einsatzbereit? (WeaponSystem)
func gun_ok(x: float) -> bool:
	var k := Sys.GUN_L if x < 0.0 else Sys.GUN_R
	var part := layout.systems[k].part
	return sys_hp[k] > 0.0 and (part < 0 or part_off[part] == 0)


func gear_failed(left: bool) -> bool:
	var k := Sys.GEAR_L if left else Sys.GEAR_R
	return sys_hp[k] <= 0.0 or part_off[layout.systems[k].part] != 0


func coolant_leaking() -> bool:
	return coolant_leak > 0.0 and coolant > 0.0


func coolant_fraction() -> float:
	return coolant / maxf(profile.coolant_l, 1e-3)


func oil_fraction() -> float:
	return oil / maxf(profile.oil_l, 1e-3)


## Steuerachse lose (Seil gerissen): &"pitch", &"yaw", &"roll_L", &"roll_R".
func cable_cut(axis: StringName) -> bool:
	match axis:
		&"pitch":
			return sys_hp[Sys.CABLE_PITCH] <= 0.0
		&"yaw":
			return sys_hp[Sys.CABLE_YAW] <= 0.0
		&"roll_L":
			return sys_hp[Sys.CABLE_ROLL_L] <= 0.0
		&"roll_R":
			return sys_hp[Sys.CABLE_ROLL_R] <= 0.0
	return false


## Höhensteuerung verloren (Seil, beide Ruder oder beide Höhenleitwerkshälften ab).
func pitch_control_lost() -> bool:
	if cable_cut(&"pitch"):
		return true
	var el := part_off[layout.idx(&"elevator_L")] != 0 and part_off[layout.idx(&"elevator_R")] != 0
	return el


## Schaden an einem System (nur Server). amount in HP; Folgen (Leck, Ausfall) hier.
func _damage_system(k: int, amount: float, attacker: Node, fire_p := -1.0, blast := false) -> void:
	if amount <= 0.0:
		return
	match k:
		Sys.ENGINE:
			_damage_zone(Zone.ENGINE, amount * (1.0 if blast else profile.engine_dmg_mul))
			_on_hit_effects(Zone.ENGINE, -1.0)
			return
		Sys.PILOT:
			# Körpertreffer streuen stark (Geschoss), Splitter/Druck weniger
			var lo := profile.pilot_blast_min if blast else profile.pilot_dmg_min
			var hi := profile.pilot_blast_max if blast else profile.pilot_dmg_max
			_damage_zone(Zone.COCKPIT, amount * _hrng.randf_range(lo, hi) + (0.0 if blast else profile.pilot_dmg_add))
			return
		Sys.FUEL_L, Sys.FUEL_R:
			var z := Zone.FUEL_L if k == Sys.FUEL_L else Zone.FUEL_R
			_damage_zone(z, amount)
			# P8: schweres Leck (Tank halb zerschossen) läuft trotz Selbstabdichtung leer ->
			# verzögert kritisch (Kredit bleibt, wenn der Motor trocken stehen bleibt)
			if hp_fraction(z) <= 0.5:
				_mark_critical(attacker)
			if fire_p >= 0.0 and _hrng.randf() < fire_p:
				start_fire(z)
				_mark_critical(attacker)
			return
	var before := sys_hp[k]
	if before <= 0.0:
		return
	sys_hp[k] = maxf(before - amount, 0.0)
	_dirty = true
	var scale := clampf(sqrt(amount / 10.0), 0.7, 2.0)
	match k:
		Sys.RADIATOR:
			coolant_leak += profile.coolant_leak_per_hit * scale + (0.1 if sys_hp[k] <= 0.0 and before > 0.0 else 0.0)
			_mark_critical(attacker)
		Sys.OIL:
			oil_leak += profile.oil_leak_per_hit * scale + (0.15 if sys_hp[k] <= 0.0 else 0.0)
			if fire_p > 0.0 and _hrng.randf() < fire_p * 0.5:
				start_fire(Zone.ENGINE)
			_mark_critical(attacker)
	if sys_hp[k] <= 0.0:
		_on_system_failed(k, attacker)


func _on_system_failed(k: int, attacker: Node) -> void:
	match k:
		Sys.CABLE_PITCH, Sys.CABLE_YAW, Sys.CABLE_ROLL_L, Sys.CABLE_ROLL_R:
			_mark_critical(attacker)
			if _hrng.randf() < profile.cable_stuck_chance:
				for i in _cable_surfaces(k):
					if modifiers.stuck.size() > i and modifiers.stuck[i] == 0:
						modifiers.set_stuck(i, _hrng.randf_range(-0.3, 0.3))
	system_failed.emit(k)


## Flächen, deren Ruder am Seil k hängen.
func _cable_surfaces(k: int) -> Array:
	if _cable_cache.has(k):
		return _cable_cache[k]
	var out := []
	var d = aircraft.get("data")
	var surfaces = d.get("surfaces") if d != null else null
	if surfaces is Array:
		for i in surfaces.size():
			var s = surfaces[i]
			var ax: int = s.control_axis
			match k:
				Sys.CABLE_PITCH:
					if ax == AeroSurfaceDef.ControlAxis.PITCH:
						out.append(i)
				Sys.CABLE_YAW:
					if ax == AeroSurfaceDef.ControlAxis.YAW:
						out.append(i)
				Sys.CABLE_ROLL_L, Sys.CABLE_ROLL_R:
					if ax == AeroSurfaceDef.ControlAxis.ROLL and ((s.position.x < 0.0) == (k == Sys.CABLE_ROLL_L)):
						out.append(i)
	_cable_cache[k] = out
	return out


## Kennung der zeitabhängigen Bedrohungen (TtkSim: Prognose nur neu rechnen, wenn sie sich ändert).
func threat_signature() -> Array:
	return [coolant_leak, oil_leak, oil_seize, fire_time.duplicate(), fuel.leak_lps.duplicate(),
		hp[Zone.ENGINE], engine_dead, seize_timer]


func _mark_critical(attacker: Node) -> void:
	if attacker != null and attacker != aircraft and not _is_friendly(attacker):
		critical_attacker = attacker


## Haut eines Bauteils: Loch der Fläche a (m²).
func _hole(p: int, a: float) -> void:
	if p < 0 or part_off[p] != 0 or a <= 0.0:
		return
	part_holes[p] += a
	if _cur_ev != null:
		_mark_holes.append([p, a])
	part_skin[p] = maxf(part_skin[p] - a / maxf(layout.parts[p].hole_cap, 1e-4), 0.0)
	_dirty = true


## Holm eines Bauteils (bei 0 abgetrennt, mit Kaskade).
func _spar(p: int, amount: float) -> void:
	if p < 0 or part_off[p] != 0 or amount <= 0.0:
		return
	part_spar[p] = maxf(part_spar[p] - amount, 0.0)
	_dirty = true
	if part_spar[p] <= 0.0 and layout.parts[p].detachable:
		detach_part(p)


## Bauteil p mit allen Kindern abtrennen (nur Server). Rückgabe: Anzahl neu abgetrennter Teile.
func detach_part(p: int) -> int:
	if p < 0 or part_off[p] != 0:
		return 0
	var n := 0
	for q in layout.subtree(p):
		if part_off[q] == 0:
			part_off[q] = 1
			n += 1
	part_spar[p] = 0.0
	_dirty = true
	if _cur_ev != null:
		_cur_ev.flags |= DamageEvent.FLAG_DETACH
		_cur_ev.part = layout.parts[p].id
		_cur_ev.part_index = p
	emit_signal(&"part_detached", layout.parts[p].id)
	return n


## Alte Zonen-Treffer (ohne Geschossart) und Brand auf Flügel/Leitwerk: auf die tragenden
## Bauteile verteilen, so dass die Fassade genau um damage/hp_max fällt.
func _legacy_struct(zone: int, damage: float) -> void:
	var f := damage / maxf(hp_max[zone], 1e-3)
	if zone == Zone.WING_L or zone == Zone.WING_R:
		var sd := "L" if zone == Zone.WING_L else "R"
		var root := layout.idx(StringName("wing_root_" + sd))
		for id in ["wing_root_", "wing_outer_", "wingtip_"]:
			var q := layout.idx(StringName(id + sd))
			if part_off[q] == 0:
				part_skin[q] = maxf(part_skin[q] - f, 0.0)
		_spar(root, f * layout.parts[root].spar_hp)
		# alte Regel: unter aileron_off_below fällt das Querruder aus (Gestänge)
		_sync_facade()
		if hp_fraction(zone) < profile.aileron_off_below:
			sys_hp[Sys.CABLE_ROLL_L if zone == Zone.WING_L else Sys.CABLE_ROLL_R] = 0.0
	else:
		var rear := layout.idx(&"fus_rear")
		for id in [&"stab_L", &"stab_R", &"elevator_L", &"elevator_R", &"fin", &"rudder"]:
			var q := layout.idx(id)
			if part_off[q] == 0:
				part_skin[q] = maxf(part_skin[q] - f, 0.0)
				part_spar[q] = maxf(part_spar[q] - f * layout.parts[q].spar_hp, 0.0)
		_spar(rear, f * layout.parts[rear].spar_hp)
	_dirty = true


## Fassade: Zonen-HP von Flügeln und Leitwerk aus den Bauteilen.
func _sync_facade() -> void:
	for side in 2:
		var z := Zone.WING_L + side
		var sd := "L" if side == 0 else "R"
		var root := layout.idx(StringName("wing_root_" + sd))
		var outer := layout.idx(StringName("wing_outer_" + sd))
		var tip := layout.idx(StringName("wingtip_" + sd))
		var f := 0.0
		if part_off[root] == 0:
			var skin := (part_skin[root] * 2.0 + part_skin[outer] + part_skin[tip]) / 4.0
			f = minf(spar_fraction(root), 0.25 + 0.75 * skin)
			if part_off[outer] != 0:
				f = minf(f, 0.35)
			elif part_off[tip] != 0:
				f = minf(f, 0.8)
		_set_hp(z, f * hp_max[z])
	var rear := layout.idx(&"fus_rear")
	var ft := 0.0
	if part_off[rear] == 0:
		var sum := 0.0
		var ids := [&"stab_L", &"stab_R", &"elevator_L", &"elevator_R", &"fin", &"rudder"]
		for id in ids:
			sum += part_integrity(layout.idx(id))
		ft = minf(spar_fraction(rear), 0.3 + 0.7 * sum / ids.size())
	_set_hp(Zone.TAIL, ft * hp_max[Zone.TAIL])


func _set_hp(z: int, v: float) -> void:
	if absf(hp[z] - v) > 1e-4:
		hp[z] = v
		zone_changed.emit(z, hp_fraction(z))


## Bruchlast eines tragenden Bauteils (0 = bricht nicht: intakt oder schon ab).
func part_break_g(p: int) -> float:
	var f := spar_fraction(p)
	if part_off[p] != 0 or not layout.parts[p].load_bearing or f >= profile.wing_weak_below \
			or profile.wing_weak_below <= 0.0:
		return 0.0
	return lerpf(profile.wing_break_g_min, profile.wing_break_g_max, f / profile.wing_weak_below)


## Kampfunfähig/abgeschossen: Grund in Worten (Statistik TtkSim).
func disable_reason() -> String:
	if pilot_state == PilotState.DEAD or hp[Zone.COCKPIT] <= 0.0:
		return "Pilot"
	if is_destroyed and destroy_cause == CombatEvents.Cause.CONTROLS:
		return "Steuerung"
	if is_destroyed and destroy_cause == CombatEvents.Cause.WING_BROKEN:
		return "Brand" if is_burning(Zone.WING_L) or is_burning(Zone.WING_R) else "Flügel ab"
	if is_destroyed and destroy_cause == CombatEvents.Cause.UNKNOWN:
		return "Leitwerk ab"
	if is_destroyed and destroy_cause == CombatEvents.Cause.FIRE:
		return "Brand"
	if modifiers.engine_failed:
		if fuel.is_empty():
			return "Treibstoff"
		if coolant <= profile.coolant_l * profile.cooling_zero_frac + 0.01 and coolant_leak > 0.0:
			return "Kühler"
		if oil <= 0.0:
			return "Öl"
		if is_burning():
			return "Brand"
		return "Motor"
	if is_destroyed:
		return CombatEvents.Cause.keys()[destroy_cause]
	return "-"


## Punkt-Box-Abstand (m).
static func _dist_box(pt: Vector3, b: AABB) -> float:
	var c := pt.clamp(b.position, b.end)
	return c.distance_to(pt)


# --- Pilot --------------------------------------------------------------------

func filter_intent(intent: PilotIntent, _dt: float) -> void:
	match pilot_state:
		PilotState.OK:
			return
		PilotState.WOUNDED:
			var k := profile.wound_input_mul
			var nz := profile.wound_noise
			intent.pitch = clampf(intent.pitch * k + _wound_noise.x * nz * 4.0, -1.0, 1.0)
			intent.roll = clampf(intent.roll * k + _wound_noise.y * nz * 4.0, -1.0, 1.0)
			intent.yaw = clampf(intent.yaw * k + _wound_noise.z * nz * 4.0, -1.0, 1.0)
		_:
			# Kein Pilot mehr am Steuer: Ruder lose, Waffen aus, Gas bleibt stehen.
			var thr := intent.throttle
			var t = _telemetry()
			if t != null:
				thr = t.throttle_actual
			# M3.5: Pilot sackt zusammen -> Knüppel leicht nach vorn/seitlich (Spiralsturz),
			# damit ein führerloses Flugzeug sicher abstürzt statt ewig weiterzufliegen.
			intent.pitch = -0.12 if pilot_state == PilotState.DEAD else 0.0
			intent.roll = 0.15 if pilot_state == PilotState.DEAD else 0.0
			intent.yaw = 0.0
			intent.throttle = thr
			intent.fire_primary = false
			intent.fire_secondary = false
			intent.eject = false


## Notausstieg nur bei schwerem Schaden oder Feuer (GDD §6.3): Motorausfall, Brand,
## Leitwerk/Tragwerk kritisch, klemmendes Ruder, Pilot verwundet, oder bereits abgeschossen.
func can_eject() -> bool:
	if pilot_state == PilotState.DEAD or pilot_state == PilotState.EJECTED or outcome != Outcome.FLYING:
		return false
	if is_destroyed or pilot_state == PilotState.WOUNDED or is_burning():
		return true
	if modifiers.engine_failed or hp_fraction(Zone.ENGINE) < profile.engine_heavy_below:
		return true
	if hp_fraction(Zone.TAIL) < profile.tail_critical_below:
		return true
	if hp_fraction(Zone.WING_L) < profile.aileron_off_below or hp_fraction(Zone.WING_R) < profile.aileron_off_below:
		return true
	for s in modifiers.stuck:
		if s != 0:
			return true
	return false


## Pilot verwundet. HUD-Vignette, Spotting.
func pilot_wounded() -> bool:
	return pilot_state == PilotState.WOUNDED


func pilot_aboard() -> bool:
	return pilot_state == PilotState.OK or pilot_state == PilotState.WOUNDED


func _on_eject_requested(_a: Node, allowed: bool) -> void:
	if allowed:
		eject()


## Notausstieg ausführen (nur Server, nur wenn can_eject()). Abschuss mit Ursache EJECTED,
## falls das Flugzeug noch nicht abgeschossen war; der Kredit geht an den letzten Schützen.
func eject(force := false) -> bool:
	if not Authority.is_server() or (not force and not can_eject()) or not pilot_aboard():
		return false
	pilot_state = PilotState.EJECTED
	var rec: PilotRecord = aircraft.get("pilot")
	var t = _telemetry()
	var agl: float = t.height_agl if t != null else 1000.0
	if rec != null:
		rec.on_ejected()
	parachute = Parachute.spawn_from(aircraft, rec, agl >= profile.eject_min_agl)
	ejected.emit(parachute)
	CombatEvents.bus().pilot_ejected.emit(aircraft, rec)
	_destroy(CombatEvents.Cause.EJECTED)
	return true


func _set_pilot_alive(v: bool) -> void:
	var rec: PilotRecord = aircraft.get("pilot")
	if rec != null and not v:
		rec.on_killed()


# --- Bodenberührung -------------------------------------------------------------

func on_impact(body: Node, velocity: Vector3) -> void:
	if not Authority.is_server() or outcome != Outcome.FLYING:
		return
	if body != null and body.get("damage") is DamageModel:
		# Zusammenstoß in der Luft
		var other_v: Vector3 = body.linear_velocity if body is RigidBody3D else Vector3.ZERO
		if (velocity - other_v).length() > 15.0:
			hp[Zone.WING_L if rng.randf() < 0.5 else Zone.WING_R] = 0.0
			_apply_modifiers()
			_check_destroyed()
		return
	_evaluate_ground_contact(velocity)


## Bauchlandung (langsam, flach, geringe Querlage) -> Pilot überlebt; sonst Absturz.
func _evaluate_ground_contact(velocity: Vector3) -> void:
	var speed := velocity.length()
	if speed < profile.impact_ignore_speed and not is_destroyed:
		return
	# Paket 14: Nase/Rumpf streift beim Bremsen mit Rädern am Boden (Kopfstand-Ansatz) –
	# kein Absturz, solange langsam und das Fahrwerk trägt.
	var tel = _telemetry()
	if not is_destroyed and tel != null and tel.wheels_in_contact > 0 and speed < 20.0 \
			and absf(velocity.y) < 3.0:
		return
	var bank := 0.0
	if aircraft is Node3D:
		var up := aircraft.global_transform.basis.y
		bank = rad_to_deg(acos(clampf(up.dot(Vector3.UP), -1.0, 1.0)))
	var gentle := speed < profile.belly_max_speed and -velocity.y < profile.belly_max_sink \
		and bank < profile.belly_max_bank_deg and hp[Zone.WING_L] > 0.0 and hp[Zone.WING_R] > 0.0
	if gentle:
		outcome = Outcome.BELLY_LANDED
		# Bodenberührung kurz nach einem Treffer zählt als Abschuss (Pilot lebt).
		if credited_attacker() != null:
			_destroy(CombatEvents.Cause.CRASH)
	else:
		outcome = Outcome.CRASHED
		crash_reason = _crash_reason_of(speed, -velocity.y, bank)
		if pilot_aboard():
			pilot_state = PilotState.DEAD
			_set_pilot_alive(false)
		_destroy(CombatEvents.Cause.CRASH)
		extinguish()
	_apply_modifiers()
	grounded.emit(outcome)


# --- Hilfen -------------------------------------------------------------------

## Warum war die Bodenberührung ein Absturz? (Grenzen der sanften Bauchlandung aus dem Profil)
func _crash_reason_of(speed: float, sink: float, bank: float) -> String:
	if hp[Zone.WING_L] <= 0.0 or hp[Zone.WING_R] <= 0.0:
		return "Tragfläche verloren"
	if speed >= profile.belly_max_speed:
		return "zu schnell (%d km/h, Bauchlandung bis %d km/h)" % [roundi(speed * 3.6), roundi(profile.belly_max_speed * 3.6)]
	if sink >= profile.belly_max_sink:
		return "zu hart (Sinken %.0f m/s, bis %.0f m/s)" % [sink, profile.belly_max_sink]
	if bank >= profile.belly_max_bank_deg:
		return "Querlage %d° (bis %d°)" % [roundi(bank), roundi(profile.belly_max_bank_deg)]
	return "Bodenberührung"


func _telemetry():
	var f = aircraft.get("flight")
	return f.telemetry if f != null else null


func _is_friendly(attacker: Node) -> bool:
	if attacker == null or attacker == aircraft or not is_instance_valid(attacker):
		return false
	var n = attacker.get("nation_id")
	var own = aircraft.get("nation_id")
	return n is int and own is int and Nations.is_friendly(own, n)


## Kompakter Zustand: HP[7], zerstört, Brand-Bits, Pilotzustand, Ausgang, Treibstoff L/R, Motor tot.
func to_array() -> PackedFloat32Array:
	var a := hp.duplicate()
	a.append(1.0 if is_destroyed else 0.0)
	var bits := 0
	for z in Zone.COUNT:
		if fire_time[z] >= 0.0:
			bits |= 1 << z
	a.append(float(bits))
	a.append(float(pilot_state))
	a.append(float(outcome))
	a.append_array(fuel.to_array())
	a.append(1.0 if engine_dead else 0.0)
	return a


## Schadensmodell P0: vollständiger Zustand (Messbasis TtkSim: Prognose „kampfunfähig in 120 s“
## ohne weitere Treffer; später spätes Beitreten im Netz). Tiefe Kopie, keine Knoten.
func get_state() -> Dictionary:
	return {
		"hp": hp.duplicate(), "is_destroyed": is_destroyed, "destroy_cause": destroy_cause,
		"elapsed": elapsed, "last_hit_time": last_hit_time, "pilot_state": pilot_state,
		"outcome": outcome, "fire_time": fire_time.duplicate(), "fire_acc": _fire_acc.duplicate(),
		"seize_timer": seize_timer, "engine_dead": engine_dead, "rng": rng.state,
		"wound_noise": _wound_noise, "overload": _overload.duplicate(),
		"fuel": [fuel.liters.duplicate(), fuel.leak_lps.duplicate(), fuel.leaked_total, fuel.grade_mix],
		"stuck": modifiers.stuck.duplicate(), "stuck_value": modifiers.stuck_value.duplicate(),
		"fuel_empty": _fuel_empty,
		"parts": [part_skin.duplicate(), part_spar.duplicate(), part_holes.duplicate(),
				part_off.duplicate(), _part_overload.duplicate()],
		"sys": sys_hp.duplicate(),
		"fluids": [coolant, coolant_leak, oil, oil_leak, oil_seize],
	}


## Gegenstück zu get_state() (killer/last_attacker bleiben unverändert). Rechnet die Modifier neu.
func set_state(s: Dictionary) -> void:
	hp = (s.hp as PackedFloat32Array).duplicate()
	is_destroyed = s.is_destroyed
	destroy_cause = s.destroy_cause
	elapsed = s.elapsed
	last_hit_time = s.last_hit_time
	pilot_state = s.pilot_state
	outcome = s.outcome
	fire_time = (s.fire_time as PackedFloat32Array).duplicate()
	_fire_acc = (s.fire_acc as PackedFloat32Array).duplicate()
	seize_timer = s.seize_timer
	engine_dead = s.engine_dead
	rng.state = s.rng
	_wound_noise = s.wound_noise
	_overload = (s.overload as PackedFloat32Array).duplicate()
	fuel.liters = (s.fuel[0] as PackedFloat32Array).duplicate()
	fuel.leak_lps = (s.fuel[1] as PackedFloat32Array).duplicate()
	fuel.leaked_total = s.fuel[2]
	fuel.grade_mix = s.fuel[3]
	_fuel_empty = s.fuel_empty
	modifiers.stuck = (s.stuck as PackedByteArray).duplicate()
	modifiers.stuck_value = (s.stuck_value as PackedFloat32Array).duplicate()
	if s.has("parts"):
		var was_off := part_off.duplicate()
		part_skin = (s.parts[0] as PackedFloat32Array).duplicate()
		part_spar = (s.parts[1] as PackedFloat32Array).duplicate()
		part_holes = (s.parts[2] as PackedFloat32Array).duplicate()
		part_off = (s.parts[3] as PackedByteArray).duplicate()
		_part_overload = (s.parts[4] as PackedFloat32Array).duplicate()
		sys_hp = (s.sys as PackedFloat32Array).duplicate()
		coolant = s.fluids[0]
		coolant_leak = s.fluids[1]
		oil = s.fluids[2]
		oil_leak = s.fluids[3]
		oil_seize = s.fluids[4]
		for p in part_off.size():
			if part_off[p] != 0 and (p >= was_off.size() or was_off[p] == 0):
				emit_signal(&"part_detached", layout.parts[p].id)
	_apply_modifiers()


## Schadensmodell P0: Läuft ein zeitabhängiger Vorgang, der das Flugzeug ohne weitere Treffer
## noch kampfunfähig machen kann (Brand, Festfressen, Lecks)? Sonst ist die 120-s-Prognose
## überflüssig (TtkSim spart Rechenzeit).
func has_pending_threat() -> bool:
	return is_burning() or seize_timer >= 0.0 or fuel.is_leaking() or coolant_leaking() \
		or (oil_leak > 0.0 and oil > 0.0) or oil_seize >= 0.0


## Kampfunfähig: abgeschossen oder Motor steht (Abschuss-Definition der Zieltabelle §4.12).
func is_disabled() -> bool:
	return is_destroyed or modifiers.engine_failed or pilot_state == PilotState.DEAD


## Schadensmodell P8: Der Pilot kennt seinen eigenen Zustand (Instrumente, Warnlampen,
## Ruderdruck): Kühler-/Ölleck, schwer leckender Tank, loses Steuerseil, fehlendes Bauteil oder
## Verwundung -> beschädigt heimfliegen (Kampf-KI RETREAT, Platz-KI RTB).
func needs_return() -> bool:
	if coolant_leaking() or (oil_leak > 0.0 and oil > 0.0) or pilot_state == PilotState.WOUNDED:
		return true
	if hp_fraction(Zone.FUEL_L) <= 0.5 or hp_fraction(Zone.FUEL_R) <= 0.5:
		return true
	for k in [Sys.CABLE_YAW, Sys.CABLE_ROLL_L, Sys.CABLE_ROLL_R]:
		if sys_hp[k] <= 0.0:
			return true
	for i in layout.parts.size():
		if part_off[i] != 0:
			return true
	return false


## Schadensmodell P8: Was ein Beobachter von außen am Flugzeug erkennt (KI-Wahrnehmung, kein
## Allwissen): Fahnen wie DamageFx (Glykol, Öl, Kraftstoff, Stärke nach Leckrate), Flammen,
## stehender Propeller, fehlende Bauteile, ausgestiegener Pilot. Löcher und innere Systeme
## (Seile, Holm-HP, Pilot verwundet) sieht man nicht. Werte auch auf Clients gültig, soweit
## der Zustand dort ankommt (P7).
const SEEN_GLYCOL := 1
const SEEN_OIL := 2
const SEEN_FUEL := 4
const SEEN_FIRE := 8
const SEEN_PROP_STOPPED := 16
const SEEN_WING_PART_OFF := 32
const SEEN_TAIL_PART_OFF := 64
const SEEN_PILOT_OUT := 128


## Bitmaske SEEN_* (siehe oben).
func observed_flags() -> int:
	var f := 0
	if outcome == Outcome.CRASHED:
		return f
	if coolant_leaking():
		f |= SEEN_GLYCOL
	if oil_leaking():
		f |= SEEN_OIL
	for k in 2:
		if fuel.leak_lps[k] > 0.0 and fuel.liters[k] > 0.0:
			f |= SEEN_FUEL
	if is_burning():
		f |= SEEN_FIRE
	if modifiers.engine_failed:
		f |= SEEN_PROP_STOPPED
	for i in layout.parts.size():
		if part_off[i] == 0:
			continue
		if layout.parts[i].zone == Zone.TAIL:
			f |= SEEN_TAIL_PART_OFF
		elif layout.parts[i].zone == Zone.WING_L or layout.parts[i].zone == Zone.WING_R:
			f |= SEEN_WING_PART_OFF
	if pilot_state == PilotState.EJECTED:
		f |= SEEN_PILOT_OUT
	return f


## Dichte der Glykolfahne 0..1 (= DamageFx glycol.amount_ratio), 0 ohne Leck.
func glycol_plume() -> float:
	return clampf(0.3 + coolant_leak * 1.4, 0.3, 1.0) if coolant_leaking() else 0.0


## Dichte der Ölfahne 0..1 (= DamageFx oil.amount_ratio), 0 ohne Leck.
func oil_plume() -> float:
	return clampf(0.35 + oil_leak * 3.0, 0.35, 1.0) if oil_leaking() else 0.0


## Stärke der dichtesten Fahne 0..1 (wie DamageFx.amount_ratio).
func observed_plume() -> float:
	var s := maxf(glycol_plume(), oil_plume())
	for k in 2:
		if fuel.leak_lps[k] > 0.0 and fuel.liters[k] > 0.0:
			s = maxf(s, clampf(0.3 + fuel.leak_lps[k] / maxf(profile.leak_max_lps, 0.1), 0.3, 1.0))
	if is_burning():
		s = 1.0
	return s


func from_array(a: PackedFloat32Array) -> void:
	for i in mini(a.size(), Zone.COUNT):
		if i == Zone.WING_L or i == Zone.WING_R or i == Zone.TAIL:
			# Fassade -> Bauteile (bis P7 das Bauteil-Delta überträgt): Zone neu aufbauen
			if absf(hp[i] - a[i]) > 1e-3:
				_rebuild_zone(i, a[i])
		else:
			hp[i] = a[i]
	if a.size() > Zone.COUNT:
		is_destroyed = a[Zone.COUNT] > 0.5
	if a.size() >= Zone.COUNT + 7:
		var bits := int(a[Zone.COUNT + 1])
		for z in Zone.COUNT:
			var on := bits & (1 << z) != 0
			if on and fire_time[z] < 0.0:
				fire_time[z] = 0.0
			elif not on:
				fire_time[z] = -1.0
		pilot_state = int(a[Zone.COUNT + 2])
		outcome = int(a[Zone.COUNT + 3])
		fuel.from_array(a.slice(Zone.COUNT + 4, Zone.COUNT + 6))
		engine_dead = a[Zone.COUNT + 6] > 0.5
	_apply_modifiers()


## Zone (Flügel/Leitwerk) aus einem Fassadenwert neu aufbauen (intakt + alter Zonen-Schaden).
func _rebuild_zone(zone: int, value: float) -> void:
	for p in layout.parts.size():
		if layout.parts[p].zone == zone and part_off[p] == 0:
			part_skin[p] = 1.0
			part_spar[p] = layout.parts[p].spar_hp
			part_holes[p] = 0.0
	if zone != Zone.TAIL:
		var k := Sys.CABLE_ROLL_L if zone == Zone.WING_L else Sys.CABLE_ROLL_R
		sys_hp[k] = layout.systems[k].hp
	_sync_facade()
	var d := hp[zone] - value
	if d > 0.0:
		_legacy_struct(zone, d)
	_sync_facade()
