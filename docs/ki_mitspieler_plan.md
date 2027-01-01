# Plan: KI-Mitspieler als sichtbare Personen („Kameraden“)

Stand: 25.12.2026 · Branch `ki-mitspieler` (von `main`, `e7094c4`) · **Phase 1: nur Recherche und Plan, kein Code.**
Basis: `docs/architektur.md`, `docs/m4_vertrag.md` (§1 Regeln, §3.9–3.10, §10 R2/R3/R5, §11–13), `docs/recherche_m4_rollen.md`
(P1–P12), `docs/arbeitsplaetze_konzept.md` (Anbau-Plan M4.9), `docs/entscheidungen.md`, `docs/changelog.md` (M4.7–M4.9),
Code `game/ai/**`, `characters/**`, `roles/**`, `ui/workplaces/**`, `world/match/**`, `world/spawn_manager.gd`.
Branch `m4-9-hallen` (Hallen, Anbau, Schlepper) wurde nur gelesen.

---

## 0. PO-Antworten vom 25.12.2026 (gelten vor dem Rest dieses Plans)

Quelle: `docs/entscheidungen.md`, Einträge „KI-Mitspieler (PO)“ und „Piloten-Karriere + Namen (PO)“.

| Frage | Antwort | Wirkung auf den Plan / Umsetzung |
|---|---|---|
| F1 Personen | 5 Rollen + Melder + Pilot je Maschine; Mechaniker bekommen Namen, bleiben Bodenpersonal | `CrewRoster.setup` legt genau das an; `mechanic_name()` |
| F2 Alarmstart | Bereitschaftsrotte wartet an der Maschine | `CrewRoster.STANDBY_COUNT = 2`, Wechsel alle 10 min, bei Alarm Sitzbereitschaft im Cockpit |
| F3 Ortsregel | zuerst **nein**, später Option | Rollen-KIs befehlen wie bisher unabhängig vom Ort (Balance-Stufe A) |
| F4/F5 Sprechen | Sprechzettel über dem Kopf + Gemurmel/Funkrauschen | `CrewFigures` (Papierstreifen, ≤ 16 m), `CrewSounds` (synthetisiert); draußen/fliegend als Funkzeile mit Rauschen |
| F6 Gesprächigkeit | Lobby gesprächig/normal/still, Standard normal | `[m4] gespraechig=` bzw. `--gespraechig=`, `CrewTalk.level` |
| F7 Namen | zwei fiktive Klangfamilien, Listen zur Freigabe | §4.7 unten, Daten `ai/crewmates/crew_names.gd` |
| F8 Fehler | nur kosmetische | verspätet zur Glocke (innerhalb der Frist), Mütze vergessen, Wahl unter den besten drei |
| **F9 (Abweichung)** | Rolleninhaber fliegen **häufig** selbst; der Melder vertritt; nie zwei Vertretungen ohne Vertreter; die Lagebesprechung ruft sie zurück | Bei jeder Sortie-Zuteilung fliegt mit 45 % ein ausgeruhter Rolleninhaber statt des Piloten, aber nur wenn der Melder frei ist (oder ein Mensch die Rolle hält); höchstens eine Melder-Vertretung zugleich; fliegt jemand bei der Glocke, wird er „zurückgerufen“ und geht nach der Landung zuerst an den Lagetisch (seine Stimme gibt bis dahin die KI wie bisher). Die Rollen-KI führt die Rolle in dieser Zeit unverändert (Stufe A) |
| **Persönlichkeiten** | PO: „Vergiss die Persönlichkeiten“ – **keine** Persönlichkeitswerte, keine persönlichkeitsabhängige Färbung (weder Fachentscheidungen noch Verhalten) | Alle Personen eines Postens haben dieselben Gewichte. Menschliches Verhalten bleibt: Ermüdung, Wahl unter den besten drei, kleine kosmetische Fehler, Gedächtnis für Zeilen. Abschnitte §3.3/§4.2/§4.4/§6.6 sind entsprechend zu lesen |
| F11 Befehle | Ansprechen-Menü „Komm mit / Hilf hier / Vertritt mich“ jetzt, Rottenflieger später | `CrewTalkMenu`, `ServerRequests.crew_talk` (RPC), `CrewRoster.talk_to` |
| F12 | KI vor M5 (Absichten-Replikation vorbereiten) | Absicht = `{activity, spot, since_s, arrive_s, until_s}` je Person in `to_array()` |
| F13 | **Freigabe** einer CC0-Animationsbibliothek (z. B. Quaternius) für Gehen, Sitzen, Gesten + eigene IK-Feinarbeit; nur offizielle Quelle, Lizenz prüfen und vermerken, Download in eigenen leeren Ordner, nichts daraus ausführen, Paketgrenze ≤ 30 MB | noch offen (siehe Stand unten) |
| F14 | feindliche Personen nur als Figuren ohne Intel | Kameraden Rot laufen im roten Anbau als Kulisse (ohne Ansprechen), liefern kein Wissen |

### 0.1 Umsetzungsstand (Branch `ki-mitspieler`)

| Paket | Stand |
|---|---|
| K0 Schnitt | ✅ `ai/crewmates/` (Persona, CrewRoster, CrewMind, CrewSpots, CrewTalk, CrewNames, AnnexPaths), `ui/crewmates/` (CrewFigures, CrewTalkMenu), `audio/crew_sounds.gd` |
| K1 Identität | ✅ Namen, Dienstgrad, Posten, Steckbrett „Name (KI)“, Sitzfigur = Person am Pult, Funkzeilen mit Absender |
| K2 Wege | ✅ Anbau (Sichtgraph `AnnexPaths` aus den Kollisionsboxen des Gefechtsstands); ✅ Halle/Vorfeld (Tür → freier Gang `HangarDressing.WALK_HALF` → Tor → `GroundNav` → Einstieg; Maschine in einer anderen Halle: durch deren Tor) |
| K3 Animation | ◐ vorhandene Clips (idle/walk/run/work) + Sitzpose (`DeskFigure`, Pult und Bank). **CC0-Bibliothek:** Quaternius „Universal Animation Library“ geprüft – Lizenz **CC0** (quaternius.com, Godot Asset Store, Standard-1.0, 14,5 MB, Formate GLB/FBX, enthält u. a. Sitzen, 8-Richtungs-Gehen, Emotes). Der Download von der offiziellen Quelle (`store.godotengine.org/…/download/44/`) wird von den Netzwerk-Einstellungen dieser Sitzung **gesperrt** (Host nicht freigegeben; die Seite quaternius.com verlinkt nur auf itch.io-Schaltflächen). Braucht: Freigabe des Hosts `store.godotengine.org` (oder `quaternius.itch.io`) durch den PO in den Claude-Einstellungen; danach Download in eigenen leeren Ordner, Lizenzvermerk in `docs/asset_lizenzen.md`, Retarget auf `crew_mechanic.glb` (beide humanoid), Clips sitzen/aufstehen/zeigen/winken/reden. Blick-/Hand-IK offen |
| K4 Kopf | ✅ Vorrangschicht, Utility Top-3, Mindestdauer, Vertretung (F9), Bereitschaftsrotte (F2), Melder trägt Laufzettel, Lagebesprechung mit Rückruf |
| K5 Sprechen | ✅ Zeilen-Datenbank (Ruskin-Prinzip, ~110 Zeilen), Sprechzettel, Gemurmel, Funkrauschen, Gesprächigkeit; ✅ Ansprechen-Menü |
| K6 Flugzeug-Kette | ✅ zur Maschine gehen, einsteigen (Figur verschwindet), nach der Landung aussteigen und zurück; Startsperre „Pilot an Bord“ bewusst **nicht** (Stufe A) |
| K7 Messen | ✅ Stufe-A-Hash (mit/ohne Kameraden gleich), Determinismus der Personen; Leistung siehe Changelog |
| K8 Mehrspieler | vorbereitet (Absichten in `to_array`, Ansprechen als RPC), Replikation mit M5 |

---

## 1. Ziel

Der PO wünscht sich (25.12.): KI-Mitspieler sind **echte, sichtbare Personen mit Namen**, die die Rollen halten. Sie sitzen
am Pult, stehen auf, gehen zur Maschine, fliegen, kommen zur Lagebesprechung zurück, gehen zum Tisch und stimmen ab.
Sie planen, denken, sprechen mit Menschen und mit anderen KIs, machen Vorschläge, stellen und beantworten Anfragen und
erledigen manchmal Arbeit statt zu fliegen (Nachschub, Bau, Werkstatt). Sie bewegen sich natürlich, man sieht sie und
bekommt mit, was sie tun.

Die Randbedingungen sind hart:
- **Balance kippt nicht.** Die Rollen-KIs (P10: 60–120 s Reaktion, keine Boni) bleiben der Maßstab.
- **Determinismus bleibt.** `test_match_full_twice_deterministic`, EconomyEvents-Hash und RoleSim bleiben bitgleich
  bzw. reproduzierbar.
- **Mehrspieler bleibt server-autoritativ.** Clients bitten, der Server entscheidet (`ServerRequests`).

**Messbare Abnahme (Vorschlag):**
1. In einer Partie mit einem Menschen sieht man in den ersten 5 Minuten jede der fünf Tisch-Rollen als benannte Person
   an ihrem Pult arbeiten. Mindestens eine Person steht auf und geht irgendwohin (Lagetisch, Halle, Maschine).
2. Zur Lagebesprechung (Glocke) stehen alle KI-Personen der Nation innerhalb von 30 s am Lagetisch. Jede Stimme hat
   eine gesprochene Begründung (Sprechzettel und Funkzeile).
3. Eine KI-Sortie zeigt die ganze Kette: Pilot steht auf → geht zur Maschine → steigt ein → fliegt → landet →
   steigt aus → kommt zurück (Bericht am Pult oder an der Einsatztafel).
4. Balance-Prüfwerte (`balance_probe`, `player_events`, RoleSim 10 Seeds) liegen im Band von M4.9. Mit Stufe A (§4.6)
   ist der EconomyEvents-Hash mit und ohne Kameraden gleich.
