# Planungstisch 3D – Konzept (Branch tisch-3d)

PO-Wunsch: „Den Planungstisch überarbeiten – grafisch und die UI, also wie das abläuft mit den Rollen und der Karte am
Tisch. Wenn möglich so, dass es aussieht, als würde die Karte am Tisch liegen, und Feind- und Freund-Sachen werden mit
Figuren draufgestellt. Das Ganze schöner machen, passend zur Zeit. Später mit Upgrades und Epochen soll der Tisch immer
moderner werden.“

Rahmen: nur Darstellung und Bedienung neu. Alle Befehle laufen weiter über `StrategyMap.request()` →
`RoleService.submit()` (RoleDesk, Economy, ConvoyService, BuildService …), alle Daten weiter nur aus `NationView`
(Intel der eigenen Nation, keine unentdeckten Feindobjekte). Die 2D-Strategiekarte bleibt als Rückfall
(Einstellung „Planungstisch: 3D / Einfach“). Kniekarte im Flug unverändert.

## 1. Kurzrecherche – historische Vorbilder

| Vorbild | Was man sieht | Was wir übernehmen |
|---|---|---|
| **RAF Operations/Filter Room (Dowding-System, 1940)** | Großer Kartentisch mit Planquadrat-Gitter; Plotterinnen schieben mit langen **Rechen** Holzblöcke („Raids“) über die Karte; auf dem Block steckende **Täfelchen** mit Raid-Nummer, geschätzter Anzahl („20+“) und Höhe; farbige **Pfeile** zeigen die Bahn; an der Wand die **Sektoruhr** mit roten, gelben und blauen 5-Minuten-Dreiecken – Pfeil/Täfelchen bekommen die Farbe des Zeitabschnitts, in dem sie gesetzt wurden, so sieht man das Alter einer Meldung auf einen Blick; dazu die „Tote“-Tafel mit dem Zustand der Staffeln. Quellen: [Sector clock (Wikipedia)](https://en.wikipedia.org/wiki/Sector_clock), [Plotter (RAF)](https://www.wikiwand.com/en/articles/Plotter_(RAF)), [Plotting Block, Hostile Raid – RAF Museum](https://collections.rafmuseum.org.uk/collection/object/object-73660), [Sector Room Clock – RAF Museum](https://www.rafmuseum.org.uk/support-us/adopt/sector-room-clock/), [Dowding system](https://wikipedia.com/wiki/Dowding_system) | Feindverbände als **Holzblock mit Zahl-Täfelchen** (grobe Anzahl aus dem Plot: „~6“, „8–12“), **Kurs-Pfeil**, Alter als **Farbe des Zeitabschnitts** (5-Minuten-Sektoren wie an der Uhr) und Verblassen; **Wanduhr mit Farbsektoren** als Partieuhr. |
| **Deutscher Gefechtsstand / Fluko (späte 1930er)** | Lagekarte mit Planquadraten, Fähnchen und Stecknadeln, Holz- oder Bleifiguren für eigene Verbände, Meldungen per Telefon von Flugwachen (Beobachtungsposten); ab 1943 der **Seeburg-Tisch**: Mattglasplatte, Lichtpunkte von unten projiziert (spätere Stufe). Quellen: [Seeburg plotting table](https://en.wikipedia.org/wiki/Seeburg_plotting_table), [Seeburg Tisch – cdvandt.org](https://www.cdvandt.org/seeburg-tisch.htm), [Luftwaffe grid reference system](https://aircrewremembered.com/luftwaffe-grid-reference-system.html) | **Schwerpunkt-Fähnchen** (Nadel + Wimpel, S1/S2), **Planquadrat-Gitter** mit Buchstaben/Zahlen am Kartenrand, Beobachtungsposten als Figur, **Telefon** am Tisch ab Tier II; Seeburg-artiger **beleuchteter Tisch** als Tier III. |
| **Kartentisch der 1930er (Stabsquartier)** | Eichentisch mit dicker Platte, Papierkarte mit Messinggewichten an den Ecken, grüne Bankierslampe, Zirkel/Lineal, Aktenmappen mit Reitern, Stempel, Formulare (Befehlsvordrucke), Kreidetafel an der Wand | **Holztisch** mit Bretter-Textur, **Papierkarte** (Relief-Schummerung, Flüsse, Straßen, Gitter, Rahmen, Titelkartusche), **Lampe** (Lichtkegel), **Aktenmappen** als Rollen-Reiter, **Befehlsformular + Stempel** „BEFEHL ERTEILT“, **Kreidetafel** für Kriegskraft. |

### Lesbarkeit im Spiel
- Freund/Feind doppelt kodiert: **Farbe** (Blau/Rot aus `Nations.COLORS`, gedeckt wie lackiertes Holz) **und Form**:
  eigene Figuren auf **quadratischem Sockel**, Feindfiguren auf **rundem Sockel** mit rotem Ring. Farbenblinde Spieler
  unterscheiden über Sockel/Form; Feindverbände haben zusätzlich das Zahl-Täfelchen.
- Alter des Wissens: Feindfiguren verblassen zur Holzfarbe (`StrategyMap.fade_for`, 30 min), ab 10 min steckt ein
  weißer **„veraltet“-Zettel** daneben. Plots (Luft) bekommen die Farbe des 5-Minuten-Sektors der Uhr (Rot/Gelb/Blau).
- Unsicherheit: Feindverbände (Plots) zeigen nur die grobe Anzahl (`Plot.count_text()`), Höhe als Wort (tief/mittel/hoch).
- Bei 1080p: Formulare ≥ 17 px, Kopfzeilen 20 px; Text dunkle Tinte auf Papier (Kontrast > 7:1); Figuren mindestens
  ~18 px hoch in der Gesamtansicht; Beschriftung nur beim Heranzoomen oder bei Auswahl (Info-Kärtchen).

### Bedienung Maus + Controller
| Was | Maus/Tastatur | Controller |
|---|---|---|
| Mappe (Rolle) wechseln | Klick auf Mappenreiter | LB / RB |
| Rolle übernehmen/abgeben | Klick „Übernehmen“ im Mappenkopf | Y |
| Karte schwenken | rechte Maustaste ziehen | linker Stick |
| Kamera senken/heben (Zoom) | Mausrad | LT / RT |
| Figur wählen | Linksklick auf Figur | Kreuz ← / → (nächste Figur, Kamera fährt hin) oder A in der Kartenmitte |
| Befehl (Formular) wählen | Klick | Kreuz ↑ / ↓ |
| Befehl erteilen | Klick → Stempel | A → Stempel |
| Rückgängig (30 s) | Zettel „Widerruf“ in der Mappe anklicken | Kreuz ↑↓ auf den Zettel, A |
| Schließen | Esc / „Schließen“ | B |
| Mappe auf/zu (Lagetisch, M4.7) | M / „Mappe aufklappen“ / Reiter anklicken | Y (LB/RB und Kreuz ↑↓ öffnen ebenfalls) |

**M4.7 (PO 23.12.):** Am Lagetisch startet die Mappe **zugeklappt** (nur Reiter), die Karte nutzt die ganze Breite; sie
geht von selbst auf, sobald eine Abstimmung läuft oder ein KI-Vorschlag neu vorliegt. Lagerzeilen stehen nur noch in der
Schreibstube. Anlagen-Figuren stehen fest (rücken nur einander aus), nur Kolonnen und Feindverbände weichen aus.

## 2. Ablauf am Tisch (Rollen)
1. Spieler geht an den Tisch, **E halten** (A). Die Kamera schwenkt vom Spielerblick auf den Tisch (0,8 s, weich),
   die Lampe geht an, Figuren werden „vom Plotter“ nacheinander auf die Karte gesetzt.
2. Am Tischrand liegen **vier Aktenmappen** (Einsatzleiter, Nachschub, Platzleitung, Werkstatt). Jeder Reiter zeigt,
   wer die Rolle führt: „KI“, „Sie“ oder ein Mitspieler. Die offene Mappe zeigt oben die **Rollenkarte**:
   „Ihre Rolle: Werkstatt – Sie führen“ bzw. „Die KI führt diese Rolle – Y/Übernehmen, um selbst zu planen“ und
   eine Zeile **„Was Sie hier tun können“** (je Rolle ein Satz).
3. Befehle sind **Formulare** (Vordruck mit Gruppe, Befehlstext, Kosten). Erteilen = **Stempel „BEFEHL ERTEILT“**
   (rot, schräg, kurze Animation); abgelehnt = Stempel „ABGELEHNT“ mit Grund (z. B. zu wenig Befehlspunkte).
4. Erteilte Befehle erscheinen 30 s lang als **Widerruf-Zettel** mit Restzeit (`RoleDesk.undoable_for`).
5. **KI-Vorschlag** liegt als handschriftlicher **Notizzettel** oben auf der Mappe (wie bisher übernehmbar,
   „KI-Vorschlag erneuern“).
6. **Kriegskraft** und Feindschätzung auf der **Kreidetafel**, **Partieuhr** als Wanduhr mit Farbsektoren,
   Befehlspunkte als Kreidestriche (nur Einsatzleiter).
7. Figur anklicken → **Info-Kärtchen** (Karteikarte) neben der Figur: Name, Zustand, „Stand: vor 12 min“,
   Unsicherheit, und die Befehle der Mappe beziehen sich auf die Auswahl (Schwerpunkt, Kopfgeld …).

## 3. Epochen-Stufen des Tisches (Datenmodell `TableEpoch`)

| Stufe | Freischaltung | Aussehen | Bedienung/Inhalt |
|---|---|---|---|
| **Tier I – „Kartentisch“** (jetzt) | Start | Eichentisch, Papierkarte mit Messinggewichten, Holzfiguren, Bankierslampe, Kreidetafel, Zettel, Wanduhr | wie oben |
| **Tier II – „Plotting-Board“** (vorbereitet, Grundzüge gebaut) | Forschung `tier2` (Übergang Tier II) **oder** künftiges Einsatzleiter-Upgrade `planning_table_2` | Plexiglas-Platte über der Karte (Glanz), Plotter-**Rechen** am Tischrand, Telefon, Figuren lackiert mit Messing-Täfelchen | Plots aktualisieren schneller sichtbar (Animationen kürzer), Telefon-Symbol bei neuen Meldungen |
| **Tier III – „Lagetisch beleuchtet“** (nur Daten) | spätere Epoche (Radar-Forschung) | Mattglas von unten beleuchtet (Seeburg-artig), Lichtpunkte statt Holz, Radar-Plot-Linien | Kurs-Spuren, Zeitmarken je Plot |

Datenmodell (`ui/strategy/table3d/table_epoch.gd`): je Stufe `{id, name, paper_tint, glass, light_color, figure_style,
lamp, phone, rake, slide_s}`; `TableEpoch.tier_for(nation_economy)` liest **nur** den Forschungsstand
(`Research.is_done(&"tier2")` bzw. künftig `&"planning_table_2"`) – keine neue Logik, kein neuer Forschungsknoten.
Das Einsatzleiter-Upgrade „Planungstisch“ (Entscheidungslog 22.11.2026) hängt sich später als Knoten
`planning_table_2` ein; `TableEpoch.UPGRADE_NODES` kennt den Namen schon.

## 4. Technik

- `PlanningTable` (unverändert Interactable/Signale) entscheidet beim Öffnen nach Einstellung
  `planungstisch = 3d | einfach`: 3D → `TableView` (Unterklasse von `StrategyMap`: gleiche Logik, Befehle, Reiter,
  Controller-Kette; nur Zeichnen, Projektion und UI neu) + `PlanningTable3D` (Szene); einfach → alte `StrategyMap`.
- `PlanningTable3D` (Node3D am Tisch in der Halle): Tischmodell (Platte, Zarge, gedrechselte Beine, Bretter-Textur aus
  Poly Haven `bretter_col_1k`), Papierkarte (`PaperMap`: einmalig in einen SubViewport gezeichnet – Relief aus
  `MapRelief`, Flüsse/Straßen wie die Kniekarte, Planquadrate A–H/1–8, Rahmen, Kartusche; Papierfaser-Rauschen
  prozedural), Messinggewichte, Lampe (SpotLight mit Schatten aus), eigene Kamera (Schwenk aus Spielerkamera),
  Figuren.
- `TableFigures`: `figures_for(view, now)` → reine Daten (headless prüfbar); Darstellung: je Figurenart ein
  `MultiMeshInstance3D` (Farbe je Instanz), Beschriftungen als wenige `Label3D` nur bei Auswahl/Nähe. Bewegung:
  Figur hebt 1,5 cm an, gleitet 0,5 s, setzt ab (Plotter schiebt).
- Leistung (GTX 1660): < 15 Draw-Calls für Figuren, Karte 2048² einmal gerendert, ein SpotLight ohne Schatten, keine
  Transparenz außer Zetteln; Tisch-Szene nur sichtbar, solange der Tisch offen ist (Modell in der Halle bleibt sichtbar,
  Figuren werden nur bei offenem Tisch aktualisiert).

## 5. Umsetzungsstand (Branch tisch-3d)

| Teil | Stand |
|---|---|
| Tier I Kartentisch (Tisch, Papierkarte, Lampe, Requisiten, Figuren, Aktenmappe, Vordrucke, Stempel, Sektoruhr, Kreidetafel, Info-Kärtchen, Kamera-Schwenk) | gebaut |
| Tier II Plotting-Board (Plexiglas, Rechen, Telefon, lackierte Figuren, kürzere Plotter-Animation) | Grundzüge gebaut, an Forschung `tier2` gekoppelt |
| Tier III beleuchteter Lagetisch | nur Daten (`TableEpoch.TIERS[3]`) |
| Einsatzleiter-Upgrade „Planungstisch“ als Forschungsknoten | offen (Name `planning_table_2` reserviert; Knoten anlegen = Balancing-Entscheidung) |
| Sektorfarbe der Uhr auf Plot-Täfelchen | offen (Plots verblassen nach Alter; Farbsektor als nächster Schritt) |
| Eigene Staffeln in der Luft als Figuren | offen (eigene Flugzeugpositionen sind am Tisch bisher nicht Teil von `NationView`) |
| Beobachtungsposten als Figur | offen (es gibt noch keine Posten-Objekte in der Wirtschaft) |
| Rückfall 2D-Karte (Einstellung) | gebaut |

Bilder: `docs/screens_tisch/` (vorher: `tisch_vorher_*.png`, nachher: `tisch_0…6_*.png`), erzeugt mit `tools/screenshot_tisch.gd`.
