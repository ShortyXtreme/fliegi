# Flugkern – M3 „Bodenbetrieb“ (Luftkampf 1 gegen 3 mit Tanken, Munition, Reparatur und KI-Flugbetrieb)

Prototyp des Luftkampf-Spiels (Godot **4.7.2**, GDScript, Jolt-Physik, 60 Hz mit Physik-Interpolation).
Ein Tier-I-Jäger („Falke“, 2.500 kg, 700 kW) startet vom **Platz Blau** im neuen 40-km-Gelände. Drei rote KI-Jäger (Stufe „Erfahren“) patrouillieren 6–10 km entfernt Richtung Platz Rot und greifen an. Bewaffnung: 2 × MG 7,92 mm, zusammen 1.000 Schuss, Leuchtspur jeder 5. Schuss.

## M3.13–M3.16 Texturen, Himmel, Klang, Tester-Feedback, Durchsicht
- **Texturen/Himmel** (`world/terrain/ground_textures.gd`, `sky_hdri.gdshader`): Boden-Array aus Poly-Haven-Texturen je Stufe; sichtbarer Himmel prozedural (Cumulus-Raymarch in halber bzw. Viertel-Auflösung, Schritte je Stufe 24/40/64), HDRI nur für Radiance. Kamera und Wolkenzug als globale Uniforms `sky_view`/`sky_cloud_ofs`, damit die Radiance nur bei Bedeckungswechsel neu entsteht. Messung `SkyStats` im F8-Bericht.
- **Klang** (M3.14): `audio/`, Austausch über Dateien und Manifeste, siehe `docs/recherche_sounddesign.md`.
- **Beenden:** immer über `AppShutdown.quit()` bzw. `Game.quit_game()` – gibt statische Busse frei (sonst Absturz beim Programmende, siehe `core/app_shutdown.gd`).
- **Tests:** `tests/run_tests.sh` wertet die Zeile „x/y Tests bestanden“ und den Exit-Code getrennt; `tests/diag/quit_diag.gd` prüft das Beenden über das Menü.

## M3.8 Flüsse und Wind
- **Gewässer:** Hauptfluss im Talzug (NW → SO) mit drei Bächen von den Bergen, Brücke Nord (Fachwerk) und Brücke Süd (Steinbogen, beide Gruppe `bridge`). Abfrage `WorldGround.water_level_at(x, z)` / `is_water()`, Netz `TerrainWorld.water_net` (`RiverNet`). Gelände neu erzeugen: `godot --headless --path game --script res://tools/build_terrain.gd` (~45 s).
- **Wind:** `Weather` (statisch, `core/weather.gd`): `Weather.wind_at(pos)` = Luftbewegung m/s. Flugmodell rechnet relativ zur Luft; Windsäcke, Gras, Bäume, Wasser, Rauch, Fallschirme folgen. Einstellung „Wind“ (`[m3_8] wind = "aus" | "schwach" | "normal" | "stark"`), Startoption `-- --wind=stark --wind_seed=7`. Funk Bodenpersonal › „Wetter?“. M3.9: realistisches Modell (Grenzschicht-Profil mit Rauigkeit, Ekman-Drehung, Dryden-Turbulenzfeld, Rollböe, Gelände-Windgitter `core/wind_terrain.gd`, Thermik, Front), Abfrage mit Anteilen `Weather.sample(WindSample, pos, agl, rechts, spannweite)`, siehe `docs/recherche_windphysik.md`.

## M3.4 Feinschliff
- **Einstellungen:** Beschriftungsspalte links, Regler/Werte rechts; neu `[anzeige] fenster` (vollbild/rahmenlos/fenster), `aufloesung`, `vsync` (beim Start angewendet, `GameSettings.apply_display()`), `[m3_4] kamera_ruetteln` (aus/leicht, Standard aus), `vibration` (aus/leicht/stark, Standard leicht).
- **Tutorial:** 11 Schritte, zuerst Bodenvorbereitung (Aussteigen, Tanken, Munition, Einsteigen, Vorflug-Check mit Startklappen), dann Start, Fliegen, Zielen, Landung mit Landeklappen, Abstellplatz.
- **Abriss-Warnung:** Summer statt Kamera-Rütteln, lauter und schneller je näher am Abriss.
- **Flugplätze:** Piste 1.300 × 60 m, Ausstattung in `world/terrain/airfield_dressing.gd` (Rollwege, Markierungen, Windsäcke `Windsock`, Hecke/Zaun, Flugleitung, Schuppen); Bodenplan `AirfieldLayout.make_default()` (Layouts neu erzeugen: `godot --headless --path game --script res://ground_ops/airfield/build_layouts.gd`).

