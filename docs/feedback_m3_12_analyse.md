# Analyse Tester-Feedback M3.12 (12 Berichte, F8)

Stand: 28.11.2026 · Branch `m3-15-feedback` · Quelle: `docs/tester_logs/feedback_m3_12/`
Gespielt: Xbox-Controller, Flug Realistisch, Bodenbetrieb Standard, Vegetation Hoch, RTX 3070.

Je Fall: Befund (Bericht, Log, Telemetrie, Bild) → Ursache → Lösung → Test.

## 1 + 11 · „nur einer zu sehen und direkt hergefahren sollen aber warten“ (16-05-54) · „Betankung und Munitionierung von selber, nicht hergerufen“ (16-15-49)

**Befund.** 16-15-49: nach dem Neustart (15:45 „Neue Maschine“) legt die Automatik sofort Auftrag 11–13 an; ab 16:02 steigen Mechaniker B in den Munitionswagen und A in den Tankwagen, ohne dass im Log ein „Funk an …“ steht. 16-05-54: Auftrag 5 (Tanken) läuft schon („Schritt bring“ −36,5 s), bevor der Funkspruch „Volltanken“ (−36,3 s) kommt; die Wagen standen schon an der Maschine. „Nur einer zu sehen“: Mechaniker A hat Tanken (Schlauch an) und Munition rechts gemacht, Mechaniker B war mit „Munition L · Kiste holen“ noch 49 m entfernt unterwegs (HUD: „Mechaniker B munitioniert auf“, Bericht: „Mechaniker B: unterwegs, Auftrag 6, 49 m“). Er war also nicht verschwunden, sondern kam vom Stellplatz nach, weil A beide Wagen schon an der Maschine hatte.

**Ursache.** `GroundCrewDispatch._check()` legt für jede abgestellte Maschine der eigenen Nation die Abfertigung als freie KI-Jobs an (Automatik aus M3 Paket 7a). Die Funk-Regel aus M3.5 war nur als „ein Befehl schaltet die Automatik für diese Maschine aus, bis zum nächsten Start“ umgesetzt (`auto_exclude`, wird beim Abheben gelöscht). Nach jedem Start oder Neustart fertigte die Automatik die Spieler-Maschine also wieder ungefragt ab.

**Lösung.** Neue Regel in `GroundCrewDispatch.radio_only(a)`: Für die Spieler-Maschine legt die Automatik die Jobs nur noch **reserviert** an. Sie stehen in der Liste „Arbeiten“, aber kein KI-Personal nimmt sie, und die Wagen bleiben am Stellplatz. Freigegeben werden sie nur durch den Funk („Volltanken“, „Aufmunitionieren“, „Kompletter Ablauf“ usw. über `dispatch.command` → `plan_for`). Ausnahmen:
- die neue Einstellung „Bodenpersonal (eigene Maschine): Nur auf Funk / Automatik“ (`[m3_15] abfertigung`, Standard „Nur auf Funk“),
- der Funkbefehl „Automatik“ für diese Maschine (`set_self_service(a, false)`),
- `dispatch.auto_player = true` (z. B. für Tests),
- KI-Maschinen, die die Automatik weiter immer abfertigt.

Der Selbsttest (Phase C) fordert die Abfertigung jetzt ausdrücklich an (`ops.dispatch.command(FULL_SERVICE, pl)`, wie Funk Kanal 4). Der Alarmstart (`Turnaround.start_alarm`) bleibt eine Lage-Anforderung der Platzleitung und fertigt weiter sofort ab.

**Test.** `ai_ground/test_ground_crew.gd::test_player_service_only_on_radio`: ohne Funk sind die Jobs reserviert, das Personal bleibt frei und der Tankwagen steht still. Nach `command(FULL_SERVICE)` arbeitet das Personal, und eine KI-Maschine wird weiter automatisch abgefertigt. `test_priorities_and_lod_switch` setzt jetzt `auto_player` (Priorität gilt für die Automatik).

## 2 · „motor läuft weiter“ (16-07-28)

**Befund.** Start mit Vollgas, bei 495,9 s „Abschuss: Blau 1 (Absturz)“, Pilot tot. Ab da ist die Telemetrie eingefroren (2534 U/min, Gas 100 %), weil das Wrack eingefroren wird (`Aircraft._on_grounded` → `freeze`). Das Schalterpanel zeigt weiter „läuft“ (grüne Lampe), und der Bericht nennt „Zustand läuft“. Der Motorklang selbst ist bei `is_destroyed` stumm (`AircraftSound`), aber Panel, Bericht und Zustand bleiben auf „läuft“.

