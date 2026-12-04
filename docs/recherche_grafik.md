# Recherche Grafik-Sprung

Stand: 04.12.2026 · Branch `recherche-grafik` · Godot 4.7.2 (Forward+/Vulkan)

**Zielhardware (PO, 04.12.):** RTX 3070 → 1080p „Hoch“ ≥ 90 fps · **GTX 1660 / RX 5600 → 1080p „Mittel“ ≈ 60 fps** (Mindest-GPU).
**Stil (PO):** Mitte aus IL-2 und War Thunder: realistisch, aber im Luftkampf gut lesbar.
**Wolken-Plugin (PO):** externes Plugin erlaubt. Die Lizenz muss vorher geprüft sein, heruntergeladen wird nur mit Freigabe des PO.

Aufwand: **S** bis etwa 2 h, **M** bis etwa 1 Tag, **L** mehrere Tage (2–5), **XL** über eine Woche.
Leistungszahlen sind **Schätzungen** aus Godot-Erfahrungswerten und dem Verhältnis RTX 3070 ≈ 2,5–3 × GTX 1660.
Gemessen ist in dieser Recherche nichts. Jedes Paket misst selbst mit F8 „Bildrate“ auf beiden Karten.

## Kurzfassung

- Der größte sichtbare Gewinn kommt nicht aus neuen Assets, sondern aus **Licht, Schatten und Atmosphäre**: AgX, kräftigere
  Sonne, SSAO, Gelände-Selbstschatten, Luftperspektive. Das kostet wenig Aufwand und wenig Leistung, und Godot 4.7 bringt fast alles mit.
- Der zweitgrößte Gewinn sind **volumetrische Wolken mit Tiefe und Wolkenschatten**. Empfehlung: **Sunshine Clouds 2 (MIT)**
  als Compositor-Effekt, mit eigener Wetterkarte und eigenen Wolkenschatten im Gelände-Shader.
- **Assets:** vor allem CC0-Texturen (Poly Haven, ambientCG) für Hallen, Beton, Wellblech, Lackverschleiß, Blätter.
  Fertige Modelle (Sketchfab) bringen wenig, weil die eigenen Fahrzeuge und Hallen schon passen und Stil und Marker tragen.
- Die GPU-Reserve ist groß: heute 2,8–4,5 ms je Bild auf der RTX 3070 (Feedback M3.16), auf der GTX 1660 geschätzt
  8–12 ms bei 16,7 ms Budget. Die Ruckler kommen von CPU-Spitzen und gehören nicht zur Grafik.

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


## 2. Was Godot 4.7 heute kann (State of the Art, geprüft)