## Bodenbetrieb (M3)
- **Start am Abstellplatz** von Platz Blau (Parkbremse): erste Maschine 50 % Treibstoff und volle Munition, nach einem Abschuss eine neue Maschine am freien Abstellplatz mit 15 % und ohne Munition (Stufe Standard). Nach einer Landung bleibt der Restzustand.
- **Aussteigen:** im Stand am Boden J bzw. Steuerkreuz ← 1 s halten (in der Luft bleibt es der Notausstieg). Danach Third-Person zu Fuß (C = Ego-Sicht). **Einsteigen:** am Cockpit bzw. an der Fahrertür F (Xbox Y).
- **Arbeiten (E bzw. A halten):** am Tankdeckel (Schlauch vom Tankwagen tragen, ankoppeln, abkoppeln), an der MG-Klappe links/rechts (Kiste vom Munitionswagen nehmen, Klappe, Gurt, Klappe), Reparatur light an den Servicepunkten. Der Hinweis unten zeigt Taste, Schritt, Fortschritt und fehlende Gegenstände; G legt ab.
- **Fahrzeuge:** Tankwagen (2.000 l, Schlauch 12 m) und Munitionswagen (6 Kisten à 500 Schuss) je Platz. W/RT Gas, S/LT Bremse (im Stand halten = rückwärts), Leertaste/B Handbremse (rollt nie rückwärts), A/D lenken, J 1 s = aussteigen.
- **KI-Bodenpersonal:** 2 Mechaniker je Platz. Die Automatik versorgt gelandete KI-Maschinen ohne Befehl; die **Spieler-Maschine nur auf Funk** (seit M3.15; Einstellung `[m3_15] abfertigung = "funk" | "automatik"`, wirkt sofort; beim Alarm immer automatisch). Die Automatik fährt Tankwagen und Munitionswagen selbst und füllt einen fast leeren Tankwagen am Tanklager wieder auf. **Funkgerät** Tab/LB (M3.5, ersetzt das Befehlsrad): 4 Kanäle (Tankwart, Munition, Reparatur, Bodenpersonal) mit je bis zu 4 Befehlen, Antworten je Kanal mit Funk-Klang.
- **Lager:** Tanklager (8.000 l Flugbenzin, 3.000 l Ersatz; Ersatz senkt die Leistung) und Munitionsbunker (20.000 Schuss); jeder Liter und jeder Schuss im Flugzeug kommt aus einem Lager (Lagerleiste unten).
- **Alarmstart:** alle 12–15 min oder mit **F9** (Debug): Countdown 3:00, die KI arbeitet 25 % schneller (Schnellabfertigung 50 % Tank, volle Munition), Zeitwertung und Bestzeit.
- **Rote KI** startet am Boden von Platz Rot, rollt, startet, kehrt bei Bedarf zurück, landet, rollt zum Abstellplatz und wird von der roten Mannschaft versorgt.
- **Realismus-Stufe:** `flugkern.cfg` Abschnitt `[m3]` `bodenbetrieb="einfach" | "standard" | "authentisch"` oder `-- --boden=einfach` (Standard voreingestellt).
- **F1** zeigt die Belegung je Kontext (Flug / Zu Fuß / Fahren).

