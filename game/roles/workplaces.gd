class_name Workplaces
extends RefCounted
## Gefechtsstand (docs/arbeitsplaetze_konzept.md): Arbeitsplätze der Rollen RUND UM den Lagetisch – seit M4.9 (PO 25.12.)
## im Büro-Anbau hinter der ersten Halle (vorher abgegrenzter Bereich in der Halle). Diese Datei hält nur Daten und Regeln (headless prüfbar):
##  * Orte (Hallen-lokal, Modell hangar.glb: Breite x ±12, Tor vorn bei z = −9, Rückwand z = +9, Anbau dahinter), Rolle je
##    Ort, Titel.
##  * Sichtbarkeitsregel: Jeder Arbeitsplatz zeigt nur die Daten seiner Rolle (CATEGORIES); das Gesamtbild gibt es nur
##    am Lagetisch. lines() baut die Tafel-Zeilen eines Ortes ausschließlich aus erlaubten Kategorien.

const LAGETISCH := &"lagetisch"
const SUPPLY := &"schreibstube"
const RECON := &"auswertung"
const FIELD := &"flugleitung"
const WORKSHOP := &"werkstattbuero"
const PILOTS := &"bereitschaft"
const PLACES: Array[StringName] = [LAGETISCH, SUPPLY, RECON, FIELD, WORKSHOP, PILOTS]
## Arbeitsplätze mit eigener Mappe (ohne Lagetisch).
const DESKS: Array[StringName] = [SUPPLY, RECON, FIELD, WORKSHOP, PILOTS]

const ROLE_OF := {
	&"lagetisch": RoleService.Role.COMMAND, &"schreibstube": RoleService.Role.SUPPLY, &"auswertung": RoleService.Role.RECON,
	&"flugleitung": RoleService.Role.FIELD, &"werkstattbuero": RoleService.Role.WORKSHOP, &"bereitschaft": RoleService.Role.PILOT,
}
const TITLES := {
	&"lagetisch": "Lagetisch", &"schreibstube": "Schreibstube Nachschub", &"auswertung": "Auswertung Aufklärung",
	&"flugleitung": "Flugleitung (Platzleitung)", &"werkstattbuero": "Werkstattbüro", &"bereitschaft": "Bereitschaft – Einsatztafel",
}
const HINTS := {
	&"schreibstube": "Akte: Mindestmarken stellen, Fahrplan ziehen (Fähnchen auf eine Strecke), Lager-Vorrang umstecken. Hier: Kolonnen schützen, Engpässe, Laufzettel.",
	&"auswertung": "Akte: Bilder mit der Lupe prüfen, stecken (erst dann sieht sie der Stab) oder unsichere verwerfen; Horchfunk lesen. Aufklärungsflug per Laufzettel.",
	&"flugleitung": "Akte: Baukarte auf einen Bauplatz ziehen, Schaden anklicken, Flak freigeben/halten, Alarmstart-Glocke. Hier: Bauliste, Behelf, Jäger lenken.",
	&"werkstattbuero": "Ausrüstung je Maschine wählen (Jäger, Jabo leicht/schwer). Akte: Reparaturzeiten, Zeichenbrett (Forschung vorschlagen).",
	&"bereitschaft": "Aufträge, Kopfgelder und Anfragen an die Piloten; Bericht nach der Landung auf Blatt 2.",
}

