# M3.17 Gruppe B (Flug/Darstellung) – WIP-Stand

Abgebrochen auf Wunsch des PO. **Tests wurden nach den Änderungen noch nicht ausgeführt.** Vor dem Weiterarbeiten zuerst `bash game/tests/run_tests.sh fast` laufen lassen.

## Fertig (Code geschrieben, nicht getestet)

- **F1 Zoom:** Ursache: In „Realistisch“ war der Zoom (R3 / Z / RMT halten) ohne Visier-Upgrade (`has_zoom_sight`, bei Tier I aus) abgeschaltet. Der Tester fliegt Realistisch, also hatte der Zoom keine Wirkung.
  - `core/zoom_rules.gd`: Realistisch bekommt ohne Visier den Blick-Zoom `EYE_ZOOM` ×1,5. Mit Visier gilt `sight_zoom_factor`, und nur die Lobby-Option „nie“ schaltet den Zoom ab.
  - `world/camera_rig.gd`: Das Mausrad ändert jetzt auch den Abstand der Verfolgerkamera (`chase_dist_mul` 0,6–2,5).
  - Die Tastenleiste zeigt „Zoom (halten)“ im Flug immer, nicht mehr nur im Kampf. Die Hilfe nennt „Zoom (halten)“ und „Kameraabstand: Mausrad“.
  - `tests/suites/ui/test_zoom.gd` ist an die neue Regel angepasst.
- **F3 Trimmung (größtenteils):**
  - `PilotIntent.trim` (−1..1, Array-Index 9).
  - `FlightAssist.TRIM_RANGE` = 0,35: Ruder-Grundausschlag in Realistisch, der Knüppel wirkt zusätzlich. In Arcade hat die Trimmung keine Wirkung (Auto-Trimm), dort gibt es nur den Anzeigewert `trim_display`.
  - `PlayerController.trim`: Bild↑ = Nase runter, Bild↓ = Nase hoch. Am Pad in der Luft: B halten + Steuerkreuz ↑/↓. Während der Kombination wirkt das Steuerkreuz nicht als Gas. B hat in der Luft sonst keine Wirkung, und das Steuerkreuz ist schon belegt (Gas, Fahrwerk, Notausstieg).
  - Aktionen `trim_nose_down` und `trim_nose_up` sind im Kontext FLIGHT eingetragen und in KeyRebind frei belegbar. Glyphen „Bild↑/Bild↓“, Hilfezeile „B Kreuz↑↓“.
  - HUD: `FlightPanel` zeigt in der Fußzeile „TRIMM“ mit einer Skala (Realistisch) bzw. „auto“ (Arcade).
  - Neuer Test `tests/suites/physics/test_trim.gd`, noch nie gelaufen. Die Schwellen in `test_trim_changes_attitude` (3° Nicklage-Unterschied) müssen eventuell angepasst werden.

## Offen

- **F2 „Strich am Boden“:** Nach der Zusatzinfo des Testers keine Flüsse, sondern eine Linie, die in festem Abstand mit der Kamera mitwandert. Noch keine Messung. Kandidaten nach Durchsicht des Codes:
  - **Schatten:** `terrain_world.gd:670`, `sun.directional_shadow_max_distance = 800`. Es sind weder Splits noch `blend_splits` gesetzt (Standard PSSM 4 Splits ohne Überblendung). Eine Kaskadengrenze bzw. das Schattenende bei 800 m wandert mit der Kamera. Erster Versuch: `sun.directional_shadow_blend_splits = true`, `directional_shadow_fade_start` ca. 0,6 und testweise die Sichtweite ändern, dann vergleichen.
  - **Gelände-LOD:** Wechsel bei 3,2 km und 9 km (`LOD_RANGES`) mit Schürzen an den Kachelrändern (`_lod_mesh`). Sichtbare Schürzen oder Normalensprünge könnten als dunkle Linie erscheinen. Prüfen mit Schürzenfarbe/-normale und `visibility_range_*_margin` mit Fade.
  - **Außenring** `build_far_ring` (M3.16) am Übergang zum Hauptgelände.
  - **Detailtextur bzw. Vegetations-Fade** in `terrain.gdshader` / `ground_detail.gdshaderinc` bei fester Distanz.
  - Vorgehen: Screenshot-Modus wie `tools/screenshot_m3_13.gd` „felder_luft“ aus 270 m und 1.500 m schräg nach vorn, dann die Kandidaten einzeln abschalten (Schatten aus, FAR_RING=0, LOD fest) und vergleichen.
- **F4 Abstellplatz-Marker:** Ursache gefunden, noch nicht behoben.
  - `ui/ground/parking_guide.gd` zeichnet den 9-m-Bodenring als 2D-Polylinie über den ganzen Bildschirm. Aus Cockpithöhe auf 90 m Entfernung wird die Ellipse zu einem flachen Strich, der über das Motor/Elektrik-Panel läuft. Dazu kommt das Etikett „ABSTELLPLATZ“, und der Richtungspfeil sitzt fest bei 24 % der Bildhöhe, also „am Himmel“.
  - Plan: Ring als 3D-Mesh am Boden (mit Tiefentest), kleines Etikett am projizierten Ziel. Die Off-Screen-Anzeige nur als kleiner Pfeil in einem oberen Mittelband (ca. x 28–72 %, unter dem Kompass), damit sie nie über Panels liegt. Die API (`active`, `cam`, `from`, `target`, `s`, `relative_bearing`) bleibt gleich.
- **F10 Fallschirm:** noch nicht angefangen. Kamera: `CameraRig._update_chute_cam`. Das Schirm-Modell kommt aus `damage.parachute`, die Datei ist noch nicht gesucht.
- **Ruckler** (Minimum ca. 40 fps bei 140 fps im Mittel): nicht profiliert. Verdacht: Shader-Kompilierung beim ersten Sichtbarwerden (Vegetation, Wracks, Feuer/Rauch, Fallschirm), Chunk- und Vegetationsaufbau. Vorgehen: Frame-Zeit-Log mit Zeitstempel im xvfb-Lauf, Pipeline-Vorwärmen prüfen und die schlimmsten Spitzen im F8-Bericht ausgeben.
- Doku (Changelog) für M3.17 fehlt noch.
