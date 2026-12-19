class_name EconomyRules
extends Resource
## M4 (Paket W1): Balance-Werte der Wirtschaft, die nicht an einem Gebäudetyp hängen
## (plan_m4 §6). Daten in economy/data/rules.tres – keine Zahlen im Code verstreuen.
## Gebäude-Zahlen (Rezepte, Puffer, HP, Bauzeiten) liegen in den StructureDef-.tres.

## Werksverkehr (abstrakt, Feldbahn/Rohrleitung ≤ 1,5 km): Gebäudetyp -> Abnehmer-Typ.
## Der Abnehmer ist das nächste Gebäude dieses Typs derselben Nation.
@export var feeds := {&"lumber_camp": &"sawmill", &"oil_field": &"refinery", &"sawmill": &"depot",
	&"refinery": &"depot", &"ammo_factory": &"depot"}
## Sonderschicht (L4): +30 % für 5 min, danach −30 % für 3 min, Abklingzeit 10 min ab Start.
@export var shift_boost := 0.3
@export var shift_boost_s := 300.0
@export var shift_penalty := 0.3
@export var shift_penalty_s := 180.0
@export var shift_cooldown_s := 600.0
## Startbestand Flugzeuge je Nation (PO 05.12.: beide gleich, 7 inkl. Spieler-Maschine).
@export var start_aircraft := 7
## Lagerereignis stock_changed nur bei Wechsel einer Füllstandsstufe (Anteil der Kapazität).
@export var stock_event_step := 0.05
## Fällt Flugbenzin im Lager unter diesen Wert, laden Kolonnen anteilig Ersatz (plan_m4 §6).
@export var ersatz_threshold_l := 2000.0
## M4.2: Platz-Tanklager hält diese Flugbenzin-Reserve; darunter tankt der Platz Ersatz, solange
## welcher da ist (FuelSource.reserve_l; Prüfwert b: Raffinerie zerstört + Kolonne verloren).
@export var airfield_avgas_reserve_l := 2000.0
## Kolonnen (plan_m4 §6): je Nation 3 Lkw-Kolonnen à 2 Lkw und 1 Tieflader (2 Jäger).
@export var convoys_per_nation := 3
@export var trucks_per_convoy := 2
@export var lowloader_capacity := 2
## Verlorene Kolonne wird nach dieser Zeit am Heimatlager ersetzt (neue Lkw).
@export var convoy_replace_s := 600.0
## Verlorener Lkw: Anteil der Ladung, der verbrennt; der Rest liegt als Kisten am Wrack.
@export var lost_cargo_burn := 0.5
## Brand (Paket A1-Haken im ConvoyService): Brandchance je Bordwaffen-Treffer auf Tank- bzw.
## Munitions-Lkw, Ausbrennen bis zum Wrack, Explosion des Munitions-Lkw nach dieser Brenndauer.
@export var truck_fire_chance := 0.15
@export var truck_burn_s := 20.0
@export var ammo_truck_blast_s := 8.0
## Tieflader fährt selbsttätig, sobald so viele Maschinen im Werk warten (oder nach max_wait_s).
@export var lowloader_auto_min := 2
@export var lowloader_max_wait_s := 600.0
## Bautrupps (plan_m4 §6): Lkw-Tempo wie Kolonnen, Behelf = Anteil der Reparaturzeit.
@export var makeshift_time_frac := 0.5
@export var crew_replace_s := 300.0
## Bautrupp gilt als „am Ort“ innerhalb dieses Abstands vom Ziel (Weg vom Straßenknoten zu Fuß).
@export var crew_work_radius_m := 400.0
## M4.2: Platzleitung vor Ort (plan_m4 §6 Bautrupps): steht ein Mensch mit der Rolle Platzleitung zu Fuß
## oder im Wagen in diesem Umkreis um die Baustelle, arbeitet der Trupp um diesen Anteil schneller.
@export var field_onsite_bonus := 0.25
@export var field_onsite_radius_m := 150.0


static func load_default() -> EconomyRules:
	var p := "res://economy/data/rules.tres"
	var r: EconomyRules = load(p) as EconomyRules if ResourceLoader.exists(p) else null
	return r if r != null else EconomyRules.new()
