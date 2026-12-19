# Grafik-Schritt 2: Atmosphäre, Schatten, Wolkenschatten, Gelände-Shading

Stand: 19.12.2026 · Branch `grafik-g2` · Pakete G5, G3, G6, G7 aus `docs/recherche_grafik.md`
Vorgänger: `docs/grafik_schritt1.md` (G0/G1/G4 + SSAO), Wolken-Prototyp `docs/wolken_prototyp.md`.

## Kurzfassung

- **G5 Atmosphäre (alle Stufen gleich):** Ein einziges Atmosphärenmodell (Rayleigh + zwei Dunstschichten, Einfachstreuung,
  analytisch integriert) für Gelände, Außenring, Wasser, Bäume, Gras, Platzflächen **und** Himmel. Bläuliche Ferne,
  Dunst in Tälern, klare Luft über ≈ 1.500 m, Sonnenhof im Gegenlicht, Horizont und Land treffen sich ohne Streifen.
  Flugzeuge/Hallen/Fahrzeuge (StandardMaterial) bekommen Godots Nebel mit Dichte und Farbe aus demselben Modell.
- **G3 Schatten:** Hügelschatten, Horizont-AO und Geländenormalen werden für die feste Nachmittagssonne **einmal beim
  Laden auf der GPU vorberechnet** (keine Datei im Paket) und im Gelände-Shader gelesen (eigenes `light()`: dämpft nur
  das direkte Sonnenlicht). Schattenkaskaden **je Lage**: zu Fuß/Rollen 300 m (scharf), Tiefflug 1.100 m, Höhenflug 300 m
  (Mittel; stetig über die Höhe über Grund, zeitlich geglättet). Neue Einstellung „Schatten“ Niedrig/Mittel/Hoch.
- **G6 Wolkenschatten:** aus derselben deterministischen Wetterkarte (`CloudWeatherMap`, Seed + `Weather.time`) –
  bei „Einfach“ × der 2D-Wolkenschicht des Himmels (Schatten decken sich mit den sichtbaren Wolken). Die einfachen
  Wolken folgen jetzt ebenfalls der Wetterkarte (regionale Bedeckung) und ziehen deterministisch (vorher je Bild aufsummiert).
- **G7 Gelände-Shading:** Hex-Tiling (Mikkelsen 2022) der Bodentexturen – das Schachbrett in Wiesen ist weg (Bild unten),
  dazu Makro-Variation (Flecken 60–250 m), Glanz in der Ferne aus (der weißliche „Wasser/Schnee“-Streifen am Horizont
  kam von der Fresnel-Spiegelung des Himmels auf rauem Boden).
- **F8-Bericht:** neue Zeile „Atmosphäre/Schatten wirksam“ (Dunst 2/10 km auf Kamerahöhe, Godot-Nebel, Hügelschatten,
  Schattenstufe/-reichweite, Wolkenschatten, Hex-Tiling).
- **Grenze der Prüfung:** Hier läuft nur OpenGL (Compatibility) unter xvfb. Atmosphäre, vorberechnete Schatten, Wolkenschatten
  und Hex-Tiling sind eigene Shader-Logik und **im Bild belegt**. Schattenkaskaden, Soft-Filter, Atlasgröße, SSAO, FSR2 und
  volumetrische Wolken wirken nur unter Vulkan und sind **nicht** im Bild. Alle ms-Werte sind Schätzungen.

## G5 – Atmosphäre und Luftperspektive

Code: `game/world/sky/atmosphere.gdshaderinc` (Shader), `game/world/sky/atmosphere.gd` (Werte, CPU-Spiegel, Godot-Nebel),
angewendet je Bild in `TerrainWorld._update_atmosphere`. Globale Uniforms `atmo_*` (`project.godot`).

