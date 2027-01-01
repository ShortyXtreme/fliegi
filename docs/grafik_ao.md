# Grafik: Ambient Occlusion (PO-Wunsch 01.01.2027)

Branch `grafik-ao`. Nur Darstellung; Physik, KI und Partie-Hash unverändert. Keine externen Assets, keine neuen
Bilddateien. Bauweise wie `grafik_normal_mapping.md`.

## 1. Bestandsaufnahme (Stand vorher)

| Baustein | vorher |
|---|---|
| SSAO | vorhanden: Aus/Niedrig/Hoch, Radius 1,1, nur Umgebungslicht, Ausblendung 60–350 m (`graphics_quality.gd`) |
| SSIL | nicht vorhanden |
| Gelände | Horizont-AO vorberechnet (`TerrainBake`, Täler/Hangfüße) |
| Flugzeug, Fahrzeuge | AO aus dem Bake (ORM-Rotkanal); Flugzeug zusätzlich in den Panel-Linien |
| Prozedurale Flächen, Requisiten, Reifen, Gras | keine Material-AO (Gras nur dunklere Grundfarbe unten) |
| Bäume | Selbstverschattung der Krone in den Vertexfarben |
| Kontakt-/Bodenschatten | keine, nur Sonnenschatten (im Schatten „schweben“ Dinge) |
| Halle/Anbau | `ReflectionProbe` „innen“ mit warmem Umgebungslicht, Lampen ohne Schatten, keine Eckenschatten |

## 2. Jetzt

**a) Bildschirm-AO (nur Forward+).** Mittel: halbe Auflösung, Qualität niedrig, Radius 0,9 m, Stärke 1,6. Hoch:
volle Auflösung, Qualität mittel, Radius 1,3 m, Stärke 1,8. Draußen wirkt SSAO nur aufs Umgebungslicht. In Halle
und Anbau (`AoInterior`, Überblendung 0,6 s) zusätzlich zu 25 % aufs Lampenlicht, auf „Hoch“ dazu SSIL (halbe
Auflösung). Der Compatibility-Renderer läuft ohne SSAO/SSIL.

**b) Material-AO (Mittel/Hoch).** Uniform `cavity`: Flugzeug (Stöße, Flügelwurzel, Rumpfanschluss, Radmulden,
Beinansatz), Fahrzeuge (Blechstöße, Bretterfugen, Profil, Felge, Unterseiten/Radkästen, Fuß am Boden), Halle
(Plattenfugen, Dachraum), Bauflächen (Wellblechtäler, Ziegel-, Beton- und Dachziegelfugen, Wandfuß, Traufe),
Reifen, Requisiten (erzeugte AO-Karten, sechs Stück 256²), Stammfuß, Graswurzel, Waldboden unter Kronen.
Die Feinheiten aus den Fugen hängen teils am „Oberflächen-Relief“.

**c) Kontaktschatten** (`contact_shadow.gd`/`.gdshader`, durchsichtige Flächen, ohne Tiefenpuffer): Flugzeug (je Rad,
Rumpf, Flügel; folgt der Maschine, in der Luft aus), Wagen und Schlepper (samt Rädern), Bodenpersonal, Fässer,
Kisten, Reifenstapel, Bänke, Möbel im Anbau, nahe Bäume (Stammfuß), Sockel von Halle, Schuppen, Wirtschafts-
gebäuden, Tanklager und Bunker. Ausblendung 60–150 m. Flecken
fahrbarer Dinge liegen 8 cm über dem Fußpunkt, damit Hallenboden und Vorfeld sie nicht verdecken.

**d) Innenräume:** Streifen in den Raumkanten des Anbaus (Boden, Decke, senkrechte Ecken, Balken) und in der Halle
(Sockel, Torpfeiler, Bogenkante an den Stirnwänden). **LightmapGI verworfen:** Halle und Anbau entstehen zur
Laufzeit aus Code; Lightmaps werden im Editor an fertigen Szenen gebacken.

**Keine doppelte Abdunklung:** Godot 4.7 rechnet `ao = min(Material-AO, SSAO)` (im Szenen-Shader der
Programmdatei nachgesehen). Die Kontaktflächen werden bei aktivem SSAO auf 80 % gedämpft.
Schattenflächen zählen nicht zu den Modellmaßen (`GroundNav.model_aabb`), damit Wegsuche und Kollision mit und
ohne Bildschirm gleich bleiben.

## 3. Einstellung und Leistung

Grafik → „Umgebungsverdeckung“ Aus/Mittel/Hoch (gespeicherte Werte `aus`/`niedrig`/`hoch` wie bisher).
Voreinstellung Niedrig → Aus, Mittel → Mittel, Hoch → Hoch. „Aus“ schaltet SSAO, SSIL, Material-AO und
Kontaktschatten ab.

Schätzung 1080p, **nicht gemessen** (hier nur llvmpipe/OpenGL); Zusatz gegenüber vorher:

| Stufe | SSAO gesamt | Zusatz dieses Pakets | Bemerkung |
|---|---|---|---|
| Niedrig (Aus) | 0 | ≈ 0 ms | Flächen fallen auf einen Punkt zusammen |
| Mittel, GTX 1660 | ≈ 0,5–1,2 ms (war schon an) | ≈ 0,1–0,4 ms | Material-AO praktisch frei; Flächen kosten Überzeichnung nah |
| Hoch, RTX 3070 | ≈ 0,6–1,2 ms | ≈ 0,1–0,3 ms draußen, innen mit SSIL + ≈ 0,6–1,5 ms | |

Speicher: sechs AO-Karten ≈ 0,5 MB VRAM. `.pck`: nur Shader/Skripte.

## 4. Bilder

`docs/screens_grafik/ao_{vorher,nachher}_*.png`, 1280 × 720, OpenGL unter xvfb (`tools/screenshot_ao.gd`;
`waldrand`, `boden_gras` mit `tools/screenshot_g8.gd`). **Ohne SSAO/SSIL** – sie zeigen nur Material-AO und
Kontaktschatten. Deutlich: Räder des Flugzeugs, Schlepper, Requisiten in der Halle. **Kaum sichtbar:** Anbau
(sehr dunkel), Waldrand und Gras, Tankwagen im eigenen Sonnenschatten.

## 5. Offen

- Forward+/Vulkan nicht geprüft: SSAO-/SSIL-Werte, Halos, Flimmern in Bewegung, Wechsel beim Betreten der Halle
  (SSIL wird erst innen eingeschaltet; ein kurzer Ruckler beim ersten Mal ist möglich).
- Bäume auf steilen Hängen: der flache Fleck am Stamm kann einseitig im Boden verschwinden.
- Die Figur am Schlepper und die sitzenden Figuren haben keinen eigenen Fleck.
