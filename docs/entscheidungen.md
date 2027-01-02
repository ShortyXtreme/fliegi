# Entscheidungslog (Kopie aus dem Projekt, Stand 28.11.2026)

Wird vom Projektleiter gepflegt; maßgeblich ist die Projektversion.

| Datum | Entscheidung |
|---|---|
| 31.10.2026 | Plattform: PC / Steam, eigenständige .exe |
| 31.10.2026 | Team: rein Claude-Agenten; Mensch = Product Owner + Tester |
| 31.10.2026 | Engine: Godot 4 |
| 31.10.2026 | Genre: Luftkampf; Kernfeature: Bodenbetrieb selbst machen, möglichst wie echt |
| 31.10.2026 | Grafikstil B (PBR, Tarnanstrich, leichte Abnutzung) |
| 31.10.2026 | Multiplayer: Jäger = 1 Spieler, Bomber = mehrere Spieler (Crew-Positionen); KI besetzt freie Positionen/Rollen |
| 31.10.2026 | Epoche: Fortschritt über Forschung inkl. Infrastruktur (Personal, Hallen, Piste, Treibstoff, Waffen) |
| 31.10.2026 | Eingabe: Maus+Tastatur und Xbox-Controller |
| 31.10.2026 | Kein Missions-Kern: dynamischer Krieg gegen/mit Nationen, die parallel bauen und forschen; Ziel: gegnerische Entwicklung stören |
| 31.10.2026 | PvP möglich (verschiedene Nationen); nicht-fliegende Rollen von Spielern übernehmbar |
| 31.10.2026 | **Grundregel: Jeder kann jederzeit fliegen, muss aber nicht.** Fliegt ein Rolleninhaber, führt die KI seine Rolle mit eingestellter Automatik |
| 31.10.2026 | Partielänge 1–3 h, keine persistenten Welten; Tempo als Lobby-Einstellung |
| 01.11.2026 | Bodenbetrieb: Third-Person + Ego, 3 Realismusstufen, Reparatur light, Fahrzeuge selbst fahren, Bomben später, Alarmstart |
| 07.11.2026 | Auslieferung in Paketen (Code/Modelle/Karte/Audio, je ≤ 30 MB) |
| 22.11.2026 | Bodenpersonal rekrutieren/ausbilden (M4+): besseres Personal ist bei Handgriffen schneller; Tankdauer hängt nur von Ausrüstung ab (Pumpen, Tankwagen, Munitionswagen) |
| 22.11.2026 | **M4 Grundrichtung:** Wirtschaft Variante A (klare Kette, Schlüsselziele) + Konvoi-Kern aus C. Prinzipien aus recherche_m4_rollen.md (Wirkung in Sekunden sichtbar, entscheiden statt schleppen, eigene Ressource je Rolle, Ereignis alle 2–4 min, Kettenkredit/Bilanz für Nicht-Flieger). Anfragen per Funk zwischen Rollen. |
| 22.11.2026 | **Rollenkatalog:** Einsatzleiter (koordiniert/plant, wichtige Entscheidungen im Team), Nachschub (Logistik + Wirtschaft), Platzleitung (Bau + Luftverteidigung), Werkstatt & Bodenpersonal (Tanken/Munition/Reparatur, schwere Reparaturen, Umbauten, Ausbildung, Forschung/Entwicklung), Aufklärung & Nachrichten (Fotos, Funk abhören, Ziele aufdecken, Vorwarnung), Piloten. Welche in M4 voll spielbar sind, legt Plan M4 fest. |
| 22.11.2026 | **Upgrades je Rolle:** Nachschub: Tankwagen, Konvois, Lager; Platzleitung: Flak, Beobachtungsposten/Radar, Piste/Hallen; Werkstatt: Ausbildung, Pumpen, Werkzeug, Munitionswagen; Aufklärung: Kameras, Funkhorchdienst; Einsatzleiter: Funkreichweite, Planungstisch. Der Rolleninhaber (Spieler oder KI) entscheidet. |
| 22.11.2026 | Zweige/Unterordnung: Spieler können sich einem Rollen-Zweig als Helfer unterordnen |
| 22.11.2026 | Fliegen vs. Rollenarbeit: aus der Luft nur Befehle/Anfragen per Funk (ggf. erst mit Funk-Upgrade). Wichtige Planungen am Boden in der Halle (Planungs-/Kartentisch) |
| 22.11.2026 | Funkgerät (M3.5) mit Kanälen per Zahlentasten; später ein Kanal je Rolle: Spieler-Rolle → Anfrage an den Spieler, sonst antwortet die KI. Tastenbelegung frei. |
| 22.11.2026 | Realismus HUD: keine Lagerbestände im Bild (nur für den Zuständigen), keine Fortschrittsbalken, grobe Funkmeldungen, „Status?“ |
| 04.12.2026 | **Engine bleibt Godot 4.** Unreal Engine 5 (inkl. Unreal-MCP-Plugin) geprüft und verworfen: Neustart bei null, Editor/Builds an den PC gebunden, Binär-Assets schwer für Agenten. Stattdessen großer Grafik-Durchgang in Godot (Licht, Wolken, Boden, Assets) nach M3.17. |
| 05.12.2026 | **Reihenfolge:** M3.17 testen → Fehlerkorrekturen M3.18 → **M4 (Mechanik) zuerst**; parallel nur Grafik-Schritt 1 (Licht/Farbe/AA) und 1-Tag-Wolken-Prototyp. Großer Grafik-Durchgang (Wolken, Schatten, Gelände, Materialien) **nach M4**. |
| 05.12.2026 | **Schadensmodell:** Bauteil-/System-Schadensmodell nach recherche_schadensmodell.md (Geschossarten, Kühler/Öl/Seile/Pilot, Löcher, Bauteil-Abtrennung). Arcade gleich hart wie Realistisch; Tier I: MGs, 12,7 mm und 20 mm per Forschung; drastische Darstellung erlaubt (abschaltbar). |
| 05.12.2026 | **M4-Vertrag – Antworten:** Startwissen nur grobe Richtung des Gegners (auch Flugplatz entdecken, symmetrisch für KI); feindliche Kriegskraft am Planungstisch als grobe Schätzung aus Aufklärung; keine Maschine frei → KI-Piloten ablösen, sonst Rolle am Boden. |
| 19.12.2026 | **Agenten-Modelle nach Aufgabe (PO-Wunsch, Limit sparen):** Recherche, Doku, Tests, Routine-Fehler, Build/Merge-Prüfung → Sonnet (mittlere Stufe); einfache Such-/Prüfaufgaben → Haiku; nur schwere Architektur/Physik/Integration → Opus. |
| 19.12.2026 | **Kniekarte im Flug (PO-Antwort K4):** kleine Papierkarte im Cockpit-/Verfolgerblick – eigener Platz, Gelände, Straßen, Flüsse, bekannte Ziele aus dem Wissen der eigenen Nation, Schwerpunkte; **ohne eigene Position**. Nur im Arcade-Flug darf die Option „Kniekarte: eigene Position“ sie zusätzlich zeigen (Standard aus). Taste O (frei belegbar), Controller B halten + Y. Das passt zur Realismus-HUD-Linie: im Flug nur das, was die Nation weiß; Lagerzahlen bleiben dem Tisch. |
| 19.12.2026 | **Funk im Flug (M4.3, Zusage aus 05.12. „im Flug nur funken“):** Funkgerät im Flugzeug mit Tab / Controller L3 (linken Stick drücken), Kanäle 1–8 in Seiten mit ←/→ (LB/RB), nur Befehle und Anfragen; Antworten der Kanäle 5–8 grob als Textzeile. Bodenpersonal (Kanal 1–4) kann in der Luft nur „Status?“/„Wetter?“. Offenes Funkgerät sperrt im Flug Pfeiltasten und LB/RB/Kreuz/A/B für das Flugzeug (Knüppel bleibt); keine Überschneidung mit Trimmung (B halten + Kreuz), Gas, Fahrwerk, Notausstieg. L3 war Treffer-Debug (jetzt F3/Share). |
| 19.12.2026 | **Umschauen mit dem rechten Stick (PO-Antwort K5):** Freelook per rechtem Stick/Maus in Verfolger- und Cockpitkamera, Rückkehr nach Loslassen auch bei Maus-Zielsteuerung. Ein beim Auslenken mitgeklickter R3 (Zoom) zoomt und resettet den Blick nicht mehr. |
| 20.12.2026 | **Lagetisch + Arbeitsplätze:** Lagetisch (3D) = gemeinsames Lagebild und Ort großer Entscheidungen (Abstimmung bei Lagebesprechung); Rollenarbeit an eigenen Arbeitsplätzen im Zeitstil, getrennt aber kurze Wege (Gefechtsstand mit Lagetisch/Nachschub/Aufklärung, Werkstatt in der Halle, Platzleitung im Turm, Piloten im Bereitschaftsraum); Rollenwahl am Steckbrett am Eingang; Aufklärung muss Ziele auf den Lagetisch stecken; Anforderungen per Laufzettel/Telefon. Details: docs/arbeitsplaetze_konzept.md |
| 21.12.2026 | **Änderung Arbeitsplätze:** Kein eigenes Gefechtsstand-Gebäude und keine verteilten Orte – **alle Arbeitsplätze als Tische in der Halle rund um den Planungstisch** (abgegrenzter Bereich, Halle bleibt für Flugzeuge nutzbar); Steckbrett in der Halle. Übrige Regeln vom 20.12. bleiben. |

