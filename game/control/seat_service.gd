class_name SeatService
extends Node
## M3 (Paket 0a): Ein- und Aussteigen als Sitzwechsel, nur Server. Spieler und KI rufen
## dieselben Funktionen auf (offline direkt, später per RPC wie der HitValidator):
##   request_enter(peer, character, seat) -> Result
##   request_exit(peer, seat) -> Result
## Prüfungen: Server (Authority), Peer besitzt den Controller, Abstand Figur ↔
## seat.entry_position() ≤ Seat.ENTRY_RANGE, Fahrt < Seat.MAX_SWITCH_SPEED, Bodenkontakt,
## Sitz frei oder mit KI besetzt (die KI macht Platz, Signal ai_displaced).
##
## Die Figur (CrewCharacter, Strang H) hat ein Feld `crew_seat: Seat` (Role.CREW). Optional
## implementiert sie `on_entered_seat(seat)` und `on_exited_seat(seat, pos)`; sonst wird sie
## nur versteckt bzw. an den Einstiegspunkt gesetzt. Den Controller für den Zielsitz liefert
## der Besitzer des Controllers (`controller.session.controller_for(role)`, PlayerSession),
## ohne Besitzer zieht derselbe Controller um.
## Fahrzeuge melden optional `seat_speed() -> float` und `seat_on_ground() -> bool`;
## sonst gelten Aircraft.telemetry(), RigidBody3D/CharacterBody3D-Geschwindigkeit.

enum Result { OK, NOT_SERVER, BAD_PEER, TOO_FAR, MOVING, NO_GROUND, OCCUPIED, INVALID, NO_CHARACTER }
const RESULT_TEXT := ["ok", "nur Server", "fremder Sitz", "zu weit weg", "noch in Fahrt",
	"nicht am Boden", "Sitz besetzt", "ungültig", "keine Figur"]

signal ai_displaced(controller: Controller, seat: Seat)

static var current: SeatService = null

## Sitz -> Figur, die darin sitzt (für das Aussteigen).
var riders := {}


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## M4.2: F8-Bericht markiert Bild-Spitzen in den Bildern nach einem Sitzwechsel.
const SWITCH_MARK_FRAMES := 4


func request_enter(peer: int, character: Node3D, seat: Seat) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	if seat == null or not is_instance_valid(character):
		return Result.INVALID
	var crew_seat := character.get("crew_seat") as Seat
	if crew_seat == null or crew_seat == seat or crew_seat.controller == null:
		return Result.INVALID
	var cc := crew_seat.controller
	if cc.peer_id != peer:
		return Result.BAD_PEER
	if character.global_position.distance_to(seat.entry_position()) > Seat.ENTRY_RANGE:
		return Result.TOO_FAR
	var v := seat.vehicle
	if vehicle_speed(v) >= Seat.MAX_SWITCH_SPEED:
		return Result.MOVING
	if not vehicle_on_ground(v):
		return Result.NO_GROUND
	if seat.controller != null:
		if not seat.controller.is_ai():
			return Result.OCCUPIED
		var ai := seat.controller
		seat.release()
		ai_displaced.emit(ai, seat)
	var target_c := _controller_for(cc, seat.role)
	crew_seat.release()
	seat.possess(target_c)
	riders[seat] = character
	if character.has_method("on_entered_seat"):
		character.call("on_entered_seat", seat)
	else:
		character.visible = false
	FrameProbe.note_for("Sitzwechsel (Einsteigen)", SWITCH_MARK_FRAMES)
	GroundEvents.bus().seat_changed.emit(peer, crew_seat, seat)
	return Result.OK


func request_exit(peer: int, seat: Seat) -> int:
	if not Authority.is_server():
		return Result.NOT_SERVER
	if seat == null or seat.controller == null:
		return Result.INVALID
	if seat.controller.peer_id != peer:
		return Result.BAD_PEER
	var v := seat.vehicle
	if vehicle_speed(v) >= Seat.MAX_SWITCH_SPEED:
		return Result.MOVING
	if not vehicle_on_ground(v):
		return Result.NO_GROUND
	var character: Node3D = riders.get(seat)
	if not is_instance_valid(character) or not (character.get("crew_seat") is Seat):
		return Result.NO_CHARACTER
	var crew_seat: Seat = character.get("crew_seat")
	var crew_c := _controller_for(seat.controller, Seat.Role.CREW)
	var pos := exit_position(seat)
	seat.release()
	riders.erase(seat)
	crew_seat.possess(crew_c)
	if character.has_method("on_exited_seat"):
		character.call("on_exited_seat", seat, pos)
	else:
		character.global_position = pos
		character.visible = true
	FrameProbe.note_for("Sitzwechsel (Aussteigen)", SWITCH_MARK_FRAMES)
	GroundEvents.bus().seat_changed.emit(peer, seat, crew_seat)
	return Result.OK


