# Asset-Lizenzen

Herkunft und Lizenz aller Grafik-Assets, die nicht im Projekt selbst entstanden sind.
Klänge: Abschnitt M3.14 unten, dazu docs/sound_quellen_recherche.md.

## M3.7 Welt (Boden, Vegetation, Spuren)

Keine fremden Assets. Alles ist eigene Arbeit des Projekts:

| Asset | Entstehung | Lizenz |
|---|---|---|
| Gelände-Detailtexturen (fBm, Zellen, Normal-Detail) | zur Laufzeit erzeugt mit FastNoiseLite (`TerrainWorld._detail_textures`), keine Bilddateien | eigenes Werk |
| Untergrund-Mischung, Felder, Fels, Sand | Shader `game/world/terrain/terrain.gdshader` | eigenes Werk |
| Bäume und Busch (laub_a, laub_b, nadel_a, nadel_b, busch; je 3 Detailstufen) | Blender-Skript `art/scripts/build_vegetation.py` (bmesh, Vertexfarben, keine Texturen) → `game/assets/ground/vegetation.glb` | eigenes Werk |
| Gras-Büschel | zur Laufzeit erzeugt (`Vegetation._clump_mesh`), Shader `game/world/vegetation/grass.gdshader` | eigenes Werk |
| Abnutzung auf der Graspiste | weiche Flecken (Laufzeit-Verlaufstextur) in `airfield_dressing.gd` | eigenes Werk |

## M3.8 Fluss und Wind

Keine fremden Assets. Alles ist eigene Arbeit des Projekts:

| Asset | Entstehung | Lizenz |
|---|---|---|
| Fluss- und Bachläufe, Flussbett, Ufer | prozedural im Geländegenerator `game/world/terrain/terrain_generator.gd` (Talachse, Priority-Flood-Abfluss), gespeichert in `terrain_main.res` | eigenes Werk |
| Wasserfläche (Strömung, Wellen, Spiegelung, Schaum) | Shader `game/world/terrain/water.gdshader`, Band-Meshes zur Laufzeit (`river_water.gd`), Wellen-Normalen zur Laufzeit aus FastNoiseLite (keine Bilddatei) | eigenes Werk |
| Ufer (Schlamm, Kies, Sand, Flussbett) | Shader `game/world/terrain/terrain.gdshader` mit Ufer-Textur aus dem Generator | eigenes Werk |
| Brücken (Fachwerk, Steinbogen, Erddämme) | prozedural zur Laufzeit (`game/world/terrain/bridges.gd`, SurfaceTool), einfache Materialien | eigenes Werk |
| Wasserfontäne, Gischt, Ringwellen, Einschlag-Spritzer | GPUParticles/Meshes zur Laufzeit (`crash_fx.gd`, `weapon_fx.gd`) | eigenes Werk |
| Windsack, Wind in Gras/Bäumen/Rauch | vorhandene eigene Modelle/Shader, an `core/weather.gd` gekoppelt | eigenes Werk |

## M3.13 Texturen und Himmel (Poly Haven)

Aufbereitet mit `game/tools/prep_polyhaven.py` nach `game/assets/textures/polyhaven/` (Quelldateien 2K/4K nicht im Repo).
Alle: **CC0, keine Namensnennung nötig, Quelle Poly Haven** (polyhaven.com).

