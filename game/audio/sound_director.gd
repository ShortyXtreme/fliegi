class_name SoundDirector
extends Node
## M3.3: verteilt alle Spielgeräusche. Hängt sich an neu entstehende Knoten (Flugzeuge, Wagen,
## Figuren, Tragegegenstände, Tutorial) und an die Ereignis-Busse (CombatEvents, GroundEvents).
## Welt-Geräusche als AudioStreamPlayer3D (Doppler über die Kamera), UI/Alarm als 2D.
## Stimmenbegrenzung: Einmal-Klänge aus festen Pools (POOL_3D/POOL_2D, ältester wird ersetzt),
## Dauerklänge entfernter Quellen werden angehalten (CULL_*).
## M3.14: echte Aufnahmen (GameAudio): Treffer je Zone (Metall / Holz-Stoff), Querschläger,
## Vorbeizischen gegnerischer Garben am Spieler, Explosion bzw. Absturz-Aufschlag, Lkw mit Anlassen
## und Überblendung Leerlauf/Fahrt, Klappe auf/zu.

const POOL_3D := 12
const POOL_2D := 6
const CULL_AIRCRAFT := 3500.0
const CULL_GROUND := 120.0
const STEP_LEN := 0.8           # m je Schritt (Gehen)

static var instance: SoundDirector

## Spieler-Flugzeug (Treffer am eigenen Flugzeug = 2D).
var player: Node3D
var cam: Camera3D
var aircraft := {}              # Aircraft -> AircraftSound
var vehicles := {}              # GroundVehicle -> AudioStreamPlayer3D (Leerlauf)
var vehicle_drive := {}         # GroundVehicle -> AudioStreamPlayer3D (Fahrt, M3.14)
var _vehicle_on := {}           # GroundVehicle -> Motor lief im letzten Bild
var _whiz_t := 0.0
var walkers := {}               # CrewCharacter -> [letzte Pos, Weg]
var activity := {}              # "id|step" -> [AudioStreamPlayer3D, Restzeit]
var _seen_steps := {}
var _pool3: Array[AudioStreamPlayer3D] = []
var _pool2: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i2 := 0
var _ambient: AudioStreamPlayer
var _siren: AudioStreamPlayer
var _siren_t := 0.0
var _cbus: CombatEvents
## M4.3 (K9): Flak/Bomben/Gebäude – angeschlossene Systeme, Drosselung, Brandschleifen je Gebäude
var _ps: ProjectileSystem
var _os: OrdnanceSystem
var _flak_t := {}               # FlakGun -> Zeit des letzten Schussklangs
var _burst_t := 0.0
var _hit_t := 0.0
var _fires := {}                # Gebäude-Id -> AudioStreamPlayer3D (Brandschleife)
var _fire_scan := 0.0
var _gbus: GroundEvents
## Zähler (Tests/Diagnose): Klangname -> Anzahl gespielt
var played := {}
## M4.9: zuletzt gespielte Klänge (neueste zuletzt, für den F8-Bericht): [[Zeit s, Name]]
var recent: Array = []
const RECENT_MAX := 8


func _enter_tree() -> void:
	name = "SoundDirector"
	instance = self
	GameAudio.setup()


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for k in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		p.unit_size = 14.0
		p.max_distance = 2500.0
		add_child(p)
		_pool3.append(p)
	for k in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2.append(p)
	_ambient = _loop2d("ambient", "Umgebung", -14.0)
	_siren = _loop2d(GameAudio.alarm_sound(), "Umgebung", -6.0)
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().root.find_children("*", "", true, false):
		_on_node_added(n)


