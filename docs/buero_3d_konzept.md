# Büro 3D – Konzept (Phase 1, Branch `buero-3d`)

Stand 02.01.2027 · Status: **PO-Entscheidung 02.01.: Richtung A „Registratur“** mit Vergleich nebeneinander (C),
Signalreitern an den Registerlaschen (C) und Schriftfeld unten rechts (B). Umbau Phase 2 siehe §12.

PO-Wunsch 01.01. 21:22 (wörtlich): „Ich will, dass du das ganze Bürosystem, also die einzelnen Arbeitsbereiche, wo man
forscht und baut und so, anders machst, dass es aufgeräumter und moderner aussieht und nicht so KI-Slop. Die Mappen
sollen so 3D auf dem Tisch liegen und es soll so drauf gezoomt werden, und das Forschungssystem soll schöner und
moderner werden, und die Karte soll auch schöner werden, so wie die in der Mitte.“

**Deutung:** Weg von der Bildschirm-Oberfläche (Kopfleiste mit Kennzahl-Kacheln, Reiterleiste, Detailkasten, Knopfliste,
Tastenleiste – heute fünf Kästen um eine Mappe, `docs/screens_buero/v2_nachher_*`) hin zu **echten Gegenständen auf dem
Arbeitstisch**. Die Kamera setzt sich an den Tisch und fährt auf den Gegenstand, den man aufschlägt. Alles, was man liest
und bedient, steht **auf dem Papier**; auf dem Bildschirm bleibt nur eine Zeile Tastenhinweise. Vorbild ist der
Lagetisch in der Mitte des Anbaus (Papierkarte mit Schummerung, Holzfiguren, Lampe) – dessen Karte gefällt dem PO.

## 1. Was heute stört (Befund an den v2-Bildern)

| Befund | Wo | Folge |
|---|---|---|
| Fünf Kästen gleichzeitig (Kopfleiste, Reiter, Akte, Detail, Mappe mit Knöpfen) | alle Pulte | Blick springt, nichts ist „das Wichtigste“ |
| Kennzahlen als vier gleich große Kacheln mit Pfeil `►` | Kopfleiste | generisch, sagt nichts über den Ort |
| Detailkasten rechts wiederholt, was links steht („1 Forschung, 1 verfügbar“) | Werkstatt | Textwand, doppelt |
| Karteikarten klein (≈ 250 × 170 px) in einem Raster gleich großer Ordner-Kacheln | Forschung | Zeichnung und Werte zu klein, alles gleich laut |
| Stammbaum als Reihe abgeschnittener Kästchen („Hochoktan…“, „Überschwe…“) | Forschung | unlesbar |
| Lageplan als flacher Grundriss ohne Gelände, Symbole 8 px | Flugleitung | sieht anders aus als die Lagetisch-Karte, die gefällt |
| Alles in Versalien-Überschriften + Schreibmaschine + Oswald gemischt | überall | drei Stimmen, keine Hierarchie |

## 2. Grundsätze (gelten für jede Richtung)

1. **Ein Gegenstand = eine Aufgabe.** Was heute ein Reiter ist, wird ein eigener Gegenstand auf dem Tisch (Mappe
   „Maschinen“, Mappe „Forschung“, Mappe „Wünsche“, Korb „Laufzettel“). Man nimmt genau einen in die Hand.
2. **Drei Ebenen, nicht mehr:** *Tisch* (Übersicht, sitzend) → *Gegenstand* (aufgeschlagen, Kamera steil von oben) →
   *Stelle* (Markierung mit dem Stift; Enter/A stempelt). Esc/B geht genau eine Ebene zurück.
3. **Der Inhalt steht auf dem Papier** (gezeichnet in einen SubViewport, als Textur auf das 3D-Blatt, wie die
   Lagetisch-Karte `PaperMap`). Bildschirm-Einblendung nur: eine Zeile Tastenhinweise unten links, ohne Kasten.
4. **Hierarchie durch Größe, nicht durch Rahmen:** je Blatt genau eine große Sache (Name der Forschung, der Wert, der sich
   ändert, die Karte). Kennzahlen als große Ziffer mit kleinem Wort darunter; Nebensachen klein und grau. Keine Kacheln.
