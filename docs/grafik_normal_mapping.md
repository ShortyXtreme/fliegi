# Grafik: Normal Mapping (PO-Wunsch 01.01.2027)

Branch `grafik-normal`. Nur Darstellung; Physik, KI und Partie-Hash unverändert. Keine externen Assets.

## 1. Bestandsaufnahme (Stand M4.11)

| Material | vorher | jetzt zusätzlich |
|---|---|---|
| Flugzeughaut `aircraft_skin.gdshaderinc` | Bake-Normal-Map; Panel-Linien, Rippenbänder, Nieten (nur Hoch) als Höhe | Blechfelder leicht gewölbt, Nietköpfe schon ab Mittel, tiefere Stöße und Rippen, **Beulen an den Einschusslöchern** |
| Fahrzeuge `prop_weather.gdshader` | Bake-Normal-Map, praktisch flach (unter 2 % der Texel mit Neigung) | Blechstöße und Nietreihen, Schweißraupen am Tank, Bretterfugen und Maserung an der Pritsche, Reifenprofil, Felge mit Bolzen |
| Hallengerippe samt sichtbarer Bodenplatte (`frame`) | Bake-Normal-Map (Boden glatt) | Plattenfugen, Poren, Risse, Unebenheit |
| Bauflächen `surface.gdshader` | Wellen, Ziegelfugen, Betonfugen | Nagelköpfe und Überlappung (Wellblech), schiefe Ziegel, Poren und Schalbretter (Beton), **neu: Putz und Ziegeldach** |
| Schlepper, Hallen-Requisiten, Vorfeld (`StandardMaterial3D`) | flach | erzeugte Normal-Maps (`normal_detail.gd`): Blech, Beton, Putz, Dachpappe, Tränenblech, Bretter; Reifenprofil (`tyre.gdshader`) |
| Holz an Gebäuden (`BuildingMesh`) | flach | Bretter-Normal-Map |
| Holzwände `wood.gdshader`, Requisiten-Holz `HallProps.wood` | Normal-Map (Poly Haven) | unverändert |
| Gelände `terrain.gdshader`, Platzflächen | Normal-Maps der Bodentexturen, Bodenwellen | **Ackerfurchen und Saatreihen** als Relief (gleiche Phase wie die dunklen Linien) |
| Wasser `water.gdshader` | eigene Wellen-Normalen | nur geprüft, nicht geändert |
| Lagetisch `planning_table_3d.gd`, Figuren, Bäume | eigene Lösung | nicht angefasst |

## 2. Technik

- **Shader:** Höhe in Metern, Normale aus Bildschirm-Ableitungen (`bump()`/`rl_bump()`). Braucht weder Tangenten
  noch UVs, deshalb gibt es keine Nahtstreifen. Jede Lage blendet mit der Pixelgröße aus (`rl_fade`).
- **Requisiten:** Normal-Maps 256², einmalig zur Laufzeit erzeugt, mit Mipmaps, Godot/OpenGL-Konvention
  (Grün nach oben, Test `test_normal_orientation`), triplanar im Objektraum.
- **Mesh-Tangenten:** Die GLB-Modelle mit Bake bringen Tangenten mit (alle Primitive geprüft). Die prozeduralen
  Netze (`BuildingMesh`) brauchen mit den beiden Verfahren oben keine.

## 3. Einstellung und Leistung

Grafik → „Oberflächen-Relief“ (An/Aus). Voreinstellung: Niedrig aus, Mittel und Hoch an. Bei Texturqualität
Niedrig immer aus.

Schätzung für 1080p, **nicht gemessen** (nur llvmpipe verfügbar); mit F8 „Bildrate“ nachmessen:

| Stufe | Zusatz GPU-Zeit | Bemerkung |
|---|---|---|
| Niedrig (beliebige Karte) | ≈ 0 ms | Relief aus (ein Uniform-Vergleich) |
| Mittel, GTX 1660 | ≈ 0,2–0,6 ms; in der Halle oder dicht an Flugzeug/Gebäude bis ≈ 1 ms | Kosten nur auf den betroffenen Bildpunkten |
| Hoch, RTX 3070 | ≈ 0,1–0,4 ms | |

Speicher: sechs Normal-Maps 256² ≈ 1,5 MB VRAM, beim ersten Gebrauch einmal berechnet. `.pck`: keine neuen Dateien.

## 4. Bilder

`docs/screens_grafik/normal_{vorher,nachher}_*.png`, 1280 × 720, OpenGL unter xvfb (`tools/screenshot_normal.gd`,
Boden: `tools/screenshot_noise.gd … acker_nah`). Bei `beulen`, `hallein`, `dorf` ist „vorher“ derselbe Stand mit
abgeschaltetem Relief (`RELIEF_AUS=1`), weil die Ansichten erst mit dem Paket entstanden; `dorf` zeigt darum auch
„vorher“ schon den Putz. **Nicht geprüft:** Forward+/Vulkan (TAA/FSR2, Flimmern in Bewegung).

## 5. Offen / Beobachtet

- „Dorfhäuser“ gibt es im Spiel nicht als eigene Objekte; betroffen sind die Wirtschaftsgebäude. Putz tragen jetzt
  das Institut und jedes vierte Werk (vorher Ziegel), die roten Dächer sind Ziegel statt Wellblech.
- Die Betonplatte `concrete_floor` der Halle liegt unter der Bodenplatte des Modells und ist darum vermutlich nicht
  zu sehen (bestand schon vorher). Das Relief sitzt deshalb auf der Modell-Platte.
- Unter OpenGL meldet die volle Spielszene „Too many instances using shader instance variables“ – auch auf dem Stand
  vor diesem Paket (Gegenprobe). Unter Vulkan liegt die Grenze höher.
