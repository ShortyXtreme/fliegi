class_name RoleCommand
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §3.9, eingefroren): Befehlsarten der Rollen und wer sie geben
## darf. Ein Befehl ist ein Dictionary {kind: StringName, …Argumente} (netztauglich). Jeder
## Befehl – vom Menschen am Planungstisch, per Funk oder von einer Rollen-KI (Peer 0) – läuft
## über RoleService.submit(). Neue Arten nur anhängen (Funk-Codes hängen an der Reihenfolge).

## Einsatzleiter
const SET_FOCUS := &"set_focus"                 ## {target_id | pos: Vector3, slot: 0..1}
const CLEAR_FOCUS := &"clear_focus"             ## {slot}
const ORDER_MAJOR_RAID := &"order_major_raid"   ## {target_id} 3 Befehlspunkte
const ORDER_EMERGENCY_REPAIR := &"order_emergency_repair"  ## {structure_id} 2 BP
const ORDER_SPECIAL_CONVOY := &"order_special_convoy"      ## {to_store} 2 BP
const POST_BOUNTY := &"post_bounty"             ## {target_id, bonus: 0|25|50}
const CHOOSE_RESEARCH := &"choose_research"     ## {node_id}
const ACCEPT_BRIEFING := &"accept_briefing"     ## {option: 0..2}
## Nachschub
const DISPATCH_CONVOY := &"dispatch_convoy"     ## {from_store, to_store, cargo: {ware: menge}, escort: bool}
const SET_MIN_STOCK := &"set_min_stock"         ## {store_id, good, amount}
const SET_STORE_PRIORITY := &"set_store_priority"  ## {store_ids: Array}
const REQUEST_ESCORT := &"request_escort"       ## {convoy_id}
const CONVOY_HALT := &"convoy_halt"             ## {convoy_id, forest: bool}
const CONVOY_RESUME := &"convoy_resume"         ## {convoy_id}
const EXTRA_SHIFT := &"extra_shift"             ## {structure_id}
const SET_FACTORY_MODE := &"set_factory_mode"   ## {structure_id, mode}
## Platzleitung
const QUEUE_BUILD := &"queue_build"             ## {order: BuildOrder.to_array()-Felder: kind, target_id, site_id, def_id}
const REORDER_BUILD := &"reorder_build"         ## {ids: Array}
const CANCEL_BUILD := &"cancel_build"           ## {order_id}
const ALARM_START := &"alarm_start"             ## {count}
const VECTOR := &"vector"                       ## {aircraft_id, plot_id}
## Werkstatt
const SET_LOADOUT := &"set_loadout"             ## {aircraft_id, loadout: StoresState.Loadout}
const PREORDER := &"preorder"                   ## {aircraft_id, loadout, fuel, ammo}
## Alle Rollen
const UNDO := &"undo"                           ## {command_seq} innerhalb von 30 s
const STATUS := &"status"                       ## {} Funk „Status?“
## Aufklärung (Gefechtsstand, docs/arbeitsplaetze_konzept.md): bestätigtes Ziel auf den Lagetisch stecken.
const PIN_TARGET := &"pin_target"               ## {target_id} | {all: true}
## M4.8 (Teil B): Aufklärung verwirft eine unsichere Meldung; Platzleitung gibt der Flak Feuer frei/halt/Sektoren.
const DISCARD_REPORT := &"discard_report"       ## {target_id}
const SET_FLAK := &"set_flak"                   ## {mode: 0 frei | 1 halten | 2 Sektoren, sectors: Bitmaske N=1 O=2 S=4 W=8}

## Reihenfolge = Funk-Code (RADIO_BASE + Index). Nur anhängen!
const KINDS: Array[StringName] = [SET_FOCUS, CLEAR_FOCUS, ORDER_MAJOR_RAID, ORDER_EMERGENCY_REPAIR,
	ORDER_SPECIAL_CONVOY, POST_BOUNTY, CHOOSE_RESEARCH, ACCEPT_BRIEFING, DISPATCH_CONVOY,
	SET_MIN_STOCK, SET_STORE_PRIORITY, REQUEST_ESCORT, CONVOY_HALT, CONVOY_RESUME, EXTRA_SHIFT,
	SET_FACTORY_MODE, QUEUE_BUILD, REORDER_BUILD, CANCEL_BUILD, ALARM_START, VECTOR, SET_LOADOUT,
	PREORDER, UNDO, STATUS, PIN_TARGET, DISCARD_REPORT, SET_FLAK]
## Funk-Codes liegen über GroundCrewBrain.Command (0..~20), damit RadioCommand.command eindeutig bleibt.
const RADIO_BASE := 100

## Rolle -> erlaubte Arten (RoleService.Role-Werte als Schlüssel).
const ALLOWED := {
	0: [SET_FOCUS, CLEAR_FOCUS, ORDER_MAJOR_RAID, ORDER_EMERGENCY_REPAIR, ORDER_SPECIAL_CONVOY,
		POST_BOUNTY, CHOOSE_RESEARCH, ACCEPT_BRIEFING, UNDO, STATUS],            # COMMAND
	1: [DISPATCH_CONVOY, SET_MIN_STOCK, SET_STORE_PRIORITY, REQUEST_ESCORT, CONVOY_HALT,
		CONVOY_RESUME, EXTRA_SHIFT, SET_FACTORY_MODE, UNDO, STATUS],            # SUPPLY
	2: [QUEUE_BUILD, REORDER_BUILD, CANCEL_BUILD, ALARM_START, VECTOR, UNDO, STATUS, SET_FLAK],  # FIELD
	3: [SET_LOADOUT, PREORDER, CHOOSE_RESEARCH, UNDO, STATUS],               # WORKSHOP
	4: [STATUS, PIN_TARGET, DISCARD_REPORT],                                  # RECON (Steckbrett/Melder-KI)
	5: [STATUS],                                                              # PILOT (Anfragen über RequestBus)
}
## Mit 30 s Rückgängig (plan_m4 §2.1 Leitplanken).
const UNDOABLE: Array[StringName] = [SET_FOCUS, CLEAR_FOCUS, DISPATCH_CONVOY, SET_MIN_STOCK,
	SET_STORE_PRIORITY, QUEUE_BUILD, REORDER_BUILD, CANCEL_BUILD]
const UNDO_WINDOW_S := 30.0


static func make(kind: StringName, args: Dictionary = {}) -> Dictionary:
	var c := args.duplicate()
	c["kind"] = kind
	return c


static func is_allowed(role: int, kind: StringName) -> bool:
	return (ALLOWED.get(role, []) as Array).has(kind)


static func radio_code(kind: StringName) -> int:
	var i := KINDS.find(kind)
	return RADIO_BASE + i if i >= 0 else -1


static func from_radio_code(code: int) -> StringName:
	var i := code - RADIO_BASE
	return KINDS[i] if i >= 0 and i < KINDS.size() else &""
