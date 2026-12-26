# Plan: Piloten-Karriere – Rettung, Fähigkeiten, Tod und Neuanfang

Stand: 25.12.2026 · Branch `ki-mitspieler` · **Phase 1: nur Plan mit Optionen, kein Code. Der PO entscheidet.**
Basis: GDD v3 §6 (Pilotenlevel, Abschuss, Notausstieg, Rettung), GDD-v2-Durchgang Nr. 19, `docs/entscheidungen.md`
(22.11. Personal ausbilden, 05.12. Kontingent), Code `characters/pilot_record.gd`, `characters/parachute.gd`,
`world/spawn_manager.gd`, `vehicles/aircraft/damage/damage_model.gd`, `core/spotting.gd`, `ai/data/ai_difficulty.gd`,
`intel/` (`Source.PRISONER`), `economy/convoy/` (`Kind.LOWLOADER`). Ergänzt `docs/ki_mitspieler_plan.md`: Jeder Pilot
ist eine **Person** (Mensch oder Kamerad) mit Namen.

---

## 0. PO-Antworten vom 25.12.2026 (gelten vor dem Rest dieses Plans)

Quelle: `docs/entscheidungen.md`, Eintrag „Piloten-Karriere + Namen (PO)“. **Gebaut wird erst nach den Paketen K0–K7
der KI-Mitspieler**; bis dahin sind nur die Hooks vorgesehen (§0.2).

| Frage | Antwort | Folge für den Plan |
|---|---|---|
| 1 Härtegrad | **Standard**, Arcade/Hart als Lobby-Option | §3.6 Spalte „Standard“ ist die Vorgabe |
| 2 Eigenes Gebiet | **Bergungsfahrzeug** (R2) | wie R2; Körperwechsel M2 gegen Wartezeit bleibt Vorschlag |
| 3 Gefangenschaft | für die Partie verloren, **Austausch bei Waffenstillstand** (R5 c) | wie empfohlen |
| 4 Flucht zu Fuß | **keine Flucht zu Fuß** – nur Rettungstrupp oder Gefangennahme; darf **nicht lange dauern** (Ablauf noch offen) | R3 entfällt; Vorschlag „Wettlauf“ in §0.1 |
| 5 Fähigkeiten | die 6 Fähigkeiten aus §4.1, ohne Wirkung auf Schaden/Munition/Tempo | wie §4.1 |
| 6 Verdienen | **nur durch Tun** (V2) | V1/V3/V4 entfallen; Level bleibt Anzeige der Erfahrung |
| 7 PvP | mild ±12 %, Lobby „aus“ | wie §4.3 |
| 8 Namen | frei wählbar mit Vorschlag aus der Nationsliste, Nachfolger „II“ | `CrewNames` (zwei Klangfamilien) liefert Vorschläge und „II/III“ |
| 9 Erbe | **kein Erbe – der Neue beginnt bei null** | E0 + E3 (Rufzeichen „II“ ist nur kosmetisch); E1/E2/E4 entfallen |
| 10 Ehrentafel | lokal über Partien (nur Ansehen) | wie §5.4 |
| 11 Forschung | Fliegerschule + Sanitätswesen, ohne Verlängerung des Wegs zu Tier II | §5.2: nur diese beiden; „Fliegerschule“ wirkt **nicht** als Startpunkte (kein Vorsprung), sondern verkürzt die Zeit, bis ein Ersatzpilot eintrifft, und macht Rekruten im ersten Einsatz ruhiger (Grauschleier-Erholung) – Vorschlag, siehe §0.1 |
| 12 Wrack bergen | per Tieflader, eigenes Gebiet, ≥ 15 min | wie R7 |
| 13 Luftrettung | nach M5 | wie R4 |
| 14 Gegnerische Asse | ab Level 5 im Funk | wie §2.2/Nemesis-light |

### 0.1 Vorschlag „kurzer Ablauf“ über Feindgebiet (offen, zur Entscheidung)

Ziel des PO: kein langes Warten, keine Flucht zu Fuß. Vorschlag **„Wettlauf mit Deckel“**:
1. Absprung bzw. Notlandung über Feindgebiet → der Pilot ist sofort „vermisst“; Funk „Pilot über Feindgebiet“.
2. Die eigene Platzleitung (Mensch oder KI) kann einen **Rettungstrupp** schicken, aber nur, wenn der Ort ≤ 3 km hinter
   der Front/dem Fluss liegt (sonst ist Rettung ausgeschlossen, der Spieler erfährt es sofort).
3. Der Gegner erfährt den Ort nur, wenn ein Posten/Pilot den Schirm gesehen hat; dann fährt sein **Suchtrupp**.
4. Wer zuerst da ist, gewinnt; **spätestens nach 4 min Partiezeit** gilt der Pilot als gefangen (Einheimische melden
   ihn). Der Spieler wartet also höchstens 4 min und kann in dieser Zeit sofort einen neuen Piloten nehmen bzw. eine
   Rolle übernehmen (Grundregel „jeder kann jederzeit fliegen“).
5. Gefangen: für die Partie verloren, Austausch bei Waffenstillstand; der Gegner erhält „Verhör“ (kleine
   Forschungspunkte + ein Standort als Intel, `IntelService.Source.PRISONER`).

### 0.1a Entscheidung zum Ablauf über Feindgebiet (PO 25.12.: ja) und Umsetzung

Der Wettlauf ist so gebaut: Der eigene Rettungstrupp startet von der **nächsten eigenen Stellung** (Anlage oder
Beobachtungsposten; Geländewagen, Umwegfaktor 1,3), der gegnerische Suchtrupp nur, wenn der Gegner den Absprung gesehen
hat (eigene Maschine ≤ 4 km oder besetzter Posten ≤ 8 km), mit 45 s Reaktion. Wer zuerst beim Piloten ist, gewinnt;
nach **4 min** gilt er als gefangen. Rettung nur **≤ 3 km hinter der Front** (Front = Mittelsenkrechte zwischen den
nächsten Anlagen beider Nationen, `Territory`).

### 0.1b Umsetzungsstand (Branch `ki-mitspieler`)

