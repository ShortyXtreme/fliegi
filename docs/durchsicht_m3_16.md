# Durchsicht Branch m3-16 (M3.13 Texturen/Himmel, M3.14 Sound, M3.15 Tester-Feedback)

Stand: 03.12.2026 · geprüft: `m3-16` @ 4c9ff6d gegen `main` @ c2972c3 · unabhängiger Prüfer (nicht an der Arbeit beteiligt)
Grundlage: `git diff c2972c3..m3-16`, `docs/feedback_m3_12_analyse.md`, die 12 Tester-Berichte mit Bild, `docs/screens_m3/m3_13_*.png`,
`docs/m3_vertrag.md`, `docs/entscheidungen.md`, Testläufe (siehe Abschnitt „Teststand“).

Aufwand: **S** bis etwa 2 h, **M** bis etwa 1 Tag, **L** mehr.

## Übersicht

| Priorität | Anzahl | davon in dieser Durchsicht behoben |
|---|---|---|
| MUSS vor Release | 1 | 1 |
| SOLLTE | 13 | 0 |
| KANN später | 20 | 0 |

---

## MUSS vor Release

### M1 · Alarmstart fertigt die eigene Maschine nicht ab, wenn sie schon steht — **behoben**
- **Datei:** `game/ground_ops/turnaround.gd:107` (`Turnaround.quick_service`), Ursache in `game/ai/ground/ground_crew_dispatch.gd:215–220` (M3.15 „nur auf Funk“)
- **Beschreibung:** Seit M3.15 legt die Automatik für die abgestellte Spieler-Maschine die Jobs **reserviert** an. Der Alarmstart ruft `quick_service()`, und `plan_service()` legt keine neuen Jobs an, weil schon welche offen sind. Die vorhandenen Jobs bekamen nur die Alarm-Priorität, blieben aber reserviert. Kein KI-Mechaniker nahm sie.
- **Auswirkung für den Spieler:** Der Alarm kommt alle 12–15 min, meist während man am Platz steht. Dann rührt sich das Personal nicht, der Alarmstart ist praktisch nicht zu schaffen. Das widerspricht dem PO-Entscheid („Alarmstart: Das Personal fertigt die eigene Maschine weiter automatisch ab“, Analyse, Nachtrag).
- **Korrektur:** `quick_service()` hebt die Reservierung der offenen Jobs der Maschine auf (`j.reserved = false`). `plan_for(QUICK_SERVICE)` tat das schon. Der Alarm ist laut PO eine Lage-Anforderung und darf deshalb auch Selbstbedienungs-Jobs freigeben.
- **Test:** `ai_ground/test_ground_crew.gd::test_alarm_releases_radio_reservation`. Er war vor der Korrektur rot („nach Alarm 4 Jobs frei false“) und ist danach grün.
- **Aufwand:** S (erledigt)

---

## SOLLTE (deutliche Verbesserung, wenig Aufwand)

Die Reihenfolge entspricht der Wichtigkeit für den nächsten Testlauf.

### S1 · Fehlerbild 5 („keine kollision bei hallen“) nur zur Hälfte behoben: Kamera steckt weiter in der Wand
- **Datei:** `game/characters/crew/crew_camera.gd:100–110` (`_character_xf`, `THIRD_DIST` 3 m)
- **Beschreibung:** Die neue Hallen-Kollision hält jetzt die **Figur** auf. Das Bild des Testers zeigt aber die **Kamera** im Torflügel. Die Verfolgerkamera kennt nur das Gelände (`WorldGround.height_at`) und hat keinen Strahl gegen Wände. Steht die Figur mit dem Rücken an der Hallenwand, einem Wagen oder dem Rumpf, liegt die Kamera weiterhin im Objekt.
- **Auswirkung:** Der Tester sieht dasselbe Bild wieder und meldet den Fall erneut.
- **Vorschlag:** Einen Strahl bzw. `SphereCast` (Radius 0,2 m) von Pivot zur Wunschposition gegen die Ebene WORLD und die Fahrzeuge werfen und die Kamera an den Treffer heranziehen (wie ein `SpringArm3D`). Dazu ein Test: Figur mit dem Rücken an der Torwand, die Kamera liegt vor der Wandebene.
- **Aufwand:** S–M

### S2 · „Nur auf Funk“ ist im Spiel nicht zu erkennen: Arbeiten zeigen „frei“, nirgends steht, wie man das Personal ruft
- **Datei:** `game/ui/ground/ground_hud_data.gd:50` (`worker_name` → „frei“), `game/ui/ground/aircraft_status_panel.gd:108`, `game/ui/ground/ground_help.gd:101–105` (Tipps)
- **Beschreibung:** Die reservierten Jobs erscheinen in der Liste „Arbeiten“ wie bisher als „frei“. Das hieß bisher „das Personal übernimmt gleich“. Die F1-Hilfe (Tipps zu Fuß) nennt die neue Regel nicht.
- **Auswirkung:** Der Tester wartet auf das Personal, das nie kommt (Gegenstück zu Fall 1/11). Er weiß nicht, dass er Kanal 4 › „Kompletter Ablauf“ funken oder die Einstellung umstellen muss.
- **Vorschlag:** Reservierte Jobs ohne Bearbeiter als „auf Funk“ (bzw. „du“ bei Selbstbedienung) anzeigen, gedimmt. Dazu ein F1-Tipp: „Personal kommt nur auf Funk: Funkgerät › Kanal 4 › Kompletter Ablauf (Einstellung ‚Bodenpersonal‘).“ In der Abfertigungs-Anzeige beim Aussteigen einmal „Abfertigung per Funk anfordern“ zeigen.
- **Aufwand:** S

