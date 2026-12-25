class_name DeskFigure
extends Node3D
## M4.9 (PO 25.12.2026): KI-Figur am Pult – sitzt auf dem Stuhl des Arbeitsplatzes, dessen Rolle die KI hält (der
## Gefechtsstand blendet sie aus, sobald ein Spieler die Rolle übernimmt). Modell wie das Bodenpersonal
## (crew_model.tscn); statt einer Sitz-Animation wird eine Arbeits-Pose („work“) eingefroren und Beine, Rumpf und
## Arme werden im Skelett zur Sitzhaltung gedreht (Oberschenkel waagerecht, Unterschenkel senkrecht, Unterarme auf dem
## Pult). Ursprung = Boden vor dem Pult (Stuhlmitte), Blick nach −Z (zum Pult). Ohne Modell: nichts sichtbar.

const MODEL := "res://characters/crew/anim/crew_model.tscn"
const SEAT_Y := 0.50
const VIS_RANGE := 45.0

var model: Node3D = null
## M4.9b (Vorarbeit für „KI-Mitspieler als Personen“): Arbeitsplatz und Rolle (RoleService.Role), deren KI hier sitzt.
## Noch kein Verhalten – der Gefechtsstand blendet die Figur nur ein/aus.
var place: StringName = &""
var role: int = -1
var nation_id: int = Nations.BLUE
var seated := false
## Lage der Hüfte und des Knies (Figur-lokal) nach dem Hinsetzen – Tests prüfen die Sitzhaltung.
var hip_local := Vector3.ZERO
var knee_local := Vector3.ZERO
var foot_local := Vector3.ZERO
var hand_local := Vector3.ZERO


func _ready() -> void:
	if model == null and ResourceLoader.exists(MODEL):
		model = (load(MODEL) as PackedScene).instantiate() as Node3D
		model.name = "Modell"
		add_child(model)
		for gi: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = VIS_RANGE
		sit()


## Arbeits-Pose einfrieren und zur Sitzhaltung drehen.
func sit() -> void:
	if model == null:
		return
	var at := model.get_node_or_null("AnimationTree") as AnimationTree
	if at != null:
		at.active = false
	var ap := model.find_children("*", "AnimationPlayer", true, false)
	var sk_list := model.find_children("*", "Skeleton3D", true, false)
	if sk_list.is_empty():
		return
	var sk := sk_list[0] as Skeleton3D
	if not ap.is_empty():
		var p := ap[0] as AnimationPlayer
		var anim := &"work" if p.has_animation(&"work") else &"idle"
		if p.has_animation(anim):
			p.play(anim)
			p.seek(0.35, true)
			p.pause()
			p.active = false
	var b := func(n: String) -> int: return sk.find_bone(n)
	var foot: int = b.call("LeftFoot")
	var toes: int = b.call("LeftToes")
	if foot < 0 or toes < 0:
		return
	var fwd := sk.get_bone_global_pose(toes).origin - sk.get_bone_global_pose(foot).origin
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 1e-4 else Vector3.FORWARD
	var side := Vector3.DOWN.cross(fwd).normalized()      # Drehachse: +Winkel dreht „nach unten“ zu „nach vorn“
	for leg in [["LeftUpperLeg", "LeftLowerLeg"], ["RightUpperLeg", "RightLowerLeg"]]:
		_turn(sk, b.call(leg[0]), side, deg_to_rad(88.0))
		_turn(sk, b.call(leg[1]), side, deg_to_rad(-92.0))
	_turn(sk, b.call("Spine"), side, deg_to_rad(-12.0))     # Oberkörper leicht über das Pult
	for arm in [["LeftUpperArm", "LeftLowerArm"], ["RightUpperArm", "RightLowerArm"]]:
		_turn(sk, b.call(arm[0]), side, deg_to_rad(35.0))
		_turn(sk, b.call(arm[1]), side, deg_to_rad(-45.0))     # Unterarm waagerecht nach vorn (aufs Pult)
	_turn(sk, b.call("Head"), side, deg_to_rad(18.0))      # Blick aufs Papier
	# Hüfte auf die Sitzfläche, Blickrichtung zum Pult (−Z)
	var rel := OfficeAnnex._rel(model, sk)
	var to_local := func(i: int) -> Vector3: return model.transform * (rel * sk.get_bone_global_pose(i).origin)
	model.rotation.y = 0.0
	var f_model := (model.transform.basis * rel.basis * fwd)
	f_model.y = 0.0
	model.rotation.y = f_model.signed_angle_to(Vector3.FORWARD, Vector3.UP)
	var hip: Vector3 = to_local.call(b.call("Hips"))
	model.position += Vector3(-hip.x, SEAT_Y - hip.y, -hip.z)
	hip_local = to_local.call(b.call("Hips"))
	knee_local = to_local.call(b.call("LeftLowerLeg"))
	foot_local = to_local.call(foot)
	hand_local = to_local.call(b.call("LeftHand"))
	seated = true


## Knochen i um die Achse axis (Skelett-Raum) um ang drehen (um den eigenen Ursprung).
static func _turn(sk: Skeleton3D, i: int, axis: Vector3, ang: float) -> void:
	if i < 0:
		return
	var g := sk.get_bone_global_pose(i)
	g.basis = Basis(axis, ang) * g.basis
	sk.set_bone_global_pose(i, g)
