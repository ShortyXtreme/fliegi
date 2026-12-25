class_name CrewNames
extends RefCounted
## KI-Mitspieler (docs/ki_mitspieler_plan.md §4.7, PO 25.12.): zwei erfundene Klangfamilien – deutlich unterscheidbar,
## epochenpassend (1930er), bewusst keiner realen Nation zugeordnet. Listen zur Freigabe durch den PO.
##  * Blau „Nordmark-Klang“: harte Anlaute, kurze Silben, Endungen -ak/-ek/-and/-holt/-mar/-vik/-und.
##  * Rot „Südküsten-Klang“: weiche Anlaute, offene Vokale, Endungen -ari/-eno/-esca/-ovi/-ell/-anto.
## Gezogen wird nur über einen SimRng-Generator (deterministisch), ohne Doppelte innerhalb einer Nation.

const SURNAMES := [
	["Brannak", "Torvund", "Haldmar", "Kessvik", "Ostrand", "Vennholt", "Raldek", "Fjornak", "Grimsand", "Hegmund",
		"Arnvik", "Skaldt", "Tolmar", "Brekholt", "Dranvik", "Eskmar", "Faldek", "Gundvar", "Hossand", "Jorvek",
		"Karstund", "Lennak", "Morvik", "Norrholt", "Orvand", "Pellmar", "Ragnek", "Steinvik", "Tarnholt", "Ulvmar",
		"Valdek", "Wennsand", "Askholt", "Bardvik", "Corvand", "Dalmund", "Eldvik", "Frostak", "Gorrmar", "Hjalvek"],
	["Varenti", "Castrell", "Moravi", "Delsano", "Pelanto", "Soravi", "Liverno", "Tassari", "Benesca", "Corvello",
		"Damiano", "Esperi", "Ferrano", "Galvesca", "Ilmari", "Lunetti", "Marveno", "Nerissi", "Orlanto", "Paveri",
		"Quessari", "Rosvelli", "Sabrano", "Tolvesca", "Umbretti", "Valsano", "Zarelli", "Abrenti", "Bellovi", "Calvari",
		"Doressi", "Elvano", "Fiorell", "Granesca", "Imbari", "Lorvetti", "Mersano", "Novelli", "Ostrari", "Pirovi"],
]
const GIVEN := [
	["Arnulf", "Bjarn", "Edmar", "Folke", "Gunnar", "Halvard", "Ivar", "Jostein", "Kettil", "Lennart", "Magnar",
		"Orvald", "Ragnar", "Sigvard", "Torleif", "Ulvar"],
	["Adriano", "Benedo", "Cassio", "Dario", "Emilio", "Fausto", "Giano", "Ilario", "Leandro", "Marzio", "Nerio",
		"Orsino", "Pietro", "Renzo", "Silvano", "Tullio"],
]
## Dienstgrade (kosmetisch): Index 0 niedrig … hoch. Kurzform für Schilder und Sprechzettel.
const RANKS := ["Gefr.", "Uffz.", "Fw.", "Lt.", "Oblt.", "Hptm.", "Maj."]
const RANK_NAMES := ["Gefreiter", "Unteroffizier", "Feldwebel", "Leutnant", "Oberleutnant", "Hauptmann", "Major"]


## Nächster freier Name [Nachname, Vorname] einer Nation. used: bereits vergebene Nachnamen (wird ergänzt).
static func pick(rng: RandomNumberGenerator, nation: int, used: Dictionary) -> Array:
	var n := clampi(nation, 0, SURNAMES.size() - 1)
	var list: Array = SURNAMES[n]
	var free: Array = []
	for s in list:
		if not used.has(s):
			free.append(s)
	var sur: String
	if free.is_empty():
		# Mehr Personen als Namen: Nachfolger „II“, „III“ … (deterministisch)
		var base: String = list[rng.randi_range(0, list.size() - 1)]
		var k := 2
		while used.has("%s %s" % [base, _roman(k)]):
			k += 1
		sur = "%s %s" % [base, _roman(k)]
	else:
		sur = free[rng.randi_range(0, free.size() - 1)]
	used[sur] = true
	var given: Array = GIVEN[n]
	return [sur, given[rng.randi_range(0, given.size() - 1)]]


static func _roman(k: int) -> String:
	return ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][clampi(k, 0, 10)] if k <= 10 else str(k)
