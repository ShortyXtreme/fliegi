class_name StructureVisual
extends Node3D
## M4 Paket A6 (docs/m4_vertrag.md §3.1/§6 A6): Darstellung eines Gebäudes der Wirtschaft.
## Liest nur den Sim-Zustand (Structure, GroundFires, BuildService); Treffer hängen nie hieran.
## - Modell: def.model_path (Grafik-Agent) oder Platzhalter aus der Grundfläche (Farbe je Art);
##   Bachbrücke als Holzjochbrücke mit Rampen (RoadBridge), Flussbrücke steht im Gelände (Bridges).
## - Zustand INTACT: sauber. DAMAGED: grauer Rauch, Brand 60 s, dunkle Flecken. DESTROYED:
##   eingestürzt (Rumpf flach, Trümmer), schwarzer Rauch, Brand 120 s; Brücke mit Lücke im Deck.
## - Brand zusätzlich, solange GroundFires das Gebäude brennen lässt (Fässer).
## - Gerüst, solange ein Bautrupp daran arbeitet (BuildService, Auftrag WORKING).
## M4.1 (Feedback M4.0 H1/H2): Am Flugplatz keine Platzhalter-Quader ohne Kollision mehr:
## - Tanklager, Munitionsbunker und Halle haben schon ihr M3-Modell mit Kollision (AirfieldOps) –
##   kein zweiter Quader darüber (vorher stand ein 12 m hoher Kasten vor der Halle), nur Rauch/Brand.
## - Splitterschutzwall und Flak-Stellung als Erdwall (EarthBerm), Lager/Institut/Attrappe als
##   Bretterschuppen (Holz-Textur wie die Platz-Gebäude).
## - Alles am Platz (Standort-Gruppe „airfield“) mit Kollision (WORLD, solid_obstacle) und als
##   Hindernis der Wegsuche (GroundNav) – auch headless (Server, Tests); zerstört abgesackt.
## Rechnet die Zustände auch headless (Tests: visual_state, smoke, fire, scaffold); Partikel und
## Meshes nur mit Bildschirm.

const BuildingMesh := preload("res://world/structures/building_mesh.gd")
const FIRE_DAMAGED_S := 60.0
## Wirtschaftsgebäude, die am Platz schon als M3-Modell stehen (AirfieldOps._buildings).
const HOSTED_BY_AIRFIELD := [&"fuel_store", &"ammo_bunker", &"hangar"]
const DESTROYED_H := 0.3
const FIRE_DESTROYED_S := 120.0
const CATEGORY_COLORS := [Color(0.55, 0.5, 0.44), Color(0.45, 0.47, 0.4), Color(0.42, 0.33, 0.24),
	Color(0.4, 0.43, 0.36), Color(0.5, 0.46, 0.36), Color(0.5, 0.48, 0.42)]

var structure: Structure
var visual_state := -1
var smoke := false
var smoke_black := false
var fire := false
var scaffold := false
var fire_left := 0.0
## Zeitpunkt des letzten Zustandswechsels (Sekunden seit Erzeugung) – Abnahme „≤ 3 s“.
var changed_at := -1.0
var age := 0.0

var _model: Node3D
var _rubble: Node3D
var _scorch: MeshInstance3D
var _smoke_p: GPUParticles3D
var _fire_p: GPUParticles3D
var _scaffold: Node3D
var _gap: Node3D
var _road_bridge: RoadBridge
var _headless := true
## Kollision/Wegsuche (nur am Platz), Höhenfaktor des aktuellen Körpers.
var solid: StaticBody3D = null
var _solid_h := -1.0


static func create(s: Structure) -> StructureVisual:
	var v := StructureVisual.new()
	v.structure = s
	v.name = "Structure_%d" % s.id
	return v


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	if structure == null:
		return
	position = Vector3(structure.position.x, WorldGround.height_at(structure.position.x, structure.position.z),
		structure.position.z)
	rotation.y = structure.yaw
	if structure.def != null and structure.def.category == StructureDef.Category.BRIDGE \
			and structure.def.id != &"river_bridge":
		# M4.7: auch headless (Fahrbahnhöhe für die Kolonnen)
		_road_bridge = RoadBridge.new()
		add_child(_road_bridge)
		_road_bridge.build(structure.site_id, structure.def.footprint.z, not _headless)
	if not _headless:
		_build_model()
	refresh()


## Art der Darstellung: &"bridge", &"hosted" (M3-Modell am Platz), &"revetment", &"flak", &"building".
func kind() -> StringName:
	var d := structure.def if structure != null else null
	if d == null:
		return &"building"
	if d.category == StructureDef.Category.BRIDGE:
		return &"bridge"
	if d.id in HOSTED_BY_AIRFIELD and at_airfield():
		return &"hosted"
	if d.id == &"revetment":
		return &"revetment"
	if d.id == &"flak_position":
		return &"flak"
	return &"building"