5. Leistung: `test_match_frame_cost` bleibt grün (Mittel < 1,5 ms, Spitze < 4 ms). Die Kameraden verbrauchen
   ≤ 0,5 ms im Mittel (§7).

---

## 2. Was es schon gibt (Ausgangslage im Code)

| Baustein | Heute | Nutzen für Kameraden |
|---|---|---|
| `RoleBrain` + 5 Unterklassen, `NationAI` (eingefroren) | entscheiden alle 60–120 s im SimClock (BRAINS), reichen über `RoleService.submit(0, …)` ein, legen `suggestion {cmd, reason}` ab | bleiben das **Fachhirn**. Der Kamerad „verkörpert“ es und spricht dessen `reason_for()` aus |
| `RoleService` (eingefroren) | Inhaber = Peer; **0 = KI führt**; `set_away`, `ai_drives`, `Policy` | bleibt unverändert. Wer die Rolle als Person hält, steht in einem neuen Dienst (§4.2) |
| `Council` (Lagebesprechung) | `ai_vote` mit Begründung, Anwesenheit nur für Menschen, Frist 90 s, Glocke | KI-Personen gehen sichtbar zum Tisch und legen ihre Stimmkarte |
| `Laufzettel`, `RequestBus`, `RadioReports`, `RadioRoleAdapter` | Zettel im Korb, KI erledigt nach 20 s; Funk 5–8 | Melder trägt den Zettel sichtbar; Funkzeilen bekommen Absendernamen |
| `DeskFigure` (M4.9) | eingefrorene Sitz-Pose am Pult, wenn die KI die Rolle hält | wird zur **Fern-Darstellung** (LOD 2) der Person |
| `CrewCharacter` + `crew_model.tscn` | kinematisch, deterministisch; Zustände idle/walk/run/carry/hose/lift/work/enter | **Körper** der Kameraden (gleiches Modell, gleiche Steuerung über `CrewIntent`) |
| `GroundCrewBrain` | Jobs, Wegsuche, Festlaufen, **Sim-LOD** (Wege als Zeit, Figur springt; `UNSTICK_SEEN_M`) | Muster für „Sim-Uhr führt, Körper folgt“ und für das Versetzen, wenn niemand hinsieht |
| `GroundNav` | deterministisches A* draußen; **Halle ist ein Hindernis** | Außenwege. Für Halle und Anbau fehlt ein Innen-Wegegraph |
| `SortieDispatcher`, `AirfieldPhases.launch_hold`, `HangarService` | KI-Maschinen warten abgestellt, Schlepper zieht aus der Halle | „Pilot an Bord“ als zusätzliche Startbedingung |
| `PilotAssignment`, `AircraftPool` | Mensch übernimmt abgestellte KI-Maschine, deren Körper entfällt | Der KI-Pilot steigt sichtbar aus und räumt den Platz |
| `PilotRecord`, `SpawnManager`, `Parachute` | Level/XP je Partie, Ausstieg behält den Datensatz; Fallschirm-Figur verschwindet 10 s nach der Landung | Grundlage für `docs/piloten_karriere_plan.md` |
| `ServerRequests` | eine Stelle Oberfläche → Server (RPC-fähig) | neue Anfragen: „Ansprechen“, „Platz frei machen“ |

**Lücken:** Heute haben KI-Piloten keinen Körper, sie „sind“ die Maschine. Rollen-KIs existieren nur als Rechnung und als
Sitz-Pose. Ein Wegenetz in Halle und Anbau fehlt. Animationen für Sitzen, Aufstehen, Zeigen, Sprechen und Hand heben
fehlen. Eine Sprachausgabe für Personen fehlt; es gibt nur Funk-Textzeilen ohne Absender-Person.

---

## 3. Recherche-Erkenntnisse

### 3.1 Entscheidungsarchitekturen
- **Utility-KI (Dave Mark, IAUS):** Alle Verhaltensweisen werden bewertet und „spielen zusammen“. Das System ist weniger
  starr und brüchig als Wenn-Dann-Auswahl, Agenten bleiben seltener in einem Verhalten hängen. Es ist datengetrieben und
  wurde in *Guild Wars 2: Heart of Thorns* eingesetzt.
  Quelle: https://gameai.com/iaus.php, GDC „Architecture Tricks“ https://gdcvault.com/play/1018040/Architecture-Tricks-Managing-Behaviors
  → **Passt für das „Was tue ich jetzt?“** vieler Personen mit Persönlichkeit, ist leicht zu tunen und deterministisch,
  wenn der Zufall aus `SimRng` kommt.
- **GOAP (Jeff Orkin, F.E.A.R.):** Planung statt handgebauter Übergänge. Das Zustandsautomaten-Gerüst hat nur Goto,
  Animate und UseSmartObject („all A.I. ever do is move around and play animations“). Truppverhalten **entsteht** aus
  einfachen Einzelzielen. **Zurufe machen Koordination sichtbar**: Der letzte Überlebende ruft nach Verstärkung, obwohl
  es kein Verstärkungssystem gibt. Grenzen: ein fester Weltzustand, teure Vorbedingungen, Truppverhalten ad hoc. Orkin
  empfiehlt HTN für Trupps.
  Quelle: https://pages.cs.wisc.edu/~dyer/cs540/handouts/gdc2006_orkin_jeff_fear.pdf
  → **Übernehmen:** die drei Grundzustände (Gehen, Animieren, Smart-Object benutzen) und Zurufe nach der Entscheidung.
  **Nicht übernehmen:** einen vollen Planer, weil unsere Abläufe kurz und bekannt sind.
- **HTN (Guerrilla, Killzone 2 bis Horizon Zero Dawn):** Pläne aus „Makros“ (feste Aktionsfolgen), die Designer
  schreiben. Dazu kommen **Gruppen-Agenten ohne Körper**: Sie verteilen Rollen und Ziele, teilen Daten über ein
  Blackboard und rechnen nicht jeden Tick.
  Quelle: https://gamedeveloper.com/design/behind-the-ai-of-horizon-zero-dawn-part-1-
  → **Übernehmen:** Abläufe als feste Schrittfolgen („Zur Maschine“, „Zur Lagebesprechung“) und einen
  **Platz-Koordinator** je Nation als Gruppen-Agent.
- **Behavior Trees / Halo 2 (Damian Isla):** Prioritätslisten mit „kann laufen“ sind leichter zu tunen als
  Gleitkomma-Relevanz. *Stimulus*-Verhalten werden für 1–2 s eingehängt, höhere Ebenen haben trotzdem Vorrang (keine
  Reaktion außerhalb des Zusammenhangs). Langlebiges Wissen liegt in „Prop“-Objekten, Tags sparen Prüfungen, 30 Hz.
  Quelle: https://gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai
  → **Übernehmen:** eine **feste Vorrangschicht über der Utility-Auswahl** für Ereignisse (Alarmstart, Fliegeralarm,
  Glocke), dazu Stimuli mit kurzer Gültigkeit.
- **Hitman (2016):** über 300 Figuren mit Behavior Trees und „Situationen“ als Gruppen. Über 1.000 Menschen in Mengen
  mit wenigen Zuständen, die bei Bedarf „besessen“ werden. Ferne Figuren rechnen seltener, ihre Animation wird
  reduziert oder abgeschaltet. Wissen kommt aus Sensoren und geteilten Diensten, die nur periodisch aktualisieren.
  Vorhersehbare Routinen kann der Spieler lernen.
  Quelle: https://gamedeveloper.com/design/the-ai-of-hitman-2016-
  → **Übernehmen:** LOD-Stufen, Routinen (Tagesablauf am Platz) und Wissen nur über Dienste (bei uns `NationView`).

### 3.2 Bots als Teamkameraden und Regie
- **Left 4 Dead (Mike Booth):** Bots füllen fehlende Menschen auf (Einstieg und Ausstieg jederzeit). Sie bevorzugen
  menschliche Kameraden und nutzen nichts, was Menschen schadet. Simulierte Sinne, simuliertes Zielen und Reaktionszeit
  halten sie glaubwürdig. **Ein Bot, der weit abgehängt ist, wird versetzt, wenn kein Mensch hinsieht.** Zwei Systeme
  laufen gleichzeitig: „Main“ (Entscheidung) und „Legs“ (beim Team bleiben). Der Director steuert **Häufigkeit, nicht
  Schwierigkeit** (Aufbau, Spitze, Abklingen, Ruhe 30–45 s).
  Quelle: https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf
  → **Übernehmen:** Versetzen ohne Zuschauer (das gibt es als `UNSTICK_SEEN_M` schon), die Trennung Kopf/Beine und eine
  **Gesprächsregie** (Takt der Zurufe, nicht deren Wirkung).
- **Battlefield 2042:** Bots sollen „spielen wie ein Spieler“ (rennen, fahren, wiederbeleben, Ziele anlaufen) und sind
  einstellbar. Die Kritik richtete sich gegen fehlende Fähigkeiten der Bots und gegen den Zwang, mit ihnen zu spielen.
  Quelle: https://mp1st.com/news/battlefield-2042-ai-bots-will-be-really-hard-to-tell-apart-from-humans-says-devs
  → **Lehre:** Kameraden brauchen **dieselben Handlungen wie Menschen** (bei uns: dieselben `RoleCommand`s, Sitze und
  Jobs) und eine Lobby-Einstellung, wie viel sie reden.

### 3.3 Persönlichkeit, Bedürfnisse, Erinnerung
- **RimWorld (Tynan Sylvester):** Wenige Figuren, die man kennenlernt, eigenes Aussehen, Stärken, Schwächen und
  Eigenschaften, die **mechanisch wirken**. Folgen spielen sich aus, Ereignisse überlagern sich. Das Spiel „zeigt genug,
  um die Fantasie ein wenig zu lenken“.
  Quelle: https://gamedeveloper.com/design/how-i-rimworld-i-fleshes-out-the-i-dwarf-fortress-i-formula
