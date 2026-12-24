# Änderungsprotokoll Flugkern

## M4.7 Paket 3 „Welt und Grafik“ (Branch m4-7-welt, `docs/feedback_m4_6_analyse.md`)

- **Graubraunes Band im Gelände (Berichte 15:37, L20):** kein Fehler der Masken oder Kacheln, sondern ein langer, schmaler Hackfrucht-Schlag quer durch die Wiesen: viel Erdfarbe im Grün und Reihenmuster, die ab einigen hundert Metern als wellige Streifen flimmerten. Hackfrucht und junge Saat sind jetzt grün gedeckt; alle Reihen-/Furchenmuster blenden aus, sobald sie feiner als das Pixelraster sind (auch Außenring-Farben angepasst).
- **Straßen zu eckig (L14):** `RoadShape` glättet den 50-m-Rasterweg (Kreuzungen, Enden, Brücken, Furten bleiben fest; höchstens 22 m Versatz). Kolonnen (`RoadNet.from_terrain`) und Darstellung nutzen dieselben Punkte; `RoadsVisual` zeichnet einen Spline mit weichem Rand, Fahrspuren und begrünter Mitte beim Feldweg, gedecktere Schotterfarbe. Kartendaten (`terrain_main.res`) unverändert; Netz 105,6 statt 109,4 km.
- **Brücke (L15):** `RoadBridge` statt Quader: hölzerne Jochbrücke mit Bruchstein-Widerlagern, Bohlenbelag und Geländer, Länge und Höhe nach dem Bach, geschotterte Rampen bis an beide Straßenenden; zerstört fehlt das Mittelfeld, Trümmer liegen im Bach. Kolonnen fahren auf der Fahrbahn statt durchs Bachbett (auch auf den Flussbrücken, soweit ihr Weg über das Bauwerk führt). Der Platzhalter (12 × 120 m), der in den Flussbrücken steckte, ist entfernt. Bachbrücke wie bisher ohne Flugzeug-Kollision; Flussbrücken unverändert.
- **Zickzack im Fluss:** Die 19,5-m-Höhenkarte kann die Bäche nicht abbilden (Rauten, gezackte Ufer). Uferlinie und Tiefenfarbe der Bäche kommen jetzt aus dem Querprofil, die Wasserfläche ist feiner abgetastet und legt sich über Gitterbuckel (nur Optik, `water_level_at` unverändert). Schaumflecken ziehen sich nach längerer Spielzeit nicht mehr zu Strichen.
- **Kartenrand/Horizont kantig und fleckig (offen seit M4.0):** Schläge, die nur noch wenige Pixel groß sind, laufen in die mittlere Feldfarbe aus (Gelände und Außenring). Auf dem PC des Testers (Forward+) noch zu prüfen.
- Tests: `structures/test_world_visuals` (Glättung, Brückenfahrbahn). Bilder `docs/screens_m4_7/` (`tools/screenshot_m4_7.gd`, OpenGL-Renderer, Stufe Mittel).

## Gefechtsstand und Arbeitsplätze (Teil A) (Branch gefechtsstand, `docs/arbeitsplaetze_konzept.md`)

- **PO-Änderung 21.12.2026 umgesetzt:** kein eigenes Gebäude – der Gefechtsstand ist ein abgegrenzter Bereich im hinteren Teil der ersten Halle (Holzboden, Bretterwand mit 2,8 m Durchgang und Regalen, drei Emaille-Lampen, Schild). Lagetisch in der Mitte, ringsum fünf Arbeitsplätze mit eigenen Requisiten (Schreibstube: Lagertafel, Fahrtenbrett, Eingangskorb, Telefon; Auswertung: Leuchttisch mit Luftbildern, Horchfunk-Empfänger, Zielkartei; Flugleitung: Bauplan-Brett, zwei Feldtelefone; Werkstattbüro: Wartungstafel, Zeichenbrett; Bereitschaft: Einsatztafel, Bank). Vorn bleiben 9,6 m Hallentiefe frei; Kollision nur an Wand, Regalen, Pulten, Lagetisch, Steckbrett. Rot bekommt dieselbe Aufstellung als Kulisse. Ohne Hallenmodell bleibt der Tisch an der alten Stelle.
- **Steckbrett** (`PegBoard`, `PegBoardVisual`): Namensschild aufhängen/abnehmen = `RoleService.request_take/release` (server-autoritativ), „KI“-Schild für freie Rollen, Schilder folgen `role_changed`. Aufklärung in der Partie übernehmbar (`RoleService.extra_human_roles`, `human_roles()`; der Vertragsstand ohne Gefechtsstand bleibt „nur KI“). `RoleCommand.PIN_TARGET` angehängt (Funk-Code am Ende).
- **Rahmen Arbeitsplatz** (`Workplace`, `WorkplacePanel`, `WorkplaceContext`, `Workplaces`, `PeriodTheme` aus `TableView` herausgelöst, `HallProps`): Interaktion E/A halten, Kamera-Schwenk 0,7 s, Kreidetafel + Aktenmappe im Zeitstil, Stempel, Esc/B/Weggehen schließt, Eingabe-Kontext PLAN wie am Tisch. Sichtbarkeitsregel je Ort (`Workplaces.CATEGORIES`). Tagesarbeit aus den bisherigen Mappenreitern (`RoleTabs.daily`), große Befehle werden am Pult abgelehnt.
- **Lagetisch-Modus** (`PlanningTable.lagetisch`, `StrategyMap.lagetisch`): Mappen zeigen nur Lagebild und große Entscheidungen (als Abstimmung), der Einsatzleiter behält seine Befehlstafel (Kopfgeld, Notreparatur, Sonderkonvoi, Schwerpunkt 2); Aufklärung bekommt eine Mappe für ihre Stimme; „Übernehmen“ nur noch am Steckbrett; Zeilen zur laufenden Lagebesprechung mit KI-Vorschlag und Frist. Ohne Gefechtsstand (Tests, Werkzeuge) bleibt der alte Planungstisch.
- **Lagebesprechung mit Abstimmung** (`Council`): Themen Großangriff, Forschungsrichtung, Schwerpunkt-Wechsel, Waffenstillstand (Angebot), Kapitulation (beendet die Partie). Anwesenheit am Lagetisch, KI vertritt Abwesende sofort, Frist 90 s, Gleichstand → Einsatzleiter. Einzelspiel ohne Wartezeit. Große Befehle der KI werden zur Frage, sobald Menschen Rollen halten (Hülle um die Handler, Sperre 5 min nach Ablehnung). Funk: Glocke und Ergebnis an alle.
- **Aufklärung steckt** (`ReconPins`): Feindziele erscheinen auf Lagetisch und 2D-Karte erst gesteckt (Spieler an der Auswertung oder Melder-KI nach 60 s; Startwissen sofort); das Wissen der Nation bleibt Quelle aller KIs, der Kniekarte und des Funks.
- **Laufzettel** (`Laufzettel`, Grundgerüst): Munition/Bomben, Flugbenzin, Instandsetzung, Ziele stecken – als Anfrage im `RequestBus` in den Eingangskorb der Empfänger-Rolle (Zettel liegen sichtbar im Korb); KI erledigt nach 20 s, Mensch am Pult oder über Y/N/U; Funkmeldung gesendet/erledigt/abgelehnt.
- Tests `roles/test_gefechtsstand.gd` (13: Steckbrett ↔ RoleService, Steckbrett-Interaktion, Sichtbarkeit je Platz, Tagesarbeit/große Entscheidungen, Lagetisch-Mappen, Abstimmung Einzelspiel/Anwesenheit/Frist/Gleichstand/Kapitulation/Server/KI-Routing, Stecken, Laufzettel KI+Mensch, Determinismus, Aufbau in der Halle); `match/test_match` nimmt Rollen jetzt am Steckbrett und arbeitet am Pult. Bilder `docs/screens_gefechtsstand/` (`tools/screenshot_gefechtsstand.gd`).

## Planungstisch 3D (Branch tisch-3d, `docs/planungstisch_konzept.md`)

- **Konzept** mit Kurzrecherche (RAF-Lageraum mit Plotter-Rechen, Raid-Blöcken und Sektoruhr; deutscher Gefechtsstand mit Lagekarte, Fähnchen, Holzfiguren, Seeburg-Tisch; Kartentisch der 1930er), Ablauf mit Rollen, Lesbarkeit, Maus/Controller-Belegung und Epochen-Stufen.
- **Diegetischer Tisch** `PlanningTable3D` (`ui/strategy/table3d/`): Holztisch (Poly-Haven-Bretter), Filz, Papierkarte `PaperMap` (einmal gezeichnet: Relief sepia, Flüsse, Straßen, nur der eigene Flugplatz, Planquadrate A–H/1–8, Doppelrahmen, Kartusche, Nordpfeil, Maßstab, Faltkanten; danach ImageTexture mit Mipmaps), Messinggewichte, Lineal, Mappenstapel, Stempel, Bankierslampe (SpotLight). Beim Öffnen schwenkt die Kamera aus dem Spielerblick auf den Tisch (0,9 s), die Spielfigur wird solange ausgeblendet, Flug-/Boden-HUD aus; Schließen stellt alles zurück.
- **Figuren** `TableFigures`: nur aus `NationView` (eigene Anlagen/Kolonnen/Platz, Schwerpunkte, **nur entdeckte** Feindziele und Plots). Freund Blau/eckiger Sockel, Feind Rot/runder Sockel; Formen je Art (Fabrik mit Sheddach und Schlot, Lager, Halle, Flak, Brücke, Kolonne, Staffel, Raid-Block mit Zahl-Täfelchen + Kurspfeil, Fähnchen mit Schnur); beschädigt = schief, zerstört = umgeworfen; Alter verblasst zur Holzfarbe, ab 10 min „veraltet“-Zettel. Je Art ein MultiMesh (17 Draw-Calls), Label3D nur für Täfelchen/Zettel/Auswahl. Plotter-Animation (anheben, gleiten, absetzen; neue Figuren nacheinander von oben), überlappende Figuren rücken auseinander.
- **Bedienung** `TableView` (Unterklasse von `StrategyMap`, gleiche Logik und Befehlswege `request()` → `RoleService.submit`): Projektion über die Tischkamera, Zoom senkt die Kamera (flacherer Blick), Aktenmappe mit Karteireitern je Rolle (wer führt), Rollenkarte „Was Sie hier tun können“, Vordrucke mit Nummer, Stempel „BEFEHL ERTEILT“/„ABGELEHNT – Grund“, Widerruf-Zettel (30 s), KI-Vorschlag als Notizzettel, Sektoruhr, Kreidetafel (Kriegskraft, Feindschätzung, Befehlspunkte als Striche), Info-Kärtchen mit Planquadrat. Controller zusätzlich Kreuz ←/→ = Figur wählen; Tastenleiste „Figur wählen“. Oberfläche skaliert ab 800 px Höhe (1080p: Faktor 1,35).
- **Epochen** `TableEpoch`: Tier I Kartentisch (jetzt), Tier II Plotting-Board (Plexiglas, Rechen, Telefon, lackierte Figuren; mit Forschung `tier2` bzw. künftigem Einsatzleiter-Upgrade `planning_table_2`), Tier III beleuchteter Lagetisch (nur Daten).
- **Rückfall:** Einstellung „Planungstisch: 3D-Kartentisch / Einfach (2D-Karte)“ (`[tisch] planungstisch`). Kniekarte unverändert. Logik der Dienste unverändert.
- Tests `ui_m4/test_planning_table_3d.gd` (öffnen/schließen mit Kamera, nur bekanntes Feindbild, Controller- und Mauskette bis RoleDesk, Projektion, Rückfall, Epochen, Tastenleiste); bestehende Tisch-Tests laufen jetzt gegen den 3D-Tisch. Bilder `docs/screens_tisch/` (`tools/screenshot_tisch.gd`).
- **Planungstisch 3D – Korrekturen (Branch tisch-fix):** (1) Papierkarte jetzt 4096² statt 2048² (Entwurf bleibt 2048, Zeichnung skaliert; einmal gezeichnet, Mipmaps, ~85 MB) plus anisotroper Filter 8× (`textures/default_filters/anisotropic_filtering_level=3`) – Schrift, Gitter, Straßen und Flüsse bleiben im stärksten Zoom scharf. (2) Licht: Bankierslampe 1,7 → 0,95 (Tier II 1,0), Lampenfarbe neutraler (1,0/0,94/0,85), Papier-Albedo und Textur-Faktor (0,9) gedämpft, Relief-Tönung neutraler – Karte nicht mehr ausgebrannt/gelb, Schummerung und Freund (blau)/Feind (rot) klar lesbar. (3) Lagerzeilen mit deutschen Warennamen aus einer zentralen Tabelle `Goods.NAMES`/`Goods.display_name()` (Flugbenzin, Ersatzbenzin, Bauholz, Munition 7,92, Munition 2 cm, Bomben 50/250 kg …), genutzt von `StrategyMap.stock_lines()` (3D-Tisch und 2D-Karte); die Kniekarte zeigt keine Warenzeilen. Test `test_stock_lines_german_names`. Bilder `docs/screens_tisch/fix_vorher_*.png` / `fix_nachher_*.png` (`tools/screenshot_tisch.gd … fix <out> <präfix>`).

## M4.4: F8 pausiert das Spiel (Branch m4-4-f8)

- **M4.4: F8 pausiert das Spiel:** Nach Foto und Telemetrie (Bild zeigt die Szene vor dem Dialog) hält F8 / View+Y das Spiel an (`SceneTree.paused` wie das Pausenmenü: Physik, Flugmodell, KI, Wirtschaft/SimClock, Partieuhr, Wind, Bodenaufträge; Master-Bus stumm), bis der Bericht gespeichert (Enter/A) oder abgebrochen (Esc/B) ist. Der Dialog zeigt „Spiel pausiert“. Danach läuft alles exakt weiter (Zeit der Pause wird nicht aufsummiert); war das Spiel schon im Pausenmenü, bleibt es dort. Speichern unverändert (PNG/CSV im Hintergrund). Bildraten-Statistik und Spitzen ignorieren die Pause. Mehrspieler später: `Feedback.pause_enabled = false` (Standard true). Test `ui/test_feedback::test_feedback_pauses_game`.

## M4.3 Paket 2 „Bodenpersonal, Schlauch, Animation, Sound“ (Branch m4-3-boden, `docs/feedback_m4_2_analyse.md` K6–K10)