### S3 · Readme, Build-Readme und Changelog nicht auf Stand
- **Datei:**
  - `game/README.md:21`: „Die Automatik versorgt gelandete Maschinen ohne Befehl (Spieler-Maschine zuerst)“. Das gilt seit M3.15 nicht mehr.
  - `docs/build_readme.md:31`: „Himmel aus einem echten Foto-Panorama“. Seit 1980b5c ist der sichtbare Himmel prozedural, das HDRI liefert nur noch Licht und Reflexe.
  - `docs/build_readme.md`: Es fehlt „Neu in M3.15“: Personal nur auf Funk, neue Einstellung „Bodenpersonal (eigene Maschine)“, Hilfsmarkierungen standardmäßig aus, A/B in Menüs, Motor bleibt nach Neustart kalt, Fallschirmkamera, Arcade stellt beim Aussteigen ab.
  - `docs/changelog.md`: endet bei M3.11, M3.12 bis M3.15 fehlen. Laut Vertrag §3 ist das eine Integrationsaufgabe.
  - `README.md:10`: „Stand: Meilenstein 2 (M2.2)“.
- **Auswirkung:** Der Tester hält das gewollte Verhalten (Personal wartet, Motor kalt, keine Ringe) für neue Fehler.
- **Vorschlag:** Abschnitte ergänzen bzw. korrigieren. Wenn die Version erhöht wird, Fenstertitel und Readme in einem Schritt anpassen.
- **Aufwand:** S

### S4 · Pausenmenü: „Beenden“ und „Zum Hauptmenü“ ohne Rückfrage
- **Datei:** `game/ui/menu/game_menu.gd:193–195`
- **Beschreibung:** Mit A auf „Beenden“ endet das Spiel sofort (`get_tree().quit()`), „Zum Hauptmenü“ verwirft die Partie. Seit M3.15 bestätigt A im Menü wirklich. Auf dem Bild von Fall 12 stand der Fokus genau auf „Beenden“.
- **Auswirkung:** Ein versehentlicher Druck auf A, zum Beispiel nach dem Navigieren mit dem Stick, beendet die Partie ohne Speichern.
- **Vorschlag:** Eine Zeile „Wirklich beenden? A = ja, B = nein“ (zweiter Druck auf A innerhalb von 3 s, sonst zurück). Test in `ui/test_menu.gd`.
- **Aufwand:** S

### S5 · Himmel: teurer Raymarch in voller Auflösung, Radiance wird ständig neu gerechnet
- **Datei:** `game/world/terrain/sky_hdri.gdshader:63–113` (bis 64 Schritte × 5–6 Texturabrufe je Himmelspixel), `game/world/terrain/terrain_world.gd:524–526`
- **Beschreibung:**
  - Der sichtbare Himmel rechnet die Cumulus-Schicht je Pixel in voller Bildauflösung.
  - Der Shader nutzt `TIME`. Godot rendert den Himmel deshalb jedes Bild neu und die Radiance (Modus INCREMENTAL) fortlaufend, obwohl der Cubemap-Durchgang nur das HDRI liest.
  - Gemessen wurde das nicht. Die Leistungsanalyse M3.15 lief headless, also ohne GPU.
- **Auswirkung:** Die mit M3.15 gewonnene Bildzeit am Platz kann der Himmel teilweise wieder aufbrauchen, besonders in 1440p/4K und beim Blick nach oben im Flug. Der Tester hatte 31–37 fps.
- **Vorschlag:**
  - `render_mode use_half_res_pass` (oder quarter) und die Wolken in `AT_HALF_RES_PASS` rechnen.
  - Den Wolkenzug statt über `TIME` über ein eigenes Uniform führen, das `_update_sky` alle 5 s setzt (wie `cloud_wind`). Dazu `Sky.PROCESS_MODE_QUALITY`, damit die Radiance nur bei Änderung neu entsteht.
  - Auf dem PC des Testers mit F8 „Bildrate“ messen: Himmel im Bild und am Boden.
- **Aufwand:** M

