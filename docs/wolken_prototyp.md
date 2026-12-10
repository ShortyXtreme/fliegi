# Wolken-Prototyp: Sunshine Clouds 2 in Godot 4.7.2

Stand: 10.12.2026 · Branch `grafik-g1` · Aufwand ≈ 1 Tag (Paket G6, Schritt „Prototyp“ aus `docs/recherche_grafik.md`)

## Kurzfassung

- **Lizenz: MIT, geprüft.** Download aus dem offiziellen Repo des Autors (vom PO freigegeben), Lizenztext beigelegt.
- **Lädt in 4.7.2 ohne Fehler:** Import, Skripte und alle GLSL-Compute-/Raster-Shader übersetzen fehlerfrei nach SPIR-V
  (automatischer Test `test_sunshine_clouds_addon`).
- **Nicht geprüft werden konnte das Rendern selbst.** Hier gibt es kein Vulkan (nur OpenGL unter xvfb und headless).
  Ein CompositorEffect läuft nur mit RenderingDevice (Forward+/Mobile). Bild, Verdeckung und Leistung muss
  der Tester auf der RTX 3070 und der GTX 1660 prüfen (Checkliste unten).
- **Eigene deterministische Wetterkarte angebunden:** Die Wolkenlage kommt aus Seed + `Weather.time`, nicht aus dem
  Zufall des Plugins. Dieselbe Karte ist auf der CPU abfragbar (KI-Sicht, Wolkenschatten).
- **Schalter:** Einstellungen → „Wolken: Einfach / Volumetrisch (Test)“, Standard **Einfach** (bisheriger Himmel).
  Ohne Vulkan oder ohne Wolkenpaket bleibt es automatisch beim einfachen Himmel.
- **Empfehlung: mit Sunshine Clouds 2 weitermachen**, sobald der Tester den Test auf beiden Karten bestanden hat
  (siehe „Entscheidung“). Ein Eigenbau (XL, 2–3 Wochen) lohnt sich nur, wenn der Test scheitert.

## Herkunft und Lizenz

| | |
|---|---|
| Repo | https://github.com/Bonkahe/SunshineClouds2 (Asset Library: https://www.godotengine.org/asset-library/asset/4079) |
| Stand | `main`, Commit `a73a80b08fb37b255f8f10d49debd71e5541bd70` (05.09.2026), `plugin.cfg` Version 2.7. Neuer als der Asset-Library-Stand `e4ecc2d` und enthält den Fix für Multi-Thread-Rendering |
| Lizenz | MIT, `LICENSE` im Repo gelesen, vor dem Kopieren geprüft. Copyright (c) 2025 David House |
| Ablage | Download in einen leeren Ordner außerhalb des Projekts; nur `addons/SunshineClouds2/` (ohne `.vs`-Cache) nach `game/addons/` kopiert. Nicht übernommen: Demo-Projekt, `SunshineTest.exe/.pck`, `CloudsMask.exr` |
| Doku | `docs/asset_lizenzen.md` (voller Lizenztext), `docs/credits.md`, `docs/build_readme.md` |
| Änderungen am Addon | keine. `.import`-Dateien des Addons sind versioniert (`game/.gitignore`: Ausnahme), sonst fehlen die 3D-Rauschtexturen |

## Was geprüft werden konnte (ohne Vulkan)

| Prüfung | Ergebnis |
|---|---|
| Import in 4.7.2 (`godot --headless --import`) | keine Fehler, keine Warnungen. Klassen `SunshineCloudsGD`, `SunshineCloudsDriverGD` u. a. registriert |
| Compute-Shader (`SunshineCloudsCompute`, `PreCompute`, `PostCompute`) und Raster-Shader (`Display`) | **übersetzen fehlerfrei nach SPIR-V** (glslang beim Import; Test liest `RDShaderFile.get_spirv()`: keine `compile_error_*`, Bytecode vorhanden). Auch die MSAA-Varianten importieren ohne Fehler |
| Skripte | parsen in 4.7.2 ohne Fehler (Laden im Test). Die eigene Ansteuerung ist getypt und getestet |
| Plugin-Hinweis „bei anderer Version als 4.6 den Editor mehrmals neu starten“ | betrifft nur die Editor-Werkzeuge (Malen der Maske). Das Plugin ist im Projekt **nicht** aktiviert, die Laufzeit braucht es nicht |
| Rückfall | headless und Compatibility: `VolumetricClouds.supported()` = false. Der Schalter lässt den einfachen Himmel samt Wolken-Raymarch unverändert (Test `test_world_uses_style_and_cloud_fallback`) |
| Ausführen des CompositorEffect, Bild, Verdeckung, ms-Kosten | **nicht prüfbar** (kein RenderingDevice). Bewertung unten aus dem Quellcode |

## Wie die eigene Wetterkarte einfließt

Code: `game/world/sky/cloud_weather_map.gd`, `game/world/sky/volumetric_clouds.gd`.