## Szenario M2
- **Ziel:** rote Jäger abschießen. Ist der Spieler in der Luft und mehr als 2,5 km vom eigenen Platz entfernt, leitet die „Bodenleitung“ freie Gegner zu ihm.
- **Abgeschossene Gegner** starten nach 30–60 s über dem Platz Rot (ca. 25 km entfernt) neu – der Kampf geht weiter.
- **Eigener Verlust:** Neustart auf Platz Blau nach 15 s (Parkbremse gesetzt). Notausstieg nur bei schwerem Schaden (J bzw. Steuerkreuz ← 1 s halten).
- **Erfahrung (XP):** Abschuss +100, Mithilfe +40. Gutgeschrieben wird erst nach der Landung und dem Stillstand auf Platz Blau (Meldung im Kill-Feed).
- **Kill-Feed** oben rechts mit Namen („Rot 1“, „Rot 2“ … neu gestartete Gegner zählen weiter).
- **Treffer-Debug (M2.1):** F3 (Xbox: L3 oder Share-Taste) zeigt, was wen wo getroffen hat. Details unten unter „Treffer-Debug und Treffer-Log“.
- **Einstellungen:** Datei `%APPDATA%/Godot/app_userdata/Flugkern M2/flugkern.cfg` anlegen:
  ```
  [m2]
  ki_stufe="erfahren"   ; "rekrut" | "erfahren" | "veteran"
  gegner=3              ; 1..6
  zoom_realistisch="flugzeug" ; Zoom im Realistisch-Modus: "flugzeug" (nur mit Visier-Upgrade) | "immer" | "nie"
  ```
  oder Startoption `Flugkern.exe -- --ki=veteran --gegner=2`. Die alte Testwelt aus M1: `-- --testwelt`.
- **Partie (M4):** Hauptmenü „Partie gegen Rot“ bzw. Direktstart; Rückfall auf den M3-Luftkampf mit `-- --szenario=luftkampf`. Einstellungen Abschnitt `[m4]`: `tempo="normal"` (schnell/normal/lang), `zeitlimit=75` (min, 0 = aus), `seed=1`, `rot_ki=4` (1..6), `blau_ki=2` (0..4) bzw. `-- --tempo=schnell --zeitlimit=30 --seed=3 --rot-ki=4 --blau-ki=2`. Aufbau: `world/match/match_setup.gd` (Reihenfolge der Dienste), `world/match_scenario.gd`, `world/match/sortie_dispatcher.gd`. Selbsttest im Zeitraffer: `godot --headless --path . --script res://tools/match_selftest.gd -- --zweimal`.

## Starten

**Windows:** Die neue `Flugkern.pck` (aus `builds/m3/`) über die alte kopieren. `Flugkern.exe` (Godot 4.7.2) bleibt unverändert. Der Fenstertitel zeigt danach „Flugkern M3“.
Der Build ist nicht signiert. Wenn Windows SmartScreen warnt: „Weitere Informationen“ → „Trotzdem ausführen“.

**Selbsttest (M2.2/M3):** `Flugkern.exe --selbsttest` (Windows-Verknüpfung: bei „Ziel“ ` --selbsttest` anhängen; Kommandozeile: `godot --path game -- --selbsttest`). Prüft im echten Spiel Treffer Spieler → Gegner und Gegner → Spieler (je 3 s Feuer auf 250 m), dann den Bodenbetrieb: D1 Aussteigen über J, C KI-Mannschaft fertigt die leere Maschine ab (Lagerabgang = Tankzufluss), D2 Kiste nehmen und MG laden über E, D3 Einsteigen über F, E rote KI rollt und erreicht 300 m über Grund in ≤ 90 s. Dauer ca. 4 min, beendet sich selbst (Exit-Code 0 = OK). Ergebnis im Godot-Log und in `%APPDATA%\Godot\app_userdata\Flugkern M2\logs\selbsttest_JJJJMMTT_HHMMSS.txt` (Linux: `~/.local/share/godot/app_userdata/Flugkern M2/logs/`). Dort liegen auch `godot.log` (mit Diagnosezeilen „Hitbox-Zonen …, Waffen …“ je Flugzeug) und die Treffer-Logs `kampf_*.csv`.

**Build (Windows-.pck):** `GODOT=/pfad/godot game/tools/build_windows.sh <zielordner>` exportiert eine Gesamt-.pck und teilt sie (M3.3, `tools/split_pck.py` + PCKPacker) in **Flugkern.pck** (Code, Szenen, UI, Schriften, Daten), **Flugkern_modelle.pck**, **Flugkern_karte.pck** und **Flugkern_audio.pck** (je ≤ 30.000.000 Byte, sonst Abbruch). Die Startszene `ui/boot.tscn` (`PackLoader`) lädt die Zusatzpakete neben der .exe bzw. neben `--main-pack`; fehlt Modelle/Karte, erscheint eine Fehlermeldung (headless Exit-Code 3), fehlt Audio, läuft das Spiel stumm. Diagnosezeile „Pakete: … (Name, Größe, Version)“. Danach führt Pflicht-Suite „export“ aus (Selbsttest mit der exportierten .pck) und kopiert `docs/build_readme.md` als README.md. Boden-Texturen: `assets/ground/*.png` sind gitignoriert und werden seit M3.5 von `tools/extract_glb_images.py` (aufgerufen von `build_windows.sh` und `tests/run_tests.sh`) aus den .glb extrahiert, damit die versionierten `.png.import` (VRAM-komprimiert) auch beim Headless-Import eines frischen Checkouts greifen (sonst Modelle-Paket ~45 MB).

