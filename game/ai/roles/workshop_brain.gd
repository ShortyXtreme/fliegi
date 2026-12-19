class_name WorkshopBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): Werkstatt-KI: Ausrüstung je Sortie (Jäger/Jabo leicht/schwer), Vorbestellungen, Forschungsvorschlag an den Einsatzleiter. Dispatch des Bodenpersonals bleibt in GroundCrewDispatch (M3).
##
## R3: Für jede geplante Sortie (PLANNED/RALLY) des Staffelplaners mit zugeteilten Maschinen wird die
## Ausrüstung der Sortie bestellt (SET_LOADOUT), einmal je Maschine und Ausrüstung. Die Ausführung
## (Bomben laden) macht der OrdnancePlanner aus Strang A.

var _ordered := {}


func _init() -> void:
	role = RoleService.Role.WORKSHOP


func think(_now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sp := SquadronPlanner.of(nation_id)
	if view.own() == null or sp == null:
		return out
	for s in sp.active():
		if s.state != Sortie.State.PLANNED and s.state != Sortie.State.RALLY:
			continue
		for aid in s.aircraft_ids:
			if int(_ordered.get(aid, -1)) == s.loadout:
				continue
			if not BrainPreview.active(self):
				_ordered[aid] = s.loadout
			out.append(RoleCommand.make(RoleCommand.SET_LOADOUT, {aircraft_id = aid, loadout = s.loadout}))
	return out


func reason_for(cmd: Dictionary) -> String:
	return "Ausrüstung für den nächsten Einsatz: %s" % StoresState.LOADOUT_NAMES[clampi(int(cmd.get("loadout", 0)), 0, 2)]