| Größe | Wert | Wirkung |
|---|---|---|
| Rayleigh β (0 m) | 5,8 / 13,5 / 33,1 · 10⁻⁶ /m, Skalenhöhe 8 km | blau ≈ 6 × rot: Hügelketten hintereinander werden heller und blauer |
| Dunst (Mie) | 2,6 · 10⁻⁵ /m, Skalenhöhe 1,4 km (bedeckt 4,6 · 10⁻⁵) | grauer Dunst, dünnt nach oben aus |
| Talnebel (Mie) | 3,5 · 10⁻⁵ /m, Skalenhöhe 350 m (bedeckt 6,0 · 10⁻⁵) | Täler dunstiger als Kämme |
| Vorwärtsstreuung | Henyey-Greenstein g = 0,65 (bedeckt 0,4) | Sonnenhof, Gegenlicht heller, mit der Sonne im Rücken klarer |
| Licht der Streuung | Sonne × 0,2 (Mie) / × 0,15 (Rayleigh) + Himmelslicht (0,33; 0,41; 0,55) | Horizontfarbe ≈ bisherige Himmelsfarbe am Horizont |

Gemessen am Modell (CPU-Spiegel, Test `test_atmosphere_model`):

| Strecke | bis M4.1 (Godot-Nebel 7 · 10⁻⁵) | jetzt |
|---|---|---|
| 2 km waagerecht am Boden | 13 % | **11 %** |
| 2 km / 3 km waagerecht auf 1.200 m | 13 % / 19 % | **5 % / 7 %** |
| 10 km am Boden | 50 % | 45 % |
| 60 km am Boden (Kartenrand + Ring) | 98 % | 96 % |
| Extinktion auf 1.800 m im Verhältnis zu 150 m | 1,0 (höhenunabhängig) | **0,31** |

- **Lesbarkeit (War Thunder):** Gegner in Kampfentfernung bekommen weniger Dunst als bisher, das Gelände **hinter** ihnen
  wird mit der Entfernung heller und blauer → dunkle Flugzeuge heben sich ab. Godots Nebel für Flugzeuge nimmt die
  mittlere Dichte eines schrägen 4-km-Blicks zum Boden (am Boden 5,6 · 10⁻⁵, auf 3.200 m 2,1 · 10⁻⁵ /m).
- **Ein Modell:** Der Himmel rechnet den Dunst über dem Horizont, die fernen Wolken und das Land unter dem Horizont mit
  derselben Funktion (`atmo_scatter`). Unter dem Horizont setzt sich das Land bis 400 km fort: Blicke knapp unter den
  Horizont tauchen aus der Höhe in die Dunstschicht ein (vorher dunkles Band aus 3.000 m). Kartenrand/Ring bis 60 km
  laufen weich in den Dunst.
- **Gleich in allen Stufen** (Dunst darf im Mehrspieler kein abschaltbarer Vorteil sein).
- **Volumetrischer Nebel (Recherche: nur Hoch, am Platz) nicht eingebaut:** Materialien mit eigenem `FOG` (Gelände,
  Vegetation) bekommen in Godot keinen volumetrischen Nebel – er läge nur auf Flugzeugen/Hallen und würde sich vom Boden
  abheben. Mit fester Nachmittagssonne gibt es auch keinen Morgendunst. Kosten wären ≈ 1 ms gewesen.

## G3 – Schatten

**Vorberechnete Geländeschatten** (`game/world/terrain/terrain_bake.gd|.gdshader`): ein `SubViewport` 2049² (ein Pixel je
Höhenpunkt, RGBA8 ≈ 16 MB VRAM) wird **einmal** gezeichnet: R = Sonnen-Sichtbarkeit (Marsch zur Sonne bis ≈ 0,9 km,
Halbschatten ≈ 2°), G = Himmels-Sichtbarkeit (Horizont-AO aus 8 Richtungen bis ≈ 1 km, relativ zur Hangebene),
B/A = Normale. Der Gelände-Shader liest es mit einer Abfrage; `light()` (Lambert + GGX wie Godots Standard) dämpft nur
das direkte Licht, `AO` (quadratisch) nur das Himmelslicht. Die volle Normale gilt bis 1,5–3 km, danach die LOD-Normale
(ohne Mip-Stufen würde das feine Rauschen der Höhenkarte das Relief in der Ferne verflachen – im ersten Versuch sichtbar).
Befund im Bake-Bild: Bei 48° Sonnenhöhe und Hügeln bis ≈ 300 m gibt es **kaum Schlagschatten** (nur einzelne Steilstellen);
das Relief tragen vor allem Horizont-AO (Täler, Hangfüße, Bachrinnen bis ≈ 20 % dunkler) und die Normalen.
Abschaltbar für Vergleiche: Umgebung `BAKE=0`.

