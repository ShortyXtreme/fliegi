class_name TowTug
extends Node3D
## M4.9: Schlepper des Platzes (kleiner Zugwagen der späten 1930er, im Code gebaut) – fährt zur Maschine, zieht sie am
## Seil (Hinausschleppen) bzw. schiebt sie (Hineinschleppen) und fährt zurück an seinen Stellplatz neben der ersten
## Halle. Die Maschine bewegt HangarService auf dem geprüften Weg.
## M4.9b (PO 25.12.): Kollision – Fahrzeug und Seil sind AnimatableBody3D (Schicht GROUND_VEHICLE: Spielerfigur läuft
## nicht hindurch, Maschinen-Fahrwerk sieht es); vor jedem Schritt prüft der Schlepper den Weg (path_clear): Person
## vor dem Kühler, fremde Maschine (Grundriss) oder Hallenwand – dann wartet er (auch beim Schleppen).

## M4.11 (Prüfung 31.12. S3, Tester „Schlepper bleibt hängen“): Heimweg nicht mehr per Luftlinie (die führte durch die
## eben abgestellte Maschine, der Schlepper wartete ewig und alle weiteren Aufträge stauten sich), sondern auf
## Wegpunkten über die Schleppspur (HangarService._home_route). Ein neuer Auftrag während der Heimfahrt übernimmt die
## restlichen Wegpunkte (ohne den Stellplatz). Rückfall: nach FALLBACK_WAITS Wartezyklen in Folge überspringt der
## Schlepper den versperrten Wegpunkt; auf dem Heimweg ohne weitere Punkte stellt er sich an seinen Stellplatz, auf dem
## Weg zum Haken an den Haken, wenn dort frei ist. S4: Wagen (GroundVehicle) zählen bei path_clear als Hindernis.

enum State { PARKED, TO_HOOK, TOWING, RETURNING }
const FALLBACK_WAITS := 180
## Alle Schlepper im Baum (Fahrzeug-Prüfungen in HangarGeometry.vehicle_rects).
static var all_tugs: Array = []
## Wartezyklen in Folge (Rückfall) und wie oft der Rückfall gegriffen hat (Tests).
var blocked_run := 0
var fallbacks := 0

var state := State.PARKED
var home := Vector3.ZERO
var _way: Array = []
var rope: MeshInstance3D
var _rope_to: Node3D = null
var driver: DeskFigure = null
var body: AnimatableBody3D = null
var rope_body: AnimatableBody3D = null
## Schritte, in denen der Weg versperrt war (Tests).
var waited := 0
## Maschine am Seil (wird bei der Weg-Prüfung nicht als Hindernis gezählt).
var towed: Node3D = null
const SIZE := Vector3(1.8, 1.5, 3.1)
const CLEAR_AHEAD := 1.6
## Sitz (Oberkante, Mitte längs) und Zughaken hinten (Schlepper-lokal, −Z = vorn).
const SEAT_TOP := 1.105
const SEAT_Z := 0.86
const HITCH := Vector3(0, 0.5, 1.68)


