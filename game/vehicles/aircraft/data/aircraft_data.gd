class_name AircraftData
extends Resource
## Alle Kennwerte eines Flugzeugtyps. Instanzen liegen als .tres in data/.

@export var display_name: String = "Flugzeug"
@export var tier: int = 1

@export_group("Masse")
@export var mass: float = 2500.0
## Trägheitsmomente um Körperachsen (x = Nicken, y = Gieren, z = Rollen), kg m², mit vollen
## Tanks und voller Munition. M3.11: Gieren/Rollen nach Roskam-Trägheitsradien (Ry 0,38,
## Rx 0,25 · b) 13.000/6.000 -> 9.000/4.400; verbrauchter Treibstoff und verschossene
## Munition mindern sie um Δm·r² (Tank- bzw. Waffenlage).
@export var inertia: Vector3 = Vector3(8000, 9000, 4400)
## M3.11: Schwerpunkt der Flügeltanks (rechte Seite, links gespiegelt), m.
@export var fuel_tank_position: Vector3 = Vector3(1.0, -0.3, 0.0)

@export_group("Antrieb")
@export var engine_power_w: float = 700000.0
@export var static_thrust_n: float = 12000.0
@export var prop_efficiency: float = 0.8
@export var engine_position: Vector3 = Vector3(0, 0, -2.6)
## Propellerdurchmesser (m), Strahlfläche für den Propellerstrahl am Leitwerk.
@export var prop_diameter: float = 3.1
## Wie schnell der Motor dem Gashebel folgt (pro Sekunde).
@export var throttle_response: float = 1.5
## Volldruckhöhe des Laders (m): bis hier volle Leistung, darüber Leistung ∝ Luftdichte.
@export var engine_critical_altitude: float = 4000.0
## Exponent der weichen Minimum-Bildung Standschub/Leistungsschub (kleiner = mehr
## Propellerverlust bei mittlerer Fahrt, z. B. im Steigflug).
@export var prop_blend_exponent: float = 4.0
## Leerlauf-Gasstellung (leichter Vorwärtsschub bei Gas 0).
@export var idle_throttle: float = 0.04
## Motorklang (GameAudio.ENGINE_RPM / assets/audio/engines/<typ>/): "v12" Reihenmotor, "radial" Sternmotor.
@export var engine_sound: String = "v12"
## Drehzahl Leerlauf / Vollgas (U/min) für den Motorklang.
@export var engine_rpm_idle: float = 850.0
@export var engine_rpm_max: float = 2800.0
## M3.11: Propeller-Drehzahl (U/min, Verstellpropeller hält sie konstant) für das Drehmoment
## Q = P/ω. DB 601: 2.400 U/min × 0,645 ≈ 1.550; Merlin: 3.000 × 0,477 ≈ 1.430.
@export var prop_rpm: float = 1500.0
## +1 = rechtsdrehend von hinten gesehen (Linksdrall: Flugzeug zieht beim Start nach links).
@export var prop_rotation: float = 1.0
## Stil B: Anteil der physikalischen Propellerwirkungen (Rückdrehmoment, P-Faktor, Drall am
## Seitenleitwerk). 1,0 = voll; 0,6 = beherrschbar mit ≈ 30 % Seitenruder beim Start.
@export var prop_effects_scale: float = 0.6
## P-Faktor: seitlicher Schubversatz je rad Anstellwinkel der Propellerachse, Anteil des
## Propellerradius (0,5 -> ≈ 0,09 R bei 10°).
@export var p_factor_per_rad: float = 0.5
## Drall im Strahl am Seitenleitwerk: Wirkungsgrad (Ausrichtung durch Rumpf/Flügel, Flosse
## nur teilweise im Strahl).
@export var swirl_efficiency: float = 0.35
## M3.18 (G6): Anteil des Strahl-Dralls, den die Flügelwurzeln im Strahl wieder gerade richten. Der
## Drall hebt die linke Wurzel an und drückt die rechte – ein Rollmoment nach rechts gegen das
## Rückdrehmoment (Drehimpulsbilanz: gerichteter Anteil × Q). Tiefdecker mit 3 m Propeller ≈ 0,3–0,5;
## vorher fehlte die Wirkung ganz (Rollen links im Steigflug zu stark).
@export var wing_swirl_recovery: float = 0.4
## Fest eingestellte Trimmkanten (Querruder/Seitenruder, am Boden gebogen wie bei Bf 109 und
## Hurricane) gleichen die Propellerwirkungen bei dieser Fahrt im Horizontalflug aus (m/s). 0 = keine.
## M3.18 (G6): Bezug ist der Reiseflug (prop_rigging_power, Meereshöhe ≈ 410 km/h bei 70 %), nicht
## mehr Vollgas bei 380 km/h – vorher rollte der Falke im Reiseflug nach rechts und im Steigflug
## stark nach links. Abweichungen davon (Steigflug, Gleitflug) trimmt der Pilot mit der Seitentrimmung.
@export var prop_rigging_speed: float = 410.0 / 3.6
## M3.18: Leistungsanteil des Reiseflugs für die festen Trimmkanten.
@export var prop_rigging_power: float = 0.7
## M3.11 Kühlung (Flüssigkeitskühler, thermostatische Kühlerklappe).
## Wärmekapazität Motor + Kühlmittel (J/K), Anteil der Wellenleistung ins Kühlmittel.
@export var coolant_heat_capacity: float = 600000.0
@export var coolant_heat_fraction: float = 0.6
## Wärmeabgabe (W/K) bei offener Klappe und Bezugsfahrt; ∝ (v/v_ref)^0,8, mindestens 30 %.
## Ausgelegt: Vollgas-Steigflug mit 230 km/h und offener Klappe hält 100 °C bei 15 °C Luft.
@export var radiator_conductance: float = 4940.0
@export var radiator_ref_speed: float = 230.0 / 3.6
## Kühlerklappe: zu (Anteil) unter / ganz offen ab (°C).
@export var radiator_flap_min: float = 0.25
@export var radiator_open_from: float = 80.0
@export var radiator_open_full: float = 90.0
## Zusatzwiderstand der Klappe über/unter halb offen (m², in fuselage_drag_area enthalten bei 0,5).
@export var radiator_drag_area: float = 0.02
## Grenzen: Warnung, Leistungsabfall (bis −40 % bei +20 K), Motorschaden (HP/s je K darüber).
@export var coolant_warn: float = 105.0
@export var coolant_hot: float = 115.0
@export var coolant_damage: float = 125.0
@export var coolant_damage_rate: float = 0.5