## Steht das Gebäude am Flugplatz (Standort-Gruppe „airfield“)? Ohne Wirtschaft/Standort: nein.
func at_airfield() -> bool:
	var eco := Economy.current
	if eco == null or structure == null or structure.site_id == &"":
		return false
	return StringName(eco.site(structure.site_id).get("group", &"")) == &"airfield"


## Abschnitte des Erdwalls (leer, wenn kein Erdwall).
func berm_segments() -> Array:
	match kind():
		&"revetment":
			return EarthBerm.revetment_segments(EarthBerm.inner_hl_for(structure.site_id))
		&"flak":
			return EarthBerm.flak_segments()
	return []


## Kollision und Wegsuche am Platz anlegen bzw. an den Zustand anpassen (zerstört: abgesackt).
func _update_solid() -> void:
	var k := kind()
	if k == &"bridge" or k == &"hosted" or not at_airfield():
		return
	var hm := DESTROYED_H if visual_state == Structure.State.DESTROYED else 1.0
	if solid != null and is_equal_approx(hm, _solid_h):
		return
	if solid != null:
		remove_child(solid)
		solid.queue_free()
		solid = null
	_solid_h = hm
	var segs := berm_segments()
	if not segs.is_empty():
		solid = EarthBerm.build_solid(self, segs, maxf(hm, 0.5))
		return
	var fp: Vector3 = structure.def.footprint
	solid = StaticBody3D.new()
	solid.name = "Solid"
	solid.collision_layer = Layers.WORLD
	solid.collision_mask = 0
	solid.add_to_group(&"solid_obstacle")
	add_child(solid)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(fp.x, fp.y * hm, fp.z)
	cs.shape = bs
	cs.position = Vector3(0, fp.y * hm * 0.5, 0)
	solid.add_child(cs)
	GroundNav.register_static(solid, Vector3.ZERO, Vector2(fp.x, fp.z) * 0.5)


func is_bridge() -> bool:
	return structure != null and structure.def != null and structure.def.category == StructureDef.Category.BRIDGE


func _process(dt: float) -> void:
	age += dt
	if fire_left > 0.0:
		fire_left = maxf(fire_left - dt, 0.0)
	refresh()


## Zustand aus der Sim übernehmen (auch direkt aus StructureVisuals beim Ereignis).
func refresh() -> void:
	if structure == null:
		return
	var st := structure.state
	if st != visual_state:
		var old := visual_state
		visual_state = st
		changed_at = age
		_update_solid()
		if st == Structure.State.DAMAGED and old != Structure.State.DESTROYED:
			fire_left = FIRE_DAMAGED_S
		elif st == Structure.State.DESTROYED:
			fire_left = FIRE_DESTROYED_S
		else:
			fire_left = 0.0
		_apply_model()
	var gf := GroundFires.current
	fire = fire_left > 0.0 or (gf != null and gf.is_burning(structure.id))
	smoke = visual_state != Structure.State.INTACT or fire
	smoke_black = visual_state == Structure.State.DESTROYED or (gf != null and gf.is_burning(structure.id))
	scaffold = _under_repair()
	if not _headless:
		_update_fx()


func _under_repair() -> bool:
	var bs := BuildService.current
	if bs == null:
		return false
	for o in bs.queue_of(structure.nation_id):
		if o.target_id == structure.id and o.state == BuildOrder.State.WORKING:
			return true
	return false


