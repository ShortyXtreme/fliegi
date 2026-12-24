# Feedback M4.4 / M4.6 – Analyse (19.12. abends und 23.12.2026)

Quellen: `docs/tester_logs/feedback_m4_4/` (7 Berichte) und `docs/tester_logs/feedback_m4_6/` (22 Berichte), Partie gegen Rot, Controller, RTX 3070 / i7-10700, 1920×1080.
Auftrag PO: **nur anschauen und Ideen bringen, nichts beheben.** Am Code wurde nichts geändert. Nichts wurde im Spiel nachgestellt; „im Code belegt“ heißt, die Stelle wurde gelesen, „Hypothese“ muss noch geprüft werden.
Kurzschreibweise: `hh-mm-ss` = Uhrzeit im Ordnernamen.

## 1. Gesamtbild

Der Gefechtsstand läuft flüssig, die Rückmeldungen drehen sich vor allem um **Bedienung und Lesbarkeit** (Mappen, Anzeigen, Übergabefeld, Rollenwahl) und um die alte Baustelle **Tankwart/Tankwagen**, für die sich im Code zwei konkrete Lücken finden (L9, L10). Dazu kommen ein dauernder Anlasser-Ton, fehlende Tasten-Navigation am Arbeitsplatz und mehrere Darstellungsfehler in der Welt (Kamera unter dem Boden, Straße, Brücke, überlappende Panels).
**Bildrate:** Mittel der letzten 60 s je nach Bericht 66–130 fps (M4.6) bzw. 78–100 fps (M4.4); am Lagetisch und in der Halle 94–130 fps. Ausreißer: 33 fps direkt nach dem Start (M4.4), 42 fps Momentanwert bei `15-35-38`, Spitzen von **158–159 ms beim Fallschirm** (zweimal) und 93 ms kurz nach dem Start.

## 2. Befunde

Schwere: **MUSS** = blockiert oder klarer Fehler · **SOLLTE** = stört deutlich · **KANN** = Feinschliff. ↻ = wiederkehrend (Abschnitt 4).