@export_group("Aerodynamik")
@export var surfaces: Array[AeroSurfaceDef] = []
## Widerstandsfläche des Rumpfs (Cd * A), m².
@export var fuselage_drag_area: float = 0.12
## Seitliche Widerstandsfläche des Rumpfs, m².
@export var fuselage_side_area: float = 3.0
## Abwind am Höhenleitwerk: dε/dα (Abwindwinkel pro Flügel-Anstellwinkel).
@export var downwash_gradient: float = 0.4
## Zusätzliche Nickdämpfung (Flügel/Rumpf, Cmq, negativ = dämpfend).
@export var pitch_damping_cmq: float = -6.0
## Mittlere Flügeltiefe (m), Bezugslänge für die Nickdämpfung.
@export var mean_chord: float = 1.85
## Kritische Machzahl (Audit 11/2026): darüber steigt der Widerstand steil an
## (dicke Profile der 30er ≈ 0,62–0,68, Widerstandsmauer ≈ M_crit + 0,1).
@export var mach_critical: float = 0.64

@export_group("Fahrwerk")
@export var wheels: Array[WheelDef] = []
## Widerstandsfläche des ausgefahrenen Fahrwerks (Cd * A), m².
@export var gear_drag_area: float = 0.08
## Dauer für Ein- bzw. Ausfahren (s).
@export var gear_transition_time: float = 6.5
## Höchstgeschwindigkeit mit ausgefahrenem Fahrwerk (m/s), darüber HUD-Warnung.
@export var gear_max_speed: float = 300.0 / 3.6

## Kufenpunkte unter dem Rumpf (Bauchlandung), relativ zum Schwerpunkt.
@export var belly_points: PackedVector3Array = PackedVector3Array([
	Vector3(0, -0.55, -2.0), Vector3(0, -0.55, 0.3), Vector3(0, -0.45, 3.5)])

@export_group("Kollision")
@export var fuselage_box_center: Vector3 = Vector3(0, 0, 0.6)
@export var fuselage_box_size: Vector3 = Vector3(1.0, 1.1, 8.2)
@export var wing_box_center: Vector3 = Vector3(0, -0.35, 0.0)
@export var wing_box_size: Vector3 = Vector3(10.6, 0.22, 1.9)

