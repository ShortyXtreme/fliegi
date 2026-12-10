class_name SimRng
extends RefCounted
## M4 (Paket 0a, docs/m4_vertrag.md §2.3): Zufall je Teilsystem und Nation, abgeleitet aus
## MatchRules.match_seed. In economy/, roles/, ai/roles/, ai/air/ und intel/ ist globales
## randf()/randi()/randomize() verboten (Hash-Test, Code-Prüfung Paket 21).
##   var rng := SimRng.make(&"convoy", Nations.BLUE)   # eigener Strom, reproduzierbar
## Gleicher Seed + gleiche Aufrufreihenfolge = gleiche Zahlen, unabhängig von anderen Systemen.


## Seed eines Teilsystems (stabil über Läufe und Plattformen).
static func seed_for(system: StringName, nation: int, salt := 0) -> int:
	return hash("%d|%s|%d|%d" % [MatchRules.match_seed, system, nation, salt])


static func make(system: StringName, nation: int, salt := 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_for(system, nation, salt)
	return r


## Zustandsloser Zufall in [0, 1) aus Schlüsseln (z. B. Brandchance je Treffer: (tick, target, shot)).
static func unit(system: StringName, a: int, b := 0, c := 0) -> float:
	var h := hash("%d|%s|%d|%d|%d" % [MatchRules.match_seed, system, a, b, c])
	return float(h & 0xFFFFFF) / float(0x1000000)
