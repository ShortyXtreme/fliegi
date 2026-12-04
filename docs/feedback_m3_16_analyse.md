# Feedback M3.16 – Analyse (Test PO, 4.12.2026)

Quelle: docs/tester_logs/feedback_m3_16/ (12 F8-Berichte, RTX 3070, Vulkan/Forward+, Controller, Flug Realistisch, Boden Standard).

**Gesamtbild:** Himmel, Wolken, Horizont und Boden aus der Luft sehen gut aus (Bericht 1000 m, keine harte Kante, kein Leuchten). Bildrate im Mittel 140 fps (V-Sync 144 Hz), aber **Minimum 40 fps in jedem Bericht** → Ruckler (Einzelframe-Spitzen). Himmelskosten auf echter GPU vernachlässigbar (GPU-Bildzeit 2,8–4,5 ms).

| # | Bericht | Befund | Ursache (Vermutung) | Gruppe |
|---|---------|--------|---------------------|--------|
| F1 | zomm geht nicht | Zoom im Flug (Controller) wirkungslos | Zoom-Belegung/Spring-Arm-Kamera M3.16 prüfen | B |
| F2 | strich am boden | dünne dunkle Linien in der Landschaft (Flüsse/Bäche?) wirken wie Striche | Flussbänder zu schmal/dunkel, kein Ufer, aus Distanz nur Linie | B |
| F3 | wenn möglich trimm einbauen | Wunsch: Höhenruder-Trimmung | neu | B |
| F4 | abstellplatz symbol | Abstellplatz-Pfeil groß am Himmel; Randanzeige „ABSTELLPLATZ“ mit Linie quer durch das Motor-Panel links | Off-Screen-Indikator kollidiert mit HUD; Marker zu groß/zu hoch | B |
| F5 | oben rechts anzeige | Hinweis oben rechts abgeschnitten („…Kan“) und sagt „Einstellung Bodenpersonal: Automatik“, obwohl „Nur auf Funk“ eingestellt | Text falsch + Panelbreite | A |
| F6 | munitionswagen hängt an tankwagen | Munitions-Lkw steht direkt am Tankwagen/verkeilt | Parkplätze der Fahrzeuge zu nah / Rückfahrziel identisch | A |
| F7 | tankschlauch durch flugzeug | Schlauch läuft durch Propeller/Rumpf zur Nase | Schlauch als gerade/abhängende Linie ohne Umgehung; Anschluss nicht am Tankstutzen | A |
| F8 | für tankwart und munition bunker/unterstellmöglichkeiten | Wunsch: Unterstände/Bunker für Tankwagen, Munition wie real | Feature → M4 (feste Bauplätze) oder kleiner Vorgriff: Splitterschutzwälle/Unterstand | A (klein) / M4 |
| F9 | steht und braucht viele versuche bis bei flugzeug vorbei | Lkw bleibt vor dem Flugzeug stehen, viele Anläufe | Wegsuche/Ausweichen um Flugzeug-Hindernis | A |
| F10 | bild ruckelt, keine person am fallschirm | Fallschirm = riesige weiße Halbkugel ohne Pilot; Ruckeln | Pilotmodell fehlt/unsichtbar unter Schirm; Schirm-Maßstab; Frame-Spitzen | B |
| F11 | schnell abfertigung: bodenpersonal geht langsam zu den fahrzeugen | Mechaniker gehen gemütlich statt zu laufen | Bei Abfertigung/Alarm sollen sie rennen | A |
| F12 | (Log) | „Sitzwechsel Spieler 0: Mechaniker A …“ – KI-Sitzwechsel als Spieler 0 geloggt | Log-Text | A |

Außerdem im Bericht F10: Frontalzusammenstoß mit Rot 1 → beide Flügelbruch, −15,6 g (plausibel, nur zur Kenntnis).

**Gruppe A (Bodenbetrieb):** F5, F6, F7, F9, F11, F12, F8 klein.
**Gruppe B (Flug/Darstellung):** F1, F2, F3, F4, F10 inkl. Frame-Spitzen.

## Umsetzung Gruppe A (Branch m3-17-boden)

- **F5:** Funk-Hinweis aus der aktuellen Einstellung „Bodenpersonal (eigene Maschine)“ (GroundHud.radio_hint_text), Meldung bricht um und wächst nach links (TurnaroundDisplay.wrap_lines/notice_rect). Test test_radio_hint_text_and_fit.
- **F6/F7:** Tankwagen parkt auf der Seite des Tankstutzens (Marker svc_fuel_cap, beim Jäger links vorn = Gegenseite der Fahrspur) parallel zur Maschine, Trommel etwa auf Stutzenhöhe; Munitionswagen auf der Spurseite Richtung Heck (GroundCrewDispatch.spot_local). Schlauch liegt am Boden: Trommel → Boden → 0,6 m neben dem Stutzen → hinauf (FuelHose.route_controls), gestrafft nur bis zur Schlauchlänge.
- **F9:** Getrennte Anfahrwege (Tankwagen quert 10 m vor der Nase, Munitionswagen hinter dem Heck), gerader Einlauf mit Linienfolge (parallel), Wegfahren geradeaus vorbei und hinter dem Heck bzw. vor der Nase queren (vehicle_approach/vehicle_exit), Wegsuche (GroundNav) mit Sicherheitsabstand, wo eine Gerade nicht frei ist; bei Blockade erst neu planen, dann langsam herauslenken bzw. zurücksetzen. Beim Aufräumen fährt jeder Mechaniker einen Wagen. Test test_vehicles_around_parked_aircraft; Diagnose tests/diag/turnaround_vehicles_diag.gd (Hauptszene: Wagen 13,9 m auseinander, Schlauch 0 Punkte im Flugzeug, kein Befreien/Umsetzen; vorher 3,1 m, 3 Punkte, 2× Befreien).
- **F11:** In Eile (Job, Auftrag, gerufen, Alarm) rennt das Personal ab 3,5 m Restweg (vorher erst ab 25 m).
- **F12:** Log „Sitzwechsel KI“ statt „Spieler 0“.
- **F8:** nicht gebaut, Notiz in plan_m4.md Abschnitt 9.