| Teil | Stand |
|---|---|
| Akte (`PilotRecord`) | ✅ Name/Dienstgrad, Zustand (im Dienst, vermisst, Lazarett, gefangen, gefallen), 6 Fähigkeiten, Einsätze/Abschüsse, Verlauf |
| Fähigkeiten (`PilotSkills`) | ✅ nur durch Tun (Sicht als Erster, G-Last ohne Blackout, Treffer, weiter Heimflug, beschädigt heim, Treffer überstanden), je Flug gedeckelt, bei der Landung gutgeschrieben; Wirkung 4 %/Stufe, höchstens 12 %; Lobby `faehigkeiten = aus`; KI-Werte je Pilot (Anker = Grundwert der Lobby) |
| Härtegrade (`CareerRules`) | ✅ `[m4] haerte = arcade|standard|hart` bzw. `--haerte=`, für alle gleich |
| Bergung eigenes Gebiet | ✅ Bergungsfahrzeug (Straßennetz + Gelände, hin und zurück, Sanitätswesen schneller), Arcade Zeitsprung; Spieler: Neustart gesperrt, Angebot „als Kamerad weiterfliegen“ (Tausch der Akten) |
| Feindgebiet | ✅ Rettungswettlauf (3 km / 4 min), sonst gefangen; Verhör (8 Forschungspunkte + ein eigener Standort als Intel), Austausch bei Waffenstillstand (nicht „Hart“) |
| Lazarett | ✅ 5/10 min nach Schwere, Sanitätswesen ×0,7 |
| Tod | ✅ gefallen → Ehrentafel; Spieler: neuer Pilot bei null (Name aus `[m4] pilotname`/`--pilotname=` bzw. Vorschlag, Nachfolger „II“, „III“); KI: Ersatz von der Schule (Fliegerschule ×0,6 schneller) |
| Ehrentafel | ✅ Tafel im Anbau (Hallenwand über den Regalen), lokale Chronik `user://ehrentafel.cfg` (Ansehen, keine Wirkung) |
| Wrack bergen | ✅ Notlandung im eigenen Gebiet → nach 15 min Maschine zurück in den Hangar |
| Asse | ✅ Rang 5 (fünf Abschüsse) → beim ersten Sichtkontakt mit Namen im Funk (je 10 min einmal) |
| Forschung | ✅ Fliegerschule, Sanitätswesen (nicht Voraussetzung für Tier II; die Einsatzleiter-KI forscht sie zuletzt) |
| Offen | sichtbares Bergungsfahrzeug auf der Straße (heute Sim-Fahrt mit Funk), Namenseingabe im Spiel (heute Einstellung), Luftrettung (nach M5) |

### 0.2 Hooks im Code (vorbereitet mit den KI-Mitspielern)

- **Person = Pilot:** Jede `Persona` (Posten PILOT, aber auch fliegende Rolleninhaber) ist der Pilot ihrer Maschine
  (`CrewRoster.pilot_of`). Die Karriere hängt die Fähigkeiten an die Person (`Persona` bekommt später `skills`, wie
  `PilotRecord`), KI-Werte werden je Person aus den Fähigkeiten auf `AIDifficulty` abgebildet (§4.4).
- **Status:** `Persona.Status {ACTIVE, AWAY, LOST}` – AWAY = vermisst/in Bergung (heute feste Rückkehr nach 3 min als
  Platzhalter), LOST = gefallen/gefangen; Ersatz kommt als neue Person (Dienstgrad niedrig, **bei null**) an die Tür.
- **Verlust-Hook:** `MatchSetup._on_lost` → `CrewRoster.on_lost(nation, aircraft_id, überlebt)`.
- **Namen:** `CrewNames.pick` liefert Vorschläge und Nachfolger „II/III“.

---

## 1. Ziel und Grundsätze

PO-Wünsche (25.12.):
- Wer nicht sofort stirbt (Fallschirm, Notlandung, Bruchlandung), soll **gerettet** werden können oder in
  **Gefangenschaft** geraten.
- Piloten haben **Fähigkeiten** (Beobachtung, G-Toleranz, Schießen/Vorhalt, Navigation, Mechanik, Ruhe unter Beschuss).
  Sie werden verdient und zeigen sich im Spiel, **ohne PvP unfair zu machen**.
- **Tod** heißt: neuer Pilot, Beginn bei null; per Forschung kommen bessere Rekruten (Ausbildungsschule). Das gilt für
  Spieler **und** KI. Dazu Härtegrade, Veteranen-Erbe und Ehrentafel.

Grundsätze, die schon gelten oder hier vorgeschlagen werden:
1. **Landen bleibt attraktiver als Aussteigen, Aussteigen attraktiver als Absturz** (GDD §6).
2. **Können des Menschen schlägt Werte** (GDD §6.1: „Ein Level-1-Spieler mit gutem Können schlägt weiterhin einen
   Level-5-Gegner“). Fähigkeiten verbessern eher Wahrnehmung, Belastbarkeit und Komfort als rohe Feuerkraft.
3. **Nur innerhalb der Partie** (Entscheidung GDD-v2 Nr. 19, keine persistenten Welten). Jede Partie beginnt für alle
   gleich, das ist die Grundlage für PvP-Fairness.
4. **Gleiche Regeln für Mensch und KI** (faire KI, Entscheidung 3). KI-Piloten sammeln, verlieren und vererben genauso.
5. **Sichtbar statt versteckt.** Fähigkeiten sieht man (Abzeichen, Einsatztafel, Ehrentafel). Das ist die Lehre aus der
   War-Thunder-Kritik an verdeckten Vorteilen (§2.2).
6. **Jede Rettung ist Spiel für jemanden.** Die Bergung gibt Nicht-Fliegern Arbeit, die Suche gibt dem Gegner Anlass zum
   Eingreifen (Prinzip P1/P8 aus `recherche_m4_rollen.md`).

### 1.1 Was es heute gibt
- `PilotRecord`: `level`, `xp_banked`, `xp_pending` (gutgeschrieben erst bei der Landung), `alive`, `ejected`,
  `downtime`. Die Level-Hooks sind neutral bis auf `spot_range_mul()` (`Spotting.crew_level_mul`: ab einem Level ein
  fester Faktor).
- `SpawnManager`: Überlebende (Bauchlandung, Fallschirm) behalten den Datensatz, sonst gibt es einen neuen Piloten mit
  Level 1. Neustart nach `respawn_delay`, Kontingent-Sperre über `spawn_gate`.
- `Parachute`: Physik bis zur Landung, der Pilot wird als Figur aus Grundkörpern gezeichnet. **Nach 10 s ist er weg**,
  es gibt keine Figur am Boden und keine Rettung.
- `DamageModel.PilotState {OK, WOUNDED, DEAD, EJECTED}`, `Outcome {FLYING, BELLY_LANDED, CRASHED}`, Grauschleier/G im
  Flugmodell und in der KI (`G_EASE_FROM`).
- `AIDifficulty` (rekrut/erfahren/veteran) gilt **global**, nicht je Pilot.
- `IntelService.Source.PRISONER` ist im Vertrag schon vorgesehen, `Convoy.Kind.LOWLOADER` (Tieflader) existiert.

