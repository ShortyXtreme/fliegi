# Recherche und Konzept: Schadensmodell (Physik und Darstellung)

Stand: 05.12.2026 · Branch `damage-recherche` · Basis: main nach M3.17
Auftrag (PO): „Bessere Schadensphysik. Recherchiere, welche Schäden es gab und wie viele Schüsse man brauchte, um ein
Flugzeug abzuschießen. Dann soll das Flugzeugmodell den Schaden besser darstellen: Schadensmodell mit Löchern, Flügel
reißen, Stücke brechen ab.“

Dieses Dokument ändert keinen Spielcode. Quellen stehen in eckigen Klammern und sind in §8 aufgeführt. Werte mit
**(A)** sind eigene Annahmen oder Gestaltungswerte. Sie sind aus den Quellen abgeleitet, aber nicht direkt belegt.

---

## 0. Kurzfassung

**Historie (Kernaussagen)**
1. **Gewehrkaliber (7,7/7,92 mm) war 1940 schon schwach.** Bomber kamen mit mehr als 100 Treffern .303 nach Hause [H6].
   Einen Jäger holten in der Regel Dutzende Treffer herunter, oder wenige Treffer an einer verwundbaren Stelle (Kühler,
   Pilot, Tank). Die Wirkung kam aus Brandmunition und der Menge der Treffer, nicht aus dem einzelnen Geschoss.
2. **20 mm verändert alles.** „Drei oder vier Kanonentreffer genügten meist für einen Jäger“ [H5]. Für eine B-17 rechnete
   man mit ≈ 20 Treffern 20 mm, ≈ 80 Treffern 12,7 mm und 3 Treffern 30-mm-Mine [H2]. Das **Minengeschoss** (1940,
   MG FF/M) trug 17–20 g Sprengstoff statt 4,5–6,5 g und riss große Löcher in die Haut [H1, H8].
3. **Abschussursachen** waren selten „Flügel ab“. Häufig waren es Kühlmittel- und Ölverlust, Tankbrand oder ein
   verwundeter oder getöteter Pilot. Strukturbruch und abgeschossene Leitwerke kamen vor allem durch Kanonen und
   konzentriertes Feuer [H7, S1].
4. **Schutz 1940:** Rückenpanzer 4,5–10 mm. Gewehrkaliber durchschlug 4 mm auf 200 yd nur zu 1–6 % [H6]. Deutsche Tanks
   waren selbstdichtend, britische nur teilweise [H5].
5. **Bauweise prägt das Schadensbild.** In Stoffbespannung (Hurricane-Rumpf, Ruder) hinterlassen Geschosse zwei kleine,
   leicht flickbare Löcher [H5]. Die Spreng- und Splitterwirkung verpufft dort eher [H7, H9]. Metallschalen
   (Monocoque) leiden unter Sprengwirkung am stärksten [H7], zeigen aber kleine MG-Löcher sauber.

**Spiele:** IL-2 GB, War Thunder und DCS modellieren dasselbe Grundmuster. Das Flugzeug besteht aus Bauteilen mit
Material und Strukturwert und aus inneren Systemen (Motor, Kühler, Öl, Tanks, Steuerung, Pilot). AP-Geschosse machen
kalibergroße Punktschäden, HE macht Flächenschaden an der Haut [S1]. Die Darstellung arbeitet mit 3–4 Schadensstufen je
Bauteil, abtrennbaren Teilen und farbcodierten Rauchfahnen (Glykol weiß, Öl bräunlich, Kraftstoff hell, Brand dunkel)
[S1, S4, S5].

**Konzept für Flugkern (Kurz):**
- Die 7 Zonen bleiben als **Fassade** erhalten (HUD, KI, Reparatur und Netz brauchen sie). Darunter kommen **Bauteile**
  (Haut + Holm, Material, Abtrennung) und **Systeme** (Motor, Kühler, Öl, Tanks, Steuerseile, Pilot, Fahrwerk).
- **Geschossarten** mit Durchschlag, Wucht, Brand und Sprengladung. Der Wirkungsindex folgt der Tabelle von
  Williams/Gustin [H4]. 7,92 mm = 10 passt zum heutigen Spielwert.
- **Darstellung:** echte Löcher per **Shader mit Lochliste im Objektraum** (keine UV-Suche, keine Decal-Grenzen), Ruß-
  und Blankmetallränder, Stofffetzen, vorgeschnittene Teile mit **Bruchkanten**, Abtrennung als RigidBody-Trümmer.
- **Netz:** Treffer als kompakte Ereignisse (≈ 16 Byte), der Zustand liegt auf dem Server, Trümmer sind rein kosmetisch.
- **Zielwerte:** Jäger nach 25–40 Treffern 7,92 mm, 8–14 Treffern 12,7 mm, 3–5 Treffern 20 mm HE oder 2–3 Treffern
  20-mm-Mine (Tabelle §4.12).
- **8 Pakete**, ≈ 30–40 Agententage, Reihenfolge in §5. Größter Einzelposten: Modellschnitt und Loch-Shader.

---

## 1. Bestand (was es heute gibt)

### 1.1 Überblick

| Bereich | Datei(en) | Stand |
|---|---|---|
| Zonen und HP | `vehicles/aircraft/damage/damage_model.gd`, `damage_profile.gd`, `data/damage_profile_t1.tres` | 7 Zonen: `engine` 120, `fuel_tank_L/R` je 80, `wing_L/R` je 200, `tail` 120, `cockpit` 100 HP. Dazu die Summenregel `structure_hp` 280: Ab dieser Summe aller Schäden zerbricht die Zelle |
| Trefferzonen | `hitbox_set.gd` | Achsparallele Boxen aus GLB-Markern. Leitwerk seit dem Audit als zwei Platten (Höhenleitwerk, Flosse) plus Heckkonus-Füllbox. Rumpf-Füllboxen haben `damage_mul` 0,4. Innere Zonen (Motor, Tanks, Cockpit) gewinnen bis 1,0 m hinter dem Eintritt, aus Rumpf-Füllboxen bis 4,5 m. Rückenpanzer: Cockpit ×0,3 aus dem hinteren Kegel (cos > 0,6) |
| Waffe | `weapons/data/mg_t1.tres`, `loadout_fighter_t1.tres` | 2 × MG 7,92 mm im Flügel, 1.150/min, 800 m/s, 12,8 g, `damage` 10 je Treffer, Leuchtspur jeder 5., je 500 Schuss, Konvergenz 250 m. **Eine Geschossart** |
| Ballistik | `ballistics.gd`, `projectile_system.gd`, `hit_validator.gd` | Physikalisch sauber (Cd ≈ 0,3, Luftdichte, kein Tunneling), siehe `pruefung_waffen_schaden.md` |
| Motor | `damage_model.gd` | < 70 % HP: Leistung ×0,85, Ölspur, Festfressen nach 90 s. < 30 %: ×0,5, 10 % Brandrisiko je Treffer. Seit M3.11 Kühlmodell mit Thermostat, ab 125 °C Motorschaden (`coolant_temp`, `coolant_damage`). **Treffer erzeugen aber kein Kühlmittelleck** |
| Tanks | `fuel_system.gd` | Leck proportional zum Schaden (bis 1,5 l/s), 8 % Brandchance je Treffer (alle Geschosse gleich) |
| Flügel | `damage_model.gd` | Auftrieb bis −35 %, Cd +0,02, Querruder aus unter 50 %. Bruchlast beschädigter Flügel (< 75 % HP) 5–12 g. 0 HP: Flügel ab |
| Leitwerk | `damage_model.gd` | Ruderwirkung bis ×0,3, Chance auf klemmendes Ruder. 0 HP = Abschuss, **das ganze Leitwerk** fällt ab |
| Pilot | `damage_model.gd` | < 60 % verwundet (Eingabe ×0,7 plus Zittern), 0 = tot |
| Brand | `damage_model.gd`, `fx_damage.gd` | 4 HP/s auf die Zone, nach 10 s Tank → Flügel, Löschen über 450 km/h mit 15 %/s |
| Abtrennen | `breakup.gd`, `debris.gd` | Nur 3 Teile: `wing_L`, `wing_R`, `tail` (Höhenleitwerk + Höhen- und Seitenruder). Rig-Knoten werden kopiert, das Original ausgeblendet. Trümmer als RigidBody3D mit Luftreibung, höchstens 16 |
| Wrack/Absturz | `wreck.gd`, `crash_fx.gd` | Fallendes Wrack, Krater, Explosion, Wasser, höchstens 6 |
| Effekte | `fx_damage.gd`, `weapons/fx/weapon_fx.gd` | Ölrauch grau, Brand (schwarzer Rauch + Flamme) je Zone, Treibstoffnebel. Treffer: Funken (Pool), Staub am Boden |
| Rückmeldung | `ui/combat/combat_hud.gd`, `target_overlay.gd`, `hit_sound.gd`, `audio/sound_director.gd` | Trefferanzeige für den Schützen (`on_hit`), Kill-Feed mit Ursache, Treffergeräusch „wood“ (Flügel/Leitwerk) bzw. „metal“ |
| Flugzeugmodell | `art/scripts/build_game_aircraft.py` → `art/models/fighter_t1_game.glb`, `fighter_t1_rig.json` | 17.784 Dreiecke. Getrennte Rig-Knoten: `wing_L/R` (1.340/1.320, **ein** Netz von Wurzel bis Spitze), `aileron_L/R`, `flap_L/R`, `stabilizer` (beide Hälften **ein** Knoten), `elevator` (**ein** Knoten), `rudder`, `canopy`, Fahrwerk, Propeller. Gebackene Texturen (Albedo/Normal/ORM) in drei Gruppen (Rumpf, Flügel, Detail) mit eindeutigen UVs |
| Flugphysik-Schnittstelle | `physics/flight_modifiers.gd`, `fighter_t1.tres` | Je Fläche `lift`, `drag`, `control`, `stuck`; `extra_drag_area`, `engine_power_mul`, `engine_failed`. Flächen: `wing_L/R_root`, `_mid`, `_tip`, `htail_L/R`, `vtail` |
| Netz | `damage_model.gd: to_array()` | 7 HP + Brand-Bits + Pilot + Ausgang + Treibstoff + Motor tot. Zustandsänderung nur über `Authority.is_server()`. Zufall deterministisch aus `entity_id` |
| Tests/Diagnose | `tests/suites/damage/*` (31 Tests), `tests/diag/weapons_diag.gd` | Treffer bis Abschuss je Anflug (Median 6 Uhr 37, seitlich 30, frontal 29, oben 33; gezielt Motor/Pilot 12–16) |

