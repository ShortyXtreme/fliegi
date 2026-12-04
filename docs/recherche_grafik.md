# Recherche Grafik-Sprung (WIP)

Stand: 04.12.2026 · Branch `recherche-grafik` · **Zwischenstand, auf Wunsch des PO vorzeitig abgeschlossen.**
Godot 4.7.2 (Forward+/Vulkan), Ziel 1080p ≥ 90 fps auf RTX 3070, Mittelklasse muss laufen.

Aufwand: **S** bis etwa 2 h, **M** bis etwa 1 Tag, **L** mehrere Tage.

---

## 1. Ist-Zustand (aus Code und Tester-Bildern M3.16)

Grundlage: `game/world/terrain/terrain_world.gd` (`_build_environment`, `_update_sky`), `sky_hdri.gdshader`,
`terrain.gdshader`, `ground_detail.gdshaderinc`, `vegetation/*.gd|gdshader`, `project.godot`,
`docs/durchsicht_m3_16.md`, `docs/feedback_m3_16_analyse.md`, Screenshots `docs/tester_logs/feedback_m3_16/*/screenshot.png`,
`art/previews/*`.

### Was heute eingestellt ist

| Bereich | Heute | Quelle |
|---|---|---|
| Tonemapping | Filmic, `tonemap_white` 6,0, keine Belichtungsanpassung, kein Auto-Exposure | `terrain_world.gd:654` |
| Umgebungslicht | aus dem Sky (HDRI kloofendal im Cubemap-Durchgang), Energie 0,55, Radiance 256 | `:647–653` |
| Sonne | DirectionalLight3D, Energie 0,75 (klar) … 0,24 (bedeckt), Schatten an, `max_distance` 800 m, Kaskaden Standard (4 Splits), Atlas 4096 | `:664–671`, `project.godot` |
| Gelände-Schatten | **Gelände wirft keine Schatten** (`cast_shadow = OFF`), Bäume LOD1/2 und Gras ebenfalls nicht | `terrain_world.gd:336`, `vegetation.gd:307/382/425` |
| Nebel | Godot-Tiefennebel exponentiell, Dichte 7e-5 … 1,1e-4, `aerial_perspective` 0,08, `sun_scatter` 0, keine Höhennebel-Komponente, kein Volumetric Fog | `:656–660` |
| AO / GI / Reflexe | **kein SSAO, kein SSIL, kein SSR, kein SDFGI**, keine Reflexionsproben | – |
| Glow | aus | – |
| AA | MSAA 2× (nur Geometriekanten), **kein TAA/FSR2/SMAA** → Flimmern an Gras, Baumkronen, Hochfrequenz-Texturen | `project.godot:57` |
| Himmel | eigener Sky-Shader: Verlauf + Sonnenscheibe + **eine Cumulus-Schicht 1.900–2.600 m als Raymarch im Sky-Shader** (halbe Auflösung, 28–64 Schritte, 512²-Rauschtextur), kein Wolkenschatten, Wolken verdecken nie Geometrie | `sky_hdri.gdshader` |
| Gelände | 40 × 40 km Höhenkarte (19,5 m Raster), 3 LODs, Außenring bis 60 km; prozedurale Großfarbe (Felder Voronoi, Wald, Fels, Ufer) + Detail-Ebene aus 7 Poly-Haven-Texturen (Texture2DArray, Triplanar für Fels), Detail bis ~1,4 km, danach nur Großfarbe | `terrain.gdshader`, `ground_detail.gdshaderinc` |
| Vegetation | MultiMesh je 256-m-Zelle, eigene Low-Poly-Bäume mit Vertexfarben (keine Blatt-Alpha-Karten), 3 LODs, Sichtweite 1,3–3,2 km, Gras-Büschel bis 24–64 m, Wind im Vertex-Shader | `vegetation.gd`, `tree.gdshader` |
| Wasser | eigener Fluss-Shader (Flowmap, Fresnel, Ufer-Schaum), Spiegelung nur aus Sky | `water.gdshader` |
| Flugzeug | eigenes Blender-Modell, Bake 2K Albedo/Normal/ORM je Atlas + 1K Detail, Abzeichen fiktiv | `art/scripts/build_game_aircraft.py` |
| Fahrzeuge/Gebäude | eigene Blender-Modelle, einfache Materialien, Hallen/Turm teils Poly-Haven-Holz | `art/models/ground/` |

