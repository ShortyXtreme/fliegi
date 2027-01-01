# Konzept: Lagetisch + Arbeitsplätze der Rollen (PO-Entscheidung 20.12.2026, Ortsänderung 21.12.2026)

> **PO-Änderung 25.12.2026 (ersetzt den Hallenplan unten):** Der Gefechtsstand zieht aus der Flugzeughalle in einen
> **Büro-Anbau hinten an der ersten Halle** (eigener Raum, Tür in der Hallen-Rückwand, niedrige Decke, Fenster). Die
> Halle bleibt ganz für Flugzeuge frei – die Maschinen stehen dort beim Start und nach jedem Neubau und werden
> hinausgeschleppt (Bodenmannschaft/Schlepper oder selbst am Spornrad). Im Anbau dazu Forschungstafel und
> Bewaffnungstafel mit Wunschliste (Werkstatt entscheidet). Umsetzung M4.9, siehe „Anbau-Plan“ unten.

> **PO-Änderung 21.12.2026 (ersetzt die Orts-Aufteilung unten):** Kein eigenes Gefechtsstand-Gebäude und keine verteilten
> Orte. **Alle Arbeitsplätze stehen in der ersten Halle** als Arbeitstische **rund um den Lagetisch** (Mitte). Die Halle
> bleibt Flugzeughalle: der Gefechtsstand ist ein **abgegrenzter Bereich** (hinterer Teil mit Holzboden, Bretterwand mit
> Durchgang und Regalen, Lampen); vorn bleibt Platz für eine Maschine, Wagen und Personal. Steckbrett am Durchgang.
> Alle übrigen Regeln (Steckbrett, Sichtbarkeit je Platz, große Entscheidungen am Lagetisch mit Abstimmung, Aufklärung
> steckt, Laufzettel) gelten unverändert. Die Tabelle „Aufteilung“ gilt nur noch für **Rolle ↔ Tätigkeit**; die Spalte
> „Ort“ ist durch den Hallenplan unten ersetzt.

> **M4.13 (PO 01.01.2027 „Büro übersichtlicher“, `docs/recherche_buero_ui.md`):** Jedes Pult hat dasselbe Schema –
> oben Kopfleiste (Platz, wer führt, 3–5 Kennzahlen mit Trendpfeil, `BueroKpis`), links Reiter (Blätter der Akte,
> Bild↑↓/LB RB), Mitte die Akte, rechts Detail/Vergleich zum markierten Feld (`BueroDetail`), darunter die Mappe mit den
> Vordrucken, unten Tastenleiste mit Erklärzeile (`BueroKeybar`). Forschung am Werkstattbüro als Ordner mit Karteikarten
> (`ResearchCatalog`, Skizzen `ResearchSketch`: Zustand, Kosten, Dauer, besser ▲/schlechter ▼ mit Zahlen, Vergleich mit
> V/X, Stammbaum); Schreibstube mit Engpässen (Reichweite aus Verbrauch), Fahrplan-Zeilen und „Kolonne anlegen“ in drei
> Schritten. Nur Oberfläche – Befehle weiter über `Workplace.request` → `ServerRequests`/`RoleService`.

## Grundsatz
- **Lagetisch** (3D-Planungstisch im Gefechtsstand) = gemeinsames Lagebild: jeder sieht dort alles, was die eigene Nation weiß. Dort finden nur **große Entscheidungen** statt.
- Tägliche Rollenarbeit an eigenen **Arbeitsplätzen** im Zeitstil – getrennt voneinander, aber **kurze Wege** (alles innerhalb ~150 m, kein ewiges Laufen).