### S6 · Wagen-Befreiung: Umsetzen nach 30 s ohne Rücksicht auf Figuren und sichtbar
- **Datei:** `game/ai/ground/ground_crew_brain.gd:583–592`
- **Beschreibung:** Der Rückfall „umsetzen“ sucht die freie Stelle mit `GroundNav.obstacles([v, body()], false, false)`, also **ohne Fußgänger** (`with_walkers = false`). Er greift auch dann, wenn der Wagen zu Recht wartet, etwa weil der Spieler 30 s vor ihm steht oder eine Maschine rollt.
- **Auswirkung:** Der Wagen springt vor den Augen des Spielers ans Ziel und kann dabei in der Figur oder einem Mechaniker landen.
- **Vorschlag:**
  - `with_walkers = true` setzen.
  - Den Zähler nicht hochzählen, solange `_drive_blocked` von einem Fußgänger oder einem rollenden Flugzeug kommt.
  - Nur umsetzen, wenn der Wagen nicht im Sichtkegel der Kamera steht (oder mehr als 60 m entfernt ist).
  - Test für den Rückfall: Er ist bisher ungetestet, `unstick_count[1]` bleibt im Test 0.
- **Aufwand:** S

### S7 · Einstellung „Bodenpersonal (eigene Maschine)“: Umschalten wirkt nicht sofort, und der in der Analyse genannte Funkbefehl „Automatik“ fehlt
- **Datei:** `game/ui/menu/game_settings.gd:150`, `game/ai/ground/ground_crew_dispatch.gd:215–238`, `game/ground_ops/radio/radio_channel.gd:67–72`
- **Beschreibung:**
  - Stellt der Spieler im Pausenmenü auf „Automatik“, bleiben die schon angelegten Jobs reserviert. `_check` legt nichts neu an, solange Jobs offen sind. Erst nach dem nächsten Start oder der nächsten Landung greift die Einstellung.
  - Die Analyse (Fall 1/11) nennt als Ausnahme den „Funkbefehl ‚Automatik‘“. Im Funkgerät gibt es ihn aber nicht. Er existiert nur als `Command.AUTO` im alten Befehlsrad.
- **Auswirkung:** Der Spieler schaltet um, und es passiert nichts. Er hält die Einstellung für kaputt.
- **Vorschlag:**
  - In `apply_runtime` bzw. über ein Signal für alle Plätze `set_self_service(a, false)` auf die Spieler-Maschine anwenden, wenn `player_auto` wechselt.
  - Kanal 4 um „Automatik an/aus“ ergänzen oder die Analyse korrigieren.
- **Aufwand:** S

### S8 · Abfertigungsuhr läuft ab dem Aussteigen, auch wenn niemand gerufen wurde
- **Datei:** `game/world/game.gd:396` (`turnaround.start(a)` beim Aussteigen)
- **Beschreibung:** Mit „nur auf Funk“ zählt die Uhr „ABFERTIGUNG“ auch die Zeit, in der der Spieler herumläuft, bevor er funkt. Die „Bestzeit“ und die Sterne (`Turnaround.stars`) messen dann nicht mehr die Abfertigung.
- **Auswirkung:** Die Wertung ist unfair und verwirrend. Die Uhr läuft, während alle stehen.
- **Vorschlag:** Die Uhr beim ersten Funkbefehl oder beim ersten begonnenen Job starten (Signal `job_progress` für diese Maschine). Bis dahin „bereit – per Funk anfordern“ anzeigen (siehe S2).
- **Aufwand:** S

### S9 · Tutorial-Markierungen weiterhin ohne Tiefentest („im Flugzeug“)
- **Datei:** `game/ui/ground/interaction_guide.gd:42`, `:184` (`no_depth_test = true`)
- **Beschreibung:** Fall 10 ist für das freie Spiel durch „Standard aus“ gelöst. Im Tutorial werden Ring und Beschriftung aber immer gezeichnet, weiter durch Rumpf und Flügel hindurch. Dort sind sie ausdrücklich gewollt.
- **Auswirkung:** Im Tutorial, also beim ersten Eindruck, sieht man denselben Darstellungsfehler wie auf dem Bild von Fall 10.
- **Vorschlag:** Den Ring mit Tiefentest zeichnen. Die Beschriftung bleibt oben, wird aber ausgeblendet oder halbtransparent, wenn ein Strahl Kamera → Marker vorher trifft. Alternativ einen Tiefentest mit leichtem Versatz zur Kamera verwenden.
- **Aufwand:** S–M

### S10 · Hecken als glatte Quader: optisch eine Mauer, fliegerisch eine Falle
- **Datei:** `game/world/terrain/airfield_dressing.gd:496–522` (Hecke als MultiMesh aus Boxen)
- **Beschreibung:** Auf dem Bild von Fall 2 („motor läuft weiter“) liegt das Wrack an einem großen, glatten grünen Balken. In `m3_13_himmel_boden.png` stehen die Hecken als schwarze Rechtecke am Horizont. Die neuen Boden- und Holztexturen lassen die texturlose Box noch mehr herausstechen.
- **Auswirkung:** Unglaubwürdig. Der Tester kommt an der Hecke ums Leben, ohne sie als Hindernis zu lesen.
- **Vorschlag:** Hecke aus einzelnen Büschen (Vegetation-Multimesh, Arten „Busch“), Kollision bleibt als Box. Kurzfristig wenigstens Kronen-Shader (`tree.gdshader`, Modus Krone) mit Rauschen an den Kanten auf die Box legen.
- **Aufwand:** M