**Aus dem Editor:** Godot 4.7.x öffnen → `game/project.godot` importieren → F5.

**Kommandozeile:** `godot --path game`

**Tests (headless):** `game/tests/run_tests.sh` (Exit-Code 0 = alles grün, Suite „fast“). Optionen: `--suite=slow|export|all` (Duelle; „export“ = exportierte .pck im Selbsttest), `--only=landing` (Testname), `--file=weapons` (Dateipfad), `--list`; Verlauf mit `TRACE=1`. Testdateien liegen in `tests/suites/` (auch Unterordner), erben von `TestSuite` und werden automatisch gefunden – `test_runner.gd` muss dafür nicht geändert werden. Ohne `.godot`-Cache vorher einmal `godot --headless --path game --import`.

## Steuerung

Im Spiel blendet **F1** (Xbox: View-Taste) die Hilfe ein und aus. Beim Start ist sie eingeblendet.

### Tastatur
| Taste | Funktion |
|---|---|
| W / S (oder ↑ / ↓) | Nase runter / hoch |
| A / D (oder ← / →) | Rollen links / rechts |
| Q / E | Seitenruder links / rechts (am Boden: Heckradlenkung) |
| Shift / Strg | Gas mehr / weniger (halten) |
| Leertaste oder linke Maustaste | Feuer (Primärwaffen; Maus nur, wenn gefangen) |
| Z oder rechte Maustaste (halten) | Ziel-Zoom (M2.1) |
| Alt (halten) oder Maustaste 4 | Umsehen mit der Maus (M2.1, vorher rechte Maustaste) |
| V | Sekundärwaffe |
| J (1 s halten) | Notausstieg (nur bei schwerem Schaden, sonst „gesperrt“) |
| F | Klappen 0 → 50 → 100 % |
| B | Bremsen (halten); löst auch die Parkbremse |
| G | Fahrwerk ein-/ausfahren (ca. 6,5 s) |
| C | Kamera: Verfolger → Cockpit → Orbit |
| X | Modus Arcade ↔ Realistisch |
| M | Maus-Zielsteuerung an/aus |
| R / T | Neustart auf der Piste / in 500 m Höhe |
| F3 | Treffer-Debug an/aus (darin F4 Hitboxen, F5 Geschossbahnen, F6 Treffer anderer) |
| Shift+F3 | Kräfte-Debug (Text + 3D-Pfeile, M1) |
| Esc | Maus freigeben |

### Maus
- **Linksklick** fängt die Maus. Der erste Klick fängt nur; ist die Maus gefangen, feuert die linke Maustaste. **Mittlere Taste:** Sekundärwaffe. Esc gibt die Maus frei.
- **Arcade-Modus mit Maus-Ziel (Standard):** Die Maus bewegt einen Zielkreis, das Flugzeug fliegt dorthin (wie bei War Thunder oder Nuclear Option). Das grüne Kreuz zeigt die Flugzeugnase. Tastatur- und Stickeingaben übersteuern die Maus sofort; nach dem Loslassen übernimmt die Maus wieder.
- Am Boden lenkt die Maus über das Heckrad. Zum Starten: Gas geben (Shift halten) und die Maus leicht über den Horizont halten.
- **Rechte Maustaste halten:** Ziel-Zoom (M2.1). **Alt oder Maustaste 4 halten:** umsehen. **Mausrad:** Abstand der Orbit-Kamera.
- Im Realistisch-Modus (oder mit M aus) dient die Maus nur zum Umsehen.

