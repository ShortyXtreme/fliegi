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
		GroundNav.register_static(self, Vector3(0, 0, 0.05), Vector2(SIZE.x * 0.5, SIZE.z * 0.5), true)


func _enter_tree() -> void:
	if not all_tugs.has(self):
		all_tugs.append(self)


func _exit_tree() -> void:
	all_tugs.erase(self)


## M4.13: Fahrt (m/s, längs; < 0 rückwärts) und ob er gerade fährt (Verkehr, Hindernisse der Wegsuche).
var speed := 0.0


func moving() -> bool:
	return absf(speed) > 0.05 or state == State.TOWING


func busy() -> bool:
	return state == State.TO_HOOK or state == State.TOWING


func arrived() -> bool:
	return state == State.TOWING or (state == State.TO_HOOK and _way.is_empty())


func park() -> void:
	state = State.PARKED
	speed = 0.0
	_nav_on = false
	_place_at(home, HOME_FACING)


## Zur Maschine fahren: Wegpunkte (letzter = Haken vor der Nase). Unterwegs nach Hause: erst die restlichen Punkte des
## Heimwegs (ohne den Stellplatz), dann die neuen.
## M4.13 (PO 01.01. „auch der Schlepper soll selbständig Wege suchen“): mit VehicleNav plant der Schlepper selbst von
## seiner Lage zum letzten Punkt in der Richtung facing (Haken-Lage, HangarService.tug_hold_pose) – die Zwischenpunkte
## braucht er dann nicht; ohne Weg (Planung gescheitert) fährt er wie vorher die Punkte ab.
func go_to(points: Array, facing := Vector3.ZERO, target: Node3D = null) -> void:
	hook_target = target
	var pre := []
	if state == State.RETURNING and _way.size() > 1 and not VehicleNav.enabled:
		pre = _way.slice(0, _way.size() - 1)
	_way = pre + points.duplicate()
	state = State.TO_HOOK
	blocked_run = 0
	_nav_begin(points[-1] if not points.is_empty() else global_position, facing)


## Heimfahrt über die Wegpunkte via, zuletzt der Stellplatz.
func go_home(via: Array = []) -> void:
	hook_target = null
	_way = via.duplicate()
	_way.append(home)
	state = State.RETURNING
	blocked_run = 0
	_nav_begin(home, HOME_FACING)


## Restliche Wegpunkte (Tests).
func way() -> Array:
	return _way.duplicate()


## Während des Schleppens: Lage vorgeben (Position, Fahrtrichtung) und Seil zur Maschine.
func hold_at(p: Vector3, dir: Vector3, a: Node3D) -> void:
	state = State.TOWING
	_nav_on = false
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
## M4.13: persons = false – Personen prüft beim Fahren mit Wegsuche der Verkehr (GroundTraffic, entlang des Wegs statt
## eines geraden Kastens vor dem Kühler, der in Kurven Leute neben dem Weg erfasste).
func path_clear(p: Vector3, dir: Vector3, halls: Array = [], persons := true) -> bool:
	last_blocker = null
	var f := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 1e-4 else -global_transform.basis.z
	var r := Vector3(-f.z, 0, f.x)
	for w in (GroundNav.walkers if persons else []):
		if not is_instance_valid(w) or not (w is Node3D) or w == driver:
			continue
		var d := (w as Node3D).global_position - p
		d.y = 0.0
		var ahead := d.dot(f)
		if ahead > -SIZE.z * 0.5 and ahead < SIZE.z * 0.5 + CLEAR_AHEAD and absf(d.dot(r)) < SIZE.x * 0.5 + 0.4:
			if OS.has_environment("VNAVDBG") and waited % 60 == 0:
				print("  Schlepper versperrt: Person %s" % (w as Node).name)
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
					if OS.has_environment("VNAVDBG") and waited % 60 == 0:
						print("  Schlepper versperrt: Maschine %s bei %s" % [m.name, q])
					return false
	for xf: Transform3D in halls:
		var inv := xf.affine_inverse()
		for q in pts:
			if HangarGeometry.in_wall(inv, q):
				if OS.has_environment("VNAVDBG") and waited % 60 == 0:
					print("  Schlepper versperrt: Wand bei %s" % q)
				return false
	# M4.11 (S4): Tank-/Munitionswagen
	var vnodes := []
	for m in GroundNav.movers:
		if m is GroundVehicle and is_instance_valid(m) and m.is_inside_tree():
			vnodes.append(m)
	for t in TowTug.all_tugs:
		if is_instance_valid(t) and t != self and (t as Node3D).is_inside_tree():
			vnodes.append(t)
	var vrs := HangarGeometry.vehicle_rects([self])
	var own := [Vector2(p.x, p.z), Vector2(f.x, f.z).normalized(), SIZE.x * 0.5, SIZE.z * 0.5]
	for vi in vrs.size():
		var vr = vrs[vi]
		# M4.13: auch umgekehrt – Ecken des Wagens im eigenen Rechteck (eine Wagenecke passte zwischen die Prüfpunkte)
		var vf: Vector2 = vr[1]
		var vs := Vector2(-vf.y, vf.x)
		var corner_hit := false
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if HangarGeometry.in_vehicle((vr[0] as Vector2) + vs * float(vr[2]) * sx + vf * float(vr[3]) * sz, own, 0.3):
					corner_hit = true
		if corner_hit:
			last_blocker = vnodes[vi] if vi < vnodes.size() else null
			return false
		for q in pts:
			if HangarGeometry.in_vehicle(q, vr, 0.3):
				last_blocker = vnodes[vi] if vi < vnodes.size() else null
				if OS.has_environment("VNAVDBG") and waited % 60 == 0:
					print("  Schlepper versperrt: Wagen bei %s" % q)
				return false
	return true


