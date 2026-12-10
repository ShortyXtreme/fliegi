class_name WeaponCatalog
extends RefCounted
## Schadensmodell P1 / PO-Antwort 2: Tier I startet mit dem Gewehrkaliber-MG; 12,7 mm und
## 20 mm (MG FF / MG FF/M) werden per Forschung/Upgrade freigeschaltet. Hier nur der Hook:
## Liste der Flügelwaffen, Freischaltung je Nation (research_key) und Umrüsten eines Flugzeugs
## (WeaponSystem.set_mount_weapon). Die Forschung (M4) ruft unlock(); Standard bleibt mg_t1.

const WING_GUNS := {
	&"mg_t1": "res://weapons/data/mg_t1.tres",
	&"hmg_127": "res://weapons/data/hmg_127.tres",
	&"mgff_20": "res://weapons/data/mgff_20.tres",
	&"mgff_m_20": "res://weapons/data/mgff_m_20.tres",
}
const DEFAULT := &"mg_t1"
## Schuss je Flügelwaffe nach dem Umrüsten (Trommel/Gurtkasten).
const AMMO_PER_GUN := {&"mg_t1": 500, &"hmg_127": 250, &"mgff_20": 60, &"mgff_m_20": 60}

## Nation -> {research_key: true}
static var _unlocked := {}


static func weapon(id: StringName) -> WeaponDef:
	var p: String = WING_GUNS.get(id, "")
	return load(p) as WeaponDef if p != "" else null


static func unlock(nation: int, research_key: StringName) -> void:
	if not _unlocked.has(nation):
		_unlocked[nation] = {}
	_unlocked[nation][research_key] = true


static func reset() -> void:
	_unlocked.clear()


static func is_available(nation: int, id: StringName) -> bool:
	var w := weapon(id)
	if w == null:
		return false
	return w.research_key == &"" or _unlocked.get(nation, {}).has(w.research_key)


## Verfügbare Flügelwaffen einer Nation (Reihenfolge wie WING_GUNS).
static func available(nation: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in WING_GUNS:
		if is_available(nation, id):
			out.append(id)
	return out


## Flügelwaffen (Gruppe primär) eines Flugzeugs umrüsten. Nur wenn freigeschaltet (force: Tests,
## Editor). Rückgabe: true bei Erfolg. Magazine sind danach leer bzw. mit ammo gefüllt.
static func equip(aircraft: Node, id: StringName, force := false, fill := true) -> bool:
	var ws = aircraft.get("weapons")
	var nat = aircraft.get("nation_id")
	if ws == null or (not force and not is_available(nat if nat is int else 0, id)):
		return false
	var w := weapon(id)
	if w == null:
		return false
	var n := 0
	for i in ws.mounts().size():
		if ws.mounts()[i].group == WeaponSystem.Group.PRIMARY:
			ws.set_mount_weapon(i, w, int(AMMO_PER_GUN.get(id, 100)), fill)
			n += 1
	return n > 0
