class_name Gefechtsstand
extends Node3D
## Gefechtsstand (docs/arbeitsplaetze_konzept.md). M4.9 (PO 25.12.2026): eigener Büro-Anbau hinten an der ersten Halle
## eines Platzes (OfficeAnnex: Tür in der Hallen-Rückwand, niedrige Decke auf Balken, Fenster, Lamberie, Teppich,
## Regale/Aktenschränke, Ofen) – die Halle selbst bleibt ganz frei für Flugzeuge. In der Mitte der Lagetisch
## (PlanningTable im Lagetisch-Modus: Lagebild + große Entscheidungen), ringsum die Arbeitsplätze (Workplace) als Ecken
## an den Wänden: links Schreibstube Nachschub und Auswertung Aufklärung, rechts Flugleitung (Platzleitung) und
## Werkstattbüro, hinten die Einsatztafel der Piloten, Lage-, Forschungs- und Bewaffnungstafel. Steckbrett gleich
## hinter der Tür (Rollenwahl, Partiestart). Wird als Kind des Hallenmodells angelegt (Hallen-lokale Koordinaten,
## Workplaces.*). interactive = false: nur Kulisse (Nation ohne Spieler), ohne Papierkarte und Interaktion.

## M4.9: gleich hinter der Tür rechts, Vorderseite zur Tür (−X) – wer hereinkommt, sieht es; Startplatz davor.
const PEG_POS := Vector3(2.9, 0.0, 10.45)
const PEG_YAW := -PI * 0.5
## Oberkante der Bodenplatte im Hallenmodell (frame, y 0 … 0,06 m).
const HALL_FLOOR_Y := 0.06
## M4.9b: Der Anbau ist für die Rückwand bei z = +9 gebaut (Workplaces.*); die vergrößerte Halle hat sie bei
## AirfieldOps.HANGAR_BACK_Z – der Gefechtsstand-Knoten rückt um diesen Betrag nach hinten.
const HALL_OFFSET_Z := AirfieldOps.HANGAR_BACK_Z - 9.0

var nation_id: int = Nations.BLUE
var interactive := true
## Dienste schon angelegt (create_services) – nur zur Kenntnis für Werkzeuge.
var services_ready := false
var table: PlanningTable
var peg_board: PegBoardVisual
var workplaces := {}
## Hallen-lokale Kollisionsboxen (Mitte, Größe) – Tests prüfen damit den freien Vorderteil der Halle.
var solid_boxes: Array = []
## M4.9: Wandteile des Anbaus (getrennt: stoßen an den Ecken aneinander).
var wall_boxes: Array = []
## M4.8 (Teil B Punkt 6): Lagebesprechung als sichtbare Szene – Tischglocke (Ton) und Stimmkarten der Rollen am
## Tischrand (Rolle, Ja/Nein/Enthaltung, KI oder Spieler; „?“ solange offen). Zähler für Tests.
var council_bell: Node3D = null
var vote_cards: Array = []
var bell_rings := 0
var _council_t := 0.0
var _bell_anim := -1.0
const VOTE_SHOW_S := 30.0


func _ready() -> void:
	name = "Gefechtsstand"
	# Hallenboden: Bodenplatte von hangar.glb (Mesh „frame“) ist 6 cm dick – darauf stehen Dielen und Möbel.
	if get_parent() != null and get_parent().get_node_or_null("concrete_floor") != null:
		position.y = HALL_FLOOR_Y
	if get_parent() != null and get_parent().has_meta("scaled"):
		position.z = HALL_OFFSET_Z         # M4.9b: Rückwand der größeren Halle
	_area()
	if interactive:
		table = PlanningTable.new()
		table.name = "Lagetisch"
		table.nation_id = nation_id
		table.with_model = true
		table.lagetisch = true
		add_child(table)
		table.position = Workplaces.TABLE_POS
		_fit_table_lamp()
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
	peg_board.rotation.y = PEG_YAW     # Vorderseite zur Tür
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
		if interactive and ServerRequests.current != null:
			ServerRequests.current.register_workplace(w)
	if interactive:
		_council_props()
	_boards()
	_ai_figures()
	merged = HallProps.merge_static(self)
	for l: Label3D in find_children("*", "Label3D", true, false):
		if not _under_table(l):
			l.visibility_range_end = 60.0
	for o: OmniLight3D in find_children("*", "OmniLight3D", true, false):
		o.distance_fade_enabled = true
		o.distance_fade_begin = 60.0
		o.distance_fade_length = 20.0