### 1.2 Schwächen

| # | Schwäche | Folge im Spiel |
|---|---|---|
| B1 | **Alle Treffer sind gleich:** ein Kaliber, eine Geschossart, fester Schaden 10 | Keine Gurtung, kein Brand-/Sprengunterschied, 12,7 und 20 mm nicht abbildbar |
| B2 | **Zonen sind grob:** ein Flügel = eine Box (0,5 m dick) und ein HP-Wert | Flügelspitze, Querruder und Wurzel lassen sich nicht unterscheiden. Ein Treffer am Querruder schwächt den Holm an der Wurzel |
| B3 | **Haut und Struktur sind eins.** Löcher erhöhen nur den Widerstand pauschal (0,015 m² je zerstörter Zone) | Die Lochgröße hat keine Bedeutung, Mine = MG mal Faktor |
| B4 | **Summenregel `structure_hp`** (280 HP über alle Zonen) | „Zelle bricht“ (Ursache `WING_BROKEN`), ohne dass ein Teil abbricht: `AircraftBreakup` trennt nur bei 0 HP einer Zone. Sichtbar passiert nichts, das Flugzeug „stirbt“ unsichtbar |
| B5 | **Keine Systeme:** Kühler, Ölkühler, Steuerseile, Fahrwerk und Waffen fehlen. Motor-HP ist eine Sammelgröße | Der historisch häufigste Abschuss (Kühlmittelverlust → Festfressen in 1–3 min) ist nur grob über das 90-s-Festfressen abgebildet. Kühlmodell aus M3.11 ungenutzt |
| B6 | **Leitwerk 0 HP = Abschuss, alles fällt ab** | Ein halbes Höhenleitwerk oder ein abgeschossenes Seitenruder (häufiges Bild) gibt es nicht |
| B7 | **Darstellung:** keine Löcher, keine Schadenstexturen, keine Bruchkanten. Nur 3 Teile trennbar, Trümmer sind Boxen | Der Schütze sieht seinen Erfolg nur an Funken, Rauch und dem Kill-Feed. Der PO-Wunsch „Löcher, Flügel reißen, Stücke brechen ab“ ist nicht erfüllt |
| B8 | **Trefferrückmeldung ohne Material:** Funken auch auf Stoff/Holz | Wenig lesbar; Stoff, Holz, Glas und Panzer klingen und sehen gleich aus (`recherche_sounddesign.md` §270) |
| B9 | **Brand:** eine Brandchance für alle Geschosse, Füllstand egal | Brandmunition, Leuchtspur und selbstdichtende Tanks spielen keine Rolle |
| B10 | **Netz:** Zustand in 7 Floats ist gut, aber es gibt keine Trefferereignisse für die Darstellung | Clients könnten Löcher nicht an der richtigen Stelle zeigen |

Gut und weiter nutzbar: Ballistik, HitValidator mit Zurückspulen, Server-Autorität, deterministischer Zufall, die
`FlightModifiers`-Schnittstelle, Breakup/Debris als Muster, das Kühlmodell aus M3.11, das Audit-Werkzeug
`weapons_diag.gd`.

---

## 2. Historische Recherche

### 2.1 Bewaffnung Ende der 1930er bis 1940

| Waffe (Vorbild) | Kaliber | Kadenz/min | v0 m/s | Geschoss | Wirkungsindex [H4]¹ | Bemerkung |
|---|---|---|---|---|---|---|
| Browning .303 Mk II (GB) | 7,7 × 56R | 1.150 [Q1] | 744–811 | 11,3 g | 8,6 (AP) / 11 (Brand) | 8 Stück in Hurricane/Spitfire, ≈ 300 Schuss/Waffe, ≈ 15 s Feuer [Q1] |
| MG 17 (D) | 7,92 × 57 | 1.200 (synchr. ≈ 1.090) [Q1] | 885–905 | 11,5–12,8 g | 10 | Bf 109 E: 2 im Rumpf (je 1.000 Schuss), teils 2 im Flügel (je 500) [Q1] |
| ShKAS (SU) | 7,62 × 54R | 1.800 [Q1] | 775–825 | 9,6 g | ≈ 8 (A) | sehr hohe Kadenz |
| M2 .50 / Berezin UB | 12,7 × 99 / × 108 | 750–850 / ≈ 1.000 | 866 | 46–48 g | 46 / 57 | Brand-Panzerbrand (API) |
| MG 131 (D, ab 1941) | 13 × 64B | 930 [Q1] | ≈ 750 | 34–38 g | 27 (AP) / 34 (HE) | eher Tier II |
| MG FF (D) | 20 × 80RB | 520–540 [Q1] | 600 (HE 134 g) | 4,5–6,5 g Sprengstoff | 89–90 | Trommel 60 Schuss, Bf 109 E-3/E-4 im Flügel |
| MG FF/M (D, 1940) | 20 × 80RB | 520–540 | 700 (Mine 90 g) | **17 g** Sprengstoff [H1] | **206** | Minengeschoss, „sehr erfolgreich“ gegen die RAF 1940 [H1] |
| Hispano Mk II (GB, ab 1941) | 20 × 110 | ≈ 600–700 | ≈ 880 | 10–12 g Sprengstoff [H1] | 200 | Battle of Britain zu spät [H6] |
| ShVAK (SU) | 20 × 99R | ≈ 800 | ≈ 790 | – | 86–120 | |
| MK 108 (D, 1943) | 30 × 90RB | ≈ 600 | ≈ 500 | Mine | 580 | nur zum Vergleich |

¹ Williams/Gustin bewerten die zerstörerische Wirkung je Schuss: Wucht (Basis 100 %) plus chemischer Anteil
(≈ 10 × Gewichtsanteil von Spreng- bzw. Brandsatz) [H4]. Der Wert ist eine Faustformel, kein Messwert. Er gibt aber das
Verhältnis der Kaliber gut wieder und passt zu den überlieferten Trefferzahlen (§2.3). **Im Spiel ist 7,92 mm heute
`damage` = 10, genau wie der Index.**

### 2.2 Geschossarten und Gurtungen

| Art | Aufbau | Wirkung im Ziel | Quelle |
|---|---|---|---|
| Ball / s.S. / SmK-Weichkern | Vollmantel | kalibergroßes Loch, durchschlägt Haut und dünne Bauteile | [H3] |
| AP / SmK (Stahlkern) | harter Kern | Panzer und Motorblock. 4-mm-Platte auf 200 yd: .303 AP 6 %, 7,92 AP 1 % Durchschlag | [H3, H6] |
| Brand / PmK (Phosphor), .303 Mk IV, De Wilde Mk VI | Brandsatz, teils mit Zünder | Mk IV und 7,92-Brand entzündeten Blenheim-Tanks bei etwa jedem 10. Schuss. De Wilde (0,5 g SR 365) war doppelt so wirksam | [H6] |
| Leuchtspur | Satz im Heck | Flugbahn sichtbar, gering brandwirksam, etwas andere Ballistik | [H3] |
| B-Patrone (7,92) / Beobachtungsgeschoss | kleine Spreng- und Brandladung | **Lichtblitz beim Treffer, damit der Schütze Treffer sieht** | [H3] |
| HE / Sprenggranate (20 mm) | ausgebohrtes Vollgeschoss mit 4,5–12 g Sprengstoff | Loch plus Splitter, oft schon an der Haut gezündet | [H1, H3] |
| Minengeschoss (20/30 mm) | gezogener, dünnwandiger Körper, 17–20 g (20 mm) | Druckwelle reißt Haut und Schale auf. Ideal gegen dünne, ungepanzerte Ziele | [H1] |

