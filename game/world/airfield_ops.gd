class_name AirfieldOps
extends Node3D
## M3 Paket 14: Bodenbetrieb eines Flugplatzes (aus TerrainWorld.airfield_layout(i)).
## Legt an: Tanklager (FuelDepot) und Munitionsbunker (AmmoBunker) mit Modellen, Hangar,
## Bodenmarken an den Abstellplätzen, Tankwagen und Munitionswagen (Modelle aus
## assets/ground/), GroundCrewDispatch (Automatik) und CREW_COUNT KI-Mechaniker mit Figur
## (crew_model.tscn, AnimationTree) und GroundCrewBrain.

const CREW_COUNT := 2
const CREW_MODEL := "res://characters/crew/anim/crew_model.tscn"
const MODELS := "res://assets/ground/%s.glb"
const CREW_NAMES := ["Mechaniker A", "Mechaniker B", "Mechaniker C"]
## Gebäude-Öffnung (−Z im Modell) zeigt nach +X (zum Rollweg/Abstellplatz).
const FACE_EAST := -PI * 0.5
## M3.1: Hallen nebeneinander nach Norden (Abstand Mitte–Mitte, m).
const HANGAR_COUNT := 3
const HANGAR_SPACING := 48.0

var layout: AirfieldLayout
var board: JobBoard
var depot: FuelDepot
var bunker: AmmoBunker
var dispatch: GroundCrewDispatch
var truck: FuelTruck
var cart: AmmoCart
var crews: Array[CrewCharacter] = []
var brains: Array[GroundCrewBrain] = []
## Diagnose: Name -> Anzahl MeshInstance3D der geladenen Modelle.
var model_meshes := {}
## M3.3: nur Kulisse (Hauptmenü): Modelle ohne Wegsuche/Kollision/Personal/Logik.
var decor_only := false
## M4 (Integration): Lager der Wirtschaft (Economy, Gebäude fuel_store/ammo_bunker der Nation) statt
## eigener M3-Lager – gleiches Objekt für Bodenbetrieb und Wirtschaft. Vor setup() setzen.
var preset_depot: FuelDepot = null
var preset_bunker: AmmoBunker = null
## M4.9: Flugzeuge in den Hallen, Schlepper (nur in der Partie, HangarService.start_in_hall).
var hangars: HangarService = null


static func load_model(n: String) -> Node3D:
	var p := MODELS % n
	if not ResourceLoader.exists(p):
		return null
	var ps := load(p) as PackedScene
	var m := ps.instantiate() as Node3D if ps != null else null
	if n == "hangar":
		scale_hangar(m)          # M4.9b: größere Halle überall gleich (Spiel, Menü, Werkzeuge, Tests)
	return m


static func mesh_count(n: Node) -> int:
	return n.find_children("*", "MeshInstance3D", true, false).size() if n != null else 0


## Alles anlegen (Server). host = Game (Fahrzeuge/Figuren hängen dort, damit Floating
## Origin und Tests sie finden), player_aircraft = Spieler-Maschine (Priorität).
func setup(l: AirfieldLayout, b: JobBoard, host: Node, player_aircraft: Array = []) -> void:
	layout = l
	board = b
	name = "AirfieldOps%d" % l.airfield_index
	depot = preset_depot if preset_depot != null else FuelDepot.new()
	bunker = preset_bunker if preset_bunker != null else AmmoBunker.new()
	_buildings()
	dispatch = GroundCrewDispatch.new()
	dispatch.name = "Dispatch%d" % l.airfield_index
	dispatch.board = b
	dispatch.depot = depot
	dispatch.store = bunker
	dispatch.watch_root = host
	dispatch.player_aircraft = player_aircraft
	dispatch.setup_from_layout(l)
	add_child(dispatch)
	_vehicles(host)
	for k in CREW_COUNT:
		_crew(host, k)
	hangars = HangarService.new()
	add_child(hangars)
	var halls := []
	for k in HANGAR_COUNT:
		var h := get_node_or_null("hangar" if k == 0 else "hangar_%d" % k)
		if h != null:
			halls.append(h)
	hangars.setup(l, halls, HangarService.start_in_hall and MatchSetup.current != null and not MatchSetup.zeitraffer)