---

## 2. Recherche (kurz)

### 2.1 Historisch
- **Seenotrettung:** Der Seenotdienst der Luftwaffe (1935–1945) war der erste organisierte Luft-See-Rettungsdienst:
  weiße He 59 mit Rotem Kreuz, Wärmeschlafsäcken und Winde. Ab Oktober 1940 lagen gelbe Rettungsbojen mit Vorräten für
  vier Mann im Kanal. Rettungsflugzeuge wurden trotz Roten Kreuzes angegriffen und später bewaffnet und getarnt.
  Quelle: https://en.wikipedia.org/wiki/Seenotdienst
- **Fluchtlinien:** Etwa 5.000 britische und amerikanische Flieger entkamen in Westeuropa der Gefangennahme bzw.
  flohen aus ihr. Rund 22.000 wurden nach dem Abschuss über Frankreich getötet oder gefangen, nur ~3.000 entkamen dort.
  Der Weg führte per Bahn durch Frankreich und zu Fuß über die Pyrenäen; Helfer gingen hohe Risiken ein.
  Quelle: https://en.wikipedia.org/wiki/Escape_and_evasion_lines_(World_War_II)
  → **Über Feindgebiet ist Gefangenschaft der Normalfall, Flucht die Ausnahme.** Ein „Durchschlagen“ muss möglich, aber
  schwer sein.
- **Ausbildung:** Im Juli 1944 kam ein neuer Luftwaffen-Pilot im Mittel mit ~120 Flugstunden an die Front, davon 15–20
  auf dem Einsatzmuster, gegenüber ~400 (USA) bzw. ~350 (RAF). Treibstoffmangel kürzte die Ausbildung von 250 auf 110
  Stunden, die Unfallrate in der Ausbildung stieg stark.
  Quelle: https://warhistory.org/2020/01/14/late-wwii-luftwaffe-training/
  → **Ausbildung als Forschung/Infrastruktur ist historisch stimmig.** Bessere Schulen liefern bessere Rekruten.

### 2.2 Spiele
- **War Thunder, Crew-Fähigkeiten:** Beobachtung (Sichtweite 4 → 8 km bzw. 3–5 km in RB/SB), Aufmerksamkeit
  (Rundum-Erkennung 400 → 800 m), G-Toleranz, Ausdauer (langsamere Ermüdung), Vitalität (weniger tödliche
  Verwundungen), Bordschützen-Werte, Nachladen und Wartung. Qualifikationen „Experte“ und „Ass“ werden gekauft bzw.
  erspielt; ein Maximal-Crew-Level liegt bei 75.
  Quelle: https://wiki.warthunder.com/mechanics/182-crew-skills
  **Kritik der Spieler:** verdeckter Vorteil (Ass-Crews halten Manöver, bei denen andere ohnmächtig werden),
  Einstiegshürde (~50 h für eine volle Crew), „Bezahlen für Vorsprung“, Fortschritt außerhalb der Partie wirkt in der
  Partie. Dagegen: Fortschritt ist gewollt und für alle erreichbar.
  Quelle: https://forum.warthunder.com/t/crew-skills-need-to-be-removed/30862?page=39
  → **Wir vermeiden genau das:** nur in der Partie, gedeckelt, sichtbar, gleiche Startbedingungen.
- **IL-2 Great Battles, Karriere:** Tod oder Gefangenschaft beenden die Karriere. Spieler umgehen das mit Abbrechen bzw.
  Datenbank-Bastelei; Verwundung kostet z. B. die Staffelführung.
  Quelle: https://forum.il2sturmovik.com/topic/78164-career-captured/
  → **Lehre:** Harte Folgen ohne weiteren Spielweg führen zu Umgehung. Bei uns geht es immer weiter (neuer Pilot,
  andere Rolle, Kamerad übernehmen).
- **XCOM:** Bindung entsteht vor allem durch gemeinsames Durchstehen, Knappheit, lange Aufbauzeit und kleine Geschichten
  (ein Glückstreffer macht den Scharfschützen zum Liebling); Kosmetik zählt weniger.
  Quelle: https://www.gamedeveloper.com/design/why-do-we-get-so-attached-to-our-soldiers-in-xcom-
  → **Ehrentafel und Namen wirken nur, wenn die Partie kleine Geschichten erzeugt** (Abschüsse, Rettungen, Beinahe-Tod)
  und sie erzählt (Kameraden-Zeilen, Bericht).
- **Nemesis (Shadow of Mordor):** Wer den Spieler besiegt, wird befördert und erinnert sich.
  Quelle: https://www.pcgamer.com/why-hasnt-anyone-copied-shadow-of-mordors-nemesis-system
  → **Option:** Gegnerische Asse bekommen Namen, die man im Funk hört („Das war wieder der mit dem gelben Bug“).

---

## 3. Abschuss und Rettung

### 3.1 Ausgänge nach einem Treffer

| Ausgang | heute | Vorschlag |
|---|---|---|
| Tot im Cockpit / Absturz ohne Ausstieg | neuer Pilot Level 1 | unverändert (§5), Ehrentafel |
| Fallschirm über eigenem Gebiet | gleicher Datensatz, Neustart nach Verzögerung | **Pilot am Boden** als Figur, Bergung (§3.2) |
| Fallschirm über Feindgebiet | wie oben | Figur am Boden, Suche durch den Gegner, Flucht oder **Gefangenschaft** |
| Notlandung (Bauch) eigenes Gebiet | Maschine verloren, Pilot überlebt | Pilot steigt aus; **Wrack bergen** per Tieflader (Maschine kommt in die Werkstatt, Teilwert zurück) |
| Notlandung Feindgebiet | wie oben | wie Fallschirm Feindgebiet, dazu „Maschine anzünden“ (sonst erbeutet der Gegner Forschungspunkte) |
| Bruchlandung am Platz | wie Bauchlandung | Sanitäter und Feuerwehr rennen hin (Bodenpersonal-Ereignis, P6), Verletzungsgefahr |
| Wasser | Fallschirm-Landung im Wasser | Schwimmweste: Zeitfenster, Rettungsboje/Boot (Tier II, Seenotdienst) |
| Verwundet, aber gelandet | `WOUNDED` im Flug, sonst ohne Folge | **Lazarett** mit Ausfallzeit (§3.6) |

### 3.2 Bausteine der Rettung (Optionen)