var halls_xf: Array = []


func tick(dt: float) -> void:
	if state == State.TOWING:
		_update_rope()               # Tempo setzt HangarService (steht er, ist es 0)
		return
	if _way.is_empty():
		speed = 0.0
		if state == State.RETURNING:
			park()
		return
	if _nav_on:
		_nav_tick(dt)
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


# --- M4.13 Boden-KI: Fahren mit Wegsuche -------------------------------------------------------------------------
## Stellplatz-Richtung (wie bisher park()), Wendekreis (m), Tempo/Beschleunigung, Arbeitseinheiten der Wegsuche je
## tick (der Schlepper rechnet seine Wege selbst – auch bei großen Schritten in den Tests), Neuplanungen bis Rückfall.
const HOME_FACING := Vector3(1, 0, 0)
const NAV_RADIUS := 3.6
const NAV_V := HangarService.TUG_SPEED
const NAV_V_REV := 1.4
const NAV_ACC := 1.0
const NAV_DEC := 1.6
const NAV_LAT := 1.3
const NAV_BUDGET := 1800
const NAV_MAX_REPLANS := 4
## Zirkel der Kreiskette (für den Verkehr) und Messwerte.
var nav_stats := {plans = 0, replans = 0, fallbacks = 0, reason = ""}
var _nav_on := false
## Maschine, zu der der Schlepper gerade fährt (ihr Schleppweg ist kein Hindernis für ihn).
var hook_target: Node3D = null
## Wer den Weg zuletzt versperrt hat (path_clear), für die Verklemmungs-Erkennung des Verkehrs.
var last_blocker: Node = null
var _nav_goal := Vector3.ZERO
var _nav_facing := Vector3.ZERO
var _plan: VehiclePlanner = null
var _pp := PackedVector3Array()
var _py := PackedFloat32Array()
var _pr := PackedByteArray()
var _ps := PackedFloat32Array()
var _s := 0.0
var _seg := 0
var _nav_replans := 0
var _stop_t := 0.0


func _nav_begin(goal: Vector3, facing: Vector3) -> void:
	if not VehicleNav.enabled or not is_inside_tree():
		_nav_on = false
		return
	_nav_on = true
	_nav_goal = Vector3(goal.x, WorldGround.height_at(goal.x, goal.z), goal.z)
	_nav_facing = Vector3(facing.x, 0, facing.z)
	_nav_replans = 0
	_nav_plan()


func _yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func heading() -> float:
	var f := -global_transform.basis.z
	return atan2(-f.x, -f.z)