**Kaskaden je Lage** (`GraphicsQuality.shadow_distance/shadow_splits/apply_sun_shadows`, `TerrainWorld._update_shadows`):

| Höhe über Grund | Niedrig | Mittel | Hoch | Aufteilung |
|---|---|---|---|---|
| zu Fuß/Rollen (≤ 12 m) | 200 m | **300 m** | 350 m | 6/18/45 % (Mittel: 18/54/135/300 m) |
| Tiefflug (≈ 120–450 m) | 700 m | **1.100 m** | 1.400 m | 10/25/55 % |
| Höhenflug (≥ 1.100 m) | 200 m | **300 m** | 400 m | 10/25/55 % |
| Kaskaden / Atlas / Filter | 2 / 2048 / hart | 4 / 2048 / weich niedrig | 4 / 4096 / weich mittel | |

Bis M4.1 fest 800 m, 4 Kaskaden, Atlas 4096. Am Boden ist die erste Kaskade jetzt ≈ 3 × dichter (Räder, Füße, Kisten –
zusammen mit SSAO aus Schritt 1 die Kontaktschatten). Übergänge stetig über die Höhe, zeitlich geglättet (≈ 1 s), gesetzt erst
bei > 4 % Änderung. **Nicht im Bild prüfbar** (Compatibility ignoriert Teile der Kaskaden-Einstellung) → Prüfpunkt Tester.

**Kontaktschatten-Decals** (G2, Niedrig ohne SSAO) **nicht gebaut:** Decals gibt es im Compatibility-Renderer nicht (nicht
prüfbar), und am Boden liefern jetzt die 300-m-Kaskaden plus SSAO den Kontakt. Offen für G2.

## G6 – Wolkenschatten

Code: `game/world/sky/cloud_shadow.gdshaderinc`, Anbindung `TerrainWorld._setup_cloud_shadow/_update_cloud_shadow`.

- Punkt entlang der Sonne auf die Wolkenschicht projiziert (Mitte 2.150 m), dort **dieselbe Dichte wie im Himmels-Shader**:
  Wetterkarte (`CloudWeatherMap`, regionale Bedeckung ± 0,125) × 2D-Schicht (drei Rauschoktaven, Zug `sky_cloud_ofs`).
  Der Wolkenzug ist jetzt `CloudWeatherMap.drift(Weather.time)` – gleich auf allen Rechnern und gleich für Himmel,
  Schatten und volumetrische Wolken.
- Wirkt auf Gelände (über `light()`, nur Sonnenlicht, Stärke 0,85), Gras, Bäume, Platzflächen, Erdwälle (über die Albedo,
  angenähert). **Nicht** auf StandardMaterial-Objekte (Flugzeuge, Hallen, Pistenmarkierung): Godots Richtungslicht kennt
  keine Lichtmaske. Bei „Volumetrisch“ folgen die Schatten den Wolkenfeldern der Karte, die Einzelwolke formt dort das
  3D-Rauschen des Plugins (auf der CPU unbekannt) → Schatten und Einzelwolke decken sich nur ungefähr.
- Alle Stufen an (≈ 0,1–0,2 ms). Test: dieselbe Abbildung wie `CloudWeatherMap.density_at`.
- **Wetter-Voreinstellungen in der Lobby nicht gebaut:** Die Bedeckung hängt an `Weather` (auch Wind und Flugphysik) und
  die Lobby an den Partie-Einstellungen (M4, anderer Agent) – nicht „klein“. Vorschlag: `Weather.preset` (Streu-Cumulus,
  aufgelockert, bedeckt, Front) setzt Grundbedeckung und Einfluss der Wetterkarte; Grafikseite ist vorbereitet
  (`cloud_shadow.y`, `cloud_map.w`, `TerrainWorld.cloud_cover_override`).

## G7 – Gelände-Shading