| 25.12.2026 | Hallen + Flugzeuge (PO) | Flugzeuge stehen am Start und nach Neubau in den verschiedenen Hallen des Platzes und müssen hinausgeschleppt werden (KI per Befehl oder selbst ziehen). Der Gefechtsstand (Tische, Steckbrett, Lagetisch) zieht aus der Flugzeughalle in einen Büro-Anbau hinten an der Halle. Halle aufräumen: Lampen hängen an Trägern/stehen auf Tischen, nichts „hineingeworfen“. |
| 25.12.2026 | Forschungs- und Bewaffnungstafel (PO-Zusatz) | Im Büro-Anbau: Forschungstafel (erforscht/läuft, für alle lesbar) und Bewaffnungstafel mit Wunschliste der Piloten. Entscheidet die Rolle Werkstatt & Bodenpersonal (Vertrag: `SET_LOADOUT` gehört der Werkstatt) am Werkstattbüro (Blatt „Wünsche“: bestätigen/anderer Satz/ablehnen mit Grund Lager/Forschung); KI-Werkstatt nach Lager und Forschung. Wirksam bei der nächsten Abfertigung, Rückmeldung an den Piloten. Umgesetzt M4.9. |
| 25.12.2026 | Hallen + Flugzeuge (PO) | Flugzeuge stehen am Start und nach Neubau in den verschiedenen Hallen des Platzes und müssen hinausgeschleppt werden (KI per Befehl oder selbst ziehen). Der Gefechtsstand (Tische, Steckbrett, Lagetisch) zieht aus der Flugzeughalle in einen Büro-Anbau hinten an der Halle. Halle aufräumen: Lampen hängen an Trägern/stehen auf Tischen, nichts „hineingeworfen“. || 25.12.2026 | Anfragen am Controller (PO) | Anfragen (Annehmen / Ablehnen / KI entscheidet) stehen im Funkmenü (im Flug L3, am Boden LB; Kreuz ↑↓ + A), nur solange eine Anfrage offen ist. Tastatur Y/N/U bleibt; die Einblendung nennt die Bedienung des zuletzt benutzten Geräts. Ohne freie Maschine wird Begleitschutz/Aufklärungsflug nicht als erledigt gemeldet. |

