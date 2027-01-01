# Flugkern M4.12.1 – Testversion „Partie gegen Rot“ (Wirtschaft, Bomben, Rollen, Planungstisch, neues Schadensmodell)

## Installation
1. Die vorhandene **Flugkern.exe** (Godot 4.7.2) bleibt unverändert.
2. **Alle sechs .pck-Dateien** in denselben Ordner wie Flugkern.exe kopieren (alte Flugkern.pck überschreiben):
   `Flugkern.pck`, `Flugkern_modelle.pck`, `Flugkern_karte.pck`, `Flugkern_audio.pck`, `Flugkern_texturen.pck`, `Flugkern_wolken.pck` (neu).
   Fehlt Modelle oder Karte, zeigt das Spiel eine Meldung; fehlt Audio, läuft es ohne Ton; fehlt Texturen,
   zeigt es den einfachen Boden von früher (wie Texturqualität „Niedrig“).
3. Flugkern.exe starten. Der Fenstertitel muss „Flugkern M4.12.1“ zeigen.

## Feedback geben
- **F8 = Feedback speichern; den Ordner feedback/… an Claude schicken (Dateien in den Chat ziehen).**
  Am Controller: View-Taste halten und Y drücken. Das Spiel läuft weiter, es öffnet sich ein kleines Feld
  „Was ist los?“ – kurz beschreiben, Enter speichert (Esc speichert ohne Text).
