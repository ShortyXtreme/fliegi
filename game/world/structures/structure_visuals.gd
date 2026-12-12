class_name StructureVisuals
extends Node3D
## M4 Paket A6: legt für jedes Gebäude der Wirtschaft (alle Nationen) einen StructureVisual an und
## hält die Liste aktuell (Neubau an Bauplätzen, Behelfsbrücke). Ein structure_state-Ereignis
## schaltet die Darstellung im selben Tick um (Abnahme 4: Rauch ≤ 3 s nach dem Treffer).
## Hook für die Integration: unter der Welt anlegen und setup(economy) aufrufen.

const SCAN_S := 2.0

static var current: StructureVisuals = null

var economy: Economy = null
## Structure-Id -> StructureVisual
var visuals := {}
var _bus: EconomyEvents = null
var _scan := 0.0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(eco: Economy) -> void:
	economy = eco
	sync()


func _connect() -> void:
	var b := EconomyEvents.bus()
	if b != _bus:
		_bus = b
		b.structure_state.connect(_on_state)


## Neue Gebäude anlegen, entfernte abbauen.
func sync() -> void:
	_connect()
	var eco := economy if economy != null else Economy.current
	if eco == null:
		return
	var seen := {}
	for ne in eco.nations:
		if ne == null:
			continue
		for s in ne.structures:
			seen[s.id] = true
			if not visuals.has(s.id):
				var v := StructureVisual.create(s)
				add_child(v)
				visuals[s.id] = v
	for id in visuals.keys():
		if not seen.has(id):
			(visuals[id] as Node).queue_free()
			visuals.erase(id)


func visual_of(id: int) -> StructureVisual:
	return visuals.get(id)


func _on_state(id: int, _old: int, _new: int) -> void:
	var v: StructureVisual = visuals.get(id)
	if v != null and is_instance_valid(v):
		v.refresh()


func _process(dt: float) -> void:
	_scan -= dt
	if _scan <= 0.0:
		_scan = SCAN_S
		sync()