## M3.3: Kulisse fürs Hauptmenü – dieselbe Aufstellung wie im Spiel (Gebäude, Hallen,
## Bodenmarken über _buildings(); Tank- und Munitionswagen an ihren Startplätzen; Flugzeuge
## auf den ersten Abstellplätzen), aber nur Modelle ohne Simulation.
func setup_decor(l: AirfieldLayout, parked := 3) -> void:
	layout = l
	decor_only = true
	name = "AirfieldDecor%d" % l.airfield_index
	_buildings()
	var vs := l.vehicle_spawns
	var tp := l.to_scene(vs[0]) if vs.size() > 0 else l.to_scene(l.fuel_depot) + Vector3(10, 0, 0)
	var cp := l.to_scene(vs[1]) if vs.size() > 1 else tp + Vector3(0, 0, -12)
	_put(load_model("fuel_truck"), "fuel_truck", tp, 0.0)
	_put(load_model("ammo_cart"), "ammo_cart", cp, 0.0)
	for i in mini(parked, l.parking_count()):
		var m := AircraftVisual._load_rig_model(AircraftVisual.RIG_MODEL)
		if m == null:
			break
		if l.nation_id != Nations.BLUE:
			AircraftVisual._apply_enemy_skin(m)
		AircraftPaint.apply(m, l.nation_id != Nations.BLUE)
		var holder := Node3D.new()
		holder.name = "parked_%d" % i
		add_child(holder)
		m.rotation_degrees = Vector3(0, 180, 0)   # Rig: Nase +Z, Godot: Nase -Z
		holder.add_child(m)
		var xf := l.parking_transform(i)
		var bb := GroundNav.model_aabb(m)
		holder.global_transform = Transform3D(xf.basis, _ground(xf.origin) - Vector3(0, bb.position.y, 0))
		model_meshes["parked"] = mesh_count(m)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, WorldGround.height_at(p.x, p.z), p.z)


func _put(model: Node3D, key: String, pos: Vector3, yaw: float) -> Node3D:
	if model == null:
		model_meshes[key] = 0
		return null
	model.name = key
	add_child(model)
	model.global_transform = Transform3D(Basis(Vector3.UP, yaw), _ground(pos))
	if not key.begins_with("hangar"):   # Halle: dress_hangar
		WeatherMaterials.apply(model, "gebaeude")
	model_meshes[key] = mesh_count(model)
	return model


func _buildings() -> void:
	var fd := _put(load_model("fuel_depot"), "fuel_depot", layout.to_scene(layout.fuel_depot), FACE_EAST)
	var ab := _put(load_model("ammo_bunker"), "ammo_bunker", layout.to_scene(layout.ammo_bunker), FACE_EAST)
	# M3.1: Gebäude als Hindernisse der Wegsuche (Personal und Wagen) und mit Kollision
	for m in [fd, ab]:
		ground_shadow(m)
		if m != null and not decor_only:
			GroundNav.register_model(m)
			_solid(m)
	# M3.1: alle Hallen als Modell (vorher Halle 1/2 und Turm graue Platzhalter in TerrainWorld)
	for k in HANGAR_COUNT:
		var key := "hangar" if k == 0 else "hangar_%d" % k
		var h := _put(load_model("hangar"), key, layout.to_scene(layout.hangar + Vector3(HANGAR_SHIFT, 0, -HANGAR_SPACING * k)), FACE_EAST)
		dress_hangar(h)
		if h != null:
			HangarDressing.dress(h, k, layout.airfield_index * 31 + k * 7 + 3, decor_only)   # M4.9b: Ausstattung je Halle
		if h == null or decor_only:
			continue
		GroundNav.register_model(h, 0.0, &"hall")      # M4.13: Fahrzeug-Wegsuche sieht die Wände (NavField)
		_hangar_collision(h)
	for i in layout.parking_count():
		var m := load_model("parking_mark")
		if m == null:
			break
		var xf := layout.parking_transform(i)
		add_child(m)
		m.name = "parking_mark_%d" % i
		m.global_transform = Transform3D(xf.basis, _ground(xf.origin) + Vector3(0, 0.03, 0))
		model_meshes["parking_mark"] = mesh_count(m)


