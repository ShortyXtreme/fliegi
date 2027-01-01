# Feedback Flugkern M4.10

- **Datum:** 2026-12-28 13:33:13
- **Version:** M4.10
- **Ordner:** feedback/2026-12-28_13-33-13_flugzeug_soll_bei_aufprall_in_te/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> flugzeug soll bei aufprall in teile zersprinegen

## Kontext

- **Kontext:** Flug
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:11:05 (ohne Pausen 0:10:39)
- **Wetter:** Wind aus Nord, mäßig, böig (aus 018°, 4.3 m/s in 10 m, Stufe Normal, Seed 3994209160, Trend -14 %, Front bei 52 min (+43°, ×1.31))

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
- Atmosphäre/Schatten wirksam: Dunst auf 127 m: 2 km 13 %, 10 km 49 % (Godot-Nebel 6.8·10⁻⁵/m), Hügelschatten an, Schatten mittel 307 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 70 fps
- Mittel der letzten 60 s: 73.2 fps
- Minimum der letzten 60 s: 16.9 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 16, die längsten:
  - 59.1 ms bei Spielzeit 9:55: Ursache nicht markiert
  - 40.7 ms bei Spielzeit 10:39: Ursache nicht markiert
  - 39.7 ms bei Spielzeit 10:01: Vegetation 4.8 ms
  - 30.6 ms bei Spielzeit 10:37: Vegetation 6.4 ms
  - 30.2 ms bei Spielzeit 10:31: Ursache nicht markiert
  Ursachen (alle 16 Spitzen): nicht markiert 10, Vegetation 6

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 8.25 ms (CPU-Renderzeit 2.04 ms)
- viel Himmel im Bild (≥ 60 %): 5.48 ms über 243 s
- wenig Himmel im Bild (≤ 25 %): 7.62 ms über 519 s
- geschätzte Himmelskosten (Differenz): -2.14 ms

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
- Position: x 5019.9, y 111.8, z -3168.0 m
- Höhe: 112 m über NN, 4.4 m über Grund
- Geschwindigkeit: IAS 15 km/h, TAS 15 km/h, über Grund 0 km/h, Steigen +0.0 m/s, Mach 0.01
- Lage: Nick -4.9°, Roll +50.8°, Kurs 288°, Anstellwinkel -97.9°, Schiebewinkel +97.4°
- g-Last: 0.63 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 82.9 °C, Kühlerklappe 47 %, Zustand aus, Motor-Trefferpunkte 25 %
- Schalter: Hauptschalter an, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 203 von 360 l (56 %), links 37 l, rechts 166 l, LECK 1.50 l/s
- Munition: MG 792 / 1000
- Schadenszonen: engine 25 %, fuel_tank_L 0 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 55 %, tail 100 %, cockpit 0 %
- Pilot: tot, Zustand abgestürzt, ZERSTÖRT
- Fahrwerk eingefahren (0 %), Klappenstufe 0, Parkbremse aus, Räder am Boden 0
- Wind am Ort: aus 024°, 4.2 m/s waagerecht, +0.5 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 6167 m, Höhe 126 m, 12 km/h, Phase Rollen, Zelle 82 %
  - Rot 4 (Jäger T1 "Falke"): 6181 m, Höhe 125 m, 9 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 6233 m, Höhe 125 m, 10 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 6271 m, Höhe 125 m, 10 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 0

## Ton

- Aktive Stimmen: 3
- Zuletzt gespielt: crash (vor 1 s), explosion (vor 1 s), flak_shot (vor 1 s), flak_shot (vor 2 s), flak_shot (vor 3 s), building_hit (vor 3 s), flak_shot (vor 3 s), flak_burst (vor 3 s)
- Am häufigsten: building_hit ×380, building_hit_pending ×371, flak_shot ×305, flak_shot_pending ×291, flak_burst ×39, flak_burst_pending ×35

## Bodenaufträge

- Auftrag 2 refuel an Rot 1: Schritt „detach“, Rot-Mechaniker 1 (CrewCharacter), wartet: wartet: Propeller läuft
- Auftrag 4 refuel an Blau 2: Schritt „bring“, frei