## M4.9 („nichts schwebt“): Die Hängelampe des Lagetischs (PlanningTable3D, Schnur 2 m) hängt im Anbau am Deckenbalken
## über dem Tisch – Schnur auf die Höhe der Balken-Unterkante kürzen; Meta wie HallProps.lamp (Gefechtsstand-lokal).
func _fit_table_lamp() -> void:
	if table == null:
		return
	for l: SpotLight3D in table.find_children("Lamp", "SpotLight3D", true, false):
		var par := l.get_parent() as Node3D
		var beam_l := par.to_local(to_global(Vector3(0, Workplaces.BEAM_Y, Workplaces.TABLE_POS.z))).y if is_inside_tree() \
			else Workplaces.BEAM_Y - Workplaces.TABLE_POS.y
		var top := 0.0
		for mi: MeshInstance3D in par.get_children().filter(func(c): return c is MeshInstance3D):
			var cm := mi.mesh as CylinderMesh
			if cm != null and is_equal_approx(cm.top_radius, 0.004) and cm.height > 1.5:
				var shade_top := mi.position.y - cm.height * 0.5
				cm.height = maxf(beam_l - shade_top, 0.05)
				mi.position.y = shade_top + cm.height * 0.5
				top = shade_top + cm.height
		var ay := Workplaces.BEAM_Y
		l.set_meta("mount", &"decke")
		l.set_meta("anchor_y", ay)
		l.set_meta("cable_top", to_local(par.to_global(Vector3(0, top, 0))).y if is_inside_tree() and top > 0.0 else ay)


## Anzahl zusammengefasster Requisiten-Kästen (Leistung, Tests).
var merged := 0


func _under_table(n: Node) -> bool:
	while n != null and n != self:
		if n is PlanningTable:
			return true
		n = n.get_parent()
	return false


func _council_props() -> void:
	var top := Workplaces.TABLE_POS.y + PlanningTable3D.TOP_Y
	council_bell = Node3D.new()
	council_bell.name = "Tischglocke"
	add_child(council_bell)
	council_bell.position = Vector3(Workplaces.TABLE_POS.x + 1.02, top, Workplaces.TABLE_POS.z - 0.6)
	var brass := HallProps.mat("messing", Color(0.78, 0.60, 0.26), 0.35, 0.9)
	var dome := HallProps.cyl(council_bell, 0.025, 0.06, 0.07, brass, Vector3(0, 0.035, 0))
	dome.set_meta("keep", true)
	var handle := HallProps.cyl(council_bell, 0.01, 0.012, 0.08, HallProps.wood("griff", Color(0.30, 0.18, 0.09), 2.0), Vector3(0, 0.11, 0))
	handle.set_meta("keep", true)
	var row := Node3D.new()
	row.name = "Stimmkarten"
	add_child(row)
	row.position = Vector3(Workplaces.TABLE_POS.x - 0.62, top + 0.002, Workplaces.TABLE_POS.z - 0.66)
	for i in Council.VOTERS.size():
		var c := Node3D.new()
		c.name = "Karte_%d" % i
		row.add_child(c)
		c.position = Vector3(i * 0.26, 0, 0)
		c.rotation.y = deg_to_rad(-3.0 + 2.0 * i)
		var card := HallProps.box(c, Vector3(0.2, 0.003, 0.13), HallProps.mat("stimmkarte", Color(0.95, 0.93, 0.86), 0.9), Vector3.ZERO)
		card.set_meta("keep", true)
		var l := HallProps.label(c, "", Vector3(0, 0.003, 0), 0.0016, 40, Color(0.15, 0.10, 0.06), 0, Vector3(-PI * 0.5, PI, 0))
		l.name = "Text"
		l.double_sided = true
		c.visible = false
		vote_cards.append(c)


func _process(dt: float) -> void:
	if not interactive:
		return
	var co := Council.current
	if co != null and not co.called.is_connected(_on_council_called):
		co.called.connect(_on_council_called)
	if _bell_anim >= 0.0 and council_bell != null:
		_bell_anim += dt
		council_bell.rotation.z = sin(_bell_anim * 26.0) * 0.35 * clampf(1.0 - _bell_anim / 1.3, 0.0, 1.0)
		council_bell.position.y = Workplaces.TABLE_POS.y + PlanningTable3D.TOP_Y + 0.05 * clampf(1.0 - _bell_anim / 1.3, 0.0, 1.0)
		if _bell_anim > 1.3:
			_bell_anim = -1.0
	_fig_t += dt
	if _fig_t >= (0.2 if crew_figures != null else 1.0):
		_fig_t = 0.0
		update_figures()
	_council_t += dt
	if _council_t >= 0.5:
		_council_t = 0.0
		update_vote_cards()


func _on_council_called(nation: int, _sid: int) -> void:
	if nation == nation_id:
		ring_council_bell()