### S11 · Wegsuche: Spitzen 8–12 ms bleiben die Hauptursache der Ruckler am Platz
- **Datei:** `game/ai/ground/ground_nav.gd:192` (`find_path`, GDScript-A*), Analyse „Offene Punkte“
- **Beschreibung:** Nach der Korrektur liegen Mittel und p95 gut, die Spitzen (max. 15–25 ms je Bild) kommen aber aus einzelnen Wegsuchen. Bei mehr als 16,7 ms rechnet Godot zwei Physik-Ticks je Bild, und das Ruckeln ist wieder da, nur seltener.
- **Auswirkung:** Fall 3/4 wird wahrscheinlich als „seltener, aber noch da“ zurückkommen.
- **Vorschlag:**
  - Wegsuche über mehrere Ticks verteilen: Zeitbudget von 2 ms je Tick, Ergebnis im nächsten Tick.
  - Oder `AStarGrid2D` mit gleicher Gleichstand-Regel: fester Tie-Break über die Knotennummer, Testgrenze in `test_turnaround_no_penetration` neu begründen.
- **Aufwand:** M

### S12 · Heller Streifen am Horizont zwischen Gelände und Himmel
- **Datei:** `game/world/terrain/sky_hdri.gdshader:115–121` (Dunst `haze`), `terrain_world.gd:511` (`FOG_COLOR`)
- **Beschreibung:** In `m3_13_himmel_boden.png` liegt zwischen Heckenlinie und Himmel ein hellgrauer, fast weißer Streifen. Er wirkt wie Wasser oder Schnee. Aus 1.500 m (`m3_13_himmel_luft.png`) hat der Himmel unter dem Horizont ein flaches Graublau, das wie Meer aussieht. Ursache: Der Himmelsdunst (Horizontfarbe × 0,75) ist heller als das vernebelte Gelände, und darunter folgt `horizon_color * 0.8`.
- **Auswirkung:** Die Kante zwischen Erde und Himmel fällt auf und betont den harten Kartenrand (bekannter Punkt).
- **Vorschlag:** Dunst unter 0° auf die tatsächliche Nebelfarbe des Geländes in Kartenrandentfernung bringen (Nebelfarbe × Lichtstärke, nicht die reine Horizontfarbe). Unter dem Horizont einen dunkleren, grünlichen Dunstverlauf statt Graublau verwenden.
- **Aufwand:** S

### S13 · Godot bricht nach den Duell-Tests beim Beenden mit Heap-Fehler ab (älter als dieser Branch)
- **Datei:** `game/tests/run_tests.sh:11` (Exit-Code), Ursache unbekannt (Programmende nach `tests/suites/ai/test_duels.gd`)
- **Beschreibung:** `--suite=slow --file=test_duels` meldet „4/4 Tests bestanden“, danach bricht der Prozess mit `corrupted size vs. prev_size in fastbins` bzw. `double free or corruption (!prev)` ab (Exit 134). Reproduziert mit `--only=test_duel_hash_reproducible` (20 s), 2 von 2 Läufen. **Auf main (c2972c3) genauso**, also keine Folge von M3.13 bis M3.15. Fast, ai_ground und airfield enden sauber (Exit 0).
- **Auswirkung:** Der Testlauf ist trotz grüner Tests rot (`set -e`), echte Fehlschläge gehen darin unter. Hat die Ursache mit statischen Ressourcen beim Herunterfahren zu tun, kann auch das Spiel beim Beenden abstürzen (nicht geprüft).
- **Vorschlag:** Mit `valgrind --tool=memcheck` bzw. einem Godot-Debug-Build mit ASan den kurzen Test laufen lassen. Verdächtig sind statische `Resource`-/`ImageTexture`-Variablen und `PhysicsDirectSpaceState`-Abfragen nach dem Freigeben der Welt. Bis dahin wertet `run_tests.sh` die Zeile „x/y Tests bestanden“ aus statt des Exit-Codes, mit Hinweis.
- **Aufwand:** M

---

## KANN später

### Grafik