func _nav_plan() -> void:
	if _plan != null:
		VehicleNav.cancel(_plan)
	var p := VehiclePlanner.new()
	p.start_p = global_position
	p.start_yaw = heading()
	p.goal_p = _nav_goal
	p.goal_yaw = _yaw_of(_nav_facing) if _nav_facing.length_squared() > 0.01 else NAN
	p.hw = SIZE.x * 0.5
	p.hl = SIZE.z * 0.5
	p.radius = NAV_RADIUS
	p.reverse = true
	p.margin = 0.3
	p.margin_dyn = 0.35
	p.goal_tol = 0.5
	p.yaw_tol = deg_to_rad(8.0)
	var ex: Array = [self]
	if towed != null:
		ex.append(towed)
	p.dyn = VehicleNav.dyn_obstacles(ex, [hook_target] if hook_target != null else [])
	if _nav_replans > 0:
		# nach einer Sperre: stehende Personen in der Nähe umfahren (sie gehen sonst gleich aus dem Weg)
		for w in GroundNav.walkers:
			if is_instance_valid(w) and w != driver and (w as Node3D).is_inside_tree() and (w as Node3D).visible \
					and (w as Node3D).global_position.distance_to(global_position) < 30.0:
				p.dyn.append(GroundNav._circle((w as Node3D).global_position, 0.6))
	p.label = "Schlepper"
	_plan = p
	_pp = PackedVector3Array()
	nav_stats.plans += 1


func _nav_tick(dt: float) -> void:
	if _plan != null:
		_plan.step(NAV_BUDGET)
		if not _plan.done():
			speed = move_toward(speed, 0.0, NAV_DEC * dt)
			return
		if OS.has_environment("VNAVDBG"):
			print("VNAV Schlepper: %s Länge %.1f, %d Knoten, %d Einheiten %s; %s -> %s" % ["ok" if _plan.ok() else "FEHLER", _plan.length, _plan.expanded, _plan.work, _plan.fail_reason, global_position.snapped(Vector3.ONE * 0.1), _nav_goal.snapped(Vector3.ONE * 0.1)])
		if _plan.ok():
			_pp = _plan.path_p
			_py = _plan.path_yaw
			_pr = _plan.path_rev
			_ps.resize(_pp.size())
			var acc := 0.0
			for k in _pp.size():
				if k > 0:
					acc += Vector2(_pp[k].x - _pp[k - 1].x, _pp[k].z - _pp[k - 1].z).length()
				_ps[k] = acc
			_s = 0.0
			_seg = _seg_end(0)
			_plan = null
		else:
			nav_stats.reason = _plan.fail_reason
			_plan = null
			_nav_fallback()
			return
	if _pp.size() < 2:
		_nav_arrive()
		return
	var n := _pp.size()
	var rev := _pr[mini(_seg_index(_s) + 1, n - 1)] == 1
	var s_end := _ps[_seg]
	var d_end := s_end - _s
	# Tempo: Kurve voraus, Haltepunkt, Verkehr
	var cap := NAV_V_REV if rev else NAV_V
	var i0 := _seg_index(_s)
	var k := i0
	while k < _seg and _ps[k] - _s < 10.0:
		var ds := _ps[k + 1] - _ps[k]
		if ds > 1e-3:
			var kap := absf(wrapf(_py[k + 1] - _py[k], -PI, PI)) / ds
			if kap > 1e-3:
				cap = minf(cap, sqrt(NAV_LAT / kap + 2.0 * NAV_DEC * maxf(_ps[k] - _s, 0.0)))
		k += 1
	cap = minf(cap, sqrt(2.0 * NAV_DEC * maxf(d_end, 0.0)) + (0.25 if d_end > 0.05 else 0.0))
	var stop := _traffic_stop(rev)
	if OS.has_environment("VNAVDBG") and Engine.get_physics_frames() % 1 == 0 and waited % 40 == 0:
		pass
	if stop < INF:
		cap = minf(cap, sqrt(2.0 * NAV_DEC * maxf(stop - 0.3, 0.0)) if stop > 0.4 else 0.0)
	var v0 := absf(speed)
	var v1 := move_toward(v0, cap, (NAV_ACC if cap > v0 else NAV_DEC * 1.5) * dt)
	# harte Prüfung der nächsten Lage (Wand, Maschine, Wagen, Person vor dem Kühler) – wie bisher: dann warten
	var step := minf(v1 * dt, maxf(d_end, 0.0))
	if step > 1e-4:
		var nxt := _pose_at(_s + step + 0.5)
		var dirv := Vector3(-sin(nxt[1]), 0, -cos(nxt[1])) * (-1.0 if rev else 1.0)
		if not path_clear(nxt[0], dirv, halls_xf, false):
			waited += 1
			blocked_run += 1
			speed = 0.0
			if blocked_run >= FALLBACK_WAITS:
				blocked_run = 0
				_nav_replan("versperrt")
			return
	blocked_run = 0
	_s += step
	speed = v1 * (-1.0 if rev else 1.0)
	var pose := _pose_at(_s)
	_place_at(pose[0], Vector3(-sin(pose[1]), 0, -cos(pose[1])))
	if stop < 0.5 and v1 < 0.05:
		_stop_t += dt
		if _stop_t > 20.0:
			_stop_t = 0.0
			_nav_replan("wartet lange")
			return
	else:
		_stop_t = 0.0
	if _s >= s_end - 0.02:
		if _seg >= n - 1:
			_nav_arrive()
		elif v1 < 0.1:
			_seg = _seg_end(_seg)        # Richtungswechsel im Stand


