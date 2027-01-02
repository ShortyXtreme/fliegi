# Boden-KI: Analyse und Umbau (M4.13, Branch `ki-boden`, PO-Wunsch 01.01.)

PO: „Die KI am Boden soll deutlich besser werden. Fahrzeuge natürlich, keine Kollisionen, nirgends hineinfahren, selbst
Wege suchen – auch der Schlepper. Die NPCs (Bodenpersonal, Kameraden) sollen besser werden.“

Belege: Code im Ausgangsstand (main `e3680ad`), Tester-Berichte M3.12–M4.10, Headless-Simulation
`tests/diag/ki_boden_diag.gd` (echte Hauptszene, Partie mit Wällen und Hallen, gleichzeitig: 2 leere KI-Maschinen in
Automatik-Abfertigung, Spieler-Maschine wird aus der Halle geschleppt und dann per Funk voll abgefertigt, eine zweite
Maschine wartet in der Halle auf den Schlepper; 2 Mechaniker, Tankwagen, Munitionswagen, Schlepper; 420 s).

## 1. Wie es vorher lief

| Teil | Vorher | Stelle (Ausgangsstand) |
|---|---|---|
| Wagen-Weg | Zwischenpunkte über eine feste Fahrspur (x = −74) plus Anfahrt-/Ausfädelpunkte; nur wo eine Gerade nicht frei war, Raster-A* (`GroundNav.find_path`) **ohne Wendekreis** | `ground_crew_brain.gd:1379` `drive_vias`, `ground_crew_dispatch.gd:80` |
| Hindernisse in der Wegsuche | **weich**: Zellen im Gebäude nur „sehr teuer“ (`COST_HARD` 60), kein Weg ⇒ **Luftlinie** zum Ziel | `ground_nav.gd:17`, `:235/291/299` |
| Fahren | Lenken direkt auf den nächsten Zwischenpunkt, Bremsen nur, wenn ein gerader Streifen vor der Front belegt ist (kein Blick in die Kurve, nicht nach hinten) | `ground_crew_brain.gd:860` `compute_intent`, `:1015` `_drive_blocked` |
| Festgefahren | nach 3 s zurücksetzen, nach 30 s **Umsetzen** (Teleport) an eine freie Stelle, wenn ungesehen | `:87–89`, `:951` |
| Schlepper | fährt Wegpunkte **geradlinig**, dreht sich **sofort** in die neue Richtung; versperrt ⇒ nach 180 Zyklen Punkt überspringen bzw. **an den Stellplatz setzen** | `tow_tug.gd:279–303`, `:309–317` |
| Schleppen | geschleppte Maschine wartet **unbegrenzt**, wenn ein Wagen im Weg steht; Schleppspur (11 m neben den Plätzen, x ≈ −73) = Fahrspur der Wagen (x = −74) | `hangar_service.gd:701`, `:34` |
| Vorfahrt | keine Regeln: jeder Wagen bremst vor allem im Streifen, keiner weicht aus, Verklemmung nur über Zurücksetzen/Umsetzen gelöst | – |
| Fahrmodell | (a) genau −0,05 m/s galt weder als Stand noch als Rückwärtsfahrt – der Rückwärtsgang fiel heraus; (b) ohne Fahrer beschleunigte die „Feststellbremse“ einen rückwärts rollenden Wagen weiter | `ground_vehicle.gd:225` |
| Personal | Raster-A* mit Saum, Abstoßen von Kollegen erst unter 1 m, kein Ausweichen vor fahrenden Wagen; mit Funkauftrag an einer Maschine „hilft“ ein Mechaniker dort (steht), auch wenn andere Maschinen warten | `:1145` `_start_helping` |
| Kameraden | gehen nur als Darstellung – **der Verkehr sieht sie nicht** (Wagen fahren durch sie hindurch) | `ui/crewmates/crew_figures.gd` |

## 2. Wo es schiefgeht (Simulation vorher)

`ki_boden_diag.gd`, 420 s, Ausgangsstand:

