# Grafik: Roughness (PO-Wunsch 01.01.2027)

Branch `grafik-rough`. Nur Darstellung; Physik, KI und Partie-Hash unverändert. Keine externen Assets, keine
neuen Bilddateien. Bauweise wie `grafik_normal_mapping.md`.

## 1. Bestandsaufnahme (vorher → jetzt)

| Material | vorher | jetzt (mit „Oberflächen-Relief“) |
|---|---|---|
| Flugzeughaut `aircraft_skin.gdshaderinc` | Bake (Median 0,53–0,60) mit leichtem Rauschen; Metall-Kanal durchweg 0 außer Kleinteile; Öl 0,2, Ruß 0,82, Stoff 0,86, Abplatzer 0,34 | matt bis seidenmatt (0,34–0,8), speckig abgegriffene Kanten, Grundierung matt, blanke Stellen 0,22–0,46 metallisch, Schmutz in Stößen matt, Nietköpfe glänzend, Abgas am Stutzen ölig / hinten rußig-matt, Stoff 0,8–0,96, Reifen matt, blankes Fahrwerk glatt; Einschüsse/Brand wie bisher |
| Cockpitglas `M_Glass` | 0,05 | unverändert (schon glatt) |
| Fahrzeuge `prop_weather.gdshader` | Bake (Median 0,6) | Lack unter Staubfilm 0,34–0,86, blankes Metall 0,26–0,46, Abplatzer 0,3, Gummi 0,92, Lauffläche blanker, Kraftstoffläufer am Tank 0,16, Scheinwerferglas 0,22; Rost/Schlamm/Staub matt |
| Hallendach (`roof`, Bake) | Bake | verzinktes Wellblech: je Blech 0,3–0,65, leicht metallisch; Rost matt |
| Hallenboden (`frame`) | Bake ≈ 0,93 | Beton 0,9–0,97, Fahrspuren zu den Stellplätzen 0,64–0,8, Ölflecken 0,22–0,34 und dunkel |
| Hallenvorfeld | `StandardMaterial3D` 0,95 | neuer Shader `apron.gdshader`: Fahrspuren, Ölflecken, Poren |
| Bauflächen `surface.gdshader` | Wellblech 0,55/0,92, sonst 0,9, Dach 0,82 | Blech je Tafel verschieden, Ziegel/Mörtel, Putz, Beton, Dachziegel ortsabhängig; Betonboden-Öl 0,18 |
| Fensterglas (`BuildingMesh`) | 0,2 | 0,08 (immer, kostet nichts) |
| Blanker Stahl am Schlepper | 0,4 | 0,28 (immer) |
| Requisiten (`StandardMaterial3D` über `normal_detail.gd`) | konstant | erzeugte Rauheitskarten je Art (Blech, Beton, Putz, Pappe, Tränenblech, Bretter); Mittelwert = alter Wert |
| Schlepper-Reifen `tyre.gdshader` | 0,88 | Lauffläche 0,72, Rillen 0,98, Flanke 0,9 |
| Gelände `terrain.gdshader` | Textur bzw. 0,95; Nässe 0,35 | Wiese/Acker mindestens 0,88; im Uferschlamm nah kleine Pfützen (0,1, eben, dunkler) |
| Wasser `water.gdshader` | 0,05 nah, 0,2 fern | nur geprüft, nicht geändert (nah glatt, fern ruhiger – passt) |
| Holzwände `wood.gdshader` | Textur-Rauheit | unverändert |
| Lagetisch, Figuren, Bäume, Gras, Fallschirm, Wrack-Teile | eigene Werte | nicht angefasst |

## 2. Gegen Glitzern

- `rl_spec_aa()` (`relief.gdshaderinc`): geometrische Rauheit aus der Änderung der Normale je Bildpunkt
  (Kaplanyan/Tokuyoshi, nach dem Relief angewandt) und eine Mindestrauheit, die mit der Pixelgröße bis 0,32 steigt.
- Rauheitskarten haben Mipmaps; in der Ferne bleibt der Mittelwert. Pfützen blenden zwischen 60 und 220 m aus.
- Einen Toksvig-Faktor aus der Bake-Normal-Map gibt es nicht (`hint_normal` verliert die Länge).
- **In Bewegung nicht geprüft** (nur Standbilder), ebenso nicht Forward+/Vulkan.

## 3. Einstellung und Leistung

An die Einstellung „Oberflächen-Relief“ gekoppelt (Niedrig aus, Mittel/Hoch an; Texturqualität Niedrig immer aus).
Aus = günstige Variante: die bisherigen Werte (Bake bzw. konstant). Ausnahmen, die immer gelten und nichts
nennenswert kosten: Fensterglas, blanker Stahl, dunkle Flecken/Fahrspuren auf dem Vorfeld.

Schätzung 1080p, **nicht gemessen** (nur llvmpipe), Zusatz zum Relief:

| Stufe | Zusatz GPU-Zeit | Bemerkung |
|---|---|---|
| Niedrig | ≈ 0 ms (Vorfeld ≤ 0,1 ms) | Glanz aus |
| Mittel, GTX 1660 | ≈ 0,1–0,3 ms; Halle/dicht am Flugzeug bis ≈ 0,5 ms | wenige Rauschabfragen je betroffenem Bildpunkt |
| Hoch, RTX 3070 | ≈ 0,05–0,2 ms | |

Speicher: sechs Rauheitskarten 256² (L8, Mipmaps) ≈ 0,5 MB VRAM. `.pck`: nur Shader/Skripte.

## 4. Bilder

`docs/screens_grafik/rough_{vorher,nachher}_*.png`, 1280 × 720, OpenGL unter xvfb. Werkzeuge:
`tools/screenshot_rough.gd` (gegenlicht, reflex, halleoel, vorfeld, lkw, tankwagen, schlepper) und
`tools/screenshot_g8.gd` (fluss, bach_bruecke; `ufer` = Ansicht `frei` mit
`CAM="-6188,3912,5,-6206,3896,0,60"`, `SHOT_VEG=1`). „Vorher“ = Stand main (`3b3b213`).

Deutlich sichtbar: Halle, Vorfeld, Flugzeug im Gegenlicht, Pfützen am Bach. **Kaum sichtbar:** Lkw und
Tankwagen; der Fluss aus 30 m ist unverändert.