## Tischglocke läuten (synthetisierter Messington, SynthBells) – ruft zur Lagebesprechung.
func ring_council_bell() -> void:
	bell_rings += 1
	_bell_anim = 0.0
	SynthBells.register()
	var sd := SoundDirector.instance
	if sd != null and is_instance_valid(sd) and council_bell != null and council_bell.is_inside_tree():
		sd.play_3d("council_bell", council_bell.global_position, "Umgebung", 4.0, 1.0, 25.0)


## Stimmkarten: offene Abstimmung (fehlende Stimme „?“) bzw. die letzte entschiedene VOTE_SHOW_S lang.
func update_vote_cards() -> void:
	var co := Council.current
	var s: Council.Session = co.session(nation_id) if co != null else null
	if s == null and co != null:
		var last := co.last_decided(nation_id)
		if last != null and SimClock.now_s() - last.opened_s <= Council.DEADLINE_S + VOTE_SHOW_S:
			s = last
	for i in vote_cards.size():
		var c: Node3D = vote_cards[i]
		c.visible = s != null
		if s == null:
			continue
		var role: int = Council.VOTERS[i]
		var v: Dictionary = s.votes.get(role, {})
		var choice := String(v.get("choice", "?")).to_upper() if not v.is_empty() else "?"
		var who := "" if v.is_empty() else ("KI" if bool(v.get("ai", false)) else ServerRequests.name_of(int(v.get("peer", 0))))
		var l := c.get_node("Text") as Label3D
		l.text = "%s\n%s\n%s" % [RoleService.ROLE_NAMES[role], choice, who]
		l.modulate = Color(0.10, 0.35, 0.12) if choice == "JA" else (Color(0.60, 0.10, 0.08) if choice == "NEIN" else Color(0.15, 0.10, 0.06))


## Text der Stimmkarte i (Tests).
func vote_card_text(i: int) -> String:
	return (vote_cards[i].get_node("Text") as Label3D).text if i < vote_cards.size() and (vote_cards[i] as Node3D).visible else ""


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
## steckt), Laufzettel, M4.9 ArmsWishes (Bewaffnungswünsche); Aufklärung wird am Steckbrett übernehmbar.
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
	if ServerRequests.current == null:      # M4.8: Transport Oberfläche → Server (Mehrspieler-Vorbereitung)
		parent.add_child(ServerRequests.new())
	var hf := RadioIntercept.new()          # M4.8: Horchfunk der Auswertung
	hf.name = "Horchfunk"
	parent.add_child(hf)
	hf.setup(clock)
	if rs != null and not rs.extra_human_roles.has(RoleService.Role.RECON):
		rs.extra_human_roles.append(RoleService.Role.RECON)
	var aw := ArmsWishes.new()               # M4.9: Bewaffnungs-Wunschliste (Tafel im Anbau, Blatt am Werkstattbüro)
	parent.add_child(aw)
	aw.setup(clock)
	return {council = co, pins = pins, slips = lz, intercept = hf, wishes = aw}


# --- Bereich ------------------------------------------------------------------------------------------------------

func _solid(center: Vector3, size: Vector3, wall := false) -> void:
	if wall:
		wall_boxes.append([center, size])
	else:
		solid_boxes.append([center, size])
	# Grafik „Ambient Occlusion“: Möbel im Anbau stehen auf einem weichen Fleck (nicht Wände)
	if not wall and center.z > Workplaces.AREA_Z.x and size.y < 2.1 and maxf(size.x, size.z) < 3.5:
		ContactShadow.blob(self, Vector2(size.x + 0.45, size.z + 0.45), Vector3(center.x, 0.056, center.z), 0.5)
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
	OfficeAnnex.build(self, _solid)
	var hall := get_parent() as Node3D
	if hall != null:
		OfficeAnnex.open_back_wall(hall)
		if hall.is_inside_tree() and hall.get_parent() is AirfieldOps:
			# Wegsuche: der Anbau ist ein Gebäude hinter der Halle
			GroundNav.register_static(hall, Vector3(0, 0, (Workplaces.AREA_Z.x + Workplaces.AREA_Z.y) * 0.5 + 0.1 + position.z),
				Vector2(Workplaces.AREA_X + 0.3, (Workplaces.AREA_Z.y - Workplaces.AREA_Z.x) * 0.5 + 0.3))
	# Pulte (Kollision): je Arbeitsplatz eine Box (Workplace legt sie selbst an) – hier nur für die Tests vermerkt
	for p in Workplaces.DESKS:
		var c: Vector3 = Workplaces.DESK_POS[p]
		var size := Vector3(1.0, 1.0, 1.8) if p != Workplaces.PILOTS else Vector3(3.2, 1.0, 1.0)
		solid_boxes.append([c + Vector3(0, 0.5, 0), size])
		ContactShadow.blob(self, Vector2(size.x + 0.4, size.z + 0.4), Vector3(c.x, 0.056, c.z), 0.45)   # Grafik „AO“