**Gurtungen (Beispiele):**
- RAF 1940, 8-MG-Jäger: 3 Ball, 2 AP, 2 Mk IV Brand-Leuchtspur, 1 De Wilde. Ende 1941 vereinfacht auf halb AP, halb Brand [H6].
- Luftwaffe, Jäger-MG 17 (Handbuch 1944, nur Empfehlung): 5 SmK, 4 PmK, 1 B-Patrone [H3].
- Luftwaffe, 20 mm: 2 Mine, 2 Brand-Spreng (mit Leuchtspur oder reiner Brand), 1 Halbpanzer [H3].

Für Flugkern heißt das: Gewehrkaliber wirkt über **Brand** (Tanks) und **Menge**. AP lohnt nur gegen Panzerung und
Motor. Die Kanone wirkt über **Sprengstoff**.

### 2.3 Trefferzahlen bis zum Abschuss

| Aussage | Zahl | Quelle | Bewertung |
|---|---|---|---|
| 20-mm-Treffer für einen Jäger (Battle of Britain) | „3–4 genügten meist“ | [H5] | Faustregel, zeitgenössisch, oft zitiert |
| B-17 (viermotorig) mit 20 mm | ≈ 20 Treffer | [H2] (Gustin nach deutschen Angaben) | gut belegt, oft zitiert |
| B-17 mit 12,7 mm | ≈ 80, „wahrscheinlich viel mehr“ | [H2] | Hochrechnung (Kubus des Kalibers) |
| B-17 mit 30-mm-Mine | 3 Treffer; „ein Treffer zerlegt einen Jäger“ | [H2] | Größenordnung belegt |
| Schwerer Bomber, 20 mm zu 30 mm | 4–5 × so viele 20-mm-Granaten | [H4] | deutsche Auswertung, zitiert |
| Schwerer Bomber, nötige Sprengstoffmenge | ≈ 400 g PETN/RDX | [H1] | Rechnung |
| He 111/Ju 88 mit .303 | > 100 Treffer und trotzdem heimgekehrt | [H6] | Einzelfälle |
| 20-mm-HEI, zufälliger Einzeltreffer | ≈ 8 % Abschusswahrscheinlichkeit, 10 Treffer ≈ 52 % | [H7] (Diagramm, Herkunft offen) | passt zu unabhängigen Treffern: 1 − 0,92¹⁰ ≈ 57 % |
| 30 mm gegen Jäger | „3 Treffer genügten für jeden Jäger“ (Meimberg) | [H7] | Pilotenaussage |
| Trefferquote der Schützen | 2–5 %, deutsche Angabe 4 % | [H2, H4] | |
| Konvergenz 400 → 250 yd | Erfolgsquote 39 → 53 % | [H6] | |
| P-47 (Robert S. Johnson) | überstand schwerste Beschädigung und flog heim | [H11] | Robustheit, Einzelfall |

**Abgeleitete Faustregeln für einen einmotorigen Jäger um 1940 (A):**
- Gewehrkaliber, verteilte Treffer: **25–40**. Gezielt auf Motor, Kühler oder Pilot: **8–15**. Einzelne Treffer in
  Kühler oder Pilot entscheiden oft allein.
- 12,7 mm: Index 46/10 ≈ 4,6, ohne Sprengstoff wirkt es aber weniger auf die Struktur: **8–14**.
- 20 mm HE (MG FF): **3–5**. 20-mm-Mine: **2–3** (Index 206 ≈ 2,3 × HE, gedämpft, weil die Wirkung an der Haut
  verpufft).
- Ein **zweimotoriger Bomber** braucht etwa das 3- bis 4-Fache, ein **viermotoriger** das 6- bis 8-Fache.

### 2.4 Schadensbilder und Abschussursachen

| Ursache | Historisches Bild | Konsequenz für das Spiel |
|---|---|---|
| **Kühlmittel (Glykol)** | Flüssigkeitsgekühlte V12 (Merlin, DB 601): ein Treffer in Kühler oder Leitung → weiße Glykolfahne, Temperatur steigt, Festfressen nach Sekunden bis wenigen Minuten (häufig 1–2 min, selten bis 15 min bei wenig Leistung) [H10]. Der Spitfire-Glykolbehälter war eigens gepanzert [H5]. Sternmotoren (Do 17) hatten „kein verwundbares Kühlsystem“ [H5] | Kühler als **eigenes kleines System**. Leck → das M3.11-Kühlmodell überhitzt von selbst. Weiße Fahne als Erkennungszeichen |
| **Öl** | Ölkühler/-tank getroffen → Öldruck fällt, Ölfilm auf der Scheibe, bräunlicher Dunst [S4]. Festfressen nach Ölverlust | System Öl mit Leckrate und Festfressen. Optional Ölfilm auf der Cockpitscheibe |
| **Kraftstoff/Brand** | Brandmunition entzündet etwa jeden 10. Treffer im Tank [H6]. Hurricane: Rumpftank hinter dem Brandschott verbrannte den Piloten in Sekunden [H5]. Leere Tanks mit Dampf sind gefährlicher als volle (Allgemeinwissen, A). Selbstdichtende Tanks (alle deutschen) dichten MG-Löcher ab, nicht aber Brandtreffer [H5] | Brandchance je Geschossart, Füllstand und Abdichtung |
| **Pilot** | Häufige Ursache bei Treffern von der Seite und von oben. Von hinten schützen Platte und Kopfpanzer [H5] | Bleibt so (Panzer ×0,3), plus Durchschlagsrechnung je Geschossart |
| **Steuerung** | Steuerseile und Gestänge im Rumpf. Bei War Thunder „besonders anfällig für Splitter und Feuer von direkt hinten“ [S5]. IL-2 modelliert Querrudergestänge im Flügel [S2] | System „Seile“ je Achse in Rumpf und Flügeln |
| **Struktur/Holm** | Für einen Holmbruch braucht es mehrere Treffer an derselben Stelle. Konzentriertes Feuer kann ein Flugzeug zerschneiden [S1]. Beschädigte Holme brechen unter Last [S4]. Kantenseitige Kanonentreffer in den Flügel wirken stärker als Treffer von oben [H7] | Holm-HP je Flügelabschnitt, Bruchlast. Abtrennung nur bei Holm 0 oder Überlast |
| **Leitwerk** | Ruder abgeschossen, Höhenleitwerkshälfte ab. Den hinteren Rumpf durchzuschießen ist „sehr schwer“ [S1] | Leitwerk in Hälften und Ruder aufteilen |
| **Motor mechanisch** | Leistungsverlust, Vibration, Brand | Wie heute, mit eigenen Leck-Systemen |

### 2.5 Schutz 1940

| Typ (Vorbild) | Panzer | Tanks | Quelle |
|---|---|---|---|
| Spitfire I/II | 33 kg: Kopf 6,5 mm, Rücken 4,5 mm, Glykolbehälter vorn | unterer Tank selbstdichtend, obere mit 3-mm-Alublech abgedeckt | [H5] |
| Hurricane I | ähnlich Spitfire | Rumpftank vor dem Piloten (später Linatex), Flügelwurzeltanks von hinten verwundbar | [H5] |
| Bf 109 E-3/E-4 | 8 mm hinter dem Tank, 10 mm Kopfpanzer | selbstdichtend | [H5] |
| deutsche Bomber | Panzer an wichtigen Stellen, Schützen kaum | Gummischichten, selbstdichtend | [H5, H6] |

Durchschlag (A, Richtwerte zum Einstellen): 7,7/7,92 Ball ≈ 2–3 mm Panzerstahl auf 200 m, AP ≈ 6–8 mm (die Blenheim-Werte
zeigen, dass selbst 4 mm meistens hielten); 12,7 AP ≈ 15–20 mm; 20 mm AP ≈ 15–25 mm; HE und Mine ≈ 0 (Zündung außen).

### 2.6 Bauweise und Schadensbild (Lochgrößen)

| Material | Kleinkaliber (7,7–13 mm) | 20 mm HE | 20-mm-Mine | Quelle |
|---|---|---|---|---|
| **Duralblech 0,6–1,2 mm (Flügel/Rumpfschale)** | Eintritt ≈ Kaliber, Austritt größer und ausgefranst bei taumelndem Geschoss | Loch mit Kraterrand plus Splitterbild im Umkreis | großes Loch, Blech nach außen aufgerissen | [S1]: AP „kalibergroß, Punktschaden“; HE „große Löcher plus Splitterschnitte“ |
| **Stoffbespannung (Ruder, Hurricane-Rumpf)** | zwei kleine Löcher, leicht zu flicken [H5]. Bei hoher Fahrt bläht sich beschädigter Stoff, Risse wachsen [H9] | Stoff wird großflächig weggerissen, Spanten bleiben stehen. Sprengwirkung verpufft eher [H7] | wie HE, größer | [H5, H7, H9] |
| **Holz/Sperrholz** | kalibergroßes Loch, Splitter | Splitterbild, Ausrisse | große Ausrisse | [S1] (Material wirkt verschieden) |
| **Glas (Haube)** | Loch mit Sternbruch | Scheibe zerbirst | | IL-2 zeigt Glasschaden ab dem 1. Treffer [S2] |