| ID | Bericht(e) | Tester (wörtlich, kurz) | Vermutete Ursache (Datei / Funktion) | Schwere | Bereich |
|---|---|---|---|---|---|
| **L1** ↻ | 15-16-54 | „kamera kann in den boden“ | Im Code belegt: `world/camera_rig.gd::_process` – Verfolger (mit Umsehen) und Orbit (Neigung ±1,4 rad) haben **keine Geländegrenze**; nur Absturz-, Fallschirm- und Figurenkamera klemmen über `WorldGround.height_at`. | SOLLTE | Flug |
| **L2** ↻ | 15-17-40 · 19.12. 20-34-33 | „einstellungsanzeige oben rechts im schwarzen feld soll weg … nur bei alarm“ / „brauchen wir glaub ich nicht“ | `ui/ground/turnaround_display.gd::_draw` zeigt das Feld schon im Wartezustand (`running && waiting`: „bereit – per Funk anfordern“), dazu der lange Funk-Hinweis. So gebaut (M3.16), nie abgeschaltet. | SOLLTE | HUD |
| **L3** | 15-18-57 | „menü noch schöner … wie eine akte … auflistungen diagramme und zahlen“ (Werkstattbüro) | `ui/workplaces/workplace_panel.gd`: links Textzeilen mit Spiegelstrich, rechts eine fast leere Mappe; keine Tabellen oder Grafik. Teil A ist erst das Grundgerüst, Teil B offen. | SOLLTE | UI |
| **L4** | 15-19-18 | „hinter der tafel drauf zugreifen sollte nicht sein“ | Im Code belegt: `ground_ops/interaction/interaction_query.gd::pick` prüft nur Abstand und Blickkegel, **keine Seite und keine Sichtlinie**. Steckbrett (`peg_board_visual.gd`) ist deshalb auch von der Rückseite bedienbar. | SOLLTE | Gefechtsstand |
| **L5** | 15-19-46 | „links oben das übergabe feld“ | `world/match/match_setup.gd::_add_handover_selector`: nackte Auswahlliste „Übergabe: wie bisher“ ohne Erklärung, direkt unter der Uhr, auch am Lagetisch. Der Wortlaut sagt nicht, was der Tester will (Rückfrage 1). | SOLLTE | Lagetisch |
| **L6** | 15-20-38 | „anzeige rechts mit einsatz … soll weg, hat hier keinen nutzen, außer du sagst doch, dann überarbeiten“ | `ui/strategy/table3d/table_view.gd` (Aktenmappe): rund ⅓ des Bildes, viel Fließtext; bei KI-Rollen nur Lagerzeilen, sie verdeckt den rechten Teil der Karte. | SOLLTE | Lagetisch |
| **L7** | 15-21-51 | „man kann nicht mit den pfeiltasten navigieren rechts“ (Einsatztafel) | `WorkplacePanel`: der Fokus liegt auf dem Vollbild-Control selbst (`Workplace.open_for` → `grab_focus`), kein Knopf bekommt ihn; behandelt werden nur Esc/B. Zusätzlich baut `refresh()` die Knöpfe neu auf (Fokus ginge verloren). Vermutlich auch mit Steuerkreuz betroffen (Hypothese). Am Lagetisch gibt es ebenfalls keine Pfeiltasten (`StrategyMap._unhandled_input`: nur Pad und Esc). | **MUSS** | Gefechtsstand |
| **L8** | 15-21-58 | „bank“ (Figur steht mitten in der Bank) | Im Code belegt: `ui/workplaces/hall_props.gd::bench` hat keine Kollision; die Box in `workplace.gd::_ready` deckt nur das Pult ab. | KANN | Gefechtsstand |
| **L9** ↻ | 19.12. 20-37-07 · 20-37-52 · 20-38-10 (erschlossen) | „tankwart geht einfach weg … mitten im tanken“ / „nicht den schlauch abgeschlossen und andere wart fährt weg“ | Im Code belegt, Ablauf im Spiel noch nicht nachgestellt: (1) Beim Pumpen geht der Mechaniker absichtlich weg (`ground_crew_brain.gd::_work_on`, `_drop_focus(false)`, `pump_watch = false`) und gilt dabei als **frei** (`job_id = 0`). (2) Deshalb greifen der Schutz `ground_crew_dispatch.gd::_holds_coupled_hose` und `free_crews` nicht. (3) `TRUCK_QUEUE_COMMANDS` enthält **nicht** „Kompletter Ablauf“ (`FULL_SERVICE`) und `QUICK_SERVICE`: Funkbefehl für die eigene Maschine zieht ihn ab. (4) `_release_mine` lässt den Anspruch am laufenden Pump-Auftrag stehen – andere dürfen dann nicht abkoppeln. | **MUSS** | Boden / KI |
| **L10** ↻ | 19.12. 20-39-39 | „koppelt nicht ab wenn fertig“ (360/360 l, Motor läuft) | Im Code belegt: `ground_crew_brain.gd::prop_danger` = Motor läuft und Spieler sitzt drin → `_pick_job`/`_avoid_props` sperren den Schritt „Abkoppeln“. Richtig als Sicherheitsregel, aber **ohne jede Meldung**; das Panel zeigt weiter „Abkoppeln · Mechaniker B“. | **MUSS** | Boden |
| **L11** ↻ | 15-22-32 | „fertig getankt, die ki aber fährt nicht zurück“ | Hypothese (Folge von L9): Auftrag bleibt am Schritt „Abkoppeln“ mit altem Anspruch bzw. Schlauch hängt → `wants_return` = false, `_idle_tidy` bricht wegen `_holds_job` ab. Im Bild liegt der Schlauch noch zur Maschine, beide Mechaniker „bereit“. | **MUSS** | KI / Boden |
| **L12** | 19.12. 20-38-37 | „2tes ki flugzeug startet nicht von alleine, ergründen warum“ | Sehr wahrscheinlich gewollt, aber unsichtbar: KI-Maschinen warten auf einen Auftrag (`AirfieldPhases.launch_hold`, `SortieDispatcher`). In der Schutzphase plant `squadron_planner.gd::tick` keine Angriffe, nur Aufklärung mit **einer** Maschine. Das Spiel sagt das nirgends. | SOLLTE | KI |
| **L13** | 19.12. 20-33-57 | „runde in hangar starten nicht in flieger“ | `world/game.gd` / `spawn_manager.spawn_on_ground`: Partie beginnt im Cockpit. Designwunsch, weiterhin offen. | SOLLTE | Gefechtsstand |
| **L14** ↻ | 15-24-15 (= K12 aus M4.2) | „straße zu eckig“ | Im Code belegt: `world/terrain/roads_visual.gd::build` zieht gerade Bänder je Kante des Rasterwegs (`map_planner.gd::add_path`), ohne Glättung; helle Farbe, endet mit harten Knicken. | SOLLTE | Grafik |
| **L15** | 15-25-27 | „brücke nicht schön und auch nicht ordentlich verbunden“ | Im Bild: brauner Steg (vermutlich Bachbrücke). `structure_visual.gd::_build…` baut nur Deck, Geländer, zwei Klötze in fester Größe, **ohne Rampen**; `roads_visual.gd` lässt `BRIDGE`-Kanten aus → Lücke zwischen Straße und Deck. | SOLLTE | Grafik |
| **L16** ↻ | 15-31-33 (ohne Text, erschlossen) | Absturz: dicker schwarzer Klecks als Rauch, Maschine fast heil, HUD zeigt **G −98,4** | Wie K11 (M4.2): Absturzdarstellung unverändert; G-Anzeige wird nach dem Aufschlag nicht eingefroren (`flight_panel.gd`, Telemetrie). Unklar, was gemeint war. | KANN | Grafik / HUD |
| **L17** | 15-33-47 | „stimmen die anzeigen oben rechts … steht süd west aber nicht bei der basis, vielleicht vorne bei den fabriken“ | Im Code belegt: `roles/radio_reports.gd::text(&"plot")` nennt nur den **Flugkurs** des Verbands („Kurs Südwest“), keinen Ort. Bei „kreist“ ist der Kurs wertlos. Der Tester liest ihn verständlicherweise als Richtung. Dazu stapeln sich gleichartige Meldungen. | SOLLTE | HUD |
| **L18** | 15-33-58 | „unten rechts überlappend“ | Im Code belegt: `ui/ground/ground_hud.gd::_layout` – im Flugkontext hebt sich das Funkgerät nur um `WeaponPanel.H`; im Stand liegt dort aber das viel höhere `AircraftStatusPanel`. | SOLLTE | HUD |
| **L19** | 15-35-38 | „karte rechts so wie kniekarten in echt, klarsichthülle mit lederband“ | `ui/combat/knee_map.gd::_draw`: flaches, halbtransparentes Rechteck mit Rahmen. | KANN | HUD |
| **L20** | 15-37-28 / -29 / -30 (ohne Text) | dreimal F8 im Tiefflug | Erschlossen: ein graubraunes, gestreiftes Band quer durch die Wiesen, sieht wie ein Fehler aus (trockener Bachlauf oder Feldtextur?). Nicht belegt. | KANN | Grafik |
| **L21** | 15-41-42 | „mich hat es gerade einfach zurückgesetzt … tief geflogen und den boden berührt“ | `damage_model.gd::_evaluate_ground_contact`: über 180 km/h, Sinken > 6 m/s oder Querlage > 20° = Absturz; nach 15 s neue Maschine. Ohne Bildschirmhinweis. Im Bild hat die neue Maschine 54 l (15 %) und leere MG – passt zur Übernahme einer KI-Maschine (`match_setup.gd::_take_over`, unversorgt). | SOLLTE | Flug / UI |
| **L22** | 15-42-52 | „warum springen die figuren für die raffinerie und so“ | Wahrscheinlich: `table_figures.gd::_declutter` schiebt überlappende Figuren in Listenreihenfolge auseinander, **auch Gebäude**; fährt eine Kolonne vorbei (alle 0,25 s Neuberechnung), rückt die Raffinerie weg und mit Hüpfer (`LIFT`) zurück. | SOLLTE | Lagetisch |
| **L23** | 15-43-51 | „würde gerne rollen wechseln“ (Werkstattbüro) | Gewollt: Übernahme nur am Steckbrett (`workplace.gd::status_text` sagt das nur als Satz); am Pult kein Knopf, kein Wegweiser. | SOLLTE | Gefechtsstand |
| **L24** | 15-44-11 | „sound fehler anlasser sound die ganze zeit“ | Hypothese: `ai/brain/airfield_phases.gd::_parked` ruft `EngineControl.auto_start()`, solange der Motor nicht läuft. Bei defektem Motor (`start_problem`) fällt er auf AUS zurück und wird sofort neu angelassen → `starter_whine` alle paar Sekunden. Im Bild raucht eine KI-Maschine. Prüfen: Zähler `SoundDirector.played["starter_whine"]`. | **MUSS** | Sound / KI |