## Aufteilung (Variante C, kompakt-gemischt)
| Rolle | Arbeitsplatz | Ort | Tätigkeit |
|---|---|---|---|
| Einsatzleiter | Lagetisch + Befehlstafel | Gefechtsstand (Mitte) | Schwerpunkte, Angriffe, Lagebesprechung leiten |
| Nachschub | Schreibstube: Kreidetafel Lager, Fahrtenbrett Kolonnen, Eingangskorb | Gefechtsstand (Nebenraum) | Kolonnen planen, Lager verteilen, Anforderungen bearbeiten |
| Aufklärung | Leuchttisch Luftbilder, Horchfunk-Empfänger | Gefechtsstand (Nebenraum) | Fotos auswerten, Funk abhören, Ziele bestätigen und **auf den Lagetisch stecken** |
| Platzleitung | Flugleitungsbaracke/Turm: Bauplan-Brett, Flak-Fernsprecher, Postenmeldungen | am Platz, nahe Gefechtsstand | Bauen/Reparieren, Flak, Posten |
| Werkstatt & Bodenpersonal | Werkstattbüro: Wartungstafel je Maschine, Zeichenbrett | in der Halle | Ausrüstung (Jabo), Reparaturen, Personal, Entwicklung |
| Piloten | Bereitschaftsraum: Einsatztafel | neben der Halle | Aufträge annehmen, Bericht nach Landung |

## Hallenplan (ab 21.12.2026, umgesetzt in Teil A)

Halle `hangar.glb`, Hallen-lokal: Breite x ±12 m, Tor vorn bei z = −9, Rückwand z = +9 (im Spiel öffnet das Tor nach Osten
zum Rollweg). Daten: `roles/workplaces.gd` (`Workplaces`), Aufbau: `ui/workplaces/gefechtsstand.gd`.

```
            Rückwand (z = +9)
  ┌────────────────────────────────────────────────┐
  │  Auswertung       Einsatztafel   LAGE-Tafel  Werkstatt- │
  │  Aufklärung       (Piloten, Bank)            büro       │
  │  (Leuchttisch,                                (Wartungs-│
  │   Empfänger)           ┌──────────┐           tafel,    │
  │                        │ LAGETISCH│           Zeichen-  │
  │  Schreibstube          └──────────┘           brett)    │
  │  Nachschub                                   Flugleitung│
  │  (Lagertafel,                                (Bauplan,  │
  │   Fahrtenbrett,                               Telefone) │
  │   Eingangskorb)                                         │
  │  Regale ═══════════╗ GEFECHTSSTAND ╔═══ Steckbrett ═══ │  ← Bretterwand z = +0,6, Durchgang 2,8 m
  │                                                         │
  │        frei: Maschine / Wagen / Personal (≈ 9,6 m tief) │
  └──────────────────────── Tor (z = −9) ──────────────────┘
```

- Lagetisch (2,4 × 1,5 m) in der Mitte (z = 4,7); kein Arbeitsplatz ist weiter als 9,5 m entfernt.
- Kollision: Bretterwand (zwei Teile), Regale, Lagetisch, je Pult eine Box, Steckbrett. Personal und Wagen betreten die
  Halle ohnehin nicht (die Halle ist als Ganzes Hindernis der Wegsuche); Abstellplätze liegen vor der Halle – unverändert.
- Die rote Nation bekommt dieselbe Aufstellung als Kulisse (ohne Papierkarte und Interaktion).

## Anbau-Plan (ab 25.12.2026, M4.9)

Hallen-lokal wie oben; der Anbau liegt hinter der Rückwand (z = +9 … +19,45), Innenraum x ±8,85, Decke 3,0 m.
Daten `roles/workplaces.gd`, Aufbau `ui/workplaces/office_annex.gd` + `gefechtsstand.gd`.

