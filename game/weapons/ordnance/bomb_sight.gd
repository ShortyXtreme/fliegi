class_name BombSight
extends Control
## M4 Paket A3: Zielhilfe für den Jabo (nur wenn Bomben hängen).
## - Arcade: Aufschlagpunkt-Marker – Ring auf dem Boden an der vorhergesagten Aufschlagstelle
##   (OrdnanceSystem.predict_impact, gleiche Integration wie die Sim) mit Fallzeit-Strich.
## - Realistisch: nur eine feste Marke im Reflexvisier – Abkommen BOMB_MARK_DEG unter der
##   Rumpfachse (Sturzangriff 45–60°, Abwurf 600–800 m über Grund). Keine Vorhersage.
## Der Spieler-Flieger wird gefunden (Pilotensitz mit PlayerController) oder von außen gesetzt
## (aircraft). Rechnet nur im Bild, keine Wirkung auf die Sim. OrdnanceFx legt ihn an.

## Feste Visiermarke (Grad unter der Rumpfachse) für Realistisch.
const BOMB_MARK_DEG := 6.0
const SCAN_EVERY := 0.5

var aircraft: Node3D = null
var auto_find := true
## Letzte Vorhersage (Tests): {point, time, vel} oder {}.
var prediction := {}
var _scan := 0.0


func _ready() -> void:
	name = "BombSight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


static func next_def(a: Node) -> OrdnanceDef:
	var st = a.get("stores") if a != null else null
	if not st is StoresState:
		return null
	var nx: PackedInt32Array = (st as StoresState).next_release()
	return (st as StoresState).slots[nx[0]] as OrdnanceDef if not nx.is_empty() else null


## Vorhersage für ein Flugzeug (Weltposition der nächsten Aufhängung, Fluggeschwindigkeit).
static func predict(a: Node3D) -> Dictionary:
	var d := next_def(a)
	if d == null:
		return {}
	var st: StoresState = a.get("stores")
	var nx := st.next_release()
	var lp := Vector3.ZERO
	for i in nx:
		lp += st.hardpoint_positions[i]
	lp /= maxf(nx.size(), 1)
	var v: Vector3 = a.get("linear_velocity") if a is RigidBody3D else Vector3.ZERO
	return OrdnanceSystem.predict_impact(d, a.global_transform * lp, v)


static func is_arcade(a: Node) -> bool:
	var seat = a.get("pilot_seat") if a != null else null
	var c = seat.get("controller") if seat != null else null
	if c is PlayerController:
		return (c as PlayerController).assist_mode == FlightAssist.Mode.ARCADE
	return true


func _find() -> void:
	for t in ProjectileSystem.targets():
		var n: Node3D = t.node
		if n == null or not is_instance_valid(n):
			continue
		var seat = n.get("pilot_seat")
		if seat != null and seat.get("controller") is PlayerController:
			aircraft = n
			return


func _process(dt: float) -> void:
	if auto_find:
		_scan -= dt
		if _scan <= 0.0:
			_scan = SCAN_EVERY
			_find()
	prediction = {}
	if aircraft != null and is_instance_valid(aircraft) and next_def(aircraft) != null \
			and not bool(aircraft.call("seat_on_ground")) and is_arcade(aircraft):
		prediction = predict(aircraft)
	queue_redraw()


func _draw() -> void:
	if aircraft == null or not is_instance_valid(aircraft) or next_def(aircraft) == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var col := Color(1.0, 0.78, 0.25, 0.9)
	if is_arcade(aircraft):
		if prediction.is_empty():
			return
		var p: Vector3 = prediction.point
		if cam.is_position_behind(p):
			return
		var sp := cam.unproject_position(p)
		var dist := cam.global_position.distance_to(p)
		var r := clampf(4000.0 / maxf(dist, 1.0), 6.0, 28.0)
		draw_arc(sp, r, 0, TAU, 28, col, 2.0, true)
		draw_line(sp + Vector2(0, -r - 6), sp + Vector2(0, -r + 4), col, 2.0)
		draw_line(sp + Vector2(0, r - 4), sp + Vector2(0, r + 6), col, 2.0)
		draw_string(ThemeDB.fallback_font, sp + Vector2(r + 6, 4), "%.1f s" % float(prediction.time),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	else:
		# Feste Marke: BOMB_MARK_DEG unter der Rumpfachse
		var b := aircraft.global_basis
		var dir := (-b.z).rotated(b.x, -deg_to_rad(BOMB_MARK_DEG))
		var p := cam.global_position + dir * 500.0
		if cam.is_position_behind(p):
			return
		var sp := cam.unproject_position(p)
		draw_line(sp + Vector2(-14, 0), sp + Vector2(-4, 0), col, 2.0)
		draw_line(sp + Vector2(4, 0), sp + Vector2(14, 0), col, 2.0)
		draw_line(sp + Vector2(0, 4), sp + Vector2(0, 9), col, 2.0)