Gestaltungswerte für die Darstellung (A, Größenordnung belegt durch [H8]: 30-mm-Mine ≈ 30 cm Loch in 6,75 mm Dural, Rechnung
für MG 151/20 API ≈ 20 cm in 3 mm Dural):

| Geschoss | Eintritt Ø | Austritt Ø | Splitter-/Rußbereich | Stoff |
|---|---|---|---|---|
| 7,7/7,92 Ball/AP | 0,8–1,0 cm | 1–2,5 cm | – | 1–1,5 cm, wächst bei > 400 km/h auf 3–10 cm Riss (A) |
| 7,92 Brand/B-Patrone | 1 cm | 2–3 cm | Rußring 3–5 cm | |
| 12,7/13 mm | 1,3–1,5 cm | 2–4 cm | – | 2 cm, Riss bis 15 cm |
| 20 mm AP | 2–2,5 cm | 3–5 cm | – | |
| 20 mm HE (MG FF) | 10–20 cm (Kontaktzündung) | Splitter-Austritte 1–3 cm | 0,5–1 m Splitterbild, Ruß 30 cm | Fetzen 30–60 cm |
| 20-mm-Mine | 25–40 cm, Blechlappen | Platten ausgebeult | 1–1,5 m | Bespannung eines Feldes weg |

---

## 3. Referenzspiele

| Merkmal | IL-2 Great Battles | War Thunder | DCS WWII |
|---|---|---|---|
| Aufbau | Seit 4.005 neues Zellenmodell aus Bauplänen: Anzahl, Material und Maße der Strukturelemente je Baugruppe, für alle 59 Flugzeuge [S1] | Bis ≈ 100 Module je Flugzeug: Holme, Beplankung, Hauben, Rumpf, Leitwerk mit eigener Festigkeit und eigenem Material (Dural, Stahl, Panzer, Sperrholz, Stoff) [S5] | Systeme (Öl, Luft, Hydraulik, Kühlung, Motor, Propeller, Gas, Steuerung, Trimmung) und Hauptstrukturelemente (Holme, Längsträger, Stringer) entlang der Geschossbahn [S4] |
| Geschossarten | AP = kalibergroßer Punktschaden an der Haut, trifft Holme oder Ruderscharniere. Für einen Holmbruch braucht es mehrere Treffer an derselben Stelle. HE = große Löcher plus Splitter, „zonaler“ Strukturschaden. **Die Haut leidet schneller als die Struktur** → Flügel fallen seltener ab [S1]. Explosion im Inneren wirkt stärker als außen [S1] | Durchschlag, Abpraller und Energieverlust je Material; ein Geschoss kann weiterfliegen. Stoff: Granate geht durch, ohne zu zünden [S5] | Durchschlag durch die Systeme. Holmschaden senkt die Festigkeit, Flügelbruch bei Last. Hautschaden senkt den Auftrieb [S4] |
| Abtrennung | Flügelteile, Leitwerk, Spornrad. Riss im Flügel vor dem Bruch sichtbar (P-47) [S2, S3] | Leitwerk und Flügel bei genug Strukturschaden [S5] | Flügelbruch unter Last [S4] |
| Darstellung | **3 Schadenstexturstufen** (leicht/mittel/schwer). Treffereffekte und Klang je getroffenem Teil (Funken, Holzsplitter, Staub) [S1]. Leichter Sichtschaden ab dem 1. Treffer [S2] | Lochmarken, Rauch, Teile | **4 Texturstufen 0–3**, Stufe 1 ab dem ersten Treffer. Fahnen: Hydraulik weiß-rötlich, Öl feiner bräunlicher Dunst, Kühlung hellweißer Dampf, Kraftstoff feine weiße Fahne, brennendes Leck dichter weiß-grauer Rauch [S4] |
| Abschuss-Wertung | – | „Kritisch“ (90 s, auch verzögert: Kühler → später Motorausfall), „schwer“ (30/60/80 s), „einfach“ (12–15 s). Sofortiger Abschuss bei Pilot tot, Tankexplosion, Flügel innen/Leitwerk ab. Ausstieg → nächster Gegner im Umkreis von 5 km [S6] | – |
| Rückmeldung | Klang und Effekt je Material, Rauchfahnen | Trefferkamera, Meldungen rot (kritisch) und grau (schwer) [S6] | Fahnen, Texturstufen |

**Lehren für Flugkern**
1. **Haut vor Struktur:** Löcher sind häufig, Abtrennen ist selten und hat eine Ursache (Holm, Überlast, Sprengtreffer).
   Das hält Abschüsse glaubwürdig und spielbar [S1].
2. **Systeme entscheiden:** Kühler-, Öl- und Treibstofftreffer sind verzögerte Abschüsse mit klarer Fahne. Abschusskredit
   nach dem Muster „verzögert kritisch“ von War Thunder [S6] (heute: `kill_credit_window`).
3. **Lesbarkeit:** Effekt und Klang je Material, farbcodierte Fahnen, 3–4 Stufen statt Fotorealismus [S1, S4].
4. **Trennung Physik ↔ Darstellung:** Der Server rechnet Bauteile und Systeme, der Client zeigt Löcher und Trümmer
   kosmetisch.

---

## 4. Konzept für Flugkern

### 4.1 Leitlinien
- **Stil B (semi-realistisch):** physikalisch begründet, aber vereinfacht. Kein Strahlverfolgungs-Splittermodell, keine
  FEM-Struktur.
- **Fassade bleibt:** `DamageModel.Zone` (7 Zonen), `hp_fraction()`, `to_array()`, Signale und `FlightModifiers` bleiben
  gleich. HUD, KI, Bodenpersonal (RepairJob), Klang und Tests laufen weiter. Die Zonen-HP werden aus den Bauteilen
  **abgeleitet** (Minimum bzw. gewichteter Mittelwert).
- **Server-autoritativ, ereignisgetrieben:** Treffer → Server rechnet → Ereignis an alle. Die Darstellung hängt nur an
  Ereignissen und am kompakten Zustand.
- **Lesbar vor genau:** Jeder wichtige Schaden hat ein sichtbares und hörbares Zeichen.

### 4.2 Datenmodell

**Neue Ressourcen** (Daten in `.tres`, Code in `vehicles/aircraft/damage/`):

```
AmmoDef (Resource)                    # je Geschossart
  id, caliber_mm, mass_kg, v0
  kind: BALL | AP | INCENDIARY | TRACER | OBSERVATION | HE | MINE | API | HEI
  impact_damage      # Wucht/Struktur (Index-Anteil kinetisch)
  pen_mm_100m        # Durchschlag Panzerstahl auf 100 m, fällt ∝ (v/v_100)^1,4
  he_g               # Sprengstoff (g) -> Blast-Radius, Hautschaden
  fire_mul           # Brandfaktor gegen Tanks
  fuse: NONE | CONTACT | DELAY   # HE zündet an der Haut oder 0,3 m dahinter
  hole_in_cm, hole_out_cm        # Darstellung
Belt (Resource)                       # Gurtung: Folge von AmmoDef, z. B. [Ball, Ball, AP, Brand, B]
DamagePart (Resource)                 # Bauteil
  id (wing_outer_L …), zone (Fassade), parent_id (Abtrennkaskade)
  material: METAL | FABRIC | WOOD | GLASS
  skin_hp, spar_hp                     # Haut (Löcher, Aero) / Holm, Spanten (Festigkeit)
  boxes: [OBB]                         # dünne, gedrehte Boxen (Profil 0,15–0,3 m)
  surfaces: [Index in AircraftData.surfaces]
  systems: [System-ID]                 # was darin liegt (Tank, Kühler, Seil …)
  armor_mm, armor_normal               # Panzerplatte (Cockpit, Glykolbehälter)
  mass_kg, rig_nodes, break_caps       # Abtrennung und Darstellung
  g_break_ult                          # nur beschädigt wirksam (Stil B)
DamageSystem (Resource)               # System
  id: ENGINE | RADIATOR | OIL | FUEL_L | FUEL_R | FUEL_FUS | CABLE_PITCH | CABLE_YAW
      | CABLE_ROLL_L | CABLE_ROLL_R | PILOT | GUN_L | GUN_R | GEAR_L | GEAR_R | PROP
  hp, box (klein, innen), Wirkung (siehe §4.4)
```

**Bauteile für den „Falke“** (passend zu den Aero-Flächen `wing_*_root/_mid/_tip`, `htail_L/R`, `vtail`):

| Bauteil | Fassade | Material | Inhalt | Abtrennung |
|---|---|---|---|---|
| `fus_front` (Motorraum) | engine | Metall | ENGINE, OIL, RADIATOR (Bauchkühler), PROP | nein |
| `fus_mid` (Cockpit) | cockpit | Metall, Glas (Haube) | PILOT, FUEL_FUS (optional), CABLE_* | Haube kann wegfliegen |
| `fus_rear` | tail | Metall oder Stoff (Nation) | CABLE_PITCH, CABLE_YAW | nein (nur Wrack) |
| `wing_root_L/R` | fuel_tank_L/R + wing | Metall | FUEL_L/R, GEAR_L/R | ganzer Flügel (selten) |
| `wing_outer_L/R` | wing | Metall | GUN_L/R, CABLE_ROLL_L/R | ja, mit Spitze und Querruder |
| `wingtip_L/R` | wing | Metall/Holz | – | ja |
| `aileron_L/R`, `flap_L/R` | wing | Stoff (Querruder) / Metall (Klappe) | – | ja |
| `stab_L/R`, `elevator_L/R` | tail | Metall / Stoff | – | ja |
| `fin`, `rudder` | tail | Metall / Stoff | – | ja |
| `canopy` | cockpit | Glas/Metall | – | ja (Ausstieg, Treffer) |
| `gear_L/R`, `tailwheel` | – | Stahl | – | ja (Bauchlandung, Absturz) |