| Messung | Vorher |
|---|---|
| Abgefertigt | **1 von 3** Maschinen; am Ende 2 Aufträge offen (Tanken „bringen“ hing) |
| Munitionswagen in Maschine | **268 Bilder** mit Eindringen (−0,34 m in die Spieler-Maschine) |
| Tankwagen in Maschine | 58 Bilder (−0,34 m) |
| Umsetzen (Teleport) | Tankwagen und Munitionswagen je 1× „festgefahren, umgesetzt“; Befreien gesamt 16× |
| Schlepper | 3 Sprünge, 16 Drehsprünge (sofortige Richtungswechsel); ein Lauf: Schleppauftrag **250 s blockiert** (15 456 Wartezyklen) |
| Personal | Mechaniker B 118 s untätig bei offenen Aufträgen; Arbeit A 36 s / B 11 s |
| Wegsuche Personal | 7 199 Aufrufe, 9,6 s CPU, längster Aufruf 19,9 ms |
| Physik-Bild | Mittel 14,6 ms, Spitze 53,8 ms |

Ursachen der Tester-Berichte:

- **„fahrzeug durch haus gefahren“, „steht in gebäude“** (M4.0): weiche Hindernisse + Luftlinie, wenn A* im Fenster
  (±12 m) keinen Weg fand; dazu der Rückroll-Fehler des Fahrmodells (Fahrer steigt beim langsamen Zurücksetzen aus,
  der Wagen rollt rückwärts weiter in Wall/Gebäude) und das Umsetzen an eine „freie“ Stelle.
- **„fahrzeug steck“, „steht und braucht viele Versuche bis bei Flugzeug vorbei“** (M3.12/M3.16): Bremsen am geraden
  Streifen vor der Front, kein Wendekreis in der Planung ⇒ Zwischenpunkte, die der Wagen nicht fahren kann
  (Kreisen, Zurücksetzen, neu anfahren); Fallback Umsetzen.
- **„munitions wagen hängt an tankwagen“** (M3.16): beide Wagen an derselben Maschine ohne Vorfahrt/Absprache.
- **„Schlepper bleibt hängen, deswegen Flieger in Munitionswagen“, „Flugzeug in Tanker“** (M4.10): Schleppspur = Fahrspur;
  der Wagen plant in den Schleppweg, die geschleppte Maschine wartet unbegrenzt bzw. Wagen fahren in sie; Schlepper
  mit Sprung-Rückfall.
- **„nur einer läuft und arbeitet“, „KI steht und macht nix“** (M3.17/M4.2): „Helfen“ statt Arbeit an anderen Maschinen,
  einziger Tank-/Munitionswagen gleichzeitig an mehreren Maschinen gebraucht.

## 3. Umbau

### Navigation (eine für alle Fahrzeuge)
- `ai/ground/nav/nav_field.gd` **NavField**: Abstandsfeld der festen Hindernisse (0,5-m-Zellen, 32-m-Kacheln, bei Bedarf,
  verworfen bei Lageänderung/Floating Origin). Quelle: alle Bauten der Wegsuche; **Hallen mit Wänden** (Tor offen),
  Wälle, Hecken, Lager, Bunker, Anbau.
- `vehicle_planner.gd` **VehiclePlanner** (Hybrid-A*): Bögen mit dem **Wendekreis** des Fahrzeugs, vorwärts und
  **rückwärts** (teurer, Richtungswechsel kostet), Grundriss als Kreiskette, Abstand kostet (natürlicher Abstand).
  Schätzung: Weglänge um die Hindernisse (Dijkstra auf 1-m-Raster) und Dubins-Länge zur Zielrichtung.
  **Zielanschluss mit Dubins-Bögen** (vorwärts, kurz rückwärts) ⇒ ausgerichtet an der Maschine (Tankwagen parallel,
  Stutzenseite) bzw. in der Bucht. Glätten mit Dubins. Belegtes Ziel ⇒ nächste freie Lage davor.
  Bewegliche Hindernisse: stehende Maschinen (beide Grundriss-Modelle), stehende Wagen, Schlepper, **Schleppwege**,
  Hallen für Tank-/Munitionswagen geschlossen.