- **K10 Funk-Ton wiederholt sich:** Ursache: jede Plot-Aktualisierung der Platzleitung (Kanal 7, alle paar Sekunden) schrieb über `RadioChannel.answer` ins Kanal-Log und löste den Empfangs-Ton aus (die Funkmeldungen im Feed waren gedrosselt, das Kanal-Log nicht). Jetzt: `answer(text, audible)` – neues Signal `logged` (jede Zeile, F8-Bericht) neben `answered` (hörbar); gleiche Zeile binnen 12 s bleibt still; Plot-Updates machen nur bei der ersten Meldung und der Eskalation (Priorität 2) ein Geräusch (`RadioRoleAdapter._plot_audible`); `RadioPanel` spielt je Art höchstens alle 0,6 s. Test `ui_ground/test_radio_sound_once_m4_3.gd`.
- **K9 Flak, Bomben, Gebäude:** vier neue Klänge (`flak_shot`, `flak_burst`, `bomb_impact`, `building_hit`; prozedural mit `tools/gen_audio_m4_3.py`, eigene Synthese, `real/<name>.ogg` ersetzt sie wie die übrigen). `SoundDirector` hört `ProjectileSystem.spawned/impact/ground_hit` und `OrdnanceSystem.detonated`: Flak-Schuss (je Geschütz höchstens alle 0,35 s), Detonation in der Luft (Granate verfällt oder trifft ein Flugzeug), Bombeneinschlag, Gebäudetreffer; Brandschleife (`fire`) an jedem brennenden Gebäude (`GroundFires`). Schalllaufzeit (Entfernung/343 m/s, höchstens 8 s, unter 150 m sofort), Dämpfung über den 3D-Spieler. Test `ui/test_sound_flak_bombs_m4_3.gd`.
- **K6 Gehen im Stand:** Zustand Tragen/Schlauch gilt nur bei Bewegung (> 0,2 m/s); im Stand neue Zustände `CARRY_IDLE`/`HOSE_IDLE` = eingefrorene erste Bilder der Trage-Zyklen (zur Laufzeit aus den Modell-Animationen erzeugt, `CrewCharacter.ensure_idle_poses`; ohne Modell-Animation Rückfall auf Idle). Test `crew/test_crew_carry::test_carry_pose_when_standing`.
- **K8 Schlauch:** Länge überall hart auf 12 m begrenzt: freies Ende am Boden wird zur Trommel nachgezogen, fährt der Wagen weiter (> 24 m) rollt sich der Schlauch ein, in der Hand zu weit (> 15 m) fällt er ein; die gezeichnete Kurve ist nie länger als der Schlauch. Schlauch etwas dicker (5 cm Radius). Munitionswagen: die Kisten auf der Ladefläche zeigen den Vorrat – bei leerem Bunker (K7) ist die Fläche leer, jetzt mit Funkmeldung. Test `crew/test_crew_carry::test_hose_never_longer_than_reel`.
- **K7 Bodenpersonal hängt:** Der genaue Hänger (Auftrag 28, Nachfüllen) ließ sich ohne Schritt-Diagnose im Bericht nicht nachstellen. Absicherung: `JobBoard` überwacht KI-Aufträge – ändert sich 120 s lang nichts (Schritt, Fortschritt, Sperrgrund, Position von Arbeiter und Ziel), wird der Auftrag entzogen und 60 s gesperrt (Signal `job_stalled`, Funkmeldung „… hing fest – abgebrochen, versuche es neu“); Nachfüllaufträge für Wagen werden abgebrochen (die Dispatch legt neu an). Fehlt der Vorrat, funkt das Personal klar „Bunker leer – warte auf Nachschub“ / „Tanklager leer – warte auf Nachschub“ (auch ohne Arbeiter, Erinnerung alle 2 min) statt still zu warten. Test `ai_ground/test_stall_m4_3.gd`.

## M4.3 „Paket 1 – Planungstisch, Funk und Karte im Cockpit“ (Branch m4-3-ui, `docs/feedback_m4_2_analyse.md`)

- **K1 Planungstisch unsichtbar behoben:** Die Strategiekarte hing direkt unter einer CanvasLayer – ohne Eltern-Control lösen Anker nie auf, sie blieb 0×0 (kein Hintergrund, Aktionsfeld bei x = −360 außerhalb des Bilds, kein Mausereignis). Jetzt folgt ihre Größe dem Viewport (gilt auch für „Karte ansehen“ am Boden). Alle Reiter inkl. Werkstatt › Ausrüstung (Jabo leicht/schwer) sichtbar und mit Maus **und** Controller bedienbar; lange Befehle brechen um. Controller wird vor der GUI-Fokus-Navigation abgefangen (vorher schob der linke Stick zugleich den Fokus): linker Stick Karte schieben (halb so schnell), LT/RT Zoom, LB/RB Reiter, Kreuz ↑↓ Befehl wählen, A ausführen/Ziel wählen, Y übernehmen/abgeben, B/Esc schließen.
- **K2 Tisch-Tastenleiste:** eigene Leiste in der Karte statt der Flug-Hinweise (Maus/Controller), Partieuhr in der Karte, Kopfzeile in Zeile 2 (kein Überlappen).
- **K3 Funk im Flugzeug:** Funkgerät mit Tab / L3 im Flug, Kanäle 1–8 in Seiten (←/→ bzw. `,` `.`, Pad LB/RB), Befehle/Anfragen, Antworten der Rollen-Kanäle als Zeile; Bodenpersonal in der Luft nur „Status?“/„Wetter?“. Solange offen, ignoriert das Flugzeug Pfeiltasten und LB/RB/Kreuz/A/B (Knüppel bleibt). Belegung ohne Konflikt mit Trimmung (B + Kreuz), Gas, Fahrwerk (dokumentiert in `core/input_bindings.gd`); L3 versehentlich bei weit ausgelenktem Stick öffnet nichts. L3-Debug entfällt (F3/Share).
- **K4 Kniekarte (PO-Entscheidung):** Papierkarte im Flug (Taste O, Pad B halten + Y): Platz, Gelände-Schummerung, Straßen, Flüsse, bekannte Ziele (Alter, verblassend), eigene Anlagen, Schwerpunkte – **ohne eigene Position**; Arcade: Option „Kniekarte: eigene Position“ (Standard aus).
- **K5 Umschauen:** Rechter Stick dreht Kopf/Kamera in Verfolger- und Cockpitblick und kehrt zurück (Test mit echter Eingabekette); bei Maus-Zielsteuerung gilt jetzt der volle Bereich (vorher zog die Maus-Rückkehr auf ≈ 54 %); ein mitgeklickter R3 zoomt/resettet nicht mehr bei weitem Stickausschlag; „Umsehen“ in der Tastenleiste (Controller). Die Ursache des Testerberichts ließ sich nicht eindeutig nachstellen (Eingabekette funktionierte) – wahrscheinlich Maus-Rückkehr bzw. R3-Klick.
- **K17 F1-Hilfe:** Beschriftungen überdecken die Tasten nicht mehr (Zeilen gekürzt, Test), neue Zeilen für Funk im Flug, Kniekarte, Umsehen. **K18:** Einstellung heißt „Radar (Kreiskarte, nur Arcade)“. **K20:** Bodenpanel mit Zeile „Ausrüstung“ (Jäger / Jabo leicht → Auftrag), Werkstatt-Reiter erklärt, wo Bomben gewählt werden.
- **Tests (neu):** `ui_m4/test_planning_table_ui.gd` (8), `ui_m4/test_radio_flight.gd` (6), `ui_m4/test_knee_map.gd` (5), `ui/test_freelook.gd` (4), `ui/test_help_layout.gd` (2). Werkzeug `tools/screenshot_m4_3.gd` (leichte Szene ohne 3D-Welt; Bilder `docs/screens_m4_3/`).
- **Offen:** Funk-Bestätigungston (Endlosschleife) bei Paket 2; Kniekarte ohne Zoom/Verschieben; Antwortton im Flug unverändert.

## Grafik Schritt 2 (Branch grafik-g2, `docs/grafik_schritt2.md`)

- **G5 Atmosphäre:** ein Atmosphärenmodell (Rayleigh + Dunst + Talnebel, Einfachstreuung analytisch, `world/sky/atmosphere.gdshaderinc`) für Gelände, Außenring, Wasser, Bäume, Gras, Platzflächen und Himmel; bläuliche Ferne, klare Luft über ≈ 1.500 m, Sonnenhof im Gegenlicht. Godots Nebel (Flugzeuge, Hallen) aus demselben Modell (`Atmosphere`). Gegner in Kampfentfernung weniger verdunstet als bisher (2 km auf 1.200 m: 5 statt 13 %). Himmel unter dem Horizont = Land durch dieselbe Luft (kein dunkles Band, Kartenrand weich bis 60 km). Ferner Boden ohne Glanz (weißlicher Streifen weg). Alle Stufen gleich.
- **G3 Schatten:** Hügelschatten, Horizont-AO und Geländenormalen für die feste Sonne einmal beim Laden auf der GPU vorberechnet (`TerrainBake`), Gelände mit eigenem `light()`. Schattenkaskaden je Lage (Mittel: Boden 300 m, Tiefflug 1.100 m, Höhe 300 m; vorher fest 800 m), neue Einstellung „Schatten“ Niedrig/Mittel/Hoch (2/4 Kaskaden, Atlas 2048/2048/4096, Filter hart/weich).
- **G6 Wolkenschatten** aus der deterministischen Wetterkarte (`CloudWeatherMap`) × 2D-Wolkenschicht auf Gelände, Gras, Bäumen, Platzflächen; einfache Wolken folgen der Wetterkarte und ziehen deterministisch aus `Weather.time`.
- **G7:** Hex-Tiling der Bodentexturen (Mittel Maßstab B, Hoch A + B) gegen das Kachelmuster in Wiesen, Makro-Variation.
- **F8-Bericht:** Zeile „Atmosphäre/Schatten wirksam“. Werkzeuge `tools/screenshot_atmo.gd`, `tools/shader_check.gd`; Bilder `docs/screens_grafik/g2_*`. Tests `world/test_grafik_schritt2.gd` (7), angepasst `test_sky_shaders`, `test_ground_lines`.
- **Leistung (geschätzt):** Mittel +0,4 … +1,5 ms (GTX 1660 ≈ 75–110 fps), Hoch +0,6 … +1,3 ms (RTX 3070 ≈ 84–110 fps am Boden mit volumetrischen Wolken).

## M4.2 „Balance und Feinschliff“ (Branch m4-2, `docs/m4_vertrag.md` §12)

- **Balance (a)–(d) mit der Nachschub-KI** (`tools/balance_check.gd`, 5 Seeds, beide Nationen): ungestört alle Lager 25–90 %, keine Fehlmengen, 50-kg-Bomben am Platz nie unter 5; Raffinerie zerstört + Kolonne verloren → Depot < 2.000 l nach 12–13 min, Ersatz-Kolonne nach 14–17 min, der Platz tankt Ersatz nach 17 min (Leistung ×0,90 getestet); zwei verlorene Bunker-Kolonnen → 14–27 min Teilbeladung. Nachschub-KI mit Verbrauchsschätzung und Ankunftsprognose, Vorrang Treibstoff, Flugzeugwerk nur mit Reserve-Kolonne; Regel Flugbenzin-Reserve 2.000 l am Platz-Tanklager; 4 Kolonnen je Nation; Lager- und Fabrikdaten (Tabelle §12.1).
- **Spielerlebnis** (`tools/player_events.gd`, auch mit echten Flügen `--echt`): neue Funkmeldungen (Angriff befohlen – Sammeln, Aufklärer startet, Ziel entdeckt, Horchdienst: Feind sammelt, Schutzphase vorbei, Lagebesprechung, Posten ausgefallen, Kisten geborgen); Plot-Meldungen je Verband höchstens alle 2 min (vorher alle 10 s bei kreisenden Aufklärern). Erstes sinnvolles Ereignis nach 1 min (vorher 19 min im Zeitraffer), längste Pause mit echten Flügen 3,6 min.
- **Feinschliff:** Wald-Halt fährt bis zum Waldrand, Kolonnen bergen Kisten aus Wracks, Beobachtungsposten sind zerstörbare Bodenziele (Sandsack-Stellung), Gelände-Relief auf der Strategiekarte, „KI-Vorschlag erneuern“ auch bei menschlicher Rolle, Platzleitung vor Ort +25 % Bautempo, M4-Statics in `AppShutdown.release_statics`.
- **Hänger:** erstes Aussteigen 72 → 19 ms (HUD-Schriften im Ladebildschirm eingerichtet, Funk-Hinweis-Umbruch linear); F8-Bericht markiert Sitzwechsel und F8-Speichern; Bildschirmbild asynchron, PNG/CSV im Hintergrund.
- **Tests:** `economy/test_balance_m4_2.gd` (fast + slow), `economy/test_m4_2_features.gd`, `match/test_player_events.gd`; Diagnose `tests/diag/seat_switch_diag.gd`. `economy/test_economy_core::test_perf_75min` schwankt im Container stark (M4.1 und M4.2 je 840–1.180 ms bei Grenze 1.000 ms, abhängig von der Last des zweiten Agenten); einzeln nachgeprüft grün (881 ms). fast 612, slow 24/24 grün.

## M4.1 „Feedback M4.0“ (Branch m4-1, `docs/feedback_m4_0_analyse.md`)