5. **Wenige Farben mit fester Bedeutung:** Papier, eine Tinte, **eine** Markierfarbe (Stift), Rot nur für Stempel und
   „schlechter“. Zustände werden doppelt kodiert (Wort/Lage **und** Farbe), Regel 14 der Recherche bleibt.
6. **Schrift:** zwei Familien, klar getrennt – Oswald (schmale Grotesk, Nähe zur DIN-1451-Engschrift von 1936) für
   Namen, Überschriften und große Ziffern; Inter für Lauftext und kleine Angaben. Satzanfang groß, keine
   Versalien-Etiketten, keine Mittelpunkt-Ketten, echtes Minus „−“. Mindestgröße am Bildschirm 12 px bei 720p.
   (Eine echte Schreibmaschinen- oder Antiqua-Schrift wäre ein neues Asset → nur mit PO-Freigabe; die Bilder kommen
   ohne aus.)
7. **Bewegung nur als Antwort:** Mappe klappt auf (0,35 s), Seite/Register wechselt (0,25 s), Karte faltet auf (0,5 s),
   Stempel setzt auf (0,15 s + Abdruck). Nichts wackelt von selbst; keine Einblend-Animationen.
8. **Licht macht die Qualität:** Tischlampe mit weichem Schatten (nur solange man sitzt), Papier mit Faser, leichter
   Wölbung am Falz, vergilbtem Rand; Miniaturen aus lackiertem Holz wie am Lagetisch.
9. **Kein KI-Slop:** keine Emojis/Symbol-Kacheln, keine gleich großen Kästen, keine Farbverläufe, keine Textwände (eine
   Karte zeigt höchstens vier Werte, „3 weitere Werte auf der Rückseite“), keine Zierlinien ohne Bedeutung.

## 3. Drei Stilrichtungen (Probebilder `docs/screens_buero3d/`)

| | **A „Registratur“** | **B „Zeichenbüro“** | **C „Kartei“** |
|---|---|---|---|
| Idee | Aktenmappe mit Registerlaschen; links das Register (Inhalt), rechts die große Karteikarte | Reißbrett mit Lichtpause; jede Forschung ist eine technische Zeichnung mit DIN-Schriftfeld | Karteikasten mit Leitkarten; Karten hochkant, Zustand als farbiger **Signalreiter** |
| Tisch | Eiche, grüne Bankierslampe, Stempel + Kissen, Kopierstift | graues Stahlgestell, helle Platte, Zeichenschiene, Zelluloid-Dreieck, Ablage | grünes Linoleum mit Messingkante, Bakelit, schwarze Lampe |
| Farben | Papier `#ECE5D2`, Tinte Blauschwarz `#1D2330`, Markierung **Kopierstift-Violett** `#4A3C8F`, Stempelrot `#A3261C`, Pappe `#C6A468` | Karton `#E6E8E2`, Lichtpause-Blau `#1E3E74`, **Rotstift** `#B5322A` (Änderungen, Markierung), Graphit `#2A2C2E` | Karte `#EFE9D8`, Tinte `#202020`, Signalreiter: Blau `#2E5B8C` verfügbar, Gelb `#D4A02A` in Arbeit, Grün `#4D7A3C` erforscht, ohne Reiter gesperrt |
| Forschung | Register je Bereich (6 Laschen), linke Seite: Liste mit Zeichnung, Kopierstift-Oval um die gewählte; rechte Seite: **eine** große Karte, Werte groß, Zustand als Stempel („In Arbeit 36 %“), leeres Stempelfeld „vorschlagen“ | Blatt A2 mit großer Zeichnung, Maßlinie zeigt den Hauptwert, Änderungstabelle „Bestand → neu“, Schriftfeld (Benennung, Nr., Kosten, Dauer, Freigabe-Balken schraffiert); **Vergleich = Pauspapier** der zweiten Zeichnung darüber | Kasten oben, zwei gezogene Karten **nebeneinander** (Vergleich ohne Extra-Kasten); Raster 5 : 7 (Zeichnung : Zahlen), große Ziffern, Prozent rechtsbündig |
| Bau-Karte | Lageplan im Lagetisch-Stil liegt ausgefaltet in der Mappe, Miniaturen darauf, Baukarten daneben; Bauplätze violett gestrichelt | Lageplan flach, **Pauspapier** darüber mit Rotstift-Planung (Bauplätze, „im Bau“), Zeichen-Schablone statt Baukarten | Lageplan auf dem **Steckbrett** (Kork), Steckfähnchen in Signalfarben, Baukarten im Kartenständer |
| Stärke | am vertrautesten, nah am heutigen Spiel und am Lagetisch | stärkste eigene Handschrift, „modern“ durch Technik-Ästhetik | am aufgeräumtesten, Zustand auf einen Blick über den ganzen Kasten |
| Schwäche | Mappe wirkt schnell wie „Papierkram“ | Blau-auf-Weiß weicht von der warmen Lagetisch-Karte ab; Reißbrett passt nicht an jedes Pult | Karten sind klein (A6) – Nahansicht muss nah heran; Kasten braucht viele Einzelteile |