**Ursache.** `EngineControl` kennt in der Phase RUNNING nur „kein Treibstoff“, „Zündung/Gemisch aus“ und „Pumpe aus“ als Abstellgründe, nicht Abschuss oder Absturz.

**Lösung.** RUNNING → STOPPING (Pumpe und Zündung aus), sobald `is_destroyed`, `engine_dead` oder `outcome == CRASHED` gilt.

**Test.** `world/test_engine_control.gd::test_engine_stops_when_destroyed`.

## 3 + 4 + 11 · „frame propleme“ (31 fps), ohne Text (35 fps), 16-15-49 (37 fps), zu Fuß

**Befund.** Alle drei Berichte entstanden zu Fuß am Platz, während beide Mechaniker Aufträge hatten („unterwegs, Auftrag …“): Mittel 57–68 fps, kürzeste Einzelbilder 12,8–16,7 fps. Zu Fuß ohne Arbeit des Personals (16-09-36) lag die Rate bei 84 fps, im Flug bei 67–100 fps. Der aussagekräftigste Wert ist 16-17-54: im **Pausenmenü am Boden auf dem Platz 144 fps**. Dabei wird dieselbe Szene mit Gras, Bäumen, Schatten und Hallen gerendert, nur Physik und Spiel-Skripte stehen. Die GPU ist also nicht der Engpass, sondern die CPU-Seite (Skripte, KI).

**Ursache (gemessen, siehe „Leistung“).** `GroundCrewDispatch._watched()` suchte die Flugzeuge bei jedem Aufruf mit `watch_root.find_children("*", "Aircraft", true, false)` im **ganzen Spielbaum**. Aufgerufen wurde das je Platz (2×) und je Mechaniker (4×, Propellerzone `_avoid_props`/`_prop_push`) in jedem Physik-Tick. Zu Fuß am Boden hat der Baum zusätzlich Tausende Knoten der Baum-Kollision um die Kamera (Vegetation-Zellen bis 700 m, im Flug in der Höhe nicht). Gemessen: Dispatch 1,1–1,3 ms und Mechaniker 1,1 ms je Tick allein für diese Suche, zusammen gut 2,2 ms. Dazu kommt die Wegsuche (A* in GDScript, einzelne Aufrufe bis 8–12 ms) während der Abfertigung. Liegt der Physik-Tick auf dem PC des Testers über 16,7 ms, rechnet Godot zwei Physik-Ticks je Bild (Aufholen), und die Bildrate fällt auf rund die Hälfte. Das passt zu 31–37 fps mit Spitzen auf 13–17 fps.

Die anderen Verdächtigen haben wir gemessen bzw. ausgeschlossen:
- TreeObstacles: im Mittel 0,15 ms. Die einmalige Spitze von 300 ms fällt beim Partiestart an.
- Physik-Skripte der Flugzeuge: 0,3 + 0,6 ms.
- Wagen: 0,4 ms.
- Spielerfigur: 0,15 ms.
- Funk-UI und Process insgesamt: 2–3 ms je Bild.
- Gras, Bäume und Schatten: laut 144 fps im Pausenmenü auf derselben Stelle nicht der Engpass.

**Lösung.** `_watched()` liest die Flugzeuge aus der Liste der angemeldeten Flugzeuge (`GroundNav.movers`, Aircraft meldet sich in `_enter_tree` an, Filter `watch_root.is_ancestor_of`) statt den Baum zu durchsuchen. Die Wegsuche hat jetzt Messzähler (`GroundNav.stat_*`). Ein Wechsel auf `AStarGrid2D` (C++) halbierte zwar die Spitzen (12 → 6 ms), änderte aber die Wege (andere Gleichstände) und machte die Abfertigung im Test `test_turnaround_no_penetration` um 6 s langsamer (über der Grenze). Deshalb ist er zurückgenommen und als offener Punkt notiert.

**Test.** Diagnose `tests/diag/airfield_perf_diag.gd` (Hauptszene, aussteigen am Abstellplatz, Funk „Kompletter Ablauf“, 60 s). Funktional bleiben `test_turnaround_no_penetration`, `test_auto_service_without_command` und der Selbsttest grün.

## 5 · „keine kollision bei hallen“ (16-09-16)

**Befund.** Figur bei x −9088,8 / z 9011,8, Kamera steckt im Torflügel der Halle.