func _nav_arrive() -> void:
	speed = 0.0
	_pp = PackedVector3Array()
	_way.clear()
	_nav_on = false
	if state == State.RETURNING:
		park()


func _nav_replan(why: String) -> void:
	_nav_replans += 1
	nav_stats.replans += 1
	nav_stats.reason = why
	if _nav_replans > NAV_MAX_REPLANS:
		_nav_fallback()
		return
	_nav_plan()


## Rückfall auf die alte Fahrweise (Wegpunkte geradeaus, Warten, Rückfall-Regeln) – nur wenn keine Planung gelingt.
func _nav_fallback() -> void:
	nav_stats.fallbacks += 1
	_nav_on = false
	speed = 0.0
	print("Schlepper: keine Wegsuche möglich (%s) – fährt die Wegpunkte ab" % nav_stats.reason)


func _seg_end(from: int) -> int:
	var n := _pp.size()
	if from >= n - 1:
		return n - 1
	var d := _pr[from + 1]
	var k := from + 1
	while k + 1 < n and _pr[k + 1] == d:
		k += 1
	return k


func _seg_index(s: float) -> int:
	var lo := 0
	var hi := _pp.size() - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if _ps[m] <= s:
			lo = m
		else:
			hi = m
	return lo


## Lage auf dem Weg bei s: [Position, Gierwinkel].
func _pose_at(s: float) -> Array:
	var n := _pp.size()
	s = clampf(s, 0.0, _ps[n - 1])
	var i := _seg_index(s)
	var j := mini(i + 1, n - 1)
	var ds := _ps[j] - _ps[i]
	var t := (s - _ps[i]) / ds if ds > 1e-5 else 0.0
	var y := _py[i] + wrapf(_py[j] - _py[i], -PI, PI) * t
	return [_pp[i].lerp(_pp[j], t), y]


## Haltepunkt (m Weg) vor Personen, Wagen, rollenden/geschleppten Maschinen (GroundTraffic), INF = frei; meldet den
## eigenen Fahrweg für die Wagen.
func _traffic_stop(rev: bool) -> float:
	var look := speed * speed / (2.0 * NAV_DEC) + SIZE.z + 4.0
	var cor := []
	var i := _seg_index(_s)
	var last := -INF
	while i <= _seg:
		var s := _ps[i] - _s
		if s > look:
			break
		if s >= 0.0 and s - last >= 0.9:
			cor.append([_pp[i].x, _pp[i].z, _py[i], s])
			last = s
		i += 1
	var offs := PackedFloat32Array([-SIZE.z * 0.25, SIZE.z * 0.25])
	var r := sqrt(SIZE.x * SIZE.x * 0.25 + SIZE.z * SIZE.z / 16.0)
	var ex: Array = [driver]
	if towed != null:
		ex.append(towed)
	if hook_target != null:
		ex.append(hook_target)
	var res := GroundTraffic.check(self, GroundTraffic.Cls.TUG, cor, offs, r, ex)
	if OS.has_environment("VNAVDBG") and res.stop_at < 1.0:
		print("  Schlepper Verkehr: Halt %.1f wegen %s %s" % [res.stop_at, res.kind, res.blocker.name if res.blocker != null else "-"])
	GroundTraffic.publish(self, GroundTraffic.Cls.TUG, cor, offs, r, res.blocker if res.stop_at < 2.0 else null)
	return res.stop_at
