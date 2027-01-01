# Feedback Flugkern M4.10

- **Datum:** 2026-12-28 13:24:42
- **Version:** M4.10
- **Ordner:** feedback/2026-12-28_13-24-42_schleppper_bleibt_haengen_desweg/
- **Screenshot:** screenshot.png (1920x1080)
- **Spiel pausiert:** beim Drücken nein, während der Eingabe ja (F8 hält das Spiel an)

## Text des Testers

> schleppper bleibt hängen deswegen fliegr in munitions wagen

## Kontext

- **Kontext:** Zu Fuß
- **Szene:** Main (res://world/main.tscn)
- **Welt:** Gelände (TerrainWorld)
- **Szenario:** Partie gegen Rot (Kriegswirtschaft, 4 KI-Maschinen Rot), KI-Stufe Rekrut
- **Steuerungsmodus:** Realistisch, Maus-Zielsteuerung an
- **Realismusstufe:** Flug Realistisch, Bodenbetrieb Standard
- **Eingabegerät zuletzt:** Controller
- **Spielzeit seit Partiestart:** 0:02:34 (ohne Pausen 0:02:26)
- **Wetter:** Wind aus Nord, mäßig, böig (aus 017°, 4.6 m/s in 10 m, Stufe Normal, Seed 3994209160, Trend -14 %, Front bei 52 min (+43°, ×1.31))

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
- Atmosphäre/Schatten wirksam: Dunst auf 146 m: 2 km 12 %, 10 km 46 % (Godot-Nebel 6.2·10⁻⁵/m), Hügelschatten an, Schatten mittel 302 m, Wolkenschatten an (volumetrisch, Wetterkarte), Hex-Tiling A + B
- Tastenbelegung geändert: nein (Standard)

## Bildrate

- Aktuell: 73 fps
- Mittel der letzten 60 s: 103.1 fps
- Minimum der letzten 60 s: 28.8 fps (kürzester Einzelframe-Wert je Sekunde)
- Physik: 60 Hz, Zeitfaktor 1.00
- Bild-Spitzen (60 s, ≥ 2,2 × Mittel): 51, die längsten:
  - 34.7 ms bei Spielzeit 1:57: Ursache nicht markiert
  - 33.6 ms bei Spielzeit 2:00: Ursache nicht markiert
  - 33.1 ms bei Spielzeit 1:45: Ursache nicht markiert
  - 32.3 ms bei Spielzeit 2:25: Ursache nicht markiert
  - 31.5 ms bei Spielzeit 2:25: Ursache nicht markiert
  Ursachen (alle 51 Spitzen): nicht markiert 51

## Himmel

- Stufe Hoch: Wolken in halb Auflösung, 64 Schritte
- GPU-Bildzeit gleitend: 9.64 ms (CPU-Renderzeit 1.50 ms)
- viel Himmel im Bild (≥ 60 %): 7.45 ms über 100 s
- wenig Himmel im Bild (≤ 25 %): 9.10 ms über 407 s
- geschätzte Himmelskosten (Differenz): -1.65 ms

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
- Position: x -9062.0, y 144.1, z 8990.0 m
- Höhe: 144 m über NN, 1.7 m über Grund, am Boden
- Geschwindigkeit: IAS 10 km/h, TAS 10 km/h, über Grund 0 km/h, Steigen -0.0 m/s, Mach 0.01
- Lage: Nick +12.5°, Roll +0.0°, Kurs 180°, Anstellwinkel -174.7°, Schiebewinkel -159.6°
- g-Last: 0.94 g, Pilot: Grau 0 %, Blackout 0 %, Redout 0 %; Abriss 100 %, Schütteln 0 %
- Motor: Gas 0 %, Drehzahl ≈ 0 U/min, Leistung 0 %, Kühlmittel 74.3 °C, Kühlerklappe 25 %, Zustand aus, Motor-Trefferpunkte 100 %
- Schalter: Hauptschalter aus, Pumpe aus, Zündung aus, Gemisch reich
- Treibstoff: 179 von 360 l (50 %), links 89 l, rechts 89 l
- Munition: MG 1000 / 1000
- Schadenszonen: engine 100 %, fuel_tank_L 100 %, fuel_tank_R 100 %, wing_L 100 %, wing_R 100 %, tail 100 %, cockpit 100 %
- Pilot: unverletzt, Zustand fliegt
- Fahrwerk ausgefahren (100 %), Klappenstufe 0, Parkbremse an, Räder am Boden 3
- Wind am Ort: aus 020°, 2.8 m/s waagerecht, +0.3 m/s senkrecht

## Zu Fuß

- Position: x -9067.5, y 142.5, z 9048.9 m (0.0 m über Grund)
- Geschwindigkeit: 0.0 km/h, Blickrichtung 187°
- Zustand: idle
- Trägt: nichts
- Wind am Ort: aus 016°, 5.1 m/s waagerecht, -0.1 m/s senkrecht

## In der Nähe

- **KI-Flugzeuge (bis 40 km, ganze Karte):** 4
  - Rot 1 (Jäger T1 "Falke"): 24746 m, Höhe 125 m, 11 km/h, Phase Rollen, Zelle 100 %
  - Rot 4 (Jäger T1 "Falke"): 24754 m, Höhe 125 m, 14 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 2 (Jäger T1 "Falke"): 24801 m, Höhe 125 m, 14 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
  - Rot 3 (Jäger T1 "Falke"): 24834 m, Höhe 125 m, 8 km/h, Phase Abgestellt · wartet auf Auftrag (Staffelplaner), Zelle 100 %
- **Bodenpersonal und Fahrzeuge (bis 1.5 km):** 4
  - Mechaniker A: bereit, Auftrag 3, 11 m
  - AmmoCart0 (AmmoCart): 0 km/h, Fahrer keiner, 13 m
  - FuelTruck0 (FuelTruck): 0 km/h, Fahrer keiner, 15 m
  - Mechaniker B: bereit, 18 m

## Ton

- Aktive Stimmen: 0
- Zuletzt gespielt: hatch (vor 22 s), engine_catch (vor 24 s), starter_whine (vor 25 s), switch (vor 25 s), enter (vor 25 s), hatch (vor 36 s), enter (vor 39 s), crew_mumble_2 (vor 42 s)
- Am häufigsten: enter ×4, hatch ×2, pump ×2, radio_static ×1, truck_start ×1, crew_mumble_2 ×1

## Bodenaufträge

- Auftrag 1 refuel an Blau 1: Schritt „bring“, frei (nur auf Funk)
- Auftrag 2 refuel an Rot 1: Schritt „detach“, Rot-Mechaniker 1 (CrewCharacter), wartet: wartet: Propeller läuft
- Auftrag 3 refuel an Blau 2: Schritt „pump“, Mechaniker A (CrewCharacter)