### Xbox-Controller (XInput)
| Eingabe | Funktion |
|---|---|
| Linker Stick | Nicken / Rollen |
| RT / LT | Feuer / Sekundärwaffe |
| LB / RB | Seitenruder links / rechts (digital mit Rampe) |
| Steuerkreuz ↑ / ↓ | Gas mehr / weniger (halten) |
| Steuerkreuz → | Fahrwerk ein-/ausfahren |
| Steuerkreuz ← (1 s halten) | Notausstieg |
| A | Klappen |
| B | Bremsen |
| Y | Kamera wechseln |
| X | Arcade / Realistisch |
| Rechter Stick | Umsehen (kehrt beim Loslassen zurück) |
| R3 (rechten Stick drücken, halten) | Ziel-Zoom (M2.1, vorher „Blick zurück“) |
| L3 (linken Stick drücken) oder Share | Treffer-Debug an/aus (M2.1) |
| Menu | Pausenmenü (M3.2; Neustart Piste nur noch über das Menü) |
| View | Hilfe; im Tutorial 0,8 s halten = Schritt überspringen (M3.3) |

Die Sticks haben eine Deadzone von 0,15 und eine weiche Expo-Kurve. Die Werte stehen in `core/input_bindings.gd`.
**Geändert in M2 (Entscheidung 1):** Die Trigger sind jetzt Abzüge. Das Seitenruder liegt auf LB/RB, das Gas nur noch auf dem Steuerkreuz ↑/↓. Das Fahrwerk wandert von Steuerkreuz ↓ nach →. So liegt jede Funktion auf einem eigenen Knopf, ohne Doppelbelegung und ohne Kurz/Lang-Unterscheidung. Der Test `test_binding_conflicts` prüft das. 

### Ziel-Zoom (M2.1)
Zoom-Taste halten: Das Sichtfeld wird in ca. 0,1 s von ca. 70° auf 30° enger (Faktor 2,33). Maus-Ziel, Umsehen und Kamerafolge werden im selben Verhältnis langsamer, so lässt sich ruhiger zielen. In der Verfolgerkamera hebt sich die Kamera dabei, damit das eigene Flugzeug nicht die Sicht verdeckt.
- **Arcade:** immer verfügbar.
- **Realistisch:** nur mit Visier-Upgrade (`AircraftData.has_zoom_sight`, Vergrößerung `sight_zoom_factor`). Tier I hat es nicht; später über Forschung. Lobby-Option `zoom_realistisch` (siehe Einstellungen) kann den Zoom auch immer erlauben oder ganz verbieten.
- **Vorhaltepunkt (Arcade):** Kreis mit Entfernung; „Konv.“ heißt: Das Ziel liegt im Konvergenzbereich der Flügel-MGs (±30 % um 250 m). Grün mit „TREFFER WAHRSCHEINLICH“: Die Nase zeigt so genau, dass die vorhergesagte Ablage unter 4 m liegt. Kein Auto-Aim.

### Treffer-Debug und Treffer-Log (M2.1)
**F3** (Xbox: L3 oder Share-Taste) schaltet den Treffer-Debug-Modus ein:
- **Eigene Treffer:** Markierung an der Trefferstelle mit Zone und Schaden (z. B. „Motor −10“). Die Liste „Meine Treffer“ rechts zeigt Ziel, Zone, Schaden, Entfernung und Alter.
- **Erhaltene Treffer:** Die Liste „Getroffen von“ links zeigt Schütze, Zone und Schaden. Rote Pfeile zeigen, aus welcher Richtung geschossen wurde („hinten“, wenn hinter der Kamera). Die getroffene Zone blinkt in der Schadensskizze auf.
- **Zonen-HP als Zahlen** für das eigene Flugzeug (links) und das anvisierte Ziel (rechts).
- **F4** Hitboxen als Drahtgitter (eingefärbt nach Zustand), **F5** Geschossbahnen aller Schüsse, **F6** Treffer zwischen anderen (KI gegen KI) in der Liste. Vom HitValidator abgelehnte Treffer erscheinen rot mit Grund.
- **Shift+F3:** das alte Kräfte-Overlay.

