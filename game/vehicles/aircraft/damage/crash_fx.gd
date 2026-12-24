class_name CrashFx
extends Node3D
## M3.5: Aufschlagstelle eines abgestürzten Flugzeugs: Explosion (Feuerball, Blitz, Erdbrocken),
## Brandfleck mit Blechfetzen und Rauchsäule; Ton „explosion“ + „crash“ (SoundDirector). Bleibt lifetime
## Sekunden, dann verschwindet sie (Rauch klingt vorher aus). Höchstens MAX_ACTIVE Stellen.
## Headless nur der Knoten (Zählung/Lebensdauer), keine Effekte.
## M3.8: Aufschlag im Fluss/Bach: Wasserfontäne und Gischt statt Feuerball/Krater, kein Brand,
## nur kurzer Dampf; Rauch/Gischt treiben mit dem Wind (WindDrift).

const MAX_ACTIVE := 8
const DEFAULT_LIFE := 75.0
static var active: Array = []

var lifetime := DEFAULT_LIFE
var age := 0.0
## M3.8: Aufschlag im Wasser
var in_water := false
var _column: GPUParticles3D
var _glow: OmniLight3D
var _flash: OmniLight3D
var _fire_snd: AudioStreamPlayer3D


## Aufschlag bei pos (Weltkoordinaten). burning: Rauchsäule schwarz + Brand länger.
static func impact(parent: Node, pos: Vector3, burning := true, life := DEFAULT_LIFE) -> CrashFx:
	if parent == null:
		return null
	FrameProbe.note("Aufschlag-Effekt")   # M3.17: Ursache für Bild-Spitzen im F8-Bericht
	var c := CrashFx.new()
	c.name = "CrashSite"
	c.lifetime = life
	parent.add_child(c)
	var g := WorldGround.height_at(pos.x, pos.z)
	c.global_position = Vector3(pos.x, g if absf(pos.y - g) < 8.0 else pos.y, pos.z)
	var wl := WorldGround.water_level_at(pos.x, pos.z)
	if not is_nan(wl) and pos.y < wl + 8.0:
		c.in_water = true
		c.global_position.y = wl
		c.lifetime = minf(life, 25.0)
	if DisplayServer.get_name() != "headless":
		if c.in_water:
			c._build_water()
		else:
			c._build(burning)
	var sd := SoundDirector.instance if SoundDirector.instance != null and is_instance_valid(SoundDirector.instance) else null
	if sd != null and c.in_water:
		sd.play_3d("crash", pos, "Motor", 2.0, 0.55, 30.0)
		sd.play_3d("explosion", pos, "Waffen", -4.0, 0.5, 60.0)
	elif sd != null:
		sd.play_3d("explosion", pos, "Waffen", 6.0, randf_range(0.7, 0.85), 60.0)
		sd.play_3d("crash", pos, "Motor", 2.0, 0.8, 30.0)
	active.append(c)
	active = active.filter(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion())
	while active.size() > MAX_ACTIVE:
		var old: CrashFx = active.pop_front()
		old.queue_free()
	return c


func _exit_tree() -> void:
	active.erase(self)


func _build(burning: bool) -> void:
	# Grafik G9: Brandfleck am Gelände und Blechfetzen
	var seed_v := int(absf(global_position.x * 3.0 + global_position.z * 11.0)) + 1
	add_child(ScorchMark.build(global_position, 15.0 if burning else 11.0, float(seed_v % 628) * 0.01))
	WreckLook.scatter(self, global_position, burning, seed_v)
	# Feuerball + Erdbrocken (einmalig)
	var ball := DamageFx._particles(48, 1.1, Color(1.0, 0.55, 0.15, 1.0), 4.5, Vector2(6.0, 16.0),
		Vector3(0, 3.0, 0), 3.0, true)
	(ball.process_material as ParticleProcessMaterial).spread = 80.0
	ball.one_shot = true
	ball.explosiveness = 0.9
	ball.emitting = true
	add_child(ball)
	ball.position = Vector3(0, 1.5, 0)
	var dirt := DamageFx._particles(40, 2.2, Color(0.22, 0.17, 0.12, 1.0), 1.1, Vector2(10.0, 22.0),
		Vector3(0, -9.8, 0), 1.6)
	(dirt.process_material as ParticleProcessMaterial).spread = 60.0
	dirt.one_shot = true
	dirt.explosiveness = 0.95
	dirt.emitting = true
	add_child(dirt)
	dirt.position = Vector3(0, 0.5, 0)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.6, 0.25)
	_flash.light_energy = 12.0
	_flash.omni_range = 60.0
	_flash.position = Vector3(0, 4, 0)
	add_child(_flash)
	# Rauchsäule (Grafik G9, K11): wachsende Ballen, Turbulenz, Wind-Drift
	var col := Color(0.035, 0.033, 0.032, 0.9) if burning else Color(0.33, 0.29, 0.23, 0.6)
	_column = SmokeFx.column(col, 130 if burning else 60, 16.0 if burning else 9.0,
			9.0 if burning else 6.0, 3.2 if burning else 1.8)
	_column.emitting = true
	add_child(_column)
	_column.position = Vector3(0, 1.2, 0)
	if burning:
		var fl := DamageFx.make_flame()
		fl.emitting = true
		fl.amount = 40
		fl.name = "Flame"
		add_child(fl)
		fl.position = Vector3(0, 0.8, 0)
		_glow = OmniLight3D.new()
		_glow.light_color = Color(1.0, 0.45, 0.15)
		_glow.omni_range = 14.0
		_glow.position = Vector3(0, 1.6, 0)
		add_child(_glow)
		var s := GameAudio.stream("fire")
		if s != null:
			_fire_snd = AudioStreamPlayer3D.new()
			_fire_snd.stream = s
			_fire_snd.bus = "Waffen"
			_fire_snd.unit_size = 10.0
			_fire_snd.max_distance = 300.0
			_fire_snd.volume_db = -2.0
			add_child(_fire_snd)
			_fire_snd.play()


