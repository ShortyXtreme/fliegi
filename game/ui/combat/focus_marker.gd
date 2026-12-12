class_name FocusMarker
extends Control
## M4 (Strang R, Paket R6): Schwerpunkt-Ring und Auftragsziel im HUD des Fliegers (plan_m4 §3.6).
## Nur bekannte Ziele bzw. Orte aus dem Führungsstand der eigenen Nation (RoleDesk, SquadronPlanner),
## keine Zahlen, keine Entfernungsbalken. Darstellung: Ring an der Bildschirmlage (Kamera).

var nation_id: int = Nations.BLUE
## entity_id der eigenen Maschine (Auftragsziel aus der Sortie, in der sie eingeteilt ist).
var aircraft_id := 0
var camera: Camera3D


## Marker: [{pos (absolut), label, kind: &"focus"|&"task"}].
func markers() -> Array:
	var out: Array = []
	var view := NationView.new(nation_id)
	if RoleDesk.current != null:
		var d: RoleDesk.NationDesk = RoleDesk.current.desk(nation_id)
		for i in d.focus.size():
			var f: Dictionary = d.focus[i]
			if f.is_empty():
				continue
			var label := "Schwerpunkt"
			if int(f.get("target_id", 0)) != 0 and view.intel() != null and view.intel().knows(int(f.target_id)):
				label = "Schwerpunkt: %s" % Knowledge.target_name(view.intel().record(int(f.target_id)))
			if d.bounties.has(int(f.get("target_id", 0))):
				label += " (Kopfgeld)"
			out.append({pos = f.pos, label = label, kind = &"focus"})
	var sp := SquadronPlanner.of(nation_id)
	if sp != null and aircraft_id != 0:
		for s in sp.active():
			if not s.aircraft_ids.has(aircraft_id):
				continue
			var label2 := "Auftrag"
			if s.target_id != 0 and view.can_target(s.target_id):
				label2 = "Auftrag: %s" % Knowledge.target_name(view.intel().record(s.target_id))
			out.append({pos = s.target_pos, label = label2, kind = &"task"})
	return out


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var font := get_theme_default_font()
	for m in markers():
		var p := WorldOrigin.to_local(m.pos)
		if camera.is_position_behind(p):
			continue
		var s := camera.unproject_position(p)
		var col := Color(1, 0.85, 0.3) if m.kind == &"focus" else Color(0.5, 0.9, 1.0)
		draw_arc(s, 18.0, 0.0, TAU, 32, col, 2.0)
		draw_string(font, s + Vector2(22, 4), m.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
