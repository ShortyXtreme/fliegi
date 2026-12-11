# Grafik-Schritt 1: Licht, Farbe, Kantenglättung, Voreinstellungen

Stand: 11.12.2026 · Branch `grafik-g1` · Pakete G0 + G1 + G4 und SSAO aus G2 (`docs/recherche_grafik.md`)
Wolken-Prototyp (G6): `docs/wolken_prototyp.md`.

## Kurzfassung

- **Licht und Farbe (alle Stufen):** AgX statt Filmic, Sonne kräftiger gegen gesenktes Himmelslicht, Belichtung angepasst,
  Palette leicht entsättigt (IL-2), Kontrast über AgX (War Thunder).
- **Kantenglättung:** MSAA 2× ersetzt. Mittel = FSR2 77 %, Hoch = FSR2 nativ, Niedrig = SMAA + 77 % (FSR 1).
- **Dezent:** Glow nur über der HDR-Schwelle (Sonne, Feuer, Mündungsfeuer); SSAO mit kleinem Radius nur aufs Umgebungslicht,
  ab 60–350 m ausgeblendet (aus der Luft keine Wirkung, keine Höfe um Flugzeuge).
- **Einstellungsmenü:** „Grafik-Voreinstellung“ Niedrig/Mittel/Hoch (Benutzerdefiniert, sobald ein Einzelwert abweicht),
  dazu Kantenglättung, Umgebungsverdeckung, Leuchten (Glow), Texturqualität, Vegetation, Wolken. Gespeichert in
  `user://flugkern.cfg` (bestehende Einstellungslogik `GameSettings`), sofort wirksam (auch im Pausenmenü).
- **Grenze der Prüfung:** Hier läuft nur OpenGL (Compatibility) unter xvfb. Sichtbar belegt sind AgX, Sonne, Belichtung,
  Farbe und Glow. **SSAO, FSR2/TAA/SMAA und Renderskalierung wirken im Compatibility-Renderer nicht** und sind nicht im Bild.
  Außerdem liefert der eigene Himmels-Shader dort **kein Umgebungslicht** (Schattenseiten fast schwarz, in Vorher- und Nachher-Bildern gleich).
  Darum ist die Lichtbilanz gerechnet (siehe unten), nicht gemessen.

## Werte

Code: `game/world/graphics_quality.gd` (Konstanten mit Begründung), angewendet in `TerrainWorld._build_environment`/`_update_sky`.

| | bis M3.18 | jetzt |
|---|---|---|
| Tonemapping | Filmic, Weiß 6,0 | **AgX**, Weiß 10, Kontrast 1,32 (Godot-Standard 1,25) |
| Belichtung | 1,0 | 1,12 |
| Sonne klar / bedeckt | 0,75 / 0,24 | **1,05 / 0,34** |
| Umgebungslicht (Himmel) klar / bedeckt | 0,55 / 0,55 | **0,52 / 0,62** |
| Verhältnis Sonne : Umgebung | 1,4 | 2,0 |
| Sättigung | 1,0 | 0,92 |
| Glow | aus | Intensität 0,3, Schwelle 1,1, Bloom 0, Screen (Niedrig: aus) |
| SSAO | aus | Radius 1,1, Intensität 1,4, Licht-Einfluss 0, Ausblendung 60–350 m |
| AA | MSAA 2× | je Stufe, siehe unten |

### Lichtbilanz (gerechnet aus dem HDRI, `game/tools/licht_bilanz.gd`)

Godot-Rechnung: E(n) = Sonne · max(n·L, 0) + Umgebung · kosinusgewichtetes Himmelsmittel des HDRI (Cubemap-Durchgang).

| | bis M3.18 | jetzt | Ziel G1 |
|---|---|---|---|
| Schlagschatten am Boden / Sonne am Boden | 0,32 | **0,24** | 0,25–0,35 |
| senkrechte Schattenseite / Sonnenseite | 0,13 | 0,10 | – |
| Helligkeit Oberseite (relativ) | 0,82 | 1,03 (+25 %, AgX ist in den Mitteltönen dunkler) | – |