**R1 – Abstrakte Ausfallzeit (heutiger GDD-Stand).** Über eigenem Gebiet 2 min, dann Rückkehr per Zeitsprung. Über
Feindgebiet 4 min Rettungsfenster, danach Gefangenschaft (10 min nicht verfügbar, Gegner bekommt Forschungspunkte).
- *Vorteile:* einfach, deterministisch, keine neuen Systeme, kurze Wartezeit.
- *Nachteile:* nichts zu sehen, keine Arbeit für Bodenrollen, kein Gegenspiel; Gefangenschaft nach Zeitablauf wirkt
  willkürlich.

**R2 – Bergungsauftrag (eigenes Gebiet).** Der Pilot landet, steht als Figur da, schießt Signal (Leuchtpistole) und
meldet sich, sobald ein Posten oder eine eigene Maschine ihn sieht („Pilot vermisst, Raum Waldhof“). Ein **Laufzettel
bzw. Funk an die Platzleitung** (KI: FieldBrain entscheidet nach Reaktionszeit) schickt ein Bergungsfahrzeug
(Kübelwagen bzw. Sanka) über das Straßennetz (`RoadNet`, neue Kolonnenart RESCUE mit einem Wagen). Der Pilot geht zur
nächsten Straße oder bleibt an einer Landmarke. Der Wagen holt ihn ab und bringt ihn heim, wo er sich im Anbau
zurückmeldet.
- *Vorteile:* nutzt vorhandene Systeme (Kolonnen, Laufzettel, Posten), gibt Platzleitung und Nachschub einen Anlass,
  ist sichtbar (Wagen auf der Straße) und angreifbar (Tiefflieger), kann vom Menschen selbst gefahren werden
  (Bodenbetrieb).
- *Nachteile:* Fahrzeit (Straße 30 km/h: 8 km ≈ 16 min hin), mehr Ausfallzeit als heute. Braucht die Figur am Boden.
- *Abhilfe Wartezeit:* Der Mensch kann **in einen Kameraden am Platz wechseln** (§3.5) oder eine Tischrolle übernehmen;
  dann wartet sein Pilot als KI.

**R3 – ~~Zu Fuß durchschlagen / Verstecken (Feindgebiet).~~ (PO 25.12.: entfällt – keine Flucht zu Fuß)** Der Pilot (Mensch in Third-Person oder Kamerad) versteckt sich
(Wald senkt die Entdeckung wie der Wald-Halt der Kolonnen, ×0,3), bewegt sich bei Gefahr nicht und läuft Richtung Front
bzw. Fluss. Der Gegner erfährt von ihm über seine Posten oder Piloten (Sicht auf den Schirm, Intel-Meldung „Feindpilot
abgesprungen, Raum …“) und schickt einen **Suchtrupp** (Lkw mit Soldaten, `RoadNet`, KI-Platzleitung oder Mensch per
Befehl). Ist der Trupp ≤ 30 m heran und der Pilot nicht versteckt, ist er gefangen. Erreicht er die Front, eigenes
Gebiet oder eine eigene Bergung, ist er frei.
- *Vorteile:* Spannung, echtes Gegenspiel in PvP, historisch stimmig (Flucht selten, aber möglich).
- *Nachteile:* lange Laufwege auf 40 × 40 km (1,6 m/s ⇒ 5 km ≈ 52 min). Braucht eine Such-KI, und ein Kamerad als
  Flüchtling kostet Rechenzeit (nur LOD 3, Sim-Weg).
- *Abhilfe:* Flucht nur sinnvoll bis ~2–3 km vor der Front/dem Fluss. Weiter drinnen hilft nur Abholung (R4) oder es
  folgt Gefangenschaft. Optional ein „Helfer“-Ereignis (Bauernhof, 20 % Chance aus `SimRng`): Zeitsprung an die Front.

**R4 – Luftrettung (Kurier-Zweisitzer, später Wasserflugzeug).** Ein langsamer Zweisitzer landet auf einer Wiese bzw.
ab Tier II ein Wasserflugzeug auf dem Fluss oder See. Auftrag an alle Piloten (Mensch nimmt an, sonst KI).
- *Vorteile:* großartige Flugaufgabe mit Risiko (GDD §6.4), Kettenkredit für den Retter.
- *Nachteile:* braucht neues Flugzeugmuster, Landen im Gelände, Kontingent. **Erst später** (eigener Meilenstein).

**R5 – Gefangenschaft.** Gefangen ist der Pilot für den Rest der Partie verloren, außer per Austausch bei
Waffenstillstand (`Council.ceasefire_active`) bzw. Flucht aus dem Lager (seltenes Ereignis). Der Gegner bekommt durch
„Verhör“ kleine Forschungspunkte und **einen eigenen Standort als Intel** (`Source.PRISONER`, schon im Vertrag).
- *Varianten:* (a) für die Partie verloren, (b) Ausfallzeit 10 min (GDD), (c) verloren, aber Austausch möglich.
- *Abwägung:* (b) ist mild, aber unlogisch (wie kommt er zurück?). (a) ist hart, aber klar. (c) verbindet Diplomatie
  und Rettung.

**R6 – Verwundung und Lazarett.** Schwere Treffer verwunden (`WOUNDED` gibt es). Nach der Landung bzw. Bergung geht der
Pilot ins Lazarett: 5 / 10 / 15 min je Schwere (Tempo-abhängig). Ist er über Feindgebiet unversorgt, wird die
Verwundung nach dem Rettungsfenster ggf. tödlich (nur Härtegrad „Hart“). Keine Dauer-Mali.
- *Vorteile:* nachvollziehbar, Ausfallzeit statt Tod. *Nachteile:* Warten (Abhilfe wie R2: Kamerad übernehmen).

**R7 – Wrack bergen (Notlandung).** Ein Tieflader (`Convoy.Kind.LOWLOADER`) holt eine bauchgelandete Maschine; die
Werkstatt repariert sie, sie zählt wieder zum Kontingent (Werkstatt-Arbeit, Nachschub-Fahrt).
- *Vorteile:* belohnt Notlanden statt Aussteigen (Grundsatz 1), Arbeit für Bodenrollen.
- *Nachteile:* Balance des Kontingents (mehr Maschinen) → Reparaturzeit lang (≥ 15 min) und nur über eigenem Gebiet.

### 3.3 Wer sieht was (Fairness, Intel)
- Ein Absprung wird **nur gemeldet, wenn ihn jemand sieht**: eigene Posten bzw. Piloten (für die eigene Nation), feindliche
  Posten bzw. Piloten (für den Gegner). Das läuft über `IntelService.observe` mit neuer Art „Pilot am Boden“ (Bodenziel
  ohne HP, Sichtbarkeit 0,4, im Wald ×0,3). Der eigene Pilot kennt seinen Ort natürlich und kann ihn per Funk grob
  melden („südlich des Flusses, am Waldrand“, keine Koordinaten).