## M3.15 (Tester-Feedback 16-09-16: Figur lief durch die Hallen): Kollision nach dem Modell
## hangar.glb (lokal: Breite x ±12, Tiefe z −9 … +9, Torwand vorn bei z = −9 mit 16 m breiter und
## 5,6 m hoher Öffnung x −8 … +8). Rück- und Seitenwände, Dach, Torpfeiler und Sturz; geschlossene
## Torflügel (door_leaf_* in der Öffnung) als eigene Boxen – der offene Teil des Tors bleibt
## Durchgang für Figur, Wagen und Flugzeug. Vorher fehlte die Torwand ganz, und die Seitenwände
## ragten 6 m über die Vorderkante hinaus (unsichtbare Wände auf dem Vorfeld).
## M4.9b (PO 25.12.: „Halle wirkt mit den Flugzeugen eng“): das Modell wird beim Aufstellen vergrößert (HANGAR_SCALE:
## Breite/Tiefe ×1,4, Höhe ×1,25) – 33,6 × 25,2 m, First 10,6 m, Tor 22,4 × 7,0 m. Die Halle rückt um HANGAR_SHIFT nach
## hinten (Westen), damit das Tor an derselben Stelle bleibt (Fahrspur, Abstellplätze unverändert).
const HANGAR_SCALE := Vector3(1.4, 1.25, 1.4)
const HANGAR_HALF_W := 12.0 * 1.4
const HANGAR_FRONT_Z := -9.0 * 1.4
const HANGAR_BACK_Z := 9.0 * 1.4
const HANGAR_H := 8.5 * 1.25
const HANGAR_DOOR_HALF_W := 8.0 * 1.4
const HANGAR_DOOR_H := 5.6 * 1.25
## Torflügel (Modell 4 m breit) nach dem Vergrößern.
const HANGAR_LEAF_HALF := 2.0 * 1.4
## Mitte der Halle gegenüber layout.hangar (Platz-lokal x, Westen negativ).
const HANGAR_SHIFT := -(9.0 * 1.4 - 9.0)


## Hallenmodell vergrößern (alle Kinder des Modells, Wurzel bleibt unskaliert – Anbau, Requisiten, Kollision liegen in
## Metern darunter). Einmal je Modell.
static func scale_hangar(h: Node3D) -> void:
	if h == null or h.has_meta("scaled"):
		return
	h.set_meta("scaled", true)
	for c in h.get_children():
		if c is Node3D:
			(c as Node3D).transform = Transform3D(Basis.from_scale(HANGAR_SCALE), Vector3.ZERO) * (c as Node3D).transform
## M4.11 (Prüfung 31.12. S1/S2, Tester „kann in Wand schauen“): Die Kollision folgt dem Bogen des Modells
## (HangarDressing.ARCH). Seiten und Dach sind eine Kette dünner Platten entlang der Dachhaut (Außenfläche = Bogen,
## ARCH_T nach innen), Rückwand, Torpfeiler und Sturz senkrechte Streifen bis zur Bogenhöhe. Vorher: Quader bis 10,6 m
## über die ganze Breite – außen unsichtbare Wände über dem flachen Bogenfuß, innen lag die Dachhaut nahe der Seiten
## unter dem Kollisionsdach, die Kamera trat hindurch. Geschlossene Torflügel tragen die Markierung „door_leaf“
## (open_doors entfernt nur diese; vorher wurden sie an der Breite erkannt – die Torpfeiler sind genauso breit).
const ARCH_T := 0.4
const WALL_T := 0.6
## Breite der senkrechten Streifen (Rückwand, Pfeiler, Sturz).
const WALL_SLICE := 1.4


