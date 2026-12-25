class_name CrewSpots
extends RefCounted
## KI-Mitspieler (docs/ki_mitspieler_plan.md §4.4 Ebene 3, §5): Orte („Smart-Spots“), an denen eine Person sitzt oder
## steht – im Büro-Anbau in Gefechtsstand-lokalen Koordinaten aus Workplaces (unverändert durch die größere Halle von
## M4.9b: dort rückt nur der Gefechtsstand-Knoten). Dazu die Sim-Wegzeit zwischen zwei Orten (deterministisch, ohne
## Wegsuche): Manhattan-Abstand im Anbau ÷ Gehtempo + Hinsetzen/Aufstehen, Maschine/Halle als feste Zeiten.
## Der Wegegraph Halle/Anbau (Paket K2) ersetzt später nur travel_s() durch echte Weglängen.

const WALK_MPS := 1.35
const HURRY_MPS := 2.6
const SIT_S := 2.0
## Weg vom Anbau zur eigenen Maschine (Halle, Vorfeld) bzw. zurück – feste Sim-Zeit bis Paket K2.
const AIRCRAFT_WALK_S := 70.0
## Bereitschaftsrotte (PO F2): wartet an der Maschine – von dort ist der Einstieg kurz.
const STANDBY_BOARD_S := 12.0

## Ortsarten
const DESK := &"desk"          ## Stuhl am Pult (sitzen)
const BENCH := &"bench"        ## Bank vor der Einsatztafel (sitzen)
const BOARD := &"board"        ## vor der Einsatztafel (stehen)
const TABLE := &"table"        ## am Lagetisch (stehen)
const STOVE := &"stove"        ## am Ofen (stehen, Kaffee)
const PEG := &"peg"            ## vor dem Steckbrett (stehen)
const DOOR := &"door"          ## an der Tür innen (stehen)
const ASIDE := &"aside"        ## neben einem Pult stehen (Mensch sitzt dort, Melder bringt Zettel, „Hilf hier“)
const AIRCRAFT := &"aircraft"  ## bei der eigenen Maschine (außerhalb des Anbaus)
const STANDBY := &"standby"    ## Bereitschaft an der Maschine (außerhalb)
const FLIGHT := &"flight"      ## in der Luft

## Plätze am Lagetisch je Posten (Persona.Post): [x, z, Blick (yaw)]. Tisch 2,4 × 1,5 m um Workplaces.TABLE_POS.
const TABLE_SLOTS := [
	[-1.75, 14.3, -PI * 0.5],   # Einsatzleiter (Kopf, Blick +x)
	[-0.6, 13.0, PI],           # Nachschub (Türseite, Blick +z)
	[0.6, 13.0, PI],            # Platzleitung
	[1.75, 14.3, PI * 0.5],     # Werkstatt (Blick −x)
	[-0.6, 15.6, 0.0],          # Aufklärung (Rückseite, Blick −z)
	[0.6, 15.6, 0.0],           # Melder
	[0.0, 15.75, 0.0],          # Piloten (Gäste)
	[1.75, 13.5, PI * 0.5],
]
const BOARD_X := [-1.1, -0.35, 0.4, 1.15]
const BENCH_X := [-0.8, 0.0, 0.8]
const STOVE_SLOTS := [[-6.5, 17.6, PI], [-5.5, 17.6, PI]]


static func desk_spot(place: StringName) -> StringName:
	return StringName("%s:%s" % [DESK, place])


static func kind_of(spot: StringName) -> StringName:
	var s := String(spot)
	var i := s.find(":")
	return StringName(s.substr(0, i)) if i >= 0 else spot


static func arg_of(spot: StringName) -> String:
	var s := String(spot)
	var i := s.find(":")
	return s.substr(i + 1) if i >= 0 else ""


static func is_seated(spot: StringName) -> bool:
	var k := kind_of(spot)
	return k == DESK or k == BENCH


## Liegt der Ort im Anbau (Figur sichtbar im Gefechtsstand)?
static func in_annex(spot: StringName) -> bool:
	var k := kind_of(spot)
	return k == DESK or k == BENCH or k == BOARD or k == TABLE or k == STOVE or k == PEG or k == DOOR or k == ASIDE


