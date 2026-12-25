class_name ArmsWishes
extends Node
## M4.9 (PO-Zusatzauftrag 25.12.2026): Bewaffnungs-Wunschliste im Büro-Anbau. Jeder Pilot (Mensch) heftet an der
## Bewaffnungstafel einen Zettel an, welche Bewaffnung er für seine Maschine gern hätte (Flügelwaffe und/oder Bomben).
## Die Rolle Werkstatt & Bodenpersonal (m4_vertrag §3.5/§3.9: SET_LOADOUT {aircraft_id, loadout, gun} gehört der
## Werkstatt) sieht die Wünsche am Werkstattbüro (Betriebsakte, Blatt „Wünsche“) und bestätigt, ändert (anderer Satz)
## oder lehnt ab (Grund: Lager/Forschung). Hält die KI die Werkstatt, entscheidet sie nach Forschung und Lager.
## Bestätigt/geändert → OrdnancePlanner.set_order (wie SET_LOADOUT): wirksam bei der nächsten Abfertigung am
## Abstellplatz (Aufmunitionieren/Bomben einhängen); Rückmeldung an den Piloten (Signal reported → Meldungsfeld/Funk).
## Server-autoritativ; die Oberfläche fragt über ServerRequests.arms_wish/arms_decide (Mehrspieler: RPC).

signal changed(nation: int)
## Rückmeldung an den Piloten: peer, Text.
signal reported(nation: int, peer: int, text: String)

static var current: ArmsWishes = null

enum State { OPEN, CONFIRMED, CHANGED, REJECTED, APPLIED }
const STATE_NAMES := ["offen", "bestätigt", "geändert", "abgelehnt", "eingerüstet"]
const CONFIRM := &"bestaetigen"
const CHANGE := &"aendern"
const REJECT := &"ablehnen"
## KI-Werkstatt entscheidet nach dieser Zeit (s Spielzeit), damit der Zettel kurz sichtbar hängt.
const AI_DELAY_S := 8.0
## Flügelwaffe -> Forschungsknoten (für „in Forschung“); MG FF/M hat noch keinen Knoten (gesperrt).
const GUN_NODE := {&"hmg_127": &"weapon_127", &"mgff_20": &"weapon_20"}
## Bomben je Ausrüstung (Lagerprüfung): [Typ, Anzahl].
const BOMBS := {StoresState.Loadout.JABO_LIGHT: [&"bomb50", 2], StoresState.Loadout.JABO_HEAVY: [&"bomb250", 1]}
## Spalten der Tafel: [Schlüssel, Art (&"gun"/&"load"), Wert].
const COLUMNS := [[&"mg_t1", &"gun"], [&"hmg_127", &"gun"], [&"mgff_20", &"gun"], [&"mgff_m_20", &"gun"],
	[&"fighter", &"load"], [&"jabo_light", &"load"], [&"jabo_heavy", &"load"]]
const LOAD_OF := {&"fighter": StoresState.Loadout.FIGHTER, &"jabo_light": StoresState.Loadout.JABO_LIGHT,
	&"jabo_heavy": StoresState.Loadout.JABO_HEAVY}
const COLUMN_TITLES := {&"mg_t1": "MG 7,92", &"hmg_127": "sMG 12,7", &"mgff_20": "2 cm MG FF", &"mgff_m_20": "2 cm MG FF/M",
	&"fighter": "ohne Bomben", &"jabo_light": "2 × 50 kg", &"jabo_heavy": "1 × 250 kg"}

## aircraft_id -> Wunsch {nation, peer, aircraft_id, gun, loadout, state, reason, gun_out, loadout_out, t, by}
var wishes := {}
var clock: SimClock = null
## Abfrage der Maschine eines Peers (Tests/Partie): func(nation, peer) -> int (entity_id, 0 = keine).
var aircraft_of: Callable = Callable()
## Lagerabfrage (Tests): func(nation, type) -> int verfügbare Stück. Leer = Bunker des Platzes.
var stock_of: Callable = Callable()


func _enter_tree() -> void:
	current = self
	name = "Wunschliste"


func _exit_tree() -> void:
	if current == self:
		current = null


func setup(c: SimClock) -> void:
	clock = c


func _now() -> float:
	return SimClock.now_s()


# --- Spieler: Wunsch anheften -----------------------------------------------------------------------------------