## Höhe der Dach-Außenhaut über dem Hallenboden an Hallen-lokal x (0 außerhalb).
static func arch_outer(x: float) -> float:
	var ux := absf(x) / HANGAR_SCALE.x
	var arch: Array = HangarDressing.ARCH
	for i in arch.size() - 1:
		var a: Array = arch[i]
		var b: Array = arch[i + 1]
		if ux <= b[0]:
			return lerpf(a[1], b[1], (ux - a[0]) / (b[0] - a[0])) * HANGAR_SCALE.y
	return 0.0


func _hangar_collision(h: Node3D) -> void:
	build_hangar_collision(h)


static func build_hangar_collision(h: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "HangarCollision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	h.add_child(body)
	var depth := HANGAR_BACK_Z - HANGAR_FRONT_Z
	var mid_z := (HANGAR_BACK_Z + HANGAR_FRONT_Z) * 0.5
	# Seiten und Dach: Platten entlang des Bogens (beide Hälften)
	var arch: Array = HangarDressing.ARCH
	for side in [-1.0, 1.0]:
		for i in arch.size() - 1:
			var p0 := Vector2(float(arch[i][0]) * HANGAR_SCALE.x * side, float(arch[i][1]) * HANGAR_SCALE.y)
			var p1 := Vector2(float(arch[i + 1][0]) * HANGAR_SCALE.x * side, float(arch[i + 1][1]) * HANGAR_SCALE.y)
			var d := p1 - p0
			var n := Vector2(-d.y, d.x).normalized()
			if n.y < 0.0 or (absf(n.y) < 1e-3 and n.x * side < 0.0):
				n = -n                                   # nach außen
			var c := (p0 + p1) * 0.5 - n * ARCH_T * 0.5
			var cs := _shape(body, Vector3(d.length() + 0.12, ARCH_T, depth + WALL_T), Vector3(c.x, c.y, mid_z), "Bogen")
			cs.rotation.z = atan2(d.y, d.x)
	# Rückwand (Streifen bis zur Bogenhöhe)
	add_back_wall(body)
	# Torpfeiler und Sturz
	for x0 in _slices(-HANGAR_HALF_W, HANGAR_HALF_W, [-HANGAR_DOOR_HALF_W, HANGAR_DOOR_HALF_W]):
		var xa: float = x0[0]
		var xb: float = x0[1]
		var top := arch_outer((xa + xb) * 0.5)
		var lo := HANGAR_DOOR_H - 0.05 if absf((xa + xb) * 0.5) < HANGAR_DOOR_HALF_W else 0.0     # Sturz 5 cm in die Öffnung
		if top - lo < 0.05:
			continue
		var cs := _shape(body, Vector3(xb - xa + 0.02, top - lo, WALL_T), Vector3((xa + xb) * 0.5, (lo + top) * 0.5, HANGAR_FRONT_Z),
			"Sturz" if lo > 0.0 else "Torpfeiler")
		cs.set_meta("front", true)
	for leaf: Node3D in h.find_children("door_leaf_*", "Node3D", true, false):
		var c := h.to_local(leaf.global_position)
		if absf(c.x) + HANGAR_LEAF_HALF > HANGAR_DOOR_HALF_W + 0.5:
			continue        # aufgeschobener Flügel hinter dem Pfeiler
		var cs := _shape(body, Vector3(HANGAR_LEAF_HALF * 2.0, HANGAR_DOOR_H, 0.4), Vector3(c.x, HANGAR_DOOR_H * 0.5, c.z), "Torfluegel")
		cs.set_meta("door_leaf", true)
	return body


## Rückwand als Streifen bis zur Bogenhöhe; door_half > 0: Öffnung |x| < door_half bis door_h (Anbau-Tür).
static func add_back_wall(body: StaticBody3D, door_half := 0.0, door_h := 0.0) -> void:
	for cs in body.get_children():
		if cs.has_meta("back_wall"):
			body.remove_child(cs)
			cs.queue_free()
	var cuts := [-door_half, door_half] if door_half > 0.0 else []
	for s in _slices(-HANGAR_HALF_W, HANGAR_HALF_W, cuts):
		var xa: float = s[0]
		var xb: float = s[1]
		var mid := (xa + xb) * 0.5
		var top := arch_outer(mid)
		var lo := door_h if door_half > 0.0 and absf(mid) < door_half else 0.0
		if top - lo < 0.05:
			continue
		var cs := _shape(body, Vector3(xb - xa + 0.02, top - lo, WALL_T), Vector3(mid, (lo + top) * 0.5, HANGAR_BACK_Z), "Rueckwand")
		cs.set_meta("back_wall", true)


## Streifen [x0, x1] von a bis b (Breite ≤ WALL_SLICE), an den Schnittstellen cuts geteilt.
static func _slices(a: float, b: float, cuts: Array) -> Array:
	var edges := [a, b]
	for c in cuts:
		if c > a and c < b:
			edges.append(c)
	edges.sort()
	var out := []
	for i in edges.size() - 1:
		var e0: float = edges[i]
		var e1: float = edges[i + 1]
		var n := maxi(1, ceili((e1 - e0) / WALL_SLICE - 1e-3))
		for k in n:
			out.append([lerpf(e0, e1, float(k) / n), lerpf(e0, e1, float(k + 1) / n)])
	return out


static func _shape(body: StaticBody3D, size: Vector3, pos: Vector3, nm: String) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.name = "%s_%d" % [nm, body.get_child_count()]
	body.add_child(cs)
	return cs


## M3.13: Stirnwände und Torflügel der Halle mit weathered_brown_planks (senkrechte Bretter, triplanar)
## statt der gebackenen Holz-Textur; Dach, Bögen, Fundament bleiben. Nur mit Texturen (Stufe Mittel/Hoch).
static func dress_hangar(h: Node3D) -> void:
	if h == null:
		return
	var floor_mi := hangar_floor(h)
	hangar_ambient(h)
	# Grafik G9: Betonboden mit Fugen und Ölflecken, Dach aus Wellblech, Gerippe/Beschläge verwittert
	if WeatherMaterials.enabled():
		floor_mi.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.BODEN,
				Color(0.56, 0.52, 0.45), Color(0.65, 0.6, 0.52))
		for mi in h.find_children("roof*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = WeatherMaterials.surface(WeatherMaterials.Surface.WELLBLECH,
					Color(0.27, 0.31, 0.27), Color(0.36, 0.39, 0.35), 0.0, 0.25)
	if GroundTextures.effective_level() == GroundTextures.Level.NIEDRIG:
		WeatherMaterials.apply(h, "gebaeude")
		return
	var m := AirfieldDressing.wood_mat("bretter", Color(0.45, 0.40, 0.33), 0.0, true, 2.4)
	for mi in h.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("front_wall") or n.begins_with("back_wall") or n.begins_with("door_leaf"):
			(mi as MeshInstance3D).material_override = m
	WeatherMaterials.apply(h, "gebaeude")


