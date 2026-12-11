class_name WeaponUpgrades
extends RefCounted
## M4 (Strang A, Anschluss W4 ↔ Schadensmodell): Forschung schaltet Flügelwaffen frei.
## Research.unlocked_weapons() liefert die Wirkungen der Forschungsknoten (&"12.7mm", &"20mm"),
## WeaponCatalog kennt die Waffen mit ihrem research_key (&"waffe_127", &"waffe_20", …).
## sync() überträgt die Freischaltungen je Nation, best_wing_gun() wählt die stärkste freie Waffe,
## equip_best() rüstet ein Flugzeug um (nur Server, nur wenn sich die Waffe ändert – sonst würde
## das Umrüsten die Munition auffüllen). Hooks für die Integration: SpawnManager beim (Neu-)Start
## bzw. Werkstatt (OrdnancePlanner, SET_LOADOUT mit gun) rufen equip_best()/WeaponCatalog.equip.

## Forschungswirkung -> research_keys der Waffen. 2 cm Minengeschoss (MG FF/M) braucht einen
## eigenen Knoten (noch nicht in W4) und bleibt deshalb gesperrt.
const RESEARCH_KEYS := {&"12.7mm": [&"waffe_127"], &"20mm": [&"waffe_20"]}
## Vorrang (stärkste zuerst).
const PREFERENCE: Array[StringName] = [&"mgff_m_20", &"mgff_20", &"hmg_127", &"mg_t1"]


## Freischaltungen aller Nationen aus der Forschung übernehmen.
static func sync(eco: Economy) -> void:
	if eco == null:
		return
	for ne in eco.nations:
		if ne == null or ne.research == null:
			continue
		for w in ne.research.unlocked_weapons():
			for key in RESEARCH_KEYS.get(w, []):
				WeaponCatalog.unlock(ne.nation_id, key)


static func best_wing_gun(nation: int) -> StringName:
	var av := WeaponCatalog.available(nation)
	for id in PREFERENCE:
		if av.has(id):
			return id
	return WeaponCatalog.DEFAULT


## Flugzeug auf die beste erforschte Flügelwaffe umrüsten. Rückgabe: Waffen-Id.
static func equip_best(a: Node, eco: Economy = null) -> StringName:
	sync(eco if eco != null else Economy.current)
	var nat = a.get("nation_id")
	var id := best_wing_gun(nat if nat is int else Nations.NONE)
	var ws = a.get("weapons")
	if ws != null and Authority.is_server() and ws.weapon_of_group() != WeaponCatalog.weapon(id):
		WeaponCatalog.equip(a, id)
	return id