### Was die Optik heute begrenzt (Beobachtung Screenshots)

1. **Flaches, milchiges Licht.** Kein AO, keine Geländeschatten, schwache Sonne (0,75) gegen helles Umgebungslicht,
   Filmic mit hohem White → wenig Kontrast, Schatten unter Lkw/Flugzeug kaum vorhanden, Objekte „schweben“
   (Bild `…steht_und_braucht_viele_versuche`, `…munitions_wagen…`).
2. **Wolken wirken wie 2D-Watte.** Alle auf einer Höhe, kleine Einzelblasen ohne Basis/Türme, keine Wolkenschatten
   am Boden, im Luftkampf über 1.900 m nicht unter einem sichtbar (Durchsicht K2, K4, K5). Kein Durchfliegen.
3. **Gelände aus 300–2.000 m:** gut lesbares Flickenmuster, aber sichtbares **Schachbrett/Kachel-Muster** in Wiesen
   (Bild Fallschirm), Felder zu gleichmäßig hell, Hänge ohne Eigenschatten → Relief kaum lesbar.
   Ferne (> 10 km) ohne Luftperspektive-Blaufärbung; Horizont neutral grau.
4. **Vegetation:** „Lollipop“-Bäume mit Vertexfarbe, Kronen ohne Blattstruktur und ohne Selbstverschattung,
   Wald aus der Nähe wie Spielzeug (Bild `strich_am_boden`); Hecken teils noch Boxen (Durchsicht S-Punkt).
5. **Materialien:** Flugzeug sauber, aber „Plastik“ – kaum Lackverwitterung, kein Öl/Abgas, keine Spec-Variation;
   Fahrzeuge/Hallen flach; Hallenboden bläulich (K8).
6. **Kein temporales AA:** Gras und Baumkronen flimmern, MSAA 2× hilft dort nicht.
7. **Fallschirm** ist eine weiße Halbkugel ohne Material (F10).

## 2. Recherche-Ergebnisse (bis zum Abbruch)

### Godot 4.6/4.7 – für uns relevante Neuerungen
- **4.6:** SSR neu (Rauheit, stabil, schneller, Halb-/Vollauflösung), Oktaeder-Radiance/Reflexionsproben (billiger),
  Glow vor dem Tonemapping (Blend „Screen“), **AgX mit `agx_white`/`agx_contrast` einstellbar**, Material-Debanding.
  Quelle: <https://godotengine.org/releases/4.6/>
- **4.7:** HDR-Ausgabe (Windows), `AreaLight3D`, Clearcoat energieerhaltend mit Sky-Reflexen (gut für Lack),
  per-pass Environment-Puffer (Leistung). Quelle: <https://godotengine.org/releases/4.7/>
- Lokal geprüft (`godot --doctool`, 4.7.2): `TONE_MAPPER_AGX`, `SCREEN_SPACE_AA_SMAA`, `SCALING_3D_MODE_FSR2`, `use_taa`,
  `fog_mode` mit Tiefennebel `fog_depth_begin/end/curve`, `fog_height/_density`, `fog_sun_scatter`,
  Volumetric Fog, `directional_shadow_split_1..3`, `blend_splits`, `pancake_size`, `soft_shadow_filter_quality`,
  `Compositor`/`CompositorEffect`, `FogVolume`, `Decal`, Occlusion Culling – alles verfügbar.

### Volumetrische Wolken
- **Sunshine Clouds 2** (Bonkahe): Compositor-Effekt (Compute), echte volumetrische Wolken mit Tiefe → Wolken
  verdecken Flugzeuge/Gelände, Ziel bis 30 km Sicht. Asset Library: <https://godotassetlibrary.com/asset/rmn6HH/sunshine-clouds-2>,
  Artikel: <https://80.lv/articles/free-compositor-based-volumetric-clouds-plug-in-for-godot>,
  v1-Repo: <https://github.com/Bonkahe/SunshineClouds>. **Lizenz noch nicht geprüft** (Asset Library verlangt
  i. d. R. MIT o. ä. – im Repo nachsehen), Leistung laut Autor noch nicht ideal.