| Asset | Verwendung | Dateien im Spiel | Link | Lizenz |
|---|---|---|---|---|
| aerial_grass_rock (Textur, 2K-Quelle) | Gelände: Wiese, Feldrand, Weide, Pistengrund | gelaende_col_1k/2k, gelaende_nrm_1k (Ebene 0) | https://polyhaven.com/a/aerial_grass_rock | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| forest_ground_04 (Textur, 2K-Quelle) | Gelände: Waldboden (Nadelstreu, Moos) | gelaende_* (Ebene 1) | https://polyhaven.com/a/forest_ground_04 | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| leaves_forest_ground (Textur, 2K-Quelle) | Gelände: Waldboden (Laub), Hecken | gelaende_* (Ebene 2) | https://polyhaven.com/a/leaves_forest_ground | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| brown_mud_leaves_01 (Textur, 2K-Quelle) | Gelände: Ufer, Schlamm, Böschung, Flussbett | gelaende_* (Ebene 3) | https://polyhaven.com/a/brown_mud_leaves_01 | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| rocks_ground_02 (Textur, 2K-Quelle) | Gelände: Fels, Steilhang (triplanar) | gelaende_col_1k, gelaende_nrm_1k (Ebene 4) | https://polyhaven.com/a/rocks_ground_02 | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| coast_sand_rocks_02 (Textur, 2K-Quelle) | Gelände: Sand/Kies am Ufer | gelaende_col_1k, gelaende_nrm_1k (Ebene 5) | https://polyhaven.com/a/coast_sand_rocks_02 | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| dirt_floor (Textur, 2K-Quelle) | Gelände: offene Erde, Acker; Flugplatz: Rollwege, Abstellfläche, abgenutzte Grasbahnen | gelaende_* (Ebene 6) | https://polyhaven.com/a/dirt_floor | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| bark_platanus (Textur, 2K-Quelle) | Baumstämme (tree.gdshader) | rinde_col_1k, rinde_nrm_1k | https://polyhaven.com/a/bark_platanus | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| weathered_brown_planks (Textur, 2K-Quelle) | Hallen-Stirnwände und -Tore, Schuppen | bretter_col_1k, bretter_nrm_1k | https://polyhaven.com/a/weathered_brown_planks | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| wood_peeling_paint_weathered (Textur, 2K-Quelle) | Flugleitung (gestrichenes Holzhaus) | farbe_col_1k, farbe_nrm_1k | https://polyhaven.com/a/wood_peeling_paint_weathered | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| kloofendal_48d_partly_cloudy (HDRI, 4K-Quelle) | Standard-Himmel, Umgebungslicht, Sonnenrichtung | himmel_klar_2k.hdr | https://polyhaven.com/a/kloofendal_48d_partly_cloudy | CC0, keine Namensnennung nötig, Quelle Poly Haven |
| quarry_cloudy (HDRI, 4K-Quelle) | Himmel bei Bedeckung (Kaltfront) | himmel_bedeckt_2k.hdr | https://polyhaven.com/a/quarry_cloudy | CC0, keine Namensnennung nötig, Quelle Poly Haven |

## M3.14 Klänge (echte Aufnahmen)

Aufbereitet mit `game/tools/build_real_audio.py` nach `game/assets/audio/real/` (Ogg Vorbis, mono 32 kHz,
Atmo stereo; Roh-WAVs nicht im Repo). Schnittzeiten und Messwerte je Klang: `game/assets/audio/real/manifest.json`.
Freesound-Pakete von craigsmith (USC-Sammlung, Red/Gold Library, SSE): Lizenzangaben in den
`_readme_and_license.txt` der Pakete geprüft – alle 167 Dateien CC0. Paket-Seiten:
Vintage WWII Fighter Aircraft https://freesound.org/people/craigsmith/packs/24883/ ·
Vintage Aircraft Props https://freesound.org/people/craigsmith/packs/27154/ ·
Vintage Guns Machine https://freesound.org/people/craigsmith/packs/27453/ ·
SSE Vintage Bullets https://freesound.org/people/craigsmith/packs/37732/ ·
Vintage Explosions https://freesound.org/people/craigsmith/packs/27307/ ·
Vintage Trucks https://freesound.org/people/craigsmith/packs/27529/ ·
SSE Vintage Alarms https://freesound.org/people/craigsmith/packs/37713/ ·
Vintage Metal https://freesound.org/people/craigsmith/packs/27466/.
Hinweis zur USC-Sammlung (Restrisiko Studiorechte): docs/sound_quellen_recherche.md.
Die übrigen Klänge (Fahrwerk, Klappen, Aufsetzen, Notausstieg, Schritte, Pumpe, Schalter, Anlasser-Heulton, UI)
sowie der Rückfall für alle Klänge sind weiterhin eigene prozedurale Erzeugung (CC0, `game/assets/audio/LICENSES.md`).