- **Die Sims (Will Wright):** Die frühe Autonomie war „zu gut“, fast alles, was der Spieler tat, war schlechter. Abhilfe:
  **zufällige Wahl aus den Top-Prioritäten** statt immer der besten.
  Quelle: https://www.pcgamer.com/games/the-sims/will-wright-says-the-original-sims-ai-was-actually-too-good-almost-anything-the-player-did-was-worse-than-the-sims-running-on-autopilot
  → **Genau unser Problem P10:** Kameraden dürfen nicht besser sein als ein aufmerksamer Mensch. Wir wählen gewichtet
  aus den besten drei.
- **Shadow of Mordor (Nemesis):** Ein namenloser Ork wird nach einem Sieg über den Spieler befördert, bekommt Namen,
  Titel und eigene Sprüche. „Kontinuität“ ist nur gespeicherte Information, die wiederverwendet wird.
  Quelle: https://www.pcgamer.com/why-hasnt-anyone-copied-shadow-of-mordors-nemesis-system
  → **Übernehmen:** Kameraden erinnern sich an Ereignisse der Partie („seit der Raffinerie …“, Abschüsse, Verluste) und
  sprechen sie an. Das kostet fast nichts.
- **XCOM:** Bindung entsteht vor allem durch gemeinsames Durchstehen, Knappheit und kleine, zufällige Geschichten,
  weniger durch Kosmetik.
  Quelle: https://www.gamedeveloper.com/design/why-do-we-get-so-attached-to-our-soldiers-in-xcom-
  → Siehe Karriereplan (Ehrentafel, Tod).

### 3.4 Kommunikation zwischen Bots und Menschen
- **Valve „Dynamic Dialog“ (Elan Ruskin):** Jede Zeile ist eine **Regel** mit Kriterien. Eine Anfrage sammelt Fakten
  (Sprecher, Gedächtnis, Welt), **die spezifischste passende Regel gewinnt**, Gleichstände entscheidet der Zufall.
  „Dann“-Klauseln schreiben Gedächtnis-Fakten, die nach einer Zeit ablaufen (keine Wiederholung). Gespräche entstehen,
  indem eine Zeile das nächste Konzept an einen anderen Sprecher schickt; ändert sich die Lage, endet das Gespräch von
  selbst. Regeln werden nach Sprecher und Konzept gebündelt (~50 je Fach).
  Quelle: https://cdn.fastly.steamstatic.com/apps/valve/2012/GDC2012_Ruskin_Elan_DynamicDialog.pdf
  → **Übernehmen als Zeilen-Datenbank** (§6.2), deterministisch über `SimRng`.
- **Apex Legends (Ping):** Ein Tastendruck markiert etwas, Mitspieler sehen einen Marker, die Figur spricht einen
  passenden Zuruf. Getestet einen Monat lang mit **stummgeschalteten Mikrofonen und falschen Namen**.
  Quelle: https://gamedeveloper.com/design/respawn-played-with-muted-mics-to-get-i-apex-legends-i-smart-comms-system-just-right
  → **Übernehmen:** „Zeigen“ als Kommunikation mit Kameraden (§6.4), Test ohne Sprachchat.
- **Arma 3 Radio Protocol:** Sätze aus Wortklassen mit gewichteten Varianten. Platzhalter für Richtung (relativ,
  Himmelsrichtung, Uhrzeit), Entfernungsstufen und Orte; Sätze können verketten, die Lage (Gefecht, Tarnung) wählt die
  Fassung.
  Quelle: https://community.bistudio.com/wiki/Arma_3:_Radio_Protocol
  → **Übernehmen für Funk:** grobe Richtungen und Entfernungsstufen ohne Zahlen (Realismus-HUD).
- **BioShock Infinite (Elizabeth):** Sie bleibt im Blick vor dem Spieler, geht aber eigenständig Dinge anschauen. Timer
  und Abklingzeiten steuern, worauf sie schaut. Außer Sicht macht sie Geräusche, die den Blick lenken.
  Quelle: https://gameinformer.com/b/news/archive/2014/03/18/by-your-side-irrational-discusses-how-it-kept-players-connected-with-elizabeth
  → **Übernehmen:** Blicksteuerung mit Abklingzeiten (Blick-IK auf Sprecher, Papier, landende Maschine) und hörbare
  Hinweise außerhalb des Bildes (Stuhl rückt, Telefon, „Hm“).

### 3.5 Glaubwürdige Fehler
- **„Intelligent Mistakes“ (Lidén):** Fehler machen, die ein Mensch auch machen würde, und zwar nur mit
  Wahrscheinlichkeit, damit man das Vortäuschen nicht erkennt; dem Spieler kleine Vorteile lassen.
  Quelle: https://www.gamedeveloper.com/programming/intelligent-mistakes-how-to-incorporate-stupidity-into-your-ai-code
  → **Regel für uns:** Fehler sind **sichtbar, klein und menschlich** (zu spät, zweitbeste Wahl, verhaspelt), nie
  unfair und nie gefährlich (Propellerzone, Piste, Eigenbeschuss bleiben tabu).

### 3.6 Bewegung und Animation
- **Reynolds-Steuerung:** drei Schichten Auswahl → Steuerung → Fortbewegung. Für Personen in Räumen sind *Arrival*
  (abbremsen und stehen), *Separation*, *Path Following*, *Unaligned Collision Avoidance* und *Wander* nützlich.
  Quelle: https://ics-websites.science.uu.nl/docs/vakken/mcrws/papers_new/Reynolds%20-%201999%20-%20Steering%20behaviors%20for%20autonomous%20characters.pdf
- **Motion Matching (Ubisoft, For Honor; Holden):** Posen werden laufend aus großen Bewegungsdatenbanken nach Tempo und
  Bahn gesucht. Das ist sehr natürlich, braucht aber viel Bewegungsaufnahme und Werkzeuge.
  Quellen: https://www.gdcvault.com/play/1022985/Motion-Matching-and-The-Road, https://theorangeduck.com/page/code-vs-data-driven-displacement
  → **Für uns zu groß.** Stattdessen gibt es „Motion Matching light“: Blendspace nach Tempo, Start-, Stopp- und
  Dreh-Clips, Fußfesseln und eine geplante Endausrichtung (§5.3).
- **Godot 4.6 IK:** `TwoBoneIK3D` (Arm/Bein, immer deterministisch), `FABRIK3D`/`CCDIK3D`/`JacobianIK3D`,
  `SplineIK3D`, `LookAtModifier3D` (seit 4.4), `LimitAngularVelocityModifier3D` gegen zu schnelle Drehungen,
  `BoneConstraint3D`.
  Quelle: https://godotengine.org/article/inverse-kinematics-returns-to-godot-4-6/
  → Damit lassen sich Hinsetzen (Hüfte auf Sitz, Füße auf Boden), Hände aufs Pult oder an die Leiter und der Blick
  umsetzen, ohne neue Clips für jede Möbelhöhe.
- **Godot, viele animierte Figuren:** Ein Forenbericht nennt über 50 animierte Figuren problemlos und über 200, wenn
  AnimationPlayer außerhalb der Sicht oder in der Ferne abgeschaltet werden. `AnimationTree` gilt als teuer, Root Motion
  bricht beim Abschalten, weniger Knochen helfen.
  Quelle: https://forum.godotengine.org/t/performance-of-crowds-of-animated-rigged-characters-in-3d/130409
  → Wir brauchen höchstens ~30 Figuren, das ist mit LOD unkritisch (§7).

### 3.7 Folgerungen (Kurzfassung)
1. **Kopf (Utility + Vorrangschicht) und Beine (Wege, Steuerung, Animation) trennen** (L4D, Reynolds).
2. **Fachentscheidungen bleiben bei den bestehenden RoleBrains.** Kameraden entscheiden nur, *wo sie sind und was sie
   sichtbar tun*, und machen die Entscheidungen hörbar (F.E.A.R.-Zurufe).
3. **Nicht zu gut** (Sims): gewichtet aus den Top 3 wählen, Reaktionszeiten behalten.
4. **Sim-Uhr führt, Körper folgt** (GroundCrewBrain-LOD, L4D-Versetzen): Nur deterministische Zeiten wirken aufs Spiel.
5. **Zeilen-Datenbank mit Gedächtnis** (Ruskin, Nemesis) für Persönlichkeit ohne großen Aufwand.

---

## 4. Gewählte Architektur

### 4.1 Überblick

```
                      ┌──────────── SimClock (1 s, Server, deterministisch) ────────────┐
 NationAI/RoleBrains ─┤ Fachentscheidungen (unverändert, eingefroren)                    │
 (was die Rolle tut)  │        │ suggestion/reason, Council.ai_vote, Laufzettel           │
                      │        ▼                                                          │
 CrewRoster ──────────┤ Kameraden: Identität, Persönlichkeit, Zuordnung Rolle/Maschine    │
 (wer, wo, wann)      │ PlatzKoordinator (Gruppen-Agent je Nation)                        │
                      │ PersonaMind: Vorrangschicht → Utility (Top-3, SimRng) → Ablauf     │
                      │ Ablauf (HTN-light): Schritte mit Sim-Dauer, Reservierung SmartSpot │
                      └────────┬──────────────────────────────────────────────────────────┘
                               │ Absicht {Ablauf, Schritt, Ziel-Spot, Start-Tick, Soll-Ende}
                      ┌────────▼──────── Körper (Server; Clients spielen nach) ───────────┐
 PersonaBody          │ CrewCharacter + PersonaController (CrewIntent)                     │
 (wie es aussieht)    │ Wege: PlaceGraph (innen) / GroundNav (außen) → Steuerung           │
                      │ Animation: AnimationTree (Blendspace) + IK + Blick; LOD 0–3        │
                      │ Sprechzettel, Gesten, Geräusche                                    │
                      └────────────────────────────────────────────────────────────────────┘
```

**Grundsätze:**
- **Fachhirn bleibt Fachhirn.** `RoleBrain.think()` entscheidet weiter, was Nachschub, Platzleitung usw. befehlen,
  über `RoleService.submit(0, …)`, mit denselben Reaktionszeiten. Der Kamerad liest `suggestion`/`reason_for()` und
  macht daraus Handlung und Sprache.
- **Kein eingefrorener Vertrag wird geändert.** Neue Dienste in neuen Dateien (`ai/crewmates/`, `ui/crewmates/`), Hooks
  nur in Integrationsdateien (`match_setup.gd`, `sortie_dispatcher.gd`, `gefechtsstand.gd`, `airfield_phases.gd`) und
  als Hook-Wunsch im Bericht.
