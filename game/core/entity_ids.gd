class_name EntityIds
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §2.4): ein Id-Raum für alles, was getroffen, entdeckt,
## gemeldet oder repliziert wird. Flugzeuge behalten Aircraft.entity_id (1, 2, 3 …); alle
## Boden-Entitäten (Gebäude, Brücken, Flak, Lkw, Kolonnen, Bautrupps, Bauplätze, Posten) bekommen
## Ids ab GROUND_BASE in Erzeugungsreihenfolge. Die Reihenfolge ist fest (Standorte aus
## TerrainData.sites in Dateireihenfolge, dann Kolonnen nach Nation), daher sind die Ids bei
## gleichem Seed gleich – Voraussetzung für Log-Hash, Intel und Netz.

const GROUND_BASE := 1000000

static var _next := GROUND_BASE


## Nächste freie Boden-Id (nur Server).
static func next() -> int:
	_next += 1
	return _next


static func is_ground(id: int) -> bool:
	return id > GROUND_BASE


## Testläufer/Partie-Neustart.
static func reset() -> void:
	_next = GROUND_BASE