## M4.11 (Tester „Typ sitzt im Schlepper“, „kein Klotz“): kleiner Radschlepper der späten 1930er (Bauart Ackerschlepper
## mit Zughaken): lange Motorhaube mit Kühlergrill und Scheinwerfern, kleine Vorder-, große Hinterräder mit Kotflügeln,
## Trittblech, Schalensitz auf einem Pfosten, schräge Lenksäule, stehender Auspuff, Zugmaul hinten.
func _build_model() -> void:
	var paint := HallProps.mat("schlepper", Color(0.30, 0.34, 0.24), 0.7, 0.2)
	var paint_d := HallProps.mat("schlepper_dunkel", Color(0.22, 0.25, 0.18), 0.75, 0.2)
	var iron := HallProps.mat("eisen", Color(0.12, 0.12, 0.13), 0.6, 0.6)
	var steel := HallProps.mat("stahl_blank", Color(0.45, 0.45, 0.43), 0.28, 0.85)
	var tyre := HallProps.mat("reifen", Color(0.06, 0.06, 0.06), 0.9)
	var rim := HallProps.mat("felge_rot", Color(0.45, 0.12, 0.08), 0.6, 0.3)
	var leather := HallProps.mat("leder", Color(0.30, 0.20, 0.12), 0.7)
	var glass := HallProps.mat("lampenglas", Color(0.85, 0.82, 0.7), 0.2, 0.0, Color(0.15, 0.14, 0.1))
	if WeatherMaterials.enabled():
		ClearcoatDetail.apply(glass, 1.0, 0.15)
	HallProps.box(self, Vector3(0.8, 0.18, 2.75), iron, Vector3(0, 0.52, 0.08), Vector3.ZERO, true)       # Rahmen
	# Grafik „High-Poly + LOD“: Haube, Kühler, Sitz mit gerundeten Kanten, Räder mit Flanken/Stollen/Felge,
	# gewölbte Kotflügel, Lenkrad als Ring, Scheinwerfer als Schale (Kollision unverändert: Box SIZE)
	HallProps.shape(self, MeshShapes.rounded_box(Vector3(0.86, 0.6, 1.45), 0.07), paint, Vector3(0, 0.95, -0.62), Vector3.ZERO, true)
	HallProps.shape(self, MeshShapes.rounded_box(Vector3(0.66, 0.12, 1.42), 0.05), paint, Vector3(0, 1.29, -0.62), Vector3.ZERO, true)
	for sx in [-1.0, 1.0]:
		for k in 4:
			HallProps.box(self, Vector3(0.01, 0.3, 0.05), paint_d, Vector3(sx * 0.435, 1.0, -0.95 + k * 0.14))   # Lüftungsschlitze
		HallProps.shape(self, MeshShapes.lamp(0.094, 0.09), iron, Vector3(sx * 0.5, 1.12, -1.28), Vector3(-PI * 0.5, 0, 0))   # Scheinwerfer
		HallProps.shape(self, MeshShapes.disc(0.08, 0.02), glass, Vector3(sx * 0.5, 1.12, -1.322), Vector3(PI * 0.5, 0, 0))
		HallProps.box(self, Vector3(0.05, 0.05, 0.2), iron, Vector3(sx * 0.47, 1.12, -1.18))
	HallProps.shape(self, MeshShapes.rounded_box(Vector3(0.9, 0.72, 0.07), 0.03, 2), iron, Vector3(0, 0.95, -1.37), Vector3.ZERO, true)   # Kühler
	for k in 7:
		HallProps.box(self, Vector3(0.025, 0.6, 0.02), steel, Vector3(-0.33 + k * 0.11, 0.95, -1.41))     # Grillstäbe
	HallProps.cyl(self, 0.05, 0.05, 0.06, steel, Vector3(0, 1.38, -1.2))                                  # Kühlerdeckel
	HallProps.cyl(self, 0.05, 0.05, 0.85, iron, Vector3(-0.28, 1.72, -1.0))                               # Auspuff
	HallProps.cyl(self, 0.07, 0.05, 0.08, iron, Vector3(-0.28, 2.17, -1.0))
	# Räder: vorn klein, hinten groß (mit Felge), Achsen
	for sx in [-1.0, 1.0]:
		HallProps.shape(self, MeshShapes.tyre(0.34, 0.16, 36), _tyre_mat(tyre, 0.34), Vector3(sx * 0.58, 0.34, -0.95), Vector3(0, 0, PI * 0.5))
		HallProps.shape(self, MeshShapes.rim(0.2, 0.15), rim, Vector3(sx * 0.58, 0.34, -0.95), Vector3(0, 0, PI * 0.5))
		HallProps.shape(self, MeshShapes.tyre(0.58, 0.3, 48), _tyre_mat(tyre, 0.58), Vector3(sx * 0.72, 0.58, 0.72), Vector3(0, 0, PI * 0.5), true)
		HallProps.shape(self, MeshShapes.rim(0.33, 0.28, 8), rim, Vector3(sx * 0.72, 0.58, 0.72), Vector3(0, 0, PI * 0.5))
		# Kotflügel über dem Hinterrad: gewölbtes Blech im Bogen
		HallProps.shape(self, MeshShapes.fender(0.66, 0.36, 0.3, PI - 0.3, 0.02, 24), paint, Vector3(sx * 0.72, 0.58, 0.72), Vector3.ZERO, true)
	HallProps.box(self, Vector3(1.0, 0.05, 0.08), iron, Vector3(0, 0.34, -0.95))                          # Vorderachse
	HallProps.box(self, Vector3(1.15, 0.1, 0.12), iron, Vector3(0, 0.58, 0.72))                           # Hinterachse
	HallProps.box(self, Vector3(1.0, 0.04, 0.62), HallProps.mat("riffelblech", Color(0.25, 0.25, 0.24), 0.5, 0.7),
		Vector3(0, 0.62, 0.42))                                                                             # Trittblech
	# Sitz auf Pfosten, Rückenlehne
	HallProps.cyl(self, 0.04, 0.05, 0.42, iron, Vector3(0, 0.85, SEAT_Z))
	HallProps.shape(self, MeshShapes.rounded_box(Vector3(0.48, 0.07, 0.42), 0.03), leather, Vector3(0, SEAT_TOP - 0.035, SEAT_Z))
	HallProps.shape(self, MeshShapes.rounded_box(Vector3(0.46, 0.3, 0.06), 0.025), leather, Vector3(0, SEAT_TOP + 0.17, SEAT_Z + 0.24),
			Vector3(-0.2, 0, 0))
	# Lenksäule schräg nach hinten oben, Lenkrad senkrecht zur Säule
	HallProps.cyl(self, 0.03, 0.03, 0.62, iron, Vector3(0, 1.17, 0.22), Vector3(0.75, 0, 0))
	var wheel := Node3D.new()
	add_child(wheel)
	wheel.position = Vector3(0, 1.4, 0.43)
	wheel.rotation = Vector3(0.75, 0, 0)
	HallProps.shape(wheel, MeshShapes.torus(0.175, 0.014), iron, Vector3.ZERO)
	for k in 3:
		var sp := HallProps.box(wheel, Vector3(0.17, 0.012, 0.02), iron, Vector3(cos(TAU * k / 3.0), 0, sin(TAU * k / 3.0)) * 0.085)
		sp.rotation.y = -TAU * k / 3.0
	HallProps.cyl(self, 0.03, 0.03, 0.035, steel, Vector3(0, 1.4, 0.43), Vector3(0.75, 0, 0))
	# Zugmaul hinten
	HallProps.box(self, Vector3(0.14, 0.14, 0.36), iron, Vector3(0, HITCH.y, HITCH.z - 0.2))
	HallProps.cyl(self, 0.07, 0.07, 0.04, iron, Vector3(0, HITCH.y, HITCH.z))