Bilder (je Richtung, 1280 × 720, `tools/screenshot_buero3d.gd`):
`a_werkstatt_1_uebersicht.png`, `a_werkstatt_2_nah.png`, `a_flugleitung_1_uebersicht.png`, `a_flugleitung_2_nah.png`,
dasselbe mit `b_…` und `c_…`.

### Was die Probebilder zeigen (ehrlich)

- **A** trägt am besten: Register links + große Karte rechts ist sofort lesbar, Stempel „In Arbeit 36 %“ und
  Kopierstift-Oval wirken zeitgemäß und ruhig. Lageplan in der Mappe hat die Lagetisch-Sprache (Schummerung, Gitter,
  Kartusche, Miniaturen). Offen: Miniaturen am Vorfeld stehen gedrängt, Beschriftungen überlappen dort.
- **B** hat die stärkste Handschrift (Lichtpause, Schriftfeld), aber im Bild überdeckt das Pauspapier die
  Änderungstabelle – der Vergleich bräuchte eine eigene Fläche; Reißbrett wirkt in der Übersicht klein.
- **C** ist am aufgeräumtesten (zwei Karten nebeneinander, große Ziffern), aber A6-Karten zeigen nur zwei Werte;
  der Kasten ist in der Übersicht zu klein und zu dunkel, die Karten darin kaum lesbar.
- Gemeinsam noch roh (Prototyp): Waldflächen der Schummerung stufig (Maske grob – im Umbau weichzeichnen),
  Telefon/Tasse nur Platzhalter-Formen, OpenGL-Bilder ohne SSAO (Spiel beim Tester: Forward+).

**Empfehlung:** Richtung **A „Registratur“** als Grundlage, mit zwei Anleihen: aus **C** der Vergleich als zweite
Karte **nebeneinander** (gleiches Raster, statt schräg daneben) und die Zustandsfarbe als kleiner Signalreiter an den
Registerlaschen; aus **B** das Schriftfeld-Prinzip (Kosten/Dauer/Zustand immer an derselben Stelle unten rechts).
A passt zur warmen Lagetisch-Karte, die dem PO gefällt, und braucht den geringsten Umbau der Bedienung.

## 4. Bedienablauf je Pult

Gemeinsam: **E halten** am Pult → Kamera schwenkt vom Spielerblick auf die **Tischübersicht** (0,7 s, wie heute
`Workplace.SWING_S`). ←/→ (Steuerkreuz, Maus-Zeigen) wählt einen Gegenstand – er hebt sich 8 mm und bekommt das
Lampenlicht; **E/Enter/A** öffnet: Kamera fährt steil von oben auf den Gegenstand (0,45 s, Ease-in-out), er klappt auf.
Auf dem Papier: ↑↓ / Maus-Zeigen markiert eine Stelle (Markierfarbe der Richtung), **Enter/A** führt aus (Stempel),
**Bild↑↓ / LB RB** wechselt Register/Blatt/Leitkarte, **Esc/B** eine Ebene zurück (erst Hand leeren, dann zuklappen,
dann aufstehen). Der Eingangskorb liegt an jedem Pult (Laufzettel oben drauf, Telefon klingelt wie heute).

