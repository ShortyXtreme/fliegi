# Grafik: High-Poly + LOD (PO-Wunsch 01.01.2027)

Branch `grafik-mesh`. Nur Darstellung: Physik, Kollision, KI und Partie-Hash unverändert
(Selbsttest Seed 1, 75 min: **3795061986** vorher und nachher). Keine externen Assets, keine Downloads.

**Werkzeug:** Auf diesem Rechner gibt es kein Blender. Darum werden die fertigen GLBs mit Python/numpy
nachbearbeitet, wie schon beim Schadensmodell (`cut_damage_parts.py`). Es gibt keinen neuen Bake; Lack,
Normal-/ORM-Karten und UVs bleiben gültig. Die Skripte laufen wiederholbar auf dem Blender-Ergebnis.
`build_game_aircraft.py --build` ruft `refine_aircraft.py` nach dem Schnitt selbst auf.

| Skript | Aufgabe |
|---|---|
| `art/scripts/mesh_refine.py` | Unterteilung (jedes Dreieck → 4). An glatten Kanten Phong-Tessellation (α = 0,5, auf einem Kreis fast genau). An harten Kanten eine Hermite-Kurve entlang der Knickrichtung, dadurch runde Deckelränder ohne Risse. Kanten werden im Modellraum über alle Netze verschweißt, darum bleiben auch die geschnittenen Flügelteile rissfrei. Mitgeführt werden UV, Tangenten (neu orthogonalisiert), Gelenke und Gewichte. Neue Punkte bleiben in der alten Box des Netzes. Dazu `smooth_normals` für kantig gebaute Bögen und der Netzbauer `Geo`. |
| `art/scripts/refine_aircraft.py` | Jäger: Cockpit-Öffnung, Unterteilung, Cockpit innen, Kleinteile, `rig.json` → `hp` |
| `art/scripts/refine_props.py` | Tank-/Munitionswagen, Fass, Feuerlöscher, Tanklager, Bunker, Halle, Mechaniker |
| `game/world/mesh_shapes.gd` | Runde Laufzeit-Netze mit LODs: Reifen, Felge, Fass, Kabeltrommel, Ring, Rundquader, Kotflügel, Lampe |
| `game/world/mesh_detail.gd` | Mesh-LOD-Schwelle und Sichtweiten je Stufe |

## 1. Bestandsaufnahme (vorher → nachher)

Dreiecke je Modell. LOD0 ist das Modell selbst, LOD1–3 erzeugt Godot (meshoptimizer), gezählt aus den
Index-Puffern des RenderingServer. „–“ heißt: keine LODs.

| Modell | vorher LOD0 / 1 / 2 / 3 | nachher LOD0 / 1 / 2 / 3 | Was vorher eckig war, was jetzt dazukommt |
|---|---|---|---|
| **Jäger gesamt** | 25.180 / 15.874 / 11.670 / 10.013 | **99.246** / 52.678 / 30.126 / 19.454 | siehe unten |
| davon Cockpit innen (`ckp_*`) | – (nur Pilotenkugel, Rumpf über dem Sitz geschlossen) | 12.508 / 5.960 / 2.940 / 1.298 | nur bis 25/45/70 m sichtbar |
| davon Kleinteile (`hp_*`) | – | 6.628 / 3.504 / 2.086 / 1.768 | bis 120/250/450 m |
| davon Munitionskästen | 4.788 (immer gezeichnet) | 4.788 (**nur bei offener Klappe**) | |
| Tankwagen | 4.904 / 2.386 / 1.032 / 740 | 18.896 / 10.588 / 6.516 / 4.518 | Tank, Kotflügel, Räder rund; Profilstollen als Geometrie (624 je Rad) |
| Munitionswagen | 3.724 / 1.684 / 684 / 580 | 13.468 / 7.804 / 5.156 / 3.844 | wie Tankwagen |
| Schlepper (Laufzeit, mit Fahrer) | 4.616, ohne LODs | 26.618 / 12.408 / 6.528 / 4.368 | vorher nur Quader und 16er-Zylinder |
| Mechaniker (Figur) | 2.300 / 1.150 / 474 / 212 | 9.200 / 4.600 / 2.300 / 1.150 | Schultern, Kopf, Mütze, Hände weicher; Skelett und 8 Animationen unverändert |
| Halle (Modell) | 3.200 / 1.798 / 812 / 780 | 12.644 / 6.520 / 3.628 / 2.182 | Bogen aus 15 flachen Feldern je Seite → weich, 4 × feiner |
| Hallen-Ausstattung (Laufzeit, je Halle) | 34–36k, ohne LODs | 60–65k / 33–35k / 19–21k / 13k | Fässer mit Sicken, Reifenstapel, Kabeltrommeln mit Wicklung, Zylinder 28 statt 16 Seg.; Glühbirnen 16 × 8 statt 64 × 32 |
| Tanklager | 9.488 / 3.044 / 2.768 / 2.688 | 22.328 / 11.164 / 6.884 / 3.186 | Fassstapel und Tank |
| Munitionsbunker | 1.644 / 952 / 610 / 462 | 5.172 / 2.716 / 1.492 / 904 | Erdwall |
| Fass / Feuerlöscher / Werkzeugkiste | 768 / 312 / 196 | 3.072 / 1.248 / 196 | Kiste ist kantig, bleibt |
| Bäume (laub_a 0/1/2) | 2.629 / 258 / 32 | **unverändert** | e) nicht gemacht, siehe §5 |
| Anbau, Gebäude (`BuildingMesh`, `office_annex`) | – | **unverändert** | |