**Treffer-Log:** Jeder Treffer (auch abgelehnte) wird als CSV gespeichert, unabhängig vom Debug-Modus:
`%APPDATA%\Godot\app_userdata\Flugkern M2\logs\kampf_JJJJMMTT_HHMMSS.csv` (eine Datei je Spielstart; Spalten: Zeit, Schütze, Ziel, Zone, Schaden, Nennschaden, Entfernung, Ergebnis, eigen = aus/ein/-, Position). Bei Problemen bitte diese Datei mitschicken. Der Ordnername bleibt „Flugkern M2“ (Projektname), damit die Einstellungen aus M2 weiter gelten.

### Flugmodi
- **Arcade:** Der Knüppel gibt eine Drehrate vor statt eines Ruderausschlags. Die Hilfe dämpft automatisch, koordiniert Kurven über das Seitenruder und verhindert einen Strömungsabriss: Sie begrenzt den Anstellwinkel stetig auf ca. 1,25° unter dem Abriss (beim Hochziehen ca. 11–11,5° statt früher 7,5°). Unter ca. 190 km/h begrenzt sie zusätzlich die Nicklage, damit das Flugzeug nicht über das Heck abkippt. Beim Bremsen schützt sie vor einem Überschlag.
- **Realistisch:** Der Knüppel wirkt direkt aufs Ruder, nur mit leichter Gierdämpfung. Oberhalb von ca. 240 km/h wird das Höhenruder schwächer (wie steigende Knüppelkraft), die Nickrate liegt bei max. ca. 48°/s. Ein Strömungsabriss ist möglich.
- **Vorwarnung (beide Modi):** Ca. 1,5° vor dem Abriss (M2, vorher 3°) beginnt die Kamera leicht zu rütteln und wird bis zum Abriss deutlich stärker. Gleichzeitig erscheint „STALL-WARNUNG“ mit Warnton (lauter werdend) und Rumpeln. Der Abriss selbst ist weich: Der Auftrieb sinkt auf etwa 75 %, vor allem steigt der Widerstand.

### Fahrwerk
- **G** bzw. **Steuerkreuz →** fährt das Fahrwerk ein oder aus (ca. 6,5 s, mit Animation). Das HUD zeigt den Zustand.
- Am Boden (Gewicht auf den Rädern) lässt es sich nicht einfahren.
- Ausgefahren kostet es Fahrt (ca. 30 km/h Höchstgeschwindigkeit). Über 300 km/h warnt das HUD „FAHRWERK: ZU SCHNELL“. Schaden gibt es noch nicht.
- Landung mit eingefahrenem Fahrwerk: **Bauchlandung**. Der Rumpf rutscht mit starker Reibung, das HUD zeigt „BAUCHLANDUNG“. Ein Schadensmodell folgt später. Danach R für den Neustart.
- Beim Start auf der Piste ist die **Parkbremse** gesetzt. Sie löst sich bei Gas über 10 % oder mit B.

## Erstflug-Tipp
1. Shift halten, bis das Gas auf 100 % steht (die Parkbremse löst sich dabei automatisch). Optional F für 50 % Klappen.
2. Ab ca. 100 km/h leicht ziehen (S), mit Maus-Ziel einfach etwas über den Horizont zielen. Das Flugzeug hebt bei ca. 130–140 km/h ab.
3. Nach dem Abheben G drücken: Das Fahrwerk fährt ein, das Flugzeug wird schneller.
4. Landen: G (Fahrwerk aus, unter 300 km/h!), Gas auf ca. 30 %, Klappen 100 %, mit etwa 160–180 km/h flach anfliegen und kurz vor dem Boden abfangen. Nach dem Aufsetzen Gas auf 0 und B halten.