**Nebenbefunde (vom Tester nicht genannt):**
- Die Partieuhr sitzt oben **links** am Rand statt oben Mitte (`match_hud.gd`, in fast allen Bildern).
- Im Bild zu L15 hat der Fluss ein hartes Zickzack-/Rautenmuster (Wasserfläche schneidet vermutlich das Flussbett).
- Die 158-ms-Spitzen beim Fallschirm verdienen eine eigene Messung.

## 3. Wünsche und Designpunkte – Ideen

### L3 Menü wie eine Akte (Diagramme, Zahlen)
- **A – „Betriebsakte“ (empfohlen):** Manilamappe mit Heftklammer, Karteireitern und getippten Formblättern. Je Platz 1–2 Grafiken von Hand: Werkstatt = Karteikarte je Maschine (Dreiseiten-Riss mit rot schraffierten Schäden, Balken Sprit/Munition); Nachschub = Lagerbestand als Säulen mit Mindestmarke und Verlaufskurve auf Millimeterpapier; Aufklärung = Zielkartei mit Foto und Datum. + passt genau zum Zeitstil und zu Teil B; − je Platz eigene Gestaltung, mehr Arbeit.
- **B – Nur Stil-Politur:** gleiche Inhalte als Tabellen, Schreibmaschinenschrift, Stempel, Papiertextur. + schnell, einheitlich; − keine Diagramme, Wunsch nur halb erfüllt.
- **C – Akte liegt in 3D auf dem Pult,** Seiten blättern. + sehr stimmungsvoll; − Lesbarkeit und Controller-Bedienung heikel.
- Empfehlung: **A, zuerst nur Werkstattbüro** als Muster, nach Freigabe die anderen. Dabei die grüne Tafel in die Akte integrieren (heute doppelte Überschrift, halber Bildschirm leer).

