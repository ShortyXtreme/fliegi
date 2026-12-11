class_name AircraftBreakup
extends Node
## M3.5 / Schadensmodell P6: Teile abtrennen (rein kosmetisch). Auslöser ist der Bauteil-Zustand
## des DamageModel (part_off, vom Server bestimmt; Clients bekommen ihn mit dem Zustand) – alle
## 20 Bauteile aus DamageLayout, nicht mehr nur Flügel/Leitwerk. Bei einer Kaskade (Flügelwurzel
## ab -> Außenflügel, Spitze, Querruder, Klappe) fliegt nur das oberste Teil als ein Trümmerstück
## mit allen Kindern weg. Rig-Knoten aus dem Modellschnitt (P4, rig.json damage_parts) werden
## kopiert und als Debris (RigidBody3D) mit der Bewegung des Flugzeugs plus Abriss-Impuls in die
## Welt gesetzt, das Original ausgeblendet. Bruchkappen: cap_<teil>_stump am Flugzeug und
## cap_<teil>_break am Trümmerstück werden sichtbar. Die Aerodynamik/Masse rechnet DamageModel.
## Neustart (DamageModel.was_reset) blendet alles wieder ein.
## Teilnamen: Flügelwurzel heißt weiter "wing_L"/"wing_R", Heckrumpf "tail" (M3.5-Namen).

signal part_detached(part: String, debris: Debris)

const Z := DamageModel.Zone
## Bauteil-Id -> alter Teilname (Debris.part, is_detached()).
const LEGACY := {&"wing_root_L": "wing_L", &"wing_root_R": "wing_R", &"fus_rear": "tail"}
## Heckrumpf: hat keinen eigenen Knoten – mit ihm gehen Höhenleitwerk, Höhenruder und Flosse.
const TAIL_NODES := ["stabilizer", "elevator", "fin"]
## Ersatz-Box (Mitte, Größe; Flugzeug-Koordinaten), wenn kein Rig-Knoten da ist.
const FALLBACK := {
	"wing_L": [Vector3(-2.8, -0.15, 0.55), Vector3(5.0, 0.35, 1.9)],
	"wing_R": [Vector3(2.8, -0.15, 0.55), Vector3(5.0, 0.35, 1.9)],
	"tail": [Vector3(0.0, 0.35, 5.45), Vector3(3.6, 0.5, 1.3)],
}

var aircraft: Aircraft
## Teilname -> true, wenn abgetrennt (dargestellt)
var detached := {}
var _hidden: Array = []
var _shown: Array = []


func setup(a: Aircraft) -> void:
	aircraft = a
	name = "Breakup"
	a.damage.was_reset.connect(restore)


func is_detached(part: String) -> bool:
	return detached.get(part, false)


static func part_name(id: StringName) -> String:
	return LEGACY.get(id, String(id))


func _physics_process(_dt: float) -> void:
	if aircraft == null or aircraft.damage == null or aircraft.damage.layout == null:
		return
	var dm := aircraft.damage
	var L := dm.layout
	for p in L.parts.size():
		if dm.part_off[p] == 0 or detached.get(part_name(L.parts[p].id), false):
			continue
		# oberstes neu abgetrenntes Teil der Kaskade
		var par := L.parts[p].parent
		if par >= 0 and dm.part_off[par] != 0 and not detached.get(part_name(L.parts[par].id), false):
			continue
		detach_part(p)


## Alte Schnittstelle (Tests/Debug): Teil nach Namen ("wing_L", "tail", "wingtip_R" …).
func detach(p: String) -> Debris:
	var L := aircraft.damage.layout
	for i in L.parts.size():
		if part_name(L.parts[i].id) == p:
			return detach_part(i)
	return null