Stoffbespannte Ruder sind der historische Normalfall 1940 (Spitfire-Querruder anfangs Stoff, Bf-109-Ruder Stoff) und
bringen „Bespannungsfetzen“ ins Bild.

### 4.3 Trefferkette (Server)

1. **Segment gegen OBBs** (wie heute im `HitboxSet`, aber gedreht und dünner). Ergebnis: Liste der Eintritte entlang der
   Bahn, sortiert nach t.
2. **Durchdringung:** Jedes Bauteil hat eine äquivalente Blechdicke (Haut 1 mm Dural ≈ 0,3 mm Stahl, Panzer echt).
   Wirksame Dicke = t / cos θ. Ist `pen` > wirksame Dicke, fliegt das Geschoss weiter, mit `pen −= t_eff` und Wucht ×
   (1 − t_eff/pen). Höchstens 3 Bauteile oder Systeme pro Geschoss. Damit ergeben sich der Rückenpanzer, der
   Motorblock und der Glykolschutz aus den Daten statt aus Sonderregeln.
3. **Wirkung je Geschossart** (A, zum Einstellen):

| Art | Haut | Holm/Struktur | System getroffen | Brand (Tank) | Sonstiges |
|---|---|---|---|---|---|
| Ball | 1 Loch Ø Kaliber | `impact_damage` × 0,5 (nur wenn der Holm in der Bahn liegt, sonst 0,1) | volle Wucht | 1 % (A) | Austrittsloch, wenn durchgeschlagen |
| AP | wie Ball | wie Ball | wie Ball, durchschlägt Motorblock und Platte | 1 % | |
| Brand (PmK, Mk IV) | wie Ball + Rußring | wie Ball | wie Ball | **10 %** [H6] | Brand an Öl ×0,5 |
| De Wilde / B-Patrone | wie Brand | wie Ball | wie Ball | **20 %** [H6] | **Lichtblitz** beim Treffer (Rückmeldung) [H3] |
| Leuchtspur | wie Ball | wie Ball | wie Ball | 3 % (A) | |
| HE (20 mm) | Blast-Radius r = 0,12 · he_g^(1/3) m (6 g → 0,22 m), Splitter bis 3 r | zonal: alle Holme im Radius × Abstandsfaktor | Systeme im Radius: Wahrscheinlichkeit ∝ Fläche | 15 % plus Splitter | Kontaktzünder: an Stoff 50 % Durchgang ohne Zündung [S5] |
| Mine | r = 0,12 · 17^(1/3) ≈ 0,31 m, Blast ×1,6 auf Metallschalen, ×0,6 auf Stoff [H7] | wie HE, stärker | wie HE | 15 % | Verzögerung 0,3 m: Zündung im Inneren ×1,5 [S1] |

Brandfaktor je Tank: × (0,5 + 1,0 · Dampfanteil), Dampfanteil = 1 − Füllstand. Selbstdichtend: Leck nach 10–30 s auf 20 %
(A). Brandtreffer zünden trotzdem [H5].

4. **Ereignis** `HitEvent` an alle (siehe §4.9). Die Darstellung zeichnet daraus Löcher, Funken und Klang.

### 4.4 Systeme und ihre Folgen

| System | Treffer-HP (A) | Wirkung | Zeichen |
|---|---|---|---|
| **Kühler (RADIATOR)** | 20 (2 MG-Treffer) | Kühlmittelleck 0,05–0,3 l/s je Treffer. Weniger Kühlmittel → **M3.11-Kühlmodell überhitzt** (≥ 125 °C → Motorschaden). Bei Vollgas 60–180 s bis zum Festfressen, mit wenig Leistung länger [H10] | **weiße Glykolfahne** (heller Dampf), Kühlertemperatur steigt, Motorlampe |
| **Öl (OIL)** | 25 | Ölleck. Öldruck fällt, bei 0 l Öl Festfressen in 20–40 s. Ölfilm auf der Scheibe (Realistisch) | **grau-bräunlicher Dunst** [S4], Öltemperatur |
| **Motor (ENGINE)** | 120 (wie heute) | Leistung ×0,85/×0,5, Brand < 30 %, Stillstand bei 0. Die feste 90-s-Festfressregel entfällt (ersetzt durch Kühler und Öl) | Stottern, Rauchstöße, Propeller bleibt stehen |
| **Tank L/R/Rumpf** | 80 | Leck ∝ Lochfläche, selbstdichtend (Nation/Forschung). Brand nach §4.3. Rumpftank-Brand → Cockpit nimmt Schaden (Hurricane [H5]) | **helle Treibstofffahne**, Brand: Flamme + schwarzer Rauch |
| **Seile (CABLE_PITCH/YAW/ROLL_L/R)** | 15 (Box klein, im Rumpf hinten bzw. im Flügel) | 0 HP: Achse lose (`control` = 0) oder klemmt (`stuck`, 30 %). Querrudergestänge je Seite | Knüppel ohne Wirkung, keine äußere Fahne |
| **Pilot (PILOT)** | 100 | verwundet < 60 % (wie heute), dazu **g-Toleranz −1 g** und langsamere Erholung (`pilot_g_tolerance.gd`) | Vignette, Blutspritzer am Glas nur wenn der PO zustimmt (Frage 3) |
| **Waffen (GUN_L/R)** | 30 | Ausfall der Waffe. Munitionskasten ab mit dem Außenflügel (IL-2 [S2]) | Waffenanzeige rot |
| **Fahrwerk (GEAR_L/R)** | 40 | Lässt sich nicht ausfahren oder klappt bei der Landung ein → Bauchlandung, Reparaturjob | Fahrwerkslampe |
| **Propeller (PROP)** | 40 | Vibration, Wirkungsgrad −10/−30 % | Propellerscheibe unrund (später) |

### 4.5 Struktur und Flugphysik

- **Haut → Aerodynamik mit echter Lochfläche:** Jedes Loch merkt sich seine Fläche. Je Fläche gilt
  `drag += Σ A_Loch · 1,0` (offene Löcher, Cd ≈ 1) und `lift ×= 1 − k · A_Loch / A_Fläche` mit k ≈ 2 (A). Dreißig
  MG-Löcher (≈ 0,01 m²) merkt man kaum, drei Minentreffer (≈ 0,25 m²) deutlich. Stoff: Risse wachsen mit dem Staudruck q
  bis zu einem Feld je Loch (Ballooning [H9]).
- **Holm → Festigkeit:** `g_break = g_ult · (spar_hp/spar_max)^0,7` mit g_ult 12 g. Unter 75 % Holm-HP bricht das Teil,
  wenn die Last 0,1 s über der Grenze liegt (Fortsetzung der heutigen Regel, jetzt **je Bauteil**). Intakt bricht nichts
  (Stil B, Arcade-g-Grenze 7,5 g). **Riss-Stufe:** Unter 30 % Holm-HP ist ein Riss sichtbar und die Biegung wird weicher
  (`lift` der äußeren Fläche × 0,9) als Vorwarnung (IL-2 P-47 [S2]).
- **Abtrennung (Kaskade):** `wing_root` bricht → `wing_outer`, `wingtip`, `aileron` und `flap` gehen mit.
  `wing_outer` → Spitze und Querruder. Die Aero-Flächen der Teile verlieren `lift`/`drag`/`control`. **Masse und
  Schwerpunkt:** neuer Hook `FlightModel.remove_mass(kg, pos)` (Trägheit −m·r²), denn eine Flügelspitze (≈ 15 kg) oder
  ein Außenflügel (≈ 60 kg) verschiebt den Schwerpunkt seitlich → Rollmoment zusätzlich zum Auftriebsverlust.
- **Asymmetrie (spielbar):** Spitze ab → mit ≈ 20–30 % Querruder in Gegenrichtung beherrschbar (Heimflug möglich).
  Außenflügel ab → nicht beherrschbar, Abschuss. Querruder ab → Rollrate je Seite halbiert. Eine Höhenruderhälfte ab →
  Nickwirkung ×0,5, leichtes Rollmoment. Seitenruder ab → kein Gieren, Flosse stabilisiert weiter. Höhenleitwerk ganz ab
  → Abschuss.
- **Summenregel `structure_hp` entfällt.** Ersatz: Rumpf-Bauteile haben Holm-/Spanten-HP; `fus_rear` bei 0 → Heck
  bricht (selten, nur mit Kanone) [S1].

### 4.6 Brand, Leck, Rauch

