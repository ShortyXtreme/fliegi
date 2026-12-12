class_name DamageProfile
extends Resource
## Schadensprofil eines Flugzeugtyps (Paket 4). Alle Kampfwerte in der .tres (Plan §3).
## Reihenfolge der HP wie DamageModel.Zone: engine, fuel_tank_L, fuel_tank_R, wing_L,
## wing_R, tail, cockpit.

@export var hp: PackedFloat32Array = [120.0, 80.0, 80.0, 200.0, 200.0, 120.0, 100.0]

@export_group("Motor")
## Unter dieser HP-Quote: leichte Leistungseinbuße, Ölspur, Festfress-Timer.
@export var engine_light_below := 0.7
@export var engine_light_power := 0.85
@export var engine_seize_time := 90.0
## Unter dieser HP-Quote: starke Leistungseinbuße und Brandrisiko je Treffer.
@export var engine_heavy_below := 0.3
@export var engine_heavy_power := 0.5
@export var engine_fire_chance := 0.1

@export_group("Tanks")
@export var tank_capacity_l := 180.0
## Leckrate (l/s) bei 0 HP, proportional zum Schaden.
@export var leak_max_lps := 1.5
@export var tank_fire_chance := 0.08
## Verbrauch bei Vollgas (l/s) und im Leerlauf.
@export var burn_full_lps := 0.09
@export var burn_idle_lps := 0.01

@export_group("Flügel")
## Auftriebsverlust der Flügelflächen bei 0 HP (vor dem Bruch), linear.
@export var wing_lift_loss := 0.35
@export var wing_drag_max := 0.02
## Ab dieser HP-Quote fällt das Querruder des Flügels aus.
@export var aileron_off_below := 0.5
## Flügelbruch: Auftrieb der äußeren Flächen bzw. der Wurzel.
@export var broken_outer_lift := 0.0
@export var broken_root_lift := 0.4

## Prüfung Waffen: Bruchlast beschädigter Flügel. Unter wing_weak_below HP-Quote bricht der
## Flügel, wenn die g-Last wing_overload_time s über der Grenze liegt; die Grenze fällt linear
## von wing_break_g_max (an der Schwelle) auf wing_break_g_min (bei 0 HP). Intakte Flügel
## brechen nicht (Stil B; ein g-Limit gehört zur Flugphysik). Negative g zählen doppelt.
## Bezug: Spitfire F.7/30 Lastvielfaches 9, übliche Bruchlast der Jäger ≈ 12–13 g.
@export var wing_weak_below := 0.75
@export var wing_break_g_max := 12.0
@export var wing_break_g_min := 5.0
@export var wing_overload_time := 0.1

@export_group("Leitwerk")
## Ruderwirksamkeit bei 0 HP.
@export var tail_control_min := 0.3
## Schadensmodell P3: Die Summenregel (Zelle bricht ab 280 HP Gesamtschaden, ohne sichtbare
## Ursache) entfällt; Struktur bricht je Bauteil über den Holm. Wert bleibt nur lesbar (0 = aus).
@export var structure_hp := 0.0
## Chance je Treffer (× Schadensquote), dass ein Ruder klemmt.
@export var tail_stuck_chance := 0.25
## Unter dieser HP-Quote gilt das Leitwerk als kritisch (Notausstieg erlaubt).
@export var tail_critical_below := 0.3

@export_group("Cockpit")
@export var wounded_below := 0.6
@export var wound_input_mul := 0.7
@export var wound_noise := 0.15

@export_group("Brand")
@export var fire_dps := 4.0
@export var fire_spread_time := 10.0
@export var fire_extinguish_speed_kmh := 450.0
@export var fire_extinguish_rate := 0.15

@export_group("Geschossarten (Schadensmodell P1)")
## Rückenpanzer hinter dem Piloten: Dicke (mm) und abgedeckter Anteil der Cockpit-Trefferfläche
## von hinten (Rest geht vorbei/über die Platte). Bf 109 E: 8 mm + 10 mm Kopfplatte.
@export var rear_plate_mm := 8.0
@export var rear_plate_cover := 0.7
## Sprengwirkung: Schaden = blast_damage_per_g × √Ladung(g) (Name historisch), Faktor für Zündung im Inneren (Verzögerung)
## und in leeren Rumpfteilen (Füllboxen).
@export var blast_damage_per_g := 27.0
@export var blast_inside_mul := 1.0
@export var blast_hollow_mul := 0.8