| # | Datei:Zeile | Beschreibung | Auswirkung | Vorschlag | Aufwand |
|---|---|---|---|---|---|
| K1 | `sky_hdri.gdshader:68`, `:76–110` | **Querstreifen** in den Wolken (bekannt): Dither aus `sin`-Hash mit großen Argumenten, Schritt wächst um 4,5 % je Schritt | Streifen aus 1.500 m deutlich | Blue-Noise-Textur bzw. `fract(dot(FRAGCOORD.xy, …))` als Dither, Schritte nach optischer Dichte statt geometrisch | M |
| K2 | `sky_hdri.gdshader` | **Keine Wolkenschatten** (bekannt) | Landschaft wirkt flach | Wolkenrauschen im Gelände-Shader (gleiche Projektion, `cloud_wind`, Zeit) als Lichtmaske | M |
| K3 | – | **Harter Kartenrand** (bekannt) | Gelände endet sichtbar | Randring mit tiefer Geometrie bzw. Abfall in Dunst | M |
| K4 | `terrain_world.gd:585` (`_cloud_noise` 512²), `sky_hdri.gdshader:24` (`cloud_scale` 13 km) | **Treppige Wolkenränder** in Bodensicht (`m3_13_himmel_boden.png`): etwa 25 m je Texel, scharfe `smoothstep`-Schwelle | Wolken wirken pixelig, „Popcorn“ | Rauschen 1024² oder mehr Oktaven, Schwelle weicher mit Entfernung | S–M |
| K5 | `sky_hdri.gdshader` | **Wolken nur als Himmelshintergrund:** Über 1.900 m sind Wolken unterhalb unsichtbar, Flugzeuge und Gelände werden nie von Wolken verdeckt | Im Luftkampf auf 2–3 km fehlt die Wolkenschicht unter einem | Später volumetrische Wolken bzw. Impostor-Billboards in der Welt | L |
| K6 | `terrain.gdshader` (Feldpalette, `cell`-Fälle) | **Farbstimmung der Felder:** rosa/lila Äcker und sehr gesättigtes Gelb (`m3_13_luft.png`, Tester-Bild 16-14-38) wirken wie ein Flickenteppich, wenig nach Mitteleuropa um 1938 | Stil B (semi-realistisch) wird verfehlt | Rosa/Lila durch Braun-Ocker ersetzen, Gelb (Raps) seltener und entsättigt, Kontrast der Schläge aus 1–2 km senken | S |
| K7 | `airfield_dressing.gd:131` (`_flat_mat` Pistengrund) | **Piste:** harte, gerade Farbkante olivbraun/hellgrün zum umgebenden Gras, Pistengrund fast einfarbig (`m3_13_himmel_boden.png`) | Piste wirkt aufgeklebt | Ränder mit Höhentextur ausfransen wie bei den Flecken (`ground_decal`), Farbton an Wiese angleichen | S |
| K8 | Hallenmodell `hangar.glb` (Bodenplatte `frame`) | **Hallenboden wirkt blau**, wie Wasser (Tester-Bilder 16-05-54, 16-09-16) | Fällt beim Blick in die Halle auf | Material der Bodenplatte prüfen (Beton grau), eventuell `dress_hangar` ergänzen | S |
| K9 | `terrain_world.gd:562–575` | **HDRIs werden immer geladen**, auch bei Texturqualität „Niedrig“ (2 × 2K-Float im Grafikspeicher) | „Niedrig = wenig Grafikspeicher“ stimmt nur zum Teil | Bei Niedrig `has_hdri = 0` bzw. 1K-Variante | S |
| K10 | `terrain_world.gd:585–615` | **Wolkenrauschen** wird bei jedem Weltstart in GDScript erzeugt (2 Schleifen über 262.144 Werte) | Längere Ladezeit, auch in jedem Hauptszenen-Test | Einmal als `.png`/`.tres` ablegen oder statisch zwischenspeichern | S |
| K11 | `docs/screens_m3/m3_13_luft.png` | **Vergleichsbild veraltet:** zeigt noch den HDRI-Horizont mit Baumreihe über dem Gelände | Falscher Eindruck beim PO | Neu aufnehmen (`tools/screenshot_m3_13.gd`) | S |

### Code und Spiel

| # | Datei:Zeile | Beschreibung | Auswirkung | Vorschlag | Aufwand |
|---|---|---|---|---|---|
| K12 | `ui/combat/combat_hud.gd:106` | Nach Absturz oder Abschuss zeigt das Flug-Panel eingefrorene Werte weiter (Bild Fall 2: „137 km/h, Gas 100 %“ am stehenden Wrack) | Wirkt wie „läuft weiter“ | Wie `parachute_view` auch bei `is_destroyed` Flugdaten ausblenden oder auf 0 setzen | S |
| K13 | `ai/ground/ground_crew_dispatch.gd:426` | `_auto_on` wird nie geleert (anders als `auto_exclude` beim Start) und hält Verweise auf freigegebene Flugzeuge | Kleines Leck, „Automatik“ gilt unbegrenzt | Beim Abheben bzw. `_exit_tree` des Flugzeugs entfernen | S |
| K14 | `ai/ground/ground_crew_dispatch.gd:44`, `ui/menu/game_settings.gd:150` | `player_auto` ist statisch und kommt aus der lokalen Einstellung, steuert aber Serverlogik (Determinismus/Multiplayer) | Im Mehrspieler gälte die Einstellung des Hosts für alle | Als Wunsch je Spieler (peer) an den Server melden, `radio_only(a)` je Besitzer | M |
| K15 | `audio/sound_director.gd:220` | Vorbeizischen über `create_timer(...)` (läuft auch in der Pause, `process_always = true`), Lambda auf `self` | Zischen nach dem Pausieren, theoretisch Fehler bei Szenenwechsel | `create_timer(t, false)`, im Lambda `is_instance_valid(self)` prüfen | S |
| K16 | `audio/aircraft_sound.gd:208–211` | MG innen/außen wechselt nur, wenn das MG gerade nicht läuft | Beim Kamerawechsel im Feuerstoß bleibt der falsche Klang bis zum Absetzen | Wechsel auch im Lauf (Position übernehmen) | S |
| K17 | `audio/aircraft_sound.gd:101` | `sound_rpm`: `log(hi/lo)` ist bei `engine_rpm_idle == engine_rpm_max` gleich 0, dann folgt eine Division durch 0 (NaN-Pitch) | Nur bei Datenfehler | `maxf(log(hi/lo), 1e-3)` | S |
| K18 | `game/core/prof_tmp.gd.uid` | Verwaiste `.uid` ohne Skript (Rest einer Messung) | Unordnung | Löschen | S |
| K19 | `world/terrain/airfield_dressing.gd:341`, `ground_textures.gd` (`_bound`) | `_decal_mat`/`_flat_mat` werden je Aufruf neu angelegt, `_bound` wächst mit WeakRefs bis zum nächsten `set_level` | Geringes Wachstum über viele Partien und Tests | Wie `wood_mat` zwischenspeichern, `_bound` beim `bind` aufräumen | S |
| K20 | `ui/ground/radio_panel.gd:281`, `ground_hud.gd:366` | Im Flug sind die Funkantworten jetzt ganz ausgeblendet. Wichtige Meldungen („Tankwagen leer“, Fehlschläge) sieht man erst im Funkgerät nach der Landung | Unwichtig, solange aus der Luft nicht gefunkt wird (Entscheidung 22.11.) | Bei der Landung die verpassten Meldungen einmal zusammenfassen | S |