```
            Rückwand Anbau (z = 19,3): Fenster · Ofen · EINSATZTAFEL (Bank) · LAGE · FORSCHUNG · BEWAFFNUNG/Wunschliste
  ┌──────────────────────────────────────────────────────────┐
  │ Auswertung (Leuchttisch)  ▓                Werkstattbüro  │
  │ Aktenschrank             ┌──────────┐      Aktenschrank   │
  │ Fenster          Teppich │ LAGETISCH│ Lampen  Fenster     │
  │ Aktenschrank             └──────────┘      Aktenschrank   │
  │ Schreibstube (Schreibm.)                   Flugleitung    │
  │ Regale ═══  Garderobe  ┌Tür┐ Steckbrett ═══ Regale        │
  └────────────────────────┘   └──────────────────────────────┘  ← Hallen-Rückwand (z = 9), Tür |x| < 1,1 m
                         Halle (frei für zwei Maschinen: vorn links, hinten rechts)
```

- Pulte mit dem Rücken zur Wand (Tafeln hängen an der Wand), KI-Figur auf dem Stuhl, wenn die KI die Rolle hält.
- Lampen: Hängelampen am Deckenbalken über dem Lagetisch, Tischlampen auf den Pulten, Wandarme an Tafeln und Tür.
- Kollision: Wände (mit Fenstern), Regale, Schränke, Ofen, Lagetisch, Pulte, Steckbrett; Tests prüfen, dass sich keine
  Boxen überlappen und nichts in die Halle ragt.

## Rollenwahl
**Steckbrett am Eingang des Gefechtsstands:** Namensschild zu einer Rolle hängen (übernehmen) bzw. abnehmen (abgeben). Freie Rollen tragen ein „KI“-Schild. Jeder sieht auf einen Blick, wer was macht.
**M4.7 (PO 23.12.):** Die Partie beginnt zu Fuß vor dem Steckbrett. Eine freie Rolle lässt sich auch **am Arbeitsplatz holen**
(„Namensschild hierher holen“ – das Schild wandert sichtbar ans Brett), zurückhängen ebenso. Unter den Haken hängt der
**Übergabezettel** („Während ich fliege: wie bisher / sparsam / aggressiv“), nur für Rolleninhaber.

## Zusammenarbeit
1. **Aufklärung steckt:** Bestätigte Ziele erscheinen erst auf dem Lagetisch, wenn sie gesteckt werden (Rolleninhaber oder Melder-KI).
2. **Laufzettel/Telefon:** Anforderungen zwischen Arbeitsplätzen als Schein in den Eingangskorb der zuständigen Rolle (z. B. Werkstatt → Nachschub: Bomben). KI-Rollen bearbeiten automatisch.
3. **Große Entscheidungen nur am Lagetisch, gemeinsam:** Großangriff, Forschungsrichtung, Schwerpunkt-Wechsel, Kapitulation/Waffenstillstand. Glocke ruft zur Lagebesprechung; anwesende Rolleninhaber stimmen ab, abwesende vertritt die KI; Einsatzleiter entscheidet bei Gleichstand.
4. **Jeder sieht nur seinen Teil** am Arbeitsplatz (Nachschub: Lager, keine Feindlage; Werkstatt: Maschinen, keine Fabriken). Gesamtbild nur am Lagetisch.

## Epochen
Laufzettel + Feldtelefon → Fernschreiber/Rohrpost → Funk + Radar-Plot am Lagetisch (Meldungen schneller, weniger Laufen). An Forschung/Einsatzleiter-Upgrade gekoppelt.

## Umsetzungsstand Teil A (Branch gefechtsstand)

