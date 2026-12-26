class_name CommandBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): Einsatzleiter-KI. Persönlichkeit „Industrieller“: Ziel-Graph mit Prioritäten nach Kriegskraft-Gewicht ÷ Abwehr (Raffinerie, dann Kolonnen, dann Brücke), Schwerpunkte, Befehlspunkte, Lagebesprechung mit 3 Vorschlägen, Forschungswahl. Ziele NUR aus view.enemy_known() (faire KI).
##
## R3: je Entscheidung (60–120 s) höchstens einen Befehl je Bereich:
##  * Forschung: schnellster Weg zum Meilenstein (3 Knoten + Übergang), danach der Rest.
##  * Schwerpunkt 1 auf das lohnendste bekannte Ziel (Briefing.best_target), sonst Schwerpunkt 2 auf
##    das nächste nicht aufgeklärte Feindgebiet.
##  * Großangriff ab 3 Befehlspunkten (sparsam: 5, aggressiv: 3) nach der Schutzphase.
##  * Notreparatur (2 BP), wenn ein Schlüsselgebäude zerstört ist.
##  * Anfragen an den Einsatzleiter (Begleitschutz, Aufklärung): annehmen, wenn Maschinen frei sind.

const RESEARCH_ORDER: Array[StringName] = [&"high_octane", &"belt_production", &"convoy_command", &"tier2",
	&"rapid_build", &"flak_director", &"weapon_127", &"weapon_20", &"flight_school", &"medical"]
const KEY: Array[StringName] = [&"refinery", &"depot", &"ammo_factory", &"aircraft_factory"]
const RAID_CP := [3, 5, 3]


func _init() -> void:
	role = RoleService.Role.COMMAND


func think(now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ne := view.own()
	if ne == null:
		return out
	policy = RoleService.current.policy(nation_id, role) if RoleService.current != null else policy
	if not BrainPreview.active(self):
		_answer_requests()
	if ne.research.current == &"":
		for id in RESEARCH_ORDER:
			if ne.research.can_choose(id):
				out.append(RoleCommand.make(RoleCommand.CHOOSE_RESEARCH, {node_id = id}))
				break
	var d: RoleDesk.NationDesk = RoleDesk.current.desk(nation_id) if RoleDesk.current != null else null
	if d == null:
		return out
	var bt := Briefing.best_target(view)
	if not bt.is_empty():
		var tid := (bt.record as IntelRecord).entity_id
		var f0: Dictionary = d.focus[0]
		if int(f0.get("target_id", 0)) != tid and now_s - float(f0.get("set_s", -1.0e9)) >= RoleDesk.FOCUS_LOCK_S:
			out.append(RoleCommand.make(RoleCommand.SET_FOCUS, {target_id = tid, slot = 0}))
		if d.command_points >= int(RAID_CP[clampi(policy, 0, 2)]) and now_s >= SquadronPlanner.protection_end_s() \
				and d.raids.is_empty():
			out.append(RoleCommand.make(RoleCommand.ORDER_MAJOR_RAID, {target_id = tid}))
	else:
		var p := Knowledge.next_search_point(view, Briefing._home(view), now_s)
		var f1: Dictionary = d.focus[1]
		if p != Vector3.INF and (f1.is_empty() or (f1.pos as Vector3).distance_to(p) > 1000.0) \
				and now_s - float(f1.get("set_s", -1.0e9)) >= RoleDesk.FOCUS_LOCK_S:
			out.append(RoleCommand.make(RoleCommand.SET_FOCUS, {pos = p, slot = 1}))
	if d.command_points >= 2 and BuildService.current != null:
		for k in KEY:
			var s := ne.first_of(k)
			if s == null or s.state != Structure.State.DESTROYED:
				continue
			var q: Array = BuildService.current.queue_of(nation_id)
			if q.is_empty() or q[0].target_id != s.id:
				out.append(RoleCommand.make(RoleCommand.ORDER_EMERGENCY_REPAIR, {structure_id = s.id}))
				break
	return out


## Anfragen an den Einsatzleiter beantworten (KI führt die Rolle): annehmen, wenn Maschinen frei sind.
func _answer_requests() -> void:
	var bus := RequestBus.current
	if bus == null:
		return
	var sp := SquadronPlanner.of(nation_id)
	for r in bus.open_for(nation_id, role):
		var free := sp.free_aircraft() if sp != null else 0
		# M4.9: ein Laufzettel wird nicht abgelehnt, nur weil gerade keine Maschine frei ist – er bleibt offen
		# (Laufzettel._gate meldet das und fragt beim Absender nach).
		var wait := Laufzettel.is_slip(r.kind) and r.payload.has("label") and bus.gate.is_valid()
		bus.answer(r.id, &"accept" if free >= 1 or wait else &"decline", 0)


func reason_for(cmd: Dictionary) -> String:
	match StringName(cmd.get("kind", &"")):
		RoleCommand.SET_FOCUS:
			return "Ziel mit hohem Gewicht und wenig Abwehr" if cmd.has("target_id") else "Feindgebiet aufklären"
		RoleCommand.ORDER_MAJOR_RAID:
			return "Befehlspunkte reichen – Großangriff"
		RoleCommand.CHOOSE_RESEARCH:
			return "schnellster Weg zu Stufe II"
		RoleCommand.ORDER_EMERGENCY_REPAIR:
			return "Schlüsselgebäude zerstört"
	return ""
