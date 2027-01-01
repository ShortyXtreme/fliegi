# Grafik: Clear Coat + Oberflächen (PO-Wunsch 01.01.2027)

Branch `grafik-clearcoat`. Nur Darstellung; Physik, KI und Partie-Hash unverändert. Keine externen Assets, keine
neuen Bilddateien. Bauweise wie `grafik_normal_mapping.md`. Selbsttest Seed 1, 75 min: **3795061986** vorher und nachher;
fast-Lauf 829/829.

## 1. Klarlack

| Fläche | Klarlack |
|---|---|
| Flugzeuglack (`aircraft_skin.gdshaderinc`) | Rest 0,07; gewachste Flecken bis ≈ 0,3; Haubenumrandung und Rumpfoberseite vorn bis ≈ 0,8. Aus auf Staub, Ruß, Abplatzern, Kantenabrieb, Stoff, Schlamm, Brand, Einschüssen |
| Öl unter dem Motor, Öl-Läufer | glänzender Film (0,8–0,85) |
| Spinner / Propellerblätter | 0,6–0,85 / bis 0,22 |
| Kennzeichen (`M_Insignia`) | 0,28, Grundschicht 0,52 statt 0,6 |
| Fahrzeuge (`prop_weather.gdshader`, `coat_amount`) | Fahrzeug 0,45, Kleinteile 0,25, Holz und Gebäude 0; nur wo wenig Staub liegt. Scheinwerferglas 1,0 |
| Kraftstoffläufer am Tank, Öl auf Hallenplatte, Vorfeld, Betonboden | Nassfilm 0,75–0,9 |
| Lackiertes Blech (`NormalDetail`, Art `blech`) | 0,25, breit |
| Fensterglas (Gebäude), Lampenglas (Schlepper) | 1,0, Fenster mit Schmutzschleier |
| Haube/Frontscheibe (`glass.gdshader`) | eigener Shader: Fresnel, Schmutzschleier, feine Kratzer |
| Nasses Ufer, Schlamm, Pfützen (`terrain.gdshader`) | eigene Glanzlage „Wasserfilm“ in `light()` über dem rauen Grund, 60–220 m ausgeblendet |

## 2. Oberflächen-Detailpass (Flugzeug, teils Fahrzeuge)

- Blechfelder leicht verschieden in Ton und Glanz (Flugzeug: Raster der Stöße).
- Polierspuren/Mikro-Kratzer nur in der Rauheit: in Flugrichtung (Fläche, Rumpf), ringförmig (Spinner),
  quer zur Achse (Blätter), waagerecht (Fahrzeuge). Richtungswirkung über gestrecktes Rauschen statt
  Godot-`ANISOTROPY`.
- Staubschleier auf waagerechten Flächen, blasse Regenläufer, Öl-Läufer nach unten, Schlammfahne der Haupträder
  unter Fläche und Rumpf, Öl-Läufer am Fahrgestell der Wagen.
- Kantenabnutzung, Abgas, Mündungsschmauch und Materialübergänge bestehen aus früheren Paketen.

## 3. Gegen Glitzern

`rl_coat()` (`relief.gdshaderinc`) blendet den Klarlack auf stark gekrümmten Bildpunkten und ab ≈ 1–6 cm je Pixel
aus (Godots Klarlack hat ein enges Glanzlicht und nutzt die Netz-Normale). Kratzer blenden ab 4–16 mm je Pixel aus.
`StandardMaterial3D` (Kennzeichen, Blech, Fenster) hat diese Ausblendung nicht. **In Bewegung nicht geprüft.**

## 4. Einstellung und Leistung

An „Oberflächen-Relief“ gekoppelt (Niedrig aus, Mittel/Hoch an). Aus: Klarlack 0, Glas wie vorher (jetzt mit
eigenem Shader und ohne Schattenwurf des Glases). Die Shader-Varianten mit Klarlack bleiben auch dann übersetzt.

Schätzung 1080p, **nicht gemessen** (nur llvmpipe), Zusatz gegenüber vorher:

| Stufe | Zusatz GPU-Zeit | Bemerkung |
|---|---|---|
| Niedrig | ≈ 0–0,1 ms | Klarlack-Zweig rechnet mit 0 |
| Mittel, GTX 1660 | ≈ 0,2–0,5 ms; dicht am Flugzeug bis ≈ 0,8 ms | Klarlack je Licht, einige Rauschabfragen |
| Hoch, RTX 3070 | ≈ 0,1–0,3 ms | |

Speicher: eine Rauheitskarte 128² für die Fenster. `.pck`: nur Shader/Skripte.

## 5. Bilder

`docs/screens_grafik/coat_{vorher,nachher}_*.png`, 1280 × 720, OpenGL unter xvfb. Werkzeug
`tools/screenshot_coat.gd`; `pfuetze`: `tools/screenshot_g8.gd` Ansicht `frei` mit
`CAM="-6176,3931,3.2,-6190,3918,0,60" SHOT_VEG=1`, Stufe `hoch`.

Deutlich: Spinner, Rumpfoberseite im Glanzlicht, Haube, Kennzeichen, Fenster. **Kaum oder nicht sichtbar:** Lkw
(Seite im Schatten), Ölfleck in der Halle, Ufer/Pfütze (Blick nicht gegen die Sonne).

## 6. Offen

- **Fenster im Büro-Anbau** (`ui/workplaces/office_annex.gd`, Glas in `hall_props.gd`) nicht angefasst
  (Dateien gehören dem Büro-Agenten); dort wäre `ClearcoatDetail.apply()` je Glasmaterial nachzuziehen.
- Forward+/Vulkan nicht geprüft (Stärke des Klarlacks, Flimmern in Bewegung, Wasserfilm).
- `blend_premul_alpha` übersetzt unter OpenGL nicht, darum `blend_mix` beim Haubenglas.
- `tools/shader_check.gd` meldet Fehler nur im Protokoll („SHADER ERROR“ bzw. „compilation failed“), nicht per
  Exit-Code; Varianten, die erst in der Spielszene entstehen, erfasst es nicht.