Befund: Das „milchige“ Bild bis M3.18 kam weniger vom Verhältnis Sonne/Himmel als von **Filmic mit Weiß 6**
(flache Lichter) und fehlender AO. Die Sonne ist jetzt kräftiger, Schatten am Boden klar, aber nicht schwarz.
Die senkrechte Schattenseite ist schon dunkel (das HDRI ist unter dem Horizont dunkel). Darum wirkt SSAO nur aufs Umgebungslicht
und nicht auf das direkte Licht. **Prüfpunkt Tester:** Unterseite und Schattenseite der Gegner vor dem Boden noch lesbar? Falls zu dunkel:
`AMBIENT_ENERGY` auf 0,58 (Boden-Verhältnis dann ≈ 0,27).

Bei Bedeckung bleibt die Wirkung wie bisher: Sonne schwach, Schatten weich (`shadow_opacity` 0,45), Umgebungslicht etwas höher.

## Kantenglättung und Renderskalierung (G4)

| Stufe | Einstellung | Wirkung |
|---|---|---|
| Niedrig | SMAA, 3D in 77 %, FSR 1 (räumlich) hochskaliert | billig, etwas weicher |
| **Mittel** (Standard) | **FSR2 Qualität, 3D in 77 %** | temporale Glättung gegen Flimmern an Gras/Kronen, spart auf der GTX 1660 Zeit |
| Hoch | FSR2 nativ (100 %) | bestes Bild, temporales AA ohne Skalierung |
| wählbar | TAA (nativ), MSAA 2× (alt) | Vergleich/Notfall |

HUD und Menüs sind 2D und bleiben scharf (Skalierung betrifft nur 3D). FSR-Schärfe 0,25.
Compatibility-Renderer: immer MSAA 2× (wie bisher), weil FSR2/TAA/SMAA dort fehlen.
**Risiko (nicht prüfbar ohne Vulkan):** Schlieren (Ghosting) an Propellerscheibe, Leuchtspur und Partikeln, weil Transparentes keine
Bewegungsvektoren schreibt. Prüfpunkt Tester; Gegenmittel: TAA bzw. „Hoch“ vergleichen, Leuchtspur emissiver/breiter.

## Voreinstellungen

| Schlüssel | Niedrig | Mittel | Hoch |
|---|---|---|---|
| Kantenglättung | SMAA 77 % | FSR2 77 % | FSR2 100 % |
| Umgebungsverdeckung | aus | Niedrig (halbe Auflösung, Qualität niedrig) | Hoch (volle Auflösung, Qualität mittel) |
| Glow | aus | an | an |
| Texturqualität | Niedrig | Mittel | Hoch |
| Vegetation | Niedrig | Mittel | Hoch |
| Wolken | nicht Teil der Voreinstellung (Test-Schalter, Standard „Einfach“) |||

Licht und Farbe sind in allen Stufen gleich (gleiche Lesbarkeit für alle Spieler). Die Voreinstellung wird nicht gespeichert, sondern aus den
Einzelwerten abgeleitet: Setzen schreibt die Einzelwerte, eine Änderung eines Einzelwerts zeigt „Benutzerdefiniert“.
Bestehende Einstellungsdateien bleiben gültig (fehlende Schlüssel = Mittel). Der F8-Bericht enthält die Zeile „Grafik wirksam“
(AA, Skalierung, SSAO, Glow, Wolken, Renderer).

## Leistungskosten je Stufe (Schätzung, nicht gemessen)

GPU-Zeit je Bild bei 1080p gegenüber M3.18 (MSAA 2×, kein SSAO/Glow). Grundlage: Godot-Erfahrungswerte, RTX 3070 ≈ 2,5–3 × GTX 1660.

| Posten | GTX 1660 | RTX 3070 |
|---|---|---|
| AgX, Belichtung, Farbkorrektur | ≈ 0,05 ms | ≈ 0,02 ms |
| Glow (an) | +0,3–0,5 ms | +0,1–0,2 ms |
| SSAO Niedrig (halbe Auflösung) | +0,6–1,0 ms | +0,3–0,4 ms |
| SSAO Hoch (voll, mittel) | +1,5–2,5 ms | +0,6–1,0 ms |
| MSAA 2× entfällt | −1,0–1,5 ms | −0,4–0,6 ms |
| FSR2 77 % statt nativ (Szene ≈ 60 % der Pixel, FSR2-Durchgang ≈ 0,8 ms) | −2,0–3,0 ms | – |
| FSR2 100 % (temporales AA) | – | +0,7–1,0 ms |
| SMAA + FSR 1 77 % | −2,5–3,5 ms | – |