### L2 Feld oben rechts („Abfertigung“)
- **A (empfohlen):** nur bei Alarm, während einer laufenden Abfertigung klein, danach 8 s Ergebnis; Wartezustand und Dauerhinweis weg. Den Funk-Hinweis einmalig als Zettel unten zeigen. + genau der Wunsch; − die Stoppuhr-Wertung fällt weniger auf.
- **B:** nur bei Alarm, Zeiten und Sterne in die Werkstatt-Akte. + ruhigstes Bild; − während normaler Abfertigung keine Rückmeldung (außer Mannschaftsfeld).
- **C:** Einstellung „Abfertigungsuhr: Alarm / immer / aus“. + jeder wählt; − mehr Menü, löst den Standard nicht.
- Empfehlung: **A**.

### L5 Übergabe-Feld
- **A (empfohlen):** vom Lagetisch entfernen und als „Übergabezettel“ ans **Steckbrett** hängen (beim Namensschild: „Während ich fliege: wie bisher / sparsam / aggressiv“), nur wenn man eine Rolle hält. + erklärt sich am richtigen Ort; − Weg zum Brett zum Ändern.
- **B:** Zettel erscheint beim Einsteigen ins Cockpit (3 s, Steuerkreuz wählt). + im richtigen Moment; − stört beim Alarmstart.
- **C:** bleibt am Tisch, aber als beschrifteter Vordruck unten in der Mappe des Einsatzleiters. + kleinster Umbau; − bleibt am Tisch ein Fremdkörper.