Lokal geprüft mit `godot --doctool` (4.7.2) und den Release-Seiten [4.6](https://godotengine.org/releases/4.6/) / [4.7](https://godotengine.org/releases/4.7/):

| Technik | In 4.7 vorhanden | Eignung für Flugkern |
|---|---|---|
| Tonemapping **AgX** (`tonemap_agx_white`, `tonemap_agx_contrast`, seit 4.6 einstellbar), ACES, Filmic | ja | **AgX** empfohlen: natürliche Sättigung in hellen Bereichen (Himmel, Wolken, Sonne), kein Gelbstich wie bei ACES |
| Farbkorrektur-LUT (`adjustment_color_correction`, 3D-Textur), Helligkeit/Kontrast/Sättigung | ja | Stil-LUT „IL-2 trifft War Thunder“, billigste Stilschraube |
| Glow vor dem Tonemapping (4.6, Blend „Screen“) | ja | dezent für Sonne, Feuer, Mündungsfeuer |
| SSAO / SSIL | ja | SSAO ja (am Platz sehr sichtbar), SSIL nur „Hoch“ für Hallen-Innenräume |
| SSR (4.6 überarbeitet, halbe/volle Auflösung) | ja | Flüsse und Lack, nur „Hoch“ |
| Reflexionsproben (4.6: Oktaeder, billiger) | ja | je Halle eine Probe (Innenraum nicht mehr himmelhell und blau, K8) |
| SDFGI / VoxelGI | ja | **nein**: SDFGI deckt nur einige hundert Meter bis wenige km ab, kostet 2–5 ms und lässt in offener Landschaft Licht durchsickern. VoxelGI ist statisch und klein. Für eine 40-km-Außenwelt mit Himmelslicht nicht sinnvoll |
| Volumetric Fog (Froxel) | ja | nur am Platz (Morgendunst, Lichtstrahlen in Hallen). Die Reichweite (`volumetric_fog_length`) beträgt einige 100 m, für 60 km Sicht ungeeignet |
| Höhennebel (`fog_height`, `fog_height_density`), Sonnenstreuung (`fog_sun_scatter`), Tiefennebel (`fog_mode`, `fog_depth_*`) | ja | **ja**: Dunst in Tälern, Sonnenhof, Luftperspektive |
| Schatten: PSSM 2/4 Kaskaden, `directional_shadow_split_1..3`, `blend_splits`, `pancake_size`, Soft-Filter-Qualität, 16-Bit-Atlas | ja | Kaskaden je Lage (zu Fuß, Rollen, Flug) umschalten |
| AA: MSAA, FXAA, **SMAA** (4.5), **TAA**, **FSR2** (auch als natives AA bei Skalierung 1,0) | ja | TAA oder FSR2 statt MSAA 2×: Gras und Kronen flimmern heute |
| Compositor / CompositorEffect (Compute-Durchgänge mit Tiefe, Farbe, Bewegungsvektoren) | ja (seit 4.3) | Grundlage für volumetrische Wolken mit Verdeckung |
| Decals, FogVolume, Occlusion Culling, Mesh-LOD, Sichtweiten-LOD, MultiMesh | ja | Kontaktschatten/Ölflecken (Decal), Hallen-Occluder |
| Clearcoat energieerhaltend (4.7), `AreaLight3D` (4.7), HDR-Ausgabe (4.7) | ja | Clearcoat nur leicht (Lack um 1938 meist matt), AreaLight für Hallenlampen; HDR-Ausgabe später |

## 3. Volumetrische Wolken – Plugins und Alternativen

| Kandidat | Technik | Lizenz | Godot | Bewertung |
|---|---|---|---|---|
| **Sunshine Clouds 2** (Bonkahe), v2.7 · [Asset Library](https://godotassetlibrary.com/asset/rmn6HH/sunshine-clouds-2) · [Artikel 80.lv](https://80.lv/articles/free-compositor-based-volumetric-clouds-plug-in-for-godot) · v1: [github.com/Bonkahe/SunshineClouds](https://github.com/Bonkahe/SunshineClouds) | Compositor (Compute), volumetrisch, Wolken weit um die Kamera, Auflösungsstufen mit Hochskalierung und Tiefe, prozedurale oder **gemalte Dichte- und Farbkarten** | **MIT** (Asset-Library-Eintrag und README) | angegeben **4.5**. Die Compositor-API ist seit 4.3 stabil, für 4.7 wahrscheinlich ohne Änderung. **Prüfen**: Projekt in 4.7.2 öffnen, Shader-Kompilat, Fehlerausgabe | **Empfehlung.** Aktiv gepflegt (Änderungen „vor 2 Tagen“), durchfliegbar, Wolken verdecken Geometrie. Offene Punkte laut Autor: Screen-Space-Schatten und Schatten-Cookies. **Wolkenschatten auf dem Boden machen wir selbst** (siehe G6) |
| clayjohn/godot-volumetric-cloud-demo-v2 · [README (Mirror)](https://github.imc.re/clayjohn/godot-volumetric-cloud-demo-v2/blob/main/README.md) | Sky-Shader + Compute, Halbkugel über 64 Bilder in eine Textur gerechnet (sehr billig), physikalische Atmosphäre | GitHub meldet „Other“, im README keine Lizenz → **unklar, nicht verwenden** ohne Rückfrage | ≥ 4.2, Forward+/Mobile | Nur Himmelshintergrund: verdeckt keine Flugzeuge, man kann nicht hindurchfliegen. Sonne muss langsam wandern. Als **Lernquelle** für die Atmosphäre gut (Autor ist Godot-Rendering-Leiter) |
| Niekvdm/godot-volumetric-clouds-demo (auf Sky3D) | Raymarch, Wettertypen, durchfliegbar, temporale Reprojektion, Bodenschatten | MIT | 4.x | Funktionsumfang passt genau, aber Projekt neu und kaum verbreitet (2 Sterne). **Nur als Referenzcode** für Wolkenschatten und Wettertypen |
| smdexw/godot-volumetric-clouds | Compositor (Compute), Wetter- und Qualitätsstufen | MIT | 4.x | wie oben: neu, unbekannt, Referenz |
| Sky3D (TokisanGames) · [Asset Library](https://www.godotengine.org/asset-library/asset/5167) | Atmosphäre, Nebel, 2D-Wolken, Tag/Nacht | MIT | ≥ 4.3 | keine volumetrischen Wolken. Nur interessant, falls Tageszeit kommt |
| Eigenbau (Nubis/Horizon-Prinzip) | Wetterkarte 2D + 3D-Rauschen, Viertelauflösung, temporal | eigen | – | volle Kontrolle, aber XL (2–3 Wochen) und hohes Risiko. Nur, wenn SC2 in 4.7 nicht läuft |

**Leistung Sunshine Clouds 2 (geschätzt, nicht gemessen):** Der Autor nennt selbst Optimierungsbedarf und hat
Halb- und Viertelauflösung mit Hochskalierung eingebaut. Erfahrungswerte für Raymarch-Wolken als Compute in Viertelauflösung mit
temporaler Akkumulation: **RTX 3070 Halbauflösung ≈ 1,5–3 ms**, **GTX 1660 Viertelauflösung ≈ 2,5–4 ms**.
Mit „Mittel“ = Viertelauflösung und weniger Schritten passt das ins 60-fps-Budget (siehe Budget unten).
Teuer wird es beim Flug **in** der Wolke (viele Schritte mit Dichte). Dafür Schrittzahl dynamisch begrenzen.

**Folgen fürs Spiel:** Wolken verdecken Gegner, also braucht die KI-Sicht (`Spotting`) eine CPU-Abfrage derselben Wetter- und Dichtekarte.
Im Mehrspieler entsteht die Wolkenlage deterministisch aus Seed und Wetterzeit (`Weather.overcast_at`, Wind). Darum füttern wir SC2 mit
einer **eigenen gemalten oder erzeugten Dichtekarte**, nicht mit seinem Zufall.

## 4. Referenzvergleich: Was den Look von IL-2, War Thunder und DCS ausmacht

| Spiel | Was den Look trägt | Was wir übernehmen |
|---|---|---|
| **IL-2 Great Battles** (seit 4.701: Raymarch-Wolken, Renderer teilweise überarbeitet; [stormbirds](https://stormbirds.blog/2021/12/12/il-2-great-battles-new-clouds-arent-just-a-visual-update/), [Update 4.701](https://il2sturmovik.com/news/686/update-4701/)) | gedeckte, fotorealistische Farben; starke Luftperspektive (Blaugrau ab 10 km); große Wolkenfelder, die über die Karte wandern, regional verschieden (Regen hier, Sonne dort) und taktisch nutzbar; Gelände aus Satelliten-ähnlichen Farbkarten | gedeckte Palette, regionale Wolkenlage aus der Wetterkarte, Wolken als taktisches Element, Luftperspektive |
| **War Thunder** (Dagor, „New Skies“: Himmel, Wolken und Nebel als **ein** Atmosphärenmodell, Wolken werfen Schatten auf Boden, Luft und andere Wolken, sichtbare Lichtstrahlen; [Devblog](https://warthunder.com/en/news/6909-development-new-skies-in-war-thunder-en?page=6)) | kräftigeres Licht, klarere Sicht, satte, aber nicht bunte Farben, gute Lesbarkeit der Flugzeuge vor Boden und Himmel, starke Wolkenschatten | **Wolkenschatten**, Nebelfarbe aus derselben Atmosphäre wie der Himmel, Kontrast der Flugzeuge |
| **DCS World** (2.7: neue volumetrische Wolken und Wetter-Presets, Leistung eher besser; [helisimmer](https://www.helisimmer.com/articles/cloud-update-dcs-world-2-7/), [Changelog 2.7.0.4625](https://www.digitalcombatsimulator.com/en/news/changelog/openbeta/2.7.0.4625/)) | Wetter-**Presets** (Streu-Cumulus, Bedeckt + Regen …), sehr detaillierte Flugzeugmaterialien (Lackverschleiß, Nieten, Öl) | Wetter-Presets für Missionen; Materialverschleiß am Flugzeug |
| **MSFS** | physikalische Atmosphäre, Photogrammetrie, volumetrische Wolken | nur die Atmosphäre (Rayleigh/Mie) als Vorbild. Photogrammetrie ist für uns nicht erreichbar |

**Gemeinsamer Nenner aller vier:** (1) volumetrische Wolken mit Schatten, (2) Himmel, Nebel und Licht aus **einem**
konsistenten Atmosphärenmodell, (3) Luftperspektive, die Entfernungen lesbar macht, (4) Flugzeug-Materialien mit
Gebrauchsspuren. Flugkern hat heute (2) nur grob und (1), (3), (4) nicht.

**Stilziel Flugkern („Mitte IL-2/War Thunder“):** Palette gedeckt wie IL-2, aber Licht und Kontrast wie War Thunder
(Sonne kräftig, Schatten klar, AgX-Kontrast leicht erhöht). Die Luftperspektive ist mittelstark: Gegner bleiben bis 2–3 km vor Boden und Himmel klar erkennbar.

## 5. Weitere Technik-Recherche (Kurzbefunde)

- **Schatten-Kaskaden für Flugspiele:** Eine einzige Einstellung passt nicht. Die Kaskaden je Lage umschalten (wie DCS/IL-2):
  *zu Fuß/Rollen* `max_distance` 250–400 m, 4 Splits, `blend_splits` an. *Tiefflug < 300 m über Grund* 1.000–1.500 m.
  *Höhenflug* 150–300 m (nur das eigene Flugzeug und die Nähe; Bäume und Häuser sind aus 2 km ohnehin unter einem Texel).
  Gelände-Selbstschatten **nicht** über die Shadowmap: Die Sonne steht fest (Azimut 216°, Höhe 48°), also einmal
  eine **Schatten- und Horizont-AO-Karte** aus der Höhenkarte backen (2049², wie `shore_tex`). Laufzeitkosten fast 0.
- **Terrain3D** (TokisanGames, [GitHub](https://www.Github.com/TokisanGames/Terrain3D)): MIT, bis 65,5 × 65,5 km, 32 Texturen,
  Detiling, Foliage-Instancer mit Schatten-Impostor. **Nicht umsteigen:** Die Gelände-Physik (Jolt-Höhenfeld, `height_at`,
  Wind-Gitter, Ufer- und Felddaten) hängt am eigenen System, ein Umstieg wäre XL ohne Optikgewinn gegenüber den Maßnahmen in G7.
  Techniken übernehmen: Detiling, Makro-Variation.
- **Kachelmuster:** Hex-Tiling bzw. stochastisches Texturieren (Mikkelsen 2022, Heitz/Neyret 2018) in `ground_detail.gdshaderinc`:
  drei Abfragen mit zufälliger Drehung und Versatz je Hex-Zelle statt der heutigen zwei Maßstäbe. Beseitigt das Schachbrett (Fallschirm-Bild).
- **Impostors:** [Octahedral Impostor LOD](https://godotengine.org/asset-library/asset/5528) (hdrsniped): Lizenz laut Eintrag
  „Proprietary“, im Text frei mit Namensnennung, also **widersprüchlich, erst klären**. Alternative: der ältere
  [Godot-Octahedral-Impostors](https://github.com/SIsilicon/Godot-Octahedral-Impostors) (SIsilicon, für Godot 3/4, Lizenz im Repo prüfen)
  oder ein eigener Bake im Blender-Skript `build_vegetation.py` (Kreuz-Billboards, 8 Ansichten). Das ist der kleinste Aufwand.
- **Vegetation-Vortrag:** GodotFest 2025 „Plants, Polygons and Pixels – large scale vegetation rendering in Godot“
  ([media.ccc.de](https://media.ccc.de/v/godotfest2025-plants-polygons-and-pixels-large-scale-vegetation-rendering-in-godot)) als Vorlage.
- **Megascans/Fab:** Seit 11/2026 wieder kostenlos, aber unter der **Fab Standard License**. Weitergabe der Assets für sich allein ist
  verboten, kommerzielle Projekte sind erlaubt; die Nutzung in anderen Engines nennt die Meldung nicht ausdrücklich
  ([digitalproduction](https://digitalproduction.com/2026/11/13/quixel-megascans-free-again)). **In Runde 1 nicht verwenden.** CC0 reicht.

## 6. Maßnahmenpakete mit Qualitätsstufen

Stufen: **N** = Niedrig (schwache Karten), **M** = Mittel (**GTX 1660 / RX 5600, 1080p, ≈ 60 fps**), **H** = Hoch (**RTX 3070, 1080p, ≥ 90 fps**).
Kosten = zusätzliche GPU-Zeit je Bild gegenüber heute, geschätzt.

### G0 · Grafik-Voreinstellungen (Grundlage für alle)
- **Was:** Neue Einstellungsseite „Grafik“ mit Voreinstellung N/M/H/Benutzerdefiniert. Die bestehenden Werte „Texturqualität“ und „Vegetation“
  werden Teil davon, dazu AA, Schatten, AO, Wolken, Renderskalierung. Ein Schalter je Paket.
- **Aufwand:** M · **Kosten:** 0 · **Abhängigkeit:** keine · **Risiko:** gering.

### G1 · Licht, Tonemapping, Farbstil — *größter Gewinn je Aufwand*
- **Was:** AgX statt Filmic (`agx_contrast` leicht erhöht), Sonne deutlich stärker im Verhältnis zum Umgebungslicht
  (Ziel: Schattenseite etwa 25–35 % der Sonnenseite, heute fast gleich), `ambient_light_energy` senken, Belichtung ausgleichen,
  Stil-LUT, dezentes Glow, Fallschirm-Material (F10). Danach Palette `albedo_gain` und Feldfarben neu abstimmen.
- **Stufen:** N/M/H gleich (Glow bei N aus).
- **Kosten:** RTX 3070 ≈ 0,1–0,3 ms · GTX 1660 ≈ 0,3–0,6 ms.
- **Aufwand:** M · **Risiko:** Abstimmung braucht Vergleichsbilder (Screenshot-Werkzeug vorhanden). Alle Bildtests neu aufnehmen.

### G2 · Umgebungsverdeckung und Kontakt
- **Was:** SSAO; gebackene AO in Fahrzeugen, Hallen und Flugzeug prüfen (ORM vorhanden); weiche **Kontaktschatten-Decals** unter Rädern,
  Fahrzeugen und Kisten (billig, auch für N); Reflexionsprobe je Halle.
- **Stufen:** N = nur Decals · M = SSAO halbe Auflösung, niedrige Qualität · H = SSAO volle Auflösung + SSIL in Hallennähe.
- **Kosten:** H ≈ 0,8–1,2 ms (3070) · M ≈ 1,0–1,5 ms (1660).
- **Aufwand:** M · **Risiko:** SSAO-Halos an Propeller und Gras → Radius klein, `ssao_light_affect` gering.

### G3 · Schatten
- **Was:** (a) **gebackene Gelände-Schatten- und Horizont-AO-Karte** aus der Höhenkarte, im Gelände-, Gras- und Ring-Shader;
  (b) Kaskaden je Lage (siehe §5); (c) Bäume LOD0/LOD1 werfen Schatten in der Nähe; (d) Soft-Filter.
- **Stufen:** N = 2 Kaskaden, 2048, nur Karte (a) · M = 4 Kaskaden, 2048, Bäume LOD0 · H = 4 Kaskaden, 4096, Bäume LOD0+1, Soft-Filter mittel.
- **Kosten:** (a) ≈ 0. Shadowmap H ≈ +0,5 ms (3070) gegenüber heute, M ≈ +0,5–1 ms (1660).
- **Aufwand:** L · **Abhängigkeit:** Feste Sonne (bei Tageszeit-Wechsel neu backen, siehe Frage 1) · **Risiko:** Kaskaden-Sprung beim Umschalten → überblenden.

### G4 · Kantenglättung und Renderskalierung
- **Was:** MSAA 2× ersetzen. **FSR2** (bei 1,0 = hochwertiges temporales AA, unter 1,0 = Hochskalierung) oder TAA, SMAA als billige Stufe.
- **Stufen:** N = SMAA, Skalierung 0,77 bilinear · M = **FSR2 Qualität (0,77)**, auf der 1660 netto ein **Gewinn** von ca. 2–3 ms · H = FSR2 nativ (1,0) oder TAA.
- **Kosten:** H ≈ +0,7–1,0 ms (3070) · M ≈ −2 bis −3 ms (1660).
- **Aufwand:** S–M · **Risiko:** Ghosting an Propellerscheibe, Leuchtspur und Partikeln (keine Bewegungsvektoren bei Transparenz).
  Gegenmaßnahme: Leuchtspur emissiv und etwas breiter. HUD ist 2D, also nicht betroffen.

### G5 · Atmosphäre und Luftperspektive
- **Was:** Himmel im Sky-Shader mit physikalischer Einfachstreuung (Rayleigh/Mie, Ozon-Anteil wie War Thunder), daraus
  Nebel- und Horizontfarbe ableiten (eine Quelle). `fog_aerial_perspective` erhöhen (0,08 → 0,3–0,5), **Höhennebel**
  (Dunst in Tälern, klare Luft über 1.500 m), `fog_sun_scatter` (Sonnenhof im Dunst). Volumetric Fog nur H, nur am Platz (Morgendunst, Lichtstrahlen in Hallen).
- **Stufen:** N/M gleich, H + Volumetric Fog am Platz.
- **Kosten:** ≈ 0,1–0,3 ms; Volumetric Fog (H) ≈ 1 ms, nur am Boden aktiv.
- **Aufwand:** M–L · **Risiko:** Lesbarkeit. Gegner in 2–3 km dürfen nicht im Dunst verschwinden, sonst Kontrast-Hilfe in der Darstellung des Ziels.

### G6 · Volumetrische Wolken und Wolkenschatten — *größter Wow-Effekt*
- **Was:** Sunshine Clouds 2 (MIT) einbinden, Dichte aus **eigener Wetterkarte** (Bedeckung, Front, Wind, deterministisch).
  **Wolkenschatten** im Gelände-, Gras-, Baum- und Wasser-Shader aus derselben Karte (1 Texturabfrage, entlang der Sonnenrichtung versetzt).
  KI-Sicht durch Wolken (CPU-Abfrage der Karte). Wetter-Presets (Streu-Cumulus, aufgelockert, bedeckt, Front).
  Der heutige Sky-Shader-Wolkenlayer bleibt als Rückfall für N und den Compatibility-Renderer.
- **Stufen:** N = heutige Sky-Wolken + Wolkenschatten · M = SC2 Viertelauflösung, reduzierte Schritte · H = SC2 Halbauflösung.
- **Kosten:** H ≈ 1,5–3 ms (3070) · M ≈ 2,5–4 ms (1660) · Wolkenschatten < 0,1 ms.
- **Aufwand:** XL (Integration, Wetterkarte, KI-Sicht, Abstimmung mit G5) · **Abhängigkeit:** G4 (temporale Glättung hilft gegen Rauschen), G5.
- **Risiko:** Plugin-Kompatibilität 4.5 → 4.7 (zuerst im Prototyp prüfen, 1 Tag); Leistung beim Flug durch Wolken; Wartung durch Fremdcode (MIT erlaubt Fork ins Repo).

### G7 · Gelände-Shading
- **Was:** Hex-Tiling gegen das Kachelmuster; Detail-Normalen weiter hinaus (1,4 → 3 km mit Makro-Normalen); **Fernfarb-Karte**
  (Großfarbe einmal in eine 4096²-Textur backen, ferne LODs und Ring lesen nur noch diese; schneller und ruhiger);
  Feldpalette dunkler und weniger gleichförmig (K6); Hecken aus Büschen statt Boxen; Flüsse breiter mit Ufer (F2).
- **Stufen:** N = ohne Hex-Tiling, Detail bis 800 m · M = Hex-Tiling nah, Detail bis 1,5 km · H = Hex-Tiling, Detail bis 3 km, 2K-Texturen.
- **Kosten:** H ≈ +0,3–0,8 ms (3070) · M ≈ +0,5–1 ms (1660); Fernfarb-Karte spart wieder etwas.
- **Aufwand:** L · **Risiko:** gering; Bildvergleich mit Luftbildern um 1938 (gedeckt, Flurstücke klein).

### G8 · Vegetation
- **Was:** Kronen der eigenen Bäume aus **Blattkarten** (ambientCG LeafSet, Alpha-Scissor) statt glatter Vertexfarben-Kugeln;
  **Kugel-Normalen** für weiche Kronenschattierung; Kronen-AO innen dunkler; Wind auf Blattebene; fern **Impostors** (eigener Bake).
  Wald-Silhouette am Rand (Waldkante) statt Farbfläche.
- **Stufen:** N = heutige Bäume · M = Blattkarten LOD0, Impostors ab 400 m, Schatten LOD0 · H = Blattkarten LOD0/1, Impostors ab 800 m, Schatten LOD0/1.
- **Kosten:** Alpha-Overdraw: H ≈ +1–1,5 ms (3070), M ≈ +1–2 ms (1660), Impostors sparen in der Ferne.
- **Aufwand:** L–XL · **Abhängigkeit:** G4 (ohne temporales AA flimmern Blattkarten stark) · **Risiko:** Leistung im Tiefflug über Wald → Dichte je Stufe.

### G9 · Materialien Flugzeug, Fahrzeuge, Gebäude
- **Was:** Blender-Bake (`build_game_aircraft.py`) um Gebrauchsspuren erweitern: Kantenabrieb (Krümmung/AO-Maske → Grundierung/Metall),
  Abgasspuren hinter den Auspuffstutzen, Öl unter dem Motor, Schmutz auf der Unterseite und den Laufflächen, Rauheitsvariation
  (matter Lack 0,6–0,8, poliert an Laufflächen), Wartungsklappen dunkler abgesetzt. Hallen: Wellblech, Beton (Poly Haven);
  Fahrzeuge: Lack mit Rost und Ölläufen (ambientCG). Hallenboden Beton statt Blau (K8).
- **Stufen:** Texturauflösung N 1K, M 2K Flugzeug/1K Rest, H 2K. Gleiche Shader.
- **Kosten:** ≈ 0 ms; VRAM +50–150 MB (H).
- **Aufwand:** L · **Risiko:** gering. Bake-Zeit, Marker und GLB-Kontrakt (`m3_hooks_grafik.md`) dürfen sich nicht ändern.

### G10 · Wasser
- **Was:** SSR auf Flüssen (H), Wolkenschatten und Himmelsspiegelung mit echten Wolken (aus G6), Ufer breiter.
- **Stufen:** N/M = Himmelsspiegelung · H = SSR halbe Auflösung.
- **Kosten:** H ≈ 0,5–1 ms (3070) · **Aufwand:** S–M · **Risiko:** gering.

### Budget-Schätzung 1080p

| | RTX 3070, Hoch | GTX 1660, Mittel |
|---|---|---|
| heute (gemessen 3070 / geschätzt 1660) | 2,8–4,5 ms | ≈ 8–12 ms |
| G1 + G2 + G3 + G5 | +2,0–3,0 ms | +2,0–3,5 ms |
| G4 | +0,7–1,0 ms (FSR2 nativ) | **−2 bis −3 ms** (FSR2 0,77) |
| G6 Wolken | +1,5–3,0 ms | +2,5–4,0 ms |
| G7 + G8 + G10 | +2,0–3,5 ms | +1,5–3,0 ms |
| **Summe** | **≈ 9–15 ms → 65–110 fps** | **≈ 12–19 ms → 52–80 fps** |
| Ziel | ≤ 11,1 ms (90 fps) | ≤ 16,7 ms (60 fps) |

Beide Ziele sind erreichbar, aber **nicht mit Reserve**. Auf der 3070 heißt „Hoch“ eventuell FSR2 bei 0,87 statt nativ.
Messen nach jedem Paket ist Pflicht. Die 1660-Werte sind die größte Unsicherheit (Frage 2).

## 7. Empfohlene Reihenfolge

| Schritt | Pakete | Ergebnis für den PO | Aufwand |
|---|---|---|---|
| 1 | **G0 + G1 + G4** | „Neues Licht“: Kontrast, Farbe, kein Flimmern, Grafikmenü | ≈ 3–4 Tage |
| 2 | **G5 + G3** | Tiefe und Relief: Luftperspektive, Höhendunst, Hänge mit Schatten | ≈ 5–7 Tage |
| 3 | **G2** | Fahrzeuge, Flugzeuge, Figuren stehen am Boden; Hallen innen glaubwürdig | ≈ 1–2 Tage |
| 4 | **G6** (erst 1 Tag Prototyp SC2 in 4.7.2, dann entscheiden) | echte Wolken mit Schatten, Wetter-Presets | ≈ 8–12 Tage |
| 5 | **G7** | Boden ohne Kachelmuster, Fernsicht ruhig, Flüsse lesbar | ≈ 4–6 Tage |
| 6 | **G9** | Flugzeug und Platz in Nahansicht hochwertig | ≈ 4–6 Tage |
| 7 | **G8** | Wald und Bäume glaubwürdig | ≈ 5–8 Tage |
| 8 | **G10** | Wasser | ≈ 1 Tag |

**Gesamtaufwand:** ≈ 31–46 Arbeitstage (**6–9 Wochen**), davon Schritte 1–3 (≈ 2 Wochen) mit dem besten Verhältnis von Nutzen zu Aufwand.
Nach Schritt 1 und nach Schritt 4 je eine Tester-Runde mit F8-Bildrate auf beiden Karten.

## 8. Asset-Liste für den PO (nichts davon ist heruntergeladen)

Alle **CC0** (keine Namensnennung nötig, kommerziell erlaubt), wenn nicht anders vermerkt.
**Ablage:** `C:\Users\Daniel\Desktop\fliegi\assets\<quelle>\<name>\`. Die Dateien gehören nicht ins Repo. Das Aufbereitungsskript
(`game/tools/prep_polyhaven.py`, erwartet `<quelle>/<name>_2k/textures/*`) wird um die neuen Namen erweitert.
**Poly Haven:** Auflösung **2K**, Format **„glTF“ (ZIP)** wählen (enthält `<name>_2k/textures/` mit diff, nor_gl, rough/arm, ggf. disp).
**ambientCG:** **2K-PNG** (ZIP), entpackt in den Ordner.

| # | Asset | Link | Lizenz | Format | Zweck (Paket) | Zielordner |
|---|---|---|---|---|---|---|
| 1 | Corrugated Iron 04 | https://polyhaven.com/a/corrugated_iron_04 | CC0 | 2K glTF | Hallen-Wellblech (G9) | `assets\polyhaven\corrugated_iron_04\` |
| 2 | Worn Corrugated Iron | https://polyhaven.com/a/worn_corrugated_iron | CC0 | 2K glTF | ältere Hallen, Schuppen (G9) | `assets\polyhaven\worn_corrugated_iron\` |
| 3 | Rusty Painted Metal | https://polyhaven.com/a/rusty_painted_metal | CC0 | 2K glTF | Lkw-Aufbau, Fässer, Tanklager (G9) | `assets\polyhaven\rusty_painted_metal\` |
| 4 | Concrete Floor Worn 02 | https://polyhaven.com/a/concrete_floor_worn_02 | CC0 | 2K glTF | Hallenboden, Bunker (G9, K8) | `assets\polyhaven\concrete_floor_worn_02\` |
| 5 | Damaged Concrete Floor 02 | https://polyhaven.com/a/damaged_concrete_floor_02 | CC0 | 2K glTF | Vorfeld, Bunker-Zufahrt (G9) | `assets\polyhaven\damaged_concrete_floor_02\` |
| 6 | Leaf Set 004 | https://ambientcg.com/view?id=LeafSet004 | CC0 | 2K PNG (Color, Opacity, Normal, Roughness, AO) | Laubbaum-Kronen (G8) | `assets\ambientcg\LeafSet004\` |
| 7 | Leaf Set 010 | https://ambientcg.com/view?id=LeafSet010 | CC0 | 2K PNG | zweite Laubart (G8) | `assets\ambientcg\LeafSet010\` |
| 8 | Leaf Set 019 | https://ambientcg.com/view?id=LeafSet019 | CC0 | 2K PNG | Büsche, Hecken (G8, G7) | `assets\ambientcg\LeafSet019\` |
| 9 | Painted Metal 001 | https://ambientcg.com/view?id=PaintedMetal001 | CC0 | 2K PNG | Lack-Grundstruktur Fahrzeuge (G9) | `assets\ambientcg\PaintedMetal001\` |
| 10 | Scratches 005 | https://ambientcg.com/view?id=Scratches005 | CC0 | 2K PNG | Kratzer-Maske Flugzeuglack (G9) | `assets\ambientcg\Scratches005\` |
| 11 | Surface Imperfections 013 | https://ambientcg.com/view?id=SurfaceImperfections013 | CC0 | 2K PNG | Rauheitsvariation Lack (G9) | `assets\ambientcg\SurfaceImperfections013\` |
| 12 | Leaking 005 | https://ambientcg.com/view?id=Leaking005 | CC0 | 2K PNG | Öl- und Rostläufe Lkw, Tanklager (G9) | `assets\ambientcg\Leaking005\` |
| 13 | Smear 001 | https://ambientcg.com/view?id=Smear001 | CC0 | 2K PNG | Abgas- und Ölschlieren Flugzeug (G9) | `assets\ambientcg\Smear001\` |
| 14 | **Sunshine Clouds 2** v2.7 | https://godotassetlibrary.com/asset/rmn6HH/sunshine-clouds-2 | **MIT** (Lizenztext beilegen, `asset_lizenzen.md`) | Godot-Addon (ZIP) | volumetrische Wolken (G6) | `assets\plugins\sunshine_clouds_2\` (erst nach Prototyp-Freigabe ins Repo `game/addons/`) |

**Optional, nur bei Bedarf (CC BY 4.0, Namensnennung Pflicht):**

| Asset | Link | Lizenz | Umfang | Hinweis |
|---|---|---|---|---|
| T2 Hangar (ElectricL) | https://sketchfab.com/3d-models/t2-hangar-a059de1574c84b0a8a2a00930782006f | CC BY 4.0 | 668 Dreiecke | britische Bauart; als zweite Hallenform oder Formvorlage, Material eigen |

**Bewusst nicht empfohlen:** fertige Lkw von Sketchfab (geprüft z. B. „Old truck“, CC BY, 5,2k Dreiecke, Epoche unklar). Die eigenen
Fahrzeuge haben Marker, bewegliche Teile und passen zum Stil, ein Tausch bringt mehr Arbeit als Gewinn. Poly-Haven-Bäume
(z. B. `tree_small_02`: ≈ 5 Mio. Dreiecke) sind für Echtzeit zu schwer und nur als Formvorlage nutzbar. Megascans/Fab: siehe §5.

## 9. Offene Fragen an den PO

1. **Tageszeit:** Bleibt der feste Nachmittag (Sonne 48°), oder sollen Missionen Morgen/Abend haben? Tiefe Sonne bringt viel Stimmung
   (lange Schatten, Farbe), erzwingt aber Schatten- und Fernfarb-Karten je Sonnenstand und mehr Abstimmung (G3, G5, G6 je +1–2 Tage).
2. **Testrechner GTX 1660 / RX 5600:** Gibt es einen Tester mit so einer Karte? Ohne Messung auf der Mindest-GPU bleiben die Stufen „Mittel“ geschätzt.
3. **Start:** Einverstanden, mit Schritt 1 (G0 + G1 + G4, ≈ 3–4 Tage) zu beginnen und parallel einen Tag Prototyp
   Sunshine Clouds 2 in Godot 4.7.2 zu machen, bevor G6 fest eingeplant wird?

## Antworten PO (04.12.2026) zur ersten Fragerunde
1. Externes Wolken-Plugin **erlaubt** (Lizenz vorher prüfen, Download nur mit Freigabe des PO).
2. Mindest-GPU: **GTX 1660 / RX 5600**, 1080p, mittlere Einstellungen, ca. 60 fps.
3. Stil: **Mitte aus IL-2 und War Thunder**: realistisch, aber gut lesbar für Luftkampf.

## Grenzen dieser Recherche
- Die GitHub-Repos von Sunshine Clouds 2 und clayjohn konnten hier nicht direkt gelesen werden (kein Zugriff). Die Lizenz von SC2 stammt aus dem
  Asset-Library-Eintrag (Feld „License“ und README-Satz „released under the MIT License“). Vor dem Einbau die `LICENSE`-Datei im ZIP prüfen.
- Keine eigenen Messungen. Alle ms-Werte sind Schätzungen.
- Sketchfab-Seiten lieferten teils keinen Inhalt (WW2 Props, Dieselpunk Props), deshalb nicht bewertet.

## Antworten PO, Runde 2 (04.12.2026)
1. Tageszeit **fest Nachmittag** → vorberechnete Geländeschatten.
2. PO organisiert einen **Testrechner mit GTX 1660 / RX 5600** für F8-Messungen.
3. Start nach M3.17: **Schritt 1 (Licht/Farbe/AA) + Wolken-Prototyp (Sunshine Clouds 2, nach Lizenzprüfung und Download-Freigabe) parallel.**