| Aufnahme | Autor | Quelle | Lizenz | verwendet als |
|---|---|---|---|---|
| 675682__craigsmith__s28-15-old-style-fire-alarm-bell-hand-cranked | craigsmith | https://freesound.org/s/675682/ | CC0 1.0 | alarm_bell |
| 675691__craigsmith__s24-14-single-air-raid-siren | craigsmith | https://freesound.org/s/675691/ | CC0 1.0 | alarm_siren |
| 240108__klankbeeld__meadow-land-summer-ambience-nl-140603_0262 | klankbeeld | https://freesound.org/s/240108/ | CC BY 4.0 – **Namensnennung Pflicht** | ambient |
| 486292__craigsmith__r17-14-jingling-metal | craigsmith | https://freesound.org/s/486292/ | CC0 1.0 | belt |
| 486276__craigsmith__r04-50-metal-scraping | craigsmith | https://freesound.org/s/486276/ | CC0 1.0 | crash |
| 483276__craigsmith__r09-48-huge-explosion-with-wood-and-sand-debris | craigsmith | https://freesound.org/s/483276/ | CC0 1.0 | crash_impact |
| 486287__craigsmith__r16-35-metal-thump | craigsmith | https://freesound.org/s/486287/ | CC0 1.0 | crate_down_1, crate_down_2, crate_down_3 |
| 486277__craigsmith__r08-55-metal-clanks | craigsmith | https://freesound.org/s/486277/ | CC0 1.0 | crate_up_1, crate_up_2 |
| 437790__craigsmith__g04-23-wwii-fighter-starts-taxis-stops | craigsmith | https://freesound.org/s/437790/ | CC0 1.0 | engine_catch, engine_stop, engines/v12/low |
| 437776__craigsmith__g04-12-fighter-engine-pop-and-dive | craigsmith | https://freesound.org/s/437776/ | CC0 1.0 | engine_misfire |
| 479525__craigsmith__r02-40-prop-sputtering-engine | craigsmith | https://freesound.org/s/479525/ | CC0 1.0 | engine_starve |
| 437792__craigsmith__g04-25-wwii-fighter-revs-engine | craigsmith | https://freesound.org/s/437792/ | CC0 1.0 | engines/v12/full |
| 437771__craigsmith__g04-07-wwii-stuka-engine-drone | craigsmith | https://freesound.org/s/437771/ | CC0 1.0 | engines/v12/high |
| 437775__craigsmith__g04-11-wwii-fighters-engine-idle | craigsmith | https://freesound.org/s/437775/ | CC0 1.0 | engines/v12/idle |
| 437772__craigsmith__g04-08-fighter-engine-drone | craigsmith | https://freesound.org/s/437772/ | CC0 1.0 | engines/v12/mid |
| 486284__craigsmith__r16-31-metal-clank-and-ring | craigsmith | https://freesound.org/s/486284/ | CC0 1.0 | enter |
| 483294__craigsmith__r30-06-big-crisp-explosions | craigsmith | https://freesound.org/s/483294/ | CC0 1.0 | explosion_1, explosion_2 |
| 483281__craigsmith__r09-53-huge-explosion | craigsmith | https://freesound.org/s/483281/ | CC0 1.0 | explosion_3 |
| SSE Library: FIRE (archive.org, USC/Sunset Editorial) | USC Cinema / Sunset Editorial | https://archive.org/details/SSE_Library_FIRE | CC0 1.0 | fire |
| 488221__irolan__opening-and-closing-a-small-metal-hatch | irolan | https://freesound.org/s/488221/ | CC0 1.0 | hatch, hatch_open |
| 675944__craigsmith__s20-47-50-cal-browning-machine-gun-bullet-impacts | craigsmith | https://freesound.org/s/675944/ | CC0 1.0 | hit_metal_1, hit_metal_2, hit_metal_3 |
| 675951__craigsmith__s31-15-shooting-gallery-hitting-metal-targets | craigsmith | https://freesound.org/s/675951/ | CC0 1.0 | hit_metal_4, hit_metal_5 |
| 675945__craigsmith__s31-21-artillery-bullets-hitting-nearby-overhead | craigsmith | https://freesound.org/s/675945/ | CC0 1.0 | hit_wood_1, hit_wood_2, hit_wood_3 |
| 486042__craigsmith__r12-04-browning-machine-gun | craigsmith | https://freesound.org/s/486042/ | CC0 1.0 | mg_int, mg_loop |
| 486040__craigsmith__r11-49-machine-gun-with-reverb | craigsmith | https://freesound.org/s/486040/ | CC0 1.0 | mg_tail |
| 675953__craigsmith__s25-16-machine-gun-ricochets | craigsmith | https://freesound.org/s/675953/ | CC0 1.0 | ricochet_1, ricochet_2 |
| 675955__craigsmith__s20-02-rifle-ricochets | craigsmith | https://freesound.org/s/675955/ | CC0 1.0 | ricochet_3, ricochet_4 |
| 486288__craigsmith__r16-36-screwdriver-on-metal | craigsmith | https://freesound.org/s/486288/ | CC0 1.0 | tool |
| 487151__craigsmith__r03-29-large-truck-constant-engine | craigsmith | https://freesound.org/s/487151/ | CC0 1.0 | truck_drive |
| 487161__craigsmith__r19-48-old-large-truck-start-idle-out | craigsmith | https://freesound.org/s/487161/ | CC0 1.0 | truck_idle, truck_start |
| 675946__craigsmith__s20-40-bullets-flying-overhead-and-hitting-objects | craigsmith | https://freesound.org/s/675946/ | CC0 1.0 | whiz_1, whiz_2, whiz_3 |
| 136287__juskiddink__storm-wind | juskiddink | https://freesound.org/s/136287/ | CC BY 4.0 – **Namensnennung Pflicht** | wind |

