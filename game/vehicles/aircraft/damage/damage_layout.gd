class_name DamageLayout
extends RefCounted
## Schadensmodell P2/P3: Bauteile (Haut + Holm) und Systeme eines Flugzeugtyps
## (docs/recherche_schadensmodell.md §4.2). Geometrie im Flugzeug-System (Nase −Z, links −X,
## Ursprung = Schwerpunkt), abgeleitet aus AircraftData.surfaces und den Markern, damit ein
## geändertes Modell keine Handarbeit braucht. Kampfwerte (HP) im DamageProfile.
## Die 7 Zonen bleiben die Fassade (HUD/KI/Reparatur/Netz); jedes Bauteil gehört zu einer Zone.

enum Mat { METAL, FABRIC, GLASS }
## Zonen wie DamageModel.Zone (eigene Kopie, sonst Zyklus beim Laden).
enum Z { ENGINE, FUEL_L, FUEL_R, WING_L, WING_R, TAIL, COCKPIT }
## Systeme. ENGINE/PILOT/FUEL_* sind die HP der Zonen engine/cockpit/fuel_tank_* (Fassade).
enum Sys { ENGINE, RADIATOR, OIL, PILOT, FUEL_L, FUEL_R, CABLE_PITCH, CABLE_YAW, CABLE_ROLL_L,
	CABLE_ROLL_R, GEAR_L, GEAR_R, GUN_L, GUN_R, COUNT }
const SYS_NAMES := ["engine", "radiator", "oil", "pilot", "fuel_tank_L", "fuel_tank_R", "cable_pitch",
	"cable_yaw", "cable_roll_L", "cable_roll_R", "gear_L", "gear_R", "gun_L", "gun_R"]


## Ein abtrennbares Bauteil.
class Part:
	var id: StringName
	var zone := 0
	var parent := -1
	var material: int = 0   # DamageLayout.Mat
	## Hautfläche (m², beide Seiten) und Lochfläche, bei der die Haut als zerstört gilt.
	var area := 1.0
	var hole_cap := 0.2
	var spar_hp := 100.0
	var mass_kg := 10.0
	## Schwerpunkt (lokal) für FlightModifiers.missing_mass_*.
	var center := Vector3.ZERO
	## Aero-Flächen: [Index in AircraftData.surfaces, Anteil der Fläche 0..1]
	var surfaces: Array = []
	## Ruderfläche (Querruder/Höhenruder/Seitenruder): wirkt auf control der Fläche.
	var is_control := false
	## Holm-Box (lokal; size 0 = Holm ohne Geometrie, Treffer wirken mit spar_hit_share).
	var spar_box := AABB()
	var spar_hit_share := 0.0
	## Bruchlast prüfen (Flügel/Höhenleitwerk).
	var load_bearing := false
	## Rig-Knoten im Modell (P4/P6).
	var rig_nodes: PackedStringArray = []
	## false: Holm 0 trennt nicht ab (Rumpf vorn/Mitte – nur Wrack).
	var detachable := true


## Ein System (kleine Box im Inneren).
class SysDef:
	var id := 0
	var box := AABB()
	var hp := 20.0
	## Durchschlagsverlust (mm Panzerstahl-Äquivalent), z. B. Motorblock.
	var absorb_mm := 2.0
	var part := -1
	## Empfindlichkeit gegen Splitter/Druck (Stahlseile 0,4: kleine Splitter reißen sie selten).
	var blast_vuln := 1.0


var parts: Array[Part] = []
var systems: Array[SysDef] = []
var part_index := {}
## Rückenpanzer (Box, Dicke mm, Normale).
var plate := AABB(Vector3(-0.27, 0.1, 1.62), Vector3(0.54, 0.95, 0.04))
var plate_normal := Vector3(0, 0, 1)
## Grenzen der Flügelabschnitte (|x|): Wurzel bis ROOT_END, Außenflügel bis OUTER_END, Spitze.
const ROOT_END := 2.9
const OUTER_END := 4.65
## Hinterkante der Klappe/des Querruders (z lokal ab hier = Ruderfläche).
const FLAP_Z := 0.74
const AILERON_Z := 0.66


func idx(id: StringName) -> int:
	return part_index.get(id, -1)