## Pilot peer wünscht für seine Maschine: key = Spalte der Tafel (Waffe oder Ausrüstung). Ein zweiter Zettel ergänzt
## den ersten (Waffe und Bomben zusammen). Rückgabe RoleService.Result.
func wish(peer: int, nation: int, key: StringName) -> int:
	if not Authority.is_server():
		return RoleService.Result.NOT_SERVER
	var col := column(key)
	if col.is_empty() or peer <= 0:
		return RoleService.Result.INVALID
	var aid := _aircraft(nation, peer)
	if aid <= 0:
		return RoleService.Result.NOT_ALLOWED
	var w: Dictionary = wishes.get(aid, {})
	if w.is_empty() or int(w.state) in [State.APPLIED, State.REJECTED]:
		w = {nation = nation, peer = peer, aircraft_id = aid, gun = &"", loadout = -1, state = State.OPEN, reason = "",
			gun_out = &"", loadout_out = -1, by = ""}
	if col[1] == &"gun":
		w.gun = key
	else:
		w.loadout = int(LOAD_OF[key])
	w.state = State.OPEN
	w.reason = ""
	w.t = _now()
	wishes[aid] = w
	reported.emit(nation, peer, report_text(w))
	changed.emit(nation)
	return RoleService.Result.OK


## Werkstatt (Rolleninhaber) entscheidet: CONFIRM, CHANGE (gun/loadout aus cmd), REJECT (reason).
func decide(peer: int, nation: int, aircraft_id: int, choice: StringName, cmd: Dictionary = {}) -> int:
	if not Authority.is_server():
		return RoleService.Result.NOT_SERVER
	var rs := RoleService.current
	if rs == null or rs.occupant(nation, RoleService.Role.WORKSHOP) != peer or peer <= 0:
		return RoleService.Result.NOT_OCCUPANT
	return _decide(nation, aircraft_id, choice, cmd, ServerRequests.name_of(peer))


func _decide(nation: int, aircraft_id: int, choice: StringName, cmd: Dictionary, by: String) -> int:
	var w: Dictionary = wishes.get(aircraft_id, {})
	if w.is_empty() or int(w.nation) != nation or int(w.state) != State.OPEN:
		return RoleService.Result.INVALID
	var gun: StringName = w.gun
	var lo: int = w.loadout
	match choice:
		REJECT:
			w.state = State.REJECTED
			w.reason = String(cmd.get("reason", "abgelehnt"))
		CONFIRM, CHANGE:
			if choice == CHANGE:
				gun = StringName(cmd.get("gun", gun))
				lo = int(cmd.get("loadout", lo))
			var why := blocker(nation, gun, lo)
			if why != "":
				return RoleService.Result.NOT_ALLOWED
			w.state = State.CONFIRMED if choice == CONFIRM else State.CHANGED
			w.gun_out = gun
			w.loadout_out = lo
			var op := OrdnancePlanner.current
			if op != null:
				var cur := op.order_of(aircraft_id)
				var load_v := lo if lo >= 0 else int(cur.get("loadout", StoresState.Loadout.FIGHTER))
				op.set_order(nation, aircraft_id, load_v, gun)
		_:
			return RoleService.Result.INVALID
	w.by = by
	wishes[aircraft_id] = w
	reported.emit(nation, int(w.peer), report_text(w))
	changed.emit(nation)
	return RoleService.Result.OK


## Warum geht ein Satz nicht? "" = möglich. Forschung (Flügelwaffe gesperrt) und Lager (Bomben).
func blocker(nation: int, gun: StringName, lo: int) -> String:
	if gun != &"" and not WeaponCatalog.is_available(nation, gun):
		return "noch nicht erforscht"
	if BOMBS.has(lo):
		var b: Array = BOMBS[lo]
		if _stock(nation, b[0]) < int(b[1]):
			return "Lager leer (keine %s-Bomben)" % ("50-kg" if b[0] == &"bomb50" else "250-kg")
	return ""


func report_text(w: Dictionary) -> String:
	var what := wish_text(w.gun_out if int(w.state) in [State.CONFIRMED, State.CHANGED, State.APPLIED] else w.gun,
		int(w.loadout_out) if int(w.state) in [State.CONFIRMED, State.CHANGED, State.APPLIED] else int(w.loadout))
	match int(w.state):
		State.CONFIRMED:
			return "Werkstatt: Wunsch bestätigt – %s (beim nächsten Aufmunitionieren am Abstellplatz)." % what
		State.CHANGED:
			return "Werkstatt: Wunsch geändert – %s (beim nächsten Aufmunitionieren)." % what
		State.REJECTED:
			return "Werkstatt: Wunsch abgelehnt – %s." % String(w.reason)
		State.APPLIED:
			return "Werkstatt: %s eingerüstet." % what
	return "Werkstatt: Wunsch angeheftet – %s." % what


static func wish_text(gun: StringName, lo: int) -> String:
	var bits := PackedStringArray()
	if gun != &"":
		bits.append(String(COLUMN_TITLES.get(gun, gun)))
	if lo >= 0:
		bits.append(StoresState.LOADOUT_NAMES[clampi(lo, 0, 2)] if lo != StoresState.Loadout.FIGHTER else "ohne Bomben")
	return " und ".join(bits) if not bits.is_empty() else "keine Angabe"