## Grafik „Ambient Occlusion“: Sockelschatten rund um ein Platz-Gebäude (aus den Netzmaßen).
static func ground_shadow(m: Node3D, width := 0.9) -> void:
	if m == null or not ContactShadow.enabled():
		return
	var local: AABB = GroundNav.model_aabb(m)   # schon im Modellraum
	var st := ContactShadow.begin()
	ContactShadow.add_ring(st, Vector3(local.get_center().x, local.position.y + 0.03, local.get_center().z),
			Vector2(local.size.x, local.size.z) * 0.5 - Vector2(0.1, 0.1), width)
	ContactShadow.commit(m, st, 0.45)


## M4.9 (PO 25.12.: „Hallenboden im Schatten wirkt bläulich“): Im Schatten der Halle fiel nur Himmelslicht (blau) auf
## den Betonboden, dazu spiegelte er den Himmel. Eine ReflectionProbe „innen“ über die ganze Halle setzt warmes, gedämpftes
## Umgebungslicht (Staub, Holz) und dämpft die Himmelsspiegelung; Sonne durch das offene Tor bleibt unverändert.
static func hangar_ambient(h: Node3D) -> ReflectionProbe:
	var old := h.get_node_or_null("Hallenlicht") as ReflectionProbe
	if old != null:
		return old
	var rp := ReflectionProbe.new()
	rp.name = "Hallenlicht"
	rp.size = Vector3(HANGAR_HALF_W * 2.0 - 0.4, HANGAR_H, HANGAR_BACK_Z - HANGAR_FRONT_Z - 0.4)
	rp.position = Vector3(0, HANGAR_H * 0.5, (HANGAR_BACK_Z + HANGAR_FRONT_Z) * 0.5)
	rp.interior = true
	rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	rp.ambient_color = Color(0.40, 0.36, 0.30)
	rp.ambient_color_energy = 0.7
	rp.intensity = 0.3
	rp.max_distance = 40.0
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.box_projection = true
	h.add_child(rp)
	AoInterior.add(h, rp.position, rp.size)
	return rp