| 25.12.2026 | KI-Mitspieler (PO) | 5 Rollen + Melder + Piloten je Nation (Mechaniker mit Namen, bleiben Bodenpersonal); Bereitschaftsrotte wartet an der Maschine; KI befiehlt zuerst auch abseits des Pults (Ortsregel später als Option); Sprechzettel über dem Kopf + Gemurmel/Funkrauschen; Gesprächigkeit als Lobby-Einstellung (Standard normal); nur kosmetische Fehler; Rolleninhaber dürfen **häufig** selbst fliegen (Melder vertritt); **Keine Persönlichkeiten** (PO: „Vergiss die Persönlichkeiten“) – Namen, Dienstgrad, Aussehen und menschliches Verhalten bleiben; Ansprechen-Menü „Komm mit/Hilf hier/Vertritt mich“ jetzt, Rottenflieger später. Annahmen bis zur Antwort: KI vor M5, Animationen vorerst selbst gebaut (kein Download ohne Freigabe), feindliche Personen nur als Figuren ohne Intel, Namen als Platzhalter. Piloten-Karriere-Fragen offen. |
| 25.12.2026 | Piloten-Karriere + Namen (PO) | Namen: zwei fiktive Klangfamilien (Agent erzeugt Listen zur Freigabe). KI: Befehle Komm mit/Hilf hier/Vertritt mich, Rottenflieger später; KI vor M5; CC0-Animationsbibliothek freigegeben (z. B. Quaternius); feindliche Personen nur als Figuren ohne Intel. Karriere: Härtegrad Standard (Arcade/Hart Option); eigenes Gebiet → Bergungsfahrzeug; Gefangenschaft = für Partie verloren, Austausch bei Waffenstillstand; **keine Flucht zu Fuß** (Rettungstrupp oder Gefangennahme, darf nicht lange dauern – Ablauf noch offen); 6 Fähigkeiten ohne Wirkung auf Schaden/Munition/Tempo; **verdienen nur durch Tun**; PvP mild ±12 %, Lobby „aus“; Name frei wählbar mit Vorschlag, Nachfolger „II“; **kein Erbe – Neuer bei null**; Ehrentafel lokal über Partien; Fliegerschule + Sanitätswesen als Forschung ohne Tier-II-Verlängerung; Wrack bergen per Tieflader (eigenes Gebiet, ≥ 15 min); Luftrettung nach M5; gegnerische Asse ab Level 5 im Funk. |
| 25.12.2026 | Rettung Feindgebiet (PO) | Wettlauf eigener Rettungstrupp gegen gegnerischen Suchtrupp; Rettung nur bis 3 km hinter der Front, nach spätestens 4 min gilt der Pilot als gefangen. |
| 31.12.2026 | Bodentexturen: prozedurales Rauschen (PO) | Sichtbare Texturwiederholung am Boden wird mit prozeduralem Rauschen gebrochen (zufällige Versätze/Hex-Tiling, großflächige Farb- und Helligkeitsvariation). Gilt für alle Bodentexturen; Stufe Niedrig bekommt die günstige Variante. |
| 01.01.2027 | Treffer-Bildeffekt (Tester M4.10 „rote Flecken“) | Blutkleckse im Bild ersetzt durch dunkelroten, ausgefransten Randschatten, der in ~6 s abklingt; Bildmitte bleibt frei; weiter über „Drastische Darstellung“ abschaltbar. PO-Bestätigung offen. |

