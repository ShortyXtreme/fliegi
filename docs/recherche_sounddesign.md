# Recherche Sounddesign „Flugkern“

Stand: 03.12.2026. Auftrag: Der Product Owner (PO) findet die Klänge aus M3.14 nicht gut genug. Dieses Dokument enthält:
- eine ehrliche technische Analyse der bisherigen Hörproben,
- eine Recherche, wie Flugsimulationen ihren Klang bauen,
- die Physik hinter dem Motorklang,
- bessere Quellen mit genauen Download-Anweisungen,
- einen konkreten Ausarbeitungsplan mit Abnahmekriterien.

Spielcode ist nicht Teil dieses Dokuments. Die Einbindung (Layer-System mit Manifest) baut ein anderer Agent.

Bezug: Branch `m3-14-sound`, Dateien `game/tools/build_real_audio.py`, `game/assets/audio/real/manifest.json`, `docs/hoerproben_m3_14/*.ogg` und `docs/sound_quellen_recherche.md`.

---

## 0. Kurzfassung

1. **Das Grundproblem liegt im Ausgangsmaterial, nicht im Schnittskript.** Die USC/craigsmith-Aufnahmen sind optische Filmtonspuren aus den 1930er- bis 1950er-Jahren. Oberhalb von 5 kHz liegt kaum Energie (−27 bis −45 dB), und das Rauschen ist lauter als die Motorharmonischen (Harmonischen-zu-Rauschen-Verhältnis −6 bis −14 dB). Die fünf Motor-Layer stammen außerdem aus fünf verschiedenen Flugzeugen, darunter eine Stuka. Bessere Filter retten das nicht. Wir brauchen eine moderne Mehrkanal-Aufnahme **eines** Motors in konstanten Drehzahlstufen. Genau das liegt im Sonniss-GDC-2018-Bundle (Pole Position, Bf 109 G-4 mit DB 605, Mikrofon am Auspuff, „steady rpms“).
2. **Vollgas klingt im Moment nicht heller als Leerlauf.** Im gemessenen Spektralschwerpunkt ändert sich zwischen Leerlauf (≈ 450 Hz) und Vollgas (≈ 400–550 Hz) nichts, der Pegelunterschied beträgt nur ≈ 6 dB. Echte Kolbenmotoren werden unter Last deutlich heller, rauer und lauter. Gute Simulationen trennen deshalb **Drehzahl** (Tonhöhe, Layer-Wahl) und **Last** (Klangfarbe, Knattern, Pegel).
3. **Profis bauen Motorklang aus getrennten Schichten:** Auspuff/Verbrennung, Propeller, Mechanik/Lader, Struktur/Kabine und Fahrtwind. Jede Schicht hat eigene Drehzahl-Loops und eine eigene Innen- und Außenvariante (MSFS: Switch „Viewpoint“, Blend-Track nach RPM, Tonhöhenkurve in Cent; X-Plane/FMOD: „inside ratio“, Snapshot). In Godot lässt sich das ohne FMOD mit mehreren `AudioStreamPlayer3D`, `pitch_scale`, Bussen und Effekten nachbauen.
4. **Die Propeller-Blattfrequenz und die Zündfrequenz lassen sich exakt berechnen.** Ein Bf 109 E (DB 601A, Untersetzung 0,645, Dreiblatt) erzeugt bei 2400/min eine Zündfrequenz von 240 Hz und eine Blattfrequenz von 77 Hz. Beide passen als **prozedurale, perfekt periodische Loops** über `pitch_scale` immer genau zur Drehzahl. So bekommen die aufgenommenen Schichten ein sauberes, drehzahlfestes Fundament.
5. **Für MG und Treffer fehlen bisher Höhen und Mechanik.** Der echte MG-Loop hat einen Rolloff bei 1,6 kHz (95 % der Energie liegen darunter), der prozedurale Vorgänger lag bei 4,3 kHz. Im Cockpit hat das MG nur 0,7 kHz Rolloff und klingt wie ein dumpfes Pochen. Gute Waffenklänge bestehen aus einem Transient bzw. Knall, Mechanik nah (Verschluss, Gurt, Hülsen) und einem Hallschwanz mit Bodenreflexion. Freie, kommerziell nutzbare Aufnahmen echter Flugzeug-MGs gibt es praktisch nicht, daher wird geschichtet.

---

## 1. Analyse der bisherigen Hörproben (M3.14)

### 1.1 Messmethode

Die Messungen liefen in Python (numpy/scipy, Dekodierung mit ffmpeg) auf den 9 Hörproben und den 52 Einzeldateien in `game/assets/audio/real/`:
- Lautheit nach EBU R128 (ffmpeg `ebur128`),
- Pegelboden: 5. Perzentil der 50-ms-RMS-Werte,
- Bandenergien,
- Spektralschwerpunkt (Zentroid) und 95-%-Rolloff,
- Netzbrumm-Spitzen (60/120/180/240/300 Hz gegen die Nachbarbins, Auflösung ≈ 0,5 Hz),
- Grundton-Abstand je 0,5 s (Autokorrelation des Spektrums),
- Harmonischen-zu-Rauschen-Verhältnis (HNR),
- langsame Amplitudenmodulation (0,3–8 Hz).

### 1.2 Messwerte der Hörproben

| Probe | I (LUFS) | LRA | Pegelboden | Anteil > 6 kHz | Bemerkung |
|---|---|---|---|---|---|
| 01 Motor Anlassen → Vollgas | −16,7 | 5,9 | −20,9 dBFS | −40 dB | Vollgas kaum heller als Leerlauf (Tabelle 1.4) |
| 02 Überflug | −20,2 | 11,6 | −31,9 | −35 dB | Doppler plausibel, aber der Wind-Loop wird mit gedopplert |
| 03 MG außen/innen | −16,4 | 1,9 | – | −35 dB | Kaum Knall und Höhen, innen nur Pochen |
| 04 Treffer | −17,4 | 1,0 | – | −31 dB | „Holz“-Treffer sind tieffrequente Pochen (Rolloff 320 Hz) |
| 05 Explosion/Absturz/Feuer | −19,1 | 11,4 | – | −32 dB | Brauchbar, aber dumpf |
| 06 Lkw | −18,1 | 4,7 | −26,8 | −29 dB | Brumm bei 60 Hz +14,7 dB (truck_idle) |
| 07 Sirene/Glocke | −12,0 | 6,0 | – | −21 dB | In Ordnung |
| 08 Flugplatz-Atmo | −15,3 | 11,0 | −28,2 | −21 dB | Moderne Aufnahme (klankbeeld), am besten von allen |
| 09 Stottern/Tank leer | −21,4 | 13,0 | – | −29 dB | Aussetzer klingen nach Schnitt, nicht nach Verbrennung |

Alle Proben laufen mit 32 kHz Abtastrate (Bandgrenze 16 kHz) und als Vorbis q4/q5. Das ist nicht der Engpass: Schon die Quellen enthalten oberhalb von 6–8 kHz fast nichts.

### 1.3 Motor-Layer im Detail

| Layer | Quelle | Zentroid | 95-%-Rolloff | > 5 kHz | Grundton-Abstand (Median ± Streuung) | HNR | Langsame AM |
|---|---|---|---|---|---|---|---|
| idle | G04-11 „WWII fighters engine idle“ | 431 Hz | 1,4 kHz | −32 dB | 46 ± 9 Hz | −7,4 dB | 20 % |
| low | G04-23 „starts, taxis, stops“ | 596 Hz | 1,7 kHz | −27 dB | 104 ± 20 Hz | −7,8 dB | 19 % |
| mid | G04-08 „fighter engine drone“ | **185 Hz** | **0,38 kHz** | −45 dB | 44 ± 19 Hz | −9,3 dB | **36 %** |
| high | G04-07 „**Stuka** engine drone“ (Jumo 211) | 529 Hz | 1,6 kHz | −40 dB | 101 ± 31 Hz | −13,6 dB | 30 % |
| full | G04-25 „fighter revs engine“ | 340 Hz | 0,8 kHz | −28 dB | 72,5 ± 3 Hz | −6,1 dB | 24 % |

### 1.4 Klangfarbe über die Zeit in Probe 01

| t | Gas | Zentroid | Pegel |
|---|---|---|---|
| 5 s | 0 | 452 Hz | −19,6 dB |
| 9 s | 0 | 411 Hz | −20,6 dB |
| 12 s | 1,0 | 552 Hz | −15,2 dB |
| 14 s | 1,0 | 398 Hz | −14,0 dB |
| 17 s | 0,55 | **216 Hz** | −16,2 dB |
| 20 s | 0,1 | 495 Hz | −19,5 dB |

### 1.5 Schwächen (ehrlich)

**Motor**
1. **Fünf Flugzeuge statt eines Motors.** Jeder Layer hat eine andere Klangfarbe. Der Zentroid springt nicht monoton: 431 → 596 → **185** → 529 → 340 Hz. Beim Überblenden zwischen den Drehzahlstufen wechselt also hörbar das Flugzeug. Der „mid“-Layer ist fast nur Bass (Rolloff 380 Hz). Der „high“-Layer stammt von einer Stuka (Jumo 211, Bomber), nicht von einem Jäger.
2. **Keine konstante Drehzahl im Quellmaterial.** Der Grundton-Abstand streut um 9 bis 31 Hz, nur „full“ ist stabil (±3 Hz). Die „Drehzahlbezüge“ im Manifest (`ref_rpm` 1740–2750) sind geschätzt. Die gemessenen Abstände (44–72 Hz) passen bei den angenommenen Drehzahlen zu keiner eindeutigen Motorordnung (siehe 3.2). Beim Pitchen wandert der Klang deshalb nicht so mit, wie ein Motor es tut.
3. **Rauschen ist lauter als der Motor.** Der HNR liegt zwischen −6 und −14 dB. Die Spektralsubtraktion im Skript ist vorsichtig eingestellt (`amount=0.6`, `floor=0.35`, also höchstens ≈ 9 dB Absenkung) und lässt den Großteil des Bandrauschens stehen. Stärker darf sie bei diesem Material auch nicht arbeiten, sonst entsteht „Musical Noise“.
4. **Langsame Pegelschwankungen von 19–36 %** (0,3–8 Hz) stammen aus Bandgleichlauf, Flugzeugbewegung und Wind. In 4–6 s langen Loops wird dieses „Pumpen“ zum erkennbaren Muster. Die Überblendkorrelation an den Loop-Nähten ist niedrig (0,13–0,45), die Pegelsprünge an der Naht erreichen bis 1,9 dB (idle, mid, full).
5. **Last ist nicht abgebildet.** Vollgas und Leerlauf unterscheiden sich nur um ≈ 6 dB und kaum in der Klangfarbe (Tabelle 1.4). Bei t = 17 s (Gas 0,55) bricht der Zentroid auf 216 Hz ein, weil dort der dumpfe „mid“-Layer dominiert.
6. **Tonhöhenbereich gestaucht.** Die Ziel-Grundtöne reichen von 44,6 bis 70,5 Hz (Faktor 1,58), die Drehzahl von 850 bis 2800/min (Faktor 3,3). Das ist als Gestaltung vertretbar, doch der Gashebel wirkt dadurch weniger.
7. **Cockpit = Tiefpass 1600 Hz auf dem Motor-Bus.** Auf Material, das ohnehin bei 0,4–1,7 kHz endet, bleibt danach fast nur Brummen. Ein echtes Cockpit klingt anders, nicht nur dumpfer: Propellerschlag, Strukturresonanzen, Fahrtwind an der Haube, Vibration. Im Spiel kommen außen noch Luftdämpfungsfilter von 3,5 kHz dazu (`aircraft_sound.gd`).

