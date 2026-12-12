class_name StatusReport
extends RefCounted
## M4 (Strang R): Antwort auf „Status?“ je Rolle – grob, ohne Zahlen (Realismus-HUD). Liefert die
## Argumente für RadioReports (&"status"); den Text baut RadioReports.text() beim Empfänger.


static func args_for(nation: int, role: int) -> Dictionary:
	var view := NationView.new(nation)
	var ne := view.own()
	var a := {role = role}
	if ne == null:
		return a
	match role:
		RoleService.Role.SUPPLY, RoleService.Role.WORKSHOP:
			a.fill = ne.stock_fill_fraction()
			var moving := 0
			if ConvoyService.current != null:
				for c in ConvoyService.current.convoys(nation):
					if c.kind == Convoy.Kind.TRUCKS and c.is_moving():
						moving += 1
			a.convoys = moving
		RoleService.Role.FIELD:
			var bad := 0
			for s in ne.structures:
				if s.state != Structure.State.INTACT:
					bad += 1
			a.damaged = bad
			a.plots = view.plots().size()
		RoleService.Role.COMMAND:
			var est := Knowledge.enemy_estimate(view, Nations.RED if nation == Nations.BLUE else Nations.BLUE, SimClock.now_s())
			a.enemy = String(est.text)
	return a