static var _tyres := {}


## Grafik „Normal Mapping“: Reifen mit Profil (tyre.gdshader); ohne Bildschirm das einfache Material.
static func _tyre_mat(plain: Material, r: float) -> Material:
	if not WeatherMaterials.enabled():
		return plain
	if not _tyres.has(r):
		var m := ShaderMaterial.new()
		m.shader = load("res://world/materials/tyre.gdshader")
		m.set_shader_parameter(&"radius", r)
		_tyres[r] = GroundTextures.bind(m, "paint")
	return _tyres[r]


func _ready() -> void:
	_build_model()
	var m := MeshInstance3D.new()
	m.name = "Seil"
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.02
	c.height = 1.0
	c.radial_segments = 6
	m.mesh = c
	m.material_override = HallProps.mat("seil", Color(0.45, 0.38, 0.25), 0.9)
	m.top_level = true
	m.visible = false
	add_child(m)
	rope = m
	body = AnimatableBody3D.new()
	body.name = "Kollision"
	body.collision_layer = Layers.GROUND_VEHICLE
	body.collision_mask = 0
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = SIZE
	cs.shape = bs
	cs.position = Vector3(0, SIZE.y * 0.5, 0.05)
	body.add_child(cs)
	add_child(body)
	rope_body = AnimatableBody3D.new()
	rope_body.name = "SeilKollision"
	rope_body.collision_layer = Layers.GROUND_VEHICLE
	rope_body.collision_mask = 0
	rope_body.sync_to_physics = false
	rope_body.top_level = true
	var rcs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(0.12, 0.12, 1.0)
	rcs.shape = rb
	rope_body.add_child(rcs)
	rope_body.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(rope_body)
	# M4.11 (Tester „Typ sitzt im Schlepper“): Fahrer mit der Hüfte auf der Sitzfläche (SEAT_TOP), Füße auf dem
	# Trittblech, Hände am Lenkrad (vorher saß die Figur zu tief und vor dem Sitz, Beine im Motorblock).
	driver = DeskFigure.new()
	driver.name = "Fahrer"
	add_child(driver)
	ContactShadow.blob(self, Vector2(SIZE.x + 0.6, SIZE.z + 0.5), Vector3(0, ContactShadow.FLOOR_CLEARANCE, 0.05), 0.55)   # Grafik „AO“
	driver.position = Vector3(0, SEAT_TOP + 0.03 - DeskFigure.SEAT_Y, SEAT_Z + 0.04)
	if is_inside_tree():
		GroundNav.register_static(self, Vector3(0, 0, 0.05), Vector2(SIZE.x * 0.5, SIZE.z * 0.5))


