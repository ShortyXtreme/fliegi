class_name FlakBatteries
extends Node3D
## M4 Paket A6: ein FlakGun je Flak-Stellung (StructureDef flak_position) aller Nationen; neue
## Stellungen (Neubau am Bauplatz) kommen beim nächsten Abgleich dazu. Hook für I: unter der Welt
## anlegen, setup(economy).

const SCAN_S := 2.0

var economy: Economy = null
## Structure-Id -> FlakGun
var guns := {}
var _scan := 0.0


func setup(eco: Economy) -> void:
	economy = eco
	sync()


func sync() -> void:
	var eco := economy if economy != null else Economy.current
	if eco == null:
		return
	for ne in eco.nations:
		if ne == null:
			continue
		for s in ne.structures_of(&"flak_position"):
			if not guns.has(s.id):
				var g := FlakGun.create(s)
				add_child(g)
				guns[s.id] = g


func _physics_process(dt: float) -> void:
	_scan -= dt
	if _scan <= 0.0:
		_scan = SCAN_S
		sync()