- **Gleiche Regeln für Mensch und KI.** Ein Kamerad benutzt dieselben Sitze (`SeatService`), Jobs (`JobBoard`), Befehle
  (`RoleService`) und Anfragen (`RequestBus`/`Laufzettel`) wie ein Mensch. Er sieht nur, was `NationView` zeigt.

### 4.2 Identität: `Persona` und `CrewRoster`

`Persona` (Sim-Daten, `RefCounted`, `to_array()/from_array()`):
- `id` (je Nation fortlaufend, feste Erzeugungsreihenfolge), `nation_id`, `name` (Namensliste je Nation, §4.7),
  `rank` (Dienstgrad, kosmetisch), `look` (Gesichts-/Kleidungsvariante, Mütze, Schnurrbart … aus `SimRng`).
- `post`: Rolle (`RoleService.Role`) oder `PILOT` oder `HELPER` (Schreiber, Melder, Hilfskraft).
- ~~`traits` (Persönlichkeit)~~ – **gestrichen (PO 25.12.: „Vergiss die Persönlichkeiten“).** Alle Personen eines
  Postens verhalten sich nach denselben Gewichten; Unterschiede entstehen nur aus Lage, Ermüdung und Zufall (Top-3).
- `drives` (laufende Werte): **Ermüdung** (steigt im Flug und bei Arbeit, sinkt bei Pause), **Flugdrang** (steigt am
  Boden bei Piloten, sinkt nach dem Flug), **Anspannung** (Angriff, Verluste; sinkt mit Zeit und Gesellschaft).
- `pilot`: `PilotRecord` (bei Piloten, siehe Karriereplan), `memory`: Fakten mit Ablauf-Tick (Zeilen-Gedächtnis).
- `activity`, `step`, `spot_id`, `step_end_tick`: aktueller Ablauf (§4.5).

`CrewRoster` (Node, `current`, Server; SimClock Phase BRAINS, Id 2 nach `NationAI` (0) und `SquadronPlanner` (1)):
- legt zu Partiebeginn je Nation die Kameraden an. **Vorschlag:** 5 Tisch-Rollen, 1 Schreiber/Melder und **je
  Maschine im Kontingent ein Pilot** (Start 7, `EconomyRules.start_aircraft`). Die drei Mechaniker bleiben
  `GroundCrewBrain` und bekommen nur Namen und Persönlichkeit (Frage 1).
- führt die **Zuordnung**: Wer hält welche Rolle, wer fliegt welche Maschine. Sie wird **parallel** zu `RoleService`
  geführt. Occupant 0 heißt weiter „KI führt“; der Roster sagt, *welche Person* das ist. Übernimmt ein Mensch die Rolle
  (`role_changed`), wird die Person frei und bekommt einen anderen Posten (Hilfskraft, Bereitschaft).
- ist für das Steckbrett die Quelle der Namensschilder („Lt. Brandt“ statt „KI“, `PegBoard.AI_PLATE` bleibt für den
  Vertragstest).

**Alternative „virtuelle Peers“ (verworfen):** Kameraden bekämen negative Peer-Nummern und wären echte Inhaber in
`RoleService`. Dagegen spricht, dass `ai_drives()` und `Council` dann nicht mehr „KI führt“ erkennen; die eingefrorene
Semantik „0 = KI“ bräche, und jede Prüfung `peer > 0` müsste angefasst werden.

### 4.3 Platz-Koordinator (Gruppen-Agent je Nation)

Nach dem Vorbild der Gruppen-Agenten in HZD und des L4D-Directors. Er hat keinen Körper, rechnet im SimClock alle 5 s
und teilt Aufträge zu, statt dass jede Person dasselbe ausrechnet:
- **Abdeckung:** Jede Tisch-Rolle hat eine Person am Pult oder einen Stellvertreter, außer während der
  Lagebesprechung.
- **Sorties:** `SortieDispatcher` bestimmt die *Maschine*, der Koordinator den *Piloten*: ausgeruht, dem Flugdrang
  nach, Maschine aus dessen Halle bzw. nahe. Bei Alarmstart gehen die Bereitschaftspiloten (§4.6, Frage 2).
- **Hilfe am Boden:** Hat das Bodenpersonal einen Stau (mehr offene Jobs als Personal), darf ein freier Kamerad
  (Pilot in Bereitschaft, Hilfskraft) als zusätzliche Hand einen Job nehmen. Er benutzt `JobBoard.request_step` wie ein
  Mensch, mit dem Tempo seiner Ausbildung (Entscheidung 22.11.: „besseres Personal schneller“), also **nicht
  schneller** als das Bodenpersonal.
- **Gesprächsregie:** begrenzt gleichzeitige Sprechzettel (höchstens 2 im Blick eines Menschen) und verteilt den Takt
  (Director-Prinzip: Häufigkeit, nicht Wirkung).

### 4.4 Entscheidungsmodell: Vorrangschicht + Utility mit Persönlichkeit + Rollenziel

**Ebene 1 – Vorrang (fest, wie Halo-Prioritätsliste):** Ereignisse unterbrechen alles darunter, in dieser Reihenfolge:
1. **Fliegeralarm / Bombentreffer in der Nähe** → Deckung (Splitterschutzgraben, Hallenwand, flach hinlegen).
2. **Alarmstart** (Bereitschaftspiloten) → zur Maschine rennen.
3. **Eigene Sortie zugeteilt** → Ablauf „Zur Maschine“.
4. **Glocke Lagebesprechung** → Ablauf „Zum Lagetisch“ (Rolleninhaber, Stellvertreter).
5. **Mensch spricht mich an / will meinen Platz** → reagieren (§6.3).
6. **Telefon/Zettel im eigenen Korb** → zum Pult (Werkstatt, Nachschub usw.).

**Ebene 2 – Utility (alle 5–10 s Sim-Zeit je Person, gestaffelt):** Aus ~10 Tätigkeiten wird gewählt:

| Tätigkeit | wer | Hauptgründe (Considerations) |
|---|---|---|
| Am Pult arbeiten | Rolleninhaber, Stellvertreter | Rollenpflicht × Pflichtgefühl, offene Zettel, Zeit seit letzter Entscheidung des Fachhirns |
| Lage am Lagetisch ansehen | Einsatzleiter, Aufklärung, Piloten | neue Meldungen, frisch gesteckte Ziele, Geselligkeit |
| An der Einsatztafel/Bewaffnungstafel | Piloten | neue Aufträge, eigener Wunschzettel, Flugdrang |
| Bereitschaft (Bank, Ofen, Karten, Zeitung) | Piloten, Freie | Ermüdung, Anspannung, Geselligkeit |
| Bei der eigenen Maschine nachsehen | Piloten | Maschine in Abfertigung, Sorgfalt |
| Bodenpersonal helfen | Freie Piloten, Hilfskraft | Job-Stau (Koordinator), Pflichtgefühl, keine Sortie in Sicht |
| Zettel austragen (Melder) | Schreiber/Melder | Zettel für einen Arbeitsplatz ohne Telefon (Epoche), Strecke |
| Mit jemandem reden | alle | Geselligkeit, Gedächtnis-Fakt „gibt Neues“, Mensch in der Nähe |
| Landung beobachten / Heimkehrer begrüßen | alle am Platz | eigene Maschine im Anflug, Anspannung |
| Pause / Kaffee | alle | Ermüdung |

- **Bewertung:** `score = Rollengewicht × Π Kurve(Consideration)` (PO: ohne Persönlichkeitsfaktor), Kurven als Daten
  (linear, Logistik, Stufe) in `.tres` wie `AIDifficulty`.
- **Zusammenhalt:** Die laufende Tätigkeit bekommt +15 % Bonus und hat eine Mindestdauer, damit niemand zappelt.
- **Nicht zu gut (Sims):** Gewählt wird gewichtet aus den besten drei mit `SimRng`, nie streng das Maximum.
- **Rollenziel:** Für Rolleninhaber ist „Am Pult arbeiten“ hoch gewichtet, solange das Fachhirn Arbeit hat (offene
  Anfrage, eben eingereichter Befehl, Frist). Ein Nachschub-Kamerad sitzt also, wenn Kolonnen anstehen, und vertritt
  sich die Beine, wenn alles läuft.

**Ebene 3 – Abläufe (HTN-light):** Jede Tätigkeit zerfällt in eine feste Schrittfolge aus drei Grundschritten nach
F.E.A.R.: **Gehen** (zu Spot/Punkt), **Animieren** (Geste, Arbeiten) und **Smart-Spot benutzen** (Stuhl, Lagetisch-Platz,
Tafel, Cockpitleiter, Bank, Telefon). Beispiel „Zur Maschine“:
`Aufstehen (Stuhl) → Gehen (Tür Anbau) → Gehen (Halle/Abstellplatz) → [warten: Schlepper/Abfertigung] → Rundgang (optional, Sorgfalt) → Einsteigen (Leiter/Flügel) → Pilotensitz übernehmen (SeatService) → AIPilotBrain fliegt`.
Jeder Schritt hat eine **Sim-Dauer** aus Weglänge (`GroundNav.path_length` bzw. `PlaceGraph`) ÷ Tempo plus feste
Animationszeiten. Das ist deterministisch und reicht für Zeitraffer und Headless-Tests.

**Verworfene Alternativen:**
- *Reiner Zustandsautomat* (wie `AIController`/`AirfieldPhases`): unübersichtlich bei 10 Tätigkeiten × Ereignissen.
- *GOAP*: Planung lohnt bei vielen kombinierbaren Aktionen. Unsere Abläufe sind kurz und bekannt; dazu kommen teure
  Vorbedingungen und schwer erklärbare Pläne.
- *Behavior Tree für die Auswahl*: gut für die Ausführung, für die Abwägung „Pult oder Bodenpersonal helfen oder
  Pause“ aber starr. Die Vorrangschicht übernimmt den BT-Anteil.
