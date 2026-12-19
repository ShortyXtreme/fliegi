# Feedback Flugkern M4.2

- **Datum:** 2026-12-19 13:53:39
- **Version:** M4.2
- **Ordner:** feedback/2026-12-19_13-53-39_strasse_komisch/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe nein

## Text des Testers

> straße komisch

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:03:08 (ohne Pausen 0:02:57)
- **Wetter:** Wind aus Nord, mäßig, böig (aus 010°, 5.5 m/s in 10 m, Stufe Normal, Seed 3902259022, Trend -1 %, Front bei 98 min (+30°, ×1.22))

## Einstellungen

- Anzeigemodus: Vollbild
- Fenstergröße: 1920x1080
- V-Sync: An
- Realismus Flug: Realistisch
- Realismus Bodenbetrieb: Standard
- KI-Stufe: Rekrut
- Radar (Kreiskarte): Immer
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
- Atmosphäre/Schatten wirksam: Dunst auf 450 m: 2 km 8 %, 10 km 34 % (Godot-Nebel 5.0·10⁻⁵/m), Hügelschatten an, Schatten mittel 1088 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 95 fps
- Mittel der letzten 60 s: 98.2 fps
- Minimum der letzten 60 s: 11.5 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 13, die längsten:
  - 87.0 ms bei Spielzeit 2:21: Vegetation 5.6 ms
  - 79.7 ms bei Spielzeit 2:22: Vegetation 10.2 ms
  - 57.7 ms bei Spielzeit 2:23: Ursache nicht markiert
  - 43.4 ms bei Spielzeit 2:17: F8-Bericht
  - 36.2 ms bei Spielzeit 2:53: Ursache nicht markiert
  Ursachen (alle 13 Spitzen): nicht markiert 9, Vegetation 3, F8-Bericht 1

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 6.56 ms (CPU-Renderzeit 1.85 ms)
- viel Himmel im Bild (≥ 60 %): 16.00 ms über 61 s
- wenig Himmel im Bild (≤ 25 %): 9.10 ms über 74 s
- geschätzte Himmelskosten (Differenz): +6.90 ms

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
- Position: x -8635.7, y 448.7, z 7265.9 m
- Höhe: 449 m über NN, 290.1 m über Grund
- Geschwindigkeit: IAS 268 km/h, TAS 274 km/h, über Grund 245 km/h, Steigen +4.2 m/s, Mach 0.22
- Lage: Nick +3.5°, Roll +17.0°, Kurs 018°, Anstellwinkel -0.1°, Schiebewinkel +0.6°
- g-Last: 0.74 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 0 %, Schütteln 0 %
- Motor: Gas 100 %, Drehzahl ≈ 2657 U/min, Leistung 100 %, Kühlmittel 89.2 °C, Kühlerklappe 94 %, Zustand läuft, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 174 von 360 l (48 %), links 87 l, rechts 87 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 031°, 8.2 m/s waagerecht, -0.2 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 4 (Jäger T1 "Falke"): 23232 m, Höhe 125 m, 15 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 23250 m, Höhe 125 m, 20 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 23269 m, Höhe 125 m, 8 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 1 (Jäger T1 "Falke"): 23388 m, Höhe 127 m, 158 km/h, Phase Start, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 0
