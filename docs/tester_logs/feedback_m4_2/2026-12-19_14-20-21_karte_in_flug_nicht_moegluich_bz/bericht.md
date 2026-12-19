# Feedback Flugkern M4.2

- **Datum:** 2026-12-19 14:20:21
- **Version:** M4.2
- **Ordner:** feedback/2026-12-19_14-20-21_karte_in_flug_nicht_moegluich_bz/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe nein

## Text des Testers

> karte in flug nicht mögluich bzw so machen mit abfrage über funk für updates

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:08:13 (ohne Pausen 0:08:05)
- **Wetter:** Wind aus Ost, mäßig, böig (aus 069°, 5.2 m/s in 10 m, Stufe Normal, Seed 2018126751, Trend +24 %)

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
- Atmosphäre/Schatten wirksam: Dunst auf 373 m: 2 km 9 %, 10 km 36 % (Godot-Nebel 5.2·10⁻⁵/m), Hügelschatten an, Schatten mittel 1079 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 103 fps
- Mittel der letzten 60 s: 103.4 fps
- Minimum der letzten 60 s: 49.7 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 1, die längsten:
  - 24.6 ms bei Spielzeit 8:04: Ursache nicht markiert

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 5.37 ms (CPU-Renderzeit 1.66 ms)
- viel Himmel im Bild (≥ 60 %): 3.83 ms über 511 s
- wenig Himmel im Bild (≤ 25 %): 5.49 ms über 404 s
- geschätzte Himmelskosten (Differenz): -1.66 ms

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
- Position: x -13690.7, y 372.2, z 12520.4 m
- Höhe: 372 m über NN, 229.7 m über Grund
- Geschwindigkeit: IAS 485 km/h, TAS 494 km/h, über Grund 486 km/h, Steigen +17.8 m/s, Mach 0.41
- Lage: Nick +7.4°, Roll -46.1°, Kurs 162°, Anstellwinkel -0.5°, Schiebewinkel -0.1°
- g-Last: 2.21 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 0 %, Schütteln 0 %
- Motor: Gas 100 %, Drehzahl ≈ 2800 U/min, Leistung 100 %, Kühlmittel 84.7 °C, Kühlerklappe 61 %, Zustand läuft, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter an, Pumpe an, Zündung an, Gemisch reich
- Treibstoff: 150 von 360 l (42 %), links 75 l, rechts 75 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 089°, 7.6 m/s waagerecht, -0.5 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 15458 m, Höhe 558 m, 310 km/h, Phase Kampf · Verfolgen, Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 29394 m, Höhe 994 m, 185 km/h, Phase Kampf · Patrouille, Zelle 100 %
  - Rot 4 (Jäger T1 "Falke"): 30499 m, Höhe 125 m, 19 km/h, Phase Abgestellt, Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 31715 m, Höhe 621 m, 200 km/h, Phase Kampf · Patrouille, Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 0