- **Hex-Tiling** in `ground_detail.gdshaderinc` (`gd_hex_sample`): drei Abfragen je Maßstab, jede Hex-Zelle (1,6 Kacheln)
  mit eigener Drehung um ihre Ecke und eigenem Versatz, Übergänge nach Gewicht⁵ und Texturhöhe. Drehpunkt in
  Kachel-Koordinaten gerechnet → nahtlos über die 2,5-km-Geländekacheln und genau auch 20 km vom Kartenmittelpunkt.
  Mittel: Maßstab B (sichtbar aus 100 m–1,4 km), Hoch: A und B, Niedrig: prozedurale Kacheln wie bisher.
- **Makro-Variation:** Strukturstärke und Wiesenhelligkeit fleckenweise (60–250 m) verschieden.
- **Ruhigere Ferne:** kein Glanz ab 1,5–6 km (Außenring ganz ohne); LOD-Normalen in der Ferne (s. G3).

## Leistungskosten je Stufe (Schätzung, nicht gemessen)

GPU-Zeit je Bild, 1080p, gegenüber Grafik-Schritt 1. RTX 3070 ≈ 2,5–3 × GTX 1660. Mittel rechnet 3D in 77 % (FSR2).

| Posten | GTX 1660 Mittel | RTX 3070 Hoch | Herleitung |
|---|---|---|---|
| G5 Atmosphäre im Gelände/Vegetation (≈ 40 ALU, 3 exp je Pixel) | +0,05–0,15 | +0,03–0,08 | ersetzt Godots Nebel-Rechnung zum Teil |
| G5 Himmel (3 Atmosphären-Auswertungen, 1 Kartenabfrage je Wolkenschritt, halbe Auflösung) | +0,1–0,3 | +0,05–0,15 | 28–64 Schritte |
| G3 Bake beim Laden (2049² × ≈ 165 Abfragen, einmal) | 20–60 ms einmalig | 8–25 ms einmalig | hinter dem Ladebild |
| G3 Gelände: 1 Abfrage + eigenes `light()` | ≈ +0,05 | ≈ +0,02 | gleich teuer wie Godots Licht |
| G3 Kaskaden | **−0,2 … +0,3** | +0,2–0,5 | Mittel: Atlas 2048 statt 4096 spart, Tiefflug 1.100 m kostet (mehr Bäume im Schatten); Hoch: Filter mittel, 1.400 m |
| G6 Wolkenschatten (4 Abfragen je Pixel) | +0,1–0,2 | +0,05–0,1 | Gelände, Gras, Bäume, Flächen |
| G7 Hex-Tiling (B: 2 → 6 Abfragen je Ebene bis 1,4 km; Hoch auch A) | +0,3–0,6 | +0,2–0,4 | ≈ 40 % der Pixel, 1–2 Ebenen |
| **Summe** | **≈ +0,4 … +1,5 ms** | **≈ +0,6 … +1,3 ms** | |

| Stufe | Summe gegenüber Schritt 1 | Einordnung |
|---|---|---|
| Niedrig | ≈ −0,3 … +0,3 ms (2 Kaskaden, Atlas 2048, hart; kein Hex-Tiling) | schwache Karten |
| Mittel | ≈ +0,4 … +1,5 ms | GTX 1660: Schritt 1 geschätzt 8–12 ms → **≈ 9–13,5 ms ≈ 75–110 fps**, Ziel ≥ 60 fps hält (mit volumetrischen Wolken Mittel +2,5–4 ms → ≈ 60–85 fps) |
| Hoch | ≈ +0,6 … +1,3 ms | RTX 3070: gemessen 92–118 fps (8,5–10,9 ms, am Boden, Hoch + volumetrisch) → **≈ 84–110 fps** |

Konstanten der Schätzung: `GraphicsQuality.COST_ESTIMATE` (Schritt 1) bzw. diese Tabelle. **Messauftrag an den Tester:** F8
„Bildrate“ an denselben Stellen (zu Fuß am Platz, 300 m, 1.500 m, 3.000 m, Luftkampf) je Stufe; die Zeile
„Atmosphäre/Schatten wirksam“ zeigt, was aktiv war. Vergleich ohne Hügelschatten: Startparameter-Umgebung `BAKE=0`.