- *LLM/Sprachmodell zur Laufzeit*: nicht deterministisch, Kosten und Latenz, keine Gewähr für Regeltreue (Zahlen im
  Funk, Feindwissen). Höchstens später offline als Werkzeug, um Zeilen-Varianten zu schreiben, die dann fest in den
  Daten stehen.
  *Nachtrag 01.01.2027 (PO):* als optionale, abschaltbare **Sprechschicht** geprüft (NobodyWho) – Entscheidungen
  bleiben hier, das Modell formuliert nur die schon gewählte Zeile um; siehe `docs/ki_sprache_nobodywho.md`.

### 4.5 Determinismus: „Sim-Uhr führt, Körper folgt“

- `CrewRoster`, Koordinator und `PersonaMind` laufen **nur im SimClock** (Phase BRAINS, Id 2), Zufall nur aus
  `SimRng.make(&"persona", nation, id)`. Dictionaries werden sortiert, die Reihenfolge ist Nation → Id.
- Eine Absicht ist `{Ablauf, Schritt, Spot, start_tick, end_tick}`. **Was aufs Spiel wirkt** (Pilot an Bord, Person am
  Tisch anwesend, Stimme abgegeben, Job begonnen), passiert **zum `end_tick`**, nicht wenn der Körper ankommt.
- Der Körper folgt nur. Hängt er mehr als 3 s hinterher, beeilt er sich (rennen). Hängt er mehr als 10 s hinterher und
  sieht ihn niemand (`UNSTICK_SEEN_M`-Prüfung gegen alle Menschen-Kameras), wird er versetzt (L4D). Ein Körper vor dem
  Soll wartet am Ziel (Spot reserviert, Idle).
- **Headless/Zeitraffer:** Es gibt keine Körper, nur Absichten. `to_array()` geht in `MatchSetup.to_array` und damit in
  den Partie-Hash.
- **Einzige Rückkopplung Körper → Sim:** Ein Mensch blockiert einen Spot (sitzt auf dem Stuhl) → Neuplanung im
  nächsten SimClock-Schritt. Das kommt aus `ServerRequests` und ist damit ein geordnetes Ereignis.

### 4.6 Balance-Stufen

| Stufe | Kameraden wirken auf | Erwartung | Messung |
|---|---|---|---|
| **A „Darstellung“** | nichts Fachliches; Pilot „an Bord“ läuft parallel zu Abfertigung/Schlepper | EconomyEvents-Hash mit/ohne Kameraden **gleich** (Zeitraffer); echte Flüge: Startzeiten ±10 s | `test_personas_neutral_hash`, `player_events`, RoleSim |
| **B „Wege kosten Zeit“** | Alarmstart: Weg zur Maschine (gilt für Menschen sowieso); Stellvertreter-Wechsel am Pult | Alarmstart beider Nationen gleich langsamer (Ziel ≤ +30 s mit Sitzbereitschaft) | Alarm-Bestzeit-Messung, Abfangquote |
| **C „Personen zählen“** | Ermüdung (wer fliegt), Fähigkeiten der Piloten (Karriereplan), Ortsregel „befehlen nur am Pult“ | Angriffe im Band 8–12 min; Prüfwerte (a)–(d) | `balance_check` Seeds 1–5, `test_ai_nation_full_match` |

Stufe A kommt zuerst und wird einzeln abgenommen. B und C sind Lobby-Optionen, bis die Messwerte stimmen (Frage 3).

**Historischer Hinweis zu B:** Bereitschaftsrotten saßen oft schon im Cockpit oder an der Maschine
(„Sitzbereitschaft“). Das ist eine glaubwürdige Abhilfe, wenn der Weg den Alarmstart zu sehr bremst.

### 4.7 Namen und Aussehen

- Je Nation eine **fiktive Namensliste**, aus `SimRng` gezogen, ohne Doppelte in der Partie (Nachfolger „II“, „III“).
  **Zwei erfundene Klangfamilien (PO F7, zur Freigabe):**
  - **Blau „Nordmark-Klang“** – harte Anlaute, kurze Silben, Endungen -ak/-ek/-and/-holt/-mar/-vik/-und.
    Nachnamen: Brannak, Torvund, Haldmar, Kessvik, Ostrand, Vennholt, Raldek, Fjornak, Grimsand, Hegmund, Arnvik,
    Skaldt, Tolmar, Brekholt, Dranvik, Eskmar, Faldek, Gundvar, Hossand, Jorvek, Karstund, Lennak, Morvik, Norrholt,
    Orvand, Pellmar, Ragnek, Steinvik, Tarnholt, Ulvmar, Valdek, Wennsand, Askholt, Bardvik, Corvand, Dalmund, Eldvik,
    Frostak, Gorrmar, Hjalvek. Vornamen: Arnulf, Bjarn, Edmar, Folke, Gunnar, Halvard, Ivar, Jostein, Kettil, Lennart,
    Magnar, Orvald, Ragnar, Sigvard, Torleif, Ulvar.
  - **Rot „Südküsten-Klang“** – weiche Anlaute, offene Vokale, Endungen -ari/-eno/-esca/-ovi/-ell/-anto.
    Nachnamen: Varenti, Castrell, Moravi, Delsano, Pelanto, Soravi, Liverno, Tassari, Benesca, Corvello, Damiano,
    Esperi, Ferrano, Galvesca, Ilmari, Lunetti, Marveno, Nerissi, Orlanto, Paveri, Quessari, Rosvelli, Sabrano,
    Tolvesca, Umbretti, Valsano, Zarelli, Abrenti, Bellovi, Calvari, Doressi, Elvano, Fiorell, Granesca, Imbari,
    Lorvetti, Mersano, Novelli, Ostrari, Pirovi. Vornamen: Adriano, Benedo, Cassio, Dario, Emilio, Fausto, Giano,
    Ilario, Leandro, Marzio, Nerio, Orsino, Pietro, Renzo, Silvano, Tullio.
  - Einzelne Vornamen klingen an reale Namen an (Gunnar, Emilio …) – für die Epoche gewollt; die Nachnamen sind
    erfunden. Austausch einzelner Namen ist reine Datenpflege.
- Aussehen: 3–4 Gesichter bzw. Kopf-Varianten, Mütze/Haube/Feldmütze, Schnurrbart, Brille, Fliegerkombi vs.
  Uniformrock vs. Mechaniker-Overall. Vorhandenes Modell `crew_mechanic.glb` plus Kleidungs-Varianten (Grafik-Strang).
- Namen erscheinen auf dem Steckbrett, auf Stimmkarten (`ServerRequests.name_of`-Fallback), auf dem
  Sprechzettel, in Funkzeilen („Lt. Brandt, Nachschub: Kolonne zwei rollt“) und auf dem Rumpf (Maschinennummer +
  Pilotenname auf der Einsatztafel).

---

## 5. Bewegung und Animation

### 5.1 Wege
- **Innen (neu: `PlaceGraph`):** ein kleiner, handgesetzter Wegegraph für Anbau und Halle aus den Daten von
  `Workplaces`/`OfficeAnnex` (Tür, Gänge, Anfahrpunkte je Pult, Plätze am Lagetisch je Rolle, Steckbrett, Tafeln, Ofen,
  Garderobe, Hallentor, Stellplätze). A* auf ≤ 60 Knoten, deterministisch. Grund: `GroundNav` behandelt die Halle als
  Hindernis und ist auf das Vorfeld ausgelegt.
  **Abhängigkeit:** Branch `m4-9-hallen` ändert gerade Hallenmaße, Anbau-Versatz und Stellplätze (`b304946`,
  `2eb227f`). `PlaceGraph` wird erst nach dessen Merge gebaut, aus denselben Daten statt aus festen Zahlen.
- **Außen:** `GroundNav` wie das Bodenpersonal, mit Personen-Abstand (`CREW_CLEAR`) und Propellerzone.
- **Übergang:** Hallentor und Anbau-Tür sind „Portale“ zwischen beiden Graphen.

### 5.2 Steuerung (Reynolds, angepasst)
- **Pfad folgen** mit geglätteten Ecken (Vorausschau 1,2 m), **Ankunft** mit Abbremsen und **geplanter
  Endausrichtung**: Der Spot gibt Position *und* Blickrichtung vor, die letzten 1,5 m drehen sanft auf die Endrichtung,
  damit das Hinsetzen nicht mit einem Ruck beginnt.
- **Separation/Ausweichen** gegen andere Figuren (`GroundNav.walkers`) mit Vorhersage. In engen Stellen (Tür, Gang am
  Lagetisch) gilt eine **Tür-Regel**: Wer zuerst reserviert, geht; der andere wartet 0,5–1,5 s, tritt zur Seite und
  nickt („Bitte“). Das ist billig, glaubwürdig und vermeidet Knäuel.
- **Mensch hat Vorrang:** Kameraden weichen Spielerfiguren aus und laufen nie durch sie hindurch.
- **Tempo nach Lage:** schlendern (Pause), gehen (Arbeit), eilen (Glocke, Telefon), rennen (Alarm, Fliegeralarm).
  `CrewCharacter` hat Gehen 1,6 / Sprint 4,5 m/s; dazu kommt ein Schlendern mit 1,1 m/s.

### 5.3 Animation („Motion Matching light“)
- **Fortbewegung:** `BlendSpace1D` idle ↔ schlendern ↔ gehen ↔ rennen nach Tempo statt harter Zustandswechsel. Dazu
  **Start/Stopp** als kurze Übergänge, **Drehen am Platz** (90°/180°) statt Rutschen und Fußfesseln beim Stehen (keine
  gleitenden Füße).
- **Neue Clips (Mindestsatz):** hinsetzen, sitzen-schreiben, sitzen-telefonieren, aufstehen, stehen-reden (2
  Varianten), zeigen (Karte/Ferne), Hand heben (Abstimmung), Karte auf den Lagetisch legen/stecken, über den Tisch
  beugen, Daumen hoch/Nicken/Kopfschütteln, Leiter/Flügel hinauf + ins Cockpit, aus dem Cockpit, auf der Bank sitzen,
  rauchen/Tasse, in Deckung gehen. Zusammen 18–22 Clips.