| Pult | Gegenstände auf dem Tisch | Nahansicht / Bedienung |
|---|---|---|
| **Werkstatt / Forschung** | Mappe *Maschinen* (Wartungskarten je Maschine mit Schadensriss), Mappe *Forschung*, Mappe *Wünsche* (Bewaffnungswünsche der Piloten), Korb *Laufzettel*, Stempel | Forschung: Register = Bereich (Zelle & Motor, Bewaffnung, Nachschub & Werke, Bodendienst & Flak, Schule & Sanität, Meilensteine). Karte wählen → rechts groß; **V** legt eine zweite Karte daneben/darüber (Vergleich), **Enter** stempelt „vorgeschlagen“ (`Council.PROPOSE` wie heute). Maschinen: eine Karte je Maschine, Schadensriss groß, Reparaturzeit als Ziffer. |
| **Schreibstube / Nachschub** | Mappe *Lager* (Säulen mit Mindestmarke, Reichweite in min als große Ziffer), **Fahrtenbrett** als Tafel-Blatt (Kolonnen-Fähnchen auf Strecken), Block *Kolonne anlegen* (Vordruck in drei Feldern), Korb | Lager: Säule anfassen und ziehen = Mindestbestand; Fahrplan: Zeilen Start → Ziel, Ladung, Ankunft; Kolonne: Vorlage ankreuzen → Ziel auf der kleinen Karte zeigen → Ladung am Regler → Abfahrt stempeln. |
| **Flugleitung / Bau** | **Lageplan** (Karte im Lagetisch-Stil, Miniaturen), Baukarten (Flak-Stellung, Reservelager, Attrappe), Mappe *Bauliste*, Feldtelefon *Flak*, Alarmglocke | Lageplan: Baukarte nehmen → freie Bauplätze leuchten in der Markierfarbe → auf Platz legen → Enter stempelt den Auftrag (`QUEUE_BUILD`). Schaden anklicken = Instandsetzung. Umschalten Platz/Industrie/Holz/Werk = anderes Kartenblatt aus der Mappe. Telefon abnehmen = Flak frei/halten/Sektoren (Wählscheibe). |
| **Auswertung / Aufklärung** | **Leuchttisch** mit Luftbild + Lupe (vorhanden als Pult), Kasten *Zielkartei*, Horchfunk-Empfänger mit Block, Stecknadeln | Luftbild unter der Lupe (Maus/Stick führt die Lupe), Meldung bestätigen = Nadel stecken (wandert auf den Lagetisch), verwerfen = Zettel zerreißen; Zielkartei wie Forschung C (Alter als Reiterfarbe). |
| **Einsatztafel / Piloten** | Tafel an der Wand (bleibt Tafel, Kreide), auf dem Tisch Block *Bericht*, Mappe *Aufträge* | Tafel-Nahansicht frontal; Auftrag annehmen = eigenes Namensschild an die Zeile hängen; Bericht nach der Landung als Vordruck. |

Lagetisch bleibt, wie er ist; nur Reiter/Mappe am Rand bekommen dieselbe Papier-Typografie (später).

## 5. Kamerafahrten

| Fahrt | Dauer | Kurve | Pose |
|---|---|---|---|
| Stehen → Tischübersicht | 0,7 s | smoothstep | Auge 0,58 m über der Platte, 0,85 m vor der Mitte, Blick 52° FOV |
| Übersicht → Gegenstand | 0,45 s | ease-in-out, FOV 52° → 46° | Auge 0,55 m senkrecht über dem Gegenstand, Neigung ≈ 75° (steil – Schrift bleibt gerade, keine „Kursiv“-Verzerrung) |
| Blättern/Register | 0,25 s | Kamera bleibt, Seite dreht um den Falz | – |
| Vergleich (V) | 0,3 s | Kamera weicht 6 cm zurück, zweite Karte gleitet ein | – |
| Karte näher (Mausrad/LT RT) | weich (exp-Filter wie `PlanningTable3D._process`) | Abstand 0,3 … 0,7 m | Zielpunkt folgt der Markierung |

## 6. Forschung modern (gemeinsam, Stil je Richtung)

- **Register statt Ordner-Kacheln:** sechs Bereiche als Laschen/Leitkarten, nur der offene ist hell.
- **Eine Karte groß:** Name (Oswald 96 px auf dem Blatt ≈ 30 px am Schirm), Zeichnung groß (vorhandene `ResearchSketch`
  mit 4 px Strich), darunter höchstens **vier Werte**: großer neuer Wert rechts, klein darunter „bisher 10, +200 %“
  in Grün bzw. Rot. Kosten und Dauer als zwei ruhige Ziffern unten. Rest auf der Rückseite (Tab dreht die Karte).