# --- Darstellung (nur mit Bildschirm) ---------------------------------------------------------

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _box(size: Vector3, pos: Vector3, c: Color, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(c)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	var d := structure.def
	var fp: Vector3 = d.footprint if d != null else Vector3(10, 5, 10)
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	if d != null and d.model_path != "" and ResourceLoader.exists(d.model_path):
		var ps := load(d.model_path) as PackedScene
		if ps != null:
			_model.add_child(ps.instantiate())
			return
	var col: Color = CATEGORY_COLORS[clampi(int(d.category) if d != null else 0, 0, CATEGORY_COLORS.size() - 1)]
	match kind():
		&"hosted":
			return             # M3-Modell steht schon (AirfieldOps), hier nur Rauch/Brand
		&"revetment", &"flak":
			var mi := MeshInstance3D.new()
			mi.name = "Berm"
			mi.mesh = EarthBerm.build_mesh(berm_segments(), structure.id)
			mi.material_override = EarthBerm.material()
			_model.add_child(mi)
			return
	if is_bridge():
		if d.id == &"river_bridge":
			# Die Flussbrücke steht als Bauwerk im Gelände (Bridges); hier nur die Lücke bei Zerstörung.
			# (M4.7: der frühere Platzhalter – Platte 12 × 120 m – steckte sichtbar in der Brücke.)
			_gap = _box(Vector3(7.6, 0.8, fp.z * 0.2), Vector3(0, _river_deck_y(), 0), Color(0.1, 0.09, 0.08), _model)
			_gap.visible = false
		return
	# Grafik-Reste: Gebäude mit Satteldach, Fenstern und Toren (BuildingMesh), bei Produktion ein Schornstein
	var meshes: Dictionary = BuildingMesh.build(d.id if d != null else &"", fp, structure.id)
	var hall := _mesh(meshes.walls, "Walls", col, _model)
	var roof := _mesh(meshes.roof, "Roof", col.darkened(0.35), _model)
	var trim := _mesh(meshes.trim, "Trim", Color.BLACK, _model)
	trim.material_override = null      # Flächen-Materialien (Glas, Holz) aus dem Netz
	trim.visibility_range_end = BuildingMesh.TRIM_RANGE
	if ContactShadow.enabled():
		var st := ContactShadow.begin()   # Grafik „Ambient Occlusion“: Sockel
		for b in (meshes.walls as Mesh).get_meta("bases", []) if meshes.walls != null else []:
			ContactShadow.add_ring(st, (b[0] as Vector3) + Vector3(0, 0.04, 0), b[1], 1.1)
		ContactShadow.commit(_model, st, 0.4)
	var production := d != null and d.category == StructureDef.Category.PRODUCTION
	if at_airfield() and GroundTextures.effective_level() != GroundTextures.Level.NIEDRIG:
		# M4.1: am Platz Bretterschuppen wie Flugleitung/Schuppen (AirfieldDressing) statt Farbquader
		hall.material_override = AirfieldDressing.wood_mat("bretter", col, 0.0, true, 2.4)
	elif WeatherMaterials.enabled():
		# Grafik G9: Werke aus Ziegeln, Lager und Übriges aus Beton bzw. Brettern
		# Grafik „Normal Mapping“: Institut und jedes vierte Werk sind verputzt (sonst gäbe es keinen Putz)
		if d != null and (d.id == &"institute" or (production and structure.id % 4 == 1)):
			hall.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.PUTZ,
					Color(0.5, 0.45, 0.34), Color(0.6, 0.55, 0.43), 0.0)
		elif production:
			hall.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.ZIEGEL,
					Color(0.36, 0.17, 0.11), Color(0.5, 0.47, 0.42), 0.0)
		elif GroundTextures.effective_level() != GroundTextures.Level.NIEDRIG and d != null \
				and d.category == StructureDef.Category.STORAGE:
			hall.material_override = AirfieldDressing.wood_mat("bretter", col, 0.0, true, 2.4)
		else:
			hall.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.BETON,
					col.darkened(0.15), col.lightened(0.1), 0.0)
	if WeatherMaterials.enabled():
		var tin := Color(0.24, 0.27, 0.26).lerp(col, 0.25)
		# Dächer abwechselnd Wellblech und rotbraun (Ziegel-/Teerton) – Dörfer und Werke nicht einfarbig
		if structure.id % 3 == 0:
			roof.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.DACHZIEGEL,
					Color(0.36, 0.14, 0.08), Color(0.36, 0.14, 0.08), fp.y * 0.6, 0.0)
		else:
			roof.material_override = WeatherMaterials.surface(WeatherMaterials.Surface.WELLBLECH,
					tin.darkened(0.2), tin, fp.y * 0.6, 0.55, Vector3(1, 0, 0))
	if production and d.id != &"oil_field":
		var at := Vector3(fp.x * 0.3, fp.y * 0.8, fp.z * 0.25)
		var chimney := _box(Vector3(1.6, fp.y * 1.6, 1.6), at, col.darkened(0.2), _model)
		var cap := _box(Vector3(2.0, 0.35, 2.0), at + Vector3(0, fp.y * 0.8, 0), col.darkened(0.4), _model)
		if WeatherMaterials.enabled():
			var brick := WeatherMaterials.surface(WeatherMaterials.Surface.ZIEGEL,
					Color(0.3, 0.13, 0.09), Color(0.36, 0.33, 0.3), -fp.y * 0.8)
			chimney.material_override = brick
			cap.material_override = brick