func _loop2d(n: String, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = GameAudio.stream(n)
	p.bus = bus
	p.volume_db = db + GameAudio.gain_db(n)
	add_child(p)
	return p


## Einmal-Klang ohne Position.
func play_2d(n: String, bus: String, db := 0.0, pitch := 1.0) -> void:
	_note(n)
	var s := GameAudio.stream(n)
	if s == null:
		return
	var p := _pool2[_i2]
	_i2 = (_i2 + 1) % _pool2.size()
	p.stream = s
	p.bus = bus
	p.volume_db = db + GameAudio.gain_db(n)
	p.pitch_scale = pitch
	p.play()


## Einmal-Klang an einer Weltposition (älteste Stimme wird ersetzt). Rückgabe: der Spieler (zum vorzeitigen
## Anhalten, M4.7: Anlasser) oder null.
func play_3d(n: String, pos: Vector3, bus: String, db := 0.0, pitch := 1.0, unit := 14.0) -> AudioStreamPlayer3D:
	_note(n)
	var s := GameAudio.stream(n)
	if s == null:
		return null
	if cam != null and cam.global_position.distance_to(pos) > 3000.0:
		return null
	var p := _pool3[_i3]
	_i3 = (_i3 + 1) % _pool3.size()
	p.stream = s
	p.bus = bus
	p.volume_db = db + GameAudio.gain_db(n)
	p.pitch_scale = pitch
	p.unit_size = unit
	p.global_position = pos
	p.play()
	return p


func _note(n: String) -> void:
	played[n] = int(played.get(n, 0)) + 1
	recent.append([Time.get_ticks_msec() / 1000.0, n])
	while recent.size() > RECENT_MAX:
		recent.pop_front()


func voices() -> int:
	var n := 0
	for p in _pool3:
		n += 1 if p.playing else 0
	for p in _pool2:
		n += 1 if p.playing else 0
	return n


# --- Anhängen ----------------------------------------------------------------------------

func _on_node_added(n: Node) -> void:
	if n is Aircraft:
		if not aircraft.has(n):
			var s := AircraftSound.new()
			s.aircraft = n
			s.director = self
			aircraft[n] = s
			n.add_child.call_deferred(s)
	elif n is GroundVehicle:
		if not vehicles.has(n):
			var p := _make_loop3d("truck_idle", "Umgebung", -6.0)
			vehicles[n] = p
			n.add_child.call_deferred(p)
			var d := _make_loop3d("truck_drive", "Umgebung", -60.0)
			vehicle_drive[n] = d
			n.add_child.call_deferred(d)
	elif n is CrewCharacter:
		walkers[n] = [Vector3.INF, 0.0]
	elif n is CarryItem:
		var it := n as CarryItem
		it.picked_up.connect(func(_c): play_3d("crate_up", _pos(it), "Umgebung", -4.0, randf_range(0.9, 1.1), 6.0))
		it.dropped.connect(func(_c): play_3d("crate_down", _pos(it), "Umgebung", -2.0, randf_range(0.9, 1.1), 6.0))
	elif n is Tutorial:
		var t := n as Tutorial
		t.step_changed.connect(func(i): if i > 0: play_2d("ui_step", "UI", -4.0))
		t.finished.connect(func(ok): if ok: play_2d("ui_step", "UI", -2.0, 1.12))


func _make_loop3d(n: String, bus: String, db: float, unit := 10.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = GameAudio.stream(n)
	p.bus = bus
	p.volume_db = db + GameAudio.gain_db(n)
	p.unit_size = unit
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.max_distance = 400.0
	return p


static func _pos(n: Node) -> Vector3:
	return (n as Node3D).global_position if n is Node3D and n.is_inside_tree() else Vector3.ZERO


func _connect_buses() -> void:
	var cb := CombatEvents.bus()
	if cb != _cbus:
		_cbus = cb
		cb.shot_fired.connect(_on_shot)
		cb.hit_confirmed.connect(_on_hit)
		cb.aircraft_destroyed.connect(func(v, _k, c): play_3d("crash_impact" if c == CombatEvents.Cause.CRASH else "explosion",
				_pos(v), "Waffen", 4.0, randf_range(0.85, 1.05), 40.0))
		cb.pilot_ejected.connect(func(a, _p): play_3d("eject", _pos(a), "Waffen", 0.0, 1.0, 20.0))
	var gb := GroundEvents.bus()
	if gb != _gbus:
		_gbus = gb
		gb.job_progress.connect(_on_job_progress)
		gb.seat_changed.connect(_on_seat_changed)
		gb.alarm_started.connect(func(sec):
			_siren_t = maxf(sec, 8.0)
			var snd := GameAudio.alarm_sound()   # Einstellung „Alarmton“ (Sirene/Glocke)
			played[snd] = int(played.get(snd, 0)) + 1
			if _siren.stream != GameAudio.stream(snd):
				_siren.stop()
				_siren.stream = GameAudio.stream(snd)
			if _siren.stream != null and not _siren.playing:
				_siren.play())
		gb.alarm_ended.connect(func(_ok): _siren_t = minf(_siren_t, 1.5))


const SOUND_MPS := 343.0
const SOUND_DELAY_MAX := 8.0
const FLAK_SHOT_GAP := 0.35
const FLAK_HEARD_M := 2500.0


## M4.3 (K9): Klang mit Schalllaufzeit (Entfernung zur Kamera / 343 m/s, höchstens 8 s; unter 150 m sofort).
## Dämpfung mit der Entfernung übernimmt der 3D-Spieler (Tiefpass + Pegel).
func play_3d_delayed(n: String, pos: Vector3, bus: String, db := 0.0, pitch := 1.0, unit := 14.0) -> void:
	var d := cam.global_position.distance_to(pos) if cam != null else 0.0
	if d < 150.0:
		play_3d(n, pos, bus, db, pitch, unit)
		return
	played[n + "_pending"] = int(played.get(n + "_pending", 0)) + 1
	get_tree().create_timer(minf(d / SOUND_MPS, SOUND_DELAY_MAX), false).timeout.connect(func():   # M4.9: ruht in der Pause
		play_3d(n, pos, bus, db, pitch, unit))


## M4.3 (K9): ProjectileSystem (Flak-Schuss, Detonation in der Luft, Gebäudetreffer) und OrdnanceSystem
## (Bombeneinschlag) anschließen.
func _connect_weapons() -> void:
	var ps := ProjectileSystem.current
	if ps != _ps:
		_ps = ps
		if ps != null:
			ps.spawned.connect(_on_projectile_spawned)
			ps.impact.connect(_on_projectile_impact)
			ps.ground_hit.connect(_on_ground_hit)
	var os := OrdnanceSystem.current
	if os != _os:
		_os = os
		if os != null:
			os.detonated.connect(_on_bomb_detonated)


func _on_projectile_spawned(slot: int) -> void:
	var sh := _ps.shooter_of(slot) as FlakGun if _ps != null else null
	if sh == null or not sh.is_inside_tree():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_flak_t.get(sh, -INF)) < FLAK_SHOT_GAP:
		return
	_flak_t[sh] = now
	if _flak_t.size() > 64:
		_flak_t.clear()
	var pos := sh.muzzle()
	if cam != null and cam.global_position.distance_to(pos) > FLAK_HEARD_M:
		return
	play_3d_delayed("flak_shot", pos, "Waffen", 2.0, randf_range(0.92, 1.08), 50.0)


func _on_projectile_impact(slot: int, pos: Vector3, _vel: Vector3, kind: int, _target: Node, _zone: int) -> void:
	var w := _ps.weapon_of(slot) if _ps != null else null
	if w == null or not String(w.display_name).begins_with("Flak"):
		return
	# Flakgranate: Zerleger in der Luft (Lebensdauer um) bzw. Treffer am Flugzeug
	var airburst := kind == ProjectileSystem.Impact.EXPIRED or kind == ProjectileSystem.Impact.TARGET
	if not airburst:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _burst_t:
		return
	_burst_t = now + 0.2
	if cam != null and cam.global_position.distance_to(pos) > FLAK_HEARD_M:
		return
	play_3d_delayed("flak_burst", pos, "Waffen", 0.0, randf_range(0.9, 1.1), 40.0)


func _on_ground_hit(_shooter: Node, _tid: int, _ev: DamageEvent, point: Vector3) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _hit_t:
		return
	_hit_t = now + 0.15
	if cam != null and cam.global_position.distance_to(point) > 1500.0:
		return
	play_3d_delayed("building_hit", point, "Waffen", -2.0, randf_range(0.9, 1.15), 25.0)


func _on_bomb_detonated(_id: int, pos: Vector3, _def: OrdnanceDef, _hits: int) -> void:
	play_3d_delayed("bomb_impact", pos, "Waffen", 4.0, randf_range(0.9, 1.05), 80.0)


## M4.3 (K9): Brandschleife (fire) an jedem brennenden Gebäude in Hörweite, alle 0,5 s abgeglichen.
func _update_fires(dt: float) -> void:
	_fire_scan -= dt
	if _fire_scan > 0.0:
		return
	_fire_scan = 0.5
	var gf := GroundFires.current
	var reg := GroundTargetRegistry.current
	var ids: Array = gf.burning_ids() if gf != null else []
	for id in _fires.keys():
		if not ids.has(id) or not is_instance_valid(_fires[id]):
			if is_instance_valid(_fires[id]):
				_fires[id].queue_free()
			_fires.erase(id)
	if reg == null or GameAudio.stream("fire") == null:
		return
	for id in ids:
		if _fires.has(id):
			continue
		var t := reg.get_target(int(id))
		var st := t.owner as Structure if t != null and t.owner is Structure else null
		if st == null:
			continue
		var p := _make_loop3d("fire", "Umgebung", -4.0, 18.0)
		p.max_distance = 600.0
		add_child(p)
		p.global_position = WorldOrigin.to_local(st.position)
		p.play(randf() * 2.0)
		_fires[id] = p
		played["fire_building"] = int(played.get("fire_building", 0)) + 1


func _on_shot(shooter: Node, _g: int, _id: int) -> void:
	var s: AircraftSound = aircraft.get(shooter)
	if s != null:
		s.last_shot = Time.get_ticks_msec()
	_check_whiz(shooter)


## M3.14: Vorbeizischen – ein Gegner schießt aus < 600 m ziemlich genau auf den Spieler (≤ 4°).
## Höchstens alle 0,3 s, verzögert um die Flugzeit des Geschosses.
func _check_whiz(shooter: Node) -> void:
	if shooter == player or player == null or not is_instance_valid(player) or not (shooter is Node3D):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _whiz_t:
		return
	var sh := shooter as Node3D
	var to := player.global_position - sh.global_position
	var d := to.length()
	if d < 20.0 or d > 600.0 or (-sh.global_basis.z).angle_to(to) > deg_to_rad(4.0):
		return
	_whiz_t = now + 0.3
	played["whiz"] = int(played.get("whiz", 0)) + 1
	get_tree().create_timer(d / 850.0, false).timeout.connect(func():
		if is_instance_valid(player):
			var side := player.global_basis.x * randf_range(-6.0, 6.0) + player.global_basis.y * randf_range(-3.0, 3.0)
			play_3d("whiz", player.global_position + side, "Waffen", -2.0, randf_range(0.9, 1.15), 10.0))


## M3.14: Trefferklang je Zone – Flügel/Leitwerk bespannt (Holz/Stoff), sonst Metall.
static func hit_sound(zone: int) -> String:
	return "hit_wood" if zone in [DamageModel.Zone.WING_L, DamageModel.Zone.WING_R, DamageModel.Zone.TAIL] else "hit_metal"


func _on_hit(shooter: Node, target: Node, zone: int, damage: float) -> void:
	if target == player and damage > 0.0:
		play_2d(hit_sound(zone), "Waffen", -2.0, randf_range(0.9, 1.1))
		if randf() < 0.2:
			play_2d("ricochet", "Waffen", -6.0, randf_range(0.9, 1.1))
	elif shooter == player and target != player:
		play_3d(hit_sound(zone), _pos(target), "Waffen", 2.0, randf_range(0.9, 1.15), 60.0)
		if randf() < 0.15:
			play_3d("ricochet", _pos(target), "Waffen", -2.0, randf_range(0.9, 1.1), 40.0)


func _on_seat_changed(_peer: int, from_seat: Seat, to_seat: Seat) -> void:
	var s := to_seat if to_seat != null else from_seat
	if s != null and s.get_parent() is Node3D:
		play_3d("enter", _pos(s.get_parent()), "Umgebung", -3.0, randf_range(0.9, 1.1), 6.0)


const STEP_LOOPS := {&"pump": "pump", &"repair": "tool"}
const STEP_SHOTS := {&"hatch_open": "hatch_open", &"hatch_close": "hatch", &"attach": "hatch", &"detach": "hatch",
	&"ground": "hatch", &"charge": "hatch", &"crate": "crate_down", &"belt": "belt"}


func _on_job_progress(job_id: int, step: StringName, _progress: float, worker: Node) -> void:
	if not (worker is Node3D) or not worker.is_inside_tree():
		return
	var pos := _pos(worker)
	var key := "%d|%s" % [job_id, step]
	if STEP_LOOPS.has(step):
		var a: Array = activity.get(key, [])
		if a.is_empty():
			var p := _make_loop3d(STEP_LOOPS[step], "Umgebung", -4.0, 6.0)
			add_child(p)
			p.global_position = pos
			if p.stream != null:
				p.play()
			played[STEP_LOOPS[step]] = int(played.get(STEP_LOOPS[step], 0)) + 1
			a = [p, 0.0]
			activity[key] = a
		a[1] = 0.4
		(a[0] as Node3D).global_position = pos
	elif STEP_SHOTS.has(step) and not _seen_steps.has(key):
		_seen_steps[key] = true
		play_3d(STEP_SHOTS[step], pos, "Umgebung", -2.0, randf_range(0.92, 1.08), 6.0)


# --- Laufend -----------------------------------------------------------------------------

func _process(dt: float) -> void:
	_connect_buses()
	_connect_weapons()
	cam = get_viewport().get_camera_3d()
	if cam != null:
		cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	var rig := cam.get_parent() as CameraRig if cam != null else null
	GameAudio.set_cockpit(rig != null and rig.mode == CameraRig.Mode.COCKPIT)
	_update_ambient()
	_update_vehicles()
	_update_steps()
	_update_fires(dt)
	for k in activity.keys():
		var a: Array = activity[k]
		a[1] -= dt
		if a[1] <= 0.0:
			(a[0] as Node).queue_free()
			activity.erase(k)
	if _siren_t > 0.0:
		_siren_t -= dt
		_siren.volume_db = -6.0 + linear_to_db(clampf(_siren_t / 1.5, 0.001, 1.0)) + GameAudio.gain_db(GameAudio.alarm_sound())
		if _siren_t <= 0.0:
			_siren.stop()
	for a in aircraft.keys():
		if not is_instance_valid(a):
			aircraft.erase(a)


func _update_ambient() -> void:
	if _ambient.stream == null:
		return
	var agl := 0.0
	if cam != null:
		var p := cam.global_position
		agl = p.y - WorldGround.height_at(p.x, p.z)
	var v := clampf(1.0 - (agl - 20.0) / 200.0, 0.0, 1.0)
	if v <= 0.01:
		if _ambient.playing:
			_ambient.stop()
		return
	_ambient.volume_db = -14.0 + linear_to_db(v) + GameAudio.gain_db("ambient")
	if not _ambient.playing:
		_ambient.play()


func _update_vehicles() -> void:
	for v in vehicles.keys():
		if not is_instance_valid(v):
			vehicles.erase(v)
			vehicle_drive.erase(v)
			_vehicle_on.erase(v)
			continue
		var p: AudioStreamPlayer3D = vehicles[v]
		var dp: AudioStreamPlayer3D = vehicle_drive.get(v)
		var gv := v as GroundVehicle
		var running := gv.driver_seat != null and (gv.driver_seat.controller != null or absf(gv.speed) > 0.2)
		var near := cam == null or cam.global_position.distance_to(gv.global_position) < CULL_GROUND
		# M3.14: Anlassen, sobald jemand einsteigt (Motor springt an)
		if running and not _vehicle_on.get(v, false) and near and gv.is_inside_tree():
			play_3d("truck_start", gv.global_position, "Umgebung", -4.0, 1.0, 10.0)
		_vehicle_on[v] = running
		var on := p.stream != null and running and near
		# Überblendung Leerlauf -> Fahrt nach Geschwindigkeit (gleiche Leistung)
		var x := clampf(absf(gv.speed) / 8.0, 0.0, 1.0)
		var has_drive := dp != null and dp.stream != null and dp.stream != p.stream
		for q in ([p, dp] if has_drive else [p]):
			if on != q.playing:
				if on:
					q.play(randf() * 0.5)
				else:
					q.stop()
		if on:
			var pitch := 0.85 + clampf(absf(gv.speed) / 12.0, 0.0, 0.7)
			if has_drive:
				p.volume_db = -6.0 + linear_to_db(maxf(cos(x * PI / 2.0), 0.001)) + GameAudio.gain_db("truck_idle")
				dp.volume_db = -6.0 + linear_to_db(maxf(sin(x * PI / 2.0), 0.001)) + GameAudio.gain_db("truck_drive")
				p.pitch_scale = 0.95 + 0.2 * x
				dp.pitch_scale = 0.85 + clampf(absf(gv.speed) / 20.0, 0.0, 0.4)
			else:
				p.pitch_scale = pitch


func _update_steps() -> void:
	for w in walkers.keys():
		if not is_instance_valid(w):
			walkers.erase(w)
			continue
		var c := w as CrewCharacter
		if not c.is_inside_tree() or not c.visible or c.in_seat != null:
			walkers[w] = [Vector3.INF, 0.0]
			continue
		var p := c.global_position
		var st: Array = walkers[w]
		if st[0] != Vector3.INF and c.is_on_floor():
			var d := Vector2(p.x - st[0].x, p.z - st[0].z).length()
			if d < 2.0:
				st[1] += d
		st[0] = p
		if st[1] >= STEP_LEN:
			st[1] = 0.0
			if cam == null or cam.global_position.distance_to(p) < 40.0:
				play_3d("step_grass", p, "Umgebung", -8.0, randf_range(0.85, 1.15), 4.0)
