# Feedback Flugkern M4.6

- **Datum:** 2026-12-23 15:19:18
- **Version:** M4.6
- **Ordner:** feedback/2026-12-23_15-19-18_hinter_der_tafel_drauf_zugreifen/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> hinter der tafel drauf zugreifen sollte nicht sein

## Kontext

- **Kontext:** Zu Fuß
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:02:51 (ohne Pausen 0:01:22)
- **Wetter:** Wind aus Nordost, mäßig, böig (aus 045°, 4.5 m/s in 10 m, Stufe Normal, Seed 1419982491, Trend -6 %)

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte, nur Arcade): Immer
- Kniekarte: eigene Position (nur Arcade): Aus
- Planungstisch: 3D-Kartentisch
- Drastische Darstellung: An
- Maus-Empfindlichkeit: 100 %
- Lautstärke Gesamt: 50 %
- Lautstärke Motor: 40 %
- Lautstärke Waffen: 40 %
- Lautstärke Umgebung: 40 %
- Lautstärke Menü/UI: 30 %
- Kamera-Rütteln: Aus
- Controller-Vibration: Leicht
- Hilfsmarkierungen: Aus
- Bodenpersonal (eigene Maschine): Nur auf Funk
- Funk-Klang: An
- Alarmton: Glocke
- Grafik-Voreinstellung: Benutzerdefiniert
- Kantenglättung: FSR2 nativ (100 %)
- Umgebungsverdeckung: Hoch
- Leuchten (Glow): An
- Schatten: Mittel
- Texturqualität: Hoch
- Vegetation: Hoch
- Wolken: Volumetrisch (Test)
- Wind: Normal
- g-Effekte (Grauschleier/Blackout): An
- Grafik wirksam: AA fsr2 (Skalierung 100 %), SSAO hoch, Glow an, Schatten mittel, Wolken volumetrisch, Renderer forward_plus
- Atmosphäre/Schatten wirksam: Dunst auf 146 m: 2 km 11 %, 10 km 45 % (Godot-Nebel 6.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 119 fps
- Mittel der letzten 60 s: 116.4 fps
- Minimum der letzten 60 s: 21.6 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 6, die längsten:
  - 46.4 ms bei Spielzeit 1:06: Ursache nicht markiert
  - 32.0 ms bei Spielzeit 1:22: Ursache nicht markiert
  - 25.7 ms bei Spielzeit 1:15: F8-Bericht
  - 24.9 ms bei Spielzeit 1:22: Ursache nicht markiert
  - 23.0 ms bei Spielzeit 1:22: Ursache nicht markiert
  Ursachen (alle 6 Spitzen): nicht markiert 5, F8-Bericht 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 7.39 ms (CPU-Renderzeit 1.35 ms)
- viel Himmel im Bild (≥ 60 %): 85.52 ms über 11 s
- wenig Himmel im Bild (≤ 25 %): 7.13 ms über 44 s
- geschätzte Himmelskosten (Differenz): +78.39 ms

## Hardware

- Betriebssystem: Windows 10.0.22631 (x86_64)
- Grafikkarte: NVIDIA GeForce RTX 3070 (NVIDIA)
- Treiber: NVIDIA 32.0.16.1664, API 1.4.351, Renderer forward_plus
- Anzeige-Server: Windows, Grafik-Treiber vulkan
- CPU: Intel(R) Core(TM) i7-10700 CPU @ 2.90GHz, 16 Kerne
- Arbeitsspeicher: 34.2 GB (frei 36.5 GB), Spiel belegt 0 MB
- Auflösung: Bildschirm 1920x1080, Fenster 1920x1080, Bild 1920x1080
- Godot: 4.7.2-stable (official)

## Spielerflugzeug

- Typ: Jäger T1 "Falke"
- Position: x -9062.0, y 144.1, z 9046.0 m
- Höhe: 144 m über NN, 1.7 m über Grund, am Boden
- Geschwindigkeit: IAS 8 km/h, TAS 8 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 179°, Anstellwinkel -154.2°, Schiebewinkel -134.6°
- g-Last: 1.01 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 76.7 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 179 von 360 l (50 %), links 90 l, rechts 90 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 043°, 2.2 m/s waagerecht, -0.4 m/s senkrecht

## Zu Fuß

- Position: x -9099.0, y 142.5, z 9011.8 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 218°
- Zustand: idle
- Trägt: nichts
- Blickziel: peg_command an Steckbrett (PegBoardVisual)
- Aktion: Namensschild aufhängen: Einsatzleiter
- Wind am Ort: aus 053°, 3.7 m/s waagerecht, +0.2 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 24743 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24762 m, Höhe 125 m, 12 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24781 m, Höhe 125 m, 13 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 24801 m, Höhe 125 m, 11 km/h, Phase Abgestellt, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 38 m
  - Mechaniker A: unterwegs, Auftrag 3, 48 m
  - Mechaniker B: bereit, 54 m
  - FuelTruck0 (FuelTruck): 18 km/h, Fahrer KI, 56 m