| Regel | Umsetzung | Test (`tests/suites/roles/test_gefechtsstand.gd`) |
|---|---|---|
| Steckbrett | `PegBoard` (Logik, nur `RoleService.request_take/release`), `PegBoardVisual` (je Rolle Haken + Schild „KI“/„Spieler n“, Interaktion „Namensschild aufhängen/abnehmen“). Aufklärung ist in der Partie übernehmbar (`RoleService.extra_human_roles`, Vertragsstand ohne Gefechtsstand unverändert). Der Lagetisch hat kein „Übernehmen“ mehr. | `test_peg_board_roleservice`, `test_peg_board_visual_interaction` |
| Rahmen Arbeitsplatz | `Workplace` (Pult/Tafel/Requisiten, Kollision, Interactable, Kamera-Schwenk, `content()`/`request()`), `WorkplacePanel` (Kreidetafel + Aktenmappe im Zeitstil `PeriodTheme`), `WorkplaceContext` (RoleTabs ohne Karte). | `test_workplace_daily_and_big_only_at_table` |
| Sichtbarkeit je Platz | `Workplaces.CATEGORIES` + `lines()`: Nachschub Lager/Kolonnen/Betriebe; Aufklärung Feindziele/Luftlage; Platzleitung Schäden/Bauliste/Luftlage; Werkstatt Maschinen + Platz-Lager; Piloten Schwerpunkte/Luftlage; Lagetisch alles. | `test_visibility_per_workplace` |
| Große Entscheidungen nur am Lagetisch | `Council` (Lagebesprechung): Großangriff, Forschungsrichtung, Schwerpunkt-Wechsel (Schwerpunkt 1), Waffenstillstand, Kapitulation. Glocke = Funk an alle. Anwesend = am Lagetisch (`set_present`); abwesende/freie Rollen vertritt die KI sofort (mit Begründung); Frist 90 s; Gleichstand → Stimme des Einsatzleiters. Einzelspiel: Entscheidung im nächsten Sim-Schritt. KI-Einsatzleiter/Werkstatt-KI stellen große Entscheidungen zur Abstimmung, sobald Menschen Rollen halten. Arbeitsplätze lehnen große Befehle ab. | `test_council_single_player_no_wait`, `test_council_presence_deadline_and_tie`, `test_council_capitulation_ends_match`, `test_council_server_only_and_routing`, `test_lagetisch_shows_only_big_decisions` |
| Aufklärung steckt | `ReconPins`: Lagetisch-Figuren und 2D-Karte zeigen Feindziele erst gesteckt; Mensch steckt an der Auswertung (`RoleCommand.PIN_TARGET`), Melder-KI nach 60 s; Startwissen steckt sofort. `IntelService` bleibt Quelle (KI, Kniekarte, Funk unverändert). | `test_recon_pins_table_display` |
| Laufzettel/Telefon | `Laufzettel` über `RequestBus`: Munition/Bomben, Flugbenzin (→ Nachschub), Instandsetzung (→ Platzleitung), Ziele stecken (→ Aufklärung); Korb am Pult (Zettel sichtbar), KI erledigt nach 20 s, Frist 180 s, Funkmeldung gesendet/erledigt/abgelehnt. | `test_laufzettel_ai_and_human` |
| Determinismus | nur SimClock-Zeit, feste Reihenfolgen, `to_array()` je Dienst (auch in `MatchSetup.to_array`). | `test_gefechtsstand_deterministic` |
| Aufbau in der Halle | freier Vorderteil, alles im Bereich, kurze Wege, 11 Interaktionspunkte. | `test_gefechtsstand_layout_in_hall` |

Bilder: `docs/screens_gefechtsstand/` (vorher: `gefechtsstand_vorher_*.png`, nachher: `gefechtsstand_nachher_*.png`),
erzeugt mit `tools/screenshot_gefechtsstand.gd`.

## Teil B – Ausbau der Arbeitsplätze (Aufgabenliste)

1. ✅ **M4.8 erledigt** (`AkteSupply`, Formblatt N 1: Säulen mit Mindestmarke als Regler, Verlaufskurve, Fahrtenbrett mit Fähnchen –
   Kolonne aus dem Kasten auf die Strecke ziehen, Steckreihenfolge → `SET_STORE_PRIORITY`, die Nachschub-KI beachtet sie;
   Kreidezahlen in der Halle nur für den Nachschub lesbar). **Schreibstube Nachschub:** Kreidetafel „Lager“ mit echten Kreidezahlen (nur für Nachschub lesbar, sonst verwischt),
   Fahrtenbrett mit Steckfähnchen je Kolonne (Abfahrt/Ankunft, Halt), Fahrplan ziehen statt Knopfliste, Prioritäten der
   Lager per Steckreihenfolge (`SET_STORE_PRIORITY`), Mindestbestände je Ware.