- Weitere Kandidaten (nicht bewertet): godotshaders „Volumetric Raymarched Clouds v2“
  <https://godotshaders.com/shader/volumetric-raymarched-animated-clouds-v2/>, „AAA Fake Volumetric Clouds“
  <https://godotshaders.com/shader/aaa-fake-volumetric-clouds/>, Mahamaya Sky
  <https://forum.godotengine.org/t/mahamaya-sky-shader-a-totally-procedural-and-realtime-sky-shader-for-godot-4/143941>.
- Einschätzung: Für ein Flugspiel ist der Schritt „Wolken im Sky-Shader“ → „Wolken als Compositor-Effekt mit Tiefentest“
  der größte einzelne Sprung (IL-2/DCS/MSFS-Look). Eigenbau nach dem Muster Horizon Zero Dawn/Nubis
  (Wettermaske + 3D-Rauschen, Viertelauflösung + temporale Rekonstruktion) ist alternativ möglich (L).

## 3. Vorläufiger Maßnahmenplan „Grafik-Sprung“ (Entwurf, Zahlen geschätzt, nicht gemessen)

| # | Paket | Nutzen | Aufwand | Kosten RTX 3070 / Mittelklasse | Risiken / Abhängigkeiten |
|---|---|---|---|---|---|
| P1 | **Licht & Farbe:** AgX statt Filmic, Sonne kräftiger (physikalisch plausibles Verhältnis Sonne:Himmel), Ambient senken, SSAO (halbe Auflösung) + Kontaktschatten, Glow dezent, Farbkorrektur-LUT | sofort sichtbarer Kontrast, Objekte stehen am Boden | S–M | ~0,5–1,0 ms / 1–2 ms (SSAO) | Palette des Geländes (albedo_gain) neu abstimmen; Screenshot-Vergleich |
| P2 | **Schatten:** Kaskaden für Flug/Boden getrennt (Boden: Splits eng, max 300–500 m; Flug: 1.500–3.000 m), `blend_splits`, Soft-Filter, **Gelände-Selbstschatten** über vorberechnete Horizont-/Schattenkarte im Gelände-Shader statt Shadowmap | Relief lesbar, Hänge mit Schatten | M | Shadowmap gleich; Horizontkarte ~0,2 ms | Sonnenstand fix → Karte einmal backen |
| P3 | **AA:** TAA oder FSR2 (Qualität/nativ) statt MSAA 2×, SMAA als Option | kein Flimmern an Gras/Bäumen | S | TAA ~0,3 ms; FSR2 nativ ~1 ms, bei 67 % spart es | Ghosting an Propeller/Leuchtspur → Motion-Vectors, Leuchtspur ggf. ohne TAA |
| P4 | **Volumetrische Wolken** (Compositor, Sunshine Clouds 2 bewerten oder Eigenbau), Wolkenschatten im Gelände-Shader aus derselben Wettermaske | größter „Wow“-Sprung, taktisch relevant (Verstecken) | L | 1,5–3 ms / 3–5 ms (Viertelauflösung + temporal) | Lizenz/Wartung Plugin; Multiplayer: Wolken deterministisch aus Seed+Zeit |
| P5 | **Atmosphäre:** Höhennebel + `fog_sun_scatter`, Luftperspektive blauer in der Ferne, Himmel physikalisch (Rayleigh/Mie-LUT) passend zu Nebel | Tiefe, Maßstab der 60-km-Sicht | M | < 0,3 ms | Abstimmung mit P1/P4 |
| P6 | **Gelände-Shading:** Makro-Variation gegen Kachelmuster (Stochastic/Hex-Tiling), Fernfarben aus Satelliten-ähnlicher Farbtextur statt reinem Prozedural, Detail-Normal weiter hinaus, Feldfarben dunkler/varianter | „Luftbild“-Look aus 1–3 km | M–L | ~0,5 ms | Terrain3D-Plugin geprüft? → offen |
| P7 | **Vegetation:** Bäume mit Blatt-Alpha-Karten (Quaternius/Poly Haven), Impostors (Oktaeder) für Fernwald, Kronen-AO, Wind | Wald glaubwürdig nah und fern | L | Alpha-Test teurer; Impostors sparen | Kollision bleibt; TAA (P3) nötig gegen Flimmern |
| P8 | **Materialien:** Flugzeuglack mit Verwitterung, Abgas-/Ölspuren (Decals oder 2. UV), Clearcoat (4.7), Fahrzeuge/Hallen mit Poly-Haven/ambientCG-PBR | Nahansicht am Platz deutlich hochwertiger | M | gering | Bake-Pipeline Blender anpassen |
| P9 | **Wasser:** SSR (4.6 neu) für Fluss, Ufer breiter (F2 „Striche“) | Flüsse lesbar statt Striche | S–M | SSR ~0,5–1 ms (nur halbe Auflösung) | – |