@export_group("Bauteile (Schadensmodell P3)")
## Holm-/Spanten-HP je Bauteiltyp. Haut = Lochfläche (DamageLayout: 17,5 % der Fläche = zerstört).
@export var spar_hp_wing_root := 160.0
@export var spar_hp_wing_outer := 90.0
@export var spar_hp_wingtip := 45.0
@export var spar_hp_control := 30.0
@export var spar_hp_stab := 50.0
@export var spar_hp_fuselage := 400.0
@export var spar_hp_fus_rear := 125.0
## 0 = Metall, 1 = Stoff (DamageLayout.Mat). Ruder 1940 meist stoffbespannt.
@export var fuselage_rear_material := 0
@export var control_surface_material := 1
## Holmschaden je Wucht-Punkt (Geschoss durch den Holm) und je Spreng-Punkt (Abstand ≤ 2 r).
@export var spar_k_kinetic := 0.5
## Weg im Rumpf/Flügel bremst Wuchtgeschosse: Durchschlag −mm je m, Wucht × exp(−Weg/λ).
@export var pen_loss_per_m := 0.25
@export var energy_decay_m := 8.0
@export var spar_k_blast := 1.15
## Sprengtreffer in Teile ohne Holm-Box (Leitwerk, Rumpf, Ruder): Anteil auf den Holm.
@export var blast_spar_nobox := 0.9
## Sprengtreffer im Flügelteil fern vom Hauptholm (Hilfsholm/Rippen): Anteil auf den Holm.
@export var blast_spar_rear := 0.35
## Sprengtreffer im Ruder/Leitwerk: Anteil auf das tragende Nachbarteil (Elternteil).
@export var blast_spar_parent := 0.6
## Pilot im Druck einer Mine (Mindestfaktor statt frag_mul).
@export var pilot_pressure_mul := 1.25
## Systemschaden je Spreng-Punkt (Abstand ≤ 3 r) und Splitter-Wucht hinter dem Sprengpunkt.
@export var sys_k_blast := 0.8
## Bruchlast-Vorwarnung: unter diesem Holm-Anteil Riss (Auftrieb −10 % der Fläche).
@export var crack_below := 0.3
## Widerstandsbeiwert offener Löcher (Cd·A += Cd × Lochfläche).
@export var hole_cd := 1.0
## Stoff: Kontaktzünder zündet mit dieser Wahrscheinlichkeit nicht (Durchgang) [S5].
@export var fabric_dud_chance := 0.3

@export_group("Systeme (Schadensmodell P2)")
@export var radiator_hp := 20.0
@export var oil_hp := 25.0
@export var cable_hp := 15.0
## Steuerseile gegen Splitter/Druck (Faktor auf den Sprengschaden).
@export var cable_blast_vuln := 1.0
@export var gear_hp := 40.0
@export var gun_hp := 30.0
## Motorblock: Durchschlagsverlust (mm), Wucht ×engine_dmg_mul.
@export var absorb_engine_mm := 25.0
@export var engine_dmg_mul := 1.8
## Kühlmittel (l) und Leckrate je Treffer (l/s, × √(Schaden/10) in 0,7…2).
@export var coolant_l := 50.0
@export var coolant_leak_per_hit := 0.25
## Kühlung: volle Leistung bis cooling_full_frac Kühlmittel, 0 bei cooling_zero_frac.
@export var cooling_full_frac := 0.7
@export var cooling_zero_frac := 0.15
@export var oil_l := 12.0
@export var oil_leak_per_hit := 0.08
## Motorblock unter engine_light_below: Ölleck (ersetzt das feste 90-s-Festfressen, §4.4).
@export var engine_oil_leak_lps := 0.1
## Ohne Öl frisst der Motor nach 20–40 s fest.
@export var oil_seize_min := 20.0
@export var oil_seize_max := 40.0
## Pilot: Wucht × Zufall [min, max] (Körpertreffer streuen stark).
@export var pilot_dmg_min := 1.0
@export var pilot_dmg_max := 3.4
## P8: fester Zuschlag je Körpertreffer (HP): auch ein kleines Geschoss verletzt schwer; wirkt
## relativ stärker beim Gewehrkaliber (Ursachenverteilung MG: Pilot 20–30 %, §4.12).
@export var pilot_dmg_add := 5.0
## Pilot in der Sprengwirkung (Splitter/Druck): Faktor [min, max].
@export var pilot_blast_min := 0.9
@export var pilot_blast_max := 2.0
## Steuerseil gerissen: mit dieser Chance klemmt das Ruder statt lose zu sein.
@export var cable_stuck_chance := 0.3
## Selbstdichtende Tanks (Nation/Forschung): Leck nach 20 s auf 20 %.
@export var self_sealing_tanks := false

@export_group("Sonstiges")
## Zusätzliche Widerstandsfläche Cd·A (m²) je voll zerstörter Zone (Einschusslöcher).
@export var hole_drag_area := 0.015
## Bauchlandung: höchstens diese Fahrt (m/s), Sinkrate (m/s) und Querlage (Grad).
@export var belly_max_speed := 50.0
@export var belly_max_sink := 6.0
@export var belly_max_bank_deg := 20.0
## Unter dieser Fahrt (m/s) zählen Berührungen nicht als Aufprall.
@export var impact_ignore_speed := 8.0
## Unter dieser Höhe (m über Grund) überlebt der Pilot den Ausstieg nicht.
@export var eject_min_agl := 30.0


static func load_for(d: Resource) -> DamageProfile:
	if d != null:
		var p = d.get("damage_profile_path")
		if p is String and not p.is_empty() and ResourceLoader.exists(p):
			var r = load(p)
			if r is DamageProfile:
				return r
	return DamageProfile.new()