## M3.16 (Durchsicht S11/K8): Der Boden der Halle kommt aus dem Atlas des Meshes „frame“ und wirkt
## bläulich wie Wasser. Darüber eine graue Betonplatte (Rausch-Textur, alle Stufen), innen zwischen
## den Wänden, 2 cm über dem Modellboden.
const HANGAR_FLOOR_COLOR := [Color(0.34, 0.33, 0.31), Color(0.44, 0.43, 0.40)]


static func hangar_floor(h: Node3D) -> MeshInstance3D:
	if h.get_node_or_null("concrete_floor") != null:
		return h.get_node("concrete_floor")
	var fr: MeshInstance3D = null
	for mi in h.find_children("frame*", "MeshInstance3D", true, false):
		fr = mi
		break
	var bb: AABB = GroundNav.model_aabb(h)
	if fr != null and fr.mesh != null:
		bb = h.global_transform.affine_inverse() * fr.global_transform * fr.mesh.get_aabb()
	var nm := AirfieldDressing.noise_mat(HANGAR_FLOOR_COLOR[0], HANGAR_FLOOR_COLOR[1], 0.08, Vector3(6.0, 6.0, 1.0))
	nm.roughness = 0.9
	var mi := MeshInstance3D.new()
	mi.name = "concrete_floor"
	var pm := PlaneMesh.new()
	pm.size = Vector2(maxf(bb.size.x - 1.2, 1.0), maxf(bb.size.z - 1.2, 1.0))
	mi.mesh = pm
	mi.material_override = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(mi)
	mi.position = Vector3(bb.get_center().x, bb.position.y + 0.02, bb.get_center().z)
	return mi


## Kollisionsbox um das Modell (Tanklager, Bunker), etwas kleiner als die Umrisse.
func _solid(m: Node3D) -> void:
	var bb := GroundNav.model_aabb(m)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	m.add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(maxf(bb.size.x - 0.4, 0.5), bb.size.y, maxf(bb.size.z - 0.4, 0.5))
	cs.shape = bs
	cs.position = bb.get_center()
	body.add_child(cs)