Vorläufige Reihenfolge: **P1 → P3 → P2 → P5 → P4 → P6 → P7 → P8 → P9** (erst billige Grundlage Licht/AA, dann Wolken).
Grob geschätzter Gesamtaufwand: 4–6 Wochen für P1–P6, weitere 2–3 Wochen für P7–P9.

Leistungsrahmen (Feedback M3.16): GPU-Bildzeit heute 2,8–4,5 ms auf RTX 3070 → bei 90 fps (11,1 ms) ist reichlich Spielraum;
Problem sind CPU-Spitzen (Min 40 fps), nicht die GPU. Für Mittelklasse (GTX 1660/RX 6600) Stufen je Paket vorsehen.

## 4. Asset-Quellen (begonnen, noch nicht einzeln geprüft)

| Quelle | Lizenz | Eignung | Ablage (Vorschlag) |
|---|---|---|---|
| Poly Haven (polyhaven.com) | CC0 | bereits genutzt; weitere Texturen (Beton, Wellblech, Lackmetall), HDRIs, Modelle (Bäume, Fässer) | `C:\Users\Daniel\Desktop\fliegi\assets\polyhaven\` |
| ambientCG (ambientcg.com) | CC0 | PBR-Texturen (Wellblech, Asphalt, Gras, Lack), Decals | `…\assets\ambientcg\` |
| Quaternius (quaternius.com) | CC0 | Stylized Bäume/Natur – nur bedingt semi-realistisch | `…\assets\quaternius\` |
| Kenney (kenney.nl) | CC0 | eher stilisiert, für uns wenig | – |
| Sketchfab (Filter CC0/CC-BY, „downloadable“) | je Modell prüfen | Flugplatz-Props, 1930er-Lkw, Hangars | `…\assets\sketchfab\<name>\` + Lizenztext |
| Fab/Quixel Megascans | Fab-Standardlizenz – **Nutzung außerhalb Unreal noch zu prüfen** | hochwertige Scans | offen |

Konkrete Download-Kandidaten mit Link/Polycount: **noch nicht recherchiert.**

## 5. Offen / noch zu recherchieren

- Lizenz und Godot-4.7-Kompatibilität von Sunshine Clouds 2 (Repo/LICENSE lesen), Leistungsmessung; Alternativen bewerten.
- Referenzen IL-2 Great Battles, War Thunder, DCS WWII, MSFS: was ihren Look ausmacht (Wolken, Luftperspektive, Licht) – nicht begonnen.
- Terrain3D-Plugin (Eignung für 40 km + Höhenkarte, Lizenz MIT?), Stochastic Texturing in Godot.
- Schatten-Kaskaden-Werte für Flugspiele (Quellen), Gelände-Horizont-Schatten-Verfahren.
- Impostor-Plugins für Godot 4, Baum-Assets mit Lizenz (Poly Haven, Quaternius, Sketchfab CC0).
- Fab/Quixel-Lizenz für Nicht-Unreal-Engines.
- Konkrete Asset-Liste (Link, Lizenz, Polycount, Format) und Ablagepfade für den PO.
- Messung: keine eigenen fps-Messungen der Pakete; alle Kosten oben sind Schätzungen.

## 6. Offene Fragen an den PO

1. Darf ein externes Wolken-Plugin (MIT o. ä.) eingebaut werden, oder soll das Wolkensystem Eigenbau bleiben?
2. Mindest-Hardware „Mittelklasse“: welche Karte genau (z. B. GTX 1660 / RX 6600) und welche fps dort?
3. Soll der Stil eher Richtung IL-2 (fotorealistisch, gedeckt) oder War Thunder (sattere Farben, klarer) gehen?

## Antworten PO (04.12.2026)
1. Externes Wolken-Plugin **erlaubt** (Lizenz vorher prüfen, Download nur mit Freigabe des PO).
2. Mindest-GPU: **GTX 1660 / RX 5600**, 1080p, mittlere Einstellungen, ca. 60 fps.
3. Stil: **Mitte aus IL-2 und War Thunder** – realistisch, aber gut lesbar für Luftkampf.