**Ursache.** `AirfieldOps._buildings()` gab den Hallen nur Rückwand, Seitenwände und Dach als Kollision. Die **Torwand fehlte ganz**, weil das Tor als offen galt, obwohl das Modell (`hangar.glb`) eine Torwand mit 16 × 5,6 m Öffnung hat und darin zwei Torflügel (x 0 … 8) geschlossen stehen. Außerdem ragten die Seitenwände 6 m über die Vorderkante auf das Vorfeld hinaus (Maße nach der Bodenplatte `frame`, z bis −15), was unsichtbare Wände ergab.

**Lösung.** Neue `_hangar_collision(h)` nach den Modellmaßen (x ±12, z −9 … +9, Höhe 8,5 m): Rückwand, Seitenwände (nur bis zur Torwand), Dach, Torpfeiler, Sturz über der Öffnung und je geschlossenem Torflügel (`door_leaf_*` in der Öffnung) eine Box. Der offene Teil des Tors (x −8 … 0, 8 m) bleibt Durchgang für Figur, Wagen und Flugzeug. Ebene WORLD, damit gilt sie für Figur, Wagen und Flugzeug.

**Test.** `ai_ground/test_ground_nav.gd::test_hangar_collision`: Strahl von vorn durch die geschlossene Torhälfte trifft, durch die offene Hälfte trifft er nicht, Seitenwand trifft, das Vorfeld vor dem Tor ist frei.

## 6 · „fahrzeug steck“ (16-09-36)

**Befund.** Mechaniker A fährt nach „Aufmunitionieren erledigt, räume auf und fahre zurück“ den Munitionswagen zurück (Sitzwechsel −11,2 s), steht aber mit 0 km/h und KI-Fahrer neben dem Heck der Maschine (Bild: Wagen rechts hinter dem Leitwerk, Nase zur Maschine hin).

**Ursache.** Der Wagen steht auf dem Halteplatz neben dem Heck, mit der Nase in Fahrtrichtung zur Maschine. Der Weg zum Stellplatz verlangt eine Wende. `_drive_blocked()` findet im Fahrweg direkt vor der Front das Leitwerk bzw. den Flügel der Maschine und bremst. Eine Befreiung gab es nicht, deshalb wartete der Wagen unbegrenzt.

**Lösung.** Neue Befreiung in `GroundCrewBrain._unstick()`:
1. Steht der Wagen 3 s vor einem Hindernis und ist hinter ihm frei, setzt er 2,5 s zurück, gegengelenkt (die Nase dreht zum Ziel), und fährt dann weiter.
2. Fallback: Kommt er 30 s lang dem Ziel nicht um mindestens 1 m näher, wird er an die nächste freie Stelle beim Ziel gesetzt (Log „Bodenpersonal: … festgefahren, umgesetzt“). Das zeigt der Feedback-Log künftig an.

**Test.** `ai_ground/test_crew_orders.gd::test_cart_unstick_behind_tail`: Munitionswagen mit der Nase dicht vor dem Leitwerk, Befehl „Munitionswagen wegschicken“. Er setzt zurück und erreicht den Stellplatz.

## 7 · „funk bleibt stehen“ (16-12-52)

**Befund.** Im Flug (Alarmstart) steht unten rechts das Funkgerät-Kästchen „Kanal 2 – Munition · Tankwart: zurück am Stellplatz“ über dem Schadens- und Munitionspanel. Die Meldungen der Mannschaft kamen während des Starts im Abstand von 6 s (−9,8 s, −3,6 s).

**Ursache.** Bei geschlossenem Funkgerät blendet `RadioPanel` die letzte Antwort 10 s lang ein, auch im Flug. Die Meldungen des Bodenpersonals beim Aufräumen halten das Kästchen so über längere Zeit stehen.

**Lösung.** Im Flug keine eingeblendeten Antwortzeilen und kein Empfangston (`RadioPanel.show_answers = ground`). Das Gerät selbst schloss sich im Flug schon vorher. Die Antworten bleiben im Kanal-Log und sind nach der Landung im Gerät lesbar.

**Test.** `ui_ground/test_radio.gd::test_no_answer_box_in_flight`.

## 8 · „ansicht flieger und nicht fallschirm“ (16-14-38)

**Befund.** Flügelbruch, 2,5 s später Notausstieg in etwa 730 m. Das Bild zeigt die Verfolgerkamera am trudelnden Flugzeug, kein Fallschirm.

**Ursache.** `CameraRig` hat nur die Absturzkamera, die dem Flugzeug folgt. Den Fallschirm (`DamageModel.parachute`) kennt sie nicht.

**Lösung.** Nach dem Notausstieg (`pilot_state == EJECTED`, Fallschirm vorhanden) folgt die Kamera dem Springer: 14 m hinter und 4 m über ihm, nach Fallrichtung ausgerichtet, nie unter dem Gelände. Nach der Landung bleibt sie bei ihm, bis der Schirm verschwindet (10 s). Danach kommt wie bisher die Absturzkamera, bis zum Neustart.