Namensnennung (CC BY 4.0) für die zwei Dateien von klankbeeld und juskiddink: `docs/credits.md`, README, Build-Readme.

## Grafik G6 (Wolken-Prototyp): Sunshine Clouds 2

| Feld | Wert |
|---|---|
| Asset | Sunshine Clouds 2 (Godot-Addon, CompositorEffect für volumetrische Wolken), Version 2.7 (`plugin.cfg`) |
| Autor | David House („Bonkahe“) |
| Quelle | offizielles Repo https://github.com/Bonkahe/SunshineClouds2 (Asset Library: https://www.godotengine.org/asset-library/asset/4079), Stand `main` Commit `a73a80b08fb37b255f8f10d49debd71e5541bd70` (05.09.2026) |
| Lizenz | **MIT** (Datei `LICENSE` im Repo geprüft, beigelegt als `game/addons/SunshineClouds2/LICENSE`) |
| Im Projekt | `game/addons/SunshineClouds2/` ohne den Visual-Studio-Ordner `.vs` (Editor-Cache des Autors). Nicht übernommen: Demo-Projekt, `SunshineTest.exe/.pck`, `CloudsMask.exr`, `githubstuff/` |
| Download | 05.12.2026, vom PO freigegeben (Grafik-Schritt 1 + Wolken-Prototyp) |
| Eingriffe | keine Änderung am Addon-Code; eigene Ansteuerung in `game/world/sky/volumetric_clouds.gd` und `cloud_weather_map.gd` |

Lizenztext (MIT, unverändert):

```
MIT License

Copyright (c) 2025 David House

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

MIT verlangt, dass Copyright-Hinweis und Lizenztext jeder Kopie beiliegen: im Export über die Datei im
Addon-Ordner; zusätzlich in `docs/credits.md` (eingetragen). Im Export liegt die LICENSE-Datei im optionalen Paket `Flugkern_wolken.pck`.

## Grafik: High-Poly + LOD (01.01.2027)

Keine fremden Assets. Verfeinerung der vorhandenen Modelle und neue Teile (Cockpit, Kleinteile, Profilstollen)
entstehen mit eigenen Skripten (`art/scripts/mesh_refine.py`, `refine_aircraft.py`, `refine_props.py`) und zur
Laufzeit (`game/world/mesh_shapes.gd`) – eigenes Werk, Projektlizenz.