func children_of(p: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in parts.size():
		if parts[i].parent == p:
			out.append(i)
	return out


## Teil p und alle Nachfahren (Abtrennkaskade).
func subtree(p: int) -> PackedInt32Array:
	var out := PackedInt32Array([p])
	var k := 0
	while k < out.size():
		out.append_array(children_of(out[k]))
		k += 1
	return out


static func build(d: Resource, prof: DamageProfile) -> DamageLayout:
	var L := DamageLayout.new()
	var surfaces = d.get("surfaces") if d != null else null
	var surf_idx := {}
	if surfaces is Array:
		for i in surfaces.size():
			surf_idx[String(surfaces[i].name)] = i
	var s := func(nm: String) -> int: return surf_idx.get(nm, -1)
	# Rumpf
	L._add(&"fus_front", Z.ENGINE, -1, Mat.METAL, 6.0, prof.spar_hp_fuselage, 0.0, Vector3(0, 0, -1.8), [], [&"fuselage"])
	L._add(&"fus_mid", Z.COCKPIT, -1, Mat.METAL, 7.0, prof.spar_hp_fuselage, 0.0, Vector3(0, 0.2, 0.9), [], [&"fuselage"])
	L._add(&"fus_rear", Z.TAIL, -1, prof.fuselage_rear_material, 8.0, prof.spar_hp_fus_rear, 60.0, Vector3(0, 0.1, 4.2), [], [])
	L._add(&"canopy", Z.COCKPIT, L.idx(&"fus_mid"), Mat.GLASS, 2.0, 30.0, 15.0, Vector3(0, 0.95, 0.9), [], [&"canopy"])
	L.parts[L.idx(&"fus_mid")].spar_hit_share = 0.1
	L.parts[L.idx(&"fus_mid")].detachable = false
	L.parts[L.idx(&"fus_front")].detachable = false
	L.parts[L.idx(&"fus_front")].spar_hit_share = 0.05
	L.parts[L.idx(&"fus_rear")].spar_hit_share = 0.25
	# Flügel je Seite (links = −X, Spiel)
	for side in ["L", "R"]:
		var sg := -1.0 if side == "L" else 1.0
		var wz: int = Z.WING_L if side == "L" else Z.WING_R
		var root := L._add(StringName("wing_root_" + side), wz, -1, Mat.METAL, 9.0, prof.spar_hp_wing_root, 95.0,
				Vector3(sg * 1.7, -0.15, 0.1), [[s.call("wing_%s_root" % side), 1.0], [s.call("wing_%s_mid" % side), 0.5]],
				[StringName("wing_" + side)])
		var outer := L._add(StringName("wing_outer_" + side), wz, root, Mat.METAL, 5.4, prof.spar_hp_wing_outer, 45.0,
				Vector3(sg * 3.75, -0.03, 0.05), [[s.call("wing_%s_mid" % side), 0.5], [s.call("wing_%s_tip" % side), 0.59]],
				[StringName("wing_outer_" + side)])
		var tip := L._add(StringName("wingtip_" + side), wz, outer, Mat.METAL, 1.6, prof.spar_hp_wingtip, 12.0,
				Vector3(sg * 5.0, 0.15, 0.05), [[s.call("wing_%s_tip" % side), 0.41]], [StringName("wing_tip_" + side)])
		var ail := L._add(StringName("aileron_" + side), wz, outer, prof.control_surface_material, 1.6, prof.spar_hp_control, 8.0,
				Vector3(sg * 3.9, 0.0, 0.85), [[s.call("wing_%s_tip" % side), 1.0]], [StringName("aileron_" + side)])
		var flap := L._add(StringName("flap_" + side), wz, root, Mat.METAL, 1.8, prof.spar_hp_control, 8.0,
				Vector3(sg * 1.7, -0.25, 1.05), [], [StringName("flap_" + side)])
		L.parts[ail].is_control = true
		for p in [root, outer, tip]:
			L.parts[p].load_bearing = true
		# Hauptholm bei ≈ 30 % Profiltiefe (z ≈ −0,2), Profildicke ±0,2 m
		L.parts[root].spar_box = _span_box(sg, 0.55, ROOT_END, -0.32, 0.14, -0.35, 0.15)
		L.parts[outer].spar_box = _span_box(sg, ROOT_END, OUTER_END, -0.27, 0.12, -0.2, 0.2)
		L.parts[tip].spar_box = _span_box(sg, OUTER_END, 5.4, -0.22, 0.1, -0.05, 0.3)
		L.parts[ail].spar_hit_share = 0.3
		L.parts[flap].spar_hit_share = 0.3
	# Leitwerk
	var rear := L.idx(&"fus_rear")
	for side in ["L", "R"]:
		var sg := -1.0 if side == "L" else 1.0
		var st := L._add(StringName("stab_" + side), Z.TAIL, rear, Mat.METAL, 1.8, prof.spar_hp_stab, 9.0,
				Vector3(sg * 0.95, 0.14, 5.4), [[s.call("htail_" + side), 1.0]], [StringName("stab_" + side)])
		var el := L._add(StringName("elevator_" + side), Z.TAIL, st, prof.control_surface_material, 0.9, prof.spar_hp_control, 4.0,
				Vector3(sg * 0.95, 0.2, 5.85), [[s.call("htail_" + side), 1.0]], [StringName("elevator_" + side)])
		L.parts[el].is_control = true
		L.parts[st].load_bearing = true
		L.parts[st].spar_hit_share = 0.35
		L.parts[el].spar_hit_share = 0.3
	var fin := L._add(&"fin", Z.TAIL, rear, Mat.METAL, 1.4, prof.spar_hp_stab, 8.0, Vector3(0, 0.75, 5.4),
			[[s.call("vtail"), 1.0]], [&"fin"])
	var rud := L._add(&"rudder", Z.TAIL, fin, prof.control_surface_material, 1.0, prof.spar_hp_control, 5.0,
			Vector3(0, 0.75, 5.95), [[s.call("vtail"), 1.0]], [&"rudder"])
	L.parts[rud].is_control = true
	L.parts[fin].spar_hit_share = 0.35
	L.parts[rud].spar_hit_share = 0.3
	# Systeme
	var S := Sys
	L._sys(S.ENGINE, AABB(Vector3(-0.28, -0.27, -2.5), Vector3(0.56, 0.64, 1.3)), 0.0, prof.absorb_engine_mm, L.idx(&"fus_front"))
	L._sys(S.RADIATOR, AABB(Vector3(-0.3, -0.42, -1.6), Vector3(0.6, 0.22, 0.7)), prof.radiator_hp, 2.0, L.idx(&"fus_front"))
	L._sys(S.OIL, AABB(Vector3(-0.2, 0.2, -1.2), Vector3(0.4, 0.24, 0.26)), prof.oil_hp, 2.0, L.idx(&"fus_front"))
	L._sys(S.PILOT, AABB(Vector3(-0.27, 0.05, 0.9), Vector3(0.54, 0.95, 0.7)), 0.0, 3.0, L.idx(&"fus_mid"))
	L._sys(S.FUEL_L, AABB(Vector3(-1.65, -0.34, -0.4), Vector3(1.0, 0.24, 0.9)), 0.0, 6.0, L.idx(&"wing_root_L"))
	L._sys(S.FUEL_R, AABB(Vector3(0.65, -0.34, -0.4), Vector3(1.0, 0.24, 0.9)), 0.0, 6.0, L.idx(&"wing_root_R"))
	L._sys(S.CABLE_PITCH, AABB(Vector3(-0.14, -0.04, 1.7), Vector3(0.1, 0.1, 3.5)), prof.cable_hp, 0.0, rear)
	L._sys(S.CABLE_YAW, AABB(Vector3(0.04, -0.04, 1.7), Vector3(0.1, 0.1, 3.5)), prof.cable_hp, 0.0, rear)
	L._sys(S.CABLE_ROLL_L, AABB(Vector3(-3.4, -0.14, 0.48), Vector3(2.8, 0.07, 0.1)), prof.cable_hp, 0.0, L.idx(&"wing_root_L"))
	L._sys(S.CABLE_ROLL_R, AABB(Vector3(0.6, -0.14, 0.48), Vector3(2.8, 0.07, 0.1)), prof.cable_hp, 0.0, L.idx(&"wing_root_R"))
	L._sys(S.GEAR_L, AABB(Vector3(-2.15, -0.32, -0.3), Vector3(0.6, 0.2, 0.5)), prof.gear_hp, 4.0, L.idx(&"wing_root_L"))
	L._sys(S.GEAR_R, AABB(Vector3(1.55, -0.32, -0.3), Vector3(0.6, 0.2, 0.5)), prof.gear_hp, 4.0, L.idx(&"wing_root_R"))
	L._sys(S.GUN_L, AABB(Vector3(-2.47, -0.14, -0.95), Vector3(0.24, 0.26, 1.3)), prof.gun_hp, 6.0, L.idx(&"wing_root_L"))
	L._sys(S.GUN_R, AABB(Vector3(2.23, -0.14, -0.95), Vector3(0.24, 0.26, 1.3)), prof.gun_hp, 6.0, L.idx(&"wing_root_R"))
	for k in [S.CABLE_PITCH, S.CABLE_YAW, S.CABLE_ROLL_L, S.CABLE_ROLL_R]:
		L.systems[k].blast_vuln = prof.cable_blast_vuln
	return L


static func _span_box(sg: float, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> AABB:
	var xa := minf(sg * x0, sg * x1)
	return AABB(Vector3(xa, y0, z0), Vector3(absf(x1 - x0), y1 - y0, z1 - z0))


func _add(id: StringName, zone: int, parent: int, mat: int, area: float, spar: float, mass: float,
		center: Vector3, surf: Array, nodes: Array) -> int:
	var p := Part.new()
	p.id = id
	p.zone = zone
	p.parent = parent
	p.material = mat
	p.area = area
	p.hole_cap = area * 0.5 * 0.175 * 2.0   # 17,5 % der Fläche je Seite -> Auftrieb −35 %
	p.spar_hp = spar
	p.mass_kg = mass
	p.center = center
	for e in surf:
		if int(e[0]) >= 0:
			p.surfaces.append(e)
	for n in nodes:
		p.rig_nodes.append(String(n))
	part_index[id] = parts.size()
	parts.append(p)
	return parts.size() - 1


func _sys(id: int, box: AABB, hp: float, absorb: float, part: int) -> void:
	var s := SysDef.new()
	s.id = id
	s.box = box
	s.hp = hp
	s.absorb_mm = absorb
	s.part = part
	if systems.size() <= id:
		systems.resize(id + 1)
	systems[id] = s


## Bauteil aus einem Zonen-Treffer (Fassade -> Bauteil). point lokal, filler = Füllbox (×0,4).
func part_for_hit(zone: int, point: Vector3, filler: bool) -> int:
	match zone:
		Z.ENGINE:
			return idx(&"fus_front")
		Z.COCKPIT:
			if not filler and point.y > 0.88:
				return idx(&"canopy")
			return idx(&"fus_mid")
		Z.FUEL_L, Z.FUEL_R:
			return idx(&"wing_root_L" if zone == Z.FUEL_L else &"wing_root_R")
		Z.WING_L, Z.WING_R:
			var sd := "L" if zone == Z.WING_L else "R"
			var ax := absf(point.x)
			if ax < ROOT_END:
				return idx(StringName(("flap_" if point.z > FLAP_Z and ax > 0.6 else "wing_root_") + sd))
			if point.z > AILERON_Z and ax < 4.95:
				return idx(StringName("aileron_" + sd))
			return idx(StringName(("wing_outer_" if ax < OUTER_END else "wingtip_") + sd))
		Z.TAIL:
			if filler:
				return idx(&"fus_rear")
			if point.y < 0.3 and absf(point.x) > 0.1:
				var sd := "L" if point.x < 0.0 else "R"
				return idx(StringName(("elevator_" if point.z > 5.6 else "stab_") + sd))
			if point.y >= 0.3:
				return idx(&"rudder" if point.z > 5.72 else &"fin")
			return idx(&"fus_rear")
	return -1


## Segment p0 -> p1 gegen eine Box: Eintritts-t (0..1) oder −1.
static func seg_box(p0: Vector3, p1: Vector3, b: AABB) -> float:
	return HitboxSet._slab(p0, p1 - p0, b.get_center(), b.size * 0.5)