| Fahne | Farbe/Form | Auslöser |
|---|---|---|
| Glykol/Kühlmittel | hellweißer Dampf, dünn, löst sich schnell auf | RADIATOR-Leck [S4] |
| Öl | feiner grau-bräunlicher Dunst, bei schwerem Schaden dunkelgrau | OIL-Leck, ENGINE < 70 % [S4] |
| Kraftstoff | feine weiße, langgezogene Fahne aus der Flügelunterseite | Tankleck [S4] |
| Brand | Flamme + dichter schwarzer Rauch | Brand je Bauteil (heute je Zone) |
| Glimmen | dünne dunkle Fäden | ausgebrannte Teile, Trümmer [S4] |

Der heutige `DamageFx` bekommt zwei neue Emitter (Glykol, Öl braun). Die Fahnenstärke folgt der Leckrate (DCS: Größe =
Leckstärke [S4]). Löschen durch Sturzflug bleibt.

### 4.7 Darstellung am Modell

#### 4.7.1 Löcher: Variantenvergleich

| Variante | Vorteil | Nachteil | Urteil |
|---|---|---|---|
| **A: Godot-`Decal`-Knoten** (Kind des Bauteils) | Albedo, Normal und ORM fertig, wenig Code | Nur Forward+/Mobile [G1]. Jede Decal-Box projiziert auf alles darin (Ober- und Unterseite, Klappe darunter, andere Flugzeuge, `cull_mask` hilft nur grob). Teilt sich das Cluster-Budget mit Lichtern (Projekteinstellung „max clustered elements“) → 16 Flugzeuge × 50 Löcher sprengen das. Keine Löcher zum Durchsehen | nur für wenige große Brandflecken |
| **B: Maske im UV-Raum** (Textur je Bauteil, Löcher stempeln) | beliebig viele Löcher, einmalige Kosten | UV am Trefferpunkt muss gesucht werden (Dreieckssuche auf der CPU), Speicher je Flugzeug, Nähte | zu aufwendig |
| **C: Lochliste im Objektraum im Shader** (empfohlen) | Kein UV nötig: Der Vertex-Shader gibt die Modellraum-Position weiter, der Fragment-Shader prüft den Abstand zu bis zu 32 Lochmittelpunkten (`uniform vec4 holes[32]`: xyz, Radius; `hole_info[32]`: Art, Seed, Ein/Aus). Echte Löcher per `discard`, Innenseite dunkel (Zinkchromat) über `FRONT_FACING`, Blankmetall- und Rußring, Normalen-Beule. Ein- und Austritt sind getrennte Einträge → man sieht durch den Flügel | eigener PBR-Shader statt StandardMaterial (Albedo/Normal/ORM aus dem Bake bleiben), Materialkopie je Bauteil und Flugzeug, Grenze 32 je Bauteil | **gewählt** |

**Shader-Details (Variante C):**
- Kanten: Rand mit Rauschen (Seed je Loch) gezackt; Mine/HE mit „Blütenblättern“ (Winkelrauschen).
- Kleine Löcher (< 1,5 cm) ohne `discard`, nur dunkler Punkt mit Rand (kein Flimmern auf Entfernung). Große Löcher
  `discard` + `cull_disabled`, Rückseite dunkel → Tiefe.
- Stoff: Riss = gestrecktes Rauschen in Flugrichtung, Radius wächst mit q (Uniform `tear_grow`).
- Stufen: zusätzlich `damage_level` 0–3 je Bauteil (Ruß/Öl/Schmutz-Überlagerung), wie IL-2/DCS [S1, S4]. Auf
  Entfernung zählt nur die Stufe.
- **Mehr als 32 Löcher:** Die nächsten zwei kleinen Löcher verschmelzen zu einem „Lochfeld“ (größerer Radius, Muster
  über Rauschdichte). So bleibt das Bild bei 40 MG-Treffern glaubhaft.
- **LOD:** Lochschleife nur bis 400 m (Uniform `holes_active`), darüber nur `damage_level`, über 1,5 km nichts.

#### 4.7.2 Bespannungsfetzen
Bei Stofflöchern ≥ 5 cm 1–3 Fetzen-Quads (2 × 6 Dreiecke) am Lochrand. Der Vertex-Shader lässt sie mit `TIME` und Fahrt
flattern. Höchstens 12 je Flugzeug.

#### 4.7.3 Vorgeschnittene Teile und Bruchkanten (Modelländerungen)
`build_game_aircraft.py` erzeugt:
1. **Flügel in drei Netze je Seite:** `wing_root_L` (0 bis 2,9 m, Tank, Fahrwerk), `wing_outer_L` (2,9 bis 4,65 m, MG,
   Querruder), `wingtip_L` (ab 4,65 m). Die Zonen gibt es im Skript schon (`zones`-Liste: `full`, `flap`, `full`, `ail`,
   `tip`), heute werden sie zu einem Netz verschmolzen.
2. **Leitwerk getrennt:** `stab_L/R`, `elevator_L/R` (heute ein Knoten `stabilizer` und ein Knoten `elevator`), `fin`
   als eigener Knoten (heute im Rumpf).
3. **Bruchkappen** je Schnitt (Stumpf- und Trümmerseite): gezackter Umriss, Holmstummel (Kasten), 2–3 Rippenreste,
   aufgerissene Hautkante. Im Rig standardmäßig versteckt, beim Abtrennen sichtbar. ≈ 60–120 Dreiecke je Kappe,
   ≈ 1.500 Dreiecke für alle.
4. **Riss-Linie** an der Bruchstelle als Maskenkanal oder kleines Netz (sichtbar ab Riss-Stufe).
5. **Material-ID** je Teil (Metall/Stoff) im Rig-JSON, dazu **Marker für die Bauteil-Boxen** (OBB je Teil, Profildicke)
   und für die Systeme (Kühler unter dem Bug: vorhandenes `RadIntake`, Öltank, Seilkanal).
6. **Innenseiten-Farbe** (Zinkchromat) als Materialparameter, keine eigene Innengeometrie.
7. Gegner-GLB (`fighter_t1_game_enemy.glb`) identisch mitschneiden.

Dreiecke: 17.784 → ≈ 19.500 (+10 %). Die Bake-Gruppen bleiben, nur die Schnitte kommen hinzu.

#### 4.7.4 Trümmer und Splitter
- **Große Teile:** bestehender `Debris` (RigidBody3D, Luftreibung, Wind). Neu: Konvexform statt Box für Flügelteile
  (`ConvexPolygonShape3D` aus dem Teilnetz), Flatterdrehung, Rauch bei Brand. Grenze 16 → 24, Ruder und Spitzen zählen
  halb.
- **Kleine Splitter:** GPU-Partikel mit 3–4 kleinen Blech-Meshes (2–10 cm groß, 4–12 Dreiecke), Rotation, Schwerkraft,
  keine Kollision. Je Mine-/HE-Treffer 8–16, je MG-Treffer 0–2.
- **Funken je Material:** Metall Funken (vorhanden); Stoff Fetzen + Staubwölkchen, keine Funken; Holz Splitter; Glas
  Glitzern; Panzer heller Abpraller-Funke. HE: Blitz + schwarzes Wölkchen. B-Patrone/De Wilde: kurzer heller Blitz
  [H3].
- **Klang:** neue Sätze für Stoff, Glas und Panzer, siehe `recherche_sounddesign.md` §270.

### 4.8 Trefferrückmeldung und Lesbarkeit

| Element | Arcade | Realistisch |
|---|---|---|
| Treffermarke am Zielkreis | ja, Farbe: weiß Treffer, orange System (Kühler/Öl/Tank/Seil), rot Abschuss | nein |
| Textmeldung (Kill-Feed/Alarmstapel) | „Kühler getroffen“, „Tank brennt“, „Querruder ab“ | nur Abschuss mit Ursache |
| Sichtbar am Ziel | Löcher, Fahnen, Trümmer, Blitze (beide Modi gleich) | wie Arcade |
| Eigenes Flugzeug | Schadensskizze mit Bauteilen (Erweiterung `weapon_panel.gd`) | Warnlampen (Motor, Öl, Kühler, Fahrwerk), Instrumente, Blick auf die Flügel |
| Abschusskredit | Systemtreffer zählen als „verzögert kritisch“, bis das Flugzeug fällt (Muster [S6]) | gleich |

### 4.9 Mehrspieler und Determinismus

- **Server rechnet alles:** Durchdringung, Systeme, Brandwürfel, Holm, Abtrennung. Zufall aus
  `hash(entity_id, shot_id)` statt einem fortlaufenden Generator, damit die Reihenfolge der Treffer keine Rolle spielt.
- **HitEvent (≈ 16 Byte):** Ziel-Netz-ID (u16), Bauteil (u8), Geschossart (u8), lokaler Punkt (3 × i16, 1 mm,
  ±32 m), Richtung (Oktaeder 2 × i8), Seed (u16), Flags (Durchschlag, Austritt, System getroffen). Bei 8 Flugzeugen und
  ≈ 60 Treffern/s ≈ 1 KB/s. Unzuverlässig, aber geordnet: Ein verlorenes Loch ist kosmetisch.
- **Zustand (zuverlässig, bei Änderung, höchstens 10 Hz):** Bauteile Haut-/Holm-HP als u8, System-HP u8, Lecks, Brand-
  Bits, Abtrenn-Bits. ≈ 60 Byte je Flugzeug. Die Fassade `to_array()` bleibt für die Abwärtskompatibilität.