- **H1/H2 Splitterschutzwälle statt brauner Quader:** Die Wirtschaftsgebäude am Platz waren Farbquader ohne Kollision – Wagen fuhren hindurch, die Figur stand darin, der Tankwagen blieb hängen; vor Halle 1 stand zusätzlich ein 12 m hoher Kasten (Platzhalter des Gebäudes `hangar` über dem M3-Modell). Jetzt `world/structures/earth_berm.gd`: U-förmiger Erdwall (2,0 m hoch, Krone 0,7 m, Fuß 3,2 m, Low-Poly, flach schattiert) mit Grasnarbe oben und Erdflanken aus dem Gelände-Array (`berm.gdshader`, Stufe Niedrig nur Farbe). Öffnung nach Osten zur Fahrspur, Bucht 15 × 6 m (Tankwagen) bzw. 14 × 6 m (Munitionswagen); Fahrspur x = −74, Abstellplätze, Hallen und Personalplatz bleiben frei. Kollision je Abschnitt als konvexer Körper (WORLD, Gruppe `solid_obstacle`), Fußflächen als GroundNav-Hindernis, auch headless; zerstört abgesackt. Tanklager, Bunker und Halle (M3-Modelle mit Kollision) bekommen keinen zweiten Körper mehr (nur Rauch/Brand), Flak-Stellung als Ringwall mit Zugang, übrige Platzbauten (Flak-Lager, Bauhof, Institut, Neubauten) als Bretterschuppen mit Kollision. `revetment.tres` Grundfläche 21 × 12 m (Splitterschutz-Zone).
- **Aussteigen nie mehr gefangen:** Ursache im Bericht „kann nicht aus fahrzeug steigen“ war der Beifahrersitz – das Fahrzeug fragte nur den Fahrersitz ab, die Halte-Taste wirkte dort nie. Jetzt werden beide Sitze abgefragt. `SeatService.exit_position` prüft den Aussteigepunkt (Kapsel gegen Welt, Wagen, Flugzeuge, Wracks) und sucht sonst bis 6 m um das Fahrzeug (Einstiegsseite, Gegenseite, hinten, vorn, schräg); notfalls wird ein Bodenfahrzeug bis 4 m freigestellt.
- **H6 Tankwagen mit angekoppeltem Schlauch:** harte Sperre im Fahrmodell (`GroundVehicle.drive_locked`, Tankwagen: Schlauch angekoppelt → Feststellbremse, für Spieler und KI; Befreien/Umsetzen setzt dann aus). Ruft der Spieler den Tankwagen (Volltanken, Tankwagen rufen, zu mir), während er eine andere Maschine betankt, meldet der Tankwart „Tanke gerade Blau 2 – komme danach.“, merkt den Auftrag vor und kommt nach Abkoppeln und Einrollen („Bin frei, komme jetzt.“); wer den Wagen gerade hat, fährt direkt weiter statt erst zum Stellplatz. Der Mechaniker am angekoppelten Schlauch wird nie abgezogen, und ein Tankwagen bedient nur einen Tank-Auftrag zugleich (vorher rissen sich zwei Mechaniker den Wagen weg: Kreisen, Stehenbleiben).
- **H3:** Der Bericht war irreführend – getestet wurde die Partie gegen Rot, Bericht und Ereignisse nannten sie „Freies Spiel/Luftkampf“. Jetzt `Feedback.scenario_label`. Im Freien Spiel sind keine Partie-Dienste, keine Partieuhr und keine M4-Bauten aktiv (Test).
- **H4 Beenden → Hauptmenü:** Im Pausenmenü gibt es kein „Beenden“ mehr, das das Programm schließt; „Partie beenden“ (bzw. „Spiel verlassen“/„Tutorial verlassen“) fragt nach und führt ins Hauptmenü (`Game.to_main_menu`). Partieende-Bildschirm mit Auswahl „Zum Hauptmenü“ / „Weiter zusehen“. Nur „Spiel beenden“ im Hauptmenü schließt (Rückfrage, `AppShutdown.release_statics`). Das Hauptmenü setzt beim Start alle Spiel-Statics zurück (`AppShutdown.reset_session`), danach startet die nächste Partie sauber.
- **H5 Controller in Menüs:** `MenuList` wertet Steuerkreuz/A/B direkt aus (unabhängig von der Belegung) und den linken Stick mit Flankenerkennung und Wiederholung beim Halten (vorher löste jedes Stick-Ereignis über der Totzone einen Schritt aus, der Fokus raste durch die Liste). Gilt für Hauptmenü, Einstellungen (Regler/Auswahl mit links/rechts), Pause, Rückfragen und Partieende.
- **Tests (neu):** `crew/test_exit_m4_1.gd` (Beifahrersitz, blockierter Einstieg, eingemauerter Wagen), `ai_ground/test_truck_busy_m4_1.gd` (Funkruf während Betankung: Warteschlange, Funk, kein Weg mit Schlauch, kein Kreisen, kein Befreien; Sperre im Fahrmodell), `match/test_m4_1_airfield.gd` (Wälle mit Kollision, Wagen frei, Fahrspur/Abstellplätze frei, Wegsuche, Figur/Wagen bleiben vor dem Wall, Freies Spiel ohne Partie-Teile), `ui/test_m4_1_menu.gd` (Fokuskette mit Pad und Stick, Pause/Partieende ins Hauptmenü, zweimal Partie starten/beenden ohne Fehler). Diagnose `tests/diag/turnaround_vehicles_diag.gd … partie`, Bilder `tools/screenshot_m4_1.gd` → `docs/screens_m4/`.
- **Offen:** Im Partie-Modus kreist der Munitionswagen am Abstellplatz 2 weiterhin hinter dem Leitwerk, bevor er zur Klappe einfährt (M3.17-Anfahrt „hinter dem Heck queren, gerade einfahren“ in der 18-m-Lücke zur Nachbarmaschine) – tritt mit und ohne Wälle auf und ist nicht Teil dieses Laufs.

## M4 Integration (Branch m4-i, `docs/m4_vertrag.md` §6/§7/§10) – Entwurf

- **Partie gegen Rot** (Hauptmenü „Partie gegen Rot“, Direktstart; Rückfall `--szenario=luftkampf` bzw. „Freies Spiel“ = M3-Luftkampf, Tutorial unverändert). `world/match/match_setup.gd` legt alle M4-Dienste in fester Reihenfolge an: SimClock → Bodenziele → Bomben → Wirtschaft (Gebäude-Ids in Dateireihenfolge) → Kolonnen → Bautrupps → Partie → Brände (CONVOY 900) → Aufklärung (+ Startwissen) → Rollen/Anfragen (COMMANDS 0/1) → Funkmeldungen → Handler W → A (OrdnancePlanner) → RoleDesk (COMMANDS 10) → je Nation NationAI (BRAINS 0) und Staffelplaner (BRAINS 1). Einstellungen `[m4] tempo/zeitlimit/seed/rot_ki/blau_ki` bzw. `--tempo= --zeitlimit= --seed= --rot-ki= --blau-ki=`.
- **KI-Maschinen fliegen Sorties:** `MatchScenario` (Rot 4, Blau 2 KI-Jäger, abgestellt mit Startsperre `AirfieldPhases.launch_hold`), `SortieDispatcher` teilt freie Maschinen den Sorties des Staffelplaners zu (`Sortie.aircraft_ids`), bestellt Bomben beim OrdnancePlanner, lässt über dem Platz sammeln, ab EN_ROUTE fliegt `GroundAttack`, danach Rückflug und Landung. Keine Bodenleitung/Patrouille mehr in der Partie; der M3-Zufallsalarm ist durch den Alarmstart der Platzleitung ersetzt (F9 bleibt Debug).
- **Kontingent:** jede Maschine in der Welt hält eine Maschine aus dem `AircraftPool` (Start 7 je Nation), Verlust bucht ab (`SpawnManager.lost_hook`), Neustart nur mit freier Maschine (`SpawnManager.spawn_gate`, Wiederholung alle 15 s); der Spieler übernimmt sonst einen abgestellten KI-Piloten (`PilotAssignment`), Meldung „Keine Maschine frei“.
- **Bodenbetrieb ↔ Wirtschaft:** Tanklager und Munitionsbunker eines Platzes sind die Lager der Wirtschaft (`AirfieldOps.preset_depot/bunker`), Tank- und Munitionswagen sind Bodenziele (`VehicleTarget`, Splitterschutz im Wall), neue Maschinen bekommen die erforschte Flügelwaffe (`WeaponUpgrades.equip_best`). Trägheit mit Außenlast (`StoresState.stores_inertia` in `Aircraft._current_inertia`).
- **Welt:** Gebäude (`StructureVisuals`), Kolonnen (`ConvoyVisual`, 6 km), Straßen (`RoadsVisual`), Flak 2 cm (`FlakBatteries`).
- **Planungstisch** in der ersten Halle von Platz Blau („E halten: Planungstisch“): Strategiekarte mit Reitern je Rolle (Maus und Controller), KI-Vorschlag, Übergabezettel-Auswahl (wie bisher/sparsam/aggressiv); neuer Eingabe-Kontext `PLAN` (Figur steht, Maus frei). Am Boden **Karte ansehen** mit M / Pad X (nur ansehen).
- **Funk 1–8:** Kanäle 5 Werkstatt, 6 Nachschub, 7 Platzleitung, 8 Einsatzleiter im Funkgerät (←/→ blättert), `RadioRoleAdapter` (KI bzw. Anfrage an den Menschen am Tisch). Grobe Funkmeldungen der Wirtschaft im Meldungsfeld (ohne Zahlen).
- **HUD:** Partieuhr („Schutzphase · noch 7 min“), Anfragen mit Kurzbefehl **Y annehmen / N ablehnen / U KI entscheidet** (statt J/N/K – J und K sind im Flug belegt), Schwerpunkt-Ring/Auftragsziel im Flug, Partieende-Bildschirm. Übergabezettel beim Einsteigen, Bericht „was die KI getan hat“ nach dem Aussteigen.
- **Messung:** Partie im Zeitraffer 75 min Tempo schnell, Seed 1: Ende Zeitlimit, beide Seiten greifen an (5 bzw. 4 Bodentreffer), 13 Kolonnen angekommen, beide Nationen Stufe II, gleicher Log-Hash in zwei Läufen, ≈ 2 s Rechenzeit. Echter KI-Jabo-Angriff in der Partie: Bomben in ≈ 110 s geladen, Raffinerie nach ≈ 8 min beschädigt. Bildkosten der M4-Systeme (Hauptthread, 2-Kern-Container, Kolonnen unterwegs, Maschinen abgestellt): Mittel 0,46–0,49 ms, Spitze 2,0–3,2 ms (Gebäude-Darstellung 0,12, Flak 0,10, Kolonnen 0,07, SimClock 0,03 ms im Mittel). Tests: fast 590/590, slow 23/23.
- **Saubere Schnittstellen statt Notbehelfe:** `RoleService.handler_of/wrap_handler` (RoleDesk liest keine privaten Felder mehr), `ConvoyService.cancel(id)` (ConvoyCancel delegiert), Begleitschutz sucht den Schützling nur in der eigenen Nation.
- **Selbsttest:** `MatchSelftest` spielt eine komplette Partie in der echten Hauptszene im Zeitraffer (fester Seed, Sorties wirken abstrakt) und prüft Fehler im Log, reguläres Ende, Angriffe beider Seiten, Kolonnen und Log-Hash; `tools/match_selftest.gd [--seed=] [--zweimal]`. Tests `tests/suites/match/test_match.gd` (fast: Dienste/Hooks, Planungstisch, Sortie startet echte KI-Maschine, 35-min-Zeitraffer; slow: 75 min zweimal mit gleichem Hash, Bildkosten der M4-Systeme, echter KI-Jabo-Angriff).

## Schadensmodell Teil 2 (Branch schaden-2, `docs/recherche_schadensmodell.md` P8, P5, P7)

- **KI-Duell-Regression behoben (P8):** Ursache belegt mit der neuen Diagnose in `ai/test_duels` (`DUEL_DMG=n` Zustand alle n Ticks, `DUEL_VERBOSE` mit „sichtbar beschädigt ab … nach … Treffern, danach +… Treffer, Ursache“): Die KI feuerte nach dem ersten sichtbaren Schaden weiter (+50 bis +200 Treffer je Duell), Abschüsse kamen verzögert über Kühler/Öl. Die „Bodenkollisionen“ waren beschossene Flugzeuge: Motor trocken nach zerschossenem Tank (zählte nicht als Abschuss, Wrack glitt in den Boden, Seed 1009) bzw. klemmendes Höhenruder (Seed 1002).
  - `DamageModel`: `observed_flags()`/`observed_plume()` = nur Sichtbares (Glykol-/Öl-/Kraftstofffahne wie `DamageFx`, Flammen, Propeller steht, Teil ab, Pilot ausgestiegen), `needs_return()` (eigener Systemschaden). Motorstillstand nach Treibstoffverlust aus zerschossenem Tank = Abschuss (Ursache Motor); klemmendes Ruder und Tank ≤ 50 % = verzögert kritisch (Kredit bleibt).
  - `AIPerception`: Einschätzung je Kontakt intakt/geschwächt/todgeweiht (Flammen, Propeller steht, Pilot raus), todgeweihte Ziele nur ohne Alternative, geschwächte leicht bevorzugt.
  - `AIPilotBrain`: neuer Zustand **Beobachten** (todgeweihtes Ziel 15 s nicht beschießen, in Verfolgerlage bleiben, nicht steiler als 0,3 hinterher, ≥ 500 m über Grund), **beschädigt heimfliegen** (Rückzug bei Systemschaden, Gas 0,65 und nach Kühlmitteltemperatur), mit Feind am Heck erst ausweichen, **Bodenabstand beim Verfolgen** (unter 2,5 × `ground_margin` nicht weiter sinken), **Aussteigen** nach 12 s Brand oder aus einem aussichtslosen Wrack (≥ 2 schwere Schäden unter Beschuss). `AirfieldPhases.needs_rtb` nutzt `needs_return()`.
  - Duell-Test: Aufschlag eines beschossenen Flugzeugs (Kredit des Gegners gültig) zählt wie im Spiel als Abschuss und wird eigens ausgewiesen; neu „Treffer je Abschuss“.
  - **Messung:** flach 10/10 (Ø 104 s, 69 Treffer je Abschuss, davon 1 Aufschlag nach Beschuss), Hügel 10/10 (Ø 101 s, 57), Veteran gegen Rekrut 10:0, keine Bodenkollisionen (vorher 9/10, 7/10, 8:0, Ø 120 s, ~140 Treffer). Treffer je Abschuss bleiben über main (33), weil Duelle fast nur von 6 Uhr geführt werden (Rückenpanzer, Zieltabelle 6 Uhr 35 mit verzögerten Folgen).
- **P8 Abstimmung Ursachenverteilung (MG 7,92 verteilt, Ziel §4.12):** Brand 24 % (vorher 26), Pilot 23 % (vorher 16) über `DamageProfile.pilot_dmg_add` (+5 HP je Körpertreffer, wirkt relativ stärker beim Gewehrkaliber) und B-Patrone Brand 0,20 → 0,18. Mediane im Band (`test_ttk` STRICT grün: 7,92 verteilt 31,7, 6 Uhr 38,2, Cockpit 8,4; 12,7 mm verteilt 9,5, Pilotanteil 12,7 mm jetzt 38 %).
- **Schadensskizze mit Bauteilen (P8, PO: Arcade mehr Rückmeldung):** `WeaponPanel` zeigt im Arcade-Modus alle 20 Bauteile (Integrität als Farbe, Trefferblitz je Teil, abgetrenntes Teil als roter Umriss) und Systemlampen (MOT, KÜHL, ÖL, FW, TANK, BRAND, SEIL, MG; gelb/rot). Realistisch bleibt die Zonen-Skizze mit Instrumenten-Lampen (Motor, Kühler, Öl, Fahrwerk). Bild `docs/screens_schaden/hud_skizze_arcade_realistisch.png` (`tools/screenshot_schaden_hud.gd`).

## Schadensmodell Teil 1 (Branch schaden-1, `docs/recherche_schadensmodell.md` P0–P4, P6)

