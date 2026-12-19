class_name Economy
extends Node
## M4 (Paket W1, docs/m4_vertrag.md §3.1): Wirtschaft aller Nationen. Genau eine Instanz unter
## Game (Economy.current), angelegt in der Integration (Paket I). setup() baut aus
## TerrainData.sites die Gebäude (Structure.create in Dateireihenfolge -> stabile Ids), legt ihre
## Lager/Puffer an, meldet sie im GroundTargetRegistry an und registriert je Nation tick() im
## SimClock (Phase PRODUCTION). Nur der Server ändert Zustand.
##
## Platz-Lager: fuel_store -> FuelDepot, ammo_bunker -> AmmoBunker, timber_yard -> TimberStore,
## sonst GoodsStore. Die Integration kann vorhandene M3-Lager eines Platzes mit bind_store()
## an das Gebäude hängen (gleiches Objekt für Bodenbetrieb und Wirtschaft).

const DEF_DIR := "res://economy/data/"

static var current: Economy = null

var nations: Array[NationEconomy] = []
var rules: EconomyRules = null
## Standorte (TerrainData.sites bzw. test_sites()) in Dateireihenfolge.
var sites: Array[Dictionary] = []
## Standort-Id -> Structure.id
var site_structure := {}


func _init() -> void:
	rules = EconomyRules.load_default()
	for n in Nations.COUNT:
		var ne := NationEconomy.new(n)
		ne.rules = rules
		nations.append(ne)
	var rs := []
	for ne in nations:
		rs.append(ne.research)
	for ne in nations:
		ne.research.set_peers(rs)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func nation(n: int) -> NationEconomy:
	return nations[n] if n >= 0 and n < nations.size() else null


## Gebäude über alle Nationen (Id -> Structure). Nur für Server-Systeme; Rollen/KI lesen
## fremde Gebäude ausschließlich über Intel (NationView).
func structure(id: int) -> Structure:
	for ne in nations:
		var s := ne.structure(id)
		if s != null:
			return s
	return null


## Lager eines Gebäudes (beliebige Nation) bzw. null.
func store_of(structure_id: int) -> Object:
	var s := structure(structure_id)
	return nation(s.nation_id).store(structure_id) if s != null else null


static func load_def(def_id: StringName) -> StructureDef:
	var p := DEF_DIR + String(def_id) + ".tres"
	return load(p) as StructureDef if ResourceLoader.exists(p) else null


## Gebäude anlegen und als Bodenziel anmelden (Rüstklasse aus def, Schaden -> take_damage).
## Legt zusätzlich Lager bzw. Werkspuffer nach der StructureDef an.
func add_structure(def: StructureDef, nation_id: int, site: StringName, pos: Vector3, yaw := 0.0) -> Structure:
	var s := Structure.create(def, nation_id, site, pos, yaw)
	var ne := nation(nation_id)
	_make_stores(s, ne)
	ne.add_structure(s)
	if site != &"":
		site_structure[site] = s.id
	s.state_changed.connect(_on_state.bind(s.id))
	var reg := GroundTargetRegistry.current
	if reg != null and def != null:
		reg.register_box(s.id, DamageEvent.TargetKind.BRIDGE if def.category == StructureDef.Category.BRIDGE
				else DamageEvent.TargetKind.STRUCTURE, nation_id, def.armor, pos, yaw,
				def.footprint * 0.5, s.take_damage, s)
		reg.get_target(s.id).visibility = def.visibility
	return s


## Vorhandenes Lagerobjekt (z. B. M3-FuelDepot des Platzes) an ein Gebäude hängen.
func bind_store(structure_id: int, store: Object) -> void:
	var s := structure(structure_id)
	if s == null or store == null:
		return
	s.output_store = store
	nation(s.nation_id).set_store(structure_id, store)