static func _yaw_of(f: Vector3) -> float:
	return atan2(-f.x, -f.z)


## Lage im Gefechtsstand (lokal): Fußpunkt, Blick nach −Z der Basis. Orte außerhalb des Anbaus: Tür (Ersatz).
static func transform_of(spot: StringName) -> Transform3D:
	var k := kind_of(spot)
	var a := arg_of(spot)
	var pos := Vector3(0, 0, 9.7)
	var yaw := 0.0
	match k:
		DESK:
			var place := StringName(a)
			if Workplaces.DESK_POS.has(place):
				yaw = _yaw_of(Workplaces.DESK_FACING[place])
				pos = Workplaces.DESK_POS[place] + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.72)
		BENCH:
			var dp: Vector3 = Workplaces.DESK_POS[Workplaces.PILOTS]
			yaw = _yaw_of(Workplaces.DESK_FACING[Workplaces.PILOTS])
			var i := clampi(int(a), 0, BENCH_X.size() - 1)
			pos = dp + Basis(Vector3.UP, yaw) * Vector3(-float(BENCH_X[i]), 0, 1.6)
		BOARD:
			var dp: Vector3 = Workplaces.DESK_POS[Workplaces.PILOTS]
			var i := clampi(int(a), 0, BOARD_X.size() - 1)
			pos = Vector3(dp.x + float(BOARD_X[i]), 0, dp.z - 0.95)
			yaw = PI
		TABLE:
			var i := clampi(int(a), 0, TABLE_SLOTS.size() - 1)
			var s: Array = TABLE_SLOTS[i]
			pos = Vector3(float(s[0]), 0, float(s[1]))
			yaw = float(s[2])
		STOVE:
			var i := clampi(int(a), 0, STOVE_SLOTS.size() - 1)
			var s: Array = STOVE_SLOTS[i]
			pos = Vector3(float(s[0]), 0, float(s[1]))
			yaw = float(s[2])
		PEG:
			pos = Vector3(Gefechtsstand.PEG_POS.x - 0.9, 0, Gefechtsstand.PEG_POS.z)
			yaw = -PI * 0.5
		DOOR:
			pos = Vector3(0, 0, Workplaces.AREA_Z.x + 0.7)
			yaw = PI
		ASIDE:
			var place := StringName(a)
			if Workplaces.DESK_POS.has(place):
				yaw = _yaw_of(Workplaces.DESK_FACING[place])
				# seitlich hinter dem Stuhl, zum Pult gedreht
				pos = Workplaces.DESK_POS[place] + Basis(Vector3.UP, yaw) * Vector3(0.85, 0, 1.0)
				yaw += 0.5
	return Transform3D(Basis(Vector3.UP, yaw), pos)


## Sim-Wegzeit (s) von a nach b (deterministisch). hurry = eilig (Glocke, Alarm).
static func travel_s(a: StringName, b: StringName, hurry := false) -> float:
	if a == b:
		return 0.0
	var mps := HURRY_MPS if hurry else WALK_MPS
	var t := 0.0
	var ka := kind_of(a)
	var kb := kind_of(b)
	if is_seated(a):
		t += SIT_S * 0.5
	if is_seated(b):
		t += SIT_S
	if ka == FLIGHT or kb == FLIGHT:
		return t
	var out_a := not in_annex(a) and a != &""
	var out_b := not in_annex(b)
	if out_a and out_b:
		if (ka == STANDBY and kb == AIRCRAFT) or (ka == AIRCRAFT and kb == STANDBY):
			return t + 5.0
		return t + 20.0
	if out_a or out_b:
		var inner := b if out_a else a
		var pin := transform_of(inner).origin if inner != &"" else transform_of(DOOR).origin
		var pd := transform_of(DOOR).origin
		t += (absf(pin.x - pd.x) + absf(pin.z - pd.z)) / mps
		return t + AIRCRAFT_WALK_S * (WALK_MPS / mps)
	var pa := transform_of(a).origin if a != &"" else transform_of(DOOR).origin
	var pb := transform_of(b).origin
	return t + (absf(pa.x - pb.x) + absf(pa.z - pb.z)) / mps