- Suchtrupp und Bergung fahren nur auf bekannte Orte; KI und Mensch haben dieselben Daten (`NationView`).

### 3.4 Ablauf in Zeiten (Vorschlag „Standard“, Tempo Normal)

| Schritt | eigenes Gebiet | Feindgebiet |
|---|---|---|
| Landung → erste Meldung | sobald gesehen; sonst Funk des Piloten nach 30 s | Gegner erfährt es nur bei Sicht |
| Entscheidung Bergung/Suche | KI 60–120 s (Reaktionszeit wie alle Rollen), Mensch sofort | gleich |
| Fahrt | Straße + ≤ 1 km Fußweg | Suchtrupp ebenso |
| Rettungsfenster | – | bis der Suchtrupp ankommt; ohne Suche nach **10 min** „von Einheimischen gemeldet“ → Suchtrupp kommt sicher |
| Ergebnis | zurück im Anbau, Level bleibt, Flug-XP des Einsatzes verloren (GDD) | gefangen (R5) oder frei (Front/Fluss erreicht, Abholung) |

### 3.5 Was macht der Mensch in der Zeit?
- **Option M1 – selbst laufen (Third-Person):** verstecken, Signal schießen, zur Straße gehen (GDD §6.3 „Am Boden“).
- **Option M2 – Körper wechseln:** Der Mensch übernimmt einen freien Kameraden am Platz (Grundregel „Mensch verdrängt
  KI“), zum Beispiel einen Piloten in Bereitschaft, der dann fliegt. Sein abgeschossener Pilot wird KI und versucht
  selbst heimzukommen. Kommt er zurück, wählt der Spieler, welchen Piloten er weiterführt (GDD §6.3).
- **Option M3 – Tischrolle:** wie GDD: während der Ausfallzeit eine freie Nicht-Flug-Rolle übernehmen. Das ist
  **körperlich** nur über M2 stimmig (man steht ja nicht im Anbau).
- *Empfehlung:* M1 + M2. M2 löst das Warteproblem elegant und passt zu den Kameraden.

### 3.6 Härtegrade (Lobby)

| | **Arcade** | **Standard** (Empfehlung) | **Hart** |
|---|---|---|---|
| Fallschirm eigenes Gebiet | Zeitsprung, 1 min | Bergung (R2), Kamerad übernehmen möglich | Bergung, Verwundung kann ohne Bergung schlimmer werden |
| Fallschirm Feindgebiet | Rückkehr nach 3 min, keine Gefangenschaft | Suche/Flucht (R3), Gefangenschaft (R5 c) | wie Standard, Gefangenschaft (R5 a), keine Austausche |
| Tod | neuer Pilot, erbt 50 % der Fähigkeitspunkte | neuer Pilot, Ausbildungsschule + Staffelchronik (§5) | neuer Pilot, nur Ausbildungsschule |
| Verwundung | 2 min | 5/10/15 min Lazarett | wie Standard, unversorgt ggf. tödlich |
| Fähigkeiten | mild | mild | aus/mild |

Der Härtegrad gilt **für alle Spieler und KIs der Partie gleich** (PvP).

---

## 4. Fähigkeiten

### 4.1 Liste und Wirkung (Werte für „mild“; „voll“ = doppelt; jede Wirkung gedeckelt)

| Fähigkeit | Wirkung Mensch | Wirkung KI (Abbildung) | Wo es im Spiel auffällt |
|---|---|---|---|
| **Beobachtung** | Sichtweite für Kontakte +4 % je Stufe (max. +12 %; ersetzt `crew_level_mul`); Freund/Feind-Erkennung früher | `reaction_time` −0,05 s/Stufe, Sichtkegel-Faktor | eigener Zuruf „Kontakt, zwei Uhr hoch!“ (Kameraden-Stimme); früherer Marker in Arcade |
| **G-Toleranz** | Grauschleier-Schwelle +0,25 g je Stufe (max. +0,75 g), schnellere Erholung | `g_use` +0,03/Stufe | Bildrand wird später grau; Abzeichen |
| **Schießen / Vorhalt** | Streuung der Bordwaffen −3 % je Stufe (max. −9 %); **keine** Zielhilfe | `aim_error_mrad` −0,8/Stufe, Feuerdisziplin | Trefferbild im Bericht; „sitzt“-Zeilen |
| **Navigation** | Peilung „Kurs nach Hause?“ per Funk genauer (±30° → ±10°); Kniekarte: Landmarken früher beschriftet | Rückflug kürzer/sicherer (keine Wirkung auf Kampf) | Funkantwort, Kniekarte |
| **Mechanik / Motorpflege** | Überlastzeit +7 % je Stufe (max. +20 %, GDD L3); beschädigter Motor überhitzt langsamer | Heimflug mit Schaden öfter erfolgreich | Temperaturanzeige, Bericht „heimgebracht“ |
| **Ruhe unter Beschuss** | weniger Wackeln/Unschärfe bei Treffern, Verwundungschance −8 % je Stufe (max. −25 %, GDD L4) | kein Panik-Ausweichen bei Streifschüssen, `fire_max_error_deg` bleibt unter Beschuss | Kamera ruhiger, Zeilen gelassener |

**Bewusst nicht:** mehr Munition, mehr Schaden, mehr Panzerung, schnellere Maschinen. Rohe Feuerkraft bleibt beim
Flugzeug, der Forschung und dem Können.

### 4.2 Verdienen (Optionen)

**V1 – Stufen nach XP (GDD §6.1).** Flug-XP bei der Landung (Abschüsse, Bodenziele, Fotos, Begleitschutz, Rettungen)
→ Level 1–5 mit festen Boni je Level.
- *Vorteile:* gibt es fast schon (`PilotRecord`), leicht zu erklären. *Nachteile:* keine Wahl, keine Persönlichkeit
  der Piloten.

**V2 – Lernen durch Tun.** Jede Fähigkeit wächst mit passender Tätigkeit: Beobachtung (Kontakte als Erster gemeldet),
G-Toleranz (Sekunden über 4 g ohne Grauschleier), Schießen (Treffer), Navigation (Heimkehr nach weitem Flug),
Mechanik (beschädigte Maschine heimgebracht), Ruhe (Treffer überstanden). Gutgeschrieben bei der Landung.
- *Vorteile:* glaubwürdig, Piloten werden verschieden, KI-Kameraden bekommen automatisch Charakter.
  *Nachteile:* schwerer zu durchschauen, Anreiz zum „Farmen“ (z. B. G-Kreisen) → Deckel je Flug.

