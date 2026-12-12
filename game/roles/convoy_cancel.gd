class_name ConvoyCancel
extends RefCounted
## M4 (Strang R, Paket R2): Rückgängig für DISPATCH_CONVOY (30 s). Eine Kolonne, die noch am
## Ladelager lädt, lädt zurück ins Lager und bleibt stehen; eine, die leer zum Ladelager fährt,
## kehrt heim. Danach (abgefahren) ist der Befehl nicht mehr rückgängig zu machen.
## Integration: ruft die öffentliche Schnittstelle ConvoyService.cancel(id) (früher Notbehelf über
## private Funktionen, docs/m4_vertrag.md §10 R2 Nr. 4).


static func cancel(cs: ConvoyService, convoy_id: int) -> bool:
	if not Authority.is_server() or cs == null:
		return false
	return cs.cancel(convoy_id)