---

## Prüfung der 12 Fehlerbilder

| Fall | Bericht | Lösung greift? | Lücke |
|---|---|---|---|
| 1 + 11 | Personal kommt ungefragt | ja (Test `test_player_service_only_on_radio`) | **Alarm** ließ die eigene Maschine liegen → M1 (behoben). Anzeige „frei“ und fehlender Hinweis → S2, Uhr → S8, Einstellung zur Laufzeit → S7 |
| 2 | Motor läuft weiter | ja: Phase → STOPPING, Panel „aus“. Klang: `AircraftSound` stumm bei `is_destroyed`; bei leerem Tank läuft der Klang mit `throttle_actual` aus (geprüft, kein Dauerton) | Flugdaten eingefroren → K12 |
| 3 / 4 / 11 | Ruckler zu Fuß | CPU-Hauptursache (`find_children` je Tick) behoben, gemessen | Spitzen der Wegsuche → S11; neue GPU-Kosten durch Himmel ungemessen → S5 |
| 5 | Keine Kollision Hallen | Figur, Wagen und Flugzeug: ja (Test `test_hangar_collision`) | **Kamera** steckt weiterhin in Wänden, und genau das zeigt das Bild → S1 |
| 6 | Fahrzeug steckt | ja (Zurücksetzen, Test `test_cart_unstick_behind_tail`) | Umsetzen ohne Figuren, sichtbar, ungetestet → S6 |
| 7 | Funk bleibt stehen | ja (`show_answers` im Flug aus) | – (K20) |
| 8 | Kamera am Flugzeug statt Fallschirm | ja (Test `test_parachute_camera`) | Übergang nach Verschwinden des Schirms ungetestet |
| 9 | Motor springt nach Neustart von selbst an | ja (Test `test_ground_respawn_after_flight_stays_cold`), Luftstart bleibt warm (Test vorhanden) | – |
| 10 | Markierung im Flugzeug | freies Spiel: ja (Standard aus) | Tutorial zeichnet weiter ohne Tiefentest → S9 |
| 12 | A bestätigt im Menü nicht | ja (Test `test_pad_accept_cancel`) | Kein Rückfragen bei „Beenden“ → S4 |

## Bedienung aus Sicht des Testers (Xbox, Realistisch)

Was ihn als Nächstes stören dürfte, in dieser Reihenfolge:
1. **Das Personal kommt nicht.** Gewollt (sein eigener Wunsch in Fall 1), aber nirgends erklärt: S2, S3.
2. **Der Motor springt nach jedem Neustart nicht mehr an.** Richtig für Realistisch, aber neu für ihn. Die F1-Hilfe hat die Zeile „Haupt · Pumpe · Zündung · Anlasser“ mit „X halten“ am Pad. Im Build-Readme fehlt der Hinweis (S3).
3. **Kamera in Wänden** bei Hallen und Wagen (S1).
4. **Abfertigungsuhr** zählt die Wartezeit (S8).
5. **Ruckler** in Spitzen (S11) und möglicherweise neue GPU-Last durch den Himmel (S5).

**F1-Hilfe:** Tasten und Pad-Zeilen sind auf Stand (Funkgerät, Kanäle, Realistisch-Schalter). Es fehlt der Hinweis auf die Funk-Regel (S2).

**Einstellungen:**
- Neu sind „Hilfsmarkierungen“ (Standard aus), „Bodenpersonal (eigene Maschine)“ (Standard „Nur auf Funk“) und „Texturqualität“ (Standard Mittel).
- Der alte Schlüssel `[m3_5] hilfen` wird ignoriert. Das ist gewollt.
- Widersprüche und Ungereimtheiten:
  - „Bodenpersonal: Nur auf Funk“ gilt auch bei „Realismus Bodenbetrieb: Einfach“ und in Arcade. Wer Arcade/Einfach wählt, erwartet eher Automatik. Vorschlag: Standard je Modus (Arcade oder Einfach → Automatik). Das muss der PO entscheiden.
  - „Texturqualität Niedrig“ verspricht wenig Grafikspeicher, lädt aber beide HDRIs (K9).
  - Das Umschalten von „Bodenpersonal“ wirkt erst nach dem nächsten Start (S7).
  - „Funk-Klang: An“ spielt im Flug nicht mehr. Das ist gewollt und hängt mit Fall 7 zusammen, sollte aber in der Hilfe stehen.