**V3 – Punkte verteilen.** Je Level ein Punkt, den der Spieler an der Einsatztafel verteilt; die KI verteilt nach
Persönlichkeit (Wagemut → Schießen/G, Sorgfalt → Mechanik/Navigation).
- *Vorteile:* Wahl und Planung, sichtbar an der Tafel. *Nachteile:* Menü-Arbeit; Optimierer wählen immer dasselbe.

**V4 – Ausbildung am Boden.** Die Werkstatt-Rolle (Entscheidungslog 22.11.: „Ausbildung“) bzw. ein Veteran in
Bereitschaft unterrichtet: Piloten in Bereitschaft bekommen langsam Punkte (Kameraden-Tätigkeit „Unterricht“ im Anbau,
sichtbar an der Tafel).
- *Vorteile:* sinnvolle Ruhephasen (P6), verbindet Rollen. *Nachteile:* zusätzliche Regel.

*Empfehlung:* **V1 + V3** als Kern (Level aus XP wie GDD, je Level ein Punkt zum Verteilen; die KI verteilt nach
Persönlichkeit), **V4** als kleiner Zusatz, **V2** nur für Zeilen und Bericht („hat heute gut geschossen“), nicht für
Werte.

### 4.3 Fairness in PvP
- **Gleicher Start, gleiche Regeln:** Alle Piloten beginnen jede Partie mit Level 1 bzw. dem Stand der Ausbildungsschule
  ihrer Nation (Forschung, die beide gleich erreichen können).
- **Deckel:** „mild“ höchstens ±12 % bzw. +0,75 g je Wert; die Summe aller Boni eines Asses entspricht etwa dem
  Unterschied zweier Flugzeugversionen, nie dem zweier Muster.
- **Sichtbarkeit:** Ab Level 4 trägt die Maschine ein Abzeichen, ab 5 ein Rufzeichen (GDD L5): Der Gegner sieht, wen
  er vor sich hat.
- **Gegen Schneeball:** Tod setzt zurück; der schwächere Partner hat die vorhandenen Aufholhilfen (GDD Nr. 12).
  Optional bringt ein Abschuss eines Asses mehr XP (Kopfgeld auf Asse).
- **Lobby:** „Fähigkeiten aus / mild / voll“, Standard mild. Für Turnier-PvP „aus“.

### 4.4 KI-Piloten
- Heute gilt eine `AIDifficulty` für alle. Neu bekommt jeder KI-Pilot eine **eigene Abbildung** aus seinen
  Fähigkeiten auf `AIDifficulty`-Werte (Tabelle §4.1), also eine Instanz je Pilot statt rekrut/erfahren/veteran global.
- **Balance-Anker:** Ein Pilot mit Level 2 und Startausbildung entspricht genau dem heutigen „erfahren“ (die Partie-Tests
  laufen damit). Neue Rekruten liegen etwas darunter, Asse etwas darüber. Die Startbesatzung beider Nationen wird
  gleich gemischt (z. B. 2 × Level 1, 3 × Level 2, 2 × Level 3).
- Die Lobby-Schwierigkeit verschiebt diesen Anker (wie heute die Stufe).

---

## 5. Tod und Neuanfang

### 5.1 Ablauf
1. Absturz bzw. Tod im Cockpit → Kamera bleibt kurz beim Wrack (gibt es, `SpawnManager.IMPACT_HOLD`).
2. Nachricht im Funk/Feld: „Lt. Brandt ist gefallen.“ Die Kameraden reagieren (2–3 min gedämpft, siehe
   `ki_mitspieler_plan.md` §6.6).
3. **Ehrentafel** im Anbau (neben Forschungs- und Bewaffnungstafel): Name, Dienstgrad, Einsätze, Abschüsse, Partie-Minute,
   Ursache („über Waldhof, Flak“). Gefangene stehen mit „in Gefangenschaft“, Vermisste mit „vermisst“.
4. Der Mensch bekommt sofort einen **neuen Piloten** (Name aus der Liste der Nation oder selbst gewählt) und erscheint
   im Anbau als neue Person. Der Name bleibt Wahl des Spielers (Frage 8).
5. KI: Der Roster bringt einen Ersatz-Kameraden („frisch von der Schule“, Ankunft im Anbau). Gleiche Regeln.

### 5.2 Ausbildungsschule (Forschung)
Neue Knoten im Forschungsbaum (Daten, `ResearchNodeDef`):

| Knoten | Wirkung | Vorschlag Kosten/Stufe |
|---|---|---|
| Ausbildungsschule I | Rekruten starten mit +1 Fähigkeitspunkt | Tier I, günstig |
| Ausbildungsschule II | +2 Punkte, Rekrut startet mit Level 2 | ab Tier II |
| Sanitätswesen | Lazarett −30 %, Sanka schneller | Tier I |
| Bergungstrupp | Bergungsfahrzeug Gelände-tauglich (Abkürzung über Wege), +20 % Tempo | Tier I |
| Überlebensausrüstung | Leuchtpistole, Rauchtopf, längeres Fenster im Wasser | Tier I |
| Seenotdienst | Rettungsbojen, Wasserflugzeug (mit R4) | Tier II |

Die Einsatzleiter-KI (`CommandBrain.RESEARCH_ORDER`) muss diese Knoten kennen, sonst forscht nur der Mensch sie
(Balance). Der Weg zu Tier II darf nicht länger werden (Prüfwert `test_research_36min`).

### 5.3 Veteranen-Erbe (Optionen)

| Option | Wie | Vorteile | Nachteile |
|---|---|---|---|
| **E0 kein Erbe** | Neuer Pilot = Schulstand | klar, hart, Tod hat Gewicht | frustrierend nach langem Aufbau |
| **E1 Staffelchronik** | 20 % der gutgeschriebenen XP eines Gefallenen gehen in einen Nations-Topf; jeder neue Rekrut zieht daraus bis zu 1 Level | „Erfahrung bleibt in der Staffel“, mildert Frust | kleiner Schneeball für die Nation mit vielen Veteranen |
| **E2 Mentor** | Lebende Veteranen unterrichten Rekruten in Bereitschaft (V4) | belohnt Überleben, sichtbar | Zeit in Bereitschaft statt im Einsatz |
| **E3 Tradition (kosmetisch)** | Die Maschine trägt den Namen des Gefallenen, der Nachfolger übernimmt das Rufzeichen mit „II“ | Gefühl ohne Wirkung | keine |
| **E4 Arcade-Erbe** | 50 % der Fähigkeitspunkte bleiben | sanft | Tod wird belanglos |

*Empfehlung:* **Standard = E1 + E3**, Arcade = E4 + E3, Hart = E0 + E3. E2 kommt mit den Kameraden (Tätigkeit
„Unterricht“).