## M3.8: Wasserfontäne (hoch, weiß, fällt zurück), Gischt-Ring, Dampf/Sprühnebel (treibt mit dem Wind).
func _build_water() -> void:
	var column := DamageFx._particles(70, 2.4, Color(0.92, 0.94, 0.95, 0.9), 2.2, Vector2(14.0, 26.0),
		Vector3(0, -9.8, 0), 2.5)
	(column.process_material as ParticleProcessMaterial).spread = 14.0
	column.one_shot = true
	column.explosiveness = 0.85
	column.emitting = true
	add_child(column)
	column.position = Vector3(0, 0.3, 0)
	var ring := DamageFx._particles(60, 1.6, Color(0.85, 0.88, 0.88, 0.8), 1.6, Vector2(6.0, 12.0),
		Vector3(0, -9.8, 0), 2.0)
	var rm := ring.process_material as ParticleProcessMaterial
	rm.spread = 80.0
	rm.direction = Vector3(0, 0.35, 0)
	ring.one_shot = true
	ring.explosiveness = 0.95
	ring.emitting = true
	add_child(ring)
	ring.position = Vector3(0, 0.2, 0)
	# Sprühnebel/Dampf: hell, steigt kaum, treibt mit dem Wind
	_column = DamageFx._particles(40, 6.0, Color(0.8, 0.82, 0.84, 0.45), 4.0, Vector2(1.0, 3.0), Vector3(0, 0.6, 0), 3.0)
	(_column.process_material as ParticleProcessMaterial).spread = 40.0
	_column.emitting = true
	add_child(_column)
	_column.position = Vector3(0, 0.5, 0)
	WindDrift.attach(_column, 0.35)
	# Ringwellen auf dem Wasser (flache Scheibe, wächst und verblasst)
	var mi := MeshInstance3D.new()
	mi.name = "Ripple"
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.02
	cm.radial_segments = 32
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.88, 0.88, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.position = Vector3(0, 0.05, 0)
	add_child(mi)


func _process(dt: float) -> void:
	age += dt
	var rp := get_node_or_null("Ripple") as MeshInstance3D
	if rp != null:
		var r := 1.0 + age * 7.0
		rp.scale = Vector3(r, 1.0, r)
		(rp.material_override as StandardMaterial3D).albedo_color.a = maxf(0.0, 0.5 * (1.0 - age / 6.0))
		if age > 6.0:
			rp.queue_free()
	if _flash != null:
		_flash.light_energy = maxf(0.0, 12.0 * (1.0 - age / 0.8))
		if age > 0.8:
			_flash.queue_free()
			_flash = null
	if _column != null:
		# Säule nach 2/3 der Zeit ausklingen lassen, Flammen nach 30 s
		_column.emitting = age < lifetime * 0.66
		var fl := get_node_or_null("Flame") as GPUParticles3D
		if fl != null:
			fl.emitting = age < 30.0
		if _glow != null:
			# flackernder Feuerschein
			_glow.light_energy = 2.2 * (1.0 + 0.25 * sin(age * 11.0) + 0.2 * sin(age * 23.7)) if age < 30.0 else 0.0
		if _fire_snd != null and age > 30.0:
			_fire_snd.queue_free()
			_fire_snd = null
	if age >= lifetime:
		queue_free()