- `vehicle_nav.gd` **VehicleNav**: Schlange, **Budget je Bild in Arbeitseinheiten** (deterministisch, nicht nach Uhrzeit),
  FrameProbe-Marke „Wegsuche“; höchstens ein fertiger Weg je Bild.
- `vehicle_driver.gd` **VehicleDriver**: Vorausblick-Lenkung (rückwärts mit umgekehrter Lenkung), Halten an
  Richtungswechseln, Tempo nach Kurve/Haltepunkt/Verkehr mit Bremsvorhalt, Gas/Bremse ruckbegrenzt; kein Fortschritt
  oder vom Weg ab ⇒ neu planen.
- Rückfall: erst erneut (länger, lockerere Ziellage), erst nach drei Fehlschlägen die alte Fahrspur.

### Verkehr
- `ground_traffic.gd` **GroundTraffic**: jeder fahrende Wagen/Schlepper meldet Fahrweg und Restweg. Prüfung entlang des
  Wegs: Personen (Halt mit ≥ 1 m), fahrende Wagen (jetzt + gemeldeter Weg), rollende Maschinen (vorausgeschätzt),
  geschleppte Maschinen (Schleppweg), neu aufgetauchte stehende Hindernisse (⇒ neu planen).
  **Vorfahrt Flugzeug > Schlepper > Wagen**, gleichrangig fester Name. Wartezeiten mit Grenze je Grund
  (stehend 1,2 s, Wagen 3 s, Person 8 s, Maschine 20 s) ⇒ neu planen mit dem Hindernis.
- **Verklemmung**: warten zwei aufeinander, plant der Nachrangige mit dem anderen als Hindernis; gibt es keinen Weg
  (schmale Gasse), setzt er **auf seiner eigenen Spur zurück**, bis er aus dem Restweg des anderen ist, wartet, plant neu.
- Fahrmodell: Rückwärts-Grenzfall behoben; ohne Fahrer bremst die Feststellbremse in beide Richtungen; Aussteigen erst
  im Stand.

### Schlepper
- Plant selbst (`TowTug._nav_*`) von seiner Lage in die **Haken-Lage** (gleiche Lage wie beim Ankoppeln,
  `HangarService.tug_hold_pose` – kein Sprung beim Ankoppeln) und heim in die Stellplatz-Richtung; fährt kinematisch
  stetig (Tempo-/Kurvenprofil, rückwärts, Richtung stetig). Harte Prüfung (Wand, Maschine, Wagen) bleibt; versperrt ⇒
  neu planen statt Umsetzen. Der Schleppweg wird für die Wagen reserviert (GroundTraffic.tow_boxes).

### Personal und Kameraden
- Gehen: Richtung stetig (≤ 7 rad/s, nicht dicht am Hindernis), vor dem Ziel und in scharfen Kurven langsamer;
  entgegenkommende Personen weichen **nach rechts** aus; aus Fahrwegen und Schleppwegen heraus.
- Leerlauf: aus Fahrwegen treten, zu dem schauen, was passiert (fahrender Wagen, Maschine in Arbeit, Kollege), ab und zu
  ein paar Schritte am Stellplatz.
- Arbeit verteilen: Ist an der eigenen Maschine alles verteilt, übernimmt ein Mechaniker mit Funkauftrag **Arbeit an
  einer anderen Maschine** („Hier ist alles verteilt – helfe solange an …“) statt danebenzustehen (nicht als Tankwart).
- Kameraden (Piloten auf dem Weg zur Maschine) zählen im Verkehr als Personen und warten kurz am Rand von Fahrwegen
  (Animation „stehen“ statt Gehen auf der Stelle).

## 4. Ergebnis (Simulation nachher, gleiche Lage)