**Jäger im Einzelnen** (LOD0 vorher → nachher): Rumpf 6.158 → 24.572 (mit Cockpit-Ausschnitt),
Propeller 1.416 → 5.664, Spinner 668 → 2.672, Haube 998 → 3.992, Flosse 756 → 3.024, Höhenleitwerk
je ≈ 650 → ≈ 2.600, Flügel (Wurzel/Außen/Spitze, mit MG und Pitot) links 1.340 → 6.368, rechts 1.320 → 6.048,
Hauptrad 540 → 2.160,
Fahrwerksbein 128 → 2.048 (Stufe 2), Spornrad 340 → 1.936. Ruder, Klappen, Klappen der Munitionskästen und
Fahrwerksklappen bleiben bei Stufe 0: Sie sind dünn und fast eben, die Rundung sähe man nicht.

**Eckig waren vorher vor allem:** Haubenrahmen (Rohre mit 5 Seiten), Auspuffstutzen, MG-Läufe, Pitotrohr
und Antenne (6–8 Seiten), Fahrwerksbeine (8–10), Spinner und Räder (24), das Propellerprofil (9 Punkte),
die Flügelnase (15 Profilpunkte, 2–4 Stationen je Abschnitt) und die Randbögen. Das Cockpit war
geschlossen (Rumpfhaut über dem Sitz). Der Schlepper bestand aus Quadern mit Kotflügeln aus drei Blechen.
Requisiten hatten 16er-Zylinder, der Hallenbogen flache Felder, die Wagenräder kein Profil.

## 2. Umsetzung

**a) Flugzeug**
- **Cockpit-Öffnung:** Die Rumpfhaut ist zwischen Brett und Kopfstütze oberhalb der Sülllinie exakt
  ausgeschnitten (Ebenen-Schnitt, alle Attribute interpoliert). Rahmen, Kühler und Einlauf bleiben.
- **Cockpit innen** (`ckp_interior`, `ckp_stick`):
  - Wanne mit Wänden (4,5 % unter der Haut), Spanten und Bodenbrettern, Rückwand.
  - Instrumentenbrett mit 10 Rundinstrumenten (Gehäuse, Zifferblatt, Teilstriche, Zeiger) und Kippschaltern.
  - Schalensitz mit Polster, Gurten und Stützen, Seitenruderpedale, Gashebel-Quadrant links mit Knauf,
    Trimmrad, Funkgerät rechts, Ledersüllrand rund um die Öffnung.
  - Der **Knüppel** folgt Höhen- und Querruder (16°/14°).
  - Bei offener Haube am Boden sieht man das Cockpit jetzt auch von außen.
- **Kleinteile** (`hp_*`):
  - Lippen und rußiges Inneres der Auspuff-Flammrohre, Kühler-Austrittsklappe mit Seitenblechen, Einlaufgitter.
  - Antennen-Isolatoren, MG-Mündungsfeuerdämpfer, ein neues Pitotrohr mit Mast.
  - Trimmklappen an Höhenruder L/R, Seitenruder und Querruder links, mit Spalt, Ruderhorn und Stoßstange.
  - Scharnierverkleidungen unter den Querrudern (Spaltabdeckung).
  - Am Fahrwerk Scherenglieder, Bremsleitungen, Nabenkappen und Radbolzen.
  - Teile in Lackfarbe übernehmen UV und Tangenten vom nächsten Punkt des Spenderteils. Damit passen
    Lack, Verwitterung, Bake und die Bemalung des Gegners.