| Stufe | Summe (Schätzung) | Zielkarte |
|---|---|---|
| Niedrig | **≈ −3,5 … −2,5 ms** (schneller als M3.18) | schwache Karten |
| Mittel | **≈ −2,5 … −0,5 ms** (gleich schnell bis schneller) | GTX 1660, 1080p, 60 fps |
| Hoch | **≈ +0,8 … +1,8 ms** | RTX 3070, 1080p, ≥ 90 fps (heute 2,8–4,5 ms je Bild → Reserve bleibt) |

Messauftrag an den Tester: F8 „Bildrate“ an derselben Stelle (Flugplatz zu Fuß, 300 m, Luftkampf) je Stufe, auf beiden Karten.
Die Zeile „Grafik wirksam“ im Bericht zeigt, was tatsächlich aktiv war.

## Vorher/Nachher-Bilder

`docs/screens_grafik/`: `vorher_*` = Licht/Farbe wie M3.18 (`GraphicsQuality.legacy`), `nachher_*` = Stufe Mittel. Ansichten:
`zu_fuss` (Abstellplatz, Augenhöhe), `hoehe_300`, `hoehe_1500`, `luftkampf` (Gegner 120 m voraus vor dem Boden, Zielzoom),
`luftkampf_fern` (Gegner 800 m). Erzeugt mit `game/tools/screenshot_grafik.gd` (Compatibility-Renderer, also ohne SSAO/FSR2 und
ohne Himmels-Umgebungslicht, siehe oben). `vorher_hoehe_300/1500` und `vorher_zu_fuss` stammen vom unveränderten Stand M3.18.

Beobachtung in den Bildern (Compatibility, also nur Tonemapping/Sonne/Farbe/Glow sichtbar):
- Palette **gedeckter** (Wiesen und Felder weniger knallgrün/-gelb, Himmel weniger violettstichig), Bild etwas heller
  (Grauwert-Mittel zu Fuß 93 → 99, 1.500 m 121 → 128). Der Gesamtkontrast bleibt fast gleich (Standardabweichung 30,9 → 31,7 zu Fuß).
  Unter Compatibility fehlt das Himmels-Umgebungslicht in beiden Fassungen; der stärkere Kontrast Sonne/Schatten und SSAO zeigen
  sich erst auf Vulkan.
- Feldmuster aus 300–1.500 m gleich gut lesbar. Wolken und Lichter nicht ausgebrannt.
- Luftkampf 120 m: Gegner (hellgraue Unterseite) vor dem Feldmuster in beiden Fassungen gleich gut erkennbar. Im Nachher-Bild läuft
  sein Motor (Propellerscheibe) und das Fahrwerk ist eingefahren; das ist ein anderer KI-Zustand, kein Grafikunterschied.
  800 m: Gegner als kleiner Punkt in beiden Fassungen. Eine Kontrasthilfe ist mit der stärkeren Luftperspektive (G5) zu prüfen.
- Ehrliche Einordnung: Ohne Vulkan sind die Nachher-Bilder nur ein **Teilbeleg**. Die Wirkung von AgX-Kontrast, Schattenverhältnis,
  SSAO und FSR2 muss die Tester-Runde mit F8-Screenshots auf beiden Karten zeigen.

## Neue und geänderte Dateien

- `game/world/graphics_quality.gd`: Stufen, Licht/Farbe, Viewport, Kostenschätzung
- `game/ui/menu/game_settings.gd`: Einstellungen (Abschnitt `[grafik]`), Voreinstellung abgeleitet
- `game/world/terrain/terrain_world.gd`: nutzt GraphicsQuality, Wolken-Schalter
- `game/core/feedback_report.gd`: Zeile „Grafik wirksam“
- `game/tools/screenshot_grafik.gd`, `game/tools/licht_bilanz.gd`, `game/tools/licht_messung.gd` (Messung im Bild; unter Compatibility ohne Umgebungslicht nur eingeschränkt brauchbar)
- `game/tests/suites/world/test_graphics_quality.gd` (7 Tests)

## Offen (nächste Schritte)

- Messung und Sichtprüfung auf Vulkan (Tester, beide Karten): Ghosting FSR2, SSAO-Höfe, Lesbarkeit der Gegner, ms je Stufe.
- Stil-LUT (`adjustment_color_correction`) statt nur Sättigung, sobald Vulkan-Vergleichsbilder vorliegen.
- Fallschirm-Material (F10) und Feldpalette nachstimmen (G1 laut Recherche, berührt Modelle/Gelände-Shader, hier bewusst nicht).