- **Quelle:** Das Modell nutzt die Godot-Humanoid-Knochennamen (`LeftUpperLeg` …, siehe `DeskFigure`), Retargeting
  über `SkeletonProfileHumanoid` ist also möglich. Kandidaten sind CC0-Bibliotheken (z. B. Quaternius) oder eigene
  Keyframes per Skript wie bisher. **Lizenz und Eignung prüft der Grafik-Strang** (`docs/asset_lizenzen.md`, Frage 13).
- **IK (Godot 4.6):** `TwoBoneIK3D` für Füße (Boden, Stuhlleiste), Hände (Pult, Tischkante, Leiter, Telefonhörer),
  `LookAtModifier3D` für Kopf und Blick (Sprecher, Papier, landende Maschine, Mensch in der Nähe; mit Abklingzeiten wie
  bei Elizabeth), `LimitAngularVelocityModifier3D` gegen Zucken. Hinsetzen wird so: Clip „hinsetzen“ + Hüfte per Wurzel
  auf die Sitzhöhe des Spots + Füße per IK. Die heutige `DeskFigure.sit()`-Knochendrehung bleibt als LOD-2-Pose.
- **Kleine Lebendigkeit:** Atmen und Gewichtsverlagerung im Idle, Papier umblättern, gelegentlich Blick zur Tür, wenn
  sie aufgeht. Alles in LOD 0/1.

### 5.4 Einsteigen und Aussteigen am Flugzeug
- Spot „Cockpit“ je Flugzeugtyp aus `AircraftMarkers` (Leiter/Flügelwurzel links, Einstiegsgriff). Ablauf: hingehen →
  Flügel hinauf (Clip + Hand-IK an den Griff) → einsteigen → **Sitz übernehmen** (`SeatService`, wie die Spielerfigur
  heute) → `AIPilotBrain` übernimmt die Steuerung. Aussteigen umgekehrt, danach Rundgang und Gespräch mit dem
  Mechaniker (Zeile „Kühler schwitzt, bitte nachsehen“), dann Bericht.
- **Mensch übernimmt die KI-Maschine** (`PilotAssignment.take_over`): Der KI-Pilot steigt aus („Sie wollen sie? Bitte,
  sie zieht nach links“), tritt zur Seite und geht in Bereitschaft. Heute verschwindet der Körper nur.

---

## 6. Kommunikation und Zusammenspiel mit Menschen

### 6.1 Kanäle

| Kanal | wann | Form | Regeln |
|---|---|---|---|
| **Sprechzettel** (Untertitel über dem Kopf) | Person ≤ 15 m und im Bild | kleiner Papierstreifen im Zeitstil (`PeriodTheme`), Name + 1 Zeile, 3–5 s | höchstens 2 gleichzeitig; abschaltbar; keine Lagerzahlen außer für die zuständige Rolle |
| **Funk** (bestehend 0–8) | Person fern oder im Flug | Textzeile mit Absendername, optional Funkrauschen | Realismus-HUD: keine Zahlen außer Kolonnennummer/Plot-Spanne; Feindziele nur, wenn bekannt |
| **Zettel/Telefon** (bestehend) | Anfragen zwischen Rollen | Melder trägt den Zettel sichtbar zum Korb; Telefon klingelt | KI-Melder nur, wenn das Telefon fehlt bzw. in der Epoche „Laufzettel“ |
| **Gesten** | immer in LOD 0/1 | zeigen, winken, nicken, Hand heben, Daumen | ersetzen Zeilen, wo es geht (weniger Text) |
| **Stimme** | optional | Phase 1: kurze „Gemurmel“-Silben je Persönlichkeit + Funkrauschen; später aufgenommene Satzbausteine (Arma-Prinzip) | Frage 5 |

### 6.2 Zeilen-Datenbank (nach Ruskin)
- `BarkRules` (.tres/Tabelle): Regel = `{concept, criteria[], lines[], then_facts[], cooldown_s}`. Konzepte z. B.
  `desk_decision` (Fachhirn hat befohlen; Argument = `reason_for`), `vote` (Argument = `ai_vote`-Grund), `request_to_human`,
  `request_answer`, `landed_report`, `greet`, `idle_chat`, `bomb_near`, `comrade_lost`, `sortie_assigned`,
  `alarm`, `yield_seat`.
- Eine Anfrage enthält die Fakten Sprecher (Rolle, Persönlichkeit, Dienstgrad, Gedächtnis), Hörer (Mensch/KI, Rolle) und
  Lage (aus `NationView`: Schutzphase, letzter Treffer, Kriegskraft-Trend grob, Wetter). **Die spezifischste Regel
  gewinnt**, Gleichstände entscheidet `SimRng`. Gedächtnis-Fakten verhindern Wiederholung und erzeugen Rückbezüge
  („Wieder die Raffinerie …“).
- Zeilen sind Vorlagen mit Platzhaltern für Namen, Ziel (nur bekannte), Richtung (Himmelsrichtung) und Kolonnennummer.
  Ein Test prüft „keine Ziffern außer erlaubten“ wie `test_no_stock_numbers_in_hud`.
- Startumfang: ~40 Konzepte × 3–6 Varianten × 2 Tonlagen (ruhig/nervös) ≈ 300–400 Zeilen auf Deutsch.

### 6.3 Mensch ↔ Kamerad
- **Ansprechen** (Interaktion E/A an einer Person, Kreismenü wie das Befehlsrad): „Was machst du?“ (Person sagt ihren
  Ablauf und den Fachgrund), „Komm mit“ (zum Lagetisch/zur Maschine), „Hilf beim Abfertigen“ (ein Job), „Übernimm
  kurz meine Rolle“ (Stellvertreter), „Wie steht's?“ (Status der Rolle, gleiche Regeln wie Funk „Status?“). Läuft über
  `ServerRequests.talk(persona_id, topic)` (Server prüft).
- **Platz frei machen:** Will ein Mensch ans Pult einer KI-Rolle (heute verschwindet die Figur, M4.9), steht der
  Kamerad auf, schiebt den Stuhl zurück, sagt eine Zeile und tritt zur Seite. Übernimmt der Mensch die Rolle, wird der
  Kamerad Hilfskraft bzw. Pilot in Bereitschaft. Nimmt er nur Einblick, setzt sich der Kamerad wieder, wenn der Mensch
  geht.
- **Mensch fliegt:** Sein Stellvertreter (die Person, die die Rolle vorher hatte, sonst der Schreiber) setzt sich ans
  Pult. Bei der Landung erstattet er Bericht: Die vorhandenen `RoleDesk.end_flight`-Zeilen werden zum Gespräch am Pult
  bzw. zum Zettel.
- **Anfragen an Menschen** (`RequestBus`, bestehend): kommen mit Gesicht und Name. **Drossel:** höchstens eine
  unaufgeforderte Anfrage bzw. ein Vorschlag je Mensch je 3 min (Lobby „gesprächig/normal/still“, Frage 6). Die KI
  fragt nie zweimal dasselbe innerhalb der vorhandenen Sperrzeit (`Council`-Sperre, Laufzettel-Regeln).
- **Vorschläge:** Ein KI-Rolleninhaber kann am Lagetisch eine Frage stellen (`Council.propose`, gibt es schon für
  Einsatzleiter/Werkstatt) und tritt dafür sichtbar an den Tisch. Zeile: Thema + `reason`.

### 6.4 Zeigen (Ping)
Taste „Zeigen“ (frei belegbar): Die Spielerfigur zeigt auf das, was im Blick ist (Maschine, Tafel, Kartenstelle am
Lagetisch, Lkw). Kameraden in 15 m schauen hin. Passt ein Konzept, antworten sie („Maschine drei? Die bekommt gleich
Bomben.“) oder handeln, wenn es eine erlaubte Kurzbitte ist (z. B. „hierher“ an einen Helfer). Die Figur zeigt auch für
andere Menschen sichtbar. Test nach Apex-Muster: ohne Sprachchat spielen.

### 6.5 KI ↔ KI
Sichtbar machen, was ohnehin passiert: Laufzettel Nachschub → Werkstatt wird ein kurzer Gang mit Übergabe. Die
Abstimmung wird ein Halbkreis am Lagetisch mit Handzeichen und je einer Zeile. Ein Gespräch zwischen zwei Freien ist
eine Ruskin-Kette mit höchstens 3 Zeilen; es bricht ab, wenn die Lage sich ändert (Glocke, Alarm). **Inhaltlich** ändert
das nichts: Die Fachhirne reden weiter über `RequestBus`/`Laufzettel`.

### 6.6 Fehler (nur sichtbar und klein; PO: keine Persönlichkeiten – Auslöser sind nur Zufall und Lage)

| Fehler/Eigenart | Auslöser | Wirkung | Grenze |
|---|---|---|---|
| kommt 10–20 s später zur Besprechung | telefoniert gerade, Sorgfalt niedrig | Stimmkarte kommt später, innerhalb der Frist 90 s | nie Frist verpassen |
| wählt die zweitbeste Tätigkeit | Top-3-Wahl | geht z. B. erst Kaffee holen | Vorrang-Ereignisse nie betroffen |
| verhaspelt sich, korrigiert | Gemüt nervös, Anspannung hoch | Zeile „Kolonne drei – äh, zwei“ | Inhalt am Ende richtig |
| vergisst die Mütze, kehrt um | selten, Sorgfalt niedrig | 5–10 s Umweg vor Einsatz | nie bei Alarmstart |
| zögert am Pult | Gemüt nervös | Sitzt, blättert, steht dann auf | Fachhirn-Takt unverändert |
| Stille nach Verlust | Kamerad gefallen | Gespräche gedämpft, Blick zur Ehrentafel | 2–3 min, Wirkung kosmetisch |

**Tabu:** Eigenbeschuss, Propellerzone, Piste queren bei Start/Landung, Fakten erfinden, Feindwissen ohne Intel,
Spielerfiguren blockieren.

---

## 7. Leistungsbudget

**Mengen:** je Nation ca. 13–14 Kameraden (5 Rollen + 1 Melder + 7 Piloten) plus 3 Mechaniker (gibt es schon). Für zwei
Nationen sind das ~28 neue Figuren. In der Nähe eines Menschen sind gleichzeitig selten mehr als 10–12 sichtbar
(Anbau + Vorfeld eigener Platz).