2. ✅ **M4.8 erledigt** (`AkteRecon`, Formblatt A 2: Leuchttisch mit Luftbild/Skizze und Lupe, Stecken/Verwerfen
   (`DISCARD_REPORT`, nur unsichere Meldungen), Horchfunk `RadioIntercept` (Quelle `RADIO_INTERCEPT`, Kolonnenfunk →
   unsichere Meldung), Zielkartei, Laufzettel „Aufklärungsflug“ an den Einsatzleiter). **Auswertung Aufklärung:** Leuchttisch mit Luftbildern der Aufklärungsflüge (Fotos aus `RECON_FLIGHT`), Lupe,
   Bestätigen/Verwerfen unsicherer Meldungen, Horchfunk-Empfänger (Quelle `RADIO_INTERCEPT`: abgehörte Sammelmeldungen),
   Zielkartei mit Alter/Zustand, Aufklärungsflug beim Einsatzleiter per Laufzettel anfordern.
3. ✅ **M4.8 erledigt** (`AkteField`, Formblatt P 4: Bauplan als Blaupause – Baukarte auf Bauplatz ziehen = Neubau,
   Schaden anklicken = Instandsetzung, Bauliste mit Fortschritt; Flak-Fernsprecher `SET_FLAK` (frei/halten/Sektoren, `FlakGun`
   fragt `RoleDesk.flak_allows`); Postenmeldungen als Zettel; Alarmstart-Glocke an der Flugleitung mit echter Aufnahme
   `alarm_bell`). **Flugleitung (Platzleitung):** Bauplan-Brett mit Bauplätzen als Grundriss (Ziehen = Bauauftrag), Flak-Fernsprecher
   (Feuerfreigabe/Sektoren), Postenmeldungen als Zettel, Alarmstart-Glocke.
4. ✅ **M4.8 erledigt** (Reparaturzeit je Maschine auf der Wartungskarte, Blatt „Zeichenbrett“ `AkteWorkshop` mit
   Vorschlag an die Lagebesprechung (`Council.PROPOSE`, Thema Forschung); Personal ausbilden ist im Vertrag nicht
   vorbereitet – plan_m4 Frage 10 „später, zusammen mit dem Anwerben“). **Werkstattbüro:** ~~Wartungstafel je Maschine (Zustand, Munition, Ausrüstung)~~ – M4.7: Betriebsakte „Formblatt W 3“
   (`OperationsFile`: Einsatzbereitschaft, Wartungskarte je Maschine mit Schadensriss, Platz-Lager als Säulen); offen:
   Reparaturzeit je Maschine, Zeichenbrett
   (Entwicklung, Forschungsvorschlag an die Lagebesprechung), Personal ausbilden (Entscheidungslog 22.11.).
5. ✅ **M4.8 erledigt** (`AkteBoard`, Formblatt F 1: Aufträge mit Kreide aus dem Staffelplaner, Kopfgelder,
   Begleitschutz, Anfragen mit Annehmen/Ablehnen auf dem Blatt, Bericht nach der Landung `RoleDesk.last_reports`).
   **Einsatztafel Piloten:** Aufträge mit Kreide (Sortie, Ziel, Sammelzeit), Bericht nach der Landung als Formular,
   Kopfgelder, Begleitschutz-Anfragen.