## M4.9 (PO 25.12.2026): Büro-Anbau HINTER der ersten Halle (eigener Raum, Tür in der Hallen-Rückwand bei z = +9).
## Hallen-lokal: Innenraum x ±AREA_X, z AREA_Z.x (Rückwand der Halle) … AREA_Z.y (Rückwand des Anbaus); Decke CEILING_Y
## über dem Dielenboden. Die Halle selbst bleibt ganz frei (Flugzeuge, Wagen, Personal).
const AREA_Z := Vector2(9.0, 19.3)
const AREA_X := 8.85
## Wandstärke des Anbaus (Außenwände aus Brettern).
const WALL_T := 0.15
## Durchgang in der Hallen-Rückwand (|x| < DOOR_HALF, Höhe DOOR_H) – kurze Wege zwischen Halle und Gefechtsstand.
const DOOR_HALF := 1.1
const DOOR_H := 2.3
## Decke (Unterkante der Bretterdecke) und Deckenbalken (quer, Unterkante BEAM_Y) über dem Anbau-Boden.
const CEILING_Y := 3.0
const BEAM_Y := 2.78
const BEAM_Z: Array[float] = [10.4, 12.4, 14.4, 16.4, 18.4]
## Fenster: [Wand (&"links"/&"rechts"/&"hinten"), Mitte längs der Wand, Breite]; Brüstung FENSTER_Y.x, Sturz FENSTER_Y.y.
## M4.9b: zwei Sprossenfenster in der Hallen-Rückwand („vorn“) – Blick vom Gefechtsstand auf die Maschinen und zurück.
const WINDOWS := [[&"links", 14.3, 1.4], [&"rechts", 14.3, 1.4], [&"hinten", -7.1, 1.2], [&"vorn", -4.3, 2.2], [&"vorn", 4.9, 2.2]]
const WINDOW_Y := Vector2(1.0, 2.1)
## Lagetisch (Mitte des Anbaus), Knoten 1,0 m über dem Boden wie PlanningTable.
const TABLE_POS := Vector3(0.0, 1.0, 14.3)
## Arbeitsplätze als geordnete Ecken an den Wänden (Pult mit dem Rücken zur Wand, Tafel an der Wand): Mitte des Pults
## (Boden) und Blickrichtung des Bedieners (Einheitsvektor waagerecht, zum Pult und zur Wand hin).
const DESK_POS := {
	&"schreibstube": Vector3(-8.23, 0.0, 11.7), &"auswertung": Vector3(-8.23, 0.0, 16.9),
	&"flugleitung": Vector3(8.23, 0.0, 11.7), &"werkstattbuero": Vector3(8.23, 0.0, 16.9),
	&"bereitschaft": Vector3(-3.6, 0.0, 18.78),
}
const DESK_FACING := {
	&"schreibstube": Vector3(-1, 0, 0), &"auswertung": Vector3(-1, 0, 0),
	&"flugleitung": Vector3(1, 0, 0), &"werkstattbuero": Vector3(1, 0, 0),
	&"bereitschaft": Vector3(0, 0, 1),
}
## Wandtafeln an der Rückwand (Mitte x, Breite): Lage, Forschung (M4.9), Bewaffnung/Wunschliste (M4.9).
const BOARD_LAGE := Vector2(0.4, 2.0)
const BOARD_RESEARCH := Vector2(3.1, 2.0)
const BOARD_ARMS := Vector2(6.1, 2.6)

## Datenkategorien (Sichtbarkeitsregel).
const STOCKS := &"stocks"                 ## alle Lager mit Zahlen
const FIELD_STOCKS := &"field_stocks"     ## nur Platz-Lager (Tanklager, Munitionsbunker) mit Zahlen
const CONVOYS := &"convoys"
const FACTORIES := &"factories"           ## Fabriken/Engpässe
const ENEMY := &"enemy"                   ## bestätigte Feindziele (auch ungesteckt)
const PLOTS := &"plots"                   ## Feindverbände in der Luft
const OWN_STRUCTURES := &"own_structures" ## Zustand eigener Anlagen
const BUILD := &"build"                   ## Bauliste
const AIRCRAFT := &"aircraft"             ## eigene Maschinen, Ausrüstung
const FOCUS := &"focus"                   ## Schwerpunkte des Stabs
const WAR_POWER := &"war_power"
const ALL_CATEGORIES: Array[StringName] = [STOCKS, FIELD_STOCKS, CONVOYS, FACTORIES, ENEMY, PLOTS, OWN_STRUCTURES, BUILD,
	AIRCRAFT, FOCUS, WAR_POWER]
const CATEGORIES := {
	&"lagetisch": [&"stocks", &"field_stocks", &"convoys", &"factories", &"enemy", &"plots", &"own_structures", &"build",
		&"aircraft", &"focus", &"war_power"],
	&"schreibstube": [&"stocks", &"field_stocks", &"convoys", &"factories"],
	&"auswertung": [&"enemy", &"plots"],
	&"flugleitung": [&"own_structures", &"build", &"plots"],
	&"werkstattbuero": [&"aircraft", &"field_stocks"],
	&"bereitschaft": [&"focus", &"plots"],
}


static func role_of(place: StringName) -> int:
	return int(ROLE_OF.get(place, -1))


static func place_of(role: int) -> StringName:
	for p in DESKS:
		if role_of(p) == role:
			return p
	return LAGETISCH if role == RoleService.Role.COMMAND else &""


static func title(place: StringName) -> String:
	return String(TITLES.get(place, String(place)))


static func can_see(place: StringName, category: StringName) -> bool:
	return (CATEGORIES.get(place, []) as Array).has(category)


## Liegt ein Hallen-lokaler Punkt im Büro-Anbau?
static func in_area(local: Vector3) -> bool:
	return local.z >= AREA_Z.x - 0.05 and local.z <= AREA_Z.y + 0.3 and absf(local.x) <= AREA_X + 0.3


# --- Tafel-Zeilen je Ort (nur erlaubte Kategorien) -----------------------------------------------------------

