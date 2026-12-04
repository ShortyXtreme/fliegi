class_name Parachute
extends Node3D
## Fallschirm (M2-Platzhalter, ohne Third-Person), seit der Prüfung Boden mit Physik:
## Absprung mit der Fahrt des Flugzeugs, freier Fall mit Luftwiderstand (CDA_BODY), nach PULL_DELAY
## Reißleine, Entfaltung über INFLATE_TIME (Fläche wächst ~ t²), dann Rundkappe (CDA_OPEN).
## Luftwiderstand wirkt auf die Fahrt gegenüber der Luft (Weather.wind_at): der Schirm treibt mit
## dem Wind, Thermik hebt ihn. Sinkrate offen ≈ SINK_RATE auf Meereshöhe, mit der Höhe ∝ 1/√ρ.
## Öffnungsstoß opening_g (größte Verzögerung in g). Landung: Boden oder Wasserspiegel.
## survives = false: Ausstieg zu tief (DamageModel) oder Aufprall schneller als LAND_KILL_SPEED
## (Schirm nicht offen; ins Wasser das Doppelte). Danach LINGER_TIME s liegen, dann weg.
## Sollwerte: Irvin 24 ft 5,5–7,5 m/s (RAF AP3456), Öffnung ≈ 2 s (≤ 3 s, FAA), Öffnungsstoß bis
## ≈ 9 g bei hoher Fahrt (AP3456), freier Fall ≈ 54 m/s.

const SINK_RATE := 6.0
const MASS := 90.0                 # Pilot mit Kombi und Schirm (kg)
const CDA_BODY := 0.5              # m², freier Fall (taumelnd/Bauchlage): ≈ 54 m/s
const CDA_OPEN := 2.0 * MASS * 9.81 / (1.225 * SINK_RATE * SINK_RATE)   # ≈ 40 m² (Ø 7,3 m, C_D ≈ 0,95)
const PULL_DELAY := 1.0
const INFLATE_TIME := 2.0
const LAND_KILL_SPEED := 10.0      # senkrecht (m/s), ≈ Sturz aus 5 m
const GRAVITY := 9.81
const LINGER_TIME := 10.0

signal landed(parachute: Parachute)

var pilot: PilotRecord
var survives := true
## Geschwindigkeit (m/s, Szene) und Zeit seit dem Absprung.
var velocity := Vector3.ZERO
var age := 0.0
var on_ground := false
var in_water := false
## Größte Verzögerung beim Öffnen (g) und Aufprallgeschwindigkeit senkrecht (m/s).
var opening_g := 0.0
var landing_speed := 0.0
var _linger := 0.0
var _canopy: Node3D


static func spawn_from(a: Node3D, rec: PilotRecord, survives_jump: bool) -> Parachute:
	FrameProbe.note("Fallschirm")
	var p := Parachute.new()
	p.name = "Parachute"
	p.pilot = rec
	p.survives = survives_jump
	p.velocity = a.linear_velocity if a is RigidBody3D else Vector3.ZERO
	var parent := a.get_parent()
	if parent != null:
		parent.add_child(p)
		p.global_position = a.global_position + a.global_transform.basis.y * 2.0
		if not DisplayServer.get_name() == "headless":
			p._build_visual()
	if not survives_jump and rec != null:
		rec.on_killed()
	return p


## M3.17 (Tester-Feedback 13-30-35 „keine Person am Fallschirm“): Pilot unter dem Schirm (einfache
## Figur aus Grundkörpern, Lederkombi, Haube), Fangleinen vom Kappenrand zu den Gurten, Rundkappe
## Ø 7,3 m (CDA_OPEN) mit Bahnen, Leinenlänge ≈ Kappendurchmesser (Irvin: Kappe ~7 m über dem Mann).
const CANOPY_R := 3.65
const CANOPY_H := 2.6
## Höhe des Kappenrands über dem Bezugspunkt (Gurtschloss des Piloten).
const CANOPY_Y := 6.2
const GORES := 24