## M4.1 (Feedback M4.0 „kann nicht aus fahrzeug steigen“): Aussteigepunkt, an dem die Figur frei
## steht. Zuerst der Einstiegspunkt; ist er blockiert (Wall, Halle, Wagen, Flugzeug, Wrack), ein
## freier Punkt im Umkreis bis EXIT_SEARCH_R m – Einstiegsseite, Gegenseite, hinten, vorn, schräg.
## Findet sich keiner, wird ein Bodenfahrzeug bis EXIT_NUDGE m vor- bzw. zurückgesetzt (freigestellt)
## und dort erneut gesucht; schlimmstenfalls der Einstiegspunkt – der Spieler ist nie gefangen.
const EXIT_SEARCH_R := 6.0
const EXIT_NUDGE := [2.0, -2.0, 4.0, -4.0]
const EXIT_MASK := Layers.WORLD | Layers.GROUND_VEHICLE | Layers.AIRCRAFT | Layers.WRECK
const EXIT_PROBE_R := 0.32
const EXIT_PROBE_H := 1.7
## Unterkante der Prüfkapsel über dem Boden (Gelände ist selbst WORLD).
const EXIT_PROBE_LIFT := 0.3
## Diagnose/Tests: letzte Aussteige-Suche {blocked, moved_vehicle, dist}
var last_exit := {}


func exit_position(seat: Seat) -> Vector3:
	var pos := seat.entry_position()
	var v := seat.vehicle
	last_exit = {blocked = false, moved_vehicle = false, dist = 0.0}
	if v == null or not v.is_inside_tree():
		return pos
	if exit_point_free(v, pos):
		return pos
	last_exit.blocked = true
	var p = _search_exit(v, pos)
	if p == null and v is GroundVehicle:
		var gv := v as GroundVehicle
		var home := gv.global_position
		for d in EXIT_NUDGE:
			var np: Vector3 = home + gv.forward() * float(d)
			np.y = WorldGround.height_at(np.x, np.z)
			if not _vehicle_fits(gv, np):
				continue
			gv.place(np, gv.heading)
			last_exit.moved_vehicle = true
			var e := seat.entry_position()
			p = e if exit_point_free(v, e) else _search_exit(v, e)
			if p != null:
				break
			gv.place(home, gv.heading)
			last_exit.moved_vehicle = false
	if p == null:
		return pos
	last_exit.dist = Vector2(p.x - pos.x, p.z - pos.z).length()
	return p


func _search_exit(v: Node3D, entry: Vector3):
	var c := v.global_position
	var side := entry - c
	side.y = 0.0
	var fwd := -v.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	if side.length_squared() < 0.01:
		side = Vector3(-fwd.z, 0.0, fwd.x)
	var base := maxf(side.length(), 1.0)
	side = side.normalized()
	var dirs := [side, -side, -fwd, fwd, (side - fwd).normalized(), (side + fwd).normalized(),
		(-side - fwd).normalized(), (-side + fwd).normalized()]
	var r := base
	while r <= EXIT_SEARCH_R + base + 0.01:
		for d: Vector3 in dirs:
			var q := c + d * r
			q.y = WorldGround.height_at(q.x, q.z)
			if exit_point_free(v, q):
				return q
		r += 0.75
	return null


## Steht eine Figur am Punkt p (Boden) frei? Das Fahrzeug selbst zählt nicht.
func exit_point_free(v: Node3D, p: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_viewport().get_world_3d().direct_space_state if get_viewport() != null else null
	if space == null:
		return true
	var cap := CapsuleShape3D.new()
	cap.radius = EXIT_PROBE_R
	cap.height = EXIT_PROBE_H
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	var g := WorldGround.height_at(p.x, p.z)
	q.transform = Transform3D(Basis(), Vector3(p.x, maxf(g, p.y) + EXIT_PROBE_LIFT + EXIT_PROBE_H * 0.5, p.z))
	q.collision_mask = EXIT_MASK
	var ex: Array[RID] = []
	for n in [v] + v.find_children("*", "CollisionObject3D", true, false):
		if n is CollisionObject3D:
			ex.append((n as CollisionObject3D).get_rid())
	q.exclude = ex
	return space.intersect_shape(q, 1).is_empty()


func _vehicle_fits(v: GroundVehicle, p: Vector3) -> bool:
	var space := get_viewport().get_world_3d().direct_space_state if get_viewport() != null else null
	if space == null:
		return true
	var bx := BoxShape3D.new()
	bx.size = Vector3(maxf(v.body_radius, 1.12) * 2.0, 1.6, v.body_length)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = bx
	q.transform = Transform3D(v.global_transform.basis, p + Vector3(0, EXIT_PROBE_LIFT + 0.8, 0))
	q.collision_mask = EXIT_MASK
	q.exclude = [v.get_rid()]
	return space.intersect_shape(q, 1).is_empty()


## Figur, die in seat sitzt (oder null).
func rider_of(seat: Seat) -> Node3D:
	var c = riders.get(seat)
	return c if is_instance_valid(c) else null


static func vehicle_speed(v: Node) -> float:
	if v == null:
		return 0.0
	if v.has_method("seat_speed"):
		return float(v.call("seat_speed"))
	if v is RigidBody3D:
		return (v as RigidBody3D).linear_velocity.length()
	if v is CharacterBody3D:
		return (v as CharacterBody3D).velocity.length()
	return 0.0


static func vehicle_on_ground(v: Node) -> bool:
	if v == null:
		return true
	if v.has_method("seat_on_ground"):
		return bool(v.call("seat_on_ground"))
	if v is Aircraft:
		return (v as Aircraft).telemetry().on_ground
	if v is CharacterBody3D:
		return (v as CharacterBody3D).is_on_floor()
	return true


static func result_text(r: int) -> String:
	return RESULT_TEXT[r] if r >= 0 and r < RESULT_TEXT.size() else "?"


func _controller_for(c: Controller, role: int) -> Controller:
	var owner_obj: Object = c.session if c.session != null else c
	if owner_obj.has_method("controller_for"):
		var nc = owner_obj.call("controller_for", role)
		if nc is Controller:
			return nc
	return c