- **P0 Messbasis:** `tests/ttk_sim.gd` – Treffer bis Abschuss als Monte-Carlo mit festen Seeds (gerade Schussbahnen mit Gauß-Streukreis 1 m gegen die Hitboxen, Anflüge 6 Uhr, 6 Uhr +15°, seitlich, frontal, oben, gezielt Motor/Cockpit). Abschuss = zerstört oder ohne weitere Treffer binnen 120 s kampfunfähig (Vorausrechnung mit Zustandskopie `DamageModel.get_state/set_state`, Kühlmodell M3.11 bei Vollgas), Tanks 60 %, gruppierter Median. Test `damage/test_ttk.gd` (400 Läufe, streng: Median ±15 % bzw. im Zielband), Diagnose `tests/diag/ttk_diag.gd`.
- **P1 Geschossarten und Gurtung:** `AmmoDef`/`Belt` als Daten (`weapons/data/ammo/`, erzeugt von `tools/make_ammo_data.py`): 7,92 mm SmK-Leuchtspur/SmK/PmK/B-Patrone, 12,7 mm Brand-Panzer (mit/ohne Leuchtspur)/Panzer, 20 mm Spreng-, Brandspreng-Leuchtspur-, Panzer- und Minengeschoss. Durchschlag ∝ (v/v_ref)^1,4, Wucht ∝ (v/v_ref)², Sprengradius 0,12·Ladung^(1/3), Brandchance je Art × (0,5 + Dampfanteil). Standard bleibt das MG 7,92 (Gurt SmK-L/PmK/SmK/PmK/B, Leuchtspur weiter jeder 5. Schuss). Waffen `hmg_127`, `mgff_20`, `mgff_m_20` mit `research_key`; **Upgrade-Hook** `WeaponCatalog` (`unlock`, `available`, `equip`) und `WeaponSystem.set_mount_weapon` (Loadout wird je Flugzeug kopiert). `DamageModel.apply_projectile(hit, ammo, …)` liefert ein `DamageEvent` (M4-Vertrag §2.2: `target_kind` AIRCRAFT, `part` = Bauteil, `weapon` = Geschossart, Flags FIRE/DETACH/KILL; Zufall aus hash(Schütze, Schuss)), `apply_damage_event(ev)` als Eingang (Bomben).
- **P2 Systeme:** Kühler (Glykolleck → weniger Kühlung und Wärmekapazität im Kühlmodell → Überhitzen → Motorschaden; 2 MG-Treffer: fest nach ≈ 95 s Vollgas), Öl (Leck, ohne Öl fest nach 20–40 s; ersetzt das feste 90-s-Festfressen), Steuerseile je Achse (Querruder links/rechts, Seiten-, Höhenruder einzeln lose oder klemmend; Höhenseil weg = Abschuss, neue Ursache `CONTROLS` „Steuerung“), Fahrwerk je Seite (trägt nicht → Bauchlandung), Waffen je Seite (schweigt). Motor durch Feindbeschuss fest = Abschuss (Ursache Motor). Kredit „verzögert kritisch“ für Kühler/Öl/Brand/Seil. Fahnen nach Farbe: Glykol hellweiß am Kühler, Öl grau-bräunlich, Kraftstoff hell, Brand dunkel, Stärke nach Leckrate. **Pilot verwundet:** `ui/combat/wound_overlay.gd` (pulsierender roter Rand, Schreckblitz je Treffer, Blut am Kabinenglas nur mit der neuen Einstellung **„Drastische Darstellung“** – Standard An –, Sternbruch bei Haubentreffer, Ölfilm bei Ölleck).
- **P3 Bauteile und Struktur:** `DamageLayout` mit 20 Bauteilen (Haut = Lochfläche, Holm = Bruchlast) und 14 Systemen. Wuchtgeschoss: Loch, Holm nur wenn die Bahn ihn kreuzt, Systeme entlang der Bahn mit Durchschlagsrechnung (Rückenpanzer 8 mm als Platte, Motorblock, Weg im Inneren bremst). Spreng/Mine: Zündung an der Haut (Mine 0,15 m dahinter), Holme im Umkreis 2 r, Systeme 3 r, Splitterkegel, Stoffruder: Kontaktzünder teils blind. Lochfläche → Auftrieb/Widerstand je Fläche (3 Minen ≈ +0,24 m² Cd·A), Holm → Bruchlast je Teil (5–12 g), Riss unter 30 %, Abtrennung mit Kaskade, fehlende Masse hebt das Gewicht an ihrer Stelle auf (Rollmoment). Die **Summenregel `structure_hp` (Zelle bricht ohne sichtbaren Grund) entfällt**. Die 7 Zonen bleiben Fassade (HUD, KI, Reparatur, `to_array`): Flügel/Leitwerk werden aus den Bauteilen abgeleitet, alte Zonen-Treffer verteilen sich auf die tragenden Teile.
- **P4 Modellschnitt** (`art/scripts/cut_damage_parts.py`, Python/numpy auf den fertigen GLBs, ohne Blender und ohne Neu-Bake; `build_game_aircraft.py --build` ruft es auf): Flügel je Seite Wurzel / Außenflügel / Spitze (`wing_L` → `wing_outer_L` → `wing_tip_L`, Querruder und Abzeichen am Außenflügel), Höhenleitwerk und Höhenruder links/rechts, Flosse aus dem Rumpf gelöst (mit Seitenruder), Kabinendach. 14 Bruchkappen (gezackter Querschnitt + Holmstummel, `M_BreakEdge`, 1.818 Dreiecke), im Spiel versteckt; `rig.json` → `damage_parts`.
- **P6 Abtrennung:** `AircraftBreakup` trennt jedes Bauteil nach dem Server-Zustand ab (oberstes Teil der Kaskade als ein Trümmerstück mit Kindern, Bruchkappen sichtbar, Impuls deterministisch je Flugzeug/Teil); höchstens 24 Trümmer. Sichtprüfung `tools/screenshot_schaden.gd`, Bilder `docs/screens_schaden/`.
- **Messung** (400 Läufe, Median / Ziel §4.12): 7,92 mm verteilt 32,4 / 30, 6 Uhr 37,5 / 35, gezielt Motor 10,8 / 10, Cockpit 10,5 / 10; 12,7 mm 10,1 / 11, 12,4 / 13, 3,6 / 4, 4,0 / 3; 20 mm HE 3,7 / 4, 3,7 / 4, 1,5 / 2, 1,6 / 1,5; 20-mm-Mine 2,5 / 2,5, 2,8 / 3, 1,9 / 1,5, 1,3 / 1.
- **Tests:** neu `damage/test_ttk.gd`, `test_ammo.gd`, `test_damage_parts.gd`, `test_breakup_parts.gd`. Angepasst (altes Verhalten festgeschrieben): `test_zone_engine` (Ölleck statt 90-s-Timer, Motor zerstört = Abschuss), `ai/test_pursuit_fires_and_hits` (verzögert kritisch zählt), `weapons/test_damage_mul_and_density` (Füllbox-Faktor nur im alten Pfad ohne Gurt).
- **Offen:** Die slow-Suite `ai/test_duels` ist rot (flach 9/10 Abschüsse mit 1 Bodenkollision, Hügel 7/10, Veteran gegen Rekrut 8:0 mit 1 Bodenkollision; auf main 10/9/10:0). Abschüsse kommen verzögert und die Duelle dauern länger (Ø 120 statt 73 s) → KI-Abstimmung in P8 (beschädigt heimfliegen, Rauch = Ziel geschwächt). Es folgen P5 (Loch-Shader) und P7 (Netz: Bauteil-Zustand/HitEvent, bis dahin nur die Fassade über `to_array`).

## M3.18 „Feedback M3.17“ – Flug und Darstellung, Gruppe B (Branch m3-18-flug, `docs/feedback_m3_17_analyse.md`)

- **G5 Ruckler „Vegetation 8–13 ms“** (alle Berichte, auch auf 3.000 m und zu Fuß): Ursache war der 0,2-s-Takt der Vegetation, der jedes Mal alle ~500 Zellen der Sichtweite prüfte (Abstand mit Höhenabfrage je Zelle) und fällige Aufbauten erledigte – fünf Spitzen je Sekunde, egal wo. Jetzt läuft je Bild ein Zeiger über die Zellen (nächste zuerst) mit 0,9 ms Budget; MultiMesh-Gruppen entstehen je Art, Kollision je 64-m-Block als eigener Körper (statt bis 1.300 Zylinder in einem Körper), Zellhöhen aus einem einmal im Hintergrund gerechneten Raster, nach einem fertigen Umlauf erst ab 12 m Kamera-Weg ein neuer, Nah-Auswahl nur aus den Zellen im Umkreis. Zell-Aufgaben nach Kernen (16 Kerne: 3). `TreeObstacles` zählt eine Zelle erst als „mit Körpern“, wenn alle Blöcke hängen. Messung `tests/diag/vegetation_perf_diag.gd` (Stufe Hoch, 144 Hz, je 30 s, Hauptthread-Zeit von `Vegetation._process`, Bilder > 1,5 ms / p99): Tiefflug 30 m über Grund 149 → 14 / 5,9 → 1,0 ms, 3.000 m 149 → 2 / 2,5 → 0,9 ms, zu Fuß 150 → 3 / 4,0 → 0,9 ms (verbliebene Ausreißer: Verdrängung durch die Arbeiter-Threads im 2-Kern-Container; CPU-Zeit max. 1,8 ms). Nach 10 s am Platz 244 statt 98 Zellen fertig.
- **Startphase** (Spitzen 50–100 ms in den ersten 10 s): neuer **Ladebildschirm** (`world/load_cover.gd`) – Bild 1 zeigt „Lade Gelände …“, Bild 2 baut die Vegetation in Sichtweite blockierend und parallel auf (`Vegetation.warm_up`, jetzt mit allen MultiMesh-Gruppen und Kollisionen ohne Budget), danach zeichnet die Welt hinter der Abdeckung weiter (Pipelines von Bäumen, Gras und `ShaderWarmup`), bis die Vegetation fertig ist und 10 Bilder ruhig waren (höchstens 10 s). Spitzen dieser Zeit tragen im F8-Bericht die Marke „Ladebildschirm“. Messung: danach 10 s im Stand ohne Vegetations-Bild > 1,5 ms (Aufbau 540 Zellen im 2-Kern-Container 9 s, bei 16 Kernen ≈ 1–2 s).
- **F8-Bericht:** Spitzenliste nicht mehr bei 48 gedeckelt (die ältesten fielen heraus, es stand immer „48“). Gezählt werden alle Spitzen der 60 s, die Liste hält die 256 längsten; neue Zeile „Ursachen (…): Vegetation n, nicht markiert m, …“.
- **G4 Bäume springen:** Hauptursache war der Nahring LOD0↔LOD1 – er lag auf dem Bezugspunkt der Nah-Auswahl und sprang alle 25 m, ein ganzer Kranz Bäume in 85–110 m wechselte auf einmal das Modell. Jetzt wählt die CPU bis 155 m aus, der sichtbare Ring folgt im Shader stetig der Kamera. Beide Wechsel (LOD0↔LOD1 über 25 m, LOD1↔LOD2 über 70 m um 380 m) blenden per Bildschirm-Dither über: jede Stufe zeichnet nur ihren Anteil der Pixel, die Anteile ergänzen sich pixelgenau (bei 300 km/h ändert sich ein Baum je Bild um ≤ 2,3 %). MultiMesh-Gruppen einer Zelle mit Hysterese (anlegen 20 m, abbauen 70 m außerhalb der Blende); Plätze je Zelle aus festem Seed – ein Neuaufbau setzt jeden Baum an dieselbe Stelle. LOD-Abstände rechnen auch im Schattenpass von der Hauptkamera (`MAIN_CAM_INV_VIEW_MATRIX`). Messwerkzeug `tools/screenshot_m3_18.gd` (feste Kamera, nur die Auswahl bzw. der Wechselradius rückt): Nahring M3.17-Verhalten 37 Sprung-Pixel, größter 8×8-Block 17 %, M3.18 1 Pixel / 1 %; LOD1↔LOD2 im OpenGL-Bild ohne sichtbaren Unterschied. Bilder `screens_m3/m3_18_nah_*`.
- **G6 Flugzeug neigt immer nach links:** Propellerwirkungen gegen reale Werte geprüft – Rückdrehmoment (700 kW / 1.500 U/min ≈ 4.460 N m, Bf 109 E ≈ 5.000 N m), P-Faktor und Drall am Seitenleitwerk passen; es fehlte aber, dass die Flügelwurzeln im Strahl einen Teil des Dralls wieder aufrichten (Rollmoment nach rechts gegen das Rückdrehmoment, `wing_swirl_recovery` 0,4). Die festen Trimmkanten (am Boden gebogen wie bei Bf 109/Hurricane) sind jetzt auf den **Reiseflug** eingestellt (70 % Leistung, ≈ 410 km/h, `prop_rigging_power`) statt auf Vollgas bei 380 km/h. Neu **Seitenruder-Trimmung**: Entf / Ende (frei belegbar), Controller in der Luft **B halten + Steuerkreuz ← / →** (Fahrwerk und Notausstieg übers Kreuz ruhen, solange B gehalten wird), Grundausschlag bis 20 % (`FlightAssist.RUDDER_TRIM_RANGE`), `PilotIntent.rudder_trim` (Index 10). Trimmanzeige mit zwei Zeilen „H“ (Höhe) und „S“ (Seite); Arcade gleicht weiter selbst aus (Anzeige „auto“). Messung `tests/diag/trim_diag.gd`: Reiseflug ohne Eingabe Rollrate +0,07 °/s (vorher +1,9 °/s nach rechts), Vollgas-Steigflug (Ziel 214 km/h) −3,4 °/s bzw. 5,8 % Querruder zum Halten (vorher −4,0 °/s / 6,8 %), mit Seitentrimm nach der Kugel −2,3 °/s / 3,9 %, mit Seitentrimm +0,48 (Kugel leicht daneben, Schiebewinkel −1,4°) −0,2 °/s ohne Querruder; Gleitflug im Leerlauf +0,85 °/s. Im Steigflug bleibt wie im Original ein leichter Linksdrall.
- **Tests:** `ui/test_frame_spikes.gd::test_spike_count_not_capped`, `physics/test_trim.gd` (Seitentrimm-Kommando, Rollrate im Reiseflug ~0, Eingabe/Pad/Anzeige). `world/test_floating_origin.gd`: Grenze der Bahnabweichung 1 → 2,5 cm (bitgleich ohne Verschiebung; mit Verschiebung verstärkt der Regler Rundungsunterschiede der 32-bit-Lagen, durch die geänderte Propellerphysik jetzt 13,8 statt 4,6 mm).

## M3.17 „Feedback M3.16“ – Flug und Darstellung (Branch m3-17-flug, `docs/feedback_m3_16_analyse.md`)

- **F1 Zoom** („zomm geht nicht“, Controller, Realistisch): Realistisch hatte ohne Visier-Upgrade keinen Zoom. Jetzt Blick-Zoom ×1,5 (`ZoomRules.EYE_ZOOM`), mit Visier stärker; nur die Lobby-Option „nie“ schaltet ab. Mausrad ändert auch den Abstand der Verfolgerkamera. „Zoom (halten)“ steht im Flug immer in der Tastenleiste, Hilfe mit Kameraabstand.
- **F3 Höhenruder-Trimmung:** Bild↑ / Bild↓ (Nase runter / hoch, frei belegbar), Controller in der Luft **B halten + Steuerkreuz ↑ / ↓** (das Kreuz ist mit Gas, Fahrwerk und Notausstieg belegt; B wirkt in der Luft sonst nicht, während der Kombination bleibt das Gas stehen). Realistisch: Trimmung = Ruder-Grundausschlag bis 35 % (`FlightAssist.TRIM_RANGE`), der Knüppel wirkt zusätzlich. Arcade trimmt selbst (Auto-Trimm). Anzeige „TRIMM“ im Flug-Panel (Skala bzw. „auto“). `PilotIntent.trim` (Index 9).
- **F2 „Strich am Boden“:** Schlag- und Flurgrenzen im Gelände-Shader mit `fwidth` geglättet (unter einem Pixel schwächer statt flimmernd), reine Wiesengrenzen 6 % statt rund 30 % dunkel (wirkten aus 150–300 m wie schwarze Striche/Wege). Sonnenschatten: Kaskaden überblendet (`blend_splits`), Auslauf ab 60 % der 800 m. Bilder `screens_m3/m3_17_strich_*` (vorher/nachher, je 150 m weiter: kein mitwandernder Strich im OpenGL-Bild; die Schattenkaskaden gibt es so nur unter Vulkan – beim Tester prüfen).
- **F4 Abstellplatz-Marke:** statt 2D-Ring über dem ganzen Bild (aus Cockpithöhe ein Strich quer durch das Motor-Panel) und großem Pfeil am Himmel jetzt ein gestrichelter 3D-Ring mit Pfosten/Fähnchen am Boden (Tiefentest), kleines Etikett am Ziel, sonst ein kleiner Pfeil im unteren Mittelband – nie über HUD-Panels.
- **F10 Fallschirm:** Pilotfigur (Lederkombi, Haube, Gurtzeug) unter der Rundkappe Ø 7,3 m mit 24 Bahnen und Fangleinen, Kappe ~6 m über dem Gurt, entfaltet sich aus dem Pack und fällt nach der Landung zusammen. Fallschirmkamera 19 m hinter der Mitte Pilot/Kappe (beide im Bild).
- **Ruckler** (Mittel 140 fps, Minimum 40 fps): Vegetation wählt die Nah-Bäume im Hintergrund-Thread (vorher GDScript-Schleife im Hauptthread alle 25 m unter 260 m über Grund) und baut neue Kollisionskörper/MultiMesh-Gruppen mit 2,5 ms Zeitbudget je Takt. `ShaderWarmup` zeichnet beim Start 4 Bilder lang Rauch, Flamme, Dampf, Aufschlag (Decal, Licht), Wasserfontäne, Treffer-Funken/Staub, Fallschirm und Abstellplatz-Marke winzig vor der Kamera (Pipelines vorab). **F8-Bericht:** die 5 längsten Bilder der letzten 60 s mit Spielzeit und Ursache (`FrameProbe`: Vegetation-Takt ≥ 3 ms, Aufschlag, Wrack, Fallschirm, Shader-Kompilierungen).
- **Tests:** `physics/test_trim.gd`, `ui/test_zoom.gd` (neu: Blick-Zoom), `world/test_parachute_visual.gd`, `ui_ground/test_parking_marker.gd`, `ui/test_frame_spikes.gd`, `world/test_ground_lines.gd`.