**Brumm und Restrauschen**
8. Die Kerben liegen bei 60/120/180/240 Hz mit Q = 35. Restliche Brummspitzen messen bis +14,7 dB (truck_idle, 60 Hz), +11 dB (mg_tail, 60/120/**300** Hz) und +12 dB (hit_metal_1, 240 Hz). Die 5. Harmonische (300 Hz) und höhere werden nicht behandelt. Die Brummfrequenz von Filmüberspielungen weicht außerdem oft leicht von 60,0 Hz ab, und schmale Kerben treffen sie dann nicht.

**MG**
9. Der Loop entsteht aus nur **10 Einzelschuss-Grains** aus 2 s Browning-Salve (Kaliber .50, nicht 7,7/7,92 mm) und wiederholt sich alle 1,25 s exakt. Rolloff 1,6 kHz, Höhen > 5 kHz bei −37 dB. Es fehlen der Knall (Mündungsdruck), die Mechanik (Verschluss, Gurtzuführung, Hülsenauswurf) und die Bodenreflexion. Innen (`mg_int`, Tiefpass 2,2 kHz) bleibt ein Pochen mit Rolloff 0,74 kHz. Der Zeitabstand stimmt: gemessen 25,9 ± 3,6 ms, also 2 × 1150/min.

**Treffer**
10. `hit_wood_*` sind tieffrequente Einschläge (Rolloff 320 Hz) aus einer Artilleriesalve. Nach Holz oder Stoff klingen sie nicht. Für Stoffbespannung, Glas und Panzerung gibt es gar keine eigenen Klänge.

**Lautheit**
11. Alle Einzelklänge sind auf den prozeduralen Vorgänger gleichen Namens normalisiert. Dadurch erben sie dessen zufällige Pegel: Explosionen liegen bei −23 LUFS (Spitze −13 dBFS), der eigene Motor-Loop bei −10,8 LUFS. Ohne Ausgleich im Spiel ist **eine Explosion 12 LU leiser als der eigene Motor**. Es gibt keine Lautheitsziele je Kategorie.

**Ereignisse**
12. Stottern und Fehlzündungen sind Pegelaussetzer, die auf einen Loop gesetzt werden (40–140 ms auf 0–15 %). Echte Aussetzer klingen anders: Der Rhythmus der Verbrennung bricht ab, es knallt (Nachverbrennung im Auspuff) und die Drehzahl sackt kurz ab.

**Überflug**
13. Der Fahrtwind-Loop wird in Probe 02 mit gedopplert. Fahrtwind gehört aber zum Zuhörer bzw. zum eigenen Flugzeug, nicht zum fremden. Es gibt auch keine Bodenreflexion (Kammfilter-„Wusch“ beim tiefen Vorbeiflug) und keine Richtungsabhängigkeit (Propeller vorn, Auspuff seitlich hinten).

**Was gut ist:** Das Skript ist sauber und wiederholbar und misst sein eigenes Ergebnis (Lautheit, Spitze, Loop-Naht). Die Atmo (klankbeeld), Sirene und Glocke sowie der Feuer-Loop sind brauchbar. Die Pipeline (Schnitt → Säubern → Loop → Messung) bleibt erhalten, sie braucht nur besseres Material und mehr Stufen.

---

## 2. Wie gute Flugsimulationen Motorklang bauen

### 2.1 Was öffentlich dokumentiert ist

| Titel | Engine/Middleware | Dokumentiertes Vorgehen |
|---|---|---|
| **MSFS 2024** (offizielles SDK) | Wwise | Ein Switch-Container „Combustion“ wählt je nach **Viewpoint** zwischen `combustion_inside` und `combustion_outside` (je ein Blend-Container). Jeder Blend-Container hat einen **Blend-Track nach Motordrehzahl** mit Sinus-Überblendung zwischen den Drehzahl-Loops. Eine **Tonhöhenkurve in Cent** wird aus der Harmonischen berechnet: Drehzahl = F · 60 / Zylinderzahl, verfolgt wird die Harmonische H = Zylinder/2, Tonhöhe P = 1200 · log2(f2/f1). Beispiel: 9 Drehzahlpunkte von 1185 bis 3825/min. **Propeller** (nach Propellerdrehzahl) und **Auspuff** sind eigene Komponenten mit eigenen Innen- und Außen-Blends. Propeller innen = Außenaufnahme mit Hoch- und Tiefpass. Bei offener Haube/Tür wird der Außenklang je Öffnung eingeblendet. |
| MSFS-Aufnahmeleitfaden | – | Mindestens **9–10 konstante Drehzahlstufen**, je **≥ 30 s**. Tonhöhenschritte im Spiel **< 300 Cent**. Dazu Hochlauf und Abfall, Anlassen und Abstellen, Propeller gesondert. Mikrofone: Auspuff 15–30 cm (Hochpegel) und/oder ≈ 1 m. Propeller mit Richtmikrofon ≥ 5–6 m, seitlich gegenüber dem Auspuff. Zusätzlich eine Fernperspektive. Cockpit mit zwei AB-Paaren (vorn und hinten). **Impulsantwort des Cockpits** per Sweep aufnehmen. Aufnahme auf Gras, fern von Hallen (wenig Reflexion). |
| **X-Plane 11/12** (offizielle Doku) | FMOD Studio | Parameter = beliebiges Dataref. Für den Klang die **Ergebnis-Datarefs** nehmen (tatsächliche Drehzahl), nicht die Ursache (Gashebel). Innen und außen entweder durch getrennte Aufnahmen (Ersetzung) oder durch Echtzeit-Tiefpass, gesteuert über `inside_ratio` und Snapshots. Haube und Türen bekommen einen zusätzlichen Mix-Wechsel. Feste Bus-Struktur: Interior, Exterior Processed (mit Dämpfung), Exterior Unprocessed (fertig gemischte Innen- und Außenaufnahmen), Radios, UI. Stumme Events trotzdem stoppen (CPU). |
| **IL-2 Great Battles / Korea** (Dev-Blog #32) | FMOD | Mehrere Aufnahmen ähnlicher Motoren aus neueren Bibliotheken werden kombiniert, dazu „reverse-engineered sound synthesis“ aus dem bekannten Spektrum. Jede Schicht ist an Vorgänge im **physikalischen Motormodell** gekoppelt. Der Klang ändert sich mit Richtung und Entfernung. |
| **War Thunder** (Dev-Blog „New soundscape tools“) | FMOD Studio (vorher FMOD Ex), ≈ 82 000 Quelldateien / 20 GB | Motorklang abhängig vom **Blickwinkel** (vorn/seitlich/hinten). Große Hörradien für Motoren, Schüsse und Explosionen. **Gegenseitiges Ducking:** Eine nahe Explosion senkt andere Klänge proportional zu ihrem eigenen Pegel ab. Klanglogik liegt in der Audio-Engine. |
| **DCS (Warbirds)** | eigene Engine | Kaum offizielle Doku. Forenberichte: Innen- und Außenklang getrennt, viele Module mit Aufnahmen echter Flugzeuge (z. B. Pole Position / ähnliche Studios). |
| **Aces High** | – | Keine öffentliche Dokumentation zum Klangaufbau gefunden. |
| Rennspiele / Wwise-Leitfaden | Wwise, REV | **Loop-Verfahren:** Drehzahl-Loops ≈ 1000–1500/min auseinander, Tonhöhenkorrektur je Loop **< 3 Halbtöne**, Loops **≥ 4 s**. Getrennte **On-Load- und Off-Load-Sätze** (Gas an/aus), bei getrennter Motor- und Auspuffaufnahme also 4 Sätze. Ansaug- und Kühlergeräusch lassen sich schlecht pitchen, daher eigene Rauschschicht mit EQ. **Granular (REV):** braucht saubere Hochlauf-Rampen mit klarer tonaler Komponente, verrauschte Rampen analysieren schlecht. Mehr Natürlichkeit, aber aufwendig. Empfehlung: kombinieren. |
| Masters of the Air (Film/Serie, B-17) | – | 60 Mikrofone und 6 Recorder an einer echten B-17. „Prop mixes“ bilden das Fundament, dazu zwei Schichten **Metallresonanz/Rasseln** gekoppelt an Motor und Zelle. Vorbeiflüge vor den Propellern ergeben einen **kammgefilterten Wusch**. Positionen im Rumpf haben eigene Ambiences. Jedes Flugzeug bekommt eine eigene „Tonhöhen-Harmonie“ zur Unterscheidung. |

### 2.2 Bausteine im Einzelnen

**Drehzahl-Layer oder Granular?** Für uns ist das **Layer-Verfahren** richtig. Granularsynthese braucht ein Middleware-Werkzeug (REV, Wwise Granular) oder eigenen DSP-Code und saubere Rampen. Für Flugzeuge ist sie außerdem weniger nötig als für Autos, weil die Drehzahl eines Flugmotors mit Verstellpropeller über weite Strecken fast konstant bleibt. Gas ändert vor allem den **Ladedruck**, also die Last, nicht die Drehzahl. Daraus folgt:
- **Drehzahl** → Tonhöhe und Layer-Wahl (6–9 Stufen, Überblendung mit gleicher Leistung).
- **Last** (Ladedruck, Gasstellung) → Klangfarbe und Pegel: Höhenregal bzw. EQ, Anteil der Knatter-Schicht, Lautstärke. Ein Off-Load-Satz (Gas weg, Propeller treibt den Motor) klingt dumpfer, mit Patschen und Nachknallen.

**Schichten pro Flugzeug** (Muster aus MSFS, IL-2 und Masters of the Air):

| Schicht | Inhalt | Treiber | Richtwirkung |
|---|---|---|---|
| Verbrennung/Auspuff | Zündtakt-Harmonische, Knattern, Patschen | Drehzahl (Tonhöhe), Last (Farbe/Pegel) | seitlich/hinten stark, Auspuffstutzen |
| Propeller | Blattfrequenz und Obertöne, „Schlagen“, Rauschen der Blattspitzen | Propellerdrehzahl, Blattwinkel/Last, Geschwindigkeit | vorn/seitlich in der Propellerebene am lautesten |
| Mechanik/Lader | Ventiltrieb, Getriebe-Singen, Ladergeheul | Drehzahl | vor allem nah und innen |
| Struktur/Kabine | Resonanzen, Rasseln, Vibration | Drehzahl, Last, Schaden, g | nur innen |
| Fahrtwind | Rauschen an Haube/Zelle, Pfeifen an Kanten/Antenne | Fahrt (IAS), Anstellwinkel, Haube offen | nur das eigene Flugzeug |
| Prop-Wash | modulierter Wind im Propellerstrahl | Propellerdrehzahl × Last bei geringer Fahrt | Bodenbetrieb, Stand, langsamer Flug |

**Perspektiven:**
- **Cockpit innen:** Eigene Mischung. Weniger Auspuffhöhen, mehr Propellerschlag (tief), Strukturresonanzen und Fahrtwind. Durch die Haube kommt ein Tiefpass von etwa 1,5–3 kHz, aber **nur auf die Außenanteile**, nicht auf die Innenschichten.
- **Außen nah (Verfolgerkamera):** Auspuff hell und knatternd, Propeller deutlich.
- **Überflug fern:** Weniger Schichten; Propeller- und Auspuff-Grundtöne dominieren. Luftdämpfung als entfernungsabhängiger Tiefpass, Doppler, verzögerter Schall, Bodenreflexion (Kammfilter).

**Doppler und Entfernung:**
- Doppler: f' = f · c / (c + v_r), mit v_r = radiale Geschwindigkeit, positiv beim Entfernen. Bei 430 km/h ergibt der Vorbeiflug fast eine Oktave Tonhöhensprung (Faktor ≈ 1,5 → 0,74).
- Laufzeitverzögerung (≈ 3 s/km) ist für Überflüge wichtig: Bei einem schnellen Flugzeug in der Ferne „hängt“ der Klang hinter dem Bild.
- Luftdämpfung wirkt vor allem oberhalb von 2–4 kHz.

**Druck- und g-Effekte:**
- Bei hohen g-Lasten etwas Tiefpass und Pegel weg, dazu Atem und Stöhnen (wenn gewünscht) und Knarzen der Struktur.
- Höhe: Höhere Lagen sind dünner, Auspuff und Wind werden etwas leiser.
- Sturzflug: Das Fahrtwind-Pfeifen steigt mit der Fahrt, der Propeller kann überdrehen (Ladergeheul und Propeller steigen).

**Ereignisse:**
- **Stottern/Aussetzer:** Einzelne Zündungen fallen aus, der Takt bricht ab. Dazu Nachverbrennungsknall im Auspuff und ein Drehzahleinbruch von 100–300/min mit Erholung.
- **Tank leer:** zunehmend unregelmäßige Aussetzer, dann Auslaufen mit sinkender Tonhöhe und Propeller-Windmilling.
- **Abstellen:** Zündung aus, Tonhöhe fällt, letzte Zündungen, mechanisches Nachlaufen und Klacken.
- **Anlassen:** Schwungkraftanlasser (Bf 109: Kurbelträgheitsanlasser, Jaulen beim Hochkurbeln), dann Einrücken, erste unregelmäßige Zündungen, Fangen und Hochlaufen.

### 2.3 Umsetzung in Godot 4.7 ohne FMOD/Wwise

| Baustein | Godot-Mittel | Machbar? |
|---|---|---|
| Drehzahl-Layer mit Überblendung | Pro Layer ein `AudioStreamPlayer3D` mit Loop (Ogg, `loop=true`). `volume_db` als Funktion der Drehzahl (Sinus-Überblendung), `pitch_scale = Drehzahl / Bezugsdrehzahl_Layer` | ja (so schon in `aircraft_sound.gd`) |
| Synchron laufende Schichten | `AudioStreamSynchronized` (bis 32 Teilströme, Lautstärke je Teilstrom). **Ohne eigene Tonhöhe je Teilstrom**, daher nur für Schichten mit gleichem Tonhöhenbezug | ja, eingeschränkt |
| Last-Klangfarbe | Bus mit `AudioEffectEQ6/10` oder `AudioEffectHighShelfFilter`, Parameter zur Laufzeit setzen. Zweiter Loop-Satz „Off-Load“ zum Überblenden | ja |
| Innen/Außen | Getrennte Busse `Motor_innen`/`Motor_aussen`. Außenanteile im Cockpit über `AudioEffectLowPassFilter` mit gleitender Grenzfrequenz. Innenschichten als `AudioStreamPlayer` (2D, ohne Positionsfilter) | ja |
| Doppler | `AudioStreamPlayer3D.doppler_tracking = PHYSICS_STEP`, Kamera bzw. Listener mit Doppler-Tracking | ja (schon so) |
| Luftdämpfung | `attenuation_filter_cutoff_hz` / `attenuation_filter_db` je Player (ein fester Tiefpass, nach Entfernung gemischt), ergänzt um eigene Fern-Layer | ja, grob |
| Richtwirkung | `emission_angle_enabled` (Kegel + Filterdämpfung) oder eigene Gewichtung der Schichten nach dem Winkel zwischen Kamera und Flugzeugachse | ja |
| Bodenreflexion (Kammfilter) | `AudioEffectDelay` (kurzes Delay 1–15 ms, Feedback 0, Mix ≈ 0,3) auf einem Fern-Bus, Delay aus der Geometrie (Höhe), zur Laufzeit setzen | ja, einfach |
| Laufzeitverzögerung | Ereignisse (Schüsse, Explosionen) um Entfernung/343 s verzögert auslösen. Für Dauerloops genügt Doppler | ja |
| Ducking | `AudioEffectCompressor` mit `sidechain` auf einen anderen Bus (z. B. Atmo gedrückt durch „Explosion“) | ja |
| Master-Begrenzung | `AudioEffectHardLimiter` auf Master, Ceiling −1 dB | ja |
| Variationen | `AudioStreamRandomizer` (Zufallsauswahl, Tonhöhe ±, Lautstärke ±, keine Wiederholung) | ja |
| Prozedurale Harmonik | **Besser als `AudioStreamGenerator`:** eine perfekt periodische Wellenform vorab in Python rendern (z. B. genau 1 s bei Bezugsdrehzahl mit Ordnungen 0,5/1/3/6/12) und über `pitch_scale` abspielen. Kein GDScript pro Sample. `AudioStreamGenerator` nur für Sonderfälle (Stottermuster), dort mit ≤ 22 kHz und kurzen Puffern | ja |
| Granular | Nur mit eigenem C++/GDExtension-Code sinnvoll | nein (nicht nötig) |

---

## 3. Physik des Klangs

### 3.1 Formeln

- **Kurbelwellenordnung 1:** f₁ = n / 60 (n = Motordrehzahl in 1/min)
- **Zündfrequenz** (Viertakt, z Zylinder, gleichmäßige Zündfolge): f_Z = n / 60 · z / 2
  - V12: f_Z = n / 10, Neunzylinder-Stern: f_Z = n · 0,075, 14-Zyl.-Doppelstern: f_Z = n · 0,1167
- **Halbe Ordnung** (ein vollständiges Arbeitsspiel = 2 Umdrehungen): f_½ = n / 120. Ungleichheiten zwischen den Zylindern erzeugen Linien in diesem Abstand. Deshalb hat ein echter Motor ein dichtes Linienraster mit Schwerpunkt bei f_Z und Vielfachen.
- **Propeller-Blattfrequenz (BPF):** f_B = n · ü / 60 · B (ü = Untersetzung Propeller/Motor, B = Blattzahl). Obertöne bei 2·f_B, 3·f_B usw.
- **Blattspitzengeschwindigkeit:** v_tip = √((π · D · n_prop/60)² + v_Flug²). Ab Mach ≈ 0,8–0,9 wird der Propeller sehr laut und „reißend“. Das ist ein Grund, warum Start- und Notleistung so rau klingen.
- Messungen an Leichtflugzeugen (IOA-Studie): Der **Propeller ist meist die stärkste Quelle**, der Auspuff folgt. Die Summe der ersten drei Propellerharmonischen liegt etwa 6 dB über der der Auspuffharmonischen. Bei geringerer Leistung fällt der Propeller stärker ab als der Auspuff. Im Überflug sind nur die ersten drei Propellerharmonischen deutlich.

### 3.2 Typische Werte (Ende 1930er)

| Motor (Flugzeug) | Bauart | Start/Notleistung | Dauer/Reise* | Untersetzung | Propeller | f_Z bei Start | BPF bei Start |
|---|---|---|---|---|---|---|---|
| **DB 601A** (Bf 109 E, Bf 110 C) | hängender V12, Einspritzung, Lader mit Flüssigkeitskupplung | 1100 PS / 2400/min (1 min) | ≈ 2200–2300/min | 0,645 (1:1,55) | VDM 3-Blatt | 240 Hz | 77 Hz |
| DB 601N/E | V12 | 2600 / 2700/min | – | 0,645 | 3-Blatt | 260 / 270 Hz | 84 / 87 Hz |
| **Merlin II/III** (Spitfire I, Hurricane I) | V12, einstufiger Lader | 880 PS Start, 1030–1310 PS Kampf / 3000/min | ≈ 2600/min | 0,477 | 2-Blatt Holz (früh) → 3-Blatt DH/Rotol | 300 Hz | 48 Hz (2-Bl.) / 72 Hz (3-Bl.) |
| **Hispano-Suiza 12Y** (M.S.406, D.520) | V12 | 835–935 PS / 2400/min | – | 0,67 | 3-Blatt | 240 Hz | 80 Hz |
| **Bristol Mercury** (Gladiator, Blenheim) | 9-Zyl.-Stern | 825 PS / 2750/min | – | 0,5 | 2-Blatt (Gladiator I) / 3-Blatt | 206 Hz | 46 / 69 Hz |
| **BMW 132** (Ju 52, Ar 196) | 9-Zyl.-Stern | 850 PS / 2450/min (1 min) | 2100/min (Dauer) | 0,62 | 3-Blatt | 184 Hz | 76 Hz |

\* Reise- und Leerlaufwerte sind Richtwerte, nicht aus Datenblättern belegt. Leerlauf großer Flugmotoren liegt typisch bei 500–800/min (V12 bei 600/min: f_Z = 60 Hz, BPF Bf 109 = 19 Hz). Prüfwert für Bodenläufe (Magnetprobe) ≈ 1800–2000/min.

**Folgerungen für das Spiel:**
- Ein V12 im Leerlauf „blubbert“ mit 50–80 Hz Zündfrequenz. Bei Vollgas singt er mit 240–300 Hz plus dichten Obertönen. Der Tonhöhenbereich ist **Faktor 3–4 (≈ 2 Oktaven)**. Der bisherige Bereich (Faktor 1,58) ist deutlich zu klein. Die MSFS-Methode (Pitch-Kurve aus der Zündharmonischen, eigene Tonhöhe je Layer) lässt sich direkt übernehmen.
- Die Propeller-Blattfrequenz liegt bei allen Typen im Bereich **45–90 Hz** bei Startleistung. Sie ist der „Wummer“ des Überflugs und gibt dem Cockpit den Druck.
- Die gemessenen Grundton-Abstände der craigsmith-Layer (44–72 Hz) passen weder zu f_Z noch zu f₁ einer bekannten Drehzahl. Deshalb lässt sich der Drehzahlbezug dieser Layer nicht sauber herleiten.
- **Ladergeräusch:** Der Merlin II/III hat einen zahnradgetriebenen Lader. Das Laufrad dreht ein Vielfaches der Kurbelwelle (Größenordnung 8–9 : 1, also rund 25 000/min bei 3000/min). Das typische Singen liegt deshalb im kHz-Bereich und steigt streng mit der Drehzahl. Der DB 601 hat einen **stufenlos über eine Flüssigkeitskupplung** angetriebenen Lader, dessen Ton mit der Höhe gleitet. Genaue Schaufelzahlen haben wir nicht gefunden. Die Frequenz ist daher künstlerisch zu wählen (1,5–4 kHz bei Vollgas, nur innen und nah, leise).

### 3.3 Was prozedural sauber hinzugemischt werden kann

| Schicht | Erzeugung | Kopplung | Pegel (rel. Motor) |
|---|---|---|---|
| **Zünd-Fundament** | Python: perfekt periodischer Loop bei Bezugsdrehzahl n₀ (z. B. 1200/min). Halbe Ordnungen mit Zufallsphase und -amplitude (Zylinderungleichheit), Schwerpunkt f_Z, 2 f_Z, 3 f_Z, leichte Rauschimpulse je Zündung | `pitch_scale = n / n₀` | −10…−6 dB, unter die Aufnahme |
| **Propeller-BPF** | Sinus-Obertonreihe (f_B, 2 f_B, 3 f_B mit 0/−6/−12 dB) plus bandbegrenztes Rauschen, amplitudenmoduliert mit f_B | `pitch_scale = n_prop / n_prop,0`, Pegel ~ Last und Blattspitzen-Mach | innen −6 dB, außen −12 dB, fern dominant |
| **Prop-Wash** | Rauschen 100–800 Hz, AM mit f_B (Tiefe 20–40 %) | Last × (1 − Fahrt/200 km/h) | Bodenbetrieb |
| **Ladergeheul** | 2–3 schmale Sinusse (leicht verstimmt) | ∝ n (Merlin) bzw. ∝ n · Höhenfaktor (DB 601) | −24…−18 dB, nur innen und nah |
| **Fehlzündung/Patschen** | Kurze Rauschimpulse 2–8 ms mit Tiefpass 2–4 kHz, auf dem Zündraster | Ereignisse, Gas weg, Stottern | nach Ohr |
| **Fahrtwind** | Aufnahme (Wind-Loop) + Bandpass, Mitte steigt mit der Fahrt (300 Hz → 1,5 kHz) | IAS, Haube offen +10 dB | bis dominant im Sturz |

Wichtig: Die prozeduralen Schichten bekommen **dieselbe Tonhöhenlogik** wie die Aufnahme-Layer, damit Fundament und Aufnahme nicht gegeneinander schweben. Wenn die Aufnahme-Layer sauber auf ihre gemessene Zündfrequenz gestimmt sind (siehe 6.2), passt beides.

---

## 4. MG, Kanone und Treffer

### 4.1 Waffendaten der Zeit

| Waffe | Kaliber | Kadenz | v₀ | Bemerkung |
|---|---|---|---|---|
| MG 17 (Bf 109) | 7,92 mm | 1200/min | 905 m/s | Rückstoßlader, gurtgespeist |
| Browning .303 Mk II (Spitfire/Hurricane) | 7,7 mm | ≈ 1150/min (Quellen 1000–1200) | ≈ 740 m/s | Flügel, 8 Stück |
| MG FF (Bf 109 E-3/E-4) | 20 mm | 520–540/min | 575–700 m/s | Rückstoßlader (Masseverschluss), Trommel |
| MG 151/20 (später) | 20 mm | ≈ 720/min | 695–810 m/s | Gurt |
| Hispano HS.404 (später) | 20 mm | ≈ 700/min | ≈ 850 m/s | Gasdrucklader |

Folgerungen: Alle Geschosse fliegen **überschallschnell** (> 343 m/s). Das MG FF klingt durch die niedrige Kadenz deutlich als Einzelschlag-Folge („tock-tock-tock“), die MGs als Schnarren. Zwei MG 17 mit leicht unterschiedlicher Kadenz und Phase schweben gegeneinander. Das ist realistisch und verhindert ein Maschinenmuster.

### 4.2 Was ein realistischer Flugzeug-MG-Klang braucht

| Schicht | Inhalt | Quelle/Erzeugung |
|---|---|---|
| **Knall** (Mündungsdruck) | 3–5 ms Druckstoß, breitbandig. Außen nah: viel 1–6 kHz. Am stärksten in Laufrichtung | Outdoor-Gun-Acoustics (Sonniss 2018), Free Firearm Library (CC0), oberste Grains aus Browning (USC) |
| **Mechanik nah** | Verschluss vor/zurück, Gurtglied-Zuführung, Hülsenauswurf. Bei Rumpf-MGs (MG 17 über dem Motor) im Cockpit sehr präsent | Waffen-Foley (Free Firearm Library), Metall-Klicks (USC Metal, Bluezone Metal), Kette/Gurt (craigsmith „jingling metal“) |
| **Struktur/Kabine** | Jeder Schuss regt Rumpf und Flügel an: tiefes „Rattern“ 80–300 Hz, Vibration | Prozedural: tiefpassgefiltertes Signal + Resonanzfilter (Bandpass 120–250 Hz, hohe Güte) |
| **Hülsen/Glieder** | Klirren der fallenden Hülsen (beim Flugzeug aus Schächten, kaum hörbar), am Boden beim Probeschießen deutlich | „Casing 50BMG Dirt“ (Watson Wu, Sonniss 2018) |
| **Schwanz** | Hall bzw. Echo vom Gelände, beim Flugzeug kurz. Bodenreflexion nur in niedriger Höhe | Outdoor-Gun-Acoustics (50 m hinter Waffe, Wald/Tal) |
| **Abstand/Perspektive** | Außen fern: Mündungsknall verzögert, tief, „Knattern“. Innen: Knall gedämpft, Mechanik und Struktur laut | Busse und Filter |

Umsetzung: **Einzelschüsse** (6–12 Varianten je Schicht) statt fertiger Salven. Sequenzer im Spiel mit Kadenz ± 2 % Zufall pro Schuss und Zufallsauswahl (`AudioStreamRandomizer`), dazu ein Salvenende („Tail“) beim Loslassen. Wenn ein Loop sein muss: mindestens 4–6 s und aus ≥ 30 verschiedenen Grains.

### 4.3 Überschallknall, Vorbeizischen, Leuchtspur

- Überschallgeschosse erzeugen einen **Machkegel** (N-Welle). Zuerst kommt der scharfe **Knall** (< 0,2 ms Anstieg; „wie ein Peitschenknall“), danach erst der Mündungsknall der Waffe. Bei einer Messung mit 832 m/s kam die Bodenreflexion 2,2 ms nach dem Knall und der Mündungsknall 4,4 ms danach (Maher, Montana State). Der Kegelwinkel beträgt arcsin(1/M), z. B. ≈ 23° bei Mach 2,5.
- Ein **Zischen bzw. Pfeifen** („whiz“) hören nur **langsamere oder schon abgebremste** Geschosse (Unterschall) oder man hört es im Nachlauf. Ein Spiel trennt das: Knall nur bei v > c und nahem Vorbeiflug, Zischen in größerem Radius (PUBG-Prinzip: Wer beides hört, war sehr nah dran).
- **Leuchtspur** klingt nicht anders, ist aber sichtbar. Wichtig ist hier die richtige Reihenfolge: zuerst sichtbar, dann Knall, dann Mündungsknall (entfernungsabhängig).
- Im Cockpit bei 400–500 km/h Fahrtwind sind vorbeifliegende Geschosse kaum hörbar. Spiele überhöhen das bewusst (Arma: Knall nach Kaliber und Abstand variieren).

### 4.4 Treffer nach Material

| Material | Klangcharakter | Aufbau |
|---|---|---|
| **Blech (Alu-Haut 0,8–1,5 mm)** | Heller, kurzer „Tink/Pank“ mit metallischem Nachklingen (1–4 kHz), dazu Durchschlag (Reißen) | Metallschlag (USC Shooting Gallery / Bluezone Metal) + kurzes Blechscheppern + Rauschimpuls; Tonhöhe zufällig ±3 Halbtöne |
| **Stoffbespannung (Leinen, gespannt, lackiert)** | Trocken, dumpf, „Puff/Plopp“ mit leichtem Trommelfell-Charakter (200–800 Hz), kein Nachklingen | Schlag auf gespannte Membran (Trommel/Karton-Foley), Papier- und Stoffriss, Tiefpass 3 kHz |
| **Holm/Spant (Stahl/Duralumin, massiv)** | Tiefer, harter „Klonk“ mit Resonanz 300–800 Hz, kürzer und schwerer als Blech | Schwerer Metallschlag (USC „metal thump“) + Tonhöhe −5 Halbtöne |
| **Holz (Sperrholz bei Jägern der Zeit selten)** | Trockenes „Tock“, Splittern | Holzschlag + Splitter-Foley |
| **Panzerung (Kopf- und Rückenpanzer 8 mm)** | Lauter, sehr heller Schlag, Querschläger-Sirren | Metallschlag + Querschläger (USC Ricochets), Pegel +6 dB |
| **Glas (Panzerglas/Plexiglas der Haube)** | Panzerglas: dumpfer Schlag + Knistern (Risse). Plexiglas: Knacken, Splittern ohne Klirren | Glas-Knacken/Eis-Knacken-Foley (Gamemaster „bullet_impact_ice“), kein Flaschenklirren |
| **Motor/Kühler** | Metallschlag + Zischen (Kühlwasser/Dampf) als Folgegeräusch | Treffer + Dampfzischen-Loop |
| **Tank** | Dumpfer Schlag + „Gluck“, bei Brand Fauchen | Treffer + Feuer-Anlauf |

Perspektive: Im eigenen Flugzeug kommen Treffer **innen** an. Hier kommt der Körperschall dazu: tiefer Schlag 60–200 Hz und Rasseln. Diesen Teil kann man prozedural als kurzes tiefes Rauschen mit Resonanz unter jeden Treffer legen. Treffer am Gegner hört man in der Regel nicht. Spiele geben trotzdem ein dezentes Treffer-Feedback (IL-2-Forum: oft „zu laut“ kritisiert → maßvoll bleiben).

---

## 5. Bodenbetrieb und Atmosphäre (Grasflugplatz um 1938)

| Element | Klangbild | Quelle |
|---|---|---|
| **Grundatmo** | Wiese, Lerchen, Insekten, ferne Rufe, Wind im Gras. Keine modernen Geräusche (Autobahn, Jets) | klankbeeld (vorhanden), „Ivo Vicic – Bora wind“ (Wind im Gras, Sonniss 2018) |
| **Tankwagen** | Lkw-Leerlauf (Ottomotor, 4–6 Zyl., 1930er), Pumpe (Zahnrad- oder Kolbenpumpe, motorgetrieben über Nebenabtrieb oder per Hand), Schlauch, Einfüllstutzen, Gluckern | Volvo PV4 1929, M5 High Speed Tractor, M16 Halftrack (Sonniss 2018). Model A Ford Truck 1929 (Freesound CC0). Pumpe: klankbeeld Hydraulikpumpe (CC BY) für den Rhythmus + USC-Metall |
| **Handpumpe / Flügelpumpe** | Rhythmisches Quietschen und Klacken (≈ 1 Hub/s), Flüssigkeitsrauschen | Aus Kurbel/Hebel-Foley (USC „metallic crank“) + Wasser-Gluckern bauen |
| **Munitionswagen/Kisten** | Holzkisten (1930er: Holz mit Metallbeschlägen), Gurte klirren, Wagenräder auf Gras | USC Metal (vorhanden), Holzkisten-Foley **selbst aufnehmen** |
| **Werkzeug** | Schraubenschlüssel, Hammer auf Blech, Motorhaube-Schnellverschlüsse (Dzus), Haubenblech | USC Metal, Sonniss „West Wolf – Carpenter's Tools“, Bluezone Metal |
| **Stimmen/Rufe** | Deutsche Kommandorufe („Frei!“, „Kontakt!“, „Bremsklötze weg!“, „Anlasser!“), Mechaniker-Gemurmel | **Selbst aufnehmen**, das ist der einzige Weg zu passenden deutschen Rufen der Zeit. Draußen, Handy-Recorder genügt, 2–3 Sprecher, je Ruf 5 Varianten. Walla aus Sonniss 2018 nur als ferner Teppich |
| **Anlassen Bf 109** | Schwungkraftanlasser hochkurbeln (Jaulen steigt), Einrücken (Klonk), Motor fängt | Bf 109 G-4 „startup“ (Sonniss 2018) enthält den echten Ablauf |
| **Funk** | Damals AM-Kurzwelle (FuG 7: 2,5–7,5 MHz, ≈ 7 W, ≈ 50 km Reichweite), Kohlemikrofon, Kehlkopfmikrofon. Band etwa **300–3000 Hz**, starkes Rauschen, Prasseln, Schwund (Fading), Übersteuerung | Godot-Bus „Funk“: HighPass 300 Hz + LowPass 3000 Hz + `AudioEffectDistortion` (leicht) + Compressor + Rausch-Loop (eigener Bus). Fading als langsame Pegel-LFO |
| **Alarm** | Handsirene, Glocke (vorhanden, gut) | vorhanden |

---

## 6. Bessere Quellen

### 6.1 Lizenzen in Kürze

| Lizenz | Kommerziell im Spiel | Nennung | Bemerkung |
|---|---|---|---|
| Sonniss GDC Bundle License | ja | nein | Kein Weiterverkauf und keine Weitergabe als Rohklang. **Verboten ist auch die Nutzung zum Training von KI/ML.** |
| CC0 | ja | nein | – |
| CC BY 3.0/4.0 | ja | ja (Abspann) | – |
| CC BY-NC, Sampling+ | **nein** | – | Nur zum Vergleichshören, nie ins Spiel |
| **BBC RemArc** | **nein** | – | Nur privat, Bildung, Forschung. Nach Aussage der BBC soll die freie Nutzung „kein Geld einbringen“. Für ein verkauftes Steam-Spiel **nicht nutzbar**. Kommerzielle BBC-Lizenzen gibt es kostenpflichtig (z. B. über Sound Ideas). |
| USC/craigsmith „CC0“ | ja (Restrisiko, siehe `sound_quellen_recherche.md`) | nein | Nur noch als **Charakterschicht**, nicht als Kernklang |

### 6.2 Sonniss GDC Bundles

**Übersicht der Jahrgänge** (Download heute über https://gdc.sonniss.com/; ältere Seiten wie https://sonniss.com/gameaudiogdc18/ verweisen dorthin bzw. auf das Archiv. Laut Sonniss sind alle Jahrgänge 2015–2024 weiter frei erhältlich.)

| Jahr | Größe | Dateien | Für uns relevant (geprüft) |
|---|---|---|---|
| 2015 | ≈ 10 GB | – | Inhaltsliste nicht online geprüft |
| 2016 | 14,8 GB | – | nicht geprüft (Synth, Feldaufnahmen, Game-SFX) |
| 2017 | 14,8 GB (ZIP) | 830 | nicht geprüft (u. a. Sci-Fi-Waffen) |
| **2018** | **31,5 GB** | 987 | **ja, Hauptquelle** (Dateiliste vollständig geprüft, siehe unten) |
| 2019 | 26 GB | 1127 | nicht geprüft (50 Labels; Feldaufnahmen, Foley) |
| 2020 | ≈ 50 GB | 1466 | nicht geprüft (u. a. Auto-Innen/-Motoren) |
| 2021–2023 | 44 GB (2023 inkl. 2021/22) | > 850 | nicht geprüft |
| 2024 | 27,5 GB | > 600 | „verschiedene Waffenklänge“, Automotoren, Werkzeug, Schritte |
| 2026 | 7,5 GB | 347 | keine Flugzeuge oder Waffen; Motorräder, Bremsen eines Mustang (Auto) |

**Tipp für die nicht geprüften Jahrgänge:** Nur die `.torrent`-Datei laden (wenige hundert KB) und in qBittorrent öffnen. Vor dem Start zeigt das Programm den ganzen Dateibaum. Dort mit dem Filterfeld nach `plane`, `prop`, `aircraft`, `gun`, `rifle`, `bullet`, `ricochet`, `shell`, `casing`, `truck`, `engine`, `wind`, `crowd`, `walla`, `radio`, `pump`, `metal` suchen und nur Treffer anhaken. So entsteht ohne Download eine Inhaltsliste.

**GDC 2018 – geprüfter Inhalt** (Torrent: https://sonniss.com/GameAudioGDCPart4.torrent, Seite https://sonniss.com/gameaudiogdc18/). Wichtig: Jede Pole-Position-Bibliothek ist im Bundle nur mit **drei Beispieldateien** vertreten. Die Vollversionen sind kostenpflichtig (siehe 6.6).

| Ordner | Dateien (Größe) | Nutzen für Flugkern |
|---|---|---|
| **Pole Position – Messerschmitt Bf109 G4** | `Me_109_t2_ext_stationary_startup_idle_steady_rpms_shutdown_pointing_exhaust_K6.L.wav` + `.R.wav` (je 47,3 MB), `Me_109_t7_foley_power_lever_DPA4017.wav` (1,3 MB) | **Kernquelle V12 außen.** DB 605A (hängender V12 wie DB 601, gleiche Zündordnung). Anlassen mit Schwungkraftanlasser, Leerlauf, **konstante Drehzahlstufen**, Abstellen. Mikrofon auf den Auspuff gerichtet, Stereo, ≈ 5,5 min bei 48 kHz/24 bit. Gashebel-Foley fürs Cockpit |
| **Pole Position – Supermarine Spitfire Mk XIV** | `Spitfire_Mk_XIV_t1_onbrd_stationary_startup_steady_rpms_cockpit_DPA4061.L/.R.wav` (je 129,2 MB), `..._t10_ext_landing_passby_mid_runway_following_plane_CSS5.wav` (49,2 MB) | **Kernquelle Cockpit innen** (Griffon V12, 5-Blatt). Konstante Drehzahlstufen aus der Kabine; Vorbeiflug bei der Landung |
| **Pole Position – North American P-51D Mustang** | `P-51D_t2_ext_startup_ramps_shutdown_distant_behind_RSM191.L/.R.wav` (je 43,8 MB), `P-51D_t7_foley_buttons_switches_canopy_dashboard.wav` (15,4 MB) | **Fernperspektive** (Merlin, hinter dem Flugzeug, entfernt), Hochlauf-Rampen; Cockpit-Foley: Schalter, Haube |
| **Pole Position – Curtiss C-46 Commando** | `C-46_t2_onbrd_startup_idle_steady_rpms_ramps_throttle_movements_shutdown_on_wood_compartment_far_back_PZM.wav` (159,9 MB) | **Sternmotor** (R-2800) innen, konstante Drehzahlen + Rampen. Basis für Sternmotor-Kabine |
| Pole Position – Fokker Dr. 1 1917 | `fokker_dr1_t2_ext_fast_fly_bys_XY_RSM191.wav` (86,1 MB), `..._t5_onbrd_taxi_in_front_of_pilot_MKH8020.wav` (25,0 MB), `..._t16_onbrd_spin_prop_front_under_engine_PZM.wav` (6,0 MB) | **Schnelle Vorbeiflüge** (Doppler-Referenz, Fern-Layer), Propeller-Durchdrehen von Hand (Anlassen!), Rollen |
| **Pole Position – The Outdoor Gun Acoustics Library** | `AK47_big_open_area_2m_above_behind_gun_RSM191_M.wav` (9,8 MB), `AK5_valley_field_forest_50m_behind_gun_off_axis_behind_buildings_M10.wav` (39,2 MB), `MP5_forest_road_10m_behind_gun_pointing_at_forest_off_axis_MKH8060.wav` (5,1 MB) | Moderne Waffen, aber **Knall + Außenhall** in Freifeld/Wald/Tal: Transienten- und Schwanzschicht |
| Pole Position – The Indoor Gun Acoustics Library | 3 Dateien (57 MB) | nicht nötig (Innenräume) |
| **Pole Position – The Burning House Library** | `Burning_House_t2_Fire_high_intensity_...RE50_1.wav` (41,2 MB), `..._t4_Fire_low_intensity_with_crackling_MKH8060.wav` (25,9 MB) | Wrackbrand, sauber und modern (ersetzt USC-Feuer) |
| **Pole Position – Volvo PV4 1929** | `volvo_pv4_t2_ext_slow_by_twice_ORTF_MKH8040.wav` (104,5 MB), `..._t3_onbrd_start_slow_drive_stop_interior_DPA4021.wav` (55,6 MB), `..._t22_var_sfx_door_close_hard_AMBEO_2.wav` (0,5 MB) | **Fahrzeug der Epoche** (Seitenventil-Vierzylinder 1929): Tankwagen bzw. Kübel-artiges Fahrzeug, Vorbeifahrt außen |
| Pole Position – M5 High Speed Tractor | 3 Dateien (68 MB): Leerlauf, Fahrt, Türen | WWII-Zugmaschine: schwerer Tankwagen bzw. Schlepper |
| Pole Position – M16 Halftrack | 3 Dateien (126 MB) | WWII-Lkw-Motor (White 160AX), Fahrt mit Rampen |
| Pole Position – Stuart M5A1 Light Tank | `stuart_m5a1_t16_ext_engine_dies_attempt_to_start_MKH60.wav` (13,4 MB) | **Motor stirbt + Startversuche**: Vorlage für Stottern, Abwürgen, „springt nicht an“ |
| Battle Rifles & Pistols (Watson Wu) | `Casing 50BMG Dirt.wav` (13,8 MB) | Hülsen fallen auf Boden (Probeschießen, Munitionsdepot) |
| Gamemaster Audio – Guns, Bullets and Explosions | u. a. `bullet_flyby_fast_06.wav`, `bullet_impact_ice_06.wav`, `explosion_large_07.wav` | Vorbeizischen, Glas/Eis-Treffer |
| Soundrangers – Wind | `wind_blustery_08_loop.wav`, `wind_desert_01_60_loop.wav`, `wind_harsh_mountain_02_30_loop.wav`, `wind_tornado_with_destruction_01.wav` (zus. 79 MB) | **Fahrtwind** (fertige Loops) |
| Ivo Vicic – Bora wind | `38 Wind_hurricane_wires_whistle.wav` (119 MB), `03 Wind_grass_ strong_hurricane blast 3.wav` (44 MB) | Pfeifen an Spanndrähten/Antenne; Wind im Gras |
| Bluezone Corporation – Metal Sound Effects / Metal Debris | je 4 Dateien (≈ 4 MB) | Treffer Blech, Trümmer |
| West Wolf – Carpenter's Tools | 4 Dateien (223 MB) | optional: Werkstatt |

### 6.3 Freesound (Konto vorhanden)

Ergebnis der Recherche: **Gute Warbird-Aufnahmen auf Freesound stehen fast alle unter NC-Lizenz** (z. B. Fight2FlyPhoto „Bf 109 Startup and Taxiing“ 242179 mit echtem DB 601 auf Bf 109 E-3, CC BY-NC 3.0). Kommerziell nutzbar und brauchbar sind nur wenige:

| Datei | Lizenz | Inhalt | Verwendung |
|---|---|---|---|
| https://freesound.org/s/43807 („WW2AirplaneFlyover“, daveincamas) | CC BY 4.0 | T-6 Texan (Sternmotor R-1340), 2 Überflüge, 2:24 | Sternmotor außen/fern |
| https://freesound.org/s/434671 („Hurricane and Spitfire dog fighting“, jimsim) | CC BY 4.0 | Merlin im Kurvenkampf, 8:17, Airshow-Publikum | Doppler- und Fern-Referenz, Ausschnitte ohne Publikum |
| https://freesound.org/s/143560 („P-47 Flyby“, Fight2FlyPhoto) | CC BY 3.0 | R-2800 Vorbeiflug | Sternmotor-Überflug |
| https://freesound.org/s/142897 („Spitfire and B-17 Taxi“, Fight2FlyPhoto) | CC BY 3.0 | Merlin + Cyclone beim Rollen | Rollen, Bodenbetrieb |
| https://freesound.org/s/251971 („Propeller Plane“, clif_creates) | CC0 | Moderner Propeller-Überflug, 24 bit, 0:30 | Fern-Überflug-Unterschicht (Luft, Reflexion) |
| https://freesound.org/s/107039 („Pegasus shifting“, Cameron Johnson) | CC0 | Ford Model A Lkw 1929, Gangwechsel | Tankwagen anfahren |
| https://freesound.org/s/438659 („G40-11 Car Engine Sputtering“, craigsmith) | CC0 | Lkw-Motor stottert, 1:21, 24 bit | Stottern-Rohmaterial |
| https://freesound.org/s/205901 („Machine gun firing (blanks, studio)“, Cymeon) | CC0 | MG-Platzpatronen, 0:38, 24 bit | Mechanik-Schicht (Achtung: Lüfter im Hintergrund) |
| https://freesound.org/s/348051 („industrial hydraulic pump LONG“, klankbeeld) | CC BY 4.0 | Kolbenpumpe, 96 kHz, 10 min | Pumpenrhythmus Tankwagen |
| https://freesound.org/people/Fight2FlyPhoto/sounds/242179 | **CC BY-NC** | Bf 109 E-3, DB 601, Anlassen + Rollen, 8:41 | **Nur Vergleichshören (A/B), nie ins Spiel** |

Nicht empfohlen (geprüft): 89724 (Lister-Diesel, unpassend), 322178 (F-16), 395419 (F/A-18), 83325 (DC-3, NC), 84741 (NC), 32747 (NC, MP3), 437525 (NC), 423106 (Fleisch-/Sand-Treffer, modern).

### 6.4 archive.org

- **USC/Red/Gold/SSE komplett:** https://archive.org/details/sound-effect-libraries-red-gold-sunset-editorial (CC0, ≈ 23,1 GB in 3 ZIPs: Gold 11,2 GB, Red 7,7 GB, SSE 4,2 GB). Wir haben die relevanten craigsmith-Packs schon, ein Komplett-Download lohnt nicht. Einzelne Kategorien gibt es als kleine Items (z. B. https://archive.org/details/SSE_Library_FIRE, https://archive.org/details/Red_Library_Explosions). Rechts unter „Download Options“ → „WAVE“ oder „FLAC“ als Einzeldatei bzw. ZIP. `SSE_Library_WEAPONS` enthält **keine** Schusswaffen (nur Pfeile, Schwerter, Peitschen).

### 6.5 OpenGameArt

- **The Free Firearm Sound Library**: https://opengameart.org/content/the-free-firearm-sound-library. CC0, „Prepared SFX Library.7z“ 194 MB. Moderne Schusswaffen mit Mechanik-Aufnahmen (Repetier- und Pumpvorgänge). Verwendung: Mechanik- und Transientenschicht für MG und Kanone, nicht als Kernklang.
- Schritte auf Gras (Fantozzi, CC0) siehe `sound_quellen_recherche.md`.

### 6.6 Kostenpflichtige Option (nur falls Budget)

Pole Position verkauft die Vollversionen (https://pole.se/shop/aircraft-sound-effects/, auch bei Sonniss):

| Bibliothek | Inhalt | Preis |
|---|---|---|
| Bf 109 G4 | 122 Dateien, 7,46 GB, 48 kHz/24 bit, 25 bzw. 23 Kanäle: zwei Bodenläufe (Anlassen, Leerlauf, Drehzahlstufen, Abstellen), Flugsession (Rollen, Start, Vorbeiflüge), Cockpit-Foley | 449 USD |
| Spitfire Mk IX | – | 449 USD |
| Bristol Blenheim Mk I 1934 | Sternmotor Mercury, epochengenau | 449 USD |
| Tiger Moth DH 82 | – | 119 USD |

Damit hätten wir alle Perspektiven eines echten DB-Motors. Für den Anfang reicht das GDC-Beispiel.

---

## 7. Ausarbeitungsplan

### 7.1 Zielbild je Klang

| Klang | Hauptquelle | Ergänzung | USC nur als … |
|---|---|---|---|
| V12 außen nah (eigenes Flugzeug, Verfolgerkamera) | Bf 109 G4 `t2_ext…pointing_exhaust` (Stufen schneiden) | Prozedurales Zünd-Fundament + Propeller-BPF | – |
| V12 innen (Cockpit) | Spitfire XIV `t1_onbrd…cockpit` (Stufen schneiden) | Propeller-BPF (innen lauter), Struktur-Rasseln, Ladergeheul, Fahrtwind | – |
| V12 fern / Überflug | P-51D `t2_ext…distant_behind`, Fokker-Flybys, Freesound 434671 | Bodenreflexion (Delay), Luftdämpfung | Charakter (leise, unter −15 dB) |
| Sternmotor innen | C-46 `t2_onbrd…` | Propeller-BPF | – |
| Sternmotor außen/fern | Freesound 43807 (T-6), 143560 (P-47) | Zünd-Fundament (9-Zyl.) | – |
| Anlassen Bf 109 | Bf 109 G4 Anfang `t2` (Schwungkraftanlasser + Fangen) | Fokker „spin prop“ für Propeller-Durchdrehen | – |
| Abstellen | Bf 109 G4 Ende `t2` | – | – |
| Stottern/Tank leer | Prozedural (Zündausfall auf dem Zündraster) auf den Motor-Layern | Stuart „engine dies“, craigsmith 438659 | – |
| MG 17 / Browning | Einzelschuss-Grains: Knall (Outdoor Gun Acoustics, Free Firearm), Mechanik (Free Firearm, Cymeon 205901), Struktur (prozedural) | Schwanz (Outdoor Gun 50 m) | Browning-Grains als „Epochenfarbe“ −6 dB |
| MG FF 20 mm | Wie oben, langsamer, schwerer (Tonhöhe −3 bis −5 Halbtöne, mehr Bass, längerer Schwanz) | – | – |
| Treffer | Material-Sets (4.4): Bluezone Metal, Gamemaster (Glas/Eis), USC Metal/Shooting Gallery | Prozeduraler Körperschall innen | Ja (Metall) |
| Vorbeizischen/Knall | Gamemaster `bullet_flyby_fast_*`, USC Whiz | Knall = kurzer N-Wellen-Impuls (prozedural, 0,2–0,5 ms) | Ja |
| Explosion/Absturz | USC (bewährt) | Burning House, Bluezone Metal Debris | Ja |
| Feuer | Burning House | – | – |
| Tankwagen | Volvo PV4 1929 / M5 Tractor | Model A (107039), Pumpe (348051), Metall | – |
| Fahrtwind | Soundrangers Wind | Bora „wires whistle“ (Pfeifen) | – |
| Atmo | klankbeeld (vorhanden) | Bora „grass“, eigene Rufe | – |
| Funk | eigene Sprachaufnahmen | Bus-Effekte + Rauschen | – |

### 7.2 Schnitt der Motor-Layer (neues Skript, gleiche Pipeline)

1. **Drehzahlstufen finden:** Den Grundton-Verlauf der Bf-109-Datei mit 0,5-s-Rahmen verfolgen (Autokorrelation des Spektrums oder Harmonic-Product-Spectrum, Suchbereich f_Z = 50–300 Hz). Plateaus = Abschnitte mit < 1 % Streuung über ≥ 8 s. Jede Stufe bekommt ihre **gemessene Drehzahl** n = f_Z · 10 (V12). Ziel: 6–9 Stufen zwischen Leerlauf und Vollgas.
2. **Tonhöhe glätten:** Innerhalb eines Plateaus die Rest-Drift mit zeitvariablem Resampling auf die Mittelfrequenz ziehen (Ableitung aus der f₀-Kurve, Korrektur < 30 Cent).
3. **Loops:** **8–15 s** lang statt 4–6 s. Schnittpunkt an der besten Korrelation über ganze Arbeitsspiele (Länge = k · 120/n s), Überblendung 0,3–0,5 s gleicher Amplitude. Pegelhüllkurve vorher mit sehr langsamer Normalisierung (Fenster 2 s) begradigen, damit kein Pumpen entsteht.
4. **Stereo:** Die Bf-109-L/R-Spuren als Stereo behalten (Außen nah). Für 3D-Quellen auf Mono summieren, aber die Breite für die Verfolgerkamera als eigene 2D-Variante behalten.
5. **Gleiche Stufen für innen (Spitfire XIV) und fern (P-51D)** schneiden. Wo Stufen fehlen, mit benachbarten Stufen pitchen (< 300 Cent).
6. **Pitch-Kurve je Layer** nach MSFS: Layer-Bezug = gemessene Drehzahl. Im Spiel `pitch_scale = n_Spiel / n_Layer`, Überblendung zwischen den zwei nächsten Layern.
7. **Last-Satz:** Aus derselben Aufnahme die Abschnitte mit Gasstößen (Hochlauf, „ramps“) als **On-Load** nutzen. **Off-Load** (Gas weg) aus den Abfall-Rampen schneiden, sonst per EQ ableiten (Höhenregal −6 dB ab 1,5 kHz, Pegel −4 dB) plus Patsch-Schicht.

### 7.3 Restauration (für USC- und Airshow-Material)

In dieser Umgebung war PyPI nicht erreichbar, `noisereduce` ließ sich nicht installieren. Auf dem Rechner des PO geht es vermutlich (`pip install noisereduce`). Für das Build-Skript wird ohnehin eine eigene Lösung mit scipy empfohlen, die ohne Zusatzpaket läuft:

1. **Brumm adaptiv:** Brummgrundton pro Datei messen (Feinsuche 59,5–60,5 Hz bzw. 49,5–50,5 Hz, FFT mit ≥ 2 s Fenster). Dann einen Kammfilter mit Kerben auf **allen** Vielfachen bis 1 kHz (nicht nur 4) setzen, Q ≈ 30–60. Alternativ: Brumm als Summe von Sinussen schätzen (kleinste Quadrate) und abziehen; das schont den Motor, der dieselben Frequenzen streift.
2. **Rauschminderung:** Wiener-Filter bzw. Entscheidungs-gelenkter Ansatz (Ephraim-Malah-Typ) statt harter Subtraktion: Rauschprofil aus einer Pause derselben Datei. Verstärkung G = max(1 − α·N/|X|², G_min) mit α = 1,5–2 und G_min = 0,1–0,2 (−14 bis −20 dB). Zeitliche und spektrale Glättung von G (3×5 Median) gegen Musical Noise. STFT 2048/512.
3. **Klicks und Knackser:** Ausreißer im Hochpass-Residuum (> 6σ) suchen und per AR-Interpolation (lineare Prädiktion über 2–5 ms) ersetzen.
4. **Spektrale Reparatur:** Für schmale Störlinien (Pfeifen, Kamera-Motor) Zeit-Frequenz-Maske und Inpainting aus Nachbarbins.
5. **Kein künstliches Aufhellen** als Hauptmittel. Bandbreitenerweiterung (Exciter) höchstens dezent auf USC-Charakterschichten. Die Höhen kommen aus den modernen Aufnahmen.
6. **Prüfen:** Nach jedem Schritt HNR, Brumm-Spitzen und Musical-Noise-Index (Anteil isolierter Spektralspitzen in Pausen) messen.

### 7.4 Layer-Aufbau je Perspektive (Vorschlag für das Manifest)

```
flugzeug.v12_db601
  aussen_nah:  auspuff[on/off × 6–9 Stufen], propeller(prozedural), fundament(prozedural), patschen(Ereignis)
  innen:       kabine[6–9 Stufen], propeller(prozedural, +6 dB), struktur(Rasseln, last-/schadensabhängig),
               lader(prozedural), fahrtwind(IAS), mg_mechanik
  fern:        fern[3–4 Stufen], propeller(prozedural, dominant), bodenreflexion(Delay), luftdaempfung(LPF)
  ereignisse:  anlassen, fangen, abstellen, stottern(prozedural), fehlzuendung[6], tank_leer
```

Gewichtung außen nach Winkel θ zwischen Kamera und Flugzeug-Längsachse: Propeller × (0,5 + 0,5 · |sin θ| + 0,3 · cos θ von vorn), Auspuff × (0,6 + 0,4 · |sin θ|).

### 7.5 Lautheitsziele

Mess- und Normalisierungsstandard: ITU-R BS.1770 (LUFS, True Peak). Vorgabe für das **Gesamtspiel** (PC) in Anlehnung an Sony/IESD: Konsole −24 LUFS ±2, Mobil −16/−18 LUFS, True Peak ≤ −1 dBTP. Für ein PC-Spiel empfehle ich **−20 LUFS ±2 integriert über 30 min Spielszene**, True Peak ≤ −1 dBTP, LRA ≤ 20 LU.

**Asset-Normalisierung** (im Build-Skript, statt Anpassung an die prozeduralen Vorgänger):

| Kategorie | Messung | Ziel | Spitze |
|---|---|---|---|
| Motor-Loops (alle Stufen) | integriert | −20 LUFS, **Stufe für Stufe gleich**; die Lautheit nach Drehzahl/Last regelt das Spiel (Leerlauf → Vollgas außen +10…+14 dB) | −1 dBTP |
| Propeller/Fundament prozedural | integriert | −24 LUFS | – |
| MG-/Kanonen-Einzelschuss | momentan max (400 ms) | −12 LUFS-M | −1 dBTP |
| Treffer | momentan max | −16 LUFS-M | −1 dBTP |
| Explosion nah | momentan max | **−8 LUFS-M** (lauteste Kategorie) | −1 dBTP |
| Fahrtwind | integriert | −22 LUFS | – |
| Atmo | integriert | −30 LUFS | – |
| Bodenfahrzeuge | integriert | −22 LUFS | – |
| Foley/Werkzeug | momentan max | −20 LUFS-M | – |
| Funk (Sprache) | integriert (Sprache) | −20 LUFS | – |
| UI | momentan max | −22 LUFS-M | – |

Ergebnis: Eine nahe Explosion liegt dann klar über dem eigenen Motor, statt 12 LU darunter.

### 7.6 Mischung in Godot

```
Master  [HardLimiter Ceiling −1 dB, Release 100 ms]
├─ Welt                      [Compressor sanft 2:1, Thr −12 dB, Attack 20 ms, Release 250 ms]
│  ├─ Motor_eigen_innen      [EQ, Kompressor Sidechain ← Waffen_eigen (−3 dB Ducking)]
│  ├─ Motor_eigen_aussen     [LowPass gleitend (Haube/Cockpit-Übergang)]
│  ├─ Motor_fremd            [Delay (Bodenreflexion), LowPass je Entfernung]
│  ├─ Waffen_eigen           [EQ; im Cockpit LowPass 3–4 kHz nur auf Knall-Anteil]
│  ├─ Waffen_fremd
│  ├─ Treffer
│  ├─ Explosion              [ist Sidechain-Quelle]
│  └─ Boden (Fahrzeuge, Foley)
├─ Umgebung (Wind, Atmo)     [Compressor Sidechain ← Explosion, Ratio 4:1, −6 dB]
├─ Funk                      [HighPass 300, LowPass 3000, Distortion leicht, Compressor 4:1]
└─ UI
```

- Ducking à la War Thunder: Explosionen und eigene Waffen drücken Atmo, Wind und den eigenen Motor kurz um 3–6 dB (Attack 5 ms, Release 300–600 ms).
- Cockpit-Umschaltung: Busse überblenden (0,2 s), keine harten Filterwechsel.
- Polyphonie begrenzen: Motoren fremd max. 6 Stimmen (nächste zuerst), Treffer max. 8, Schüsse fremd max. 12.

### 7.7 Abnahmekriterien

**Messbar (Skript, je Build im Manifest):**

| Kriterium | Schwelle |
|---|---|
| Netzbrumm-Spitzen 50/60 Hz und Vielfache bis 1 kHz | ≤ +3 dB über Nachbarbins |
| HNR Motor-Layer (Aufnahme) | ≥ +3 dB (heute −6 bis −14) |
| Zentroid steigt mit der Stufe | streng monoton; Vollgas außen ≥ 1,6 × Leerlauf |
| Pegelunterschied Leerlauf → Vollgas (im Spiel, außen nah) | 10–14 dB |
| Anteil > 5 kHz Motor außen nah (Vollgas) | ≥ −25 dB |
| Loop-Naht | Pegelsprung ≤ 0,5 dB, Sprung ≤ 0,3 (Skript-Maß), keine hörbare Wiederholung < 8 s |
| Tonhöhenkorrektur je Layer im Spielbereich | ≤ ±300 Cent |
| Grundton-Streuung im Layer | ≤ 1 % |
| Lautheit je Kategorie | Ziel ±1 LU (7.5) |
| MG | ≥ 8 Varianten je Schicht, keine identische Folge innerhalb 2 s, Kadenz ±2 % |
| Gesamtmix (30-min-Mitschnitt) | −20 LUFS ±2, ≤ −1 dBTP |

**Hörtests (A/B):**
1. Für jede Kategorie Hörprobe alt vs. neu, gleiche Lautheit (±0,5 LU), zufällige Reihenfolge, blind (Dateien A/B ohne Namen). Mindestens 3 Hörer (PO + 2 Tester), Kopfhörer **und** Lautsprecher. Abnahme: ≥ 2 von 3 bevorzugen neu.
2. Referenzvergleich (nur hören, nicht verwenden): Fight2FlyPhoto Bf 109 E-3 (NC), Airshow-Videos. Frage: „Klingt der Motor nach demselben Flugzeugtyp?“
3. Szenario-Proben (wie bisher 01–09, erweitert): Anlassen → Leerlauf → Magnetprobe → Vollgas → Gas weg (Off-Load-Patschen); Überflug tief (Kammfilter) und hoch; Cockpit-Rundumflug mit Sturz (Fahrtwind steigt); MG 2 s innen/außen/fern; Treffer pro Material; Tankwagen-Ablauf; Funkspruch.
4. 10 Minuten am Stück im Spiel spielen: Keine Loop-Wiederholung darf auffallen, nichts darf nerven (Ermüdungstest).

### 7.8 Reihenfolge (Vorschlag)

1. PO lädt die Liste unten (≈ 1,6 GB Sonniss-Auswahl + Kleinkram).
2. Motor V12: Stufen aus der Bf 109 außen schneiden und messen, Cockpit aus der Spitfire, fern aus der P-51. Prozedurales Fundament und Propeller als periodische Loops. Hörprobe 01/02 neu → A/B.
3. Last-Satz (on/off), Ereignisse (Anlassen, Abstellen, Stottern).
4. MG/Kanone als Einzelschuss-Schichten + Sequenzer-Vorgaben für den Einbau-Agenten.
5. Treffer-Materialsets, Vorbeiflug/Knall.
6. Boden: Tankwagen, Pumpe, Rufe (Sprachaufnahme mit dem PO).
7. Bus-Struktur und Lautheit, Gesamtmix-Messung.

---

## 8. Download-Liste für den Product Owner

Basis: `C:\Users\Daniel\Desktop\fliegi\sounds\`

1. **Sonniss GDC 2018** → `sounds\sonniss_gdc2018\` (Ordner gibt es schon). Falls das Bundle schon komplett dort liegt: nur prüfen, ob die unten genannten Ordner vorhanden sind. Sonst den Torrent https://sonniss.com/GameAudioGDCPart4.torrent in qBittorrent öffnen (Seite: https://sonniss.com/gameaudiogdc18/), zuerst **alles abwählen**, dann nur diese Ordner anhaken:
   - `Pole Position - Messerschmitt Bf109 G4` (96 MB)
   - `Pole Position - Supermarine Spitfire Mk XIV` (308 MB)
   - `Pole Position - North American P-51D Mustang` (103 MB)
   - `Pole Position - Curtiss C-46 Commando` (160 MB)
   - `Pole Position - Fokker Dr. 1 1917` (117 MB)
   - `Pole Position - The Outdoor Gun Acoustics Library` (54 MB)
   - `Pole Position - The Burning House Library` (≈ 67 MB)
   - `Pole Position - Volvo PV4 1929` (161 MB)
   - `Pole Position - M5 High Speed Tractor` (68 MB)
   - `Pole Position - M16 Halftrack` (126 MB)
   - im Ordner `Pole Position - Stuart M5A1 Light Tank` nur die Datei `stuart_m5a1_t16_ext_engine_dies_attempt_to_start_MKH60.wav` (13 MB)
   - im Ordner „Battle Rifles & Pistols“ (Watson Wu) nur `Casing 50BMG Dirt.wav` (14 MB)
   - `Gamemaster Audio - Guns, Bullets and Explosions` (klein)
   - `Soundrangers - Wind` (79 MB)
   - im Ordner `Ivo Vicic - Bora wind` nur `38 Wind_hurricane_wires_whistle.wav` und `03 Wind_grass_ strong_hurricane blast 3.wav` (163 MB)
   - `Bluezone Corporation - Metal Sound Effects` und `Bluezone Corporation - Metal Debris` (je ≈ 4 MB)

   Zusammen ≈ 1,6 GB. Die `License.pdf` des Bundles mit ablegen.
2. **Freesound** (eingeloggt, auf jeder Seite „Download“) → `sounds\freesound_neu\`:
   - https://freesound.org/s/43807 (T-6, CC BY 4.0)
   - https://freesound.org/s/434671 (Hurricane/Spitfire, CC BY 4.0)
   - https://freesound.org/s/143560 (P-47 Flyby, CC BY 3.0)
   - https://freesound.org/s/142897 (Spitfire + B-17 Taxi, CC BY 3.0)
   - https://freesound.org/s/251971 (Propeller-Überflug, CC0)
   - https://freesound.org/s/107039 (Ford Model A Lkw 1929, CC0)
   - https://freesound.org/s/438659 (Motor stottert, CC0)
   - https://freesound.org/s/205901 (MG Platzpatronen, CC0)
   - https://freesound.org/s/348051 (Kolbenpumpe, CC BY 4.0)
3. **Nur zum Vergleichshören, nicht fürs Spiel** → `sounds\referenz_nicht_im_spiel\`:
   - https://freesound.org/people/Fight2FlyPhoto/sounds/242179 (Bf 109 E-3 mit DB 601, CC BY-NC)
4. **OpenGameArt** → `sounds\opengameart\`:
   - https://opengameart.org/content/the-free-firearm-sound-library → Datei „Prepared SFX Library.7z“ (194 MB, CC0)
5. **Optional, später:** Für jeden anderen Sonniss-Jahrgang nur die `.torrent`-Datei von https://gdc.sonniss.com/ laden, in qBittorrent öffnen und mit dem Filter nach `plane`, `prop`, `gun`, `bullet`, `shell`, `truck`, `wind`, `walla`, `radio` suchen. Die Trefferliste (Screenshot oder Text) an das Team schicken, noch nichts laden → `sounds\sonniss_<jahr>\`.
6. **Selbst aufnehmen** (Handy-Recorder, draußen, windgeschützt) → `sounds\eigene_aufnahmen\`: deutsche Rufe („Frei!“, „Kontakt!“, „Bremsklötze weg!“, „Anlasser!“, „Tanken fertig!“), je 5 Varianten, 2–3 Stimmen. Dazu Holzkiste abstellen/aufheben und Schraubenschlüssel auf Blech, je 10 Varianten.

Für die CC-BY-Dateien gilt Abspann-Pflicht (Titel, Urheber, Lizenz, Link). Die Liste dafür pflegt `docs/asset_lizenzen.md`.

---

## 9. Quellen

**Motor-Sounddesign, Middleware**
- MSFS 2024 SDK, Engine Audio Setup: https://docs.flightsimulator.com/msfs2024/retail/sound/aircraft-audio/engine-audio-setup/ (Markdown: …/index.md)
- MSFS 2024 SDK, Recording Audio: https://docs.flightsimulator.com/msfs2024/html/4_Sound/Aircraft_Audio/Recording_Audio.htm
- X-Plane, Using FMOD with X-Plane: https://developer.x-plane.com/article/using-fmod-with-x-plane/
- IL-2 Korea Dev Blog #32 (Engine sound): https://media.il2-korea.com/news/dd_32 · Forum: https://forum.il2sturmovik.com/topic/91367-dev-blog-32-engine-sound
- War Thunder, New soundscape tools: https://warthunder.com/en/devblog/current/6372
- Audiokinetic, Engine Sound Modeling – Sampling to Granular: https://www.audiokinetic.com/engine-sound-modeling-from-sampling-to-granular-synthesis-in-wwise
- Audiokinetic, Loop-Based Car Engine Design Part 1: https://audiokinetic.com/loop-based-car-engine-design-with-wwise-part-1
- Masters of the Air Sound (A Sound Effect): https://asoundeffect.com/masters-of-the-air-sound
- Pole Position Aufnahmetechnik (DPA): https://www.live-production.tv/node/20945

**Physik, Motoren, Waffen**
- Chusseau et al., Light Propeller Aircraft Noise Study (IOA): https://www.ioa.org.uk/system/files/publications/M%20CHUSSEAU%20D%20BIRON%20S%20PAUZIN%20P%20MATHARAN%20LIGHT%20PROPELLER%20AIRCRAFT%20NOISE%20STUDY%20EXPERIMENTAL%20APPROACH%20TO%20I.pdf
- DB 601: https://en.wikipedia.org/wiki/Daimler-Benz_DB_601
- Merlin-Varianten: https://en.wikipedia.org/wiki/List_of_Rolls-Royce_Merlin_variants · Untersetzung 0,477: https://www.mnealon.eosc.edu/SpitfirePropSpeed.htm
- Hispano-Suiza 12Y: https://en.wikipedia.org/wiki/Hispano-Suiza_12Y
- Bristol Mercury: https://en.wikipedia.org/wiki/Bristol_Mercury
- BMW 132: https://en.wikipedia.org/wiki/BMW_132
- Luftwaffe-Waffendaten (MG 17, MG FF, MG 151/20): https://rhorta.home.xs4all.nl/jgguns.htm · MG FF: https://military-history.fandom.com/wiki/MG_FF_cannon · Browning 7,7 mm: https://wiki.warthunder.com/Browning_(7.7_mm)
- Maher, Gunshot acoustics (Montana State): https://fdn.montana.edu/rmaher/publications/maher_aac_0406.pdf
- Bohemia (Arma Reforger), Supersonic bullet recording: https://www.bohemia.net/blog/supersonic-bullet-recording
- PUBG Gunshot-Sounds (PC Gamer): https://www.pcgamer.com/how-gunshot-sounds-work-in-playerunknowns-battlegrounds
- Luftwaffe-Funk (FuG 7): https://en.wikipedia.org/wiki/Luftwaffe_radio_equipment_of_World_War_II
- Cockpit-Lärm WWII: https://canadianaudiologist.ca/?p=6954

**Lautheit**
- IESD Mix Reference Levels v03.02: https://www.audiogang.org/wp-content/uploads/2015/04/IESD-Mix-Ref-Levels-v03.02.pdf
- Audiokinetic, Mastering a Game with Wwise Part 1: https://audiokinetic.com/en/mastering-a-game-with-wwise-part1

**Godot**
- AudioStreamSynchronized: https://docs.godotengine.org/en/4.7/classes/class_audiostreamsynchronized.html
- AudioStreamPlayer3D: https://docs.godotengine.org/en/4.7/classes/class_audiostreamplayer3d.html
- AudioEffectCompressor: https://docs.godotengine.org/en/4.7/classes/class_audioeffectcompressor.html
- AudioStreamGenerator: https://docs.godotengine.org/en/stable/classes/class_audiostreamgenerator.html

**Quellen und Lizenzen**
- Sonniss GDC 2018, Dateiliste (nur zur Inhaltsprüfung): https://www.torrentdownloads.pro/torrent/1664709968/Sonniss++-+GDC+2018+-+Game+Audio+Bundle
- GDC 2018 Downloadhinweise/Torrent: https://community.gamedev.tv/t/30gb-of-high-quality-royalty-free-sound-effects-the-sonniss-gameaudiogdc-bundle-2018/63406
- Bundles je Jahr: https://bedroomproducersblog.com/2016/03/16/sonniss-gdc-bundle-2016/ · https://bedroomproducersblog.com/2017/03/03/sonniss-gdc-bundle-3/ · https://bedroomproducersblog.com/2018/03/24/gdc2018-audio-bundle/ · https://bedroomproducersblog.com/2019/03/27/sonniss-gdc-2019-audio-bundle/ · https://bedroomproducersblog.com/2020/09/22/sonniss-gdc-2020-bundle/ · https://bedroomproducersblog.com/2023/03/23/gdc-2023/ · https://bedroomproducersblog.com/2024/06/27/sonniss-gdc-2024/ · https://bedroomproducersblog.com/2026/03/16/sonniss-gdc-2026-bundle/
- Sonniss-Archiv 2015–2024: https://zeli.app/story/49262841
- Pole Position Bf 109 G4: https://sonniss.com/sound-effects/messerschmitt-bf109-g4/ · Pole Position Flugzeug-Shop: https://pole.se/shop/aircraft-sound-effects/ · WWII-Tag: https://sonniss.com/sound-effects-tag/world-war-ii/
- BBC RemArc: https://cdm.link/bbc-gives-away-16k-wav-sound-effects-disallows-using/
- archive.org USC: https://archive.org/details/sound-effect-libraries-red-gold-sunset-editorial · https://archive.org/details/SSE_Library_WEAPONS · https://blog.archive.org/2023/05/20/crash-bark-boom-the-usc-sound-effects-library/
- OpenGameArt Free Firearm Sound Library: https://opengameart.org/content/the-free-firearm-sound-library
- Freesound-Einzelseiten: siehe Tabelle 6.3 (alle am 03.12.2026 geprüft: Lizenz, Dauer, Format)
