class_name BuildOrder
extends RefCounted
## M4 (Paket 0b, docs/m4_vertrag.md §3.2; gehört Strang W, Paket 3): Auftrag in der
## Bau-Warteschlange einer Nation (Platzleitung bzw. FieldBrain über RoleService).

enum Kind { REPAIR, REBUILD, MAKESHIFT, NEW_BUILD, MAKESHIFT_BRIDGE }
enum State { QUEUED, DRIVING, WORKING, DONE, BLOCKED, CANCELLED }

var id := 0
var kind: int = Kind.REPAIR
var nation_id: int = Nations.NONE
## Ziel-Gebäude (REPAIR/REBUILD/MAKESHIFT) bzw. 0.
var target_id := 0
## Bauplatz (NEW_BUILD, MAKESHIFT_BRIDGE: TerrainData.sites[].id) und Gebäudetyp.
var site_id: StringName = &""
var def_id: StringName = &""
var state: int = State.QUEUED
## Arbeitsfortschritt in Partie-s (Tempo und Forschung „Schnellbau“ rechnet BuildService).
var work_done_s := 0.0
var blocked_reason: StringName = &""   ## &"no_timber", &"no_crew", &"site_busy", &"route"
var ordered_by_peer := 0


static func make(p_kind: int, p_nation: int, p_target := 0, p_site: StringName = &"",
		p_def: StringName = &"") -> BuildOrder:
	var o := BuildOrder.new()
	o.id = EntityIds.next()
	o.kind = p_kind
	o.nation_id = p_nation
	o.target_id = p_target
	o.site_id = p_site
	o.def_id = p_def
	return o


func to_array() -> Array:
	return [id, kind, nation_id, target_id, String(site_id), String(def_id), state, work_done_s,
		String(blocked_reason)]