## Bauteil p (DamageLayout-Index) darstellen als abgetrennt (idempotent). Rückgabe: Debris oder null.
func detach_part(p: int) -> Debris:
	var dm := aircraft.damage
	var L := dm.layout
	var lp := L.parts[p]
	var nm := part_name(lp.id)
	if detached.get(nm, false) or not aircraft.is_inside_tree():
		return null
	for q in L.subtree(p):
		detached[part_name(L.parts[q].id)] = true
	var nodes_names: Array = TAIL_NODES if lp.id == &"fus_rear" else Array(lp.rig_nodes)
	if lp.id == &"fus_front" or lp.id == &"fus_mid":
		return null   # Rumpf vorn/Mitte: nur Wrack (kein Abtrennen)
	var axf := aircraft.global_transform
	var fb: Array = FALLBACK.get(nm, [lp.center, Vector3(1.0, 0.3, 0.8)])
	var center: Vector3 = fb[0]
	var size: Vector3 = fb[1]
	var vis_root: Node3D = null
	var vis := aircraft.visual
	if vis != null and vis.using_rig and vis.model_root != null:
		var nodes: Array = []
		for n_name in nodes_names:
			var n := vis.model_root.find_child(n_name, true, false) as Node3D
			if n != null and n.visible:
				nodes.append(n)
		if not nodes.is_empty():
			var aabb := AABB()
			var first := true
			for n in nodes:
				for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
					if not (mi as Node3D).is_visible_in_tree() or String(mi.name).begins_with("cap_"):
						continue
					var lx := axf.affine_inverse() * (mi as MeshInstance3D).global_transform
					var bb := lx * (mi as MeshInstance3D).get_aabb()
					aabb = bb if first else aabb.merge(bb)
					first = false
			if not first:
				center = aabb.get_center()
				size = aabb.size.clamp(Vector3.ONE * 0.2, Vector3.ONE * 8.0)
			vis_root = Node3D.new()
			vis_root.name = "Part_" + nm
			for n in nodes:
				var c := n.duplicate() as Node3D
				c.transform = (axf * Transform3D(Basis(), center)).affine_inverse() * n.global_transform
				vis_root.add_child(c)
				n.visible = false
				_hidden.append(n)
			# Bruchkappen: Bruchseite am Trümmerstück, Stumpf am Flugzeug
			var brk := vis_root.find_child("cap_%s_break" % lp.id, true, false) as Node3D
			if brk != null:
				brk.visible = true
			var stump := vis.model_root.find_child("cap_%s_stump" % lp.id, true, false) as Node3D
			if stump != null and stump.is_visible_in_tree() == false:
				stump.visible = true
				_shown.append(stump)
	var xf := axf * Transform3D(Basis(), center)
	var r := axf.basis * center
	var side := signf(center.x) if absf(center.x) > 0.3 else 0.0
	var rng := RandomNumberGenerator.new()
	# deterministisch je Flugzeug und Teil (gleiches Bild auf allen Rechnern)
	rng.seed = hash([aircraft.entity_id, String(lp.id), dm.elapsed])
	var small := lp.mass_kg < 20.0
	var kick := axf.basis * Vector3(side * (3.0 if small else 5.0), 3.0, 2.0 if lp.zone == Z.TAIL else 0.0)
	var vel := aircraft.linear_velocity + aircraft.angular_velocity.cross(r) + kick
	var ang := aircraft.angular_velocity + axf.basis * Vector3(rng.randf_range(-2, 2), rng.randf_range(-1, 1),
			(side if side != 0.0 else 1.0) * rng.randf_range(2.0, 5.0) * (2.0 if small else 1.0))
	var smoke: bool = dm.is_burning(lp.zone) or (lp.zone == Z.WING_L and dm.is_burning(Z.FUEL_L)) \
		or (lp.zone == Z.WING_R and dm.is_burning(Z.FUEL_R))
	var mass := 0.0
	for q in L.subtree(p):
		mass += L.parts[q].mass_kg
	var d := Debris.spawn(aircraft.get_parent(), xf, size, maxf(mass, 2.0), vel, ang, vis_root,
		Transform3D.IDENTITY, smoke, nm)
	part_detached.emit(nm, d)
	return d


## Nach Neustart: alle ausgeblendeten Teile wieder zeigen, Stumpfkappen verstecken (Trümmer
## bleiben in der Welt).
func restore() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			(n as Node3D).visible = true
	for n in _shown:
		if is_instance_valid(n):
			(n as Node3D).visible = false
	_hidden.clear()
	_shown.clear()
	detached.clear()