## Code-Review: geprüft ohne Befund

- **Signale und Lecks:**
  - Neue Signalverbindungen stecken nur in `GroundHud._ready` (Lambdas auf Kanäle, gleiche Lebensdauer) und im Zischen-Timer (K15).
  - `GroundNav.movers` meldet sich in `_enter_tree` an und in `_exit_tree` ab.
  - `vehicle_drive` und `_vehicle_on` werden mit `vehicles` aufgeräumt.
- **Physik und Framerate:** Befreien und Motorlogik laufen in `_physics_process` mit `dt`. Kamera, Himmel und HUD laufen in `_process` (nur Darstellung). Das ist in Ordnung.
- **Leistung:**
  - `_watched()` arbeitet ohne Baumsuche.
  - `find_children` steht nur noch beim Aufbau (Hallen, `dress_hangar`).
  - `_path_clear` baut die Hindernisliste nur, während ein Wagen festsitzt.
- **Determinismus:** Die Bodenlogik bleibt deterministisch (Reihenfolge der `movers` ist die Anmeldereihenfolge). `randf()` steht nur im Klang. Offen ist nur K14.
- **Vertrag:**
  - `Turnaround`/`JobBoard` behalten ihre Signaturen.
  - Neue Felder (`GroundJob.reserved` gab es schon) sind ergänzt, nicht geändert.
  - Zustandsänderungen am Boden laufen weiter über den Server (`plan_service` prüft `Authority.is_server()`). `v.place()` beim Umsetzen läuft nur im Server-Brain.
- **Sound-System:**
  - Manifeste werden robust gelesen: ungültiges JSON → `manifest_errors`.
  - Fehlt eine Motor-Datei, fällt der ganze Typ auf prozedural zurück.
  - Ohne Audio-Paket bleibt das Spiel stumm, ohne Absturz (Test `test_silent_without_audio`).
  - Varianten `_1…_9` werden zufällig gewählt, die Pegel kommen aus `sounds.json`.
  - Der Aufbau trägt den in `docs/recherche_sounddesign.md` geplanten Austausch.

## Teststand

| Lauf | Ergebnis |
|---|---|
| `run_tests.sh` (fast) | 337/338 vor der Korrektur. Einziger Fehlschlag war der neue M1-Test, er bestätigt die Lücke. Nach der Korrektur grün (siehe ai_ground). |
| `--suite=all --file=ground_ops` (nach Korrektur) | 13/13 grün (inkl. `test_alarm_start`) |
| `--suite=all --file=ai_ground` | 33/33 grün (inkl. `test_alarm_releases_radio_reservation`, `test_turnaround_totals`) |
| `--suite=all --file=airfield` | 17/17 grün (10 Landungen, 10 Starts, Wind, Turbulenz) |
| `--suite=slow --file=test_duels` | 4/4 grün (Flach 10/10, Hügel 10/10, Veteran 9:0 Rekrut, Hash reproduzierbar), danach **Abbruch beim Beenden (Exit 134)** → S13, auf main ebenso |
| Export-Selbsttest | nicht ausgeführt (Vorgabe) |

**Ungetestete wichtige Fälle:**
- Einstellung „Bodenpersonal“ → `GroundCrewDispatch.player_auto` (`apply_runtime`), auch das Umschalten zur Laufzeit (S7)
- Wagen-Umsetzen nach 30 s (`unstick_count[1]` bleibt im Test 0), mit Figur in der Nähe (S6)
- Übergang Fallschirmkamera → Absturzkamera, wenn der Schirm verschwindet. Absprung aus intakter Maschine.
- Pad: Steuerkreuz/Stick ◀ ▶ auf Optionszeilen, B bricht das Warten auf eine Taste ab (`capture_event`)
- **Textur- und Himmels-Shader werden in keinem Test kompiliert.** Headless gilt immer „Niedrig“, und ohne GPU wird kein Shader übersetzt. Ein Fehler im Pfad `tex_on = 1` oder im Himmels-Shader fiele erst beim Tester auf. Vorschlag: `tools/screenshot_m3_13.gd` als GPU-Rauchtest (xvfb, Vulkan oder OpenGL) in den Build-Ablauf aufnehmen.
- Vorbeizischen und Lkw-Überblendung (nur `played`-Zähler, keine Lautstärkeprüfung)

---

## Nachtrag 04.12.2026 (Umsetzung durch m3-16-Agent): Hecken fest (PO-Entscheid zu S10)

