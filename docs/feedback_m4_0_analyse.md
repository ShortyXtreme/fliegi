# Feedback M4.0 – Analyse (kurzer Test PO, 13.12.2026)

Quelle: docs/tester_logs/feedback_m4_0/ (4 F8-Berichte, „Freies Spiel“ = Luftkampf 1 gegen 4, Controller) + mündlich.

| # | Befund | Analyse |
|---|---|---|
| H1 | „fahrzeug durch haus gefahren“, „steht in gebäude“, „kann nicht aus fahrzeug steigen“ | Am Platz stehen große, untexturierte braune Blöcke (Splitterschutzwälle/Unterstände aus W3) genau auf bzw. an den Wagen-Stellplätzen und neben dem Abstellplatz. Keine bzw. falsche Kollision: Tankwagen fährt hindurch, Spieler steht/fährt darin, Aussteigepunkt liegt im Block → Aussteigen unmöglich. |
| H2 | „tankwart gerufen fährt zu mir, anderes fahrzeug egal, hängt jetzt“ | Wagen bleibt an/in den Blöcken hängen; Stellplätze/Anfahrwege nicht mit den neuen Wällen abgestimmt. |
| H3 | Im „Freien Spiel“ steht oben links „Schutzphase · noch 75 min“ | M4-Partie-HUD (Partieuhr) erscheint auch außerhalb der Partie gegen Rot. |
| H4 | Runde beenden → das ganze Spiel schließt sich | Partieende/„Beenden“ muss ins Hauptmenü zurückführen, nicht die Anwendung beenden. |
| H5 | Im Hauptmenü funktioniert der Controller nicht | Fokus/Navigation im Hauptmenü per Pad fehlt (Regression; M3.15 hatte Pad A/B in Menüs). |

**Offen (PO 19.12.2026, später):** Nach Grafik-Schritt 2 wirkt der Boden zum Kartenrand/Horizont hin kantig und fleckig (siehe docs/screens_grafik/g2_nachher_hoehe_1500.png/_3000.png). Erst auf dem PC des Testers ansehen, dann beheben.