## M3.16 „Durchsicht“ (Branch m3-16, `docs/durchsicht_m3_16.md`)

- **M1 Alarmstart** gibt nur-auf-Funk reservierte Jobs frei (`Turnaround.quick_service`).
- **S1 Fußkamera:** Spring-Arm (Kugel 0,2 m gegen WORLD, Flugzeuge, Wagen, Wracks), auch Fahrzeugverfolger (`crew_camera.gd`).
- **S2 „Nur auf Funk“ sichtbar:** Jobs „wartet auf Funk“ (gedimmt), F1-Tipp Kanal 4 › „Kompletter Ablauf“, einmalige Meldung beim ersten Aussteigen.
- **S4 Rückfrage** bei „Beenden“/„Zum Hauptmenü“ (Fokus „Abbrechen“, Pad A/B).
- **S5 Himmel-Leistung:** Wolken in halber/Viertel-Auflösung, 24/40/64 Schritte je Texturqualität, kein `TIME`/`POSITION` (globale Uniforms), Radiance nur bei Bedeckungswechsel; `SkyStats` (GPU-Zeit bei viel/wenig Himmel) im F8-Bericht.
- **S6 Wagen umsetzen** nur auf freie Stelle (mit Figuren), nicht gesehen, Wartezeit hinter Figur/rollendem Flugzeug zählt nicht.
- **S7 Einstellung „Bodenpersonal“** wirkt sofort (`GroundCrewDispatch.set_player_auto`).
- **S8 Abfertigungsuhr** startet mit der ersten Anforderung; ohne Anforderung losrollen wertet nicht.
- **S9 Hilfsmarkierungen** mit Tiefentest, verdeckt abgedunkelt, Beschriftung halbtransparent.
- **S10 Hecke** aus Büschen (`busch_1`, Baum-Shader) statt Quadern.
- **S11 Wegsuche** bitgleich, aber schneller (Spitze 21 → 4,5 ms, Summe 100 → 36 ms in `airfield_perf_diag`); **Farben:** Feldpalette ohne Rosa/Lila, weiche Pistenkante, grauer Hallenboden.
- **S12 Horizont:** unter dem Horizont Farbe des vernebelten Geländes, Dunst abgedunkelt.
- **Nachtrag Hecken fest** (PO): Kollisionsbox je Abschnitt (WORLD), Lücken offen, An-/Abflugkorridor frei, Aufprall mit Geschwindigkeit vor dem Physik-Schritt.
- **Nachtrag Kartenrand (K3):** Außenring ohne Kollision bis 60 km, Sichtweite 60 km (Land läuft im Tiefennebel aus, Himmel unter dem Horizont = Nebelfarbe), weiche Grenze „Rückkehr befohlen“. **Boden gedeckter:** Verstärkung 2,1 → 1,85, 12 % entsättigt, Spekular 0,3 → 0,15.
- **S13 Absturz beim Beenden** (Exit 134 nach den Duellen): Lambdas an statischen Bussen; `AppShutdown.release_statics()` vor jedem `quit()`. `run_tests.sh` meldet Fehlschläge und Absturz beim Beenden getrennt.
- **Tests:** u. a. `world/test_sky_shaders.gd` (Shader laden, Parameter, Himmel, Farben), `world/test_hedge.gd`, `test_shutdown.gd`, `ai_ground/test_ground_nav::test_fast_path_identical` (gegen `nav_reference.gd`).

## M3.15 „Tester-Feedback“

- Personal zur Spieler-Maschine nur auf Funk (Einstellung „Bodenpersonal (eigene Maschine)“), Alarm bleibt automatisch.
- Leistung zu Fuß: `_watched()` ohne Baumsuche (≈ 2 ms je Tick gespart), Messzähler der Wegsuche.
- Hallen mit Kollision nach dem Modell, Wagen befreien sich (zurücksetzen, notfalls umsetzen).
- Funkantworten im Flug aus, Fallschirmkamera folgt dem Piloten, Motor bleibt nach Neustart kalt (Realistisch), Arcade stellt beim Aussteigen ab.
- Hilfsmarkierungen standardmäßig aus, A/B in allen Menüs.

## M3.14 „Klang“

- Echte Aufnahmen für Motor (fünf Drehzahlstufen, Anspringen, Abstellen, Stottern), MG (Einzelschüsse, innen/außen), Treffer nach Material, Explosionen, Fahrzeuge, Alarm, Umgebung; Austausch über Dateien und Manifeste (`audio/`, `docs/recherche_sounddesign.md`). Ohne Audio-Paket stumm, ohne Absturz.

## M3.13 „Texturen und Himmel“

- Poly-Haven-Texturen (CC0) für Boden, Rinde, Holz; Einstellung „Texturqualität“; Paket `Flugkern_texturen.pck`.
- Prozeduraler Himmel mit Cumulus, HDRI für Licht/Reflexe, Bedeckung bei Kaltfront.

## M3.12 „Feedback-Taste“

- F8 (Pad: View + Y) speichert Bild, Notiz, Einstellungen, Bildrate, Flugzeugzustand, KI in der Nähe, Log und Telemetrie der letzten Minute; Tutorial-Überspringen auf F6.

## M3.11 „Feinschliff Physik“ (Entwurf, Branch m3-11-feinschliff)

Offene Punkte aus `docs/pruefung_flugphysik.md`, `pruefung_waffen_schaden.md`, `pruefung_boden_allgemein.md`.
- **KI-Bodenschutz** (`ai_pilot_brain.gd`): Vorausschau wie ein Auto-GCAS. Die aktuelle Kurve wird mit der gemessenen Normalbeschleunigung fortgeschrieben, danach wird das Abfangen mit dem verfügbaren g gerechnet (7,5-g-Grenze, Nickrate, CL·q·S/W, Anteil 0,85) und die Geländehöhe entlang der Bahn abgefragt. Hügel-Duelle 7/10 → 10/10, flach 10/10. Die alte gerade 4-s-Vorausschau brach über dem Rücken 19 % der Zeit den Kurvenkampf ab, daher die Patts.
- **Masse/Trägheit**: Munitionsmasse gekoppelt (40 g/Schuss). Trägheit voll 8.000/9.000/4.400 kg m² (Gier/Roll vorher 13.000/6.000, Roskam), minus Δm·r² für leere Tanks und verschossene Munition.
- **Motor**: Rückdrehmoment, P-Faktor, Drall am Seitenleitwerk (Stil B ×0,6, feste Trimmkanten für 380 km/h). Realistisch zieht der Startlauf nach links, der Kurs ist mit ≤ 15 % Seitenruder haltbar; Arcade gleicht 90 % aus und dämpft am Boden das Gieren. Kühlung mit Thermostat-Klappe (100 °C im Vollgas-Steigflug bei 230 km/h), ab 115 °C Leistungsabfall, ab 125 °C Motorschaden, Motorlampe. Verbrauch nach abgegebener Leistung.
- **Anzeige/Boden**: Fahrtmesser zeigt IAS, Rollreibung Gras 0,035 → 0,045.
- **g-Toleranz** (`pilot_g_tolerance.gd`, `ui/combat/g_effect_overlay.gd`): Grauschleier ab 4,5 g, Blackout ab ≈ 5,6 g nach einigen Sekunden, langsame Erholung, Redout ab −2 g; Arcade +1,5 g und schwächerer Effekt; Einstellung „g-Effekte“. Die KI hat dieselben Grenzen, lässt ab Grauschleier nach und feuert im Blackout nicht.
- **Bodenbetrieb**: Bunker 20.000 → 40.000 Schuss; Richtzeit Authentisch mit 2 Helfern 165 → 180 s.
- **Tests**: neu `physics/test_m3_11.gd` (12), `ai/test_ai_brain` +2 (Hangkreis, gekrümmte Vorausschau).

## M3.9 „Windphysik“ (Entwurf, Branch m3-9-windphysik)

- **Recherche** `docs/recherche_windphysik.md`: Grenzschicht (Log-Profil, Rauigkeit, Ekman-Drehung, Tagesgang), Dryden/von Kármán (MIL-F-8785C), Böenfaktor, Hang/Lee/Tal/Thermik, Fronten, wie IL-2/DCS/MSFS/JSBSim es machen, Wirkung auf Spornrad-Jäger, priorisierte Empfehlung.
- **Windmodell** (`core/weather.gd`, neu `core/wind_sample.gd`, `core/wind_terrain.gd`): Log-Profil mit örtlicher Rauigkeit (Wasser, Wiese, Felder, Wald mit Verdrängungshöhe, Fels) unter 60 m, darüber bis 1.100 m auf das 1,7-fache, Rechtsdrehung 25° mit der Höhe. Turbulenz als eingefrorenes, mit dem Wind treibendes Feld aus vier FastNoiseLite-Bändern mit Dryden-Längenskalen je Höhe und Stärke aus u* (σu = 2,4 u*, σw = 1,25 u*) plus Nachmittags-Konvektion, Böen in Schüben; deterministisch aus Seed, Ort, Zeit (Multiplayer-fähig), räumlich kohärent (Windsack = Flugzeug, Rotte spürt dieselbe Böe). Rollböe aus der Vertikalwind-Differenz an den Flügelspitzen (Flugmodell je Fläche).
- **Gelände-Windgitter** (312 m, beim Laden ~140 ms): Hangauf-/abwind, Lee hinter Kämmen (schwächer, turbulenter), Kanalisierung im Flusstal, Waldrand im Luv macht böig, Thermikzellen über Feldern/Fels (treiben mit dem Wind, leben ~18 min), Absinken über Wasser.
- **Wetterentwicklung**: Großwetter dreht langsam und schwankt über Minuten, Trend ±30 % über 1,5 h, Kaltfront in ~35 % der Partien (Normal/Stark, Rechtsdrehung 25–55°, frischt auf, böig); Richtung bleibt im Pistensektor. Funk „Bodenpersonal: Front zieht durch, Wind dreht auf West, frischt auf, böig.“
- **Stufen**: Schwach 1–3, Normal 3–6, Stark 6–9 m/s (10 m, Gras); Böenfaktor gemessen 1,43 (Literatur über Gras 1,43–1,55).
- **Boden**: Reifen-Seitenführung nach Schräglaufwinkel (im schnellen Rollen weicher, langsam wie bisher) – Wetterhahn bei Seitenwind, mit gezogenem Knüppel und Seitenruder beherrschbar. KI-Endanflug darf über dem Gleitweg (ausgerichtet, über 90 m) steiler sinken.
- **Debug** (Shift+F3): mittlerer Wind, Böe, Hang, Thermik, Rollböe, σ, z0, Lee, Tal.
- **Tests**: neu `physics/test_wind_model` (Profil, Rauigkeit, Drehung, Dryden-Statistik, Determinismus, Kohärenz, Böenfaktor, Rollböe, Front/Funk, Wetterhahn), `physics/test_wind_terrain` (Gitter, Geländeeffekte, Thermik, Kosten ~30 µs je Abfrage), `airfield/test_ai_wind::test_ai_normal_turbulence_5_seeds`. Diagramm `docs/screens_m3/m3_9_wind_profil.png` (`tools/wind_dump.gd`, `tools/plot_wind.py`). Fast-Suite 279/279, airfield (all) 17/17, ai_ground (all) 29/29.

## M3.8 „Flüsse und Wind“ (27.11.2026)

### Neu / geändert
- **Fluss und Bäche** (`world/terrain/terrain_generator.gd`, `river_net.gd`): Hauptfluss im Talzug Nordwest → Südost (61 km, Wasserspiegel 73 → 35 m, 56–92 m breit, mäandert, Bett 2,8 m unter dem Spiegel, Ufer steigt auf die Talsohle), drei Bäche (Nord-, West-, Südbach, 10–16 km) von den Bergzügen bergab in den Fluss (Lauf per Priority-Flood auf 100-m-Gitter, quer in die Talsohle gerückt, Spiegel stromabwärts monoton, Bett/Ufer eingeschnitten). Flugplätze samt Roll-/Fahrwegen und 5-km-Schneisen sowie Ziel-Flächen bleiben frei (nächstes Gewässer > 150 m). Daten in `TerrainData.waters` (Mittellinien, Spiegel, Breite) und `shore_png` (Uferabstand/Spiegel je Höhenpunkt).
- **Wasser-Shader** `world/terrain/water.gdshader` auf Band-Meshes (`RiverWater`): Strömung entlang der Mittellinie (Flowmap mit zwei Phasen), Wellen-Normalen, Kräuselung in Windrichtung, Himmelsspiegelung mit Fresnel, Tiefenfärbung, Uferschaum; Uferlinie je Pixel aus der echten Höhenkarte. Fern leicht angehoben (gröbere Gelände-LODs).
- **Ufer** im Gelände-Shader: Schlammsaum, stellenweise Kies-/Sandbänke, Lehmböschung, Flussbett unter Wasser; satte Uferwiese. **Ufergehölz** (Pappelreihen, Erlen, Weidengebüsch) lückig entlang der Gewässer; nie im Wasser (Abstand zur Kante ≥ 4 m Bäume / 2 m Büsche), kein Gras im Wasser.
- **Brücken** (`world/terrain/bridges.gd`, prozedural, Gruppe `bridge`): „Brücke Nord“ stählerne Fachwerkbrücke mit Strompfeiler, „Brücke Süd“ Steinbogenbrücke (4 Bögen), Widerlager und Erddämme, Kollision (Layer WORLD).
- **Absturz ins Wasser:** Wasserfontäne, Gischt, Ringwellen statt Feuerball/Krater, kein Brand; Wrack versinkt (`Wreck.in_water`). MG-Einschläge im Wasser spritzen weiß.
- **Wind** (`core/weather.gd`, `world/weather_driver.gd`): Grundwind je Partie aus Seed (Richtung im Nordsektor ±80°, Stärke nach Stufe), dreht langsam, Böen, mit der Höhe stärker (×1,6 ab ~1 km), am Boden schwächer (1 m: ×0,7). Flugmodell rechnet relativ zur Luft (`FlightTelemetry.airspeed` = Fahrt, neu `ground_speed`, `wind`). KI hält Vorhaltewinkel gegen Seitenwind, Gleitweg und Ausrollen über Grund. Fallschirme, Trümmer, Wracks, Rauch, Staub, Gischt treiben mit dem Wind. Geschosse ohne Wind (Schütze und Ziel treiben mit derselben Luftmasse; Restfehler < 0,5 m auf 400 m).
- **Sichtbar:** Windsäcke zeigen den echten Wind (Richtung, Stärke, Böen), Gras und Bäume wiegen sich in Windrichtung (globaler Shader-Parameter `wind_state`), Wasser kräuselt sich.
- **Funk:** Kanal Bodenpersonal „Wetter?“ → „Wind aus Südwest, mäßig, böig.“; Meldung kurz nach Spielstart. Keine Zahlen im HUD; Kräfte-Debug (Shift+F3) zeigt Windwerte.
- **Einstellung** „Wind: Aus / Schwach / Normal / Stark“ (`[m3_8] wind`, Standard Normal), Startoption `--wind=`, `--wind_seed=`. Tutorial höchstens schwach, Selbsttest und Tests ohne Wind.