- Das Plugin hat einen **Maskenmodus** (`extra_large_used_as_mask`). Statt der größten Rauschschicht wird dann eine 2D-Textur
  über `mask_width_km` gelegt: **Alpha = Wolkendichte, RGB = Farbton**. Mitte der Maske ist `origin_offset`.
  Gedacht ist das für die im Editor gemalte Maske; wir setzen stattdessen eine eigene `ImageTexture`.
- `CloudWeatherMap`: 256² Pixel über **80 km** (Gelände 40 km + Außenring 60 km, die Textur kachelt), ≈ 312 m je Pixel.
  Kachelbares fBm aus `FastNoiseLite` mit Partie-Seed (`Weather.seed_value`), erzeugt nativ in Millisekunden.
- **Deterministisch:** Der Plugin-Treiber `SunshineCloudsDriverGD` addiert Wind × delta je Bild und läuft so auf jedem
  Rechner auseinander. Er wird nicht benutzt. `VolumetricClouds` setzt jedes Bild alle Lagen direkt:
  - Maskenmitte = `TerrainWorld.origin()` (folgt dem Floating Origin) + `drift(Weather.time)` (Wind in 1.500 m aus `Weather`)
  - Rauschschichten groß/mittel/klein = Kartenmitte + Drift × 1,0/1,3/1,6
  - Gesamtbedeckung `clouds_coverage` = 0,80 … 0,98 aus `Weather.overcast_at(t)` (Front → geschlossene Decke)
  - Sonne: Richtung, Farbe, Energie, Übergabe im Render-Thread wie im Plugin-Treiber
- **CPU-Abfrage:** `CloudWeatherMap.density_at(x, z, t)` liefert dieselbe Dichte wie die Maske im Shader (gleiche Abbildung,
  bilinear). Grundlage für KI-Sicht durch Wolken und für Wolkenschatten im Gelände-Shader. Beides ist **noch nicht
  angeschlossen**, denn die Spiellogik (Spotting) gehört zu M4 und wurde hier nicht angefasst.
- Wolkenschicht 1.900–4.200 m (Basis wie der bisherige Himmels-Shader). Mit volumetrischen Wolken zeichnet der Himmels-Shader
  keine eigenen Wolken mehr (`cloud_steps` = 0).
- Test `test_cloud_weather_map_deterministic`: gleicher Seed → gleiche Dichte, anderer Seed → andere Karte, Wanderung = `drift(t)`.

## Verdecken Wolken Geometrie? (Codeanalyse, nicht gerendert)

- **Ja, gegenüber undurchsichtiger Geometrie.** Ein Vorlauf (`PreCompute`) verkleinert den Tiefenpuffer auf die Raymarch-Auflösung.
  Der Raymarch endet an der Szenentiefe (`depthFade`), der Display-Durchgang mischt mit Tiefe in die Farbe.
  Ein Flugzeug **vor** einer Wolke bleibt sichtbar, eines **dahinter** verschwindet. Gelände und Hallen schneiden die Wolken korrekt.
  Durchfliegen ist vorgesehen (die Kamera darf in der Schicht sein).
- **Einschränkung:** Der Effekt läuft `PRE_TRANSPARENT`. Alles Transparente wird **danach** gezeichnet und liegt immer über den
  Wolken, auch wenn es dahinter ist: Propellerscheibe, Leuchtspur, Partikel (Rauch, Feuer, Explosionen), Mündungsfeuer.
  Im Luftkampf auffällig wäre vor allem die **Leuchtspur eines Gegners hinter einer Wolke**. Gegenmittel bei Übernahme:
  Leuchtspur/Partikel mit eigener Tiefenprüfung gegen die Wolkendichte (CPU-Karte) ausblenden.
- Fernes Gelände: Das Plugin mischt Nebel selbst (`use_environment_fog` = 1, Nebelfarbe aus der Umgebung). Bodennebel macht weiter Godots Tiefennebel.

## Leistung (Schätzung, nicht gemessen)

Stufen in `VolumetricClouds` (folgen der Grafik-Voreinstellung):

| Stufe | Auflösung Raymarch | max. Schritte | Licht-Schritte | geschätzt |
|---|---|---|---|---|
| Niedrig | Achtel | 64 | 6 | GTX 1660 ≈ 1,5–2,5 ms |
| Mittel | Viertel | 96 | 8 | GTX 1660 ≈ 2,5–4 ms |
| Hoch | Halb | 160 | 12 | RTX 3070 ≈ 1,5–3 ms |

Die Werte beziehen sich auf die interne Renderauflösung. Bei FSR2 77 % rechnet das Plugin auf der kleineren Auflösung,
das spart ≈ 40 %. Teuer wird der Flug **in** der Wolke. Messen mit F8 „Bildrate“ ist Pflicht.

## Paketgröße (30-MB-Grenze)

Das Addon bringt 13 MB Quelldateien. Davon sind im Export:

| Datei | importiert | Paket |
|---|---|---|
| `curl_noise_varied.tga` (3D-Textur 128 × 128 × 128) | 5,2 MB | `Flugkern_wolken.pck` |
| `bluenoise_Dither.png` | 0,26 MB | `Flugkern_wolken.pck` |
| Compute-/Raster-Shader (.glsl → SPIR-V) | ≈ 0,15 MB | `Flugkern_wolken.pck` |
| Rausch-`.tres` (NoiseTexture3D, zur Laufzeit erzeugt), `LICENSE` | < 0,01 MB | `Flugkern_wolken.pck` |
| Skripte (`SunshineClouds.gd`, Treiber, Effektor) | ≈ 0,07 MB | `Flugkern.pck` (Skripte immer im Hauptpaket) |
| `curl_noise_packed.png` (4,1 MB, nur im Demo-Szenario benutzt), Editor-Dock, Beispielszenen | – | **vom Export ausgeschlossen** (`export_presets.cfg`) |

- Neues **optionales** Paket `Flugkern_wolken.pck` ≈ 5,7 MB (`tools/split_pck.py` ordnet `addons/SunshineClouds2/` zu,
  `PackLoader.PACKS` lädt es als nicht verpflichtend, der Export-Test prüft es mit ≤ 30 MB). Fehlt es, meldet
  `VolumetricClouds.supported()` false und das Spiel zeigt den einfachen Himmel.
- `Flugkern.pck` wächst nur um die Skripte (≈ 70 KB). Es lag zuletzt knapp unter der Grenze; beim nächsten Build die Größe prüfen.
- Gebaut wurde nichts (Auftrag: kein Build). Die Zahlen sind die Größen der importierten Dateien in `.godot/imported`.

## Bekannte Lücken des Prototyps

1. Nicht gerendert, also Optik, Farbe und Belichtung mit AgX unbekannt. Die Grundwerte (`clouds_density` 0,12,
   `atmospheric_density` 0,35) sind Startwerte.
2. Keine Wolkenschatten am Boden (offener Punkt des Autors, ohnehin Eigenbau im Gelände-Shader geplant, G6).
3. Das Umgebungslicht kommt weiter aus dem HDRI. Unter dichter Bewölkung wird es nur über `overcast` dunkler, nicht über die echte Wolkenlage.
4. Transparente Objekte liegen über den Wolken (siehe oben).
5. KI-Sicht und Spieler-Sicht laufen auseinander, bis `Spotting` die CPU-Karte abfragt (M4/G6).
6. Pro Bild ein `call_on_render_thread` nur bei Lichtänderung; die Lagen werden über Eigenschaften gesetzt wie im Plugin-Treiber.
   Für Thread-Modell 2 (Multi-Thread) bei Übernahme ebenfalls über den Render-Thread übergeben.

## Testcheckliste für den Tester (Vulkan, beide Karten)

1. Einstellungen → Wolken → „Volumetrisch (Test)“, Partie starten.
2. Log: keine Meldung „No rendering device“, „Shader failed to compile“ oder „SCRIPT ERROR“.
3. Wolken sichtbar zwischen ≈ 1.900 und 4.200 m, kein Kachelmuster, ziehen mit dem Wind.
4. Auf 3.000 m durch eine Wolke fliegen: kein Absturz der Bildrate unter 45 fps (1660, Mittel).
5. Gegner vor und hinter einer Wolke: verdeckt bzw. sichtbar.
6. F8 „Bildrate“ an derselben Stelle mit Einfach und mit Volumetrisch → Differenz = Kosten.
7. Zurückschalten auf „Einfach“ während der Partie: Himmel wie vorher.

## Entscheidung (Empfehlung)

**Weitermachen mit Sunshine Clouds 2**, wenn Punkte 2–5 der Checkliste passen und die Kosten auf der GTX 1660 (Mittel) ≤ 4 ms sind. Gründe:

- MIT erlaubt Fork ins Repo; der Code (≈ 3.400 Zeilen GLSL/GDScript) ist lesbar und aktiv gepflegt.
- Alles, was wir selbst brauchen, ließ sich **ohne Änderung am Addon** anbinden: eigene Wetterkarte, Determinismus, Floating Origin.
- Shader übersetzen in 4.7.2 fehlerfrei. Das Versionsrisiko 4.5 → 4.7 ist für den Import damit erledigt, für die Laufzeit (Compositor-API) wahrscheinlich.
- Ein Eigenbau nach Nubis/Horizon kostet 2–3 Wochen und hätte dieselben Probleme (Transparenz, Schatten) erst noch vor sich.

**Eigenbau** nur, wenn auf Vulkan Fehler auftreten, die sich nicht mit wenig Aufwand im Fork beheben lassen,
oder wenn die Kosten auf der GTX 1660 auch in Achtelauflösung über dem Budget liegen.

Nächste Schritte bei „weitermachen“ (in G6 nach M4): Abstimmung Optik mit AgX, Wolkenschatten aus `CloudWeatherMap` im Gelände-Shader,
KI-Sicht über `density_at`, Wetter-Presets (Streu-Cumulus, aufgelockert, bedeckt, Front), Leuchtspur/Partikel gegen Wolken prüfen.
