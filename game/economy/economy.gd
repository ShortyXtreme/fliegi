class_name Economy
extends Node
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.1; gehört Strang W, Paket 1): Wirtschaft aller
## Nationen. Genau eine Instanz unter Game (Economy.current), angelegt in der Integration
## (Paket 20). setup() baut aus TerrainData.sites die Gebäude (Structure.create in
## Dateireihenfolge -> stabile Ids), meldet sie im GroundTargetRegistry an und registriert
## je Nation tick() im SimClock (Phase PRODUCTION). Nur der Server ändert Zustand.

const DEF_DIR := "res://economy/data/"

static var current: Economy = null

var nations: Array[NationEconomy] = []


func _init() -> void:
	for n in Nations.COUNT:
		nations.append(NationEconomy.new(n))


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


static func load_def(def_id: StringName) -> StructureDef:
	var p := DEF_DIR + String(def_id) + ".tres"
	return load(p) as StructureDef if ResourceLoader.exists(p) else null


## Gebäude anlegen und als Bodenziel anmelden (Rüstklasse aus def, Schaden -> take_damage).
func add_structure(def: StructureDef, nation_id: int, site: StringName, pos: Vector3, yaw := 0.0) -> Structure:
	var s := Structure.create(def, nation_id, site, pos, yaw)
	nation(nation_id).add_structure(s)
	var reg := GroundTargetRegistry.current
	if reg != null and def != null:
		reg.register_box(s.id, DamageEvent.TargetKind.STRUCTURE, nation_id, def.armor, pos, yaw,
				def.footprint * 0.5, s.take_damage, s)
		reg.get_target(s.id).visibility = def.visibility
	return s


## Aus TerrainData.sites und den StructureDef-Daten aufbauen. TODO Paket 1/7.
func setup(_terrain: TerrainData, _clock: SimClock) -> void:
	push_error("Economy.setup: TODO M4 Paket 1")


## Ein Schritt für alle Nationen (Tests ohne SimClock-Anmeldung).
func tick(step_index: int) -> void:
	for ne in nations:
		ne.tick(step_index)


func to_array() -> Array:
	return nations.map(func(ne: NationEconomy) -> Array: return ne.to_array())