static func lines(place: StringName, view: NationView, now_s: float) -> PackedStringArray:
	var out := PackedStringArray()
	if view == null:
		return out
	var cats: Array = CATEGORIES.get(place, [])
	for c in cats:
		if StringName(c) == FIELD_STOCKS and cats.has(STOCKS):
			continue          # Platz-Lager stehen schon in der Lagerliste
		out.append_array(category_lines(StringName(c), view, now_s))
	return out


static func category_lines(cat: StringName, view: NationView, now_s: float) -> PackedStringArray:
	var out := PackedStringArray()
	var ne := view.own()
	match cat:
		STOCKS, FIELD_STOCKS:
			if ne == null:
				return out
			var ids: Array = [&"fuel_store", &"ammo_bunker"] if cat == FIELD_STOCKS else [&"depot", &"fuel_store", &"ammo_bunker", &"flak_store", &"timber_yard"]
			for id in ids:
				var s := ne.first_of(id)
				if s == null:
					continue
				var st: Object = ne.store(s.id)
				var bits := PackedStringArray()
				for g in Goods.CARGO:
					var cap := NationEconomy.capacity_of(st, g)
					if cap > 0.0 and cap < INF:
						bits.append("%s %d/%d %s" % [Goods.display_name(g), roundi(Goods.available(st, g)), roundi(cap), Goods.UNITS.get(g, "")])
				out.append("Lager %s: %s" % [s.def.display_name, ", ".join(bits)])
		CONVOYS:
			var cs := ConvoyService.current
			if cs == null:
				return out
			for c in cs.convoys(view.nation_id):
				if c.state == Convoy.State.IDLE or c.state == Convoy.State.LOST or c.trucks.is_empty():
					continue
				out.append("Kolonne %d unterwegs – Ankunft in %d min%s" % [c.number, ceili(cs.eta(c.id) / 60.0),
					" (hält)" if c.state == Convoy.State.HALT else ""])
			if out.is_empty():
				out.append("Fahrtenbrett: keine Kolonne unterwegs")
		FACTORIES:
			if ne == null:
				return out
			for s in ne.structures:
				if s.def != null and (not s.def.outputs.is_empty() or not s.def.modes.is_empty()):
					out.append("Betrieb %s: %s" % [s.def.display_name, Bottleneck.text(ne.bottleneck(s.id))])
		ENEMY:
			var rp := ReconPins.current
			for r in view.enemy_known():
				var pinned := rp == null or rp.is_pinned(view.nation_id, r.entity_id)
				out.append("Feindziel %s – %s, gesehen vor %d min" % [Knowledge.target_name(r),
					"gesteckt" if pinned else "noch nicht gesteckt", int(r.age_s(now_s) / 60.0)])
			if out.is_empty():
				out.append("Keine bestätigten Feindziele")
		PLOTS:
			for p in view.plots():
				out.append("Luftlage: Feindverband %s, Höhe %s, Kurs %s%s" % [p.count_text(), Plot.ALT_BAND_NAMES[p.alt_band],
					RadioReports.compass(p.heading_deg), " – kreist" if p.circling else ""])
		OWN_STRUCTURES:
			if ne == null:
				return out
			for s in ne.structures:
				if s.state != Structure.State.INTACT and s.def != null:
					out.append("Schaden: %s %s" % [s.def.display_name, "zerstört" if s.state == Structure.State.DESTROYED else "beschädigt"])
			if out.is_empty():
				out.append("Platz: keine Schäden gemeldet")
		BUILD:
			var bs := BuildService.current
			if bs == null:
				return out
			for o in bs.queue_of(view.nation_id):
				out.append("Bauliste: Auftrag %d" % o.id)
		AIRCRAFT:
			if ne == null:
				return out
			var pool := ne.aircraft
			out.append("Maschinen bereit: %d, im Einsatz: %d" % [pool.ready, pool.in_use.size()])
			var ids: Array = pool.in_use.keys()
			ids.sort()
			for aid in ids:
				out.append("Maschine %d im Einsatz" % aid)
		FOCUS:
			if RoleDesk.current == null:
				return out
			var d: RoleDesk.NationDesk = RoleDesk.current.desk(view.nation_id)
			for i in d.focus.size():
				var f: Dictionary = d.focus[i]
				if f.is_empty():
					continue
				var tid := int(f.get("target_id", 0))
				var it := view.intel()
				var nm := Knowledge.target_name(it.record(tid)) if tid != 0 and it != null and it.knows(tid) else "Ort im Planquadrat %s" % TableView.grid_ref(f.get("pos", Vector3.ZERO))
				out.append("Schwerpunkt %d: %s" % [i + 1, nm])
			if out.is_empty():
				out.append("Keine Schwerpunkte befohlen")
		WAR_POWER:
			if ne != null:
				out.append("Kriegskraft %d" % roundi(ne.war_power))
	return out