### L6 Anzeige rechts am Lagetisch
- **A (empfohlen):** Mappe standardmäßig **zugeklappt** (schmale Reiter am Rand), Karte groß. Aufklappen mit Y/LB/RB oder automatisch, wenn eine Abstimmung läuft oder ein Vorschlag vorliegt. + Lagebild steht im Vordergrund, große Entscheidungen bleiben erreichbar; − ein Tastendruck mehr.
- **B:** Mappe ganz weg, Entscheidungen als physische Zettel am Tischrand, die man anwählt. + sehr diegetisch; − großer Umbau, Lesbarkeit bei vielen Optionen.
- **C:** Mappe schmal mit maximal drei Karten (Abstimmung, Vorschlag, Befehl), Erklärtexte raus, Lagerzeilen nur in der Schreibstube. + übersichtlich; − verdeckt weiter Karte.
- Empfehlung: **A mit den Kürzungen aus C** (Rückfrage 2).

### L19 Kniekarte
- **A (empfohlen):** Kartenbrett als Grafik: Lederband oben und unten mit Messingschnalle, Zelluloidhülle mit Glanzstreifen und Kratzern, Fettstift-Kreise für Schwerpunkte, leicht schräg am unteren rechten Rand („auf dem Oberschenkel“). + genau der Wunsch, wenig Aufwand; − Glanz darf die Lesbarkeit nicht stören.
- **B:** 3D-Kniebrett im Cockpit, Blick nach unten. + sehr immersiv; − in der Verfolgersicht trotzdem 2D nötig, Cockpitmodell noch Platzhalter.
- Empfehlung: **A**, B später mit dem Cockpit.

### L23 Rollen wechseln
- **A (empfohlen):** am Pult einer KI-Rolle ein Knopf „Namensschild hierher holen“ (ruft dieselbe `RoleService.request_take`), Steckbrett bleibt die Übersicht. + kein Laufen, Konzept „jeder sieht, wer was macht“ bleibt (das Schild wandert sichtbar); − Steckbrett verliert etwas Gewicht.
- **B:** nur Steckbrett, aber Wegweiser: Hinweis „Steckbrett → 6 m“, Schild leuchtet. + Konzept unverändert; − der Wunsch bleibt.
- **C:** Rollenwahl jederzeit über ein Telefon-/Funkmenü, auch draußen. + bequem; − widerspricht „Rollenarbeit am Ort“.

### L22 Springende Figuren
- **A (empfohlen):** Gebäude stehen fest; nur Kolonnen und Raids weichen aus. Kolonne am Start/Ziel als Zähl-Täfelchen an der Anlage. + ruhiges Bild; − in Ballungen weniger Platz.
- **B:** feste Steckplätze um jede Anlage. + immer gleich; − mehr Logik.
- Die Hüpfbewegung nur bei echtem Ortswechsel (Plotter schiebt), nicht beim Ausweichen.

### L13 Start in der Halle
- **A (empfohlen):** Partie beginnt zu Fuß vor dem Steckbrett, eigene Maschine steht versorgt vor der Halle; Alarm führt zum Flugzeug. + Lagetisch/Arbeitsplätze werden entdeckt; − erster Flug dauert länger.
- **B:** Auswahl beim Start „In der Halle / Im Cockpit“. + Schnellspieler zufrieden; − ein Menüschritt.