### 5.4 Ehrentafel und Namen
- Diegetisch im Anbau, Kreide bzw. Messingschild im Zeitstil. Am Partieende zeigt das Ende-Bild (`MatchEndScreen`) die
  Tafel beider Nationen.
- **Über Partien hinweg** (Option): Eine lokale „Chronik“ (Datei im Benutzerordner) sammelt die Namen und Taten aller
  eigenen Piloten, **nur zum Ansehen**, ohne Wirkung auf die nächste Partie (passt zu „keine persistenten Welten“).
- Namenslisten je Nation: siehe `ki_mitspieler_plan.md` Frage 7. Menschen dürfen ihren Piloten benennen; der Nachfolger
  bekommt den gleichen Nachnamen mit „II“ (E3) oder einen neuen.

---

## 6. Technischer Umriss (nur Plan)

- **`PilotRecord` erweitern** (eigener Strang, Datei `characters/pilot_record.gd`, nicht eingefroren): `name`, `rank`,
  `nation_id`, `skills {observe, g_tol, gunnery, nav, mech, nerve}` (Stufen 0–3), `skill_points`, `status {ACTIVE,
  WOUNDED, MISSING, CAPTURED, KIA, RESERVE}`, `sorties`, `kills`, `ground_kills`, `rescues`, `history[]` (für
  Ehrentafel/Zeilen), `to_array()/from_array()`. `spot_range_mul()` nutzt die Fähigkeit statt des festen Level-Faktors.
- **`DownedPilots`** (Node, `current`, Server, SimClock Phase INTEL bzw. BUILD): verwaltet Piloten am Boden (Ort,
  Versteckt, Sichtbarkeit, Fenster), meldet über `IntelService.observe` bzw. ein eigenes Bodenziel, löst
  Bergung/Suche/Gefangennahme aus. Deterministisch (Zeiten aus SimClock, Zufall `SimRng`).
- **Neue Befehle** (über Integration an `RoleCommand.KINDS` anhängen, wie `PIN_TARGET`): `SEND_RESCUE {pilot_id}`
  (Platzleitung), `SEND_SEARCH {intel_id}` (Platzleitung), `SALVAGE_WRECK {wreck_id}` (Nachschub/Platzleitung). Die
  FieldBrain-KI bekommt die passenden Regeln. Laufzettel „Bergung“ an die Platzleitung.
- **Kolonnenart RESCUE/SEARCH** als 1-Wagen-Kolonne auf `RoadNet`, angreifbar (Bodenziel weich).
- **Figur am Boden:** `Parachute.landed` → `CrewCharacter` mit Flieger-Kleidung (Mensch: Kamera folgt, Steuerung;
  KI: Kamerad mit Ablauf „Verstecken/Zur Straße“). Kein Verschwinden nach 10 s mehr.
- **Flugmodell/HUD:** Grauschleier-Schwelle je Pilot (statt fest), Streuung je Pilot (`dispersion_mul()` gibt es schon
  als Hook), Kamera-Ruhe je Pilot. Änderungen in eingefrorenen Dateien (`flight_model.gd`, `aircraft.gd`) gehen als
  Hook-Wunsch an die Integration; bis dahin wirkt nur, was die vorhandenen Hooks hergeben (`crew_level`,
  `dispersion_mul`, `spot_range_mul`).
- **SpawnManager:** `_next_pilot` fragt den Roster (gleicher Datensatz, Ersatz aus der Schule, Kamerad übernehmen),
  `respawn_delay` richtet sich nach Status/Härtegrad.

### 6.1 Determinismus und Mehrspieler
- Alles Fachliche (Status, Fenster, Bergung, Gefangennahme, Skill-Werte) läuft im SimClock bzw. bei der Landung auf dem
  Server. Wirkungen im Flug sind feste Zahlen je Pilot, die beim Spawn gesetzt werden, also ohne Laufzeit-Zufall.
- Clients bekommen `PilotRecord.to_array()` bei Änderung (Einsatztafel, Ehrentafel), Figuren wie im Kameraden-Plan.
- Menschliche Piloten-Figur am Boden: Der Client steuert seine Figur wie heute die Bodenfigur (M5: Client-Figur + Server
  prüft). Gefangennahme entscheidet der Server.

---

## 7. Tests (Auswahl)

| Test | prüft |
|---|---|
| `career/test_pilot_record_roundtrip` | `to_array/from_array`, Status-Übergänge, keine XP nach Tod |
| `career/test_skill_caps` | mild/voll gedeckelt; Summe der Boni ≤ Grenze |
| `career/test_ai_skill_mapping` | Level 2 + Start = heutiges „erfahren“ (bitgleiche `AIDifficulty`-Werte) |
| `career/test_rescue_own_territory` | Fallschirm → Meldung nur bei Sicht → Bergung fährt → Pilot zurück im Anbau, Level erhalten |
| `career/test_capture_enemy_territory` | Suchtrupp nur bei bekanntem Ort; versteckt im Wald wird nicht gefunden; Gefangennahme → Intel `PRISONER` beim Gegner |
| `career/test_wounded_lazarett` | Lazarettzeit je Schwere und Tempo |
| `career/test_death_new_pilot_school` | Tod → Ersatz mit Schulstand; Ausbildungsschule I/II wirkt; Staffelchronik ≤ 1 Level |
| `career/test_hardness_same_for_all` | Härtegrad gilt für Mensch und KI beider Nationen gleich |
| `career/test_honor_board` | Ehrentafel-Einträge (gefallen, vermisst, gefangen) |
| `career/test_deterministic` | zwei Läufe → gleiche Status und Werte |
| Balance (slow) | RoleSim + `balance_probe`: Kriegskraft-Verlauf, Angriffe, Forschung Tier II im Band |

---

## 8. Arbeitspakete (Aufwand in Agenten-Tagen)