**Zielwerte (Messung mit `MatchPerf`, gleicher Rechner wie `test_match_frame_cost`):**

| Teil | Budget Mittel | Budget Spitze | Maßnahme |
|---|---|---|---|
| Kopf (Roster, Koordinator, Utility) | ≤ 0,05 ms/Frame | ≤ 0,3 ms im SimClock-Schritt | gestaffelt: je Schritt ≤ 4 Personen entscheiden; Kurven als Tabellen |
| Wege (PlaceGraph/GroundNav) | ≤ 0,05 ms | ≤ 0,5 ms | Pfad nur bei Schrittwechsel; Innen-Graph vorberechnet; `GroundNav`-Statistik |
| Körper + Steuerung (LOD 0/1) | ≤ 0,2 ms | ≤ 0,4 ms | kinematisch, ohne Kollision mit Flugzeugen (wie Mechaniker); Separation nur im 3-m-Umkreis |
| Animation + IK | ≤ 0,2 ms | ≤ 0,4 ms | LOD-Stufen unten |
| **Summe Kameraden** | **≤ 0,5 ms** | **≤ 1,0 ms** | Test `test_perf_crewmates` |

**LOD-Stufen (je Figur, je Frame aus dem Abstand zur nächsten Menschen-Kamera und der Sicht):**
- **LOD 0 (≤ 20 m, im Bild):** AnimationTree 60 Hz, IK (Füße, Hände, Blick), Sprechzettel, Gesten.
- **LOD 1 (20–80 m oder nicht im Bild ≤ 20 m):** AnimationTree, kein IK, Separation vereinfacht.
- **LOD 2 (80–300 m):** Animation manuell mit 10–15 Hz (`AnimationMixer` im Modus manual), keine Schatten; am Pult die
  heutige `DeskFigure`-Pose.
- **LOD 3 (> 300 m, anderer Raum ohne Sicht, Gegnernation ohne Beobachter, headless):** kein Körper bzw. versteckt, nur
  Sim-Absicht. Der Anbau ist ein geschlossener Raum: Steht keine Kamera im Anbau oder an Tür bzw. Fenster, sind die
  Figuren darin LOD 3.

**Gegnernation:** Ihr Platz liegt km entfernt. Ihre Kameraden laufen fast immer in LOD 3 (nur Sim) und kosten nur den
Kopf-Anteil.

---

## 8. Mehrspieler (server-autoritativ)

- **Server** hält Roster, Absichten, Spots und Körper (wie heute alle Bodenfiguren). Ändern dürfen nur der SimClock
  und `ServerRequests` (mit `multiplayer.get_remote_sender_id()`). Jede neue öffentliche Änderungsfunktion lehnt
  `Authority.simulate_client` ab, mit Test (Vertrag §1 Nr. 2).
- **Replikation (mit M5):** Statt Positionen 60 Hz zu senden, werden **Absichten** gesendet: `{persona, Ablauf, Schritt,
  Spot, start_tick, end_tick, Pfad-Ziel}`, zuverlässig und nur bei Änderung. Der Client berechnet denselben Pfad
  (deterministischer Graph) und spielt die Animation lokal. Dazu kommen Korrektur-Schnappschüsse (Position/Gier) mit
  2 Hz nur für Figuren im Relevanzradius (≤ 150 m) jedes Clients. Sprechzeilen gehen als Ereignis `{persona, concept,
  line_id, args}`; der Text entsteht beim Empfänger (wie `RadioReports.text`).
- **Spots:** Reservierung nur auf dem Server; ein Client, der einen Stuhl will, fragt (`ServerRequests.seat_spot`).
  Mensch verdrängt KI, das Ergebnis geht an alle.
- **PvP:** Kameraden der Gegnernation folgen denselben Regeln und Daten (gleiche Klassen wie `NationAI`). Ihre Zeilen
  sieht nur die eigene Nation (Funk, Sprechzettel nur in Hörweite der eigenen Leute).
- **Bandbreite (Schätzung):** 28 Kameraden × ~1 Absicht/20 s × ~40 Byte ≈ 60 Byte/s, dazu Korrekturen 12 Figuren ×
  2 Hz × 16 Byte ≈ 400 Byte/s je Client. Das ist unkritisch.

---

## 9. Tests

| Test | prüft |
|---|---|
| `crewmates/test_roster_deterministic` | gleiche Seeds → gleiche Namen, Zuordnung, Absichten (`to_array`-Hash über 30 min Zeitraffer) |
| `crewmates/test_personas_neutral_hash` | **Stufe A:** EconomyEvents-Hash, RoleSim-Ergebnis und Sortie-Zahlen mit/ohne Kameraden gleich |
| `crewmates/test_utility_top3_and_hysteresis` | keine Wechsel unter Mindestdauer; Verteilung Top-3; Vorrang schlägt Utility |
| `crewmates/test_sit_and_stand` | Spot-Reservierung, Hüfte auf Sitzhöhe ±3 cm, Füße am Boden, Stuhl wird zurückgeschoben, kein Überlappen der Kollision |
| `crewmates/test_briefing_walk_and_vote` | Glocke → alle KI-Personen ≤ 30 s an ihren Tischplätzen; Stimmen = `ai_vote`; Zeile je Stimme |
| `crewmates/test_pilot_walks_boards_launches` | Sortie → Pilot geht → steigt ein (`SeatService`) → Start; Startverzug ≤ 10 s (Stufe A) |
| `crewmates/test_human_displaces_persona` | Mensch am Pult → Figur steht auf, tritt zur Seite; Rolle übernommen → neuer Posten; Steckbrett-Name |
| `crewmates/test_take_over_aircraft_persona` | `PilotAssignment.take_over` → KI-Pilot steigt sichtbar aus |
| `crewmates/test_bark_rules` | spezifischste Regel gewinnt; Abklingzeit; keine Ziffern; Feindziel nur bei bekanntem Intel |
| `crewmates/test_request_throttle` | ≤ 1 unaufgeforderte Anfrage je Mensch je 3 min |
| `crewmates/test_body_follows_sim` | Körper zu spät → eilt; > 10 s und unbeobachtet → versetzt; beobachtet → nie versetzt |
| `crewmates/test_client_rejected` | `talk`, `seat_spot`, Zeigen als simulierter Client → Server prüft |
| `crewmates/test_headless_abstract` | Zeitraffer/Selbsttest ohne Körper: gleiche Absichten, keine Fehler im Log |
| `crewmates/test_perf_crewmates` (slow) | Budget §7; `test_match_frame_cost` bleibt grün |
| Bilder `tools/screenshot_crewmates.gd` | Anbau mit Kameraden, Abstimmung, Pilot an der Leiter, Gespräch an der Maschine (für den PO) |

Alle M1–M4-Tests und `export` bleiben grün; `test_contract_m4` unverändert.

---

## 10. Arbeitspakete (Reihenfolge, Aufwand in Agenten-Tagen)

| # | Paket | Inhalt | Aufwand | hängt ab von |
|---|---|---|---|---|
| **K0** | Schnitt | Datentypen `Persona`, `CrewRoster`, Absicht, `BarkRules`; Hook-Liste für Integrationsdateien; Testgerüst | 0,5 | – |
| **K1** | Identität | Namen, Aussehen-Varianten (Daten), Roster-Zuordnung, Steckbrett-Namen, Stimmkarten-Namen, Funk-Absender; `DeskFigure` zeigt die Person; Stufe-A-Hash-Test | 1,0 | K0 |
| **K2** | Wege innen | `PlaceGraph` (Anbau, Halle, Portale), Smart-Spots (Stuhl, Tischplatz, Tafel, Steckbrett, Bank, Ofen, Cockpit), Steuerung (Glätten, Ankunft mit Endausrichtung, Separation, Tür-Regel) | 1,5 | K0, **Merge m4-9-hallen** |
| **K3** | Animation | Clip-Satz (§5.3) beschaffen bzw. bauen + Retargeting, AnimationTree mit Blendspace, IK/Blick, LOD 0–3 | 2,0 | Grafik-Strang (Lizenz), K2 |
| **K4** | Kopf | Vorrangschicht, Utility mit Kurven/Persönlichkeit, Abläufe (Pult, Lagetisch, Maschine, Bereitschaft, Melder, Helfen), Koordinator, Sim-Uhr/Körper-Abgleich | 2,5 | K1, K2 |
| **K5** | Sprechen | Zeilen-Datenbank (~300 Zeilen), Sprechzettel, Funk mit Namen, Gesten, Ansprechen-Menü, Zeigen, Drossel, Gesprächsregie | 2,0 | K4 |
| **K6** | Flugzeug-Kette | Einsteigen/Aussteigen, Übergabe bei `take_over`, Startbedingung „Pilot an Bord“, Rundgang + Mechaniker-Gespräch, Bericht | 1,0 | K3, K4 |
| **K7** | Messen | Leistung (§7), Balance Stufe A (Hash) und B (Alarmstart), `player_events`, Bilder für den PO | 1,0 | K1–K6 |
| **K8** | Mehrspieler | Absicht-Replikation, Korrekturen, Spot-RPCs, Zeilen-Ereignisse | 1,5 | M5-Netz (oder ENet-Testaufbau) |
| **K9** | Feinschliff | nach PO-Test: Tempo, Häufigkeit, Gesten, Zeilen; F8-Abschnitt „Kameraden“ | 1,0 | PO-Test |

**Summe ≈ 14 Agenten-Tage.** Sinnvoller Schnitt für einen ersten PO-Test: **K0–K4 + K6 + K7 (≈ 9,5 Tage)**, mit nur
Text-Zeilen aus K5-Kern (Abstimmung, Entscheidung, Landung). Danach K5 voll, K8 mit M5, K9.

**Modelle je Paket (Entscheidung 19.12.):** K2/K4/K6 Integration → Opus; K1/K5 (Daten, Zeilen) → Sonnet; K3 Asset-Suche
→ Sonnet, Einbau Opus; K7 Messen → Sonnet; Prüfaufgaben → Haiku.

---

## 11. Risiken