### Tests
- Neu `world/test_river.gd`, `physics/test_wind.gd`, `airfield/test_ai_wind.gd` (KI-Start/-Landung bei Wind Stark mit Seitenwind); `test_radio` (4 Befehle Bodenpersonal), `test_airfield_m3_4_dressing` (Windsack folgt dem Wetter).

## M3.4 „Feinschliff nach Tester-Feedback“ (22.11.2026)

### Neu / geändert
- **Einstellungsmenü** (`MenuList`): Beschriftung links in fester Spalte (300 px, Schrift schrumpft bei langen Texten), Werte bzw. Regler (Balken + Prozent) rechts, breite Liste (720 px), scrollt bei wenig Höhe (Mausrad, Hinweis „▲ n / m ▼“). Neu `[anzeige] fenster = "vollbild" | "rahmenlos" | "fenster"`, `aufloesung` (1280×720 … 3440×1440), `vsync = "an" | "aus"` – `GameSettings.apply_display()` beim Start (`ui/boot.gd`) und sofort im Menü.
- **Tutorial** (11 Schritte): Aussteigen → Tanken (Befehlsrad „Nur tanken“ oder Schlauch, Tank +10 %) → Munition (Kiste, Klappe, Gurt) → Einsteigen → Vorflug-Check (Startklappen, Gas/Parkbremse) → Start (Abheben, Fahrwerk ein, Klappen ein) → Fliegen → Zielen → Landung (Platz, Fahrwerk aus, Landeklappen, Aufsetzen) → Abstellplatz → Abschluss (Notausstieg nur noch als Hinweis). Tutorial-Maschine startet mit 25 % Tank und leerem MG; Automatik-Abfertigung für sie aus (`GroundCrewDispatch.auto_exclude`), Befehle gelten weiter.
- **Strömungsabriss:** kein Kamera-Rütteln mehr (Einstellung `[m3_4] kamera_ruetteln = "aus" | "leicht"`, Standard aus). Warnton neu: elektrischer Summer (240 Hz Rechteck mit Schnarren), Pulstakt 0,5 → 0,18 s und Lautstärke 35 → 100 % bis zum Abriss, im Abriss Dauerton, über den UI-Bus; Zellen-Rumpeln bleibt. HUD „STALL-WARNUNG – nachdrücken“ / „STRÖMUNGSABRISS – Nase runter, Gas“. Controller-Vibration `[m3_4] vibration = "aus" | "leicht" | "stark"` (Standard leicht).
- **Flugplätze:** Piste 1.300 × 60 m (vorher 900 × 40; die ebene Platzfläche 1.560 × 340 m reichte schon, Gelände unverändert). Westseite (Rollweg -37, Plätze -62, Fahrspur -74, Hallen, Lager, Bunker, Personal) 10 m nach Westen, Pistenausfahrten 330/530/730/930 m hinter der Schwelle, Layouts neu erzeugt. Neue Ausstattung `world/terrain/airfield_dressing.gd` (nur prozedurale Meshes/MultiMesh, keine neuen Dateien): gemähte Lanen, abgefahrener Mittelstreifen mit Radspuren, Randsteine alle 50 m, Schwellen-Steinreihen, rot-weiße Eckflaggen, Lande-T, Rollwege und Abstellfläche aus dem Rollweg-Graph, Hecke (W/N/S) und Holzzaun (O), Flugleitung mit Funkmast und Schuppen (mit Kollision), Fässer; zwei Windsäcke (`Windsock`, richten sich nach dem Wind aus Nord ±20°, 2–8 m/s mit Böen).

### Tests
- Neu `test_settings_layout`, `test_stall_warning_levels`, `test_no_camera_shake_by_default`, `test_airfield_m3_4_dressing`; `test_tutorial_flow` auf die neue Reihenfolge (inkl. Klappen-Prüfung, keine Automatik).

## M3.3 „Menü-Kulisse, Controller-Tutorial, Sound“ (07.11.2026)

### Neu
- **Hauptmenü-Hintergrund:** `AirfieldOps.setup_decor()` stellt Hallen, Tanklager, Bunker, Bodenmarken (gleicher Code wie im Spiel, `_buildings()`), Tank-/Munitionswagen an ihren Startplätzen und 3 abgestellte Flugzeuge auf – nur Modelle, ohne Wegsuche/Kollision/Personal. Kamera kreist nah (135 m, 36 m hoch) um die Abstellfläche, rechts neben dem Menü.
- **Tutorial am Controller:** View kurz = Hilfe (wie bisher, beim Loslassen), View 0,8 s halten = Schritt überspringen (Füllbalken auf der Karte); Pausenmenü-Eintrag „Tutorial beenden“ (nur bei laufendem Tutorial). Tutorial-Karte zeigt Tastatur- bzw. Xbox-Symbole je zuletzt benutztem Gerät.
- **Sound** (`audio/`): 27 prozedural erzeugte Klänge (`tools/gen_audio.py`, CC0, ≈ 230 KB Ogg Vorbis mono) – Flug, Kampf, Boden, UI, Umgebung (Liste `game/assets/audio/LICENSES.md`). Busse Master/Motor/Waffen/Umgebung/UI mit Reglern (`[audio]` in `user://flugkern.cfg`, Regler ohne Umlauf), `SoundDirector` + `AircraftSound` (3D, Doppler, Entfernungs-Abschaltung, Pools 12 × 3D / 6 × 2D), Cockpit-Tiefpass, Abriss-Warnung und Treffer-Ton in Motor- bzw. Waffen-Bus. Headless stumm.
- **Ressourcen-Pakete** (Entscheidung PO): Build in `Flugkern.pck` (Code/Szenen/UI), `Flugkern_modelle.pck`, `Flugkern_karte.pck`, `Flugkern_audio.pck`, je ≤ 30.000.000 Byte (`tools/split_pck.py` liest die exportierte Gesamt-.pck und packt per PCKPacker neu). Neue Startszene `ui/boot.tscn` (`PackLoader`) lädt sie vor dem Menü; Pflichtpaket fehlt → Meldung (headless Exit-Code 3), Audio fehlt → stumm. Diagnose „Pakete: Name Größe Version“.
- **Sound v2** (Freigabe PO, `tools/gen_audio_v2.py`): Motor aus 3 Drehzahl-Layern je Typ (`assets/audio/engines/<typ>/idle|mid|full.ogg`, gleichleistend überblendet, Pitch = Drehzahl/Bezugsdrehzahl, Lautstärke nach Drehzahl und Gas, exakt periodische Loops ohne Naht). Neues Feld `AircraftData.engine_sound` (`"v12"` Reihenmotor = fighter_t1, alle Flugzeuge; `"radial"` Sternmotor hinterlegt) plus `engine_rpm_idle/max`. Alarm: Rotorsirene (Standard) oder Alarmglocke, Einstellung „Alarmton“ (`[audio] alarmton`). Tankwagen-Motor (Vierzylinder mit Zündfolge/Auspuff) und Tankpumpe (Kolbenhübe, Gehäuseresonanz, Motorbrummen) neu synthetisiert. v1-Motoren und v1-Sirene entfernt. Struktur für spätere Aufnahmen: Layer-Dateien je Typ austauschbar.
- Selbsttest-Diagnose: „Audio-Busse …, Streams geladen 26/26, Motor-Layer 6/6“ und „Pakete: …“.

### Tests
- Neu `tests/suites/ui/test_audio.gd` (Busse/Streams/Größe, Regler, Anbindung im Spiel: Motor-Layer, Gegner-Motortyp, MG, Treffer, Sirene, Pumpe, Stimmen-Pool, Layer-Überblendung, Alarmton), `test_tutorial_pad_skip_and_pause_quit`, `test_main_menu_airfield_decor`; Export-Suite prüft alle 4 Pakete (Größe, Version, Streams 26/26, Motor-Layer 6/6) und den Start ohne Audio- bzw. Modell-Paket.

## M3.2 „Oberfläche und Tutorial“ (06.11.2026)

### Neu
- **UI-Redesign** (Konzept `docs/ui_konzept_m3_2.md`): feste Zonen, kontextabhängige Einblendung (Waffen/Schaden nur bei Kampf/Änderung/Mangel, Lagerleiste nur nahe Lager/Maschine, Grundabstand unter 400 m), Warnungen oben Mitte (`AlertStack`), keine doppelte Schadensskizze im Cockpit, Notausstieg-Hinweis 5 s.
- **Epochen-Theme Tier I** (`ui/theme/`: `HudPalette` + Godot-Theme), `HudStyle.apply()`; Anzeigeschrift Oswald (OFL), Fließtext Inter.
- **Tasten-Leiste** (`KeyBar`) und gezeichnete Tastensymbole (`KeyGlyphs`, Tastatur/Maus/Xbox, Gerät automatisch, aus der InputMap).
- **F1-Tafel** je Kontext mit Gruppen, Tastatur/Controller nebeneinander; öffnet nicht mehr automatisch.
- **Radar-Light** einstellbar (`CombatHud.radar_mode`: immer = Standard / nur im Kampf).
- **Hauptmenü** (`ui/menu/`, neue Startszene `main_menu.tscn`, Hintergrund: Welt mit kreisender Kamera) mit Tutorial/Freies Spiel/Einstellungen/Steuerung/Beenden; **Pausenmenü** im Spiel (Esc / Menu-Taste, Spiel angehalten). Einstellungen in `user://flugkern.cfg` (`GameSettings`, neu `[m3_2] flug/radar/maus`). Startoptionen `--tutorial`, `--selbsttest`, `--boden=`, `--ki=`, `--gegner=`, `--testwelt` überspringen das Menü. Menu-Taste am Controller war „Neustart Piste“.
- **Tutorial** (`tutorial/`): 7 Schritte mit Prüfung der echten Aktion, ruhige Szene (keine roten Angreifer, kein Alarm, kinematisches Übungsziel ohne Waffen), Start über das Hauptmenü, Option `--tutorial` („Tutorial starten.bat“), F8/F7, Fortschritt `user://tutorial.cfg`. Selbsttest-Diagnose „Tutorial lädt“.

### Behoben
- Meldung „Blau 1 gelandet“ beim Start am Abstellplatz (nur noch nach echtem Flug); Kill-Feed-Einträge liefen am Boden nicht ab.

### Tests
- Neu `tests/suites/ui/test_ui_m3_2.gd` (Theme, Symbole, Leiste je Kontext, Hilfe-Gruppen, Waffen-Panel Ruhe/Kampf) `test_tutorial.gd` und `test_menu.gd` (Navigation, Einstellungen, Pause, Startoptionen) (ganzer Ablauf headless mit simulierten Aktionen, Überspringen/Beenden, Diagnose).

### Build
- Flugkern.pck 30.637.436 Byte (29,2 MiB), Selbsttest mit exportierter .pck OK (inkl. „Tutorial lädt“), Suite fast 202/202. `build_windows.sh` bricht jetzt ab, wenn die gitignorierten Boden-Texturen `assets/ground/*.png` fehlen (Headless-Import extrahiert sie nicht; ohne sie 45,9 MB).

## M3.1 „Bodenbetrieb – Korrekturen“ (06.11.2026)

### Behoben
- **KI-Personal lief durch Wagen und Flugzeuge:** neue Wegsuche `GroundNav` (ai/ground/ground_nav.gd): deterministisches A* auf einem Raster um Start und Ziel, Hindernisse als waagerechte Rechtecke (Gebäude aus den Modellumrissen, Flugzeuge mit Rumpf-/Propeller-/Flügel-/Leitwerkbox, Wagen; für Personal zusätzlich die Zone drehender Propeller). Liegt ein Servicepunkt im Hindernis, endet der Weg an der nächsten freien Stelle. Personal plant bei Blockade neu, hält Abstand zu Hindernissen und zueinander und tritt aus dem Fahrweg gefahrener Wagen. Sim-LOD ohne Physik: Gehzeiten über die Weglänge.
- **Wagen fuhren durch Flugzeuge/Gebäude:** Fahrspur x = -64 (12 m westlich der Abstellplätze) mit schrägem Ein- und Ausfädeln, Halteplatz 8,5 m neben der Maschine, Bremsen vor Hindernissen und Figuren im Fahrweg (`GroundCrewBrain._drive_blocked`). Hallen-Tore bei x = -73.
- **Idle-Pose mit abgespreizten Armen:** `art/scripts/build_crew.py` senkt die Oberarme auf 84° (vorher 78°), Ellbogen leicht gebeugt; „Arbeiten“ hebt die Arme nach vorn statt seitlich, „Einsteigen“ greift nach vorn-oben. Modell neu exportiert.
- **Abfertigung mit 2 Helfern 2:10 statt ≤ 1:45 min:** Tank- und Munitionswagen sowie Personal warten westlich der Fahrspur auf Höhe der Abstellplätze (vorher am Lager/Bunker, bis 245 m Anfahrt); die Wagen bleiben nach der Abfertigung dort und fahren nur zum Nachfüllen zum Lager. Gemessen (echte Wagen und Figuren, Standard): 86–96 s.
- **Graue Platzhalter-Hallen:** `AirfieldOps` stellt 3 Hallen-Modelle je Platz auf (Wände und Dach mit Kollision), Tanklager und Bunker erhalten Kollisionsboxen; die Klötze in `TerrainWorld` (Hallen, Turm) entstehen nur noch ohne Modelle. Tankwagen hält 8,5 m vor dem Lager (`FuelTruck.FILL_RANGE` 12,5 m).

### Tests
- Neu `tests/suites/ai_ground/test_ground_nav.gd`: Abfertigung an Platz 0/2/5 mit 2 Mechanikern, Tankwagen und Munitionswagen ohne Durchdringen (Figur ≥ 0,25 m, Wagen ≥ 0,5 m zu Flugzeug, Wagen, Gebäuden) in ≤ 105 s; Weg um Hindernisse; Wagen bremst vor Flugzeug und Figur.
- `test_prop_zone`: Mechaniker startet auf der Seite des Motor-Servicepunkts (sonst Weg um die Nase).
- Ergebnisse: fast 192/192, slow 10/11 (`test_duels_flat` bekannt rot), Suite export (exportierte .pck) grün, Selbsttest OK (Abfertigung C 95 s), Hauptszene 3 min headless ohne Fehler.

