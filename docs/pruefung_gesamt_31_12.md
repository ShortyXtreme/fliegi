# Gesamtprüfung des Codes – 31.12.2026 (Stand M4.10, main c8022c7)

Fünf Opus-Prüfer: Änderungen seit M4.8 (2×) und der komplette Code in vier Bereichen (KI/Rollen/Karriere/Intel · Fahrzeuge/Waffen/Wirtschaft/Bodenbetrieb · Oberfläche · Welt/Kern) plus CLAUDE.md-Prüfung. Alle Befunde am Code bestätigt; Parse-Prüfung aller Skripte fehlerfrei.

## Kritisch
| # | Befund | Stelle | Folge |
|---|---|---|---|
| K1 | Endlosschleife: Kolonne auf einer Kante, die gesperrt wird (Brücke zerstört), plant endlos um | economy/convoy/convoy_service.gd:663–670, 766–772 | Server/Spiel friert ein |

## Schwer
| # | Befund | Stelle | Folge |
|---|---|---|---|
| S1 | open_doors löscht auch die Torpfeiler-Kollision (gleiche Breite 5,6 m) | ground_ops/hangar/hangar_service.gd:741 | Je 5,6 m Loch neben dem Tor |
| S2 | Hallen-Kollision ist ein Quader, Modell ein Bogen | world/airfield_ops.gd:204–212 | Unsichtbare Wände außen, Kamera tritt innen durch die Haut („in Wand schauen“) |
| S3 | Schlepper fährt nach dem Abstellen per Luftlinie heim, durch die eben abgestellte Maschine; wartet ewig | ground_ops/hangar/tow_tug.gd:177, hangar_service.gd:617, 666–668 | „Schlepper bleibt hängen“, alle weiteren Aufträge stauen sich |
| S4 | Schleppen/Schieben prüft nur Flugzeuge, keine Tank-/Munitionswagen; Maschine kinematisch | tow_tug.gd:147–152, hangar_service.gd:315–330, 562–571, 762–768, world/spawn_manager.gd:178–191 | „Flieger in Munitionswagen“ |
| S5 | Gefangener Spieler fliegt mit alter Akte weiter | characters/career/career_service.gd:195, 208 | Gefangenschaft wirkungslos, falsche Akte |
| S6 | Tod bei harter Fallschirmlandung wird nie verbucht | characters/parachute.gd:277–280, career_service.gd:421–440, 546–549 | Pilot dauerhaft „abwesend“, kein Ersatz, keine Ehrentafel |
| S7 | Ids werden zwischen zwei Partien einer Sitzung nicht zurückgesetzt | core/app_shutdown.gd:76–86, world/game.gd:79–83 | Determinismus/Netz-Ids falsch ab 2. Partie |

## Mittel
| # | Befund | Stelle |
|---|---|---|
| M1 | Schlepp-RPC ohne Nations-/Sitzprüfung | roles/server_requests.gd:227, hangar_service.gd:252–311 |
| M2 | Waffenstillstand-Annahme ohne echtes Angebot erzwingbar | roles/council.gd:197–199, 395–402 |
| M3 | Waffenstillstand-Angebot geht bei offener Sitzung still verloren | roles/council.gd:411–413 |
| M4 | Determinismus: Kampf-KI nutzt get_instance_id() für Einschätz-Takt | ai/perception.gd:167 |
| M5 | Wind-Seed in der Partie ungeseedet (randi), vor Partie-Konfig | world/game.gd:247 |
| M6 | Wolkenversatz w(t)·t statt Integral – Wolken rasen/pendeln später | world/sky/cloud_weather_map.gd:52–57 |
| M7 | Kamera: Mindestabstand schiebt hinter Wand, Kugelradius zu klein, Absturz-/Fallschirmkamera ohne Gebäudeprüfung | world/camera_rig.gd:37–38, 151, 189–195, 224–230 |
| M8 | KI-Pilot zwei Maschinen gleichzeitig | ai/crewmates/crew_roster.gd:467 |
| M9 | Melder-Vertretung bei Verlust nie gehalten, endet nie sauber | ai/crewmates/crew_roster.gd:535–550, 338, 512 |
| M10 | Funk-Anfragen-Antwort an ServerRequests vorbei | ui/ground/radio_panel.gd:211, ui/combat/request_prompt.gd:37, world/match/match_hud.gd |
| M11 | Funk-Rollenbefehle Kanal 5–8 an ServerRequests vorbei | roles/radio_role_adapter.gd:116, 131 |
| M12 | Übergabezettel an ServerRequests vorbei | ui/workplaces/peg_board_visual.gd:122 |
| M13 | „Übernehmen/Abgeben“ am Planungstisch an ServerRequests vorbei | ui/strategy/strategy_map.gd:292 |
| M14 | Lagetisch: Controller-Fokus geht bei jedem Neuaufbau verloren (Abstimmung alle 5 s) | ui/strategy/table3d/table_view.gd:323–326, 395–399, 666–672 |

## Leistung (gering, aber unnötig)
| # | Befund | Stelle |
|---|---|---|
| L1 | Kniekarte zeichnet Hülle/Rahmen/Land jedes Bild | ui/combat/knee_map.gd:202–207 |
| L2 | Ehrentafel liest alle 2 s eine Datei | ui/career/honor_board.gd:28–33, 57 |
| L3 | Ausgeblendeter Alt-HUD-Text jedes Bild formatiert | ui/hud.gd:257–271 |
| L4 | Neue StyleBoxFlat bei jedem Zeichnen | compass_band.gd:22,56 · flight_panel.gd:274 · hud_style.gd:118 · key_bar.gd:159 |

## Tester-Befunde M4.10 (28.12.) – Zuordnung
- „kann in Wand schauen“ → S1, S2, M7
- „Schlepper bleibt hängen, Flieger in Munitionswagen“ → S3, S4
- „Flugzeug in Tanker“ → vermutlich S4 bzw. Wagen-Parkplätze (ground_ops-Dispatch), offen
- „Mappe zu, Reiter sichtbar“ → so gebaut (PO 23.12.), Rückfrage an PO
- „Typ sitzt im Schlepper“, „gelbes Ding“, „rote Flecken“, „Flugzeug soll zerspringen“ → noch nicht im Code verortet
- Ruckler 30–85 ms ohne Ursache → offen (Godot-Optimization-Plugin, Messung)