func _vehicles(host: Node) -> void:
	var r := MatchRules.ground_realism
	var auth := r == MatchRules.GroundRealism.AUTHENTISCH
	truck = FuelTruck.create(0.0 if auth else FuelTruck.TANK_CAPACITY)
	truck.name = "FuelTruck%d" % layout.airfield_index
	truck.nation_id = layout.nation_id
	# Mengen-Erhalt: der Wagen-Inhalt kommt aus dem Lager.
	if not auth:
		depot.draw(FuelSystem.GRADE_AVIATION, FuelTruck.TANK_CAPACITY)
	truck.depot = depot
	host.add_child(truck)
	var tm := load_model("fuel_truck")
	model_meshes["fuel_truck"] = mesh_count(tm)
	if tm != null:
		truck.apply_model(tm)
	var vs := layout.vehicle_spawns
	var tp := layout.to_scene(vs[0]) if vs.size() > 0 else dispatch.depot_pos + Vector3(10, 0, 0)
	truck.place(_ground(tp), 0.0)
	cart = AmmoCart.new()
	cart.name = "AmmoCart%d" % layout.airfield_index
	cart.nation_id = layout.nation_id
	cart.realism = r
	# Mengen-Erhalt: die 6 Kisten auf dem Wagen kommen aus dem Bunker.
	var have := cart.store.available(AmmoBunker.AMMO_792)
	cart.store.request(AmmoBunker.AMMO_792, have)
	cart.store.give_back(AmmoBunker.AMMO_792, bunker.request(AmmoBunker.AMMO_792, have))
	host.add_child(cart)
	var cm := load_model("ammo_cart")
	model_meshes["ammo_cart"] = mesh_count(cm)
	if cm != null:
		cart.apply_model(cm)
	var cp := layout.to_scene(vs[1]) if vs.size() > 1 else tp + Vector3(0, 0, -12)
	cart.place(_ground(cp), 0.0)
	dispatch.fuel_truck = truck
	dispatch.ammo_cart = cart


func _crew(host: Node, k: int) -> void:
	var ch := CrewCharacter.new()
	ch.name = CREW_NAMES[k % CREW_NAMES.size()] if layout.nation_id == Nations.BLUE \
		else "Rot-Mechaniker %d" % (k + 1)
	ch.nation_id = layout.nation_id
	# KI-Personal ohne Wegsuche: nicht an Wagen/Flugzeugen hängen bleiben (Spielerfigur kollidiert).
	ch.collision_mask &= ~(Layers.GROUND_VEHICLE | Layers.AIRCRAFT)
	host.add_child(ch)
	if ResourceLoader.exists(CREW_MODEL):
		var m := (load(CREW_MODEL) as PackedScene).instantiate() as Node3D
		model_meshes["crew"] = ch.apply_model(m)
	var p := layout.to_scene(layout.crew_spawn) + Vector3(0, 0, k * 2.5)
	ch.global_position = _ground(p)
	var br := GroundCrewBrain.new()
	br.name = "Brain"
	br.dispatch = dispatch
	br.board = board
	br.sim_pos = ch.global_position
	# Die Figur schaltet sich im Fahrzeug ab (PROCESS_MODE_DISABLED); das Gehirn muss weiterlaufen.
	br.process_mode = Node.PROCESS_MODE_PAUSABLE
	ch.add_child(br)
	ch.crew_seat.possess(br)
	crews.append(ch)
	brains.append(br)
	dispatch.crews.append(br)


## Diagnosezeile (Log/Selbsttest).
func diagnostics() -> String:
	var anim := 0
	if not crews.is_empty() and crews[0].anim_tree != null:
		var ap := crews[0].anim_tree.get_node_or_null(crews[0].anim_tree.anim_player) as AnimationPlayer
		anim = ap.get_animation_list().size() if ap != null else 0
	return "Platz %d (%s): Layout %s, Abstellplätze %d, Lager %.0f l Flugbenzin/%.0f l Ersatz, Bunker %d Schuss, Tankwagen %.0f l, Munitionswagen %d Schuss, Personal %d, Animationen %d, Modelle %s" % [
		layout.airfield_index, Nations.NAMES[layout.nation_id] if Nations.is_valid(layout.nation_id) else "-",
		"Datei" if layout.resource_path != "" or layout.parking_in_nodes.size() > 0 else "Ersatz",
		layout.parking_count(), depot.available(FuelSystem.GRADE_AVIATION), depot.available(FuelSystem.GRADE_ERSATZ),
		bunker.available(AmmoBunker.AMMO_792), truck.tank.total(), cart.store.available(AmmoBunker.AMMO_792),
		crews.size(), anim, str(model_meshes)]


func animation_count() -> int:
	if crews.is_empty() or crews[0].anim_tree == null:
		return 0
	var ap := crews[0].anim_tree.get_node_or_null(crews[0].anim_tree.anim_player) as AnimationPlayer
	return ap.get_animation_list().size() if ap != null else 0