func _mesh(mesh: Mesh, nm: String, c: Color, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = _mat(c)
	parent.add_child(mi)
	return mi


## Höhe der Fahrbahn der Flussbrücke über dem Gebäude-Ursprung (Bauwerk aus Bridges).
func _river_deck_y() -> float:
	var tw := WorldGround.provider as TerrainWorld
	if tw != null:
		for b in tw.bridges:
			if Vector2(b.global_position.x - position.x, b.global_position.z - position.z).length() < 30.0:
				return b.global_position.y + Bridges.DECK_CLEAR - position.y
	return structure.def.footprint.y


func _apply_model() -> void:
	if _headless or _model == null:
		return
	var destroyed := visual_state == Structure.State.DESTROYED
	if is_bridge():
		if _gap != null:
			_gap.visible = destroyed
		if _road_bridge != null and _road_bridge.mid != null:
			_road_bridge.mid.visible = not destroyed
			_road_bridge.wreck.visible = destroyed
		return
	_model.scale = Vector3(1.0, 0.3 if destroyed else 1.0, 1.0)
	# Grafik G9: Ruß auf den Shader-Flächen, Brandfleck unter der Ruine
	var scorch := 0.7 if destroyed else (0.25 if visual_state == Structure.State.DAMAGED else 0.0)
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).set_instance_shader_parameter(&"scorch", scorch)
	if destroyed and _scorch == null and structure.def != null:
		var size := maxf(structure.def.footprint.x, structure.def.footprint.z) * 1.7
		_scorch = ScorchMark.build(global_position, size, float(structure.id))
		_scorch.rotation.y = -rotation.y   # Netz liegt in Weltrichtungen
		add_child(_scorch)
	elif not destroyed and _scorch != null:
		_scorch.queue_free()
		_scorch = null
	for c in _model.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh:
			var m := ((c as MeshInstance3D).mesh as BoxMesh).material as StandardMaterial3D
			if m != null:
				var base: Color = m.get_meta(&"base", m.albedo_color)
				m.set_meta(&"base", base)
				m.albedo_color = base.darkened(0.55 if destroyed else (0.2 if visual_state == Structure.State.DAMAGED else 0.0))
	if destroyed and _rubble == null:
		_rubble = Node3D.new()
		_rubble.name = "Rubble"
		add_child(_rubble)
		var fp: Vector3 = structure.def.footprint
		var rng := RandomNumberGenerator.new()
		rng.seed = structure.id
		for i in 10:
			var s := Vector3(rng.randf_range(1.0, 3.5), rng.randf_range(0.4, 1.6), rng.randf_range(1.0, 3.5))
			var b := _box(s, Vector3(rng.randf_range(-0.6, 0.6) * fp.x, s.y * 0.4, rng.randf_range(-0.6, 0.6) * fp.z),
				Color(0.2, 0.18, 0.16), _rubble)
			if WeatherMaterials.enabled():
				b.material_override = WeatherMaterials.surface(
						WeatherMaterials.Surface.ZIEGEL if i % 2 == 0 else WeatherMaterials.Surface.BETON,
						Color(0.2, 0.11, 0.08) if i % 2 == 0 else Color(0.2, 0.19, 0.17), Color(0.27, 0.25, 0.22))
				b.set_instance_shader_parameter(&"scorch", 0.3)
			b.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0, TAU), rng.randf_range(-0.4, 0.4))
	elif not destroyed and _rubble != null:
		_rubble.queue_free()
		_rubble = null


func _update_fx() -> void:
	var fp: Vector3 = structure.def.footprint if structure.def != null else Vector3(10, 5, 10)
	if smoke and _smoke_p == null:
		var col := Color(0.05, 0.05, 0.05, 0.75) if smoke_black else Color(0.35, 0.34, 0.32, 0.55)
		# Grafik G9: wachsende Ballen mit Turbulenz und Wind-Drift
		_smoke_p = SmokeFx.column(col, 80, 13.0, clampf(fp.x * 0.45, 5.0, 14.0), 3.0, 0.11,
				Vector3(0.12, 0.0, 0.0))
		_smoke_p.position = Vector3(0, fp.y, 0)
		add_child(_smoke_p)
	if _smoke_p != null:
		_smoke_p.emitting = smoke
	if fire and _fire_p == null:
		_fire_p = DamageFx.make_flame()
		_fire_p.amount = 64
		_fire_p.scale = Vector3.ONE * clampf(fp.x * 0.15, 1.5, 5.0)
		_fire_p.position = Vector3(0, fp.y * 0.4, 0)
		add_child(_fire_p)
	if _fire_p != null:
		_fire_p.emitting = fire
	if scaffold and _scaffold == null:
		_scaffold = Node3D.new()
		add_child(_scaffold)
		for sx in [-0.5, 0.5]:
			for sz in [-0.5, 0.5]:
				_box(Vector3(0.15, fp.y * 1.1, 0.15), Vector3(sx * fp.x * 1.05, fp.y * 0.55, sz * fp.z * 1.05),
					Color(0.6, 0.5, 0.33), _scaffold)
		_box(Vector3(fp.x * 1.1, 0.12, 0.8), Vector3(0, fp.y * 0.6, fp.z * 0.55), Color(0.6, 0.5, 0.33), _scaffold)
	if _scaffold != null:
		_scaffold.visible = scaffold