func _make_stores(s: Structure, ne: NationEconomy) -> void:
	var d := s.def
	if d == null:
		return
	if not d.store_caps.is_empty() and d.outputs.is_empty() and d.modes.is_empty():
		var st: Object
		match d.id:
			&"fuel_store":
				var fd := FuelDepot.new(d.store_start.duplicate(), d.store_caps.duplicate())
				fd.nation_id = s.nation_id
				fd.position = s.position
				fd.hp = d.hp
				fd.hp_max = d.hp
				fd.reserve_l = rules.airfield_avgas_reserve_l if rules != null else 0.0
				st = fd
			&"ammo_bunker":
				var start := {}
				for g in d.store_start:
					start[g] = int(d.store_start[g])
				var ab := AmmoBunker.new(start)
				for g in d.store_caps:
					ab.caps[g] = int(d.store_caps[g])
					if not ab.stock.has(g):
						ab.stock[g] = 0
				ab.nation_id = s.nation_id
				ab.position = s.position
				st = ab
			&"timber_yard":
				st = TimberStore.new(float(d.store_caps.get(Goods.TIMBER, 12.0)), float(d.store_start.get(Goods.TIMBER, 0.0)))
			_:
				var gs := GoodsStore.new(d.store_caps, d.store_start)
				gs.label = d.display_name
				st = gs
		if st is GoodsStore:
			(st as GoodsStore).structure_id = s.id
		s.output_store = st
		ne.set_store(s.id, st)
		return
	# Werk: Eingangs- und Ausgangspuffer.
	var in_caps := d.input_buffer.duplicate()
	if not in_caps.is_empty():
		var start := {}
		for g in d.store_start:
			if in_caps.has(g):
				start[g] = d.store_start[g]
		s.input_store = GoodsStore.new(in_caps, start)
		s.input_store.label = d.display_name + " Eingang"
		s.input_store.structure_id = s.id
	if not d.output_buffer.is_empty():
		var o := GoodsStore.new(d.output_buffer, {})
		o.label = d.display_name + " Ausgang"
		o.structure_id = s.id
		s.output_store = o


## Zustandswechsel: Folgeschaden (Brand), Brücke sperren/freigeben.
func _on_state(old_state: int, new_state: int, id: int) -> void:
	var s := structure(id)
	if s == null or not Authority.is_server():
		return
	if new_state == Structure.State.DESTROYED:
		nation(s.nation_id).burn_contents(s)
	if s.def != null and s.def.category == StructureDef.Category.BRIDGE:
		var was_open := old_state != Structure.State.DESTROYED
		var is_open := new_state != Structure.State.DESTROYED
		if was_open != is_open and ConvoyService.current != null:
			ConvoyService.current.on_bridge_state(s.site_id, is_open)


## Aus TerrainData.sites (Dateireihenfolge) und den StructureDef-Daten aufbauen. Ohne Standorte
## in den Kartendaten (Karte vor M4) dienen test_sites() als Ersatz.
func setup(terrain: TerrainData, clock: SimClock) -> void:
	sites.clear()
	var src: Array = terrain.sites if terrain != null and not terrain.sites.is_empty() else test_sites()
	for site in src:
		sites.append(site)
	for site in sites:
		var def := load_def(StringName(site.get("type", &"")))
		if def == null:
			continue
		add_structure(def, int(site.get("nation", Nations.NONE)), StringName(site.get("id", &"")),
			site.get("pos", Vector3.ZERO), float(site.get("yaw", 0.0)))
	for ne in nations:
		ne.aircraft.ready = rules.start_aircraft
		ne.research.load_nodes()
	if clock != null:
		register(clock)


## Je Nation tick() im SimClock anmelden (Phase PRODUCTION) und die Kriegskraft (Phase WAR_POWER).
func register(clock: SimClock) -> void:
	for ne in nations:
		clock.register(SimClock.Phase.PRODUCTION, ne.nation_id, 0, ne.tick)
		clock.register(SimClock.Phase.WAR_POWER, ne.nation_id, 0, _war_power_step.bind(ne.nation_id))


func _war_power_step(_step_index: int, n: int) -> void:
	WarPower.update(nation(n))


func site(site_id: StringName) -> Dictionary:
	for s in sites:
		if s.get("id", &"") == site_id:
			return s
	return {}


## Standorte einer Art (z. B. &"build_slot") einer Nation in Dateireihenfolge.
func sites_of(type: StringName, nation_id := Nations.NONE) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in sites:
		if s.get("type", &"") == type and (nation_id < 0 or int(s.get("nation", -1)) == nation_id):
			out.append(s)
	return out


## Gebäude an einem Standort (null = frei).
func structure_at(site_id: StringName) -> Structure:
	return structure(int(site_structure.get(site_id, 0))) if site_structure.has(site_id) else null


## Unterstände (plan_m4 §9): Splitterschutz-Faktor für ein Fahrzeug der Nation an pos. Steht es
## in einem intakten bzw. beschädigten Splitterschutzwall (`revetment`, Grundfläche + 2 m), gilt
## SHELTER_BLAST_MUL, sonst 1. Fahrzeuge (Strang A/I) setzen damit GroundTarget.blast_mul.
const SHELTER_BLAST_MUL := 0.2