## Architektur in Kürze
```
Controller (control/controller.gd)
 ├─ PlayerController   Tastatur/Gamepad/Maus  ─┐
 ├─ AIController       ai/ai_controller.gd    ─┼─► PilotIntent ─► Seat ─► Aircraft
 └─ ScriptedController tests/                 ─┘                          │
                                     FlightAssist (Arcade/Realistisch) ◄──┘
                                                 │ ControlCommands (Ruder)
                                     FlightModel (AeroSurface × 9, PropEngine, LandingGear)
```
- `core/`: `Authority` („bin ich Server?“, offline Peer 1), `InputBindings` (gesamte Eingabebelegung). Neu in M2: `Nations`, `CombatEvents`, `Layers`, `Spotting`, `RadarStation`, `MatchRules`, `WorldGround`, `WorldOrigin`. Die Schnittstellen und welche Dateien welchem Arbeitspaket gehören, stehen in `docs/m2_vertrag.md`.
- `control/`: Intent, Controller, Seat, Autopilot-Helfer (Mouse-Aim und KI nutzen dieselbe Lenklogik).
- `vehicles/aircraft/`: `Aircraft` (RigidBody3D, komplett im Code aufgebaut), `AircraftVisual`, `physics/` (Flugmodell hinter der Schnittstelle `FlightModel.integrate(state, commands)`), `data/` (`AircraftData`, `AeroSurfaceDef`, `WheelDef` und `fighter_t1.tres`).
- `world/`: Testwelt, Kamera-Rig, Hauptszene (`main.tscn` enthält nur einen Knoten mit `game.gd`).
- `ui/`: HUD. `tests/`: Headless-Tests. `tools/`: Datengenerator, Screenshot-Skript, Modell-Sync.
- M2: `weapons/` (Waffen, Geschosse, Trefferprüfung, `fx/`), `vehicles/aircraft/damage/` (Schadenszonen, Hitboxen, Wrack), `ui/combat/` (Kampf-HUD), `ai/` (AIPilotBrain, Wahrnehmung, Stufen), `world/terrain/` (Gelände), `world/combat_scenario.gd` (Szenario 1 gegen 3), `world/spawn_manager.gd`, `characters/`. Leer: `ground_ops/`, `vehicles/ground/`.

### Flugzeugwerte ändern
`vehicles/aircraft/data/fighter_t1.tres` lässt sich im Inspector bearbeiten. Alternativ die Werte in `tools/build_fighter_t1.gd` ändern und die Datei neu erzeugen:
`godot --headless --path game --script res://tools/build_fighter_t1.gd`. Danach `tests/run_tests.sh` laufen lassen.

### 3D-Modell
`AircraftData.model_path` zeigt auf `res://vehicles/aircraft/models/fighter_t1.glb`. `tools/sync_art.sh` kopiert neue Modelle aus `art/models/`. Fehlt die Datei, baut `AircraftVisual` automatisch einen Platzhalter aus den Aero-Flächen. Ausrichtung, Versatz und Maßstab werden über `model_rotation_deg`, `model_offset` und `model_scale`/`model_fit_span` eingestellt. Ein Knoten mit „prop“ im Namen dreht sich als Propeller.

## Messwerte M2 (Duell-Suite slow, KI gegen KI, echter Schaden, 180 s)
| Serie | Abschüsse | Treffer/Schuss | Ablage beim Feuern | Bodenkollisionen |
|---|---|---|---|---|
| Flach, Erfahren gegen Erfahren | 6/10 (Ziel 8/10) | 19,8 % | 4,0 m | 0 % |
| Hügel, Erfahren gegen Erfahren | 8/10 | 25,2 % | 3,7 m | 0 % |
| Veteran gegen Rekrut | 8 : 0 | – | – | 0 % |

## Messwerte (Headless-Tests, Stand M1.1)
| Größe | Wert |
|---|---|
| Abhebegeschwindigkeit (50 % Klappen) | ca. 132 km/h nach ca. 200 m Rollstrecke |
| Höchstgeschwindigkeit 500 m, Fahrwerk ein / aus | ca. 487 / 456 km/h |
| Höchstgeschwindigkeit 4.000 m (Volldruckhöhe) | ca. 547 km/h |
| Steigrate (Vollgas, 270 km/h, Fahrwerk ein) | ca. 14,2 m/s, in 3.000 m ca. 14,8 m/s, in 6.000 m ca. 10,4 m/s |
| Abrissgeschwindigkeit (ohne Klappen, 1 g) | ca. 152 km/h |
| Arcade, Maus 60° hoch bei 360 km/h | AoA ca. 11,4°, ca. 3,9 g, kein Abriss, kein Flattern |
| Realistisch, voll gezogen bei 360 km/h | Nickrate max. ca. 48°/s |
| Kurve 60° Querlage (Arcade) | ca. 239° in 12 s |
| Bremsweg aus 80 km/h | ca. 62 m |

Änderungen je Version: `docs/changelog.md`. Diagnose-Skripte: `tests/diag/` (`stall_diag.gd`, `perf_diag.gd`, `spawn_diag.gd`, Auswertung `summarize.py`).