## Wandtafeln an der Rückwand: Lage (Kulisse), Forschung und Bewaffnung (M4.9, ResearchBoard/ArmsBoard).
var research_board: ResearchBoard = null
var arms_board: ArmsBoard = null


func _boards() -> void:
	var z := Workplaces.AREA_Z.y - 0.06
	var lb := HallProps.board(self, Workplaces.BOARD_LAGE.y, 1.2, Color(0.14, 0.20, 0.17), "LAGE", Vector3(Workplaces.BOARD_LAGE.x, 1.75, z), PI)
	HallProps.chalk_grid(lb, Workplaces.BOARD_LAGE.y, 1.2, 3, 4)
	HallProps.board_cleats(lb, Workplaces.BOARD_LAGE.y, 1.2, 0.04)
	research_board = ResearchBoard.new()
	research_board.nation_id = nation_id
	add_child(research_board)
	research_board.position = Vector3(Workplaces.BOARD_RESEARCH.x, 0.0, z)
	research_board.rotation.y = PI
	arms_board = ArmsBoard.new()
	arms_board.nation_id = nation_id
	arms_board.interactive = interactive
	add_child(arms_board)
	arms_board.position = Vector3(Workplaces.BOARD_ARMS.x, 0.0, z)
	arms_board.rotation.y = PI
	HallProps.wall_lamp(self, Vector3((Workplaces.BOARD_RESEARCH.x + Workplaces.BOARD_ARMS.x) * 0.5, 2.62, z - 0.02), PI, 1.6)


## KI-Figuren an den Pulten, deren Rolle die KI hält (sitzen auf dem Stuhl, arbeiten). Aktualisiert je Sekunde.
var figures := {}
var _fig_t := 0.0
## KI-Mitspieler (docs/ki_mitspieler_plan.md): Personen im Anbau (gehen, sitzen, sprechen) – gesetzt von der Partie.
var crew_figures: CrewFigures = null


func _ai_figures() -> void:
	for p in Workplaces.DESKS:
		if p == Workplaces.PILOTS:
			continue
		var f := DeskFigure.new()
		f.name = "Figur_%s" % p
		f.place = p
		f.role = Workplaces.role_of(p)
		f.nation_id = nation_id
		var w: Workplace = workplaces[p]
		w.add_child(f)
		f.position = Vector3(0, 0, 0.72)
		f.rotation.y = 0.0
		figures[p] = f
	update_figures()


## Figur sichtbar, wenn die KI die Rolle des Pultes hält (Kulisse: immer).
func update_figures() -> void:
	var rs := RoleService.current
	for p in figures:
		var f: Node3D = figures[p]
		var role := Workplaces.role_of(p)
		var ai := not interactive or rs == null or rs.occupant(nation_id, role) == 0
		var w: Workplace = workplaces.get(p, null)
		# KI-Mitspieler: sitzt die Person (Inhaber oder Vertreter) sichtbar am Pult? (CrewFigures, Sim-Uhr führt)
		if crew_figures != null and is_instance_valid(crew_figures):
			ai = crew_figures.desk_occupied(p)
		f.visible = ai and (w == null or not w.is_open())       # wer am Pult arbeitet, sitzt selbst dort


## M4.9: Halle ganz frei (Hallen-lokal): keine Kollisionsbox des Gefechtsstands ragt in die Halle (vor die Rückwand).
func front_is_free() -> bool:
	for sb in solid_boxes:
		var c: Vector3 = sb[0]
		var s: Vector3 = sb[1]
		if c.z - s.z * 0.5 < Workplaces.AREA_Z.x - 0.05:
			return false
	return true


## M4.9 (Tests): Kollisionsboxen überlappen sich nicht (außer Wandteile untereinander an den Ecken). Rückgabe: Paare.
func overlapping_boxes(margin := 0.02) -> Array:
	var out := []
	for i in solid_boxes.size():
		for j in range(i + 1, solid_boxes.size()):
			var a: Array = solid_boxes[i]
			var b: Array = solid_boxes[j]
			var d: Vector3 = (a[0] as Vector3) - (b[0] as Vector3)
			var h: Vector3 = ((a[1] as Vector3) + (b[1] as Vector3)) * 0.5 - Vector3(margin, margin, margin)
			if absf(d.x) < h.x and absf(d.y) < h.y and absf(d.z) < h.z:
				out.append([i, j])
	return out