- **Schadensmodell:**
  - Knotennamen, Schnitte, die 14 Bruchkappen, `damage_parts` und die Marker sind unverändert.
  - Die Zusatzteile hängen am richtigen Bauteil und fliegen beim Abtrennen mit ab: Trimmklappe am
    Höhenruder, Pitot am Außenflügel, Mündung an der Flügelwurzel, Scherenglied am Bein.
  - Der Loch-Shader arbeitet auf dem feineren Netz (`HoleSkin`, Test grün).
  - Kollision (`col_*`) ist nicht angefasst. Die Modellbox ist bitgleich (Test), die Stellplatzhöhe bleibt also gleich.
- **Gegnermodell** (`art/models/fighter_t1_game_enemy.glb`) gleich behandelt.

**b) Bodenfahrzeuge**
- Tank- und Munitionswagen: Stufe 1 für Tank, Kotflügel und Räder. Teile ohne sichtbare Rundung bleiben
  unverändert (Verschiebung unter 1,5 mm: Kabine, Rahmen, Pritsche).
- Profilstollen in zwei versetzten, schrägen Reihen. Sie gehören als eigenes Primitiv zum Radnetz, drehen
  also mit und bekommen Verwitterung und Relief des Rades. Die Stollen reichen nicht über den alten
  Reifenradius hinaus (Box bitgleich).
- **Schlepper:**
  - Haube, Haubenrücken, Kühler und Sitz mit gerundeten Kanten.
  - Reifen mit gewölbten Flanken und Stollen, Felgen als Schüssel mit Bolzen.
  - Gewölbte Kotflügel mit Bördelrand, Lenkrad als Ring mit drei Speichen, Scheinwerfer als Schale.
  - Die Kollision bleibt die Box `SIZE`.

**c) Figur:** Stufe 1 auf dem gehäuteten Netz, Gewichte gemischt (die vier stärksten Gelenke).
Skelett, Animationen und `crew_model.tscn` sind unverändert (Tests `test_art_assets` grün).

**d) Halle und Requisiten:**
- Der Hallenbogen ist weich schattiert (`smooth_normals`, 35°) und hat Stufe 2 für das Dach und Stufe 1
  für das Gerippe.
- Fässer mit Sicken und Falzrändern, Reifenstapel mit gewölbten Flanken, Kabeltrommeln mit gerundeten
  Flanschen, Wicklung und Achse.
- `HallProps.cyl` hat 28 statt 16 Segmente. `merge_static` fasst auch MeshShapes-Netze zusammen und erzeugt LODs.

**e) Bäume:** nicht gemacht (siehe §5).

## 3. LOD und Leistung

**Stufen** (gekoppelt an die Texturqualität, `MeshDetail`):

| | Niedrig | Mittel | Hoch |
|---|---|---|---|
| Mesh-LOD-Schwelle (`Viewport.mesh_lod_threshold`) | 3,0 px | 1,5 px | 1,0 px (Godot-Standard) |
| Cockpit innen (`ckp_*`) sichtbar bis | 25 m | 45 m | 70 m |
| Kleinteile (`hp_*`) sichtbar bis | 120 m | 250 m | 450 m |
| Hallen-Ausstattung (unverändert) | 260 m | 260 m | 260 m |

Godot wählt die LOD-Stufe nach dem Fehler in Bildpunkten. Ungefähr (1080p, Mittel): LOD0 bis 15–25 m,
LOD1 bis 60 m, LOD2 bis 150 m, darüber LOD3 und weiter. Eine Impostor-Stufe gibt es nicht. Ab etwa
1,5 km ist die Maschine nur noch wenige Bildpunkte groß, die kleinste LOD-Stufe (≈ 13k) reicht dort aus.

**Geschätzte Dreiecke im Bild.** Nicht gemessen, hier gibt es nur llvmpipe. Szene: Bodenansicht am
Stellplatz mit 8 Maschinen (2 unter 20 m, 6 zwischen 30 und 150 m), 2 Tank- und 2 Munitionswagen,
Schlepper, 10 Figuren, 3 Hallen von außen, Tanklager und Bunker. Gelände und Bäume sind nicht
mitgezählt, sie sind unverändert.

| | vorher | nachher |
|---|---|---|
| 2 Maschinen nah (LOD0, Cockpit an, Munitionskästen aus) | 2 × 25k = 50k | 2 × 94k = 189k |
| 6 Maschinen mittel (LOD1–2, ohne Cockpit) | 6 × ≈ 13k = 78k | 6 × ≈ 32k = 192k |
| Wagen, Schlepper, Figuren | ≈ 29k | ≈ 83k |
| 3 Hallen (Modell + Ausstattung) | ≈ 111k (Ausstattung ohne LOD) | ≈ 80k (mit LOD) |
| Tanklager, Bunker | ≈ 12k | ≈ 20k |
| **Hauptdurchgang** | **≈ 0,28 Mio.** | **≈ 0,56 Mio.** |
| mit Schattenkaskaden (≈ × 2) | ≈ 0,6 Mio. | ≈ 1,1 Mio. |

