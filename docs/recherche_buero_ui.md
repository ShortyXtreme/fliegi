# Recherche: Übersichtliche Büro-Pulte (Forschung, Nachschub, Rollen) – M4.13

Stand 01.01.2027 · Anlass: PO-Wunsch 01.01. („Bereich im Büro zu unübersichtlich … Forschung mit kleinen Bildern in
Ordnern, Auflistung besser/schlechter, Kolonnen organisieren … schöner, leichter, übersichtlicher“).
Methode: Websuche und Abruf der Quellen unten (Entwickler-Tagebücher, Wikis, Fach-Artikel, Spielerforen). Wo eine Quelle
nur Teilaspekte belegt, ist das vermerkt; eigene Einschätzungen aus der Spielpraxis sind als solche gekennzeichnet.

## 1. Wie andere Spiele es lösen

| Spiel | Forschung / Technik | Logistik / Linien | Was wir übernehmen |
|---|---|---|---|
| **Hearts of Iron IV** | Technik-Baum je Bereich (Infanterie, Luft, Industrie …), Spalten nach Jahr, Forschungsplätze; Wirkung als Zahlen im Tooltip; Vorsprung vor dem Jahr kostet mehr. Dev-Tagebuch „Tech changes“: Module freischalten vs. passive Boni, Forschungstempo +15 % ([Dev Diary](https://admin-forum.paradoxplaza.com/forum/developer-diary/hoi4-dev-diary-tech-changes.1146082)). HOI IV gilt als „far simpler to understand“ als HOI III, dessen verschachtelte Menüs und Symbolwust kritisiert wurden ([PC Gamer](https://www.pcgamer.com/uk/hearts-of-iron-iv-streamlined-ww2-strategy)). | Nachschub als Kartenlage (hier nicht Thema) | **Ordner je Bereich**, Wirkung **als Zahl**, nur wenige Ebenen. |
| **Imperator/Paradox allgemein** | Spieler: Bäume „look very confusing“, gleiche Wirkung in verschiedenen Bäumen, Suche schwach, Voraussetzungen stolpern; Vorschlag: Umschalter „ganzer Baum ↔ nur Verfügbares“ ([Paradox-Forum](https://admin-forum.paradoxplaza.com/forum/threads/technology-system-in-2-0-is-too-confusing.1472225)). UI-Feedback: zu kleine/geschrumpfte Schrift, echtes Minuszeichen statt Bindestrich, ungleiche Ränder ([Paradox-Forum UI](https://admin-forum.paradoxplaza.com/forum/threads/ui-issues-and-feedback.1747407/latest)). | – | **Verfügbares zuerst**, Voraussetzungen sichtbar, **echtes „−“**, Schrift nie schrumpfen. |
| **Stellaris** | Kein sichtbarer Baum: je Bereich (Physik, Gesellschaft, Technik) **drei Karten** zur Wahl, seltene Karten markiert ([Dev Diary 11](https://forum.paradoxplaza.com/forum/developer-diary/stellaris-dev-diary-11-research-technology.893377/)). | – | **Karteikarten** mit wenigen Kennzahlen; Seltenes/Meilenstein markiert. |
| **Civilization VI** | Zeitalter-Spalten, Linien zu Voraussetzungen, Symbole der Freischaltungen auf der Karte; die beliebte Mod „Better Tech Tree UI“ ergänzt ~100 Symbole für Boni – mehr Info **auf** der Karte statt im Tooltip ([CivFanatics](https://forums.civfanatics.com/resources/better-tech-tree-ui.26769)). | – | **Kleine Symbole/Skizzen auf der Karte**, Abhängigkeiten als **einfache Linien**. |
| **Factorio** | GUI-Update: Forschungs-Warteschlange mit Fortschritt auf der Karte **und** im Baum, Status farbcodiert (gelb verfügbar, orange eingereiht, rot gesperrt, grün erforscht), „nüchterner Look, der auf das Wesentliche lenkt“, Kontrast nach WCAG, Schrift +2 pt ([FFF #238](https://cf-www.factorio.com/blog/post/fff-238)). | Züge (hier nicht geprüft) | **Vier Zustände mit festen Farben**, Fortschrittsbalken, **+2 pt Schrift**, Kontrast. |
| **War Thunder** | Modifikationen je Maschine in Gruppen **Flugleistung / Überlebensfähigkeit / Bewaffnung**, vier Stufen; jede mit kurzem Wirkungstext ([Wiki Modifications](https://wiki.warthunder.com/Modifications)). (Eigene Spielerfahrung: Werte-Karte zeigt Vorher/Nachher mit grün/rot.) | – | Ordner nach **Wirkungsbereich**; **besser/schlechter je Wert**. |
| **IL-2 Great Battles** | Spieler kritisieren vor allem Bedienbarkeit: Ausrüstung/Bewaffnung ändern umständlich, lange Listen ohne Gruppen, fehlende Beschreibungen von Munition/Einstellungen, verwirrende Waffennamen ([IL-2-Forum](https://forum.il2sturmovik.com/topic/80531-any-plans-to-overhaul-the-ui)). | – | **Gruppieren**, **jede Waffe mit Werten erklären**, kurze Klickwege. |
| **Rule the Waves / Highfleet** | Highfleet: Oberfläche als „kleines Museum, in dem man alles anfassen darf“ (Knöpfe, Geräte) – stark immersiv, aber schwer zu lernen; der Entwickler nennt das Tutorial im Nachhinein zu kurz ([Game Developer](https://gamedeveloper.com/design/designing-i-highfleet-i-a-strategy-game-with-heavy-machinery-and-twirling-knobs)). Rule the Waves: Entwurfsblatt als dichte Tabelle (Dev-Tagebuch [Matrix](https://www.matrixgames.com/news/rule-the-waves-3-dev-diary-3-ship-design), nicht im Detail abgerufen). | – | Zeitstil ja, aber **Erklärung am Feld** (Erklärzeile), nicht im Handbuch. |
| **Foxhole** | – | Logistik ist Spielerarbeit; 1.800 Spieler unterschrieben 2021/22 einen offenen Brief wegen Belastung der Logistik-Rolle ([PC Gamer](https://www.pcgamer.com/logistics-players-in-mmo-wargame-foxhole-go-on-strike)); Reserve-Lager mit Code, Sichtbarkeit, Ablauf-Warnung 15 min vorher ([Wiki](https://foxhole.wiki.gg/wiki/Reserve_Stockpile)). | **Warnung vor dem Leerlaufen** statt Überraschung; Logistik darf keine Klickarbeit sein. |
| **OpenTTD / Transport Fever 2** | – | OpenTTD-Entwickler: Auftragslisten und Fahrpläne sind eine „dense wall of text“, Anlegen ist „tedious“; TF2 zeigt Stationsnamen als Text **plus Symbole** für Ladung/Verhalten, ohne wiederholte Vorsilben ([OpenTTD-Diskussion #9551](https://github.com/OpenTTD/OpenTTD/discussions/9551?sort=top)). Fahrplan mit Verspätungszähler ([OpenTTD-Wiki](https://wiki.openttd.org/en/Manual/Timetable)). | **Fahrplan als Zeilen Start → Ziel mit Symbolen**, Verspätung/ETA, kein Textbrei. |
| **Anno 1800** | – | Handelsroute: Stationen, Waren je Station laden/entladen, mehrere Schiffe je Route, Übersicht der häufigsten Waren, Linie zwischen Stationen auf der Karte; dazu **einfache** Charter-Route (eine Ware, eine Richtung) ([Anno Union](https://www.anno-union.com/?p=9764)). | **Vorlage (einfach) + Feinregler**; Route als Linie. |
| **Ostriv** | – | (Nicht belastbar gefunden – ausgelassen.) | – |
| **Company of Heroes 3** | Spieler-Analyse: gesperrt sieht aus wie „zu teuer“, aktive Hervorhebung zu schwach, Symbole aus großen Bildern geschrumpft, uneinheitliche An/Aus-Logik; Vorschlag: Zustände klar trennen, Symbole für Symbolgröße zeichnen, weniger Tooltip-Abhängigkeit ([CoH-Forum](https://community.companyofheroes.com/coh-franchise-home/company-of-heroes-3/forums/9-coh3-feedback/threads/3645-ui-and-icons-a-ux-analysis)). | – | **Gesperrt ≠ zu teuer**, **Skizzen in Symbolgröße gezeichnet**, starke Markierung. |
| **Crusader Kings III (Konsole)** | Controller-Umsetzung: oberste Menüs auf die Schultertasten, **LB/RB wechseln Unterreiter**, Steuerkreuz für Menüs, keine virtuelle Maus, **Tastenhinweise unten** für den aktuellen Zusammenhang ([Paradox CK3 Console DD 3](https://www.paradoxinteractive.com/games/crusader-kings-iii/news/ck3-console-dev-diary-3-uiux-and-controls)). | – | **LB/RB = Reiter**, Kreuz = Felder, **Tastenleiste unten**. |

### Allgemeine Quellen
- Strategie-UI „Dos and Don’ts“: Befehle und Infos **an einer Stelle** bündeln, großes Bild und Detail **ohne Umblättern**, jede Taste auch als sichtbarer Knopf, Tasten im UI zeigen, Forschungswirkung und Werte **gestuft** zeigen, wichtige Ereignisse nicht unbemerkt lassen ([Game Developer](https://www.gamedeveloper.com/design/ui-strategy-game-design-dos-and-don-ts)).
- Diegetische Oberflächen: Immersion und Tempo, aber Lesbarkeit/Barrierefreiheit leiden; Dead Space zeigt nur 3–4 Dinge; Empfehlung: nur das Wichtigste zeigen, nicht-diegetische Hilfe anbieten, Beschriftungen/Symbole ergänzen ([Indieklem](https://indieklem.substack.com/p/19-the-diegetic-dilemma-benefits)). Firewatch: Papierkarte trägt die Stimmung, sparsame nicht-diegetische Hilfen (Symbole, Textmarken) halten Spieler im Spiel ([Game Developer](https://gamedeveloper.com/design/how-firewatch-s-ui-enhances-player-immersion)).

## 2. Was Spieler loben und kritisieren (Zusammenfassung)

| Thema | Lob | Kritik |
|---|---|---|
| Lesbarkeit | nüchterne Flächen, Kontrast, größere Schrift (Factorio) | geschrumpfte Schrift, Bindestrich statt Minus (Paradox), Textwände (OpenTTD) |
| Vergleichbarkeit | Zahlen direkt auf der Karte, Symbole (Civ-Mod) | gleiche Wirkung an verschiedenen Stellen, kein Vergleich (Paradox), fehlende Werte (IL-2) |
| Klickwege | Warteschlange/Knopf direkt an der Karte, keine Pop-ups (Factorio) | Anlegen von Fahrplänen mühsam (OpenTTD), Ausrüstung ändern umständlich (IL-2) |
| Controller | Schultertasten = Reiter, Kreuz = Menü, Tastenhinweise unten (CK3) | virtuelle Maus (von CK3 bewusst verworfen) |
| Diegetisch vs. lesbar | Papierkarte/Geräte tragen Stimmung (Firewatch, Highfleet) | schwer lernbar ohne Erklärung am Feld (Highfleet), zu viel auf einmal (Dead Space-Regel 3–4) |
| Zustände | feste Farben je Zustand (Factorio) | gesperrt sieht aus wie zu teuer, schwache Markierung (CoH 3) |

## 3. Gestaltungsregeln für Flugkern (späte 1930er, Papier/Mappen/Karteikarten – lesbar, Maus + Tastatur + Controller)

1. **Ein Schema an jedem Pult:** oben *Lage-Kurzfassung* (3–5 Kennzahlen mit Trendpfeil ▲▼►), links *Reiter* (Ordner der
   Akte), Mitte *Blatt*, rechts *Detail/Vergleich* zum markierten Feld, unten *Tastenleiste* + *Erklärzeile*. (Dos & Don’ts, CK3)
2. **Wichtigstes zuerst, höchstens 3–5 Dinge oben:** Kennzahlen statt Sätzen; Warnungen (rot) stehen vor Routine. (Dead-Space-Regel)
3. **Gleiche Bedienung überall:** ↑↓←→/Steuerkreuz = Feld, Enter/A = ausführen, Esc/B = zurück (erst Hand leeren, dann
   schließen), Bild↑↓/LB RB = Reiter, Tab = Feld weiter. Tasten stehen unten als Stempelleiste. (CK3)
4. **Erklärzeile statt Textwand:** Jedes Feld hat einen Satz „was passiert, wenn …“; er erscheint unten und als Tooltip.
   Das Hilfe-Absatzpaket oben in der Mappe entfällt. (Highfleet, Firewatch)
5. **Forschung in Ordnern nach Wirkungsbereich:** Zelle & Motor · Bewaffnung · Nachschub & Werke · Platz & Flak ·
   Schule & Sanität · Meilensteine. (War Thunder, HOI IV)
6. **Jede Forschung eine Karteikarte:** kleine, für die Kartengröße gezeichnete Skizze (Tuschestrich, prozedural), Name,
   Kosten, **Dauer beim jetzigen Tempo**, Voraussetzungen, Fortschrittsbalken. (Stellaris, Civ, CoH)
7. **Vier Zustände, feste Zeichen und Farben:** *gesperrt* (grau, Schloss), *verfügbar* (Tinte, offen), *läuft* (blau,
   Balken), *erforscht* (grüner Stempel „ERFORSCHT“). Gesperrt nennt den Grund („braucht 12,7 mm“). (Factorio, CoH)
8. **Besser/schlechter mit Zahlen gegenüber dem jetzigen Stand:** grün ▲ / rot ▼, immer Wert alt → neu und Änderung in %;
   Nachteile nur, wenn die Simulation sie wirklich hat (z. B. Kadenz, Schuss je Gurt) – sonst „keine Nachteile; bindet das
   Institut ~N min“. Echtes Minuszeichen „−“. (War Thunder, Paradox-Kritik)
9. **Vergleich zweier Karten:** eine Karte „zum Vergleich anheften“, dann zeigt das Detailfeld beide Spalten nebeneinander.
   (Paradox-Kritik „was soll ich wählen?“)
10. **Abhängigkeiten als einfache Linien,** Verfügbares zuerst; kein Riesenbaum. (Paradox-Vorschlag, Civ)
11. **Nachschub als Fahrplan:** Zeile je Kolonne *Start → Ziel · Ladung · Lkw · Ankunft · Risiko* mit Symbolen statt Sätzen.
    (TF2, OpenTTD)
12. **Kolonne in drei Schritten:** Vorlage wählen → Ziel anklicken → Ladung per Regler → Abfahrt (Stempel). Vorlage „nach
    Bedarf“ ist die Voreinstellung. (Anno Charter-Route)
13. **Lager als Balken mit Mindestmarke, Warnung vor dem Leerlaufen:** „Flugbenzin Tanklager in 12 min leer“ aus dem
    gemessenen Verbrauch, rot ab unter 15 min. (Foxhole-Ablaufwarnung, Dos & Don’ts)
14. **Symbole immer mit Legende** am Blattfuß; keine Farbe allein trägt Bedeutung (Zeichen + Farbe). (CoH-Analyse)
15. **Lesbarkeit vor Zeitstil:** Schreibmaschine mindestens 12 px bei 720p (skaliert mit der Höhe: 1080p ×1,35,
    1440p ×1,8), dunkle Tinte auf hellem Papier (Kontrast ≥ 7:1), Markierung als kräftiger Blaustift-Rahmen. (Factorio/WCAG)

## 4. Folgen für die Umsetzung (M4.13)
- `WorkplacePanel`: Kopfleiste (Kennzahlen, `BueroKpis`), Reiterleiste links (Blätter der Akte, LB/RB), Detailkarte rechts
  über der Mappe (`item.detail` der markierten Stelle), Tastenleiste und Erklärzeile unten (`item.hint`).
- `ResearchCatalog`: Ordner, Skizzen, Zustand, Dauer, besser/schlechter aus echten Daten (Waffenwerte aus `WeaponDef`,
  Lkw je Kolonne aus den Regeln, Multiplikatoren aus den Knoten) – reine Anzeige.
- Schreibstube: Blatt „Fahrplan“ (Zeilen, Engpass-Warnungen) und „Kolonne anlegen“ (drei Schritte), Lagerbalken mit
  Mindestmarke und Reichweite in Minuten (aus `StockHistory`, nur Anzeige).
- Keine Regel/Balance geändert; alle Befehle weiter über `Workplace.request` → `ServerRequests`/`RoleService`.