### Build
- Import-Einstellungen der Platz-/Figur-Texturen (`assets/ground/*.png.import`) jetzt versioniert; ein frischer Checkout lieferte sonst 40,8 MB. Flugkern.pck 30.478.340 Byte (29,1 MiB), Flugkern.exe unverändert.


## M3 „Bodenbetrieb“ (02.11.2026)

### Neu (Pakete 1–15)
- **Bodenbetrieb im Spiel** (Paket 14): Spieler startet im Cockpit am Abstellplatz von Platz Blau (`MatchRules`: erste Maschine 50 %/volle Munition, nach Abschuss 15 %/0, nach Landung Restzustand; `SpawnManager.register_ground/spawn_on_ground`). `PlayerSession` schaltet Flug / zu Fuß / Fahren um (Kamera `CameraRig` ↔ `CrewCamera`, Eingabe-Kontext, Boden-HUD liest `ground_hud.session`). Aussteigen im Stand mit J/Steuerkreuz ← 1 s, Einsteigen mit F/Y über den `SeatService`.
- **Spielerfigur und KI-Mechaniker** mit Mechaniker-Modell (`crew_model.tscn`, 8 Animationen, AnimationTree an `CrewCharacter.anim_state` gekoppelt, `CrewCharacter.apply_model`).
- **Je Platz** (`world/airfield_ops.gd`, aus `TerrainWorld.airfield_layout(i)`): Tanklager, Munitionsbunker, Hangar (ersetzt Halle 0), Bodenmarken an allen Abstellplätzen, Tankwagen und Munitionswagen mit den neuen Modellen, `GroundCrewDispatch`, 2 KI-Mechaniker mit `GroundCrewBrain`. Mengen-Erhalt auch beim Befüllen der Wagen aus Lager/Bunker.
- **Spieler-Abfertigung** (`ground_ops/player_service.gd`): Interaktionspunkte an den svc_*-Markern des Jägers (`InteractionPoints.for_aircraft`) bekommen eine Daueraktion „E halten“, die den passenden Job-Schritt über `JobBoard.request_step` ausführt (Schlauch ankoppeln/abkoppeln, Erden, Kiste → Klappe → Gurt → Klappe, Reparatur light). Fehlende Gegenstände (Schlauch, Kiste, Werkzeug) zeigt der Hinweis.
- **KI-Flugbetrieb in der Hauptszene:** rote Jäger starten am Boden von Platz Rot (`CombatScenario.spawn_enemies_on_ground`), rollen, starten, landen, werden von der roten Mannschaft versorgt; Neustart nach Abschuss am Boden. Erste Maschinen: Notstart nach 30–60 s, falls die Abfertigung länger dauert. `AirfieldPhases` rollt erst los, wenn die Abfertigung fertig ist und niemand in der Propellerzone steht.
- **Befehlsrad → Dispatch:** `GroundCrewDispatch.command(cmd, target)` verteilt an das Personal des Platzes („Tankwagen zu mir“/„Folgen“ zur Spielerfigur).
- **Job „Wagen nachfüllen“:** Fällt der Tankwagen unter 35 %, legt der Dispatch einen `RefuelJob` mit `dest_source = Wagen-Tank` an (Priorität REFILL_VEHICLE). Die KI fährt den Wagen zum Lager und füllt mit 20 l/s auf.
- **Alarmstart** alle 12–15 min (Spielzeit) oder mit **F9** (`alarm_debug`, global): Countdown 3:00, KI ×1,25, Schnellabfertigung, Zeitwertung/Bestzeit (`Turnaround`).
- **Bodenmarke nach der Landung** (gelb, zum freien Abstellplatz) und Kill-Feed-Meldung „Blau 1 gelandet“.
- **Selbsttest** um Boden-Phasen erweitert: D1 Aussteigen über `eject_hold`, C KI-Abfertigung der leeren Maschine (Lagerabgang = Tankzufluss ±1 %, Zeitgrenze 300 s), D2 Kiste nehmen und MG laden über `crew_interact`, D3 Einsteigen über `crew_enter`, E rote KI rollt und erreicht 300 m über Grund in ≤ 90 s. Diagnose: Modelle (Meshes > 0), Animationen ≥ 6, Layout, Lager, Hitbox-Zonen.
- Version „M3“ (Fenstertitel, HUD, F1), `config/version = 3.0`; F1-Hilfe je Kontext.
- Jäger-GLB mit svc_*-Markern übernommen, Marker neu extrahiert (7 Marker-Zonen + 2 Rumpf-Füllboxen = 9 Hitbox-Zonen, unverändert).

### Behoben / geändert
- **Handbremse ≠ Bremse:** `DrivePlayerController.handbrake`; `GroundVehicle` legt mit Handbremse nie den Rückwärtsgang ein und bremst beim Rückwärtsrollen.
- **Befehlsrad offen:** rechter Stick und Maus drehen die Kamera nicht mehr (`CrewPlayerController`).
- `PlayerController` reagiert zu Fuß/im Fahrzeug nur auf globale Aktionen (F, G, C sind dort anders belegt).
- KI-Personal: läuft im Fahrzeug weiter (Gehirn `PROCESS_MODE_PAUSABLE`, die Figur ist dann abgeschaltet), Fahrspur westlich der Abstellplätze für Wagen und lange Wege, Wagen halten seitlich (nicht vor dem Propeller), Neuplanung nach dem Einsteigen, seitliches Ausweichen beim Festlaufen. Offene Jobs werden abgebrochen, wenn die Maschine wegrollt oder fliegt.
- Munitionswagen: Kisten nach `apply_model` an den crate_slot-Markern neu angelegt (vorher Absturz beim Kiste-Nehmen).

- **Build:** Platz-Texturen VRAM-komprimiert (S3TC), Albedo ≤ 512 px, Normal/ORM ≤ 256 px; ungenutzte Requisiten (Fass, Löscher, Werkzeugkiste, Bremsklötze) und `ui/ground/preview` vom Export ausgeschlossen. Flugkern.pck 30.459.596 Byte (29,0 MiB, vorher 41,9 MB).
- Ergebnisse: fast 189/189, slow 10/11 (`test_duels_flat` bekannt rot), Suite export (exportierte .pck, xvfb/OpenGL) grün, Hauptszene 3 min headless ohne Fehler.

### Bekannt / notiert
- Funkenbrand (Authentisch, Erden vergessen) bleibt eine Meldung ohne Brandwirkung (Feuerlöschen außerhalb von M3).
- (behoben in M3.1) Keine echte Wegsuche für Personal und Wagen.
- (behoben in M3.1) Abfertigung im echten Spiel ≈ 2:10 min mit 2 Helfern.
- `test_duels_flat` (slow) bleibt rot wie seit 3bd2292.

## M2.2 „Trefferfix“ (01.11.2026)

### Behoben
- **Keine Treffer im exportierten Spiel (M2.1, Tester: 11 min, Treffer-Log leer).** Der Export wandelt Text-Ressourcen (.tres) in Binär-Ressourcen um. Dabei verlor `fighter_t1_markers.tres` in Godot 4.7.2 alle Packed-Arrays (Zonen, Waffen- und Außenlastpunkte; nur `points`/`source` blieben). Folge: 0 Hitbox-Zonen je Flugzeug, kein Segmenttest traf, kein Trefferbericht. Aus dem Projektordner (alle Tests) war die Datei intakt.
  - Fix: `editor/export/convert_text_resources_to_binary=false` (project.godot); .tres gehen unverändert in die .pck. Geprüft: alle anderen exportierten Ressourcen waren nicht betroffen.
  - Absicherung: `AircraftMarkers.load_for` nimmt leere Marker nicht mehr an (Fehlermeldung, Ersatz-Marker aus den Flugzeugdaten).

### Neu
- **Selbsttest im Spiel:** `Flugkern.exe --selbsttest` (auch `-- --selbsttest`). Gegner 250 m vor dem Spieler, Spieler feuert 3 s über die echte Aktion `fire_primary`; danach feuert ein Gegner 3 s von hinten. Zählt Geschosse, Segmenttests, Trefferberichte (akzeptiert/abgelehnt) und Schaden, schreibt ins Godot-Log und nach `user://logs/selbsttest_*.txt`, Exit-Code 0 = Treffer in beide Richtungen (`world/selbsttest.gd`).
- **Diagnosezeilen beim Start** im Godot-Log je Flugzeug: Hitbox-Zonen, Radius, Waffen, Marker-Quelle, Ziel angemeldet.
- `ProjectileSystem.segment_tests` (Zähler der genauen Hitbox-Prüfungen).
- **Test-Suite „export“** (`tests/suites/export/`): exportiert die .pck und startet sie im Selbsttest-Modus (xvfb/OpenGL, sonst headless). Pflicht im Build-Skript `game/tools/build_windows.sh <ziel>`.

## M2.1 „Treffer-Debug“ (01.11.2026)

Reaktion auf das Tester-Feedback zu M2.

### Behoben
- **„Kein Schaden erhalten“:** Die Treffer kamen technisch beim Spieler an (Zielregistrierung, Hitboxen, HitValidator, DamageModel geprüft, auch nach Neustart). Es gab aber zwei echte Ursachen:
  1. **Die KI schoss in der Heckverfolgung nie.** Gegen einen gleich schnellen Spieler blieb sie ca. 560 m dahinter „kleben“, weil ihre Feuerdistanz nur 400 m beträgt. Bei kaum Annäherung (< 25 m/s, Ziel fliegt weg, Winkel < 30°) feuert sie jetzt bis zum 1,6-Fachen der Feuerdistanz (`AIPilotBrain.fire_range_now`).
  2. **Die Schadensskizze zeigte einzelne Treffer nicht.** Sie färbte erst unter 66 % HP der Zone um (ein Treffer = 10 von 120–200 HP). Jetzt ist der Verlauf stufenlos (grün → gelb → rot, schon kleiner Schaden sichtbar), das Aufblitzen dauert 0,9 s, und neben „SCHADEN“ steht der Gesamtschaden in %.
- **„PARKBREMSE“ in der Luft:** Der Hinweis erscheint nur noch am Boden im Stand (Radkontakt, < 5 km/h). In der Luft löst sich die Parkbremse selbst.

### Neu
- **Treffer-Debug-Modus (F3, Xbox: L3 oder Share-Taste):** Am getroffenen Flugzeug erscheint kurz eine Markierung mit Zone und Schaden (z. B. „Leitwerk −10“). Dazu kommen die Listen „Meine Treffer“ (Ziel, Zone, Schaden, Entfernung, Zeit) und „Getroffen von“, Pfeile aus der Richtung erhaltener Treffer sowie die Zonen-HP als Zahlen für das eigene Flugzeug und das anvisierte Ziel. Im Modus: **F4** Hitboxen als Drahtgitter, **F5** Geschossbahnen aller Schüsse, **F6** Treffer zwischen anderen. Vom HitValidator abgelehnte Treffer werden rot mit Grund markiert. Das Kräfte-Overlay aus M1 liegt jetzt auf **Shift+F3**.
- **Treffer-Log:** Jeder Treffer wird als CSV-Zeile gespeichert, unter Windows in `%APPDATA%\Godot\app_userdata\Flugkern M2\logs\kampf_JJJJMMTT_HHMMSS.csv`.
- **Treffer-Ton:** ein helles „Tick“ beim eigenen Treffer, ein dumpfer Schlag beim Getroffenwerden (prozedural).
- **Ziel-Zoom (Tester: „Visieren ist sehr schwer“):** Rechte Maustaste, Z oder Xbox R3 halten. Das Sichtfeld wird weich enger (ca. 70° → 30°). Maus-Ziel, Umsehen und Kamerafolge werden dabei proportional ruhiger. Funktioniert in der Verfolger- und der Cockpitkamera.
  - Arcade: immer verfügbar. Realistisch: nur mit Visier-Upgrade (`AircraftData.has_zoom_sight`, `sight_zoom_factor`; bei Tier I aus, später über Forschung). Lobby-Option `MatchRules.realistic_zoom` bzw. `[m2] zoom_realistisch = "flugzeug" | "immer" | "nie"`.
  - **Belegung geändert:** Umsehen mit der Maus liegt jetzt auf **Alt** oder **Maustaste 4** (vorher rechte Maustaste). R3 ist nicht mehr „Blick zurück“ (der rechte Stick kehrt beim Loslassen ohnehin zurück, und der Zoom setzt den Blick nach vorn).
- **Vorhaltepunkt (Arcade):** größer, mit Entfernungsangabe und „Konv.“, wenn das Ziel im Konvergenzbereich liegt (±30 %). Er wird grün und zeigt „TREFFER WAHRSCHEINLICH“, wenn die vorhergesagte Ablage unter 4 m liegt. Kein Auto-Aim.
- Version „M2.1“ in Fenstertitel, HUD und F1-Hilfe. Der Projektname bleibt „Flugkern M2“, damit Einstellungen und Logs im selben Ordner liegen.

### Technik
- `ProjectileSystem.hit_resolved(shooter, target, zone, damage, world_point, local_point, result)` meldet jeden Zieltreffer, auch abgelehnte. `HitDebug` (`ui/debug/hit_debug.gd`) sammelt die Daten ohne Rendering, `HitDebugOverlay` zeichnet sie.
- Neue Tests: Hauptszene (passiver Spieler wird getroffen und die Skizze zeigt es, auch nach Neustart; Spieler-Treffer schaden der KI), Debug-Daten, CSV, Zoom-Regeln, Sichtfeld und Empfindlichkeit, Vorhalt-Qualität, Parkbremsen-Hinweis. Diagnose: `tests/diag/damage_diag.gd`.
- Nicht umgesetzt: Die KI startet nach einem Abschuss weiter in der Luft über Platz Rot. `AIPilotBrain` hat noch keinen Startlauf; ein Bodenstart braucht eine eigene Start-Logik (Rollen, Abheben, Fahrwerk). Vorgemerkt für M3.

## M2 „Luftkampf 1 gegen 3“ – Paket 14 Integration (01.11.2026)

Spielbare Testversion M2. Enthält die Pakete 1–13 und 15 (Waffen, Schaden, KI, Kampf-HUD, Effekte, Gelände, Floating Origin, Überhitzung) und deren Integration.

### Spiel
- **Hauptszene:** Gelände (40 × 40 km) statt Testwelt. Der Spieler startet auf Platz Blau mit Parkbremse. 3 rote KI-Jäger (Stufe „Erfahren“) patrouillieren 6–10 km entfernt und greifen an. Ist der Spieler in der Luft und mehr als 2,5 km vom eigenen Platz weg, lenkt die Bodenleitung die Gegner zu ihm. Abgeschossene Gegner starten nach 30–60 s über Platz Rot neu. Der Spieler startet 15 s nach einem Verlust neu.
- **Einstellbar:** KI-Stufe und Anzahl der Gegner über `user://flugkern.cfg` (`[m2] ki_stufe`, `gegner`) oder die Startoptionen `--ki=`/`--gegner=`. `--testwelt` lädt die alte Welt.
- **Kill-Feed mit Namen** („Rot 1“ …, neu gestartete Gegner zählen weiter). **XP:** Abschuss +100, Mithilfe +40. Gutgeschrieben wird bei Stillstand auf Platz Blau.
- **Steuerung:** Feuer mit Linksklick oder Leertaste, am Pad mit RT. Notausstieg: J bzw. Steuerkreuz ← 1 s halten (nur bei schwerem Schaden). Der Hinweis erscheint nur kurz beim Halten.
- **Abriss-Warnung (Tester-Feedback):** beginnt jetzt 1,5° statt 3° vor dem Abriss und wird progressiv stärker (Rütteln 0,1 → 0,75, Warnton lauter werdend, HUD).
- **HUD:** Das alte Text-HUD ist aus, das neue Flug-Panel unten links zeigt alles. Fenstertitel und Hilfe zeigen „M2“.