static func column(key: StringName) -> Array:
	for c in COLUMNS:
		if c[0] == key:
			return c
	return []


## Status einer Spalte für die Tafel: &"frei", &"in_forschung", &"gesperrt".
static func column_status(nation: int, key: StringName) -> StringName:
	var col := column(key)
	if col.is_empty():
		return &"gesperrt"
	if col[1] == &"load":
		return &"frei"
	if WeaponCatalog.is_available(nation, key):
		return &"frei"
	var nid: StringName = GUN_NODE.get(key, &"")
	var eco := Economy.current
	var ne = eco.nation(nation) if eco != null else null
	if nid != &"" and ne != null and ne.research != null and ne.research.current == nid:
		return &"in_forschung"
	return &"gesperrt"


## Offene und entschiedene Wünsche einer Nation (aufsteigend nach Maschine).
func list(nation: int) -> Array:
	var ids := wishes.keys()
	ids.sort()
	var out := []
	for id in ids:
		if int(wishes[id].nation) == nation:
			out.append(wishes[id])
	return out


# --- Server: KI-Werkstatt und Einrüsten --------------------------------------------------------------------------

func _physics_process(_dt: float) -> void:
	if Authority.is_server():
		tick()


func tick() -> void:
	var now := _now()
	var rs := RoleService.current
	var ids := wishes.keys()
	ids.sort()
	for id in ids:
		var w: Dictionary = wishes[id]
		var st := int(w.state)
		if st == State.OPEN and (rs == null or rs.occupant(int(w.nation), RoleService.Role.WORKSHOP) == 0) \
				and now - float(w.get("t", 0.0)) >= AI_DELAY_S:
			ai_decide(int(w.nation), int(id))
		elif st in [State.CONFIRMED, State.CHANGED] and _applied(w):
			w.state = State.APPLIED
			reported.emit(int(w.nation), int(w.peer), report_text(w))
			changed.emit(int(w.nation))


## KI-Werkstatt: Wunsch erfüllen, wenn Forschung und Lager es erlauben; sonst nächstbesten Satz (geändert) oder ablehnen.
func ai_decide(nation: int, aircraft_id: int) -> int:
	var w: Dictionary = wishes.get(aircraft_id, {})
	if w.is_empty():
		return RoleService.Result.INVALID
	var why := blocker(nation, w.gun, int(w.loadout))
	if why == "":
		return _decide(nation, aircraft_id, CONFIRM, {}, "KI")
	# Waffe fehlt -> beste erforschte, Bomben fehlen -> ohne Bomben; bleibt dann nichts vom Wunsch: ablehnen
	var gun: StringName = w.gun
	var lo := int(w.loadout)
	if gun != &"" and not WeaponCatalog.is_available(nation, gun):
		gun = &""
	if BOMBS.has(lo) and blocker(nation, &"", lo) != "":
		lo = -1
	if gun == &"" and lo < 0:
		return _decide(nation, aircraft_id, REJECT, {reason = why}, "KI")
	var r := _decide(nation, aircraft_id, CHANGE, {gun = gun, loadout = lo}, "KI")
	if r == RoleService.Result.OK:
		wishes[aircraft_id].reason = why
	return r


func _applied(w: Dictionary) -> bool:
	var a := OrdnancePlanner.find_aircraft(int(w.aircraft_id))
	if a == null:
		return false
	var gun: StringName = w.gun_out
	if gun != &"" and a.weapons != null and a.weapons.weapon_of_group() != WeaponCatalog.weapon(gun):
		return false
	var lo := int(w.loadout_out)
	return lo < 0 or OrdnancePlanner.is_loaded(a, lo)


func _aircraft(nation: int, peer: int) -> int:
	if aircraft_of.is_valid():
		return int(aircraft_of.call(nation, peer))
	var eco := Economy.current
	var ne = eco.nation(nation) if eco != null else null
	if ne == null:
		return 0
	var ids: Array = ne.aircraft.in_use.keys()
	ids.sort()
	for id in ids:
		if int(ne.aircraft.in_use[id]) == peer:
			return int(id)
	return 0


func _stock(nation: int, type: StringName) -> int:
	if stock_of.is_valid():
		return int(stock_of.call(nation, type))
	var eco := Economy.current
	var ne = eco.nation(nation) if eco != null else null
	if ne == null:
		return 0
	var ab = ne.first_of(&"ammo_bunker")
	var st = ne.store(ab.id) if ab != null else null
	return int(st.available(type)) if st != null and st.has_method("available") else 0


func to_array() -> Array:
	var out := []
	for w in list(Nations.BLUE) + list(Nations.RED):
		out.append_array([int(w.aircraft_id), int(w.peer), String(w.gun), int(w.loadout), int(w.state), String(w.gun_out), int(w.loadout_out)])
	return out
