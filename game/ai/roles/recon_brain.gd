class_name ReconBrain
extends RoleBrain
## M4 (Paket 0b-Stub, docs/m4_vertrag.md §3.10; Inhalt Strang R, Paket R3): Aufklärungs-KI (in M4 ohne Menschen-Sitz): 5 Beobachtungsposten je Nation, Meldungen mit Unschärfe (Anzahl ±50 %, 3 Höhenbänder, 20–40 s Verzögerung), Sichtmeldung beim Überflug, Feindbild altert, schlägt Aufklärungsflüge vor.
##
## R3: Posten und Sichtmeldungen laufen im IntelService (R1). Die KI schlägt dem Einsatzleiter einen
## Aufklärungsflug vor (RequestBus &"recon_flight" mit dem nächsten nicht gesehenen Punkt), solange
## weniger als RECON_KNOWN_MIN Feindgebäude bekannt sind oder das Feindbild älter als 20 min ist.
## Angenommen -> Staffelplaner plant RECON_FLIGHT.

const STALE_S := 1200.0


func _init() -> void:
	role = RoleService.Role.RECON


func think(now_s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bus := RequestBus.current
	if view.own() == null or bus == null or not bus.open_of_kind(nation_id, &"recon_flight").is_empty():
		return out
	var sp := SquadronPlanner.of(nation_id)
	if sp != null:
		for s in sp.active():
			if s.kind == Sortie.Kind.RECON_FLIGHT:
				return out
	var known := view.enemy_known(DamageEvent.TargetKind.STRUCTURE)
	var stale := true
	for r in known:
		stale = stale and r.age_s(now_s) > STALE_S
	var p := Vector3.INF
	if known.size() < SquadronPlanner.RECON_KNOWN_MIN:
		p = Knowledge.next_search_point(view, Briefing._home(view), now_s)
	elif stale:
		var r: IntelRecord = known[0]
		for x in known:
			if x.age_s(now_s) > r.age_s(now_s):
				r = x
		p = r.position
	if p == Vector3.INF:
		return out
	suggestion = {cmd = {kind = &"recon_flight", pos = p}, reason = "Feindbild lückenhaft oder veraltet"}
	if BrainPreview.active(self):
		return out
	bus.post(nation_id, RoleService.Role.RECON, RoleService.Role.COMMAND, &"recon_flight", {pos = p}, 120.0, 0, &"accept")
	return out