## Vorher/Nachher-Bilder

`docs/screens_grafik/`: `g2_vorher_*` = Stand M4.1 (Grafik-Schritt 1), `g2_nachher_*` = Stufe Mittel, jeweils
`zu_fuss`, `hoehe_300`, `hoehe_1500`, `hoehe_3000`, `luftkampf` (Gegner 120 m, Zielzoom), `luftkampf_fern` (800 m),
`luftkampf_2km` (2 km, Lesbarkeit im Dunst). Erzeugt mit `game/tools/screenshot_grafik.gd` (Compatibility-Renderer,
`SHOT_FRAMES=30`). Dazu Abstimmbilder mit `game/tools/screenshot_atmo.gd` (nur Gelände/Himmel, ≈ 3 × schneller):
`g2_hex_vorher_nachher.png` (Wiesen aus 300 m: oben zwei Maßstäbe, unten Hex-Tiling), `g2_bake_aus_an.png`
(1.500 m, oben `BAKE=0`, unten vorberechnet: **im OpenGL-Bild praktisch gleich**, mittlere Abweichung 0,05 Grauwerte –
unter Compatibility liefert der Himmel kein Umgebungslicht (siehe Schritt 1), der Horizont-AO hat dort nichts zu dämpfen,
und Schlagschatten gibt es bei 48° kaum; ob AO auf Vulkan sichtbar trägt, ist Prüfpunkt beim Tester),
`g2_bake_karte.png` (Bake: Rosa = Horizont-AO, Grün = Hügelschatten), `g2_wolkenschatten_diff.png` (Unterschied
Bedeckung 0,22 → 0,45 aus 3.000 m: dunkle Flecken = zusätzliche Wolkenschatten).

## Neue und geänderte Dateien

- neu: `world/sky/atmosphere.gd`, `atmosphere.gdshaderinc`, `cloud_shadow.gdshaderinc`, `world/terrain/terrain_bake.gd|.gdshader`,
  `tools/screenshot_atmo.gd`, `tools/shader_check.gd` (übersetzt alle Welt-Shader im echten Renderer, ≈ 10 s),
  `tests/suites/world/test_grafik_schritt2.gd` (7 Tests)
- geändert: `terrain.gdshader` (Bake, `light()`, Wolkenschatten, Glanz fern, Makro), `ground_detail.gdshaderinc` (Hex-Tiling),
  `sky_hdri.gdshader` (Atmosphäre, Wetterkarte), `terrain_far/water/tree/grass/berm/wood/ground_decal` (Atmosphäre,
  Wolkenschatten), `terrain_world.gd`, `graphics_quality.gd` (Schatten), `ground_textures.gd`, `game_settings.gd`
  („Schatten“), `feedback_report.gd`, `project.godot` (globale Uniforms), `tools/screenshot_grafik.gd` (3.000 m, 2 km, `SHOT_FRAMES`)
- Tests angepasst: `test_sky_shaders` (Himmel unter dem Horizont = gleiches Modell, Dunst bei 60 km aus dem Modell, Glanz),
  `test_ground_lines` (Schattenreichweite je Lage statt fest 800 m)

## Offen

- Vulkan-Prüfung beim Tester: Kaskaden-Übergänge beim Steigen/Sinken (kein Springen?), Soft-Filter, Leistung je Stufe,
  Wolkenschatten mit „Volumetrisch“, Farbe der volumetrischen Wolken im neuen Dunst (`sampled_environment_fog_color`).
- Wolkenschatten auf Flugzeugen/Hallen (bräuchte eigene Shader oder Licht-Maske), Wasser ohne Wolkenschatten.
- Kontaktschatten-Decals für Niedrig (G2), Wetter-Voreinstellungen (siehe G6).
- `fast`: `economy/test_perf_75min` (Zeitmessung, 1,07–1,14 s statt < 1 s) ist auf diesem Rechner auch auf dem
  unveränderten Stand M4.1 rot (Last durch parallel laufende Agenten); Wirtschaftscode ist unberührt.