func shelter_mul(nation_id: int, pos: Vector3) -> float:
	var ne := nation(nation_id)
	if ne == null:
		return 1.0
	for s in ne.structures_of(&"revetment"):
		if s.state == Structure.State.DESTROYED:
			continue
		var local := Basis(Vector3.UP, -s.yaw) * (pos - s.position)
		var h := s.def.footprint * 0.5 + Vector3(2, 0, 2)
		if absf(local.x) <= h.x and absf(local.z) <= h.z:
			return SHELTER_BLAST_MUL
	return 1.0


## Ein Schritt für alle Nationen (Tests ohne SimClock-Anmeldung).
func tick(step_index: int) -> void:
	if not Authority.is_server():
		return
	for ne in nations:
		ne.step_raw(step_index)
	for ne in nations:
		WarPower.update_raw(ne)


# --- Rollenbefehle (Nachschub) -------------------------------------------------------------------

## Handler der W1-Befehle bei RoleService anmelden.
func register_handlers(rs: RoleService) -> void:
	if rs == null:
		return
	rs.register_handler(RoleCommand.EXTRA_SHIFT, _cmd_extra_shift)
	rs.register_handler(RoleCommand.SET_FACTORY_MODE, _cmd_factory_mode)
	rs.register_handler(RoleCommand.SET_MIN_STOCK, _cmd_min_stock)
	rs.register_handler(RoleCommand.SET_STORE_PRIORITY, _cmd_store_priority)
	rs.register_handler(RoleCommand.CHOOSE_RESEARCH, _cmd_research)


func _cmd_research(nation_id: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var ne := nation(nation_id)
	return ne != null and ne.research.choose(StringName(cmd.get("node_id", &"")))


func _own(nation_id: int, structure_id: int) -> bool:
	var ne := nation(nation_id)
	return ne != null and ne.structure(structure_id) != null


func _cmd_extra_shift(nation_id: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var id := int(cmd.get("structure_id", 0))
	return _own(nation_id, id) and nation(nation_id).start_shift(id)


func _cmd_factory_mode(nation_id: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var id := int(cmd.get("structure_id", 0))
	return _own(nation_id, id) and nation(nation_id).set_mode(id, StringName(cmd.get("mode", &"")))


func _cmd_min_stock(nation_id: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var ne := nation(nation_id)
	return ne != null and ne.set_min_stock(int(cmd.get("store_id", 0)), StringName(cmd.get("good", &"")),
		float(cmd.get("amount", -1.0)))


func _cmd_store_priority(nation_id: int, _role: int, _peer: int, cmd: Dictionary) -> bool:
	var ne := nation(nation_id)
	return ne != null and ne.set_store_priority(cmd.get("store_ids", []))


# --- Ersatz-Standorte (Karte ohne M4-Daten, Tests) -----------------------------------------------

## 8 Gebäude + Platz-Lager je Nation an den M3-Zielflächen (Rot punktgespiegelt), keine Straßen.
static func test_sites() -> Array[Dictionary]:
	var blue := [
		[&"lumber_camp", Vector2(-12600, -1800), &"forest"], [&"sawmill", Vector2(-12150, -1500), &"forest"],
		[&"oil_field", Vector2(-5900, 2300), &"industry"], [&"refinery", Vector2(-5200, 2600), &"industry"],
		[&"depot", Vector2(-4800, 3000), &"industry"], [&"ammo_factory", Vector2(-5500, 3200), &"industry"],
		[&"aircraft_factory", Vector2(-14500, 13500), &"factory"], [&"institute", Vector2(-8000, 9600), &"airfield"],
		[&"fuel_store", Vector2(-8650, 8100), &"airfield"], [&"ammo_bunker", Vector2(-8650, 8350), &"airfield"],
		[&"flak_store", Vector2(-8650, 8600), &"airfield"], [&"timber_yard", Vector2(-8650, 8850), &"airfield"],
		[&"hangar", Vector2(-9350, 8500), &"airfield"],
	]
	var out: Array[Dictionary] = []
	for n in [Nations.BLUE, Nations.RED]:
		var pre := "blue_" if n == Nations.BLUE else "red_"
		for b in blue:
			var p: Vector2 = b[1] if n == Nations.BLUE else -(b[1] as Vector2)
			out.append({id = StringName(pre + String(b[0])), type = b[0], nation = n, pos = Vector3(p.x, 0.0, p.y),
				yaw = 0.0, radius = 60.0, road_node = -1, group = b[2], known_at_start = []})
	return out


func to_array() -> Array:
	return nations.map(func(ne: NationEconomy) -> Array: return ne.to_array())