- **Abtrennen:** zuverlässiges Ereignis mit Teil-ID, Anfangsgeschwindigkeit und Drehung. Trümmer fliegen auf jedem
  Client selbst (rein kosmetisch, nicht synchronisiert).
- **Spätes Beitreten:** Der Server schickt die Lochlisten (je Bauteil höchstens 32 × 8 Byte, ≈ 3–5 KB je Flugzeug) oder
  nur Seeds; der Client erzeugt dann Ersatzlöcher passend zur Haut-HP.
- **Offline = Server** wie heute (`Authority`).

### 4.10 Leistungskosten (Ziel GTX 1660, 1080p „Mittel“ ≈ 60 fps)

| Posten | Schätzung (A) | Begrenzung |
|---|---|---|
| Loch-Shader | 32 Abstandsprüfungen je Flugzeug-Pixel. Nahes Flugzeug ≈ 10 % des Bildes → ≈ 0,05–0,15 ms | LOD 400 m, frühes Ende über die Lochanzahl je Bauteil |
| Materialkopien | ≈ 20 je Flugzeug, nur bei Treffern aktualisiert | – |
| Bruchkappen, Fetzen | +1.700 Dreiecke je Flugzeug | versteckt, bis gebraucht |
| Trümmer (RigidBody) | 24 aktiv, Konvexformen ≈ 0,2 ms Physik | Alters- und Anzahlgrenze vorhanden |
| Splitter/Funken (GPU) | Pool wie `weapon_fx` | Pool-Größe fest |
| Fahnen | 2 neue Emitter je Flugzeug, nur aktiv bei Schaden | – |
| Server-Treffer | OBB-Test + Durchdringung ≈ 5–10 µs je Treffer | 60 Treffer/s → < 1 ms/s |
| Pipeline-Kompilierung | neuer Shader → in `ShaderWarmup` aufnehmen (M3.17-Muster) | – |

### 4.11 Arcade und Realistisch

- **Gleiche Physik in beiden Modi** (Empfehlung, Frage 1). Unterschiede nur bei der Rückmeldung (§4.8) und bei
  Bedienhilfen: Arcade hält die g-Grenze 7,5 g → ein beschädigter Flügel bricht seltener durch eigene Überlast.
- Optional als Lobby-Einstellung „Schadensempfindlichkeit“ (×0,75/1,0/1,25 auf alle HP) statt eines Moduswechsels.

### 4.12 Zielwerte: Treffer bis Abschuss

Abschuss = zerstört oder **kampfunfähig innerhalb von 120 s ohne weitere Treffer** (Motor fest, Brand, Steuerung weg,
Pilot tot/ausgestiegen). Verteilte Treffer: Streukreis 1 m bei 250 m, Gurtung je Nation, Messung über alle Anflüge
(6 Uhr, 6 Uhr +15°, seitlich, frontal, oben). Medianwerte, in Klammern P10–P90.

| Ziel | 7,7/7,92 mm (Gurt mit Brand) | 12,7/13 mm | 20 mm HE (MG FF) | 20-mm-Mine (MG FF/M) | 30-mm-Mine (später) | Herleitung |
|---|---|---|---|---|---|---|
| **Jäger Tier I, verteilt** | **30** (20–45) | **11** (7–16) | **4** (2–6) | **2,5** (1–4) | 1 (1–2) | [H5] 3–4 × 20 mm; Index [H4]; heute 29–37 |
| Jäger, gezielt Motor/Kühler (seitlich) | 10 (5–15) | 4 (2–6) | 2 (1–3) | 1–2 | 1 | Kühler 2 Treffer + Festfressen |
| Jäger, gezielt Cockpit (seitlich) | 10 (4–14) | 3 (2–5) | 1–2 | 1 | 1 | |
| Jäger von 6 Uhr (Panzer) | 35 (25–50) | 13 (8–18) | 4 (3–6) | 3 (2–4) | 1–2 | Panzer wirkt nur gegen Kleinkaliber |
| **Zweimotoriger Bomber (6–13 t)** | **110** (70–160) | 35 (25–50) | 10 (7–15) | 6 (4–9) | 2 | > 100 × .303 überlebt [H6] |
| **Viermotoriger Bomber (> 20 t)** | (> 250, praktisch unwirksam) | **80** (60–110) | **20** (15–28) | 12 (9–16) | **3** (2–4) | [H2] |

**Ursachenverteilung (Ziel, Jäger, MG, verteilt; A aus §2.4):** Motor/Kühler/Öl 30–45 %, Pilot 20–30 %, Brand
10–25 %, Steuerung 5–15 %, Struktur/Teil ab ≤ 10 %. Mit 20 mm verschiebt sich das zu Struktur/Teil ab 25–40 %.

Kontrolle Spielzeit: 2 × MG bei 1.150/min = 38 Schuss/s; bei 20 % Trefferquote 7,6 Treffer/s → 30 Treffer ≈ 4 s Feuer
(heute 3–5 s, unverändert gutes Spielgefühl).

---

## 5. Umsetzungsplan

Aufwand in Agententagen (AT). Reihenfolge nach Abhängigkeit. Laut Entscheidungslog vom 05.12. hat M4 (Mechanik) Vorrang;
die Pakete lassen sich als eigener Strang neben M4 oder danach einplanen. P0–P2 bringen ohne Modelländerung schon
spürbar mehr Tiefe.

| Paket | Inhalt | Aufwand | Abhängig von | Modelländerung |
|---|---|---|---|---|
| **P0 Messbasis** | `weapons_diag` als Statistik-Suite `ttk` (Monte-Carlo, kinematisches Ziel, 120-s-Nachlauf ohne Treffer), Zielbänder aus §4.12 als Testdaten, Ursachenverteilung | 2 | – | nein |
| **P1 Geschossarten & Gurtung** | `AmmoDef`, `Belt`, `WeaponDef` mit Gurt, Durchschlag ∝ v, Brandfaktor, B-Patrone/Leuchtspur; 12,7 mm und MG FF/M als Daten (Freischaltung über Forschung später) | 3 | P0 | nein |
| **P2 Systeme** | Kühler (Leck → M3.11-Kühlmodell), Öl, Seile je Achse, Waffen, Fahrwerk; neue Fahnen (Glykol, Öl braun); 90-s-Regel entfällt; Kredit „verzögert kritisch“ | 4 | P1 | Marker für Systemboxen (klein, Skript) |
| **P3 Bauteile & Struktur** | `DamagePart` mit Haut/Holm, OBB-Boxen, Durchdringungskette, Fassade 7 Zonen, Lochfläche → Aero, Holm → Bruchlast je Teil, Kaskade, `remove_mass`, Summenregel entfällt; RepairJob je Bauteil (Flicken vs. Teil tauschen → Werkstatt-Rolle M4) | 6 | P1, P4 (Marker) | Bauteil-Marker |
| **P4 Modellschnitt** | Flügel in 3 Teile, Leitwerk L/R, Flosse, Bruchkappen, Riss-Linie, Material-ID, Marker, Gegner-GLB, Rig-JSON, `test_visual_rig` erweitern, neue Vorschaubilder | 5 | – (parallel zu P1–P3) | **ja (Hauptposten)** |
| **P5 Loch-Shader** | Aircraft-PBR-Shader mit Lochliste, Ein-/Austritt, Ruß/Blank, Stoffriss, `damage_level`, Lochfeld-Verschmelzung, LOD, Fetzen-Quads, ShaderWarmup | 5 | P4 (Material-ID), P1 (Lochgrößen) | Materialumstellung |
| **P6 Abtrennung & Trümmer-FX** | Breakup auf alle Teile, Bruchkappen einblenden, Konvex-Debris, Splitter-Partikel, Funken/Klang je Material, HE-Blitz | 4 | P3, P4 | nein |
| **P7 Netz** | HitEvent, Zustands-Delta, Abtrenn-Ereignis, spätes Beitreten, Client-Test | 3 | P3, P5 | nein |
| **P8 Feinschliff** | Arcade/Realistisch-Rückmeldung, Schadensskizze mit Bauteilen, KI nutzt Systeme (Rauch → Ziel geschwächt, eigener Kühlerschaden → heim), Balancing gegen die Zieltabelle, KI-Duelle | 4 | alle | nein |
| **Summe** | | **≈ 36 AT** (mit Puffer 30–40) | | |

**Kritischer Pfad:** P0 → P1 → P3 → P6/P7 → P8. P4 → P5 läuft parallel.
**Risiken:** (1) Materialumstellung auf den eigenen Shader kann das gebackene Aussehen verändern → Vorher/Nachher-
Bilder vergleichen. (2) Die TTK-Änderung wirkt auf KI-Duelle, Munitionsverbrauch und Bunker (Wirtschaft). (3) Mehr
Trümmer zur selben Zeit → Jolt-Warnung „max jobs“ aus `test_crash_breakup` beobachten.

### 5.1 Testkonzept