Eine GTX 1660 schafft einige hundert Millionen Dreiecke pro Sekunde, bei 60 fps also mehrere Millionen je
Bild. Der Zuwachs von ≈ 0,5 Mio. Dreiecken kostet geschätzt **0,3–0,8 ms** je Bild (Mittel, 1080p), die
Pixelarbeit bleibt gleich. Im Flug sind die anderen Maschinen 200 m bis 2 km entfernt (LOD3+, je ≈ 13–19k),
das fällt nicht ins Gewicht. In der Cockpit-Ansicht kommen ≈ 95k für die eigene Maschine dazu. Die
**CPU** ist unverändert: keine neuen Knoten je Bild. Der Knüppel ist eine Basis-Zuweisung. Die
Zusatzteile sind statische Netze mit Sichtweite: ≈ 20 MeshInstances mehr je Maschine, nur im Nahbereich
gezeichnet. Das Aufbauen kostet einmalig: Schlepper ≈ 0,7 s beim ersten Mal (LODs der Formen, danach
aus dem Cache), Hallen-Ausstattung ≈ 0,1 s je Halle. Headless werden keine LODs gebaut.
**Mit F8 „Bildrate“ auf dem Zielrechner nachmessen.**

**Pakete:**
- Importierte Modelle (`vehicles/aircraft/models/`, `assets/ground/`): 21,0 → 25,2 MB (Summe des
  Import-Caches). `Flugkern_modelle.pck` bleibt damit unter 30 MB.
- Die Quell-GLBs liegen nicht in der `.pck` (Export „all_resources“). Das Flugzeug-GLB hat 13,4 → 16,5 MB,
  die Figur 2,5 → 2,8 MB.
- Die Netze werden beim Import komprimiert (`force_disable_compression = false`). Eine eigene
  Quantisierung ist nicht nötig.

## 4. Bilder

`docs/screens_grafik/mesh_{vorher,nachher}_*.png`, 1280 × 720, OpenGL unter xvfb
(`tools/screenshot_mesh.gd`, „vorher“ aus einem Arbeitsbaum auf `bdd4c62`):
`flugzeug` (3/4 vorn), `profil`, `cockpit` (Kopf des Piloten), `cockpit_offen` (Haube offen, von außen),
`fahrwerk`, `nah_motor`, `nah_rad`, `nah_trimm`, `schlepper`, `tankwagen`, `crew`, `halle`, `halle_innen`;
`mesh_{vorher,nachher}_draht.png` zeigen die Netzdichte (Seitenansicht links, eigenes Drahtgitter aus dem GLB,
denn der Compatibility-Renderer zeichnet kein Drahtgitter).

**Deutlich sichtbar:** Cockpit (vorher geschlossen), Schlepper, Profil der Wagenräder, Trimmklappen,
Kühlergitter, Auspufflippen. **Subtil:** Umrisse von Rumpf, Spinner und Flügel. Der Rumpf hatte schon 40 Segmente,
der Gewinn liegt in der Nahansicht und an Nase, Rand- und Hinterkanten.

## 5. Offen / Beobachtet

- **Kein Blender hier:** Neue Teile haben entweder einfache Materialien (`M_Ckp*`, `M_Hp*`, ohne Textur) oder
  übernehmen Lack per UV-Übertrag. Ein späterer Neubau mit Blender (`--build`) ruft die Nachbearbeitung
  selbst auf.
- **Nicht gemacht:**
  - Bäume (e): Stämme und Äste, für die kein Budget übrig war.
  - Flügel-Rumpf-Übergang (Fillet) als Geometrie.
  - Impostor-Fernstufe.
  - Anbau und Wirtschaftsgebäude.
- Pedale und Gashebel im Cockpit bewegen sich nicht, nur der Knüppel. Die Instrumente zeigen keine Werte
  (eigener Arbeitsschritt laut `feedback_tester.md`).
- Die Cockpit-Kamera (`cockpit_eye`) ist unverändert. Die Innenansicht war vorher nicht sichtbar, die
  Sitzposition könnte jetzt nachjustiert werden (PO-Entscheidung).
- Unten im Bild `mesh_nachher_cockpit.png` liegt ein bräunlicher Fleck (Sitzpolster oder Gurt, sehr nah
  an der Kamera). Er stört nicht, sollte aber in der echten Cockpit-Ansicht mit ihrem anderen Blickwinkel
  geprüft werden.
- Forward+/Vulkan, TAA und GPU-Zeiten sind nicht geprüft, hier gibt es nur llvmpipe/OpenGL.