| Risiko | Wahrscheinlichkeit/Wirkung | Gegenmittel |
|---|---|---|
| **Konflikt mit `m4-9-hallen`** (Hallenmaße, Anbau, Stellplätze ändern sich gerade) | hoch / mittel | K2 erst nach Merge; Graph aus Daten statt Zahlen; nur lesen bis dahin |
| **Bewegung wirkt hölzern** (keine Bewegungsaufnahme, wenige Clips) | mittel / hoch | Blendspace + Start/Stopp + IK + Endausrichtung; früh Bilder/GIF an den PO; lieber weniger, dafür flüssige Abläufe |
| **Animations-Lizenzen** | mittel / mittel | nur CC0 bzw. selbst erstellt, Prüfung im Grafik-Strang, Eintrag in `asset_lizenzen.md` |
| **Balance kippt durch Wege/Ermüdung** | mittel / hoch | Stufen A → B → C, jede einzeln messen; Sitzbereitschaft; Lobby-Optionen |
| **Determinismus bricht** (Körper wirkt auf Sim) | niedrig / hoch | nur `end_tick` wirkt; Hash-Tests mit/ohne Körper; headless ohne Körper |
| **Leistung im 2-Kern-Container/llvmpipe** | mittel / mittel | LOD 3 für Anbau ohne Kamera; Messung mit `MatchPerf`; Clips mit wenigen Knochen |
| **Zuviel Gerede nervt** | mittel / mittel | Drossel, Gesprächsregie, Lobby „still“, Gesten statt Text |
| **Eingefrorene Dateien** (RoleService, NationAI, RoleBrain) | sicher / niedrig | nur lesen; neue Dienste daneben; Hook-Wünsche an Integration |
| **Netz (M5) fehlt noch** | sicher / mittel | Absicht-Modell jetzt schon so bauen, dass es replizierbar ist; K8 mit M5 |
| **Umfang wächst** (Rottenflieger, Gespräche …) | hoch / mittel | feste Paketgrenzen; Rottenflieger als eigenes späteres Paket |
| **Spiel-Logik mit Figuren headless schwer prüfbar** (Optik) | sicher / mittel | Bild-Werkzeug je Paket, Messwerte (Hüfthöhe, Fußkontakt, Überlappung) als Tests |

---

## 12. Offene Fragen an den PO (je mit Empfehlung)

1. **Wie viele KI-Personen je Nation?** *Empfehlung:* 5 Tisch-Rollen + 1 Schreiber/Melder + 1 Pilot je Maschine im
   Kontingent (Start 7). Die 3 Mechaniker bekommen Namen und Persönlichkeit, bleiben aber Bodenpersonal.
2. **Alarmstart: Wo warten Bereitschaftspiloten?** *Empfehlung:* Bereitschaftsrotte (2 Piloten) wartet auf der Bank
   an der Maschine bzw. in Sitzbereitschaft, alle anderen im Anbau. So wird der Alarmstart nicht spürbar langsamer
   (Balance-Stufe B).
3. **Ortsregel für die KI:** Dürfen KI-Rolleninhaber nur am Pult befehlen (wie Menschen)? *Empfehlung:* zuerst **nein**
   (Stufe A, Balance bitgleich), später als Option **ja**, nach Messung (Stufe C).
4. **Sprechzettel über dem Kopf oder nur Funk/Untertitel unten?** *Empfehlung:* kleine Papier-Zettel über dem Kopf, nur
   ≤ 15 m und im Bild, abschaltbar. Im Flug nur Funkzeilen.
5. **Stimmen:** nur Text, Gemurmel-Silben oder echte Sprachaufnahmen? *Empfehlung:* Phase 1 Text + Gemurmel/Funkrauschen.
   Aufgenommene Satzbausteine erst, wenn die Sprache der fiktiven Nationen feststeht.
6. **Wie gesprächig?** *Empfehlung:* Lobby „gesprächig / normal / still“, Standard normal = höchstens 1 unaufgeforderte
   Anfrage bzw. ein Vorschlag je Mensch je 3 min.
7. **Namen:** Welcher Klang je Nation (fiktiv)? *Empfehlung:* zwei erfundene Klangfamilien, die sich deutlich
   unterscheiden. Der PO gibt Richtung oder Beispiele vor, der Agent erzeugt Listen mit 80 Namen je Nation zur Freigabe.
8. **Sichtbare kleine Fehler** (zu spät, verhaspeln, Mütze vergessen)? *Empfehlung:* ja, nur kosmetisch bzw. wenige
   Sekunden, nie bei Alarm, nie spielentscheidend (§6.6).
9. **Dürfen Rolleninhaber-KIs selbst fliegen?** *Empfehlung:* ja, selten (Einsatzleiter/Aufklärung bei Aufklärungsflug
   oder Großangriff), höchstens eine Rollenperson gleichzeitig in der Luft, nie während einer Lagebesprechung. Die Rolle
   führt dann der Schreiber als Stellvertreter (gleiche Fachentscheidungen).
10. **Persönlichkeit und Fachentscheidungen:** Darf die Persönlichkeit die Policy färben (vorsichtiger Nachschub =
    `SPARING`)? *Empfehlung:* ja, aber nur über die vorhandene Policy (kein neuer Hebel) und für beide Nationen gleich
    verteilt.
11. **Befehle an KI-Kameraden** (z. B. „Flieg mit mir als Rottenflieger“)? *Empfehlung:* Ansprechen-Menü mit
    „Komm mit“, „Hilf hier“ und „Vertritt mich“ jetzt; Rottenflieger als eigenes späteres Paket (braucht Formationsflug
    im `AIPilotBrain`).
12. **Reihenfolge zu M5 (Netz):** *Empfehlung:* K0–K7 vor M5, so gebaut, dass Replikation nur Absichten braucht. K8
    wird zusammen mit M5 gebaut.
13. **Animations-Quelle:** CC0-Bibliothek (z. B. Quaternius) mit Retargeting oder eigene, skriptgebaute Keyframes?
    *Empfehlung:* CC0-Bibliothek für Fortbewegung, Sitzen und Gesten, eigene Feinarbeit per IK. Die Lizenzprüfung macht
    der Grafik-Strang vor K3.
14. **Gegnernation sichtbar?** Sollen Aufklärer feindliche Personen am Platz sehen (Fotos)? *Empfehlung:* ja, als LOD
    2/3 (Figuren auf dem Vorfeld), ohne Wirkung auf Intel. Mehr wäre ein eigenes Thema („Spionage“).

---

## 13. Quellen

- Dave Mark, Infinite Axis Utility System: https://gameai.com/iaus.php · GDC „Architecture Tricks“: https://gdcvault.com/play/1018040/Architecture-Tricks-Managing-Behaviors
- Jeff Orkin, „Three States and a Plan: The AI of F.E.A.R.“ (GDC 2006): https://pages.cs.wisc.edu/~dyer/cs540/handouts/gdc2006_orkin_jeff_fear.pdf · https://gdcvault.com/play/1013394/Three-States-and-a-Plan
- Horizon Zero Dawn AI (HTN, Gruppen-Agenten): https://gamedeveloper.com/design/behind-the-ai-of-horizon-zero-dawn-part-1-
- Damian Isla, Halo 2 AI (GDC 2005): https://gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai
- The AI of Hitman (2016): https://gamedeveloper.com/design/the-ai-of-hitman-2016-
- Mike Booth, „The AI Systems of Left 4 Dead“ (2009): https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf
- Battlefield 2042 Bots: https://mp1st.com/news/battlefield-2042-ai-bots-will-be-really-hard-to-tell-apart-from-humans-says-devs
- RimWorld und Dwarf Fortress: https://gamedeveloper.com/design/how-i-rimworld-i-fleshes-out-the-i-dwarf-fortress-i-formula
- Will Wright über die Sims-Autonomie: https://www.pcgamer.com/games/the-sims/will-wright-says-the-original-sims-ai-was-actually-too-good-almost-anything-the-player-did-was-worse-than-the-sims-running-on-autopilot
- Nemesis-System: https://www.pcgamer.com/why-hasnt-anyone-copied-shadow-of-mordors-nemesis-system
- XCOM-Bindung: https://www.gamedeveloper.com/design/why-do-we-get-so-attached-to-our-soldiers-in-xcom-
- Elan Ruskin, „AI-driven Dynamic Dialog“ (GDC 2012): https://cdn.fastly.steamstatic.com/apps/valve/2012/GDC2012_Ruskin_Elan_DynamicDialog.pdf
- Apex Legends Ping/Smart Comms: https://gamedeveloper.com/design/respawn-played-with-muted-mics-to-get-i-apex-legends-i-smart-comms-system-just-right
- Arma 3 Radio Protocol: https://community.bistudio.com/wiki/Arma_3:_Radio_Protocol
- BioShock Infinite, Elizabeth: https://gameinformer.com/b/news/archive/2014/03/18/by-your-side-irrational-discusses-how-it-kept-players-connected-with-elizabeth
- Lars Lidén, „Intelligent Mistakes“: https://www.gamedeveloper.com/programming/intelligent-mistakes-how-to-incorporate-stupidity-into-your-ai-code
- Craig Reynolds, „Steering Behaviors for Autonomous Characters“ (1999): https://ics-websites.science.uu.nl/docs/vakken/mcrws/papers_new/Reynolds%20-%201999%20-%20Steering%20behaviors%20for%20autonomous%20characters.pdf
- Motion Matching (Ubisoft, GDC 2016): https://www.gdcvault.com/play/1022985/Motion-Matching-and-The-Road · Daniel Holden: https://theorangeduck.com/page/code-vs-data-driven-displacement
- Godot 4.6 IK: https://godotengine.org/article/inverse-kinematics-returns-to-godot-4-6/
- Godot-Forum, Leistung animierter Figuren: https://forum.godotengine.org/t/performance-of-crowds-of-animated-rigged-characters-in-3d/130409

*Hinweise:* Die Inhalte stammen aus den Vorträgen und Artikeln bzw. deren Zusammenfassungen. Forenberichte sind
Einzelaussagen. Alle Zahlen in §4–§10 (Zeiten, Budgets, Mengen, Aufwand) sind Startwerte für Messung und PO-Test.