- Der Ordner liegt neben Flugkern.exe unter `feedback/<Datum_Uhrzeit>_<Text>/` (ist der Spielordner
  schreibgeschützt, unter `%APPDATA%\Godot\app_userdata\Flugkern M2\feedback\`; das Spiel zeigt den Pfad an).
  Darin: Bildschirmfoto, Bericht, Log und Flugdaten der letzten Minute.
- **Neu (M4.4):** F8 hält das Spiel an, bis du den Bericht mit Enter abschickst oder mit Esc abbrichst – in Ruhe schreiben, das Flugzeug stürzt nicht ab. Danach geht es genau da weiter.
- Die Taste lässt sich unter Einstellungen › Tastenbelegung ändern. Das Tutorial überspringt Schritte jetzt mit **F6** (vorher F8).

## Neu in M4.12.1 – KI-Sprache (Test, optional)

- Neue Einstellung **„KI-Sprache“** (Standard Aus). Bei „An“ formulieren Kameraden Funkzeilen/Sprechzettel mit einem lokalen Sprachmodell; im Ansprechen-Menü gibt es ein Textfeld für Befehle in normaler Sprache.
- Braucht den Ordner **`ki_sprache\`** neben der exe mit `nobodywho.gdextension`, der DLL, der Lizenz und einer **`.gguf`-Modelldatei** (z. B. qwen2.5-1.5b-instruct-q4_k_m.gguf). Ohne Ordner bleibt alles wie bisher.
- Bitte prüfen: Wie gut klingt das Deutsch? Wie lange bis zur Antwort? Bildrate mit „An“ (F8)?

## Neu in M4.12 (Grafik-Paket)

- **Detailliertere Modelle:** Flugzeug ~99k Dreiecke nah (runder, offenes Cockpit mit Instrumenten/Sitz/Knüppel, Auspufflippen, Kühlergitter, Trimmklappen …), Schlepper/Wagen/Mechaniker/Halle runder; saubere Detailstufen (LOD) je Grafikstufe.
- **Normal Mapping:** Blechfelder, Nieten, Beulen an Einschüssen, Wellblech, Ziegel, Putz, Reifenprofil, Ackerfurchen.
- **Roughness:** matter/seidenmatter Lack, blanke Kanten, glänzende Ölflecken und Fahrspuren, Pfützen am Ufer.
- **Ambient Occlusion:** Kontaktschatten unter Flugzeugen/Wagen/Figuren/Requisiten, Fugen und Ecken dunkler; neue Einstellung „Umgebungsverdeckung“ (Aus/Mittel/Hoch).
- Neue Einstellung „Oberflächen-Relief“ (Niedrig = aus).
- **Bitte prüfen (F8):** Bildrate mit 8 Maschinen am Platz und in der Halle, Flimmern in Bewegung, helle Ränder (SSAO), kurzer Ruckler beim ersten Betreten der Halle, Cockpit-Ansicht (Kameraposition, brauner Fleck unten?).

## Neu in M4.11 (Fehlerbehebung nach Gesamtprüfung + dein Test vom 28.12.)

- **Hallen:** Kollision folgt dem Bogen, keine Löcher neben dem Tor, Kamera schaut nicht mehr in Wände (auch Absturz-/Fallschirmkamera).
- **Schlepper:** fährt über die Schleppspur heim, bleibt nicht mehr hängen, weicht Tank-/Munitionswagen aus; neues Modell, Fahrer sitzt richtig. Wagen parken weiter weg vom Schleppweg. Schieben von Hand mit Deichsel statt „gelbem Ding“. Stellplatz-Markierungen dezenter.
- **Karriere/KI:** Gefangener → Nachfolger „II“; Tod am Fallschirm verbucht; Pilot nie in zwei Maschinen; Melder vertritt bis Ersatz da ist.
- **Stabilität:** Spiel friert nicht mehr ein, wenn eine Brücke unter einer Kolonne zerstört wird. Zweite Partie in derselben Sitzung korrekt.
- **Mehrspieler:** Funk-Antworten, Kanal 5–8, Übergabezettel, Übernehmen, Schleppen, Waffenstillstand laufen sicher über den Server.
- **Grafik:** Boden ohne sichtbare Kachelwiederholung (prozedurales Rauschen), Wolken ziehen mit dem Wind statt zu rasen, Treffer-Effekt als dunkler Rand statt roter Kleckse (abschaltbar mit „Drastische Darstellung: Aus“).
- **Leistung:** Wegsuche schneller, Wrack-Shader vorgewärmt, kleinere Leistungsfresser weg. **F8-Bericht benennt jetzt die Ursache von Rucklern** – bitte bei Rucklern F8 drücken.
- **Bitte prüfen:** Ruckler (F8), Boden unter Forward+, Schleppen mehrfach hintereinander, Kamera in Halle/Anbau.

## Neu in M4.10

- **KI-Mitspieler als echte Personen:** Rolleninhaber, Melder und Piloten mit Namen und Dienstgrad. Sie sitzen an den Pulten, gehen zur Maschine, fliegen, kommen zur Lagebesprechung zurück, reden über Sprechzettel/Funk. Ansprechen: „Komm mit / Hilf hier / Vertritt mich“. Gesprächigkeit in der Einstellungsdatei: `[m4] gespraechig` (gespraechig/normal/still).
- **Piloten-Karriere:** Pilotenakte mit 6 Fähigkeiten (wachsen durch Tun), Härtegrade, Bergung über eigenem Gebiet, Rettungswettlauf über Feindgebiet (3 km / 4 min), Gefangenschaft, Lazarett, Tod → neuer Pilot bei null, Ehrentafel im Anbau, Wrackbergung, gegnerische Asse im Funk. Pilotname vorerst in der Einstellungsdatei: `[m4] pilotname`.
- **Bitte prüfen:** Laufen die Kameraden glaubwürdig? Bildrate im Anbau mit Figuren. Abschuss/Notlandung und Rückkehr.

## Neu in M4.9 (Hallen und Büro-Anbau, noch nicht gebaut)

- **Gefechtsstand im eigenen Büro-Anbau** hinten an der ersten Halle: Tür in der Hallen-Rückwand, Steckbrett gleich
  dahinter (Start der Partie), Lagetisch auf dem Teppich, Pulte an den Wänden, Lampen an Balken bzw. auf den Pulten,
  KI-Figuren sitzen an den Pulten der KI-Rollen. Hallenboden im Schatten nicht mehr bläulich.
- **Forschungstafel** (was erforscht ist, was läuft) und **Bewaffnungstafel** an der Rückwand: E auf eine Spalte heftet
  einen Wunsch für deine Maschine an. Die Werkstatt (Spieler am Werkstattbüro, Blatt „Wünsche“, oder die KI) bestätigt,
  ändert oder lehnt ab; eingerüstet wird bei der nächsten Abfertigung am Abstellplatz – du bekommst eine Meldung.
- **Flugzeuge stehen in den Hallen** (Start und nach jedem Neubau). Motor erst draußen. Hinaus: Funk Kanal 4
  „Hinausschleppen“ (Schlepper zieht dich zum freien Abstellplatz) oder an der Maschine hinten „Am Spornrad anfassen“
  und selbst schieben/ziehen (WASD/linker Stick, loslassen mit G). Nach der Landung: „In die Halle schleppen“.
- Bitte prüfen: Wege Halle ↔ Anbau ↔ Maschine kurz genug? Schieben von Hand verständlich (Controller)? Lesbarkeit der
  Tafeln, Licht im Anbau zu dunkel/zu hell?

## Neu in M4.9

- **Hallen:** größer (33,6 × 25,2 m), Maschinen stehen beim Start und nach Neubau in den Hallen und müssen **hinausgeschleppt** werden – per Funk Kanal 4 / am Spornrad (Schlepper) oder selbst („Am Spornrad anfassen“, WASD/linker Stick schieben, G loslassen). Stellplatz-Markierungen, Vorfeld mit Leitlinien, jede Halle anders ausgestattet (Einsatz, Werkstatt, Lager). Motor in der Halle nicht anlassbar.
- **Gefechtsstand im Büro-Anbau** hinten an Halle 1: Tür, Sprossenfenster in die Halle, Lampen an Balken/auf Tischen, Regale, Teppich, KI-Figuren an Pulten. Neu: **Forschungstafel**, **Bewaffnungstafel** (Wunsch anheften) und Blatt „Wünsche“ im Werkstattbüro.
- **Funk-Anfragen mit Controller:** Funkmenü (L3) zeigt „Anfrage annehmen / ablehnen / KI entscheidet“. Ohne freie Maschine meldet das Spiel ehrlich „Keine Maschine frei“.
- **Grafik:** weicher Kartenrand, glatte Straßen auf Kniekarte und Lagetisch, Brücken mit Rampen, Bachufer ohne Raster, Gebäude mit Dächern/Fenstern, wärmere Scheinwerfer.
- **Prüfung:** Speicherlecks behoben, Wrack-Flugdaten, Pause ruht wirklich, F8-Bericht mit Ton und Bodenaufträgen.
- **Bitte prüfen:** Bildrate im Büro-Anbau und in den Hallen, Schleppen (hinaus/hinein), Bewaffnungswunsch bis zur Abfertigung.

## Neu in M4.8 (Weihnachts-Paket)

- **Alle Pulte in der Halle bedienbar:** Schreibstube (Fähnchen aufs Fahrtenbrett schickt Kolonnen), Auswertung (Leuchttisch, Horchfunk), Flugleitung (Bauplan, Flak-Fernsprecher, Alarmglocke mit Ton), Werkstatt (Reparaturzeiten, Forschungsvorschläge), Einsatztafel der Piloten. Waffenstillstand: der Gegner entscheidet jetzt wirklich.
- **Grafik:** Bäume mit Blättern im Wind, natürlichere Waldränder, dichteres Gras, Platzhecke wieder sichtbar; Fluss und Bäche spiegeln; Flugzeuge mit verwittertem Lack, ausgebrannte Wracks mit Rauch im Wind, Rost/Schlamm/Wellblech an Fahrzeugen und Hallen.
- **Bitte prüfen:** Bildrate (F8) besonders im Tiefflug über Wald und in der Halle; Spiegelungen auf dem Wasser; Lack und Nieten flimmern?

## Neu in M4.7 (dein Test vom 23.12.)

- **Tankwart repariert:** bleibt an der Maschine bis abgekoppelt und eingerollt, merkt neue Aufträge vor („komme danach“), fährt nie mit Schlauch los; bei laufendem Motor „Motor aus zum Abkoppeln“.
- **Arbeitsplätze mit Pfeiltasten/Steuerkreuz**, Steckbrett und Pulte nur von vorn, Kamera nicht mehr im Boden, kein Dauer-Anlasser, Bank mit Kollision, Bruchlandung mit Grund.
- **Straßen mit runden Kurven, neue Holzbrücke mit Rampen, Bach ohne Zickzack**, graubraunes Band weg.

### Lagetisch, Akte, Anzeigen

- **Start in der Halle:** Die Partie beginnt zu Fuß vor dem **Steckbrett** im Gefechtsstand. Rolle wählen, dann raus zur Maschine (sie steht wie bisher am Platz, halb betankt – Abfertigung per Funk).
- **Rolle am Pult holen:** An jedem Arbeitsplatz einer KI-Rolle steht oben „Namensschild hierher holen“ – das Schild wandert sichtbar ans Steckbrett. „Namensschild zurück ans Steckbrett“ gibt die Rolle wieder an die KI.
- **Übergabezettel am Steckbrett:** Wer eine Rolle hält, sieht unter den Haken einen Zettel „Während ich fliege: wie bisher / sparsam / aggressiv“ – E halten schreibt ihn um. Das Feld oben links am Lagetisch ist weg.
- **Lagetisch:** Die Mappe rechts ist anfangs **zugeklappt**, die Karte nutzt die ganze Breite. **M** (Controller **Y**) oder ein Klick auf einen Reiter klappt sie auf; bei einer Abstimmung oder einem neuen KI-Vorschlag geht sie von selbst auf. Gebäude-Figuren springen nicht mehr, wenn eine Kolonne vorbeifährt.
- **Betriebsakte:** Am Werkstattbüro liegt links statt der Kreidetafel eine Akte mit Formblatt: Einsatzbereitschaft als Balken, Wartungskarte je Maschine (Schäden rot schraffiert, Sprit/Munition/Zelle), Platz-Lager als Säulen. Die anderen Plätze zeigen ihre Meldungen in derselben Mappe (Diagramme folgen).
- **HUD:** Das Feld „Abfertigung“ oben rechts kommt nur noch, wenn eine Abfertigung läuft (und kurz mit dem Ergebnis) – nicht mehr im Wartezustand. Der Funk-Hinweis liegt einmalig als Zettel unten. Feindmeldungen nennen jetzt den **Ort vom Platz aus** („etwa 8 km südwestlich vom Platz (D6), Richtung Platz“) statt nur den Kurs. Die **Kniekarte** ist ein Kartenbrett in Klarsichthülle mit Lederband.

## Neu in M4.8: Arbeitsplätze Teil B

Jedes Pult hat jetzt eine eigene, **bedienbare Betriebsakte** (links), oft mit mehreren Blättern (Reiter oben).
- **Bedienung:** ↑↓ / Steuerkreuz / linker Stick wählen ein Feld (erst auf dem Blatt, dann in der Mappe), Enter bzw. A
  führt aus. Felder zum „Ziehen“ (Fähnchen, Baukarten, Lagerkarten): einmal A zum Aufnehmen, auf dem Ziel A zum Ablegen –
  mit der Maus einfach ziehen. Regler (Mindestbestand): ←/→ bzw. Steuerkreuz links/rechts, Mausrad oder Klick in die
  Säule. Blätter umschlagen: Bild↑/Bild↓ bzw. LB/RB. Esc/B legt zuerst zurück, was in der Hand ist.
- **Schreibstube:** Kolonne aus dem Kasten „freie Kolonnen“ auf eine Strecke ziehen = Fahrt; Lagerkarten umstecken = Vorrang;
  die Lagertafel in der Halle zeigt echte Zahlen (nur wer den Nachschub hält, kann sie lesen).
- **Auswertung:** Bild markieren = Lupe; „Stecken“ bestätigt, „Verwerfen“ streicht unsichere Meldungen (Horchfunk);
  Aufklärungsflug per Laufzettel.
- **Flugleitung:** Baukarte auf einen freien Bauplatz ziehen; Flak frei / halten / nur Sektoren; Alarmstart-Glocke (hörbar).
- **Werkstatt:** Reparaturzeit auf jeder Wartungskarte; Blatt „Zeichenbrett“: Forschung der Lagebesprechung vorschlagen.
- **Einsatztafel:** Aufträge mit Sammelzeit, Kopfgelder, Anfragen annehmen; Bericht nach der Landung.
- **Lagetisch:** Tischglocke bei jeder Frage, Stimmkarten auf dem Tisch. Feldtelefon klingelt bei neuen Laufzetteln,
  Rückfrage an den Absender möglich. Waffenstillstand: Rot entscheidet jetzt wirklich (angenommen = 10 min Angriffsruhe).
- Bitte prüfen: ob Ziehen/Ablegen mit Controller verständlich ist, ob die Glocken zu laut/leise sind, Lesbarkeit bei 1080p.

## Neu: Gefechtsstand in der Halle (Branch gefechtsstand, noch nicht gebaut)

- **Hinten in der ersten Halle ist jetzt der Gefechtsstand:** eine Bretterwand mit Durchgang und Schild „GEFECHTSSTAND“, Holzboden, Lampen. In der Mitte steht der **Lagetisch** (der Kartentisch von bisher), ringsum die **Arbeitsplätze**: links Schreibstube Nachschub und Auswertung Aufklärung, rechts Flugleitung (Platzleitung) und Werkstattbüro, hinten die Einsatztafel der Piloten. Vorn bleibt die Halle frei.
- **Rolle wählen am Steckbrett** (rechts vom Durchgang): vor eine Zeile stellen, **E halten** = Namensschild aufhängen (Rolle übernehmen), noch einmal = abnehmen (die KI übernimmt). Freie Rollen tragen das Schild **„KI“**. Auch **Aufklärung** ist jetzt übernehmbar.
- **Tagesarbeit am eigenen Pult:** an den Tisch der Rolle gehen, **E halten** – Kreidetafel links zeigt nur die Daten dieser Rolle (Nachschub: Lager und Kolonnen, keine Feindlage; Werkstatt: Maschinen, keine Fabriken), rechts die Mappe mit den Vordrucken, dem **Eingangskorb** (Laufzettel anderer Rollen: „Erledigen“/„Ablehnen“) und „Laufzettel schreiben“ (z. B. Werkstatt → Nachschub: Munition und Bomben). Führt die KI eine Rolle, erledigt sie Laufzettel nach kurzer Zeit selbst; der Funk meldet es.
- **Lagetisch = Lagebild und große Entscheidungen:** Großangriff, Schwerpunkt 1, Forschungsrichtung, Waffenstillstand und Kapitulation gehen **zur Abstimmung** (Glocke im Funk). Wer am Lagetisch steht und eine Rolle hält, stimmt selbst (Mappe der Rolle: Ja/Nein/Enthaltung); alle anderen vertritt die KI mit Begründung. Allein entscheidet ihr sofort, ohne Warten. Bei Gleichstand gibt der Einsatzleiter den Ausschlag.
- **Aufklärung steckt:** Neu entdeckte Feindziele erscheinen erst auf dem Lagetisch, wenn die Aufklärung sie steckt – als Spieler an der Auswertung („Stecken: …“), sonst nach etwa einer Minute durch den Melder der KI.

## Planungstisch 3D (Branch tisch-3d)

- **Der Planungstisch ist ein echter Kartentisch:** In der Halle steht ein Holztisch mit Papierkarte, Lampe, Lineal und Aktenmappen. **E halten** (Controller **A**) – die Kamera schwenkt auf den Tisch. Eigene Anlagen, Kolonnen und der eigene Platz stehen als **blaue Figuren auf eckigem Sockel**, bekannte Feindziele als **rote Figuren auf rundem Sockel** (nur was eure Aufklärung kennt). Alte Meldungen verblassen und bekommen einen **„veraltet“-Zettel**; Feindverbände sind Holzblöcke mit **Zahl-Täfelchen** und Kurspfeil, Schwerpunkte **Fähnchen** mit roter Schnur vom Platz.
- **Bedienung Maus:** Mausrad senkt/hebt die Kamera, rechte Taste zieht die Karte, Linksklick auf eine Figur öffnet ihr **Info-Kärtchen** (Name, Zustand, „gesehen vor … min“, Planquadrat). Rechts liegt die **Aktenmappe**: Karteireiter = Rollen (klein daneben: wer führt – KI oder Sie), oben „Übernehmen/Abgeben“ und was die Rolle hier tun kann. Befehle sind **Vordrucke** – anklicken, es erscheint der Stempel **„BEFEHL ERTEILT“** (oder „ABGELEHNT“ mit Grund). Erteilte Befehle liegen 30 s als rosa **Widerruf-Zettel** in der Mappe, der KI-Vorschlag als gelber Notizzettel.
- **Bedienung Controller:** linker Stick Karte schwenken, LT/RT Kamera senken/heben, **LB/RB Mappe (Rolle)**, **Kreuz ←/→ Figur wählen** (Kamera fährt hin), **Kreuz ↑↓ Vordruck**, **A stempeln**, Y übernehmen/abgeben, B schließen.
- Oben links: **Partieuhr als Sektoruhr** (Farbsektoren wie im Lageraum), daneben die **Kreidetafel** mit Kriegskraft, grober Feindschätzung und Befehlspunkten.
- Einstellungen › **„Planungstisch: 3D-Kartentisch / Einfach (2D-Karte)“** – „Einfach“ öffnet die bisherige flache Karte. Die Kniekarte im Flug ist unverändert.
- Mit der Forschung „Übergang Tier II“ wird der Tisch moderner (Plexiglas-Platte, Plotter-Rechen, Telefon).

## Neu in M4.5 – Planungstisch 3D

- **Echter Kartentisch in der Halle:** Holztisch mit Lampe, Papierkarte mit Planquadraten; eigene (blau, eckig) und bekannte feindliche (rot, rund) Dinge als Figuren; Feindverbände als Holzblöcke mit Zahl-Täfelchen und Kurspfeil; veraltete Meldungen verblassen.
- **Bedienung im Zeitstil:** Rollen als Aktenmappe mit Reitern (wer führt: KI/Sie), Befehle als Vordrucke mit Stempel, Widerruf-Zettel (30 s), KI-Vorschlag als Notizzettel, Sektoruhr und Kreidetafel.
- Einstellung „Planungstisch: 3D-Kartentisch / Einfach (2D-Karte)“.
- Karte scharf beim Zoom, neutraleres Licht, deutsche Warennamen.

## Neu in M4.3 Paket 1 (Bedienung, noch nicht gebaut)

- **Planungstisch:** Karte, Reiter und Befehlsliste (Einsatzleiter, Nachschub, Platzleitung, Werkstatt › Ausrüstung/Bomben, Forschung) sind sichtbar – vorher fehlte das Aktionsfeld. Bedienung mit Maus **oder** Controller (siehe Tastenleiste unten am Tisch). Bomben: Werkstatt › „Jabo leicht / schwer“ oder Funk Kanal 5; das Bodenpanel zeigt die Ausrüstung („Jäger“, „Jabo leicht“).
- **Funk im Flug:** **Tab** (Controller **L3**, linken Stick drücken) öffnet das Funkgerät auch im Flugzeug. **←/→** (oder `,` `.`; Controller LB/RB) blättert die Kanäle 1–8, Ziffer 1–4 (Kreuz ↑↓ + A) wählt, Rücktaste/B zurück. Im Flug nur Befehle und Anfragen; Antworten kommen grob. Solange das Funkgerät offen ist, steuern Pfeiltasten und LB/RB/Kreuz/A/B nicht das Flugzeug (Knüppel bleibt aktiv). Bodenpersonal (Kanal 1–4) antwortet in der Luft nur auf „Status?“ und „Wetter?“.
- **Kniekarte:** **O** (Controller **B halten + Y**) blendet eine kleine Papierkarte ein: eigener Platz, Gelände, Straßen, Flüsse, die Ziele, die ihr kennt, und die Schwerpunkte – **ohne eigene Position** (orientier dich am Gelände). Einstellungen › „Kniekarte: eigene Position“ zeigt sie zusätzlich im Arcade-Flug.
- **Umschauen:** Controller **rechter Stick** dreht Kopf/Kamera (Cockpit und Verfolger), nach Loslassen zurück; Maus: Alt halten bzw. Maustaste 4. R3 = Zoom (bei weit ausgelenktem Stick wird ein mitgeklickter R3 ignoriert).
- **Hilfe (F1)** zeigt Funk, Kniekarte und Umsehen; Einstellung „Radar“ heißt jetzt „Radar (Kreiskarte, nur Arcade)“.

## Neu in M4.3 (dein Test von M4.2)

- **Planungstisch repariert:** Aktionsliste sichtbar, alle Reiter inkl. Werkstatt › Ausrüstung (Jabo leicht/schwer). Controller: LB/RB Reiter, Kreuz ↑↓ Befehl, A ausführen, Y übernehmen, B schließen.
- **Funk im Flug:** Tab bzw. L3 öffnet das Funkgerät, ←/→ bzw. LB/RB blättert Kanäle 1–8. Treffer-Debug jetzt nur F3/Share.
- **Kniekarte:** Taste O bzw. B halten + Y – Papierkarte mit Platz, Gelände, Straßen, bekannten Zielen, ohne eigene Position.
- **Umsehen** mit rechtem Stick/Maus, kehrt beim Loslassen zurück. Bitte am Controller prüfen!
- **Funk-Ton** spielt nicht mehr ständig. **Neue Sounds:** Flak, Bombeneinschlag, Gebäudetreffer, Brand.
- **Bodenpersonal:** keine Gehbewegung im Stand, Schlauch max. 12 m, hängende Aufträge werden neu vergeben, „Bunker leer – warte auf Nachschub“ per Funk.
- F1-Hilfe ohne überlappende Zeilen; Bodenpanel zeigt „Ausrüstung“.

## Neu in M4.2

- **Grafik Schritt 2:** bläulicher Dunst in der Ferne, weicher Horizont, Sonnenhof im Gegenlicht; Hügelschatten und Geländeschattierung; Wolkenschatten auf dem Boden; kein Kachelmuster mehr in Wiesen. Neue Einstellung „Schatten“ (Niedrig/Mittel/Hoch). Bekannt: zum Kartenrand hin teils kantig/fleckig – wird später behoben.
- **Partie gegen Rot ausbalanciert:** Lager und Bomben laufen nicht mehr leer; zerstörte Raffinerie → Platz tankt Ersatzbenzin (Leistung −10 %). Erstes Ereignis nach ca. 1 min statt 19 min, neue Funkmeldungen (Angriff befohlen, Aufklärer startet, Ziel entdeckt, Horchdienst, Schutzphase vorbei, Lagebesprechung).
- **Kleinigkeiten:** Kolonnen fahren in Deckung an den Waldrand und bergen Kisten aus Wracks, Beobachtungsposten sind zerstörbar, Strategiekarte mit Gelände-Relief, Platzleitung vor Ort +25 %.
- **Weniger Hänger:** erstes Aussteigen deutlich flüssiger, F8-Speichern im Hintergrund.

## Neu in M4.1 (dein Kurztest von M4.0)

- **Splitterschutzwälle** statt der braunen Blöcke: U-förmige Erdwälle mit offener Einfahrt, volle Kollision, Stellplätze und Wege bleiben frei.
- **Aussteigen** findet immer einen freien Platz – man kann nicht mehr im Wagen gefangen sein.
- **Tankwagen gerufen, während er ein anderes Flugzeug betankt:** Funk „Tanke gerade …, komme danach“, er macht erst fertig, koppelt ab und kommt dann. Mit angekoppeltem Schlauch fährt kein Wagen mehr los.
- **Freies Spiel** ohne Partieuhr/M4-Anzeigen.
- **Partie/Runde beenden** führt ins Hauptmenü statt das Spiel zu schließen.
- **Hauptmenü und alle Menüs mit Controller:** Steuerkreuz/Stick wählen, A bestätigt, B zurück.

## Neu in M4.0 – Partie gegen Rot

**Ebenfalls neu:** Schadensmodell (Geschossarten, Kühler/Öl/Steuerseile/Pilot, farbiger Rauch, sichtbare Einschusslöcher, abbrechende Flügelteile und Leitwerk, Einstellung „Drastische Darstellung“), Grafik-Voreinstellungen Niedrig/Mittel/Hoch mit neuem Licht und Kantenglättung, Wolken-Test unter Einstellungen › Wolken „Volumetrisch (Test)“ – bitte einmal ausprobieren und F8 drücken.


- **Start:** Hauptmenü › **Partie gegen Rot**. Die ersten 10 min sind Schutzphase (Uhr oben in der Mitte). Beide Seiten haben eine Wirtschaft mit 8 Gebäuden, Lkw-Kolonnen fahren sichtbar über die Straßen. „Freies Spiel“ ist der bisherige Luftkampf.
- **Planungstisch:** in der ersten Halle neben deinem Abstellplatz (Holztisch mit Lampe). Hingehen, **E halten** (Controller A) – die Kamera schwenkt auf die Karte. Maus: Rad senkt/hebt die Kamera, rechte Taste verschiebt, linke wählt (Figuren, Mappenreiter, Vordrucke). Controller: linker Stick verschieben, LT/RT zoomen, LB/RB Mappe (Rolle), **Kreuz ←/→** Figur wählen, **Kreuz ↑↓** Vordruck wählen, **A** stempeln, B schließt (Rollen übernehmen jetzt am **Steckbrett** im Gefechtsstand, siehe oben) (Tastatur Esc). Die Tastenleiste unten zeigt es. Links unter der Kreidetafel wählst du den Übergabezettel (was die KI tut, während du fliegst). Einstellungen › „Planungstisch: Einfach“ zeigt die flache 2D-Karte wie bisher.
- **Rollen:** Reiter Einsatzleiter, Nachschub, Platzleitung, Werkstatt – „Übernehmen“ und dann Befehle; ohne dich führt die KI die Rolle. Zahlen siehst du nur am Tisch in deiner Rolle.
- **Karte ansehen** (ohne Planen) zu Fuß oder im Wagen: **M** (Controller X).
- **Bomben laden:** am Tisch Reiter **Werkstatt** › Ausrüstung deiner Maschine (Jabo leicht 2×50 kg / Jabo schwer 1×250 kg) oder per Funk Kanal 5. Das Bodenpersonal hängt die Bomben ein (oder du selbst mit E an der Aufhängung). Abwurf mit der Sekundärwaffe (V / mittlere Maustaste / LT), nur in der Luft.
- **Funkkanäle 5–8:** Funkgerät mit **Tab** (Controller LB) öffnen, mit **←/→** (LB/RB) auf die zweite Seite blättern, dann Ziffer **1–4** = Kanal 5 Werkstatt, 6 Nachschub, 7 Platzleitung, 8 Einsatzleiter, dann Befehl 1–4.
- **Anfragen** anderer Rollen erscheinen oben: **Y** annehmen, **N** ablehnen, **U** KI entscheiden lassen.
- Rot greift nach der Schutzphase etwa alle 8–12 min an (Flak schießt, Platzleitung löst Alarmstart aus). Partieende nach 75 min oder bei Kapitulation, mit Bilanz.

## Neu in M3.18 (dein Feedback zu M3.17)

- **Kompletter Ablauf repariert:** „Voll abfertigen erledigt“ kommt erst, wenn getankt, abgekoppelt, eingerollt und beide Wagen samt Personal wieder am Stellplatz sind. Ist etwas schon voll, sagt der Mechaniker das per Funk und hilft beim anderen Teil.
- **Aufräumen immer:** Startest du mitten im Ablauf, wirst du abgeschossen oder bekommst eine neue Maschine, räumt das Personal auf und fährt zurück. „Tankwagen wegschicken“ koppelt den Schlauch vorher selbst ab.
- **Neue Maschine:** Meldung „Neue Maschine bereit – Bodenpersonal per Funk anfordern (Kanal 4)“ (bei „Nur auf Funk“).
- **Ruckler durch Bäume:** Der Vegetationsaufbau ist jetzt auf viele Bilder verteilt; neuer Ladebildschirm „Lade Gelände …“ baut alles vor dem Start auf. F8-Bericht zählt jetzt alle Spitzen.
- **Bäume springen nicht mehr:** weiche Überblendung zwischen den Detailstufen.
- **Neigung nach links:** Propellerstrahl-Effekt ergänzt, feste Trimmkanten auf Reiseflug eingestellt. **Neu: Seitenruder-Trimmung** – Tastatur Entf/Ende, Controller in der Luft B halten + Steuerkreuz ←/→. Anzeige „H“/„S“ im Flug-Panel. Bei Vollgas bleibt ein leichter Linksdrall wie im Original.

## Neu in M3.17 (dein Feedback zu M3.16)

- **Zoom** geht jetzt auch in Realistisch (×1,5, mit Visier mehr): Z / rechte Maustaste / R3 halten. Mausrad ändert den Abstand der Verfolgerkamera.
- **Trimmung:** Bild↑ = Nase runter, Bild↓ = Nase hoch; Controller in der Luft: B halten + Steuerkreuz ↑/↓. Anzeige „TRIMM“ im Flug-Panel (Arcade trimmt automatisch).
- **Strich am Boden:** Schattenübergänge werden weich überblendet, Feldgrenzen sind kaum noch dunkel. Bitte prüfen, ob der mitwandernde Strich weg ist.
- **Abstellplatz:** gestrichelter Ring mit Fähnchen am Boden statt Pfeil am Himmel; außerhalb des Bildes ein kleiner Pfeil unten Mitte, der kein Panel überdeckt.
- **Fallschirm:** Pilot mit Fangleinen unter einer 7,3-m-Kappe, Kamera zeigt beides.
- **Ruckler:** Baumauswahl im Hintergrund, Aufbau in kleinen Portionen, Effekt-Shader werden beim Start vorgewärmt. Der F8-Bericht listet jetzt die 5 längsten Bilder mit Ursache – bitte bei Rucklern F8 drücken.
- **Tankwagen** parkt auf der Seite des Tankstutzens, der **Schlauch liegt am Boden** statt durchs Flugzeug; **Munitions-Lkw** steht auf der anderen Seite. Beide fahren um das Flugzeug herum statt davor hängen zu bleiben.
- **Mechaniker rennen** bei Abfertigung, Funkauftrag und Alarm.
- Hinweis oben rechts nennt die richtige Bodenpersonal-Einstellung und wird nicht mehr abgeschnitten.

## Neu in M3.14 (Klang)

- Echte Aufnahmen statt synthetischer Klänge: Motor (fünf Drehzahlstufen aus Warbird-Aufnahmen, Anspringen, Abstellen), Stottern bei Motorschaden oder Überhitzung, Spucken bei leerem Tank.
- MG-Feuer aus echten Einzelschüssen (1150 Schuss/min je MG), im Cockpit dumpfer, beim Absetzen mit Nachhall.
- Treffer klingen nach Metall (Rumpf, Motor) oder Holz/Stoff (Flügel, Leitwerk), dazu Querschläger und vorbeizischende Geschosse.
- Explosionen, Absturz, brennendes Wrack, Tankwagen (Anlassen, Leerlauf, Fahren), Alarmsirene und -glocke, Klappen, Kisten, Werkzeug, Wiese mit Vögeln am Flugplatz, Fahrtwind.
- Fehlt Flugkern_audio.pck, läuft das Spiel weiterhin ohne Ton.

## Neu in M3.13 bis M3.16 (zusammengefasst)

**Was jetzt absichtlich anders ist (kein Fehler):**
- **Das Bodenpersonal kommt nur auf Funk.** Nach dem Aussteigen rührt sich niemand, bis du funkst: Funkgerät (Tab bzw. LB) › Kanal 4 „Bodenpersonal“ › „Kompletter Ablauf“ (oder einzeln Tanken/Munition/Reparatur auf Kanal 1–3). In der Liste „Arbeiten“ steht dann „wartet auf Funk“. Wer es wie früher möchte: Einstellungen › „Bodenpersonal (eigene Maschine)“ › Automatik – das wirkt sofort, auch mitten in der Partie. Beim Alarmstart fertigt das Personal deine Maschine immer von selbst ab.
- **Die Abfertigungsuhr startet erst mit der ersten Anforderung** (Funk, Alarm oder dein erster Handgriff), vorher steht „bereit – per Funk anfordern“.
- **Der Motor bleibt nach einem Neustart kalt** (Realistisch): Haupt · Pumpe · Zündung · Anlasser, am Pad X halten. Ein Luftstart bleibt warm. Arcade stellt den Motor beim Aussteigen ab, Realistisch lässt ihn laufen.
- **Hilfsmarkierungen (Kreise/Wegweiser) sind standardmäßig aus** (Einstellung „Hilfsmarkierungen“). Im Tutorial bleiben sie an, werden aber nicht mehr durch das Flugzeug hindurch gezeichnet.
- **Beenden und „Zum Hauptmenü“ fragen nach**, der Fokus steht auf „Abbrechen“.

**Neu:**
- Echte Texturen (Poly Haven, CC0): Wiese, Waldboden, Ufer, Fels, Sand und Erde aus der Nähe, Rinde, Holzwände an Hallen, Schuppen und Flugleitung. Einstellung „Texturqualität“ Niedrig/Mittel/Hoch.
- **Himmel:** prozedural mit ziehenden Cumulus-Wolken; das Foto-Panorama (HDRI) liefert nur noch Licht und Spiegelungen. Bei einer Kaltfront wird es bedeckt. Die Wolken rechnen in halber (Texturqualität Niedrig: Viertel-) Auflösung; was der Himmel auf deinem PC kostet, steht im F8-Bericht unter „Himmel“.
- Echte Klänge (M3.14): Motor, MG, Treffer, Explosionen, Tankwagen, Alarm, Wiese.
- Menüs mit dem Controller: A bestätigt, B zurück. Kamera folgt am Fallschirm dem Piloten.
- Hecken am Platzrand aus Büschen statt grüner Quader und **fest wie Bäume** (tief hindurch = Absturz, zu Fuß und mit dem Wagen kein Durchkommen; über der Pistenachse ist sie für An- und Abflug offen), Feldfarben ruhiger (kein Rosa/Lila), Pistenrand weich, Hallenboden grau, kein heller Streifen am Horizont.
- **Kein Ende der Welt mehr:** Hinter dem Kartenrand geht die Landschaft weiter und verschwindet im Dunst. Wer zu nah an den Rand fliegt, bekommt „Kartenrand – Rückkehr befohlen“. Der Boden wirkt von oben gedeckter, ohne Glanz.
- Kamera zu Fuß steckt nicht mehr in Hallenwänden, Wagen oder Rumpf. Wagen werden nicht mehr vor deinen Augen oder in Figuren hinein „umgesetzt“.
- Weniger Ruckler am Platz (Wegsuche des Personals etwa viermal schneller in den Spitzen).

## Neu in M3.12

- Feedback-Taste F8 (Controller: View halten + Y): speichert Bild, deine Notiz, Einstellungen, Bildrate, Flugzeugzustand, KI in der Nähe, Log und Flugdaten der letzten Minute in den Ordner feedback/ neben der Flugkern.exe. Den Ordner einfach in den Chat ziehen.
- Tutorial: Schritt überspringen jetzt mit F6 (vorher F8), F7 beendet das Tutorial.

## Neu in M3.11

- KI fängt im Hügelland sicher ab (rechnet die Kurve und das Abfangen mit dem echten verfügbaren g voraus).
- Motor: Drehmoment, P-Faktor und Propellerdrall ziehen das Flugzeug beim Start nach links. Im realistischen Modus mit leichtem rechtem Seitenruder halten, Arcade gleicht fast alles aus.
- Kühlung: Im Stand mit viel Gas wird der Motor nach etwa einer Minute zu heiß. Ab 115 °C weniger Leistung, ab 125 °C Motorschaden, die Motorlampe warnt.
- Verbrauch hängt an der echten Leistung, in der Höhe sparsamer.
- Munition wiegt mit (40 kg voll), Trägheit realistischer (lebendiger beim Rollen und Gieren).
- Fahrtmesser zeigt angezeigte Fahrt (IAS).
- Grauschleier und Blackout bei anhaltend hoher g-Last, Redout bei negativen g. In den Einstellungen unter „g-Effekte“ abschaltbar, im Arcade-Modus schwächer.
- Munitionsbunker mit 40.000 statt 20.000 Schuss.

## Neu in M3.10 (Physik-Prüfung)

- Flugphysik: Normatmosphäre, Kompressibilität im Sturz (max. etwa 775 km/h), g-Grenze (Arcade 7,5 g, Realistisch etwa 9,4 g), realistische Rollrate, Propellerstrahl aufs Seitenruder (Seitenwind am Boden beherrschbar), sauberer Abrissschutz und ruhiges Abfangen bei hoher Fahrt.
- Waffen: Kadenz 1.150/min wie echte MGs der Zeit, Leitwerk als dünne Flächen statt Block, Rückenpanzer, Treffer auf Motor oder Cockpit lohnen sich (12–16 Treffer statt 30–37). Beschädigte Flügel können unter hoher g-Last brechen.
- Fallschirm mit echter Physik: freier Fall, Öffnungsruck, Sinkrate 6–7 m/s, Drift im Wind.
- Tankwagen fährt realistisch (keine Kippkurven, Hang, Bremsweg), Figuren waten und schwimmen, Hänge über 45° gesperrt.
- Bäume sind überall fest, auch für weit entfernte KI-Flugzeuge.
- Speicherlecks behoben (wichtig für lange Partien).

## Neu in M3.9

- Realistischerer Wind: in Bodennähe schwächer (über Wald stärker gebremst als über Wasser), in der Höhe stärker und nach rechts gedreht.
- Böen und Turbulenz wie in echten Flugsimulatoren. Böen auf einen Flügel lassen das Flugzeug leicht rollen.
- Gelände: Auf- und Abwind an Hängen, Unruhe hinter Hügeln, Wind im Flusstal, Thermik über Feldern und Fels, ruhigere Luft über Wasser.
- Das Wetter ändert sich über die Partie. In manchen Partien zieht eine Kaltfront durch, der Funk meldet z. B. „Front zieht durch, Wind dreht auf West, frischt auf“.
- Am Boden dreht das Flugzeug bei Seitenwind in den Wind und muss mit Seitenruder gehalten werden.
- Stufe „Stark“ jetzt 6–9 m/s.

## Neu in M3.8

- Ein großer Fluss (61 km) im Tal und drei Bäche, mit Ufern, Ufergehölz und zwei Brücken (Stahlfachwerk und Steinbogen).
- Absturz ins Wasser: Fontäne statt Krater, das Wrack versinkt.
- Wind: Das Flugzeug fliegt relativ zur Luft, also mit Seitenwind, Abdrift und Böen. Windsäcke an beiden Plätzen; Gras, Bäume, Wasser und Rauch gehen mit dem Wind.
- Funk an das Bodenpersonal: „Wetter?“ meldet den Wind grob, z. B. „Wind aus Südwest, mäßig, böig“.
- Einstellung „Wind“ (Aus/Schwach/Normal/Stark), Standard Normal. Im Tutorial weht höchstens schwacher Wind.

## Neu in M3.7

- Neue Bodentexturen: Felder, Wiesen, Erde und Fels statt einfarbiger Fläche.
- Bäume (Laub und Nadel), Büsche und Gras, das sich im Wind bewegt. Piste, Rollwege und Anflug bleiben frei.
- Auf der Wiese platt gefahrene Grasbahnen statt Reifenstrichen.
- Einstellung „Vegetation“ (Aus/Niedrig/Mittel/Hoch). Bei ruckelndem Bild Niedrig oder Aus wählen.

## Neu in M3.6

- Piste mit mehr Bodendetail: Reifenabrieb an den Aufsetzzonen, Farbflecken im Gras, gelbe Randwimpel, Ölflecken auf dem Vorfeld.
- Funk-Klang: Klick und Rauschen beim Senden, Rauschen und Doppelton beim Empfang (Einstellung „Funk-Klang“).

## Neu in M3.5
- **Funkgerät** statt Befehlsrad: **Tab/LB** öffnet es unten rechts. Erst Kanal wählen (1 Tankwart, 2 Munition, 3 Reparatur, 4 Bodenpersonal), dann Befehl 1–4 (z. B. „Tankwagen rufen“, „Volltanken“, „Status?“). Antworten erscheinen im jeweiligen Kanal, mit kurzem Funk-Klang (Einstellungen → „Funk-Klang“).
- **Motor und Elektrik:** Kaltstart am Abstellplatz. Schalterpanel über dem Flug-Panel (Hauptschalter H, Pumpe P, Zündung L, Gemisch I, Anlasser K halten); in Arcade genügt eine Taste bzw. am Pad X.
- **Warnlampen** am Flug-Panel (Abriss, Fahrwerk, Kraftstoff, Motor, Bremse) statt Warntexten in der Bildmitte.
- **Interaktionshilfen** (Ring, Pfeil, Beschriftung) an Tankstutzen, MG-Klappen, Schlauchtrommel und Kisten; abschaltbar in den Einstellungen.
- **Tastenbelegung** als eigene Seite im Menü; Tutorial mit Schritt „Motor anlassen“.

## Neu in M3.4
- **Einstellungen** neu geordnet (Beschriftung links, Regler rechts) und **Anzeige:** Vollbild / Rahmenloses Fenster / Fenster, Fenstergröße, V-Sync.
- **Tutorial** in neuer Reihenfolge: erst am Boden tanken, MG laden, einsteigen, Startklappen setzen – dann Start, Fliegen, Zielen, Landung mit Fahrwerk und Landeklappen, Abstellplatz.
- **Strömungsabriss:** kein Bildwackeln mehr (Einstellungen → „Kamera-Rütteln“), stattdessen ein Summer, der schneller und lauter wird, je näher der Abriss ist; Controller vibriert leicht (Einstellungen → „Controller-Vibration“).
- **Flugplätze:** Piste 1.300 m lang und 60 m breit, Rollwege sichtbar, Randsteine, Flaggen, Lande-T, Windsäcke, Hecke und Zaun, Flugleitung mit Funkmast, Schuppen.

## Neu in M3.3
- **Sound:** Motor (V12-Reihenmotor, Leerlauf/Mitte/Vollgas überblendet) nach Gas und Fahrt, Fahrtwind, Fahrwerk, Klappen, Aufsetzen, Bauchlandung, MG-Feuer (auch Gegner, räumlich, Doppler beim Vorbeiflug), Treffer, Explosion, Brand, Notausstieg, Schritte, Tankwagen, Pumpe, Kisten, MG-Klappe, Gurt, Werkzeug, Ein-/Aussteigen, Alarm (Rotorsirene oder Glocke, Einstellungen → „Alarmton“), Wind/Vögel, Menü-Klänge. Alle Klänge selbst erzeugt (lizenzfrei, CC0).
- **Lautstärkeregler** im Einstellungsmenü: Gesamt, Motor, Waffen, Umgebung, Menü/UI (Pfeile links/rechts). Cockpit-Ansicht klingt gedämpft.
- **Hauptmenü** zeigt den Flugplatz mit Hallen, Tanklager, Bunker, Wagen und abgestellten Flugzeugen.
- **Tutorial am Controller:** View-Taste **halten** = Schritt überspringen, Menu-Taste → Pausenmenü → „Tutorial beenden“. Die Tutorial-Karte zeigt die Symbole des benutzten Geräts.

## Neu in M3.2
- **Hauptmenü** bei jedem Start: Tutorial (mit Fortschritt), Freies Spiel, Einstellungen (Realismus Flug, Bodenbetrieb, KI-Stufe, Radar, Maus-Empfindlichkeit), Steuerung, Beenden – Maus, Pfeile + Enter oder Stick + A/B. **Im Spiel: Esc bzw. Menu-Taste = Pausenmenü** (gibt die Maus frei). Neustart auf der Piste am Controller nur noch über das Menü (Tastatur R).
- **Geführtes Tutorial:** über das Hauptmenü oder **„Tutorial starten.bat“** (Option `--tutorial`). 7 Schritte: Starten, Fliegen, Zielen auf ein Übungsziel (schießt nicht), Notausstieg, Landen, Abfertigen, Abschluss. **F6** Schritt überspringen (früher F8), **F7** beenden.
- **Neue Oberfläche:** feste Bildschirmzonen, Ruhezustand ohne Waffen-/Schadensanzeige (erscheint im Kampf oder bei Änderungen), Warnungen oben Mitte, Epochen-Gestaltung (Elfenbein/Messing/Oliv, Schrift Oswald).
- **Tasten-Leiste** unten Mitte: die gerade sinnvollen Tasten als Symbole, automatisch Tastatur oder Xbox-Controller.
- **F1** ist jetzt eine übersichtliche Tafel je Kontext (Tastatur und Controller nebeneinander) und öffnet nicht mehr automatisch.

## Neu in M3.1
- **KI-Mechaniker und Wagen weichen aus:** Wegsuche um Flugzeuge, Wagen, Hallen und laufende Propeller; Wagen bremsen vor Hindernissen und Personen im Fahrweg.
- **Natürlichere Haltung:** In Ruhe hängen die Arme am Körper; Arbeiten und Einsteigen greifen nach vorn.
- **Schnellere Abfertigung:** Tank- und Munitionswagen warten an den Abstellplätzen (mit 2 KI-Helfern ca. 1:30 min).
- **Gebäude:** Alle Hallen sind jetzt Modelle (keine grauen Klötze mehr); Tanklager und Bunker haben Kollision.

## Was ist neu (M3)
- **Start am Boden:** Du sitzt im Jäger am Abstellplatz von Platz Blau (50 % Treibstoff, volle Munition). Nach einem Abschuss steht eine neue Maschine am Abstellplatz (15 % Treibstoff, keine Munition), ohne Treibstoff springt der Motor nicht an.
- **Aussteigen und zu Fuß:** Im Stand **J** bzw. **Steuerkreuz ← 1 s halten**. Zu Fuß: WASD/linker Stick, Maus/rechter Stick, Shift/L3 Sprint, **E/A halten = arbeiten**, G/B ablegen, **F/Y einsteigen**, C/R3 Ego-Sicht, **Tab/LB = Funkgerät**.
- **Selbst abfertigen:** Schlauch am Tankwagen nehmen, am Tankdeckel ankoppeln (E halten), Pumpe läuft, danach abkoppeln. Kiste vom Munitionswagen nehmen, an der MG-Klappe E halten (Klappe, Gurt, Klappe). Reparatur light an den Servicepunkten.
- **Fahrzeuge:** Tankwagen und Munitionswagen selbst fahren (W/RT Gas, S/LT Bremse bzw. rückwärts, Leertaste/B Handbremse, J 1 s aussteigen).
- **KI-Bodenpersonal** (2 Mechaniker je Platz) versorgt gelandete Maschinen automatisch, fährt die Wagen und füllt den Tankwagen am Lager nach. Befehle über das Funkgerät.
- **Rote KI** startet und landet jetzt selbst auf Platz Rot und wird dort versorgt.
- **Alarmstart** alle 12–15 min oder sofort mit **F9**: Countdown, Zeitwertung, Bestzeit.
- **F1** zeigt die Belegung für Flug, zu Fuß und Fahren.
- Realismus-Stufe in `flugkern.cfg`: `[m3]` `bodenbetrieb="einfach"` / `"standard"` / `"authentisch"`.

## Selbsttest (bitte einmal ausführen)
Der Selbsttest prüft im echten Spiel Treffer und den Bodenbetrieb. Er dauert ca. **4 Minuten** und beendet sich dann selbst. Bitte nichts drücken, solange er läuft.
1. Rechtsklick auf Flugkern.exe → „Verknüpfung erstellen“.
2. Rechtsklick auf die Verknüpfung → „Eigenschaften“ → bei „Ziel“ hinten ` --selbsttest` anhängen, z. B.
   `"C:\Spiele\Flugkern\Flugkern.exe" --selbsttest`
3. Verknüpfung starten. Ablauf: Treffer in beide Richtungen (je 3 s), dann steigt die Figur am Abstellplatz aus, die KI-Mannschaft tankt und munitioniert die leere Maschine, die Figur lädt selbst ein MG und steigt ein, zuletzt startet ein roter Jäger.
4. Ergebnis: `%APPDATA%\Godot\app_userdata\Flugkern M2\logs\selbsttest_JJJJMMTT_HHMMSS.txt`. Die letzte Zeile muss **SELBSTTEST OK** lauten. Bitte diese Datei mitschicken.

## Logs (bei Problemen bitte mitschicken)
Alles unter `%APPDATA%\Godot\app_userdata\Flugkern M2\logs\` (Ordnername bleibt „Flugkern M2“):
- `godot.log`: Spielprotokoll mit Diagnosezeilen „Hitbox-Zonen 9 …“ je Flugzeug und „Diagnose Boden Platz …“ (Lager, Personal, Animationen, Modelle).
- `kampf_*.csv`: jeder Treffer.
- `selbsttest_*.txt`: Ergebnis des Selbsttests.

## Bitte zuerst ausprobieren
1. Selbsttest (oben).
2. Spiel starten, J 1 s halten (aussteigen), um die Maschine gehen, F1 lesen. Tab → Funkgerät, Kanal 1 Tankwart → „Tankwagen rufen“ und zusehen, wie die Mechaniker Tankwagen und Munitionswagen holen.
3. Selbst tanken: zum Tankwagen gehen, Schlauch nehmen (E), zum Tankdeckel (Rumpfmitte vor dem Cockpit), E halten.
4. Einsteigen (F), starten, einen Gegner abschießen oder abgeschossen werden, landen, zum gelben Abstellplatz rollen, abfertigen lassen.
5. F9 drücken (Alarmstart) und die Zeit schlagen.
6. Tankwagen fahren: Handbremse (Leertaste) darf ihn nie rückwärts rollen lassen.

Bekannt: Die KI-Mechaniker laufen ohne Wegsuche und dürfen durch Wagen und Flugzeuge hindurchgehen. Funkenbrand (Authentisch) wird nur gemeldet.

## Credits

Klänge mit Namensnennung (CC BY 4.0): „meadow-land summer ambience NL 140603_0262.wav“ von klankbeeld
(freesound.org/s/240108) und „Storm wind.wav“ von juskiddink (freesound.org/s/136287).
Alle übrigen fremden Klänge und Texturen sind CC0 (craigsmith/USC Sound Effects Archive, Irolan, Poly Haven).
Volumetrische Wolken (Test-Einstellung): „Sunshine Clouds 2“ von David House (Bonkahe),
github.com/Bonkahe/SunshineClouds2, MIT-Lizenz, Copyright (c) 2025 David House – Lizenztext in
`docs/asset_lizenzen.md` und im Paket `Flugkern_wolken.pck` (addons/SunshineClouds2/LICENSE).
