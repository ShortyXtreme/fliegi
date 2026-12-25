class_name Persona
extends RefCounted
## KI-Mitspieler (docs/ki_mitspieler_plan.md §4.2): eine sichtbare Person einer Nation – reine Sim-Daten (kein Node),
## deterministisch, kompakt (to_array). PO 25.12.: KEINE Persönlichkeitswerte – Name, Dienstgrad, Aussehen und
## menschliches Verhalten (Wahl unter den besten drei, kleine kosmetische Fehler) bleiben.
##
## Fachentscheidungen trifft die Person nie selbst: die Rollen-KI (RoleBrain) entscheidet wie bisher; die Person
## zeigt nur, WO sie ist und WAS man sieht/hört (Tätigkeit, Ort, Sprechzettel).

## Posten (Aufgabe in der Partie). Die ersten fünf entsprechen den Tisch-Rollen (RoleService.Role).
enum Post { COMMAND, SUPPLY, FIELD, WORKSHOP, RECON, MELDER, PILOT }
const POST_NAMES := ["Einsatzleiter", "Nachschub", "Platzleitung", "Werkstatt", "Aufklärung", "Melder", "Pilot"]
## Zustand der Person (Karriere-Teil folgt später; hier nur, was der Kamerad braucht).
enum Status { ACTIVE, AWAY, LOST }

var id := 0
var nation_id: int = Nations.BLUE
var surname := ""
var given := ""
var rank := 0
## Aussehen-Variante (Kopf, Mütze, Schnurrbart …) – nur Darstellung.
var look := 0
var post: int = Post.PILOT
## Eigene Maschine (entity_id) bei Piloten, sonst 0.
var aircraft_id := 0
var status: int = Status.ACTIVE

## Laufende Tätigkeit (CrewMind.ACT_*), Ort (CrewSpots-Id), seit/bis (Partie-s). Bis until_s ist die Person dort
## „gebunden“ (Mindestdauer bzw. Ende eines Weges): erst danach wird neu entschieden.
var activity: StringName = &"idle"
var spot: StringName = &""
var since_s := 0.0
var until_s := 0.0
## Ankunft am Ort (Partie-s): vorher ist die Person „unterwegs“ (Sim-Uhr führt, Körper folgt).
var arrive_s := 0.0
## Unterwegs von diesem Ort (für den Körper: woher er kommt).
var from_spot: StringName = &""
## Vertretung: Rolle (RoleService.Role), die diese Person gerade am Pult vertritt, sonst -1.
var deputy_for := -1
## Fliegt gerade (Maschine entity_id), sonst 0.
var flying_aircraft := 0
## Rückruf zur Lagebesprechung, während die Person flog: nach der Landung zuerst an den Lagetisch.
var recalled := false
## Ermüdung 0..1 (steigt im Flug, sinkt in Ruhe) – menschliches Verhalten, keine Persönlichkeit.
var fatigue := 0.0
var last_flight_end_s := -1.0e9
var sorties := 0
## Folgt einem Menschen (Ansprechen „Komm mit“): Peer, bis Partie-s.
var follow_peer := 0
var follow_until_s := 0.0
## Gedächtnis für Sprechzettel: Fakt -> Ablauf (Partie-s).
var memory := {}


func display_name() -> String:
	return "%s %s" % [CrewNames.RANKS[clampi(rank, 0, CrewNames.RANKS.size() - 1)], surname]


func full_name() -> String:
	return "%s %s %s" % [CrewNames.RANK_NAMES[clampi(rank, 0, CrewNames.RANK_NAMES.size() - 1)], given, surname]


## Rolle (RoleService.Role) des Postens oder -1 (Melder).
func role() -> int:
	match post:
		Post.COMMAND: return RoleService.Role.COMMAND
		Post.SUPPLY: return RoleService.Role.SUPPLY
		Post.FIELD: return RoleService.Role.FIELD
		Post.WORKSHOP: return RoleService.Role.WORKSHOP
		Post.RECON: return RoleService.Role.RECON
		Post.PILOT: return RoleService.Role.PILOT
	return -1


func is_role_holder() -> bool:
	return post <= Post.RECON


func is_traveling(now_s: float) -> bool:
	return now_s < arrive_s


func remember(fact: StringName, until: float) -> void:
	memory[fact] = until


func knows(fact: StringName, now_s: float) -> bool:
	return float(memory.get(fact, -1.0)) > now_s


func forget_old(now_s: float) -> void:
	for k in memory.keys():
		if float(memory[k]) <= now_s:
			memory.erase(k)


func to_array() -> Array:
	var mem := []
	var keys := memory.keys()
	keys.sort()
	for k in keys:
		mem.append([String(k), memory[k]])
	return [id, nation_id, surname, given, rank, look, post, aircraft_id, status, String(activity), String(spot),
		since_s, until_s, arrive_s, deputy_for, flying_aircraft, recalled, snappedf(fatigue, 0.001), sorties, mem]