### Technik
- Das Spielmodell `fighter_t1_game.glb` liegt jetzt in `res://` (importiert). Den Gegner unterscheiden nur getauschte Albedo-Texturen, das spart ca. 10 MB. Normal- und ORM-Texturen sind auf 1024/512 px begrenzt und VRAM-komprimiert (S3TC). Die Kollisions-Hilfsnetze `col_*` des Modells werden nicht mehr als Körper importiert; vorher stürzten KI-Flugzeuge dadurch sofort ab. Das alte `fighter_t1.glb` ist entfernt.
- `ProjectileSystem`: Die Ziel-ID wird jeden Tick aus `entity_id` neu gelesen. Neu ist `shift_origin()` (ebenso in `TransformHistory` und `WeaponFx`). Der `OriginShifter` hängt in der Hauptszene, ist aber standardmäßig aus.
- `SpawnManager.register(…, delay)` erlaubt eine eigene Ausfallzeit je Flugzeug.
- **Flugzeug:** Die Treibstoffmasse ist gekoppelt (0,72 kg/l). `telemetry.fuel_fraction` und `DamageModel.health_fraction()/is_critical()` sind für die KI da (Rückzug bei Schaden, Brand, Motorausfall oder unter 12 % Treibstoff). Wracks frieren nach einem Absturz ein. Kontakte in den ersten 3 Ticks nach `place()` werden ignoriert.
- **Schaden:** Ein zerschossenes Leitwerk (0 HP) zählt als Abschuss. Neu ist der Strukturbruch ab 320 HP Gesamtschaden (`DamageProfile.structure_hp`), damit auch verteilte Treffer in 15–40 Treffern zum Abschuss führen. Streift die Nase beim Bremsen mit Rädern am Boden unter 20 m/s, ist das kein Absturz mehr.
- **KI (BFM):** Das Zielen nutzt eine eigene, kürzere Nachführ-Verzögerung (`tracking_delay` 0,3/0,18/0,12 s), Entscheidungen weiter die Reaktionszeit. Gefeuert wird nur bei vorhergesagter Ablage ≤ 6/4/3 m, frontal ≤ 3,5/2,5/2 m; ein Feuerstoß bricht ab, wenn die Ablage zu groß wird. Lag-, Pure- und Lead-Verfolgung wechseln mit Hysterese. Vor frontalen Begegnungen baut die KI 450 m seitlichen Versatz auf. Je nach Energie fliegt sie High- oder Low-Yo-Yo. Ein Patt-Brecher greift nach 8 s Kreiskampf (vertikal, Umkehrkurve oder Extend). Am Heck des Gegners bleibt sie trotz geringer Fahrt dran, und sie sinkt nicht mehr in einer Spirale ab. Der Arcade-Abriss-Schutz (1,25° Abstand) wurde geprüft und ist nicht der Engpass.

### Messwerte (Duell-Suite slow, echte Hitboxen und echter Schaden)
| | vorher | nachher |
|---|---|---|
| Abschüsse flach (10 Seeds, 180 s) | 0/10 | 6/10 (je nach Stand 5–7) |
| Abschüsse Hügel | – | 8/10 |
| Veteran gegen Rekrut | – | 8 : 0 |
| Treffer/Schuss | 5,8 % | 19,8 % (Hügel 25 %) |
| Ablage beim Feuern | 10,7 m | 4,0 m |
| Anteil frontaler Schüsse | 28 % | 0 % |
| Bodenkollisionen | 0 % | 0 % |

Die Abnahme 6 ist im flachen Gelände noch nicht erreicht (6 statt 8 von 10). Der Rest-Engpass ist der symmetrische Kurvenkampf zweier gleich starker KIs.

### Tests
- fast 100/100; slow 4/5 (`test_duels_flat` rot, siehe oben). Neu ist `test_tracking_turning_target`. Die KI-Tests nutzen echte Hitboxen, die Ersatz-Hitboxen sind entfernt.

## M2 Paket 0 „Vertragsschnitt“ (31.10.2026)

Grundlage: `docs/plan_m2.md` §7. Die Schnittstellen und die Dateien je Agent stehen in `docs/m2_vertrag.md`. Die Flugphysik ist unverändert, alle M1.1-Messwerte sind identisch.

### Neu
- **Kern:** `Nations` (Blau/Rot, Diplomatie-Matrix, `is_hostile`), `CombatEvents` (Bus mit 6 Signalen, Ereignis-Log und Log-Hash), `Layers` (Physik-Layer und Masken, Namen in `project.godot`), `Spotting` (Erkennungsweite nach Entscheidung 2) mit `RadarStation`-Stub, `MatchRules` (Lobby-Werte), `WorldGround.height_at`, `WorldOrigin` (Stub).
- **PilotIntent:** `fire_primary`, `fire_secondary`, `eject`, als Bits in `to_array()[8]` (alte Arrays bleiben lesbar).
- **Flugzeug:** `nation_id`, `entity_id`, `crew_level`, `pilot`, `weapons` (WeaponSystem), `damage` (DamageModel), Signal `eject_requested(aircraft, allowed)`. Kollisions-Layer `AIRCRAFT`. Die Raycasts für Fahrwerk und Höhe über Grund ignorieren andere Flugzeuge.
- **Schadens-Hooks:** `FlightModifiers` mit Auftriebs-, Widerstands- und Ruderfaktor je Fläche, klemmendem Ruder, Motorleistung, Motorausfall und Zusatzwiderstand. Angebunden in `FlightModel`, `AeroSurface.compute` und `PropEngine.update`.
- **Stubs:** `WeaponSystem`, `ProjectileSystem`, `WeaponFx`, `DamageModel`, `HitboxSet`, `CombatHud` (in `hud.gd` registriert), `AIPilotBrain`, `TerrainWorld`, `SpawnManager`, `PilotRecord`. Die Hauptszene legt ProjectileSystem, WeaponFx und SpawnManager an. Spieler = Blau, KI = Rot.
- **Tests:** Der Läufer findet Testdateien in `tests/suites/` automatisch (Basisklasse `TestSuite`) und unterstützt die Suiten `fast` (Standard), `slow` und `all` sowie `--file=` und `--list`. Die 19 M1-Tests liegen jetzt in `tests/suites/test_flight_m1.gd`. Neu sind 8 Vertragstests in `test_contract_m2.gd`: Nationen, Bus, Spotting, Modifier-Hooks, Kampf-Hooks, Belegungskonflikte, Feuer/Notausstieg-Halten, Hauptszene. Der Intent-Roundtrip prüft jetzt auch die Tasten-Bits.

### Eingabe (Entscheidung 1)
- **Xbox:** RT = Feuer, LT = Sekundär, LB/RB = Seitenruder (digital mit Rampe), Steuerkreuz ↑/↓ = Gas, **Steuerkreuz → = Fahrwerk** (vorher ↓), Steuerkreuz ← 1 s halten = Notausstieg. So gibt es keine Doppelbelegung und keine Unterscheidung zwischen kurzem und langem Drücken.
- **Tastatur/Maus:** Leertaste oder LMT = Feuer (LMT nur bei gefangener Maus, der erste Klick fängt nur), V oder mittlere Maustaste = Sekundär, J 1 s halten = Notausstieg.
- F1-Hilfe und README sind aktualisiert. Die Waffen feuern erst ab Paket 2. Der Notausstieg meldet bis Paket 4/6 immer „gesperrt“.

## M1.1 (31.10.2026)

Anlass: Tester-Feedback „Strömungsabriss beim Hochziehen kommt zu früh“ (Maus+Tastatur, Arcade, Mouse-Aim) und „Flugzeug rollt beim Start rückwärts“. Grundlage: `docs/diagnose_stall.md`, `docs/recherche_flugphysik_spielgefuehl.md`.

### Flugphysik
- **Arcade-Stall-Schutz** (`flight_assist.gd`): Die Schaltschwelle ist weg. Neu ist eine stetige Begrenzung relativ zur Trimmung: `max_elev = trim(α_lim) + K·(α_lim − α) − D·q − D_α·α̇`. Dazu kommt der neue Parameter `AircraftData.elevator_per_aoa` (0,038/°). `STALL_MARGIN` sinkt von 2,5° auf 1,25°. Bei geringer Fahrt greift der Begrenzer stärker vor.
- **Nicklage-Begrenzung in Arcade** unter ca. 190 km/h (Grenze 80° → 10° bei Fahrt 0). Sie verhindert das Abkippen über das Heck.
- **Auftriebskurve weich** (`aero_surface.gd`): ab 4° vor dem Abriss eine tanh-Abrundung, danach über 7° ein Abfall auf ein Plateau von 75 % CL_max. Ab 30° geht die Kurve in die ebene Platte über. Im Abriss steigt vor allem der Widerstand (+0,2·t). Der Flügel reißt jetzt bei 16° Profil-AoA ab (CL_max ≈ 1,37), Klappen verschieben den Abrisswinkel realistischer.
- **Abwind am Höhenleitwerk** (dε/dα = 0,4, mit Laufzeitverzögerung als α̇-Effekt) und **Nickdämpfung** (Cmq = −6).
- **Realistisch:** Höhenleitwerk mit 24° Ausschlag statt 30°, Rudertiefe 38 % statt 45 %. Oberhalb von 240 km/h nimmt die Wirkung mit (240/v)^1,5 ab, wie eine steigende Knüppelkraft.
- **Energie:** Rumpf-Widerstandsfläche 0,10 → 0,17 m². Der Motor hat einen Lader mit voller Leistung bis 4.000 m (Volldruckhöhe), darüber ∝ Luftdichte. Der Übergang zwischen Propellerschub und Standschub ist weicher (Exponent 4 → 2,5). Leerlauf: 4 % Gas, leichter Vorwärtsschub.

### Neu
- **Einziehfahrwerk:** Taste G bzw. Xbox Steuerkreuz ↓ (vorher Gas weniger, dafür LB). Ein- und Ausfahren dauert 6,5 s, die Animation klappt die GLB-Fahrwerksteile nach innen. Ausgefahren kommen 0,08 m² Widerstandsfläche dazu. Am Boden ist Einfahren gesperrt (Gewicht auf den Rädern). Über 300 km/h mit ausgefahrenem Fahrwerk erscheint eine HUD-Warnung. Das HUD zeigt den Fahrwerkszustand. Die KI fährt das Fahrwerk nach dem Start ein.
- **Bauchlandung:** Kufenpunkte unter dem Rumpf, der Rumpf rutscht mit starker Reibung, HUD-Meldung „BAUCHLANDUNG“. Kein Schaden.
- **Vorwarnung vor dem Abriss:** Das Kamera-Rütteln (Buffet, 9–17 Hz) beginnt 3° vor dem Abriss und wird proportional stärker. Die HUD-Warnung kommt zur gleichen Zeit, also früher. Dazu kommen ein prozeduraler Warnton (pulsierend) und Rumpeln (AudioStreamGenerator, keine Audiodateien).
- **Parkbremse** beim Start, löst sich bei Gas über 10 % oder mit B.
- HUD und Fenstertitel zeigen „M1.1“. Das Debug-Overlay (F3) zeigt zusätzlich Buffet, Abwind und den Begrenzer-Eingriff.

### Fehlerbehebungen
- **Flugzeug rollte beim Start rückwärts** (bis 14 m/s nach 8 s). Ursache: Die Radfederkraft wirkte entlang der Rumpf-Hochachse. In der 12°-Dreipunktlage zeigt diese Achse schräg nach hinten, so entstand ein Rückwärtsschub von ≈ 0,2·Gewicht. Die Rollreibung (0,035) war zu klein, um ihn aufzuhalten. Jetzt wirkt die Radlast entlang der Bodennormalen. Dazu kommen Parkbremse, Leerlaufschub und eine Spawn-Höhe in der Ruhelage (1,655 m, 12,4°), sodass nichts mehr nachfedert. Gemessen: 0,015 m Bewegung in 5 s, minimal −0,012 m/s.
- Bremse mit eigener Haftreibungskennlinie: Der Bremsweg aus 80 km/h sinkt von 122 m auf 62 m.

### Vorher/Nachher (Diagnose `tests/diag/`)
| Wert | M1 | M1.1 |
|---|---|---|
| Arcade Mouse-Aim 60° bei 360 km/h: AoA max / Mittel | 9,1° / 7,7° | 11,4° / 11,0° |
| … G-Last Mittel / Std.-Abw. (0,5–3 s) | 2,97 / 0,50 | 3,68 / 0,43¹ |
| … Ruder-Sprünge (> 0,15 pro Tick) | 24 (4,8 Hz) | 0 |
| Realistisch, volle Taste 360 km/h: Nickrate / AoA max | 87°/s / 24,6° | 49°/s / 14,4° |
| … Abriss | 1,00 | 0,01 |
| Realistisch, halber Stick: AoA max | 13,9° | 7,5° |
| Arcade langsames Ziehen: min. Fahrt / Abriss | 93 km/h / 0 | 108 km/h / 0,02 |
| 1-g-Abriss (Leerlauf, ohne Klappen) | 154 km/h | 152 km/h |
| Steigrate 270 km/h (Fahrwerk ein) | 15,6 m/s² | 14,2 m/s |
| Höchstgeschwindigkeit 500 m, Fahrwerk ein / aus | 483 km/h³ | 487 / 456 km/h |
| Abheben (50 % Klappen) | 151 km/h | 132 km/h |

¹ Die Standardabweichung enthält den gleichmäßigen Fahrtverlust während des Ziehens. Das Flattern (Abweichung vom gleitenden 0,5-s-Mittel) liegt bei 0,003 g. Der Regressionstest misst 0,24.
² M1 ohne Fahrwerkswiderstand.
³ M1 hatte kein Einziehfahrwerk und keinen Fahrwerkswiderstand.

### Tests
19 Headless-Tests (12 alte + 7 neue): `test_arcade_mouse_pull`, `test_realistic_pitch_rate`, `test_climb_rate`, `test_gear_top_speed`, `test_gear_ground_lock`, `test_belly_landing`, `test_spawn_at_rest`. Verschärft: Höchstgeschwindigkeit 470–530 km/h (Fahrwerk ein), 1-g-Abriss 140–162 km/h.

### Build
`builds/flugkern_m1_1_windows.zip` (Flugkern.exe + Flugkern.pck + README). Die einzelnen Dateien liegen zusätzlich in `builds/m1_1/` (Flugkern.pck, README.md). Godot 4.7.2 und Export-Templates sind unverändert, `Flugkern.exe` ist identisch mit M1. Keine GDExtensions, keine neuen DLLs.

## M1 (31.10.2026)
Erster Flugkern-Prototyp: Tier-I-Jäger, Arcade/Realistisch, Mouse-Aim, KI, Headless-Tests, Windows-Build.
