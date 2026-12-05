# Feedback M3.17 – Analyse (Test PO, 5.12.2026)

Quelle: docs/tester_logs/feedback_m3_17/ (7 F8-Berichte, RTX 3070, Controller, Flug Realistisch, Boden Standard, „Bodenpersonal: Nur auf Funk“).

**Bestätigt behoben (aus Bildern):** Strich am Boden aus 3.000 m nicht mehr sichtbar, Zoom- und Trimm-Anzeige vorhanden.

| # | Bericht | Befund | Analyse | Gruppe |
|---|---|---|---|---|
| G1 | munitions man bewegt sich nicht / nur einer läuft und arbeitet | Bei „Kompletter Ablauf“ arbeitet nur Mechaniker A (Tanken), B bleibt stehen | Munition war voll (1000/1000) → Munitionsauftrag sofort „erledigt“; B bekommt keine andere Aufgabe und es gibt keine verständliche Meldung | A |
| G2 | volle abfertigung hat garnicht funktioniert | „Voll abfertigen erledigt“ wird gemeldet, während noch getankt wird; danach bleibt Tankwagen stehen, Schlauch angekoppelt, kein Aufräumen; „Tankwagen wegschicken“ scheitert („erst abkoppeln“) | Abschlusslogik des kompletten Ablaufs wertet den sofort fertigen Munitionsauftrag als Gesamtende; Tank-Teilauftrag verliert seine Aufräum-Schritte (detach, zurückfahren) | A |
| G3 | respawn aber npcs stehen noch immer rum | Neue Maschine nach Notausstieg: Aufträge 5–7 werden angelegt, Personal rührt sich nicht | Einstellung „Nur auf Funk“ – Aufträge hängen ohne Hinweis; PO-Erwartung klären | A |
| G4 | bäume springen | Bäume poppen beim Tiefflug sichtbar um | LOD-/Chunk-Wechsel der Vegetation ohne Überblendung | B |
| G5 | (alle Berichte) | Bildspitzen 17–21 ms, Ursache meist „Vegetation 8–13 ms“, Puffer voll (48 Spitzen/60 s); Start: Spitzen 50–100 ms in den ersten 10 s | Vegetationsaufbau läuft weiter im Hauptthread mit großen Portionen | B |
| G6 | flugzeug neigt immer nach links | Bei Vollgas im Steigflug (214 km/h IAS) rollt der Falke dauernd nach links | Motormoment/P-Faktor realistisch, aber ohne Seiten-/Quer-Trimmung lästig. Reale Maschinen: feste Querruder-Trimmkante für Reiseflug + Seitenrudertrimmung | B |