### L9/L10 Tankwart – Verhalten
- **A (empfohlen):** Ein Mechaniker bleibt von „Ankoppeln“ bis „Abkoppeln“ an der Maschine; neue Befehle werden vorgemerkt („komme danach“). + glaubwürdig, beseitigt die ganze Fehlerfamilie; − zweite Arbeit startet später.
- **B:** er darf weiter weg, gilt aber als belegt und kehrt sicher zurück. + schneller; − sieht weiter nach „Weglaufen“ aus.
- Bei laufendem Motor in beiden Fällen: Funk „Motor abstellen, dann koppel ich ab“ und im Panel „wartet: Propeller läuft“.

### L12, L17, L21 – Verständlichkeit
- **L17:** Meldung mit Ort statt Kurs: **A (empfohlen)** „Feindverband südwestlich vom Platz, etwa 8 km, Richtung Platz/weg“, bei „kreist“ ohne Kurs; **B** Ortsmarke („über der Raffinerie“) – anschaulicher, braucht Ortssuche; **C** zusätzlich Planquadrat wie am Lagetisch. A + C ist zeittypisch. Gleiche Meldungen zusammenfassen.
- **L12:** Anzeige an der Einsatztafel/per Funk: „Blau 3 wartet – kein Auftrag (Schutzphase)“. Alternative: in der Schutzphase Übungs- oder Patrouillenflüge (mehr Leben, kostet Sprit).
- **L21:** kurze Tafel „Bruchlandung – 260 km/h, neue Maschine in 15 s“ und die Ersatzmaschine versorgt oder mit Hinweis „unbetankt – Tankwart rufen“. Alternative: Streifberührung als Schaden statt Absturz (gnädiger, weniger realistisch).

### L14/L15 Straße und Brücke
- **Straße A (empfohlen):** Verlauf als Spline glätten (nur Darstellung), dunkler Schotter mit weichem Rand und Fahrspuren; **B** nur Farbe und Ecken fasen (schnell, bleibt kantig); **C** Straße in die Geländetextur malen (sauber, mehr Aufwand).
- **Brücke A (empfohlen):** Länge aus den beiden Straßenknoten, Rampen wie bei den Flussbrücken (`bridges.gd::_ramp`), Holzjoche bzw. Steinbogen; **B** nur Rampen und Länge ergänzen (schnell, bleibt schlicht).

### Kleine Punkte (ohne Varianten)
L1 Kamera wie bei der Figurenkamera über dem Gelände halten · L4 Interaktion nur von der Vorderseite bzw. mit Sichtlinie · L7 ersten Knopf fokussieren, Fokus beim Neuaufbau halten, Tastenleiste am Pult · L8 Kollision für die Bank (oder Hinsetzen als späteres Extra) · L18 Funkgerät über das tatsächlich sichtbare Panel heben.

## 4. Wiederkehrende Probleme

| Thema | Früher | Warum die Korrektur (vermutlich) nicht griff |
|---|---|---|
| Tankwart / Schlauch / Abkoppeln (L9–L11) | M3.18 G2/G3, M4.0 H6 (M4.1), M4.2 K7/K8 (M4.3) | • Der M4.1-Schutz erkennt „arbeitet am Schlauch“ über `job_id`, die **beim Pumpen 0** ist. • Die Warteschlange deckt nur „Nur Tanken“ und „Tankwagen rufen“ ab; der Test `test_truck_busy_m4_1` prüft mit `FUEL_ONLY`, nicht mit dem im Spiel empfohlenen „Kompletten Ablauf“. • Der Hänger-Wächter (M4.3, 120 s) vergleicht auch die **Position des Arbeiters** (`job_board.gd::_watch_stalls`) – läuft der anderswo herum, schlägt er nie an. • M4.3 K7 konnte den Hänger mangels Diagnose nicht nachstellen. **Vorschlag:** zuerst ein Test „Kompletter Ablauf während fremdem Pumpen“ und Auftragsschritt + Sperrgrund + Anspruchsinhaber in den F8-Bericht. |
| Feld oben rechts (L2) | 19.12. abends | Seit der ersten Meldung nicht bearbeitet. |
| Straße (L14), Absturzdarstellung (L16), Kamera/Blick nach unten (L1, K15) | M4.2 Paket 3 „Grafik“ | Paket 3 ist laut Änderungsprotokoll nicht umgesetzt worden (M4.3 hatte nur Paket 1 und 2). |
| Ton wiederholt sich (L24) | M4.2 K10 | **Andere Ursache** (damals Funk-Ton). Der F8-Bericht hat weiterhin keine Audio-Zeile; deshalb wieder nur Hypothese. |