| Ebene | Test | Kriterium |
|---|---|---|
| Einheit | Durchdringung (Platte 8 mm gegen 7,92 Ball/AP, 12,7 AP, Winkel 60°) | erwartete Durch-/Nichtdurchschläge, Restwucht |
| Einheit | Brandstatistik je Geschossart und Füllstand (10.000 Würfe, fester Seed) | 10 % ± 1 % (Brand), 20 % ± 1,5 % (De Wilde) |
| Einheit | Kühlerleck → Temperatur → Festfressen bei Vollgas | 60–180 s |
| Einheit | Lochfläche → `drag`/`lift` | 3 Minentreffer: Cd·A +0,2–0,3 m² |
| Einheit | Holm-Bruchlast je Teil, Kaskade `wing_root` → 4 Teile | richtige Teile, `lift` = 0, Masse entfernt |
| Einheit | Fassade: Zonen-HP aus Bauteilen, `to_array()`/`from_array()` | alte Tests (31 Damage-Tests) grün |
| **Statistik (`ttk`, slow)** | Je Waffe/Gurt × Ziel × Anflug 200 Läufe, deterministische Seeds | **Median in Zielband §4.12 ±15 %, P10/P90 im Band**, Ursachenverteilung im Band, Leitwerks-/Strukturabschüsse MG ≤ 15 % |
| Flugphysik | Spitze ab → Querrudertrimm zum Geradeausflug | ≤ 35 %, Flug beherrschbar 60 s |
| Flugphysik | Außenflügel ab | Querlage > 90° in < 3 s, Abschuss |
| Darstellung | Screenshot-Werkzeug (Muster `tools/screenshot_m3_5.gd`): 10/40 MG-Treffer, 2 Minen, Spitze ab, Ruder ab | Bilder in `docs/screens_*`, Sichtprüfung PO |
| Darstellung | Lochpuffer: 100 Treffer auf ein Bauteil | ≤ 32 Einträge, keine Fehler, Lochfeld sichtbar |
| Leistung | 16 Flugzeuge mit je 32 Löchern je Bauteil, 24 Trümmer | Bildzeit + ≤ 0,5 ms (Messlauf RTX 3070, Schätzung GTX 1660 ×2,5) |
| Netz | Simulierter Client aus HitEvents + Zustand | gleiche Bauteil-HP, gleiche Lochliste (± Rundung), gleiche Abtrennungen |
| Regression | `ai/test_duels` (10 Seeds) | ≥ 8 Abschüsse wie bisher |

---

## 6. Offene Fragen an den PO

1. **Arcade gleich hart wie Realistisch?** Empfehlung: gleiche Physik und Trefferzahlen, Arcade bekommt nur mehr
   Rückmeldung (Treffermarken, Meldungen). Alternative: Arcade-Ziele ≈ 25 % weniger Treffer.
2. **Welche Waffen in Tier I?** Nur MG (7,7/7,92) oder schon 12,7 mm und 20 mm (MG FF/FF-M) als Forschungsstufe? Davon
   hängt ab, wie früh HE/Mine und große Löcher nötig sind (P1/P5 lassen sich staffeln).
3. **Wie drastisch?** Blut am Glas oder sichtbare Pilotentreffer: ja oder nein (Altersfreigabe)? Empfehlung: nein, nur
   Vignette, gesprungenes Glas und Rauch.

---

## 7. Abgrenzung
Nicht Teil dieses Konzepts: Bomber-Crewpositionen und Bordschützen-Schaden (später mit den Bombern), Flak-Splitter
(Flak „stört/beschädigt“, eigenes Paket), Bodenzielschaden, Notlandung auf dem Wasser.

---

## 8. Quellen

**Projekt**
- [Q1] `docs/pruefung_waffen_schaden.md` (Audit 27.11.2026) mit den Waffenquellen W2 (MG 17), W3 (ShKAS), W4 (MG FF),
  H1 (Browning .303, History of War), N1 (NavWeaps M2), D1/D2 (Dinger's Aviation Pages), R1 (R. Horta).
- `docs/pruefung_flugphysik.md`, `docs/changelog.md` (M3.11 Kühlmodell), `docs/recherche_sounddesign.md`,
  `docs/recherche_grafik.md`, `docs/entscheidungen.md`.

**Historie**
- [H1] Wikipedia: Mine shell (Minengeschoss), 17 g gegenüber 4,5–6,5 g bzw. 10–12 g, Einsatz 1940. https://en.wikipedia.org/wiki/Mine_shell
- [H2] E. Gustin, rec.aviation.military 1998 (yarchive): B-17 ≈ 20 × 20 mm, ≈ 80 × 12,7 mm, 3 × 30-mm-Mine; Trefferquote 4 %. https://www.yarchive.net/mil/german_aircraft_cannon.html
- [H3] E. Gustin: The WWII Fighter Gun Debate – Ammunition (Geschossarten, Gurtungen, B-Patrone). https://www.oocities.org/CapeCanaveral/Hangar/8217/fgun/fgun-am.html
- [H4] T. Williams / E. Gustin: World War 2 Fighter Armament Effectiveness (Wirkungsindex je Patrone; Kopie im IL-2-Forum). https://forum.il2sturmovik.com/topic/70201-world-war-2-fighter-armament-effectiveness/
- [H5] Aircraft of the Battle of Britain (Wikipedia, über Wikiwand): Panzer, selbstdichtende Tanks, Hurricane-Bespannung, „3–4 Kanonentreffer“. https://wikiwand.com/en/articles/Aircraft_of_the_Battle_of_Britain
- [H6] The Armory Life: Gunfight Over England – Guns of the Battle of Britain (Blenheim-Versuche, Brandwirkung 1:10, De Wilde ×2, Gurtung, > 100 Treffer). https://thearmorylife.com/guns-of-the-battle-of-britain
- [H7] DCS-Forum: Searching info about aircraft vulnerability in WW2 (Diagramm 8 %/52 %, Meimberg, Bericht „Flugwerkschutz“ zu Schalen vs. Bespannung; Forenwiedergabe, nicht selbst geprüft). https://forum.dcs.world/topic/150692-searching-info-about-aircraft-vulnerability-in-ww2
- [H8] ww2aircraft.net: Fragmentation effects (Hochrechnung nach Okun; 30-mm-Mine ≈ 30 cm Loch). https://ww2aircraft.net/forum/threads/fragmentation-effects.10109/
- [H9] PPRuNe: Fabric Control Surfaces (Stoff bläht bei hoher Fahrt, Hurricane steckt mehr Treffer weg). https://www.pprune.org/archive/index.php/t-57199.html?pda=1
- [H10] IL-2-Forum: Glycol leaks, inline engines (Festfressen nach 1–2 min, bis 15 min; anekdotisch). https://forum.il2sturmovik.com/topic/36384-glycol-leaks-inline-engines-the-science-of
- [H11] Smithsonian Air & Space: Unbreakable (Robustheit von P-47, B-17 u. a.). https://www.smithsonianmag.com/air-space-magazine/unbreakable-42839119/

**Spiele**
- [S1] IL-2 Great Battles, Dev Blog #243 (neues Zellenmodell, AP vs. HE, Haut vor Struktur, 3 Texturstufen). https://il2sturmovik.com/news/530/dev-blog-243/
- [S2] IL-2 Great Battles, Update 3.008 (Trefferwinkel, Riss sichtbar, Gestänge, Sichtschaden ab dem 1. Treffer). https://il2sturmovik.com/news/442/update-3008/
- [S3] Stormbirds: A look at IL-2's new damage model system (4.005). https://stormbirds.blog/2020/04/18/a-look-at-il-2s-new-damage-model-system/
- [S4] DCS World: Damage Model Development Report (06.11.2020: Systeme, Holme, Fahnenfarben, 4 Texturstufen). https://www.digitalcombatsimulator.com/en/news/2020-11-06/
- [S5] War Thunder, Entwicklertagebuch Schadensmodell (2013, „veraltet“ markiert: ≈ 100 Module, Materialien, Steuerung anfällig von hinten). https://warthunder.com/en/news/158--en
- [S6] War Thunder Wiki: Destroy rules (kritisch/schwer/einfach, verzögert kritisch, Kredit). https://wiki.warthunder.com/mechanics/destroy_rules

**Technik**
- [G1] Godot-Dokumentation: Using decals (nur Clustered Forward/Mobile, nicht Compatibility; Decals sind Echtzeit-Projektionen). https://docs.godotengine.org/en/4.1/tutorials/3d/using_decals.html
- [G2] Godot-Dokumentation: Decal (Klasse). https://docs.godotengine.org/en/latest/classes/class_decal.html

## Antworten PO (05.12.2026)
1. **Arcade gleich hart wie Realistisch** – gleiche Schadensphysik, Arcade nur mehr Rückmeldung.
2. **Waffen Tier I:** Start mit Gewehrkaliber-MGs; **12,7 mm und 20-mm-Kanone (MG FF / FF-M) per Forschung/Upgrade** freischaltbar.
3. **Darstellung realistisch-drastisch** erlaubt (inkl. Blut am Kabinenglas bei Pilotentreffer). Hinweis: als Einstellung „Drastische Darstellung“ An/Aus anbieten (Standard An), damit Altersfreigabe/Streaming später steuerbar bleibt.