## Bekannte Grenzen
- M3: KI-Bodenpersonal und KI-Wagen haben keine echte Wegsuche: sie nutzen eine Fahrspur westlich der Abstellplätze, weichen festgelaufen seitlich aus und laufen durch Wagen und Flugzeuge hindurch (keine Kollision mit diesen). Die Spielerfigur kollidiert normal.
- M3: Funkenbrand (Authentisch, Erden vergessen) wird nur gemeldet („Funkenbrand!“), Feuer und Löschen kommen später. Bomben/Außenlasten-Jobs sind vorbereitet, aber gesperrt.
- M3: Die Abfertigung im echten Spiel dauert länger als die Sim-LOD-Richtwerte (Selbsttest: Standard, 2 Helfer, Tankwagen vom Lager ≈ 2:10 min statt 1:45), weil der Tankwagen erst 150 m vom Lager anfährt.
- Kein Drehmoment- oder Propellerdrall-Effekt, kein Trudeln als eigenes Modell (der Abriss ist asymmetrisch möglich, aber nicht gezielt modelliert). Kein Schadensmodell: Ein Crash wird nur gemeldet, dann R drücken.
- Ruder- und Klappenanimation gibt es nur am Platzhalter. Beim GLB dreht sich der Propeller, und das Hauptfahrwerk klappt als Ganzes nach innen (die Beine, Räder und Klappen sind getrennte Meshes; keine echte Kinematik, die Fahrwerksklappen bewegen sich mit). Das Spornrad ist fest.
- Kein Schadensmodell: Fahrwerk über 300 km/h und Bauchlandung erzeugen nur HUD-Meldungen.
- Gelände flach mit einfachen Kegel-Hügeln. Bäume haben keine Kollision. Der Boden endet bei ±12 km.
- Rendering wurde nur per Software-OpenGL (Linux, xvfb) geprüft, nicht auf echter Windows-GPU. Performance und Schatten bitte auf dem Zielrechner prüfen.
- Gamepad-Belegung ist für das Xbox-Layout gedacht. Andere Pads funktionieren über SDL-Mapping, sind aber ungetestet. Eine Tastenbelegung im Spiel ist noch nicht änderbar.
- Kein Netzwerk (kommt in M3). `Authority` und `Seat.possess()` sind aber schon serverseitig abgesichert.
- Die Steuerhilfen-Parameter sind nur grob abgestimmt. Feintuning nach Spieltest-Feedback.

## Sound (M3.3)
Alle Klänge sind **selbst prozedural erzeugt** (`tools/gen_audio.py`, numpy/scipy → Ogg Vorbis, mono 22 050 Hz, zusammen ≈ 230 KB), **keine Fremdaufnahmen**, Lizenz CC0 (`assets/audio/LICENSES.md`). Abriss-Warnhorn/Rütteln (`Hud`) und Treffer-Ton (`HitSound`) bleiben Echtzeit-Generatoren. Technik: Busse Master/Motor/Waffen/Umgebung/UI (`audio/game_audio.gd`, Regler im Einstellungsmenü, `[audio]` in `user://flugkern.cfg`), `SoundDirector` hängt sich an Flugzeuge (`AircraftSound`: Motor nach Gas/Fahrt, Sternmotor Blau/Reihenmotor Rot, Fahrtwind, MG, Fahrwerk, Klappen, Aufsetzen, Bauchlandung, Brand), Wagen (Leerlauf), Figuren (Schritte), Tragegegenstände, Jobs (Pumpe, Werkzeug, Klappe, Gurt), Sitze, Alarm und Kampf-Ereignisse. 3D mit Doppler, Cockpit-Ansicht mit Tiefpass auf Motor/Waffen, Pools für Einmal-Klänge (12 × 3D, 6 × 2D), entfernte Dauerklänge angehalten. Headless: Master stumm. Hörproben: `docs/hoerproben_m3_3/`.

## Drittquellen
Kein fremder Code kopiert. Rechenweg der Flächen-Aerodynamik angelehnt an *gasgiant/Aircraft-Physics* (MIT). Idee der Maus-Zielsteuerung angelehnt an *MouseFlight* von Brian Hernandez (MIT). Beides eigene Implementierungen.
