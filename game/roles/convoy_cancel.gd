class_name ConvoyCancel
extends RefCounted
## M4 (Strang R, Paket R2): Rückgängig für DISPATCH_CONVOY (30 s). Eine Kolonne, die noch am
## Ladelager lädt, lädt zurück ins Lager und bleibt stehen; eine, die leer zum Ladelager fährt,
## kehrt heim. Danach (abgefahren) ist der Befehl nicht mehr rückgängig zu machen.
## Ersatzlösung: ConvoyService (Strang W) hat kein cancel(); hier über dessen Lade-/Heimweg-
## Funktionen. Hook-Wunsch an I/W: ConvoyService.cancel(id) (docs/m4_vertrag.md §10 R2).


static func cancel(cs: ConvoyService, convoy_id: int) -> bool:
	if not Authority.is_server() or cs == null:
		return false
	var c := cs.get_convoy(convoy_id)
	if c == null:
		return false
	if c.state == Convoy.State.LOADING and c.at_store == c.from_store:
		cs.call("_unload_into", c, c.from_store)
		c.state = Convoy.State.IDLE
		c.leg = Convoy.Leg.NONE
		c.order = {}
		c.route = null
		c.progress_m = 0.0
		c.wait_s = 0.0
		return c.cargo_dict().is_empty()
	if c.leg == Convoy.Leg.APPROACH and c.cargo_dict().is_empty():
		c.order = {}
		cs.call("_go_home", c)
		return true
	return false