| # | Paket | Inhalt | Aufwand | hängt ab von |
|---|---|---|---|---|
| **C0** | Schnitt | `PilotRecord`-Felder, `DownedPilots`-Stub, Befehls-Hook-Liste | 0,5 | – |
| **C1** | Pilot als Person | Name, Dienstgrad, Einsatztafel-Karte, Ehrentafel, Abzeichen | 1,0 | K1 (Kameraden) |
| **C2** | Am Boden | Figur nach Fallschirm/Notlandung, Status vermisst, Sicht/Intel beider Nationen, Funk des Piloten | 1,5 | C0 |
| **C3** | Bergung | RESCUE-Wagen, Laufzettel/Befehl, FieldBrain-Regel, Tieflader-Wrack, Kamerad übernehmen (M2) | 1,5 | C2, K4 |
| **C4** | Feindgebiet | Suchtrupp, Verstecken, Gefangennahme, Verhör (FP + Intel), Flucht an Front/Fluss | 2,0 | C2 |
| **C5** | Verwundung | Lazarett, Härtegrad-Regeln | 0,5 | C2 |
| **C6** | Fähigkeiten | Daten, Verdienen (V1+V3+V4), Wirkungen über vorhandene Hooks, KI-Abbildung, Hook-Wünsche (G-Schwelle, Kamera) | 2,0 | C1 |
| **C7** | Tod/Neuanfang | Ersatz, Ausbildungsschule (Forschung + CommandBrain), Veteranen-Erbe, Lobby-Härtegrad | 1,0 | C6 |
| **C8** | Messen | Balance, PvP-Fairness-Probe (zwei gleiche KI-Nationen, Fähigkeiten aus/mild/voll), Bilder | 1,0 | C1–C7 |

**Summe ≈ 11 Agenten-Tage.** Sinnvoller erster Schnitt: **C0–C3 + C5 + C7 (≈ 6 Tage)**, danach C6 (Fähigkeiten), C4
(Feindgebiet) und C8. R4 (Luftrettung) ist ein eigener späterer Meilenstein.

---

## 9. Risiken

| Risiko | Gegenmittel |
|---|---|
| Lange Wartezeiten nach Abschuss (Fahrzeit) | Körper wechseln (M2), Arcade-Zeitsprung, kurze Wege zur Straße |
| Fähigkeiten machen PvP unfair | Deckel, Sichtbarkeit, nur in der Partie, Lobby „aus“ |
| KI wird durch Fähigkeiten stärker/schwächer als heute | Anker „Level 2 = erfahren“, gleiche Startmischung, Balance-Messung |
| Such-KI und Flucht kosten Rechenzeit | Piloten am Boden nur Sim (LOD 3), Suchtrupp als Kolonne |
| Eingefrorene Dateien (Flugmodell, Flugzeug, RoleCommand) | nur über vorhandene Hooks; neue Befehle/Schwellen als Hook-Wunsch an die Integration |
| Zu viel Regelwerk für 1–3-h-Partien | Härtegrad-Voreinstellungen; Standard so einfach wie möglich |
| Drastik/Ton beim Tod | sachliche Ehrentafel, kurze Zeilen, abschaltbar wie Drastik-Option (Entscheidung 05.12.) |

---

## 10. Offene Fragen an den PO (je mit Empfehlung)

1. **Standard-Härtegrad?** *Empfehlung:* „Standard“ (§3.6) als Voreinstellung; Arcade und Hart als Lobby-Option, für
   alle Spieler und KIs der Partie gleich.
2. **Rettung eigenes Gebiet: Bergungsfahrzeug (R2) statt fester 2 min?** *Empfehlung:* ja, R2, mit Körperwechsel (M2)
   gegen Wartezeit. Arcade behält den Zeitsprung.
3. **Gefangenschaft: für die Partie verloren, 10 min, oder Austausch bei Waffenstillstand?** *Empfehlung:* verloren,
   außer Austausch bei Waffenstillstand (R5 c). Der Gegner bekommt kleine Forschungspunkte und einen Standort als Intel.
4. **Flucht zu Fuß über Feindgebiet?** *Empfehlung:* ja, aber realistisch selten. Sinnvoll nur nahe Front/Fluss
   (≤ 2–3 km), sonst Gefangenschaft, sobald der Suchtrupp kommt.
5. **Fähigkeiten-Liste (6 Werte) und Wirkungen (§4.1) so?** *Empfehlung:* ja; keine Wirkung auf Schaden, Munition oder
   Tempo.
6. **Verdienen: Level + Punkte verteilen (V1+V3) mit Ausbildung am Boden (V4)?** *Empfehlung:* ja. Lernen durch Tun
   (V2) nur für Erzählung.
7. **PvP-Standard für Fähigkeiten?** *Empfehlung:* „mild“ (≤ ±12 %), Lobby „aus“ für Wettkampf.
8. **Namen der Piloten:** frei wählbar für Menschen oder aus der Liste? *Empfehlung:* frei wählbar (Filter), Vorschlag
   aus der Nationsliste; Nachfolger „II“ (E3) als Option.
9. **Veteranen-Erbe?** *Empfehlung:* Staffelchronik 20 % (E1) + Tradition (E3) im Standard.
10. **Ehrentafel auch über Partien hinweg** (nur Chronik zum Ansehen)? *Empfehlung:* ja, lokal und ohne Spielwirkung.
11. **Ausbildungsschule und Sanitätswesen als Forschung** (Kosten im Tier-I-Baum)? *Empfehlung:* ja, aber so, dass der
    Weg zu Tier II nicht länger wird; die Einsatzleiter-KI forscht sie mit.
12. **Wrack bergen per Tieflader** (Maschine zurück ins Kontingent nach langer Reparatur)? *Empfehlung:* ja, nur eigenes
    Gebiet, Reparatur ≥ 15 min; belohnt Notlanden.
13. **Luftrettung (Zweisitzer/Wasserflugzeug)** als späterer Meilenstein? *Empfehlung:* ja, nach M5; braucht neues
    Flugzeugmuster.
14. **Gegnerische Asse mit Namen im Funk** (Nemesis-light)? *Empfehlung:* ja, ab Level 5 sichtbar (passt zum GDD-Rufzeichen).

---

## 11. Quellen

- Seenotdienst der Luftwaffe: https://en.wikipedia.org/wiki/Seenotdienst
- Fluchtlinien im Zweiten Weltkrieg: https://en.wikipedia.org/wiki/Escape_and_evasion_lines_(World_War_II)
- Luftwaffen-Ausbildung 1944: https://warhistory.org/2020/01/14/late-wwii-luftwaffe-training/
- War Thunder, Crew-Fähigkeiten: https://wiki.warthunder.com/mechanics/182-crew-skills
- War-Thunder-Forum, Kritik an Crew-Fähigkeiten: https://forum.warthunder.com/t/crew-skills-need-to-be-removed/30862?page=39
- IL-2-Forum, Karriere nach Gefangennahme: https://forum.il2sturmovik.com/topic/78164-career-captured/
- XCOM, Bindung an Soldaten: https://www.gamedeveloper.com/design/why-do-we-get-so-attached-to-our-soldiers-in-xcom-
- Nemesis-System: https://www.pcgamer.com/why-hasnt-anyone-copied-shadow-of-mordors-nemesis-system

*Hinweise:* Forenbeiträge sind Einzelmeinungen. Alle Zahlen (Zeiten, Prozente, Kosten) sind Startwerte für Messung und
PO-Test.
