class_name LoadOrdnanceJob
extends GroundJob
## M4 Paket A4 (docs/m4_vertrag.md §3.5): eine Bombe an eine Aufhängung (oder ab, unload).
## Schritte je Realismusstufe (GroundRules, Gruppe „Bomben“):
##   rack  – Träger (ETC/Schloss) anbauen, nur wenn keiner dran ist (Einfach: sofort)
##   fetch – Bombe vom Wagen bzw. Bunker holen (store.request, eine Bombe in den Händen)
##   hoist – einhängen (StoresState.mount, nur Server)
##   fuse  – Zünder einsetzen (nur Authentisch). Überspringbar: dann Blindgänger (armed = false).
## Abnehmen (unload = true): lower – Bombe ab und zurück in den Vorrat (store.give_back).
## 250 kg dauert ×bomb_heavy_mul. Mengen-Erhalt: Was nicht eingehängt wird, geht zurück.
## KI-Personal (GroundCrewBrain) und Spieler arbeiten über JobBoard.request_step().

## M4: Außenlast (Bombe) an Aufhängung hardpoint (AircraftMarkers.hardpoint_names).
var hardpoint := ""
var ordnance: StringName = &""
## Vorrat: Bunker (AmmoBunker) oder Vorrat des Wagens.
var store: AmmoStore = null
var unload := false
## Bombe in den Händen (0/1) und Ergebnis.
var holding := 0
var mounted := false
var armed_result := false


func _init() -> void:
	kind = &"load_ordnance"
	steps.assign([&"rack", &"fetch", &"hoist"])


## Schritte je Stufe (vom JobBoard beim Anlegen gerufen).
func configure(r: GroundRules) -> void:
	if hardpoint == "" or ordnance == &"":
		block(&"not_available")      # leerer Auftrag (M3-Vertrag: Stub blockiert)
		return
	if unload:
		steps.assign([&"lower"])
		return
	if r.bomb_fuse_s > 0.0 and not steps.has(&"fuse"):
		steps.append(&"fuse")


func def() -> OrdnanceDef:
	return StoresState.ordnance(ordnance)


func hp_index() -> int:
	var a := aircraft()
	return a.stores.hardpoint_index(hardpoint) if a != null and a.stores != null else -1


func _heavy(r: GroundRules) -> float:
	var d := def()
	return r.bomb_heavy_mul if d != null and d.mass_kg > 100.0 else 1.0


func duration(s: StringName, r: GroundRules) -> float:
	match s:
		&"rack":
			var a := aircraft()
			var i := hp_index()
			if a != null and i >= 0 and a.stores.racks[i] != null:
				return 0.0
			return r.bomb_rack_s
		&"fetch": return r.bomb_fetch_s * _heavy(r)
		&"hoist", &"lower": return r.bomb_hoist_s * _heavy(r)
		&"fuse": return r.bomb_fuse_s
	return 0.0


## Servicepunkt an der Aufhängung: Flügel an der Waffenklappe der Seite, Rumpf am Einstieg.
func point(s: StringName, r: GroundRules) -> String:
	if s == &"fetch" or duration(s, r) <= 0.0:
		return ""
	if hardpoint.ends_with("_L"):
		return ServiceMarkers.SVC_GUN_HATCH_L
	if hardpoint.ends_with("_R"):
		return ServiceMarkers.SVC_GUN_HATCH_R
	return ServiceMarkers.SVC_ENTRY


func can_skip(s: StringName, _r: GroundRules) -> bool:
	return s == &"fuse"


func on_skip(s: StringName, _r: GroundRules) -> void:
	if s == &"fuse":
		armed_result = false


func _begin_step(s: StringName, _r: GroundRules) -> bool:
	var a := aircraft()
	var i := hp_index()
	if a == null or i < 0:
		block(&"no_target")
		return false
	match s:
		&"rack":
			if a.stores.slots[i] != null:
				block(&"hardpoint_busy")
				return false
		&"fetch":
			if holding == 0 and (store == null or store.available(ordnance) <= 0):
				block(&"store_empty")
				return false
		&"lower":
			if a.stores.slots[i] == null:
				block(&"no_target")
				return false
	return true


func _finish_step(s: StringName, r: GroundRules) -> bool:
	var a := aircraft()
	var i := hp_index()
	match s:
		&"rack":
			if a.stores.racks[i] == null:
				a.stores.racks[i] = def()
				a.stores.changed.emit()
		&"fetch":
			if holding == 0:
				holding = store.request(ordnance, 1)
			if holding == 0:
				block(&"store_empty")
				return false
		&"hoist":
			var arm := r.bomb_fuse_s <= 0.0
			if not a.stores.mount(i, def(), arm):
				block(&"hardpoint_busy")
				return false
			holding = 0
			mounted = true
			armed_result = arm
		&"fuse":
			a.stores.armed[i] = 1
			armed_result = true
			a.stores.changed.emit()
		&"lower":
			var d := a.stores.unmount(i)
			if d != null and store != null:
				store.give_back(d.id, 1)
	return true


func recheck(_r: GroundRules) -> void:
	if blocked_reason == &"store_empty" and store != null and store.available(ordnance) > 0:
		blocked_reason = &""
	elif blocked_reason == &"no_target" and aircraft() != null and hp_index() >= 0 \
			and (not unload or aircraft().stores.slots[hp_index()] != null):
		blocked_reason = &""
	elif blocked_reason == &"hardpoint_busy" and aircraft() != null and hp_index() >= 0 \
			and aircraft().stores.slots[hp_index()] == null:
		blocked_reason = &""


## Abbruch: Bombe aus den Händen zurück in den Vorrat (Mengen-Erhalt).
func cleanup() -> void:
	if holding > 0 and store != null:
		store.give_back(ordnance, holding)
	holding = 0