func _enter_tree() -> void:
	if not all_tugs.has(self):
		all_tugs.append(self)


func _exit_tree() -> void:
	all_tugs.erase(self)


func busy() -> bool:
	return state == State.TO_HOOK or state == State.TOWING


func arrived() -> bool:
	return state == State.TOWING or (state == State.TO_HOOK and _way.is_empty())


func park() -> void:
	state = State.PARKED
	_place_at(home, Vector3(1, 0, 0))


## Zur Maschine fahren: Wegpunkte (letzter = Haken vor der Nase). Unterwegs nach Hause: erst die restlichen Punkte des
## Heimwegs (ohne den Stellplatz), dann die neuen.
func go_to(points: Array) -> void:
	var pre := []
	if state == State.RETURNING and _way.size() > 1:
		pre = _way.slice(0, _way.size() - 1)
	_way = pre + points.duplicate()
	state = State.TO_HOOK
	blocked_run = 0


## Heimfahrt über die Wegpunkte via, zuletzt der Stellplatz.
func go_home(via: Array = []) -> void:
	_way = via.duplicate()
	_way.append(home)
	state = State.RETURNING
	blocked_run = 0


## Restliche Wegpunkte (Tests).
func way() -> Array:
	return _way.duplicate()


## Während des Schleppens: Lage vorgeben (Position, Fahrtrichtung) und Seil zur Maschine.
func hold_at(p: Vector3, dir: Vector3, a: Node3D) -> void:
	state = State.TOWING
	towed = a
	_way.clear()
	_place_at(p, dir)
	_rope_to = a
	_update_rope()


func release_rope() -> void:
	_rope_to = null
	towed = null
	if rope != null:
		rope.visible = false
	if rope_body != null:
		rope_body.process_mode = Node.PROCESS_MODE_DISABLED
		rope_body.global_position = Vector3(0, -500, 0) if rope_body.is_inside_tree() else Vector3.ZERO