## 5. Vorschlag Arbeitspakete (nicht umgesetzt)

Aufwand relativ: S = klein, M = mittel, L = groß.

| Paket | Inhalt | Aufwand |
|---|---|---|
| **1 – Fehler zuerst: Boden, Ton, Bedienung** | L9, L10, L11 (mit Test und Diagnose), L24, L7, L4, L8, L18, L1, Partieuhr | **M** (Risiko bei L9/L11: Nachstellen) |
| **2 – Lagetisch, Akte, HUD** (nach PO-Entscheid) | L2, L5, L6, L22, L23, L17, L12, L21, L13; L3 als Muster Werkstattbüro; L19 | **L** (davon L3 M, der Rest je S) |
| **3 – Welt und Grafik** | L14, L15, Flussmuster, L20 (nach Klärung), L16, Fallschirm-Spitze | **M** |

Reihenfolge: 1 → 2 → 3. Paket 3 kann parallel laufen (andere Dateien).

## 6. Rückfragen an den PO

1. **Übergabefeld (L5):** Weg, erklären oder woanders hin (Vorschlag: ans Steckbrett)?
2. **Lagetisch-Mappe (L6):** zugeklappt mit Aufklappen bei Abstimmung – in Ordnung, oder ganz weg?
3. **Partiestart und Rollenwechsel (L13/L23):** immer in der Halle beginnen? Und darf man eine Rolle auch direkt am Pult übernehmen?
4. **Die drei Berichte ohne Text um 15:37:** ging es um das graubraune Band im Gelände oder um etwas anderes?

## Antworten PO (23.12.2026)
1. **Übergabefeld:** als Übergabezettel **ans Steckbrett** (nicht mehr im Bild).
2. **Mappe rechts am Lagetisch:** startet **zugeklappt**, öffnet bei Abstimmung/Vorschlag oder auf Knopfdruck.
3. **Partiestart zu Fuß in der Halle**; Rollen auch **am Arbeitsplatz holen** („Namensschild hierher holen“, Steckbrett zeigt es an).
4. **Berichte 15:37 ohne Text:** zeigen das **graubraune Band im Gelände** (Fehler).

## Nachtrag M4.7 Paket 1: Tankwart – warum die früheren Korrekturen nicht griffen (L9–L11)

Alle vier Tester-Fälle sind jetzt als Nachbau-Tests in `game/tests/suites/ai_ground/test_tankwart_m4_7.gd` (Platz aus `AirfieldLayout`, zwei Mechaniker, KI-Maschine in Automatik, Spieler-Maschine „Nur auf Funk“). Vor der Korrektur waren alle rot:

| Fall | Test | Befund vor M4.7 (gemessen) | Ursache im Code |
|---|---|---|---|
| 20-37-07 „tankwart geht einfach weg“ | `test_tester_20_37_07_tankwart_geht_weg` | Tankwart galt beim Pumpen als **frei** | `_work_on` setzte beim Pumpen `job_id = 0` (`_drop_focus(false)`); `free_crews`/`issue` werten „frei“ über `job_id` – der nächste Funkauftrag ging an ihn. |
| 20-37-52 „schlauch nicht abgeschlossen, anderer fährt weg“ | `test_tester_20_37_52_schlauch_nicht_ab_wagen_faehrt` | Wagen fuhr **97,5 m mit ausgelegtem Schlauch**; kein „komme danach“ | Nach dem Abkoppeln nahm der Tankwart sofort den nächsten Auftrag (Einrollen war nur Teil des späteren Aufräumens); der zweite Mechaniker fuhr im Schritt „bring“ ohne Einrollen los. „Kompletter Ablauf“ (`FULL_SERVICE`) stand nicht in `TRUCK_QUEUE_COMMANDS` → keine Meldung. |
| 15-22-32 „fährt nicht zurück“ | `test_tester_15_22_32_faehrt_nicht_zurueck` (1 Mechaniker) | nach 900 s: andere Maschine nicht voll, Spieler nicht betankt, Schlauch hängt, 2 Aufträge offen – **Verklemmung** | Der abgezogene Tankwart behielt den Anspruch am Pump-Auftrag (`_release_mine` lässt autonome Schritte stehen), durfte ihn aber als Auftragnehmer der Spieler-Maschine nicht mehr bearbeiten (`_job_allowed`); kein anderer durfte abkoppeln. Der M4.3-Hänger-Wächter schlug nicht an, weil die Position des Arbeiters sich änderte. |
| 15-22-32, zweiter Weg | `test_tester_15_22_32_wagen_stand_schon_da` | Wagen blieb nach dem Tanken **mit ausgelegtem Schlauch 27 m vom Stellplatz** stehen | „gehört zurück“ (`mark_return`) wurde nur gesetzt, wenn der Auftrag den Wagen fuhr; stand er schon in Reichweite, räumte niemand auf. |
| 20-39-39 „koppelt nicht ab wenn fertig“ | `test_tester_20_39_39_koppelt_nicht_ab_motor_laeuft` | kein Funk, keine Anzeige | `prop_danger` (Motor läuft, Spieler sitzt) sperrte den Schritt still; `_avoid_props` gab dabei sogar den Anspruch ab. |

Die M4.1-Sperre (`_holds_coupled_hose`) prüfte `job_id` – beim Pumpen 0 – und griff deshalb nie; ihr Test nutzte „Nur Tanken“ und einen ausdrücklich gewählten Mechaniker, nie den im Spiel empfohlenen „Kompletten Ablauf“ über Funk.

**Korrektur (Zustandsautomat des Tankauftrags):** Ab „Ankoppeln“ hält der Mechaniker den Auftrag (`GroundCrewBrain.hose_job`) bis **abgekoppelt und eingerollt**; erst dann ist er frei. Beim Pumpen bleibt er an der Maschine (nur Arbeit an derselben Maschine, sonst Helferplatz am Fahrwerk). Befehle für anderes werden vorgemerkt („koppele erst bei … ab und rolle ein, dann komme ich“) und danach ausgeführt (`run_deferred`, mit Tankwagen-Warteschlange). Der Tankwagen gilt bis dahin als belegt (`truck_busy_with`), „Kompletter Ablauf“ meldet „Tanke gerade … – Tanken komme danach, der Rest fängt an“. Nach jedem Tank-Auftrag wird eingerollt und der Wagen als „gehört zurück“ markiert. Kein Wagen fährt mit ausgelegtem Schlauch los (erst einrollen; hängt er an einer Maschine: warten mit Funk). Bei drehendem Propeller: Funk „Tank voll – Motor aus zum Abkoppeln, Propeller läuft“, Panel „wartet: Propeller läuft“ (`GroundJob.wait_note`, vom Hänger-Wächter ausgenommen); liegt der Stutzen klar außerhalb der Propellerzone und steht die Maschine im Leerlauf, koppelt er sicher ab (beim Jäger T1 liegt der Stutzen 0,6 m vom Motorpunkt – also warten).