**Test.** `world/test_parachute_camera.gd`: Ausstieg im Flug, nach 2 s ist die Kamera höchstens 25 m vom Fallschirm entfernt und mehr als 50 m vom Flugzeug.

## 9 · „motor dreht auf realistisch obwohl kein pumpen und nichts ein sind“ (16-15-19)

**Befund.** Neustart nach dem Notausstieg: das Log zeigt im selben Tick „Motor-Phase: aus“, „Neue Maschine“ und „Motor-Phase: läuft“. Der Bericht nennt danach „Schalter: Hauptschalter an, Pumpe an, Zündung an“ und 914 U/min, obwohl der Spieler nichts geschaltet hat. Nach dem Absturz-Neustart 16-08-05 blieb der Motor dagegen korrekt aus.

**Ursache.** `SpawnManager.spawn_on_ground()` ruft `EngineControl.cold()`. Im nächsten Physikschritt erkennt `EngineControl` aber einen „Teleport“ (> 40 m Sprung) und prüft „in die Luft gesetzt?“ anhand der **Telemetrie, die noch aus dem Flug vor dem Neustart stammt** (Höhe 324 m, 425 km/h). Daraufhin schaltet `warm()` alle Schalter an und lässt den Motor laufen. Nach dem Absturz-Neustart stand die alte Telemetrie auf „am Boden“, deshalb trat der Fehler dort nicht auf.

**Lösung.** `cold()` merkt sich die neue Position, ist also kein Teleport mehr. Die Erkennung „in die Luft gesetzt“ liest den aktuellen Körperzustand (Höhe über Grund aus der Position, `linear_velocity`) statt der Telemetrie. In Realistisch springt der Motor damit nur nach Hauptschalter, Pumpe, Zündung und Anlasser an. Arcade bleibt bei „eine Taste“.

**Test.** `world/test_engine_control.gd::test_ground_respawn_after_flight_stays_cold`: Flug in 700 m, Neustart am Boden mit `cold()`, nach 2 s ist der Motor aus und alle Schalter sind aus, der Anlasser ohne Schalter startet nicht.

## 10 · „meldung für wo man eingreifen soll“ (16-15-29)

**Befund.** Mitten am Rumpf steht „Kiste hier holen / Interagieren“ mit Ring. Das ist die 3D-Hilfsmarkierung am Kistenplatz des Munitionswagens, der hinter der Maschine steht. Die Markierung wird ohne Tiefentest gezeichnet und erscheint deshalb „im Flugzeug“.

**Klärung durch den Product Owner.** Diese Führungsmarkierungen (Kreis, Pfeil, Beschriftung zu Kiste, Wagen, Klappen) sollen nach dem Tutorial nicht mehr erscheinen. Im freien Spiel gilt die Realismus-Regel ohne HUD-Hilfen. Der normale Interaktions-Prompt, wenn man direkt vor dem Objekt steht, bleibt.

**Lösung.** Die Einstellung „Interaktionshilfen“ (`[m3_5] hilfen`, Standard an) heißt jetzt „Hilfsmarkierungen“ (`[m3_15] hilfsmarken`) mit **Standard aus**. Der neue Schlüssel sorgt dafür, dass ein gespeichertes „an“ aus M3.12 nicht weiter gilt. Das Tutorial zeigt seine Markierungen weiterhin immer (`InteractionGuide.override`). Den Interaktions-Prompt in Bildmitte (`InteractionHint`) betrifft das nicht.

**Test.** `ui/test_interaction_guide.gd::test_markers_off_by_default`: Ohne Einstellung zeigt die Automatik keine Markierungen. Mit Tutorial-Override erscheinen sie.

## 12 · „man kann nicht mit Controller im Menü bestätigen“ (16-17-54)

**Befund.** Pausenmenü offen, „Beenden“ ist markiert, Navigation mit Steuerkreuz bzw. Stick ging also, aber A bestätigte nicht.

**Ursache (geprüft mit Godot 4.7.2).** `MenuList` (Haupt-, Pausen- und Einstellungsmenü, Tastenbelegung) wertet die eingebauten Aktionen `ui_accept`/`ui_cancel` aus. Diese enthalten in Godot 4 nur Tasten (`ui_accept`: Enter, Kp Enter, Leertaste; `ui_cancel`: Escape), während `ui_up`/`ui_down` Steuerkreuz und Stick enthalten. Deshalb funktionierte nur das Navigieren.