- **Fortschritt:** A Stempel „In Arbeit 36 %“ + Balken in der Liste; B schraffierter Freigabe-Balken im Schriftfeld +
  Rotstift-Vermerk; C gelber Signalreiter + Balken in der Fußleiste.
- **Vergleich:** A zweite Karte schräg daneben; B Pauspapier über der Zeichnung (nur Unterschiede in Rot);
  C zwei Karten nebeneinander (gleiches Raster → Zeile für Zeile vergleichbar).
- **Reihenfolge** (Stammbaum) nur je Register als eine Zeile „A → B“, nicht als ganzer Baum.
- Daten unverändert aus `ResearchCatalog` (Zustand, Kosten, Dauer, Zeilen alt → neu, `compare()`).

## 7. Bau-Karte im Stil der Lagetisch-Karte

Gleiche Kartensprache wie `PaperMap`: Papier mit Faser und Stockflecken, **Schummerung aus den echten Geländehöhen**
(lokal neu gerechnet, ≈ 4 m je Pixel statt 78 m), Wald dunkler, Gewässer blau mit Rand, Straßen mit Tuschrand,
**Planquadrate mit Randbeschriftung** (250-m-Raster a–h / 1–n), Doppelrahmen, Kartusche, Nordpfeil, Maßstabsleiste,
Faltkanten. Der Platz selbst: Platzrand gestrichelt, Piste mit Mittellinie, Rollwege, Vorfeld. Anlagen als Grundriss in
Tusche, darauf die **Miniatur** (`TableMeshes.figure`: Halle, Lager, Flak, Werk – dieselben Figuren wie am Lagetisch,
lackiert in Blau), Schaden rot schraffiert + blasse Figur, Bauplätze gestrichelt in der Markierfarbe mit Nummer,
laufender Bau als Fortschrittsbogen. Beschriftung klein in Inter neben dem Grundriss. Daten aus `AkteFieldMap.build`.

## 8. Technik

- **`DeskObject`** (Node3D): ein Gegenstand (Mappe, Karte, Kasten) mit Zuständen *liegt / gewählt / offen*, Meshes
  prozedural (wie `TableMeshes`/`HallProps`), eigene Kamerapose für „offen“.
- **`PaperSheet`**: SubViewport (disable_3d) mit einem `Control`, das zeichnet. **Kein Neubau der Logik:** die
  vorhandenen Akten (`OperationsFile` + `Akte*`-Abschnitte + `AkteSpot`) liefern schon reine Daten und unsichtbare
  Knöpfe über gezeichneten Stellen – sie werden **in den SubViewport gehängt** statt in die CanvasLayer; nur die
  Zeichenroutinen bekommen den neuen Stil. Textur: beim Öffnen einmal mit Mipmaps gebacken (wie PaperMap), während
  der Bedienung `UPDATE_ONCE` nur bei Änderung (Datenhash oder Fokuswechsel), geschlossen gar nicht.
- **Zeigen/Auswählen:** Maus → `camera.project_ray_*` → Schnitt mit der Blattebene → UV → Blatt-Pixel →
  `SubViewport.push_input()` mit umgerechnetem `InputEventMouse` (Godot „GUI in 3D“-Muster). Damit funktionieren
  Klick, Ziehen & Ablegen, Mausrad auf Reglern und Hover der `AkteSpot`s ohne Änderung.
- **Controller/Tastatur:** Fokuskette bleibt die der Akte (↑↓/Tab/Kreuz), nur die Fokus-Darstellung wird die
  Markierfarbe (Stift-Oval). Übersicht: ←/→ wechselt Gegenstand, A öffnet.
- **Befehle** unverändert: `AkteSpot.item.cmd` → `Workplace.request` → `ServerRequests`/`RoleService`. Kein neuer
  Server-Zustand, **Partie-Hash unverändert**.
- **Rückfall:** Einstellung „Büro: 3D / Einfach“ wie beim Lagetisch; „Einfach“ = heutiges `WorkplacePanel`.

## 9. Leistung (Ziel GTX 1660, 1080p)

- Blatt-Texturen: offenes Blatt 2048 × 1400 (≈ 15 MB mit Mipmaps), geschlossene Mappen 512 px (Titel). Höchstens
  3 große Blätter gleichzeitig; beim Aufstehen freigeben.
