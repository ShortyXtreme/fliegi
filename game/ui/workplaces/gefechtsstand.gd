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
		if interactive and ServerRequests.current != null:
			ServerRequests.current.register_workplace(w)
	if interactive:
		_council_props()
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
	if ServerRequests.current == null:      # M4.8: Transport Oberfläche → Server (Mehrspieler-Vorbereitung)
		parent.add_child(ServerRequests.new())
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