@export_group("Darstellung")
## Pfad zu einem .glb/.tscn-Modell. Fehlt die Datei, wird ein Platzhalter gebaut.
@export_file("*.glb", "*.gltf", "*.tscn") var model_path: String = ""
@export var model_offset: Vector3 = Vector3.ZERO
@export var model_rotation_deg: Vector3 = Vector3.ZERO
@export var model_scale: float = 1.0
## > 0: Modell automatisch so skalieren, dass die Spannweite (größte X-Ausdehnung) passt.
@export var model_fit_span: float = 0.0
@export var cockpit_eye: Vector3 = Vector3(0, 0.95, 0.9)
@export var propeller_position: Vector3 = Vector3(0, 0, -3.3)
@export var body_color: Color = Color(0.32, 0.5, 0.3)
@export var accent_color: Color = Color(0.95, 0.8, 0.2)

@export_group("Steuerhilfen")
## Rollrate pro (m/s) Fahrt bei vollem Querruder (Vorsteuerung der Arcade-Hilfe).
@export var roll_rate_per_mps: float = 0.022
## Nickrate pro (m/s) Fahrt bei vollem Höhenruder (Vorsteuerung).
@export var pitch_rate_per_mps: float = 0.012
@export var arcade_max_roll_rate: float = 2.2
@export var arcade_max_pitch_rate: float = 0.9
## Höhenruder-Trimmung pro Grad Rumpf-Anstellwinkel (gemessen, für den Stall-Schutz).
@export var elevator_per_aoa: float = 0.04
## Zusätzliches Höhenruder je (Nickrate/Fahrt) in rad/s ÷ m/s für stationäres Ziehen
## (Leitwerks-Anstellwinkel q·l_t/V plus Nickdämpfung; Vorsteuerung des Stall-Schutzes).
@export var elevator_per_qv: float = 25.0
## Rumpf-Anstellwinkel (Grad), bei dem das Höhenruder in Neutralstellung trimmt.
@export var elevator_zero_aoa_deg: float = -0.5
## Arcade/KI: höchster Lastfaktor (Auftrieb/Gewicht), den der Stall-Schutz zulässt
## (Struktur der 30er-Jäger ≈ +8 g, Stil B: etwas darunter).
@export var arcade_g_limit: float = 7.5
## Unterhalb dieser Fahrt (m/s) begrenzt Arcade die Längsneigung (gegen Abkippen über das Heck).
@export var arcade_low_speed: float = 150.0 / 3.6
## Realistisch: oberhalb dieser Fahrt (m/s) wird der Höhenruder-Ausschlag mit (v_ref/v)^k
## begrenzt (simulierte Knüppelkraft).
@export var realistic_elevator_ref_speed: float = 260.0 / 3.6
@export var realistic_elevator_exponent: float = 1.0
## Realistisch: Querruder oberhalb dieser Fahrt (m/s) mit (v_ref/v)^k abgeschwächt
## (Knüppelkraft ~ 30–40 lb, NACA ACR L-334: Spitfire bei 300 mph nur halber Ausschlag).
@export var realistic_aileron_ref_speed: float = 340.0 / 3.6
@export var realistic_aileron_exponent: float = 1.5

@export_group("Kampf (M2)")
## Bewaffnung (Agent A: Ressource mit GunMountDef-Liste). Fehlt die Datei: unbewaffnet.
@export_file("*.tres") var loadout_path: String = ""
## Schadensprofil (Agent B: HP je Zone, Wirkungen). Fehlt die Datei: DamageModel.DEFAULT_HP.
@export_file("*.tres") var damage_profile_path: String = ""
## Aus dem GLB extrahierte Marker (gun_*, hardpoint_*, Zonen, Ruder-Pivots; Agent B, Paket 3).
@export_file("*.tres") var markers_path: String = ""
## Sicht aus dem Cockpit (Spotting.aircraft_visibility), 1 = Standard-Jäger.
@export var cockpit_visibility: float = 1.0
## Besatzung inkl. Pilot (Beobachter verbessern die Erkennungsweite).
@export var crew_count: int = 1
## M2.1: Zielfernrohr/Reflexvisier-Upgrade. Im Realistisch-Modus ist der Zoom nur damit
## erlaubt (Arcade: immer). Später über Forschung freischaltbar; Tier I: aus.
@export var has_zoom_sight: bool = false
## Vergrößerung des Visiers (Sichtfeld wird um diesen Faktor enger), wenn has_zoom_sight.
@export var sight_zoom_factor: float = 2.0

@export_group("Start")
## Höhe des Schwerpunkts über Grund im Stand (für Spawn auf der Piste).
@export var ground_height: float = 1.62
@export var ground_pitch_deg: float = 9.0
