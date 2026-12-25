class_name Gefechtsstand
extends Node3D
## Gefechtsstand in der Halle (docs/arbeitsplaetze_konzept.md, PO-Änderung 21.12.2026): abgegrenzter Bereich im hinteren
## Teil der ersten Halle eines Platzes – Holzboden, Bretterwand mit Durchgang und Regalen, Emaille-Lampen, Schild
## „GEFECHTSSTAND“. In der Mitte der Lagetisch (PlanningTable im Lagetisch-Modus: Lagebild + große Entscheidungen),
## ringsum die Arbeitsplätze (Workplace): links Schreibstube Nachschub und Auswertung Aufklärung, rechts Flugleitung
## (Platzleitung) und Werkstattbüro, hinten die Einsatztafel der Piloten. Steckbrett am Durchgang (Rollenwahl).
## Vorn bleiben ≈ 9,5 m Hallentiefe frei (eine Maschine, Wagen, Personal) – Kollision nur an Wand, Pulten, Brett.
## Wird als Kind des Hallenmodells angelegt (Hallen-lokale Koordinaten, Workplaces.*). interactive = false: nur
## Kulisse (Nation ohne Spieler), ohne Papierkarte und Interaktion.

const PEG_POS := Vector3(2.4, 0.0, 0.5)
const SIGN_Y := 2.35
## Oberkante der Bodenplatte im Hallenmodell (frame, y 0 … 0,06 m).
const HALL_FLOOR_Y := 0.06

var nation_id: int = Nations.BLUE
var interactive := true
## Dienste schon angelegt (create_services) – nur zur Kenntnis für Werkzeuge.
var services_ready := false
var table: PlanningTable
var peg_board: PegBoardVisual
var workplaces := {}
## Hallen-lokale Kollisionsboxen (Mitte, Größe) – Tests prüfen damit den freien Vorderteil der Halle.
var solid_boxes: Array = []


func _ready() -> void:
	name = "Gefechtsstand"
	# Hallenboden: Bodenplatte von hangar.glb (Mesh „frame“) ist 6 cm dick – darauf stehen Dielen und Möbel.
	if get_parent() != null and get_parent().get_node_or_null("concrete_floor") != null:
		position.y = HALL_FLOOR_Y
	_area()
	if interactive:
		table = PlanningTable.new()
		table.name = "Lagetisch"
		table.nation_id = nation_id
		table.with_model = true
		table.lagetisch = true
		add_child(table)
		table.position = Workplaces.TABLE_POS
	else:
		var d := HallProps.desk(self, 2.4, 1.5, 0.94)
		d.position = Vector3(Workplaces.TABLE_POS.x, 0.0, Workplaces.TABLE_POS.z)
		HallProps.box(d, Vector3(1.3, 0.004, 1.3), HallProps.mat("karte", Color(0.88, 0.85, 0.72), 0.9), Vector3(-0.3, 0.945, 0))
	_solid(Vector3(Workplaces.TABLE_POS.x, 0.47, Workplaces.TABLE_POS.z), Vector3(2.4, 0.94, 1.5))
	peg_board = PegBoardVisual.new()
	peg_board.nation_id = nation_id
	peg_board.interactive = interactive
	add_child(peg_board)
	peg_board.position = PEG_POS
	peg_board.rotation.y = PI          # Vorderseite zum Hallentor (−Z)
	for p in Workplaces.DESKS:
		var w := Workplace.new()
		w.place_id = p
		w.nation_id = nation_id
		w.interactive = interactive
		add_child(w)
		var f: Vector3 = Workplaces.DESK_FACING[p]
		w.position = Workplaces.DESK_POS[p]
		w.rotation.y = atan2(-f.x, -f.z)
		workplaces[p] = w
	merged = HallProps.merge_static(self)
	for l: Label3D in find_children("*", "Label3D", true, false):
		if not _under_table(l):
			l.visibility_range_end = 60.0
	for o: OmniLight3D in find_children("*", "OmniLight3D", true, false):
		o.distance_fade_enabled = true
		o.distance_fade_begin = 60.0
		o.distance_fade_length = 20.0


## Anzahl zusammengefasster Requisiten-Kästen (Leistung, Tests).
var merged := 0


func _under_table(n: Node) -> bool:
	while n != null and n != self:
		if n is PlanningTable:
			return true
		n = n.get_parent()
	return false


## M4.7 (L13): Startplatz der Spielerfigur (global): 1,7 m vor dem Steckbrett (Vorderseite), Blick (−Z der Basis) aufs Brett.
func start_spot() -> Transform3D:
	var pb := peg_board as Node3D
	var front := pb.global_transform.basis.z.normalized()
	var pos := pb.to_global(Vector3(0.2, 0.0, 1.7))
	pos.y = pb.global_position.y + 0.05
	return Transform3D(Basis.looking_at(-front, Vector3.UP), pos)


func workplace(place: StringName) -> Workplace:
	return workplaces.get(place, null)