var _figure: Node3D
var _lines: MeshInstance3D


func _build_visual() -> void:
	# Kappe: Halbkugel, abwechselnd helle/cremefarbene Bahnen (Seide), innen sichtbar
	var root := Node3D.new()
	root.name = "Canopy"
	root.position = Vector3(0, CANOPY_Y, 0)
	add_child(root)
	root.add_child(_canopy_mesh())
	_canopy = root
	# Fangleinen: dünne Linien vom Rand zu zwei Tragegurten über den Schultern
	_lines = MeshInstance3D.new()
	_lines.name = "Lines"
	_lines.mesh = _line_mesh()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.55, 0.53, 0.48)
	_lines.material_override = lm
	add_child(_lines)
	_figure = pilot_figure()
	add_child(_figure)
	_apply_open(0.0)


func _canopy_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	for g in GORES:
		var col := Color(0.93, 0.92, 0.86) if g % 2 == 0 else Color(0.84, 0.80, 0.66)
		var a0 := TAU * g / GORES
		var a1 := TAU * (g + 1) / GORES
		for r in rings:
			var t0 := float(r) / rings
			var t1 := float(r + 1) / rings
			var p := [_cpt(a0, t0), _cpt(a1, t0), _cpt(a1, t1), _cpt(a0, t1)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.set_normal((p[i] as Vector3).normalized())
				st.add_vertex(p[i])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.85
	# Seide ist durchscheinend: von unten (Gegenlicht) hell statt schwarz
	mat.backlight_enabled = true
	mat.backlight = Color(0.75, 0.72, 0.62)
	mi.material_override = mat
	return mi


## Punkt der Kappe: Winkel a um die Achse, t = 0 Scheitel … 1 Rand (Rand bei y = 0, leicht eingezogen).
static func _cpt(a: float, t: float) -> Vector3:
	var phi := t * PI * 0.5
	var r := CANOPY_R * sin(phi) * (1.0 - 0.06 * smoothstep(0.85, 1.0, t))
	return Vector3(cos(a) * r, CANOPY_H * cos(phi), sin(a) * r)


func _line_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var risers := [Vector3(-0.22, 1.55, 0), Vector3(0.22, 1.55, 0)]
	for g in GORES:
		var a := TAU * g / GORES
		var rim := _cpt(a, 1.0) + Vector3(0, CANOPY_Y, 0)
		var riser: Vector3 = risers[0] if cos(a) < 0.0 else risers[1]
		v.append(rim)
		v.append(riser)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return m


## Pilot hängend im Gurt: Bezugspunkt = Gurtschloss (Hüfte), Kopf ~0,75 m darüber, Hände an den Gurten.
static func pilot_figure() -> Node3D:
	var f := Node3D.new()
	f.name = "Pilot"
	var suit := _mat(Color(0.30, 0.22, 0.14))       # Lederkombi
	var dark := _mat(Color(0.12, 0.10, 0.08))       # Stiefel, Gurte
	var skin := _mat(Color(0.78, 0.60, 0.48))
	var helm := _mat(Color(0.22, 0.16, 0.10))
	_part(f, _capsule(0.19, 0.72), suit, Vector3(0, 1.05, 0))                     # Rumpf
	_part(f, _sphere(0.12), skin, Vector3(0, 1.58, 0))                            # Gesicht
	_part(f, _sphere(0.135), helm, Vector3(0, 1.62, -0.02))                       # Lederhaube
	for sx in [-1.0, 1.0]:
		var leg := _part(f, _capsule(0.085, 0.9), suit, Vector3(0.11 * sx, 0.42, 0.05))
		leg.rotation_degrees = Vector3(8, 0, 4 * sx)
		_part(f, _box(Vector3(0.12, 0.1, 0.26)), dark, Vector3(0.12 * sx, -0.02, 0.1))   # Stiefel
		var arm := _part(f, _capsule(0.065, 0.62), suit, Vector3(0.21 * sx, 1.43, 0.0))
		arm.rotation_degrees = Vector3(0, 0, -8 * sx)                             # Hände an den Gurten
		_part(f, _box(Vector3(0.05, 0.42, 0.04)), dark, Vector3(0.22 * sx, 1.36, 0.08))  # Tragegurt
	_part(f, _box(Vector3(0.36, 0.42, 0.14)), dark, Vector3(0, 1.08, 0.2))        # Schirmpack/Gurtzeug
	return f


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


static func _part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


static func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


## Öffnungsgrad 0..1: Kappe wächst aus dem Pack, Leinen strecken sich mit.
func _apply_open(k: float) -> void:
	if _canopy == null:
		return
	var s := maxf(k, 0.05)
	# Beim Entfalten: erst lang und schmal (Schlauch), dann rund
	_canopy.scale = Vector3(s, lerpf(0.4, 1.0, k) * maxf(s, 0.3), s)
	_canopy.position = Vector3(0, lerpf(1.9, CANOPY_Y, minf(k * 1.6, 1.0)), 0)
	if _lines != null:
		_lines.visible = k > 0.05
		_lines.scale = Vector3(s, lerpf(0.4, 1.0, minf(k * 1.6, 1.0)), s)


## Wirksame Widerstandsfläche (m²) zur Zeit t nach dem Absprung.
static func cda_at(t: float) -> float:
	if t < PULL_DELAY:
		return CDA_BODY
	var k := clampf((t - PULL_DELAY) / INFLATE_TIME, 0.0, 1.0)
	return CDA_BODY + (CDA_OPEN - CDA_BODY) * k * k


func is_open() -> bool:
	return age >= PULL_DELAY + INFLATE_TIME


func _physics_process(dt: float) -> void:
	if on_ground:
		if _linger == 0.0 and _canopy != null:
			# Kappe fällt neben dem Piloten in sich zusammen
			_canopy.scale = Vector3(1.0, 0.08, 0.7)
			_canopy.position = Vector3(3.0, 0.15, 0.0)
			_lines.visible = false
		_linger += dt
		if _linger >= LINGER_TIME:
			queue_free()
		return
	step(dt)


## Ein Schritt (auch aus Tests). Widerstand halb-implizit: v_rel /= 1 + k |v_rel| dt (stabil).
func step(dt: float) -> void:
	age += dt
	var pos := global_position
	var w := Weather.wind_at(pos)
	velocity.y -= GRAVITY * dt
	var rel := velocity - w
	var k := 0.5 * FlightModel.air_density(pos.y) * cda_at(age) / MASS
	var f := 1.0 / (1.0 + k * rel.length() * dt)
	var drag := rel * (f - 1.0) / dt
	velocity = w + rel * f
	if age > PULL_DELAY:
		opening_g = maxf(opening_g, drag.length() / GRAVITY)
	pos += velocity * dt
	if _canopy != null:
		_apply_open(clampf((age - PULL_DELAY) / INFLATE_TIME, 0.0, 1.0))
		# Pendeln/Ausrichtung: Figur schaut in Fahrtrichtung über Grund (ruhig nachgeführt)
		var hv := Vector3(velocity.x, 0.0, velocity.z)
		if hv.length() > 0.5 and _figure != null:
			var want := atan2(-hv.x, -hv.z)
			_figure.rotation.y = lerp_angle(_figure.rotation.y, want, clampf(dt * 0.8, 0.0, 1.0))
	var g := WorldGround.height_at(pos.x, pos.z)
	var wl := WorldGround.water_level_at(pos.x, pos.z)
	var surface := g if is_nan(wl) else maxf(g, wl)
	global_position = pos
	if pos.y <= surface:
		global_position.y = surface
		landing_speed = -velocity.y
		in_water = not is_nan(wl) and wl > g
		on_ground = true
		if survives and landing_speed > LAND_KILL_SPEED * (2.0 if in_water else 1.0):
			survives = false
			if pilot != null:
				pilot.on_killed()
		velocity = Vector3.ZERO
		landed.emit(self)
