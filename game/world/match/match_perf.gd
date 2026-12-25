class_name MatchPerf
extends RefCounted
## M4 (Integration, Leistung): misst die Zusatzkosten der M4-Systeme je Physikbild auf dem Hauptthread.
## Alle M4-Knoten (SimClock, Dispatcher, OrdnancePlanner, Brände, Bomben, Gebäude-/Kolonnen-
## Darstellung, Flak, Platzwagen-Ziele, Partie-HUD, Planungstisch, MatchSetup) werden für die Messung
## aus der Engine-Schleife genommen und je Bild von Hand mit Zeitmessung aufgerufen. Ergebnis: Mittel,
## Spitze, Spitze in SimClock-Schritt-Bildern, Anteil je Knotenart.
## Nicht enthalten: der Bodenziel-Test im ProjectileSystem (nur bei fliegenden Geschossen tief über Grund).


static func nodes_of(m: MatchSetup) -> Array[Node]:
	var roots: Array = [m, m.clock, m.dispatcher, m.ordnance_planner, m.fires, m.ordnance, m.structure_visuals,
		m.convoy_visual, m.flak, m.hud, m.table, m.crewmates]
	# KI-Mitspieler: Figuren im Anbau beider Nationen
	for gs in [m.post, m.red_post]:
		if gs != null and is_instance_valid(gs) and gs.crew_figures != null:
			roots.append(gs.crew_figures)
	var g := m.game
	for ops in (g.get("airfields") as Dictionary).values():
		for v in [ops.truck, ops.cart]:
			if v != null:
				for c in v.get_children():
					if c is VehicleTarget:
						roots.append(c)
	var out: Array[Node] = []
	for r in roots:
		if r == null or not is_instance_valid(r):
			continue
		_collect(r, out)
	return out


static func _collect(n: Node, out: Array[Node]) -> void:
	var sc: Script = n.get_script()
	if sc != null and (_declares(sc, "_physics_process") or _declares(sc, "_process")) and not out.has(n):
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


static func _declares(sc: Script, method: String) -> bool:
	for md in sc.get_script_method_list():
		if md.name == method:
			return true
	return false


## frames Physikbilder messen. owner: Knoten im Baum (für await).
static func measure(owner: Node, m: MatchSetup, frames: int) -> Dictionary:
	var ns := nodes_of(m)
	var phys := {}
	var proc := {}
	for n in ns:
		phys[n] = n.is_physics_processing() and n.has_method("_physics_process")
		proc[n] = n.is_processing() and n.has_method("_process")
		n.set_physics_process(false)
		n.set_process(false)
	var dt := 1.0 / 60.0
	var total := 0
	var peak := 0
	var step_peak := 0
	var by_kind := {}
	for f in frames:
		await owner.get_tree().physics_frame
		var t0 := Time.get_ticks_usec()
		var step_frame := m.clock.tick % SimClock.TICKS_PER_STEP == SimClock.TICKS_PER_STEP - 1
		for n in ns:
			if not is_instance_valid(n) or not n.is_inside_tree():
				continue
			var a := Time.get_ticks_usec()
			if phys[n]:
				n.call(&"_physics_process", dt)
			if proc[n]:
				n.call(&"_process", dt)
			var key: String = (n.get_script() as Script).resource_path.get_file()
			by_kind[key] = int(by_kind.get(key, 0)) + Time.get_ticks_usec() - a
		var us := Time.get_ticks_usec() - t0
		total += us
		peak = maxi(peak, us)
		if step_frame:
			step_peak = maxi(step_peak, us)
	for n in ns:
		if is_instance_valid(n):
			n.set_physics_process(phys[n])
			n.set_process(proc[n])
	var parts := {}
	for k in by_kind:
		parts[k] = snappedf(float(by_kind[k]) / frames / 1000.0, 0.001)
	return {mean_ms = float(total) / frames / 1000.0, max_ms = peak / 1000.0, step_max_ms = step_peak / 1000.0,
		nodes = ns.size(), frames = frames, parts = parts}


static func text(r: Dictionary) -> String:
	var keys: Array = r.parts.keys()
	keys.sort_custom(func(a, b): return r.parts[a] > r.parts[b])
	var top := PackedStringArray()
	for k in keys.slice(0, 6):
		top.append("%s %.3f" % [k, r.parts[k]])
	return "M4 je Bild: Mittel %.3f ms, Spitze %.2f ms (Schritt-Bilder %.2f ms), %d Knoten, %d Bilder; %s" % [
		r.mean_ms, r.max_ms, r.step_max_ms, r.nodes, r.frames, ", ".join(top)]