6. ✅ **M4.9 erledigt** (Stecknadel an frisch gesteckten Zielen 120 s, Melder-Figur 20 s neben dem vom Melder gesteckten Ziel). **M4.8:** Tischglocke als Ton (synthetisierter Messington `SynthBells`, läutet bei jeder Frage) und
   Stimmkarten der fünf Rollen am Tischrand (Rolle, Ja/Nein/Enthaltung, KI/Spielername, „?“ solange offen) –
   `Gefechtsstand.update_vote_cards`. **Lagetisch:** Abstimmung als sichtbare Szene (Glocke als Ton, Stimmkarten der Rolleninhaber auf dem Tisch),
   Stecknadeln/Fähnchen als eigene Figurenart für frisch gesteckte Ziele, Melder-Figur der KI.
7. ◐ **M4.9:** Zettel „Begleitschutz“ (Nachschub → Einsatzleiter) ergänzt; offen: Epochen Fernschreiber/Rohrpost, Zettel Ersatzteile (keine solche Ware in der Wirtschaft) und Personal (im Vertrag nicht vorbereitet). **M4.8:** Feldtelefon klingelt am Pult, sobald ein Zettel im Korb liegt (synthetisiert), Rückfrage-
   Zettel (`Laufzettel.QUERY`: bleibt → Frist neu, zurückziehen → Auftrag fällt weg), neue Zettelart Aufklärungsflug.
   **Laufzettel/Telefon:** Feldtelefon klingelt am Pult (Ton), Epochen Fernschreiber/Rohrpost → Funk (Forschung),
   weitere Zettelarten (Begleitschutz, Ersatzteile, Personal), Rückfrage-Zettel.
8. ◐ **M4.8 vorbereitet:** `ServerRequests` ist die eine Stelle Oberfläche → Server (Steckbrett, Arbeitsplatz-Befehle,
   Laufzettel, Lagetisch-Befehle, Frage, Stimme, Anwesenheit je Peer): offline direkter Aufruf, Client per `@rpc` an den
   Server, der mit dem echten Absender prüft und das Ergebnis zurückmeldet; Spielernamen auf Schildern/Stimmkarten
   (`ServerRequests.name_of`, Steam-Anbindung offen). **Mehrspieler:** `Council.vote`/`Laufzettel.answer`/Steckbrett als RPC (heute direkte Server-Aufrufe), Anwesenheit
   je Peer am Tisch, Namensschilder mit Spielernamen (Steam).
9. ✅ **M4.8 erledigt:** Angebot → Gegennation entscheidet (KI nach Lage, mit Menschen als eigene Abstimmung „Angebot
   annehmen?“); angenommen = 10 min Angriffsruhe (`Council.ceasefire_active`, SquadronPlanner plant keine Angriffe,
   Abwehr bleibt), Funk an beide. **Diplomatie:** Waffenstillstand ist heute nur ein Angebot (`Council.ceasefire_offered`); Annahme durch die
   Gegennation und Wirkung (Angriffsruhe) fehlen.
10a. ✅ **M4.8 erledigt** (mit den Punkten 1–5; Muster: bedienbare Stellen `AkteSpot`, mehrere Blätter je Akte).
    **Betriebsakte für die übrigen Plätze (M4.7, nach Freigabe des Werkstatt-Musters):** Nachschub = Lagerbestand als
    Säulen mit Mindestmarke und Verlaufskurve auf Millimeterpapier; Aufklärung = Zielkartei mit Foto und Datum;
    Flugleitung = Schadens- und Bauliste als Formblatt; Piloten = Einsatzbefehl. Heute zeigen sie ihre Meldungen als
    getipptes Formblatt (`OperationsFile`, Abschnitt `&"lines"`).
10. ◐ **M4.8:** Alarmglocke an der Flugleitung, Tischglocke und Stimmkarten, Kreidezahlen und wandernde Fähnchen;
    offen: Licht/Staub, Schreibmaschine, KI-Figuren an den Pulten, Weg-Hinweise. **Feinschliff Halle:** Licht/Atmosphäre (Fenster, Staub), Geräusche (Schreibmaschine, Funk), Figuren der KI-Rollen
    an ihren Pulten (sitzen/arbeiten), Weg-Hinweise am Boden.