- **Entscheid:** Hecken sind fest wie Bäume. Tief hindurchfliegen = Aufprall, Figuren und Wagen kommen nicht durch.
- **Umsetzung** (`world/terrain/airfield_dressing.gd`, `hedge_solid`): je durchgehendem Heckenabschnitt (Lücke > 3,2 m trennt) eine Box 1,8 × 2,2 m auf Layer WORLD, gebaut auch ohne Optik (Server). Lücken in der Hecke bleiben offen. Die Abschnitte sind bei `GroundNav` angemeldet, Personal und Wagen planen außen herum.
- **Warum Box statt Baum-Abfrage (TreeObstacles):** Ein eigener Layer „nur Figuren/Wagen“ bräuchte einen neuen Physik-Layer (Vertrag: nur Paket 14). Es sind nur etwa 16 Boxen je Platz, Jolt erledigt die Abfrage für alle; der Kontakt wird für Flugzeuge mit der Geschwindigkeit **vor** dem Physik-Schritt gewertet (Gruppe `solid_obstacle`, `Aircraft._v_before`), sonst hätte der Solver die Fahrt schon abgebaut und der Aufprall bliebe folgenlos.
- **An-/Abflug:** Nord- und Südhecke liegen 120 m hinter den Pistenenden quer zur Anflugachse. Über der verlängerten Mittellinie ist die Hecke auf ± (Pistenbreite/2 + 60 m) offen. Rollwege und Abstellflächen liegen weit innerhalb (Westhecke bei x = −165, Hallentore bei x ≈ −83).
- **Tests:** `world/test_hedge.gd` (Abschnitte auf WORLD, Westhecke dicht, Lücken offen, Korridor frei, über 4 m frei, GroundNav; Tiefflug mit 55 m/s in 1,6 m Höhe prallt auf und stürzt ab). airfield-, ai_ground- und Duell-Suiten grün (siehe Abschlussbericht).

## Nachtrag 04.12.2026: Kein Kartenrand (K3) und „Boden leuchtet“ (PO-Wunsch A/B)

**A – Außenring** (`TerrainWorld.build_far_ring`, `world/terrain/terrain_far.gdshader`):
- Grobes Gitter (600 m) ohne Kollision von 600 m innerhalb des Kartenrands bis 60 km hinaus.
- Höhe: am Rand 3 m unter der echten Randhöhe (Kachel-Schürzen decken den Spalt), innen 25 m unter dem Gelände, nach außen über 9 km in Rausch-Hügel (± 160 m) um die mittlere Randhöhe.
- Farbe: dieselbe Großpalette wie das Gelände (Wiese mit Höhenstufen, Felder aus `fields.gdshaderinc`, Wald als Flecken), Masken aus Rauschen.
- Sichtweite 19/20 km → 60 km (`TerrainWorld.VIEW_DISTANCE`, Flugkamera `far`). Das Land läuft in Godots Tiefennebel aus (bei 60 km 99 % Nebel), statt an der Sichtweite abzubrechen. Der Himmel unter dem Horizont hat genau die Nebelfarbe (`ground_haze` = Nebelfarbe), Land und Himmel treffen sich ohne Streifen. Ein erster Versuch mit eigener Nebelausgabe (`FOG`) im Gelände-Shader wirkte im Compatibility-Renderer anders als der Himmel (heller Saum) und ist verworfen – die Tiefennebel-Lösung ist in beiden Renderern gleich.
- Spielgrenze gab es keine. Neu ist eine weiche Grenze: unter 2 km vor dem Rand meldet die Bodenleitung „Kartenrand – Rückkehr befohlen“ (alle 20 s, `Game._check_map_edge`). Physisch endet die Karte weiterhin am Rand (der Ring trägt nicht).
- Tests: `world/test_terrain.gd::test_far_ring_no_hard_edge`, `world/test_main_scene_ground.gd::test_map_edge_return_order`, `world/test_sky_shaders.gd::test_far_view_and_ground_tone`, `test_ground_haze_darker_than_old_band` (Himmel unter dem Horizont = Nebelfarbe).

**B – Boden leuchtet:** Erst A gebaut und verglichen (wie vom PO gewünscht). Ergebnis: Der Kontrast zum leeren Rand war ein Teil des Eindrucks, aber auch mit Ring waren sonnige Hänge aus 1,5–3 km deutlich gelbgrün und hell (etwa sRGB 150/170/70, echte Sommerluftbilder eher 90/105/70). Ursachen geprüft:
- Umgebungslicht/Radiance (0,55 aus dem HDRI) und Tonemapping (Filmic): nicht auffällig, **unverändert**.
- Spekular: Gras hatte 0,3 → unter flachem Blickwinkel Fresnel-Glanz des hellen Himmels. **Jetzt 0,15** (Wasser/Schlamm unverändert).
- Großfarbe: Palette war auf Cycles-Licht abgestimmt (Verstärkung 2,1). **Jetzt 1,85 und 12 % entsättigt** (Gelände und Ring gleich).
- Luftperspektive: Dunst nimmt mit der Entfernung zu (Tiefennebel, jetzt bis 60 km sichtbar); die Luftperspektive (Himmelsfarbe im Nebel) ist seit S12 auf 0,08 gesenkt.
- Bilder: `docs/screens_m3/m3_16_luft_vorher.png` und `m3_16_luft_nachher.png` (oben 1.500 m, unten 3.000 m, Blick zum Kartenrand).