## Dienste des Gefechtsstands anlegen (Server, nach RoleDesk.create): Council (Lagebesprechung), ReconPins (Aufklärung
## steckt), Laufzettel; Aufklärung wird am Steckbrett übernehmbar.
static func create_services(parent: Node, clock: SimClock, rs: RoleService, _bus: RequestBus = null) -> Dictionary:
	var co := Council.new()
	co.name = "Lagebesprechung"
	parent.add_child(co)
	co.setup(rs, clock)
	var pins := ReconPins.new()
	pins.name = "Lagetisch_Nadeln"
	parent.add_child(pins)
	pins.setup(rs, clock)
	var lz := Laufzettel.new()
	lz.name = "Laufzettel"
	parent.add_child(lz)
	lz.setup(clock)
	var hf := RadioIntercept.new()          # M4.8: Horchfunk der Auswertung
	hf.name = "Horchfunk"
	parent.add_child(hf)
	hf.setup(clock)
	if rs != null and not rs.extra_human_roles.has(RoleService.Role.RECON):
		rs.extra_human_roles.append(RoleService.Role.RECON)
	return {council = co, pins = pins, slips = lz, intercept = hf}


# --- Bereich ------------------------------------------------------------------------------------------------------

func _solid(center: Vector3, size: Vector3) -> void:
	solid_boxes.append([center, size])
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = center
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	add_child(b)


func _area() -> void:
	var z0 := Workplaces.AREA_Z.x
	var z1 := Workplaces.AREA_Z.y
	var ax := Workplaces.AREA_X
	var dh := Workplaces.DOOR_HALF
	# Holzboden
	HallProps.box(self, Vector3(ax * 2.0, 0.04, z1 - z0), HallProps.wood("dielen", Color(0.55, 0.40, 0.26), 0.8),
		Vector3(0, 0.02, (z0 + z1) * 0.5))
	# Bretterwand mit Durchgang
	var wall := HallProps.wood("wand", Color(0.50, 0.38, 0.25), 1.2)
	var wall_h := 1.7
	var seg := ax - dh
	for sx in [-1.0, 1.0]:
		var cx: float = sx * (dh + seg * 0.5)
		HallProps.box(self, Vector3(seg, wall_h, 0.08), wall, Vector3(cx, wall_h * 0.5, z0), Vector3.ZERO, true)
		HallProps.box(self, Vector3(seg, 0.06, 0.14), HallProps.wood("leiste", Color(0.38, 0.26, 0.15), 2.0), Vector3(cx, wall_h, z0))
		_solid(Vector3(cx, wall_h * 0.5, z0), Vector3(seg, wall_h, 0.12))
	# Torbalken mit Schild über dem Durchgang
	var post := HallProps.wood("pfosten", Color(0.42, 0.29, 0.17), 2.0)
	for sx in [-dh, dh]:
		HallProps.box(self, Vector3(0.12, SIGN_Y + 0.2, 0.12), post, Vector3(sx, (SIGN_Y + 0.2) * 0.5, z0))
	HallProps.box(self, Vector3(dh * 2.0 + 0.3, 0.32, 0.06), HallProps.wood("schild", Color(0.30, 0.20, 0.11), 2.5), Vector3(0, SIGN_Y, z0 - 0.05))
	HallProps.label(self, "GEFECHTSSTAND", Vector3(0, SIGN_Y, z0 - 0.085), 0.0045, 52, Color(0.95, 0.90, 0.75), 0, Vector3(0, PI, 0))
	# Regale an der Innenseite der Wand
	var i := 0
	for x in [-7.2, -4.6, 4.6, 7.2]:
		HallProps.shelf(self, Vector3(x, 0.04, z0 + 0.3), 0.0, i)
		_solid(Vector3(x, 0.9, z0 + 0.3), Vector3(1.2, 1.8, 0.42))
		i += 1
	# Pulte (Kollision): je Arbeitsplatz eine Box (Workplace legt sie selbst an) – hier nur für die Tests vermerkt
	for p in Workplaces.DESKS:
		var c: Vector3 = Workplaces.DESK_POS[p]
		solid_boxes.append([c + Vector3(0, 0.5, 0), Vector3(1.8, 1.0, 1.8) if p != Workplaces.PILOTS else Vector3(3.2, 1.0, 1.0)])
	# Lampen
	HallProps.lamp(self, Vector3(-8.4, 2.9, 4.75), 1.6, 6.0)
	HallProps.lamp(self, Vector3(8.4, 2.9, 4.75), 1.6, 6.0)
	HallProps.lamp(self, Vector3(-3.6, 3.0, 7.0), 1.2, 5.0)
	# Lagetafel (Kriegskraft) hinten rechts – Kulisse; Zahlen nur am Lagetisch selbst
	var b := HallProps.board(self, 2.2, 1.2, Color(0.14, 0.20, 0.17), "LAGE", Vector3(3.6, 1.75, z1 + 0.05), PI)
	HallProps.chalk_grid(b, 2.2, 1.2, 3, 4)
	HallProps.box(self, Vector3(2.4, 0.04, 0.06), post, Vector3(3.6, 1.05, z1 + 0.05))


## Freier Vorderteil der Halle (Hallen-lokal): keine Kollisionsbox ragt vor die Trennwand.
func front_is_free() -> bool:
	for sb in solid_boxes:
		var c: Vector3 = sb[0]
		var s: Vector3 = sb[1]
		if c.z - s.z * 0.5 < Workplaces.AREA_Z.x - 0.1:
			return false
	return true