## Weg frei für den Schlepper bei Lage p (Boden) und Fahrtrichtung dir? Person vor dem Kühler, fremde Maschine im
## Grundriss des Schleppers, Hallenwand. halls = globale Hallen-Lagen.
func path_clear(p: Vector3, dir: Vector3, halls: Array = []) -> bool:
	var f := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 1e-4 else -global_transform.basis.z
	var r := Vector3(-f.z, 0, f.x)
	for w in GroundNav.walkers:
		if not is_instance_valid(w) or not (w is Node3D) or w == driver:
			continue
		var d := (w as Node3D).global_position - p
		d.y = 0.0
		var ahead := d.dot(f)
		if ahead > -SIZE.z * 0.5 and ahead < SIZE.z * 0.5 + CLEAR_AHEAD and absf(d.dot(r)) < SIZE.x * 0.5 + 0.4:
			return false
	var pts := PackedVector2Array()
	for lx in [-SIZE.x * 0.5, 0.0, SIZE.x * 0.5]:
		for lz in [-SIZE.z * 0.5, 0.0, SIZE.z * 0.5]:
			var q: Vector3 = p + r * lx + f * lz
			pts.append(Vector2(q.x, q.z))
	for m in GroundNav.movers:
		if m is Aircraft and is_instance_valid(m) and m != towed and m.is_inside_tree():
			var nose := -(m as Aircraft).global_transform.basis.z
			for q in pts:
				if HangarGeometry.inside_aircraft(q, (m as Node3D).global_position, nose, 0.3):
					return false
	for xf: Transform3D in halls:
		var inv := xf.affine_inverse()
		for q in pts:
			if HangarGeometry.in_wall(inv, q):
				return false
	# M4.11 (S4): Tank-/Munitionswagen
	for vr in HangarGeometry.vehicle_rects([self]):
		for q in pts:
			if HangarGeometry.in_vehicle(q, vr, 0.3):
				return false
	return true


var halls_xf: Array = []


func tick(dt: float) -> void:
	if state == State.TOWING:
		_update_rope()
		return
	if _way.is_empty():
		if state == State.RETURNING:
			park()
		return
	var to: Vector3 = _way[0]
	var cur := Vector3(global_position.x, 0, global_position.z)
	var d := Vector3(to.x, 0, to.z) - cur
	var step := HangarService.TUG_SPEED * dt
	var nxt := cur + d.normalized() * minf(step, d.length())
	if d.length() > 0.05 and not path_clear(nxt + d.normalized() * 0.5, d, halls_xf):
		waited += 1
		blocked_run += 1
		if blocked_run >= FALLBACK_WAITS:
			_fallback()
		return
	blocked_run = 0
	if d.length() <= step:
		_place_at(to, d if d.length() > 0.05 else -global_transform.basis.z)
		_way.pop_front()
	else:
		_place_at(cur + d.normalized() * step, d)



## Rückfall nach FALLBACK_WAITS Wartezyklen: versperrten Wegpunkt überspringen; Heimweg ohne weitere Punkte → an den
## Stellplatz; letzter Punkt zum Haken → dorthin, wenn der Haken frei ist (sonst weiter warten).
func _fallback() -> void:
	blocked_run = 0
	fallbacks += 1
	if _way.size() > 1:
		_way.pop_front()
		return
	if state == State.RETURNING:
		_way.clear()
		park()
		return
	if state == State.TO_HOOK and _way.size() == 1:
		var to: Vector3 = _way[0]
		var d := Vector3(to.x - global_position.x, 0, to.z - global_position.z)
		if path_clear(to, d if d.length() > 0.05 else -global_transform.basis.z, halls_xf):
			_place_at(to, d if d.length() > 0.05 else -global_transform.basis.z)
			_way.clear()


func _place_at(p: Vector3, dir: Vector3) -> void:
	var g := Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z)
	var f := Vector3(dir.x, 0, dir.z)
	if f.length() < 1e-4:
		f = Vector3.FORWARD
	if is_inside_tree():
		global_transform = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), g)
	else:
		transform = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), g)


func _update_rope() -> void:
	if rope == null or _rope_to == null or not is_instance_valid(_rope_to) or not is_inside_tree():
		if rope != null:
			rope.visible = false
		return
	var a := global_transform * HITCH
	var b := _rope_to.global_transform * Vector3(0, -0.75, -0.6)
	var d := b - a
	if d.length() < 0.1:
		rope.visible = false
		return
	rope.visible = true
	if rope_body != null:
		rope_body.process_mode = Node.PROCESS_MODE_INHERIT
		rope_body.global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT), (a + b) * 0.5)
		((rope_body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = Vector3(0.12, 0.12, d.length())
	var up := d.normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	var fwd := side.cross(up).normalized()
	rope.global_transform = Transform3D(Basis(side, up * d.length(), fwd), (a + b) * 0.5)