| 01.01.2027 | NobodyWho prüfen (PO) | PO gibt Freigabe: NobodyWho-Plugin (github.com/nobodywho-ooo/nobodywho) und ein kleines lokales Sprachmodell (GGUF) für einen Prototyp herunterladen und prüfen. Nur als Sprechschicht der KI-Kameraden (Funk/Sprechzettel/Befehle in natürlicher Sprache), Entscheidungen bleiben bei der bestehenden KI; optional, abschaltbar; Lizenz EUPL-1.2 prüfen. |
| 02.01.2027 | Büro 3D: Stilrichtung (PO) | Richtung **A „Registratur“** (`docs/buero_3d_konzept.md`): Gegenstände auf dem Tisch, Kamera fährt auf die aufgeschlagene Mappe, Inhalt auf dem Papier. Dazu aus C: Vergleich als zweite Karte **nebeneinander**, **Signalreiter** (Zustandsfarbe) an den Registerlaschen; aus B: **Schriftfeld** Kosten/Dauer/Zustand immer unten rechts. Umbau aller Pulte (Phase 2), alle Funktionen bleiben, Bau-Karte im Lagetisch-Stil. |

## GDD v2 – Durchgang mit Product Owner
| # | Thema | Ergebnis |
|---|---|---|
| 1 | Wirtschaft light (4 Rohstoffe, 4 Zwischen-, 3 Endprodukte + Forschungspunkte, 3 Schadenszustände, begrenzte Bautrupps) | angenommen |
| 2 | Physische Lager an Flugplatz/Flak, Ersatztreibstoff mit Leistungsverlust | angenommen |
| 3 | Faire KI (keine Boni, Angriffe angekündigt, −30 % bei bekannter Technik, Koalitionen gegen Starke) | angenommen |
| 4 | Nations-KI = Summe der Rollen-KIs | angenommen |
| 6 | Budget-Anträge: Einsatzleiter entscheidet, bei Ablehnung Abstimmung möglich; Abstimmung für Kapitulation/Waffenstillstand/Abwahl | angenommen |
| 7 | KI-Assistenz (Vorschläge, einstellbare Automatik, Anfragen mit Frist) | angenommen |
| 8 | Flak stört/beschädigt, ersetzt keine Jäger | angenommen |
| 9 | Partie-Tempo in der Lobby; Fliegen immer 1:1 | angenommen |
| 10 | Reihenfolge: Koop vs. KI → private PvP-Partien | angenommen |
| 11 | Spieler verlässt Partie → KI übernimmt seine Rollen | angenommen |
| 12 | Schutzphase zu Partiebeginn (~10 min) + Aufholhilfen | angenommen |
| 13 | Diplomatie: Krieg / Waffenstillstand / Bündnis, kein Handel | angenommen |
| 14 | Hosting: Spieler hostet über Steam | angenommen |
| 15 | Sieg: Kriegskraft 10 min unter 25 % oder Kapitulation; Zeitlimit → höchste Kriegskraft | angenommen |
| 17 | Fiktive Nationen, historisch inspirierte Flugzeuge mit erfundenen Namen | angenommen |
| 18 | Steuerungsmodi Arcade/Realistisch/Simulator | angenommen |
| 19 | Pilotenlevel nur innerhalb einer Partie; Abschuss ohne Ausstieg = Pilot verloren; Notausstieg: Level bleibt, Flug-XP erst bei Landung, Flugzeug verloren, Ausfallzeit; Rettung möglich, Gegner kann abfangen | angenommen |
| 20 | Karte Prototyp ca. 40 × 40 km, 1 Spieler-Nation + 1 KI-Nation | angenommen |