**Lösung.** `InputBindings.ui_pad()` (aus `setup()`) ergänzt `ui_accept` um A und `ui_cancel` um B, dazu Steuerkreuz und linken Stick für `ui_up/down/left/right`, falls sie fehlen. Damit funktionieren Hauptmenü, Pausenmenü, Einstellungen (◀ ▶ mit Steuerkreuz), Tastenbelegung (A = ändern, B = zurück) und die Steuerungsseite (A/B schließt). Beim Warten auf eine neue Taste bricht B jetzt ab; vorher wartete es nur auf Tastatur oder Maus. Die Feedback-Eingabe hatte A = speichern und B = abbrechen schon (`Feedback._typing_input`).

**Test.** `ui/test_menu.gd::test_pad_accept_cancel`: Joypad-Ereignis A im Pausenmenü löst „Fortsetzen“ aus, B auf der Einstellungsseite führt zurück.

## Leistung (CPU, headless)

Messung: `godot --headless --path . --fixed-fps 60 --script res://tests/diag/airfield_perf_diag.gd -- 60 [--ohne-funk] [--im-cockpit]`. Gemessen wurde die Bildzeit ohne Rendern (reine CPU, Container, nicht der PC des Testers).

| Lage | vorher Mittel / p95 / max | nachher Mittel / p95 / max |
|---|---|---|
| zu Fuß, Abfertigung läuft (2 Mechaniker, Wagen) | 7,58 / 11,9 / 36,2 ms | 3,15–3,87 / 4,1–5,3 / 15–25 ms |
| zu Fuß, ohne Abfertigung | 5,90 / 9,0 / 22,4 ms | – |
| im Cockpit am Boden | 5,56 / 7,7 / 14,0 ms | 2,99 / 3,8 / 14,6 ms |

Aufschlüsselung vorher (je Physik-Tick, zu Fuß mit Abfertigung):

| Posten | Zeit je Tick |
|---|---|
| Dispatch | 1,2 ms (davon `find_children` 1,07 ms) |
| Mechaniker | 1,9 ms (davon Propellerzone/`find_children` 1,1 ms, Arbeiten/Wegsuche 0,7 ms mit Spitzen bis 9 ms) |
| Flugzeug-Physik | 0,9 ms |
| Wagen | 0,4 ms |
| Figur | 0,15 ms |
| TreeObstacles | 0,15 ms |
| Feedback-Rekorder | < 0,01 ms |
| übrige Skripte | < 0,1 ms |

Die CPU-Zeit je Bild sinkt damit etwa um die Hälfte. Die verbleibenden Spitzen kommen von einzelnen Wegsuchen (GDScript-A*, bis etwa 8–12 ms).

**GPU (Schätzung).** Im Pausenmenü auf dem Platz erreichte die RTX 3070 144 fps, also unter 7 ms je Bild mit Gras (Stufe Hoch: 64 m Radius, 0,5-m-Raster ≈ 65 000 Büschel), Bäumen, Schatten und Hallen. Die GPU ist damit nicht der Engpass. Ziel 60+ fps bei Grafik Standard (Vegetation Mittel) sollte erreichbar sein. **Bitte auf dem PC des Testers nachmessen:** zu Fuß während der Abfertigung, Vegetation Hoch und Mittel, F8-Bericht „Bildrate“.

## Selbsttest

Headless (`-- --selbsttest`, Hauptszene, kein Export) bestanden: D1, C (fertig nach 103 s, Erhalt 0,49 l), D2, D3, E (68 s). Phase C fordert die Abfertigung jetzt ausdrücklich per Funk-Befehl an.

## Offene Punkte

- Wegsuche als C++-`AStarGrid2D` (Spitzen halbiert) braucht eine Anpassung der Gleichstand-Regel bzw. der Test-Grenze. Zurückgestellt.

## Nachtrag: Entscheidungen des Product Owners

- **Alarmstart:** Das Personal fertigt die eigene Maschine weiter automatisch ab. Das bleibt unverändert.
- **Aussteigen am Boden mit laufendem Motor:** In Arcade stellt `Game.stop_engine_on_exit()` den Motor beim Aussteigen ab. In Realistisch läuft er weiter. Test: `world/test_exit_and_parachute_hud.gd::test_exit_engine_arcade_vs_realistic`.
- **Fallschirm-HUD:** Am Fallschirm blendet `CombatHud` Flug-Panel, Kompass, Schalter, Waffen, Radar, Marker und Warnungen aus (`parachute_view`). Meldungen bleiben. Test: `test_parachute_hides_flight_data`.