- Neuzeichnen nur bei Änderung, höchstens alle 0,25 s; geschlossene Pulte zeichnen nie.
- Schatten der Tischlampe nur, solange man sitzt (wie `PlanningTable3D.lamp.shadow_enabled`); ein Spot je Pult.
- Miniaturen je Art als MultiMesh (wie `TableFigures`), < 15 Draw-Calls auf dem Lageplan.
- Lokale Schummerung (560 × ≈ 400 px) einmal je Partie und Lageplan, im Hintergrund-Thread.

## 10. Umbauumfang und Reihenfolge (nach der Wahl)

| Schritt | Inhalt | Umfang |
|---|---|---|
| 1 | `DeskObject`, `PaperSheet` (SubViewport, Backen, Strahl → UV → push_input), Kamerafahrten Übersicht ↔ offen | mittel |
| 2 | Werkstatt komplett (Mappen Maschinen/Forschung/Wünsche, Korb) im gewählten Stil – Muster-Pult, PO prüft | groß |
| 3 | Flugleitung: Lageplan im Lagetisch-Stil mit Miniaturen, Baukarten, Telefon Flak | groß |
| 4 | Schreibstube (Lager, Fahrtenbrett, Kolonne anlegen) | mittel |
| 5 | Auswertung (Leuchttisch, Zielkartei), Einsatztafel | mittel |
| 6 | Aufräumen: Kopfleiste/Reiter/Detail/Tastenleiste des alten Panels nur noch im Rückfall; Tests (Bedienung per Strahl, Controller-Kette, Hash) | mittel |

Tests je Schritt: vorhandene Pult-Tests laufen weiter (gleiche Akte-Daten und Spots); neu: Strahl trifft Spot,
Controller-Fokus erreicht jede Stelle, Textur wird nur bei Änderung neu gezeichnet.

## 11. Fragen an den PO

1. Welche Richtung (A, B, C) – oder eine Mischung (z. B. C-Kartei für Forschung, A-Mappe für den Rest)?
2. Schrift: bei Oswald + Inter bleiben, oder eine Zeitschrift (z. B. eine freie DIN-1451-Nachbildung) freigeben?
3. Rückfall „Büro: Einfach“ behalten?

## 12. Umsetzung Phase 2 (Branch `buero-3d`)

| Teil | Stand | Code |
|---|---|---|
| Schreibtisch, drei Ebenen, Kamerafahrten, Deckel klappt, Laschen mit Signalreitern | gebaut | `ui/workplaces/desk3d/desk_view.gd` |
| Panel im SubViewport, Tasten/Controller durchgereicht, Maus per Strahl → UV → `push_input` | gebaut | `DeskView.handle_input`, `Workplace._input` |
| Doppelseiten-Layout, flache Akte, Kopf als Ziffern, Vordrucke als Formularzeilen | gebaut | `WorkplacePanel.layout_3d`, `OperationsFile.flat`, `BueroHeader.flat`, `DeskStyle` |
| Forschung als Register + große Karte mit Schriftfeld, Vergleich nebeneinander | gebaut | `AkteWorkshop.draw_flat`, `DeskCard` |
| Lageplan im Lagetisch-Stil, Miniaturen, freie Beschriftung | gebaut | `PlanRelief`, `AkteFieldMap.draw_map`, `DeskMinis` |
| Leselicht/gleichmäßige Seiten, Tischlampe gedimmt | gebaut | `DeskPaper.PAGE_SHADER` |
| Tasse, Feldtelefon modelliert | gebaut | `HallProps.mug/phone` |
| Rückfall „Einfach“ | gebaut | Einstellung `buero` |
| Schreibstube, Auswertung, Einsatztafel | laufen auf dem Schreibtisch mit den vorhandenen Blättern (flache Zeichnung); eigene Registratur-Zeichnung je Blatt wie bei der Forschung = nächster Feinschliff | – |
| Seite umblättern als Animation (Bild↑↓) | offen (heute: Laschen wechseln sofort) | – |

Bilder: `docs/screens_buero3d/final_*.png` (je Pult Tisch + jede Mappe; Werkstatt mit Vergleich, Flugleitung mit Baukarte
und Zoom).