| Messung | Vorher | Nachher |
|---|---|---|
| Abgefertigt / offen am Ende | 1 von 3 / 2 | **3 von 3** (160/234/320 s) / **0** |
| Bilder mit Eindringen Wagen/Schlepper (Bau, Maschine, Wagen) | 58 + 268 | **0** |
| Kleinster Abstand Wagen–Maschine | −0,34 m | 1,26 m |
| Umsetzen / Befreien | 2 / 16 | **0 / 0** |
| Schlepper Sprünge / Drehsprünge / Rückfälle | 3 / 16 / – | **0 / 0 / 0** |
| Untätig bei offenen Aufträgen (A / B) | 57 / 118 s | 4 / 63 s (B „hilft“, solange nur Tankwagen-Arbeit offen ist) |
| Arbeitszeit A / B | 36 / 11 s | 21 / 37 s |
| Wegsuche Personal | 7 199 Aufrufe, 9,6 s | 74 Aufrufe, 0,24 s |
| Fahrzeug-Wegsuche | – | 20 Pläne, 0 gescheitert, 0,41 s gesamt, höchstens 16,6 ms je Bild |
| Physik-Bild Mittel / Spitze | 14,6 / 53,8 ms | 14–19 / 34–56 ms (je Lauf schwankend, 2 Kerne) |

Abfertigungszeiten (Balance): `test_turnaround_no_penetration` (echte Physik, Plätze 0/2/5) 105/83/97 s → 87–89/80–81/94 s;
Wagen an der Maschine (`test_vehicles_around_parked_aircraft`) Tankwagen 35 → 30 s, zurück 51 → 40–51 s;
Sim-LOD-Zeiten (`test_turnaround_totals`, `test_sim_lod_same_result`) unverändert. Nicht länger.

Determinismus: Sim-LOD (fern vom Spieler, Zeitraffer) unverändert; die neue Fahrzeug-Wegsuche rechnet nach
Arbeitseinheiten und ist bitgleich wiederholbar (`test_vehicle_planning_spread_and_deterministic`).
**Partie-Hash (Selbsttest Seed 1, 75 min) unverändert 3795061986.**

Bilder: `docs/screens_ki_boden/` (Zeitraffer-Standbilder der Lage, Wege vorher/nachher).

## 5. Offen / Grenzen
- Kolonnen (Wirtschaft, `economy/convoy`) fahren auf dem Straßengraph in der Sim (Partie-Hash) – nicht angefasst.
- Rollende KI-Maschinen haben Vorfahrt; ihre Rollwege werden nicht reserviert, nur vorausgeschätzt (Verkehr hält).
- Reeds-Shepp (Bögen mit Wendepunkt) wäre als Zielanschluss noch besser als Dubins + Suche; die Suche findet Rangier-
  Züge selbst, braucht dafür in engen Buchten einige hundert Knoten.
- Der alte Rückfall (Fahrspur, Umsetzen nur ungesehen) bleibt als letzte Stufe; in den Läufen nicht mehr gebraucht.
- **Dauerlauf (600 s, fünf Wellen):** anfangs rot (ältester Auftrag 600 s, Stillstand 109 s). Ursachen: (1) der
  Munitionswagen stand im schrägen Rollweg der Nachbarmaschine (Platz → Rollbahn); die KI-Maschine beim Alarmstart
  schob ihn weg und rollte dann in die nächste abgestellte Maschine – deren Tankdeckel lag in ihrer Propellerzone, der
  Mechaniker pendelte davor; (2) der letzte Kasten einer fast fertigen Maschine wurde nie gewählt, weil an näheren
  Maschinen immer neue Arbeit entstand. Behoben: Munitionswagen hinter dem Leitwerk auf der Längsachse, Kasten seitlich
  am Wagen, Alterung wartender Aufträge (nur volle Darstellung), Schlepper prüft die echte Haltelage. Jetzt grün:
  ältester Auftrag 308 s (Grenze 420), längster Stillstand 31 s.
- **Rollende KI-Maschinen** (`AirfieldPhases._blocked`) sehen nur Maschinen ihrer Flotte – keine Wagen, keine fremd
  abgestellten Maschinen. Nicht angefasst (Flug-KI, berührt den Partie-Hash); Vorschlag für ein eigenes Paket.
- Die KI fährt den leeren Munitionswagen nicht selbst zum Bunker (der Dauerlauf füllt ihn von außen nach).
