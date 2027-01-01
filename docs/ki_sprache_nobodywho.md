# KI-Sprache mit NobodyWho – Prüfung und Prototyp

Stand: 01.01.2027 · Branch `ki-sprache` · PO-Freigabe: `docs/entscheidungen.md` (01.01.2027 „NobodyWho prüfen“)

Keine Rechtsberatung. Die Lizenzbewertung unten beruht auf dem Lizenztext und den Aussagen der Hersteller; vor
einem Verkauf sollte sie jemand mit Rechtskenntnis bestätigen.

## 1. Was heruntergeladen wurde

Ordner außerhalb des Repos: `/home/claude/downloads/nobodywho/` (nichts darin mit einem Interpreter ausgeführt).

| Datei | Quelle | Größe | SHA-256 |
|---|---|---|---|
| `nobodywho-godot-v14.0.0.zip` (Godot v14.0.0, 10.12.2026) | github.com/nobodywho-ooo/nobodywho, Release `nobodywho-godot-v14.0.0` | 367 009 552 B | `d41a140c9294a0ee2b1cfb108f64e8ffce890c9ac89b6df63fe3b767af6e984e` |
| daraus `libnobodywho-godot-x86_64-pc-windows-msvc-release.dll` | Zip | 145 620 992 B | `a3a489a4a224cf043bbf044ff28d7d349246f38464a08c9e038abf2ff5e9a48b` |
| daraus `libnobodywho-godot-x86_64-unknown-linux-gnu-release.so` | Zip | 150 055 136 B | `46335ed9f19ca0b724328cc4ee9c926b5cfa87460ef958cac6422637114df6c3` |
| daraus `nobodywho.gdextension` | Zip | 2 256 B | `345b3b42fee357f4018f5cefb65f36fb674d143eb8c6caf239898b282b2973e8` |
| daraus `LICENSE` (EUPL-1.2, gleich dem Repo-Text) | Zip | 13 827 B | `6fc9e709ccbfe0d77fbffa2427a983282be2eb88e47b1cdb49f21a83b4d1e665` |
| Quelltext (nur gelesen, flacher Git-Klon) | github.com/nobodywho-ooo/nobodywho, `main` @ `93e5ea2` (28.12.2026) | – | – |

**Sprachmodell: nicht heruntergeladen.** `huggingface.co` ist durch die Netzwerkregeln dieser Sitzung gesperrt
(Proxy: „connect_rejected, HTTP 403“). Nicht umgangen. Für den Download müssten **`huggingface.co`** und der
Datei-CDN von Hugging Face (Weiterleitungsziel, derzeit **`cas-bridge.xethub.hf.co`** bzw. **`cdn-lfs.hf.co`**)
freigegeben werden. Alles, was unten zu Antwortzeit/VRAM steht, ist deshalb **geschätzt, nicht gemessen**.

## 2. Lizenz

### 2.1 Plugin: EUPL-1.2

- **Nutzung in einem verkauften, geschlossenen Spiel ist erlaubt.** Der Hersteller schreibt im README ausdrücklich:
  „You may use it in proprietary and commercial projects, free of charge … don't make a proprietary fork of
  NobodyWho.“ Er stützt sich auf die EU-Kommission: Verlinken/Einbinden eines Programms erzeugt nach EU-Recht kein
  abgeleitetes Werk (EUPL-Leitfaden „Licence compatibility, permissivity, reciprocity and interoperability“).
- **Offenlegung nur des Plugins, nicht des Spiels.** Das Copyleft (Art. 5) greift nur für das „Werk“ (das Plugin) und
  dessen Bearbeitungen. Unser GDScript ruft es über die GDExtension-Schnittstelle auf und bleibt unser Eigentum.
- **Pflichten bei Weitergabe (Art. 5), wenn wir die unveränderte DLL mitliefern:**
  1. Lizenztext EUPL-1.2 und alle Urheber-/Lizenzhinweise beilegen (`LICENSE` im Ordner der DLL + Eintrag in den
     Lizenzhinweisen des Spiels).
  2. Quelltext bereitstellen **oder** auf ein frei zugängliches Repository verweisen, solange wir verteilen
     (Verweis auf github.com/nobodywho-ooo/nobodywho mit genauer Version/Tag reicht; sicherer: eigenen Spiegel des
     Tags bzw. Quell-Zip aufbewahren, falls das Original verschwindet).
  3. **Keine zusätzlichen Bedingungen** auf das Plugin legen: unsere EULA darf für die DLL z. B. kein
     Rückentwicklungs- oder Weitergabeverbot aussprechen (Klausel „gilt nicht für Drittkomponenten unter eigener
     Lizenz“ aufnehmen).
  4. Ändern wir den Plugin-Quelltext (z. B. eigener Build), müssen die Änderungen unter EUPL offen sein und als
     geändert (mit Datum) gekennzeichnet werden. Ein Build **ohne Quelltextänderung, nur mit anderen
     Cargo-Schaltern**, ist keine Bearbeitung – Quellverweis auf Tag + Build-Befehl reicht.
- **Achtung, K.-o.-Kandidat für die fertige Binärdatei: GPL-3.0 im Vorab-Build.** Die Release-Bibliotheken enthalten
  die Sprachausgabe „Kokoro“ mit **espeak-ng (GPL-3.0-or-later)** – standardmäßig eingeschaltet (Cargo-Feature
  `kokoro`; in der Linux-`.so` sind die espeak-ng-Quellpfade sichtbar). GPL-3 ist erheblich strenger (Streit, ob ein
  dynamisch geladenes GPL-Modul das ganze Programm erfasst; Steam-/Konsolen-Bedingungen). **Wir brauchen Kokoro
  nicht.** Der Hersteller nennt den Ausweg selbst: `cargo build -p nobodywho-godot --release --no-default-features`.
  ⇒ **Bedingung für die Auslieferung: eigener Build ohne `kokoro`** (Windows x64, im Projektleiter-Build oder CI;
  Rust + Vulkan-SDK nötig). Die Vorab-DLL nur für Versuche im Haus verwenden, nicht ausliefern.
- Weitere Bestandteile in der Binärdatei (aus `Cargo.toml`): llama.cpp (MIT), godot-rust (MPL-2.0, dateiweises
  Copyleft – unverändert unkritisch), ONNX Runtime (MIT), Python-/Bash-Sandkästen `monty`/`bashkit`. Eine
  gesammelte Drittlizenz-Liste liegt dem Release **nicht** bei – beim eigenen Build mit `cargo about`/`cargo
  license` erzeugen und in die Lizenzhinweise aufnehmen.

### 2.2 Sprachmodell

| Kandidat (offizielle Herstellerseite) | Lizenz | Datei | Größe | Deutsch | Bewertung |
|---|---|---|---|---|---|
| `Qwen/Qwen2.5-1.5B-Instruct-GGUF`, `qwen2.5-1.5b-instruct-q4_k_m.gguf` | Apache-2.0 | GGUF Q4_K_M | 1,12 GB | brauchbar, einfache Sätze | **Empfehlung** (knapp über 1 GB; Q3_K_M 0,92 GB als kleinere Wahl) |
| `Qwen/Qwen2-0.5B-Instruct-GGUF`, `qwen2-0_5b-instruct-q4_k_m.gguf` | Apache-2.0 | GGUF Q4_K_M | 0,40 GB | schwach, oft holprig/englisch | nur als „Sparmodell“ für schwache Rechner |
| Gemma-Familie (Google) | eigene Gemma-Bedingungen (nicht Apache; Nutzungsregeln weiterreichen) | – | – | gut | nur nach eigener Lizenzprüfung |

Apache-2.0-Pflichten bei Weitergabe des Modells: Lizenztext + `NOTICE` (falls vorhanden) beilegen, Änderungen
kennzeichnen (wir ändern nichts). Keine Namensnutzung „Qwen“ als Werbung. Das Modell gehört **nicht** ins Repo und
**nicht** in eine `.pck`.

## 3. Technik

| Punkt | Befund | Quelle |
|---|---|---|
| Godot-Kompatibilität | `compatibility_minimum = 4.6`; gebaut gegen API 4.6, läuft unter **4.7.2** (geprüft: „Initialize godot-rust (API v4.6 …, runtime v4.7.2 …)“) | Test hier |
| Windows-Binärdatei | vorhanden: x86_64 (146 MB) + arm64; dazu `.pdb` (40 MB, nicht ausliefern) | Zip |
| Größe | DLL ≈ 146 MB (mit Kokoro/ONNX/Sandkästen; ohne Kokoro etwas kleiner, Schätzung 120–140 MB) + Modell 0,4–1,1 GB | Zip |
| Paketgrenze 30 MB | GDExtension-Bibliotheken liegen **nicht** in der `.pck`, sondern neben der `.exe`. Die Grenze wird nicht berührt, **sofern** die DLL nicht mitexportiert wird (siehe §5) | Godot-Export |
| Laden zur Laufzeit | `GDExtensionManager.load_extension(<absoluter Pfad>.gdextension)` aus einem Ordner **außerhalb** von `res://` funktioniert: 53 ms auf dem 2-Kern-Rechner, alle Klassen (`NobodyWhoChat`, `NobodyWhoModel`, `NobodyWhoTool`, `NobodyWhoSamplerPresets` …) registriert | Test hier |
| Fehlerpfad | fehlendes Modell → `create()` liefert `null` + Fehlermeldung, kein Absturz (10 ms) | Test hier |
| Netzwerk | nur bei `hf://…`-Pfaden bzw. `"auto"` (Download-Cache). Mit lokalem Dateipfad kein Netzverkehr; ONNX-Telemetrie ausgeschaltet | Quelltext `core/src/huggingface.rs`, `onnx.rs` |
| GPU | Vulkan (ggml-vulkan), eigenes Vulkan-Gerät neben unserem Forward+-Renderer; `use_gpu: false` für CPU. Seit v14 passt es die Auslagerung so an, dass ≥ 512 MiB VRAM frei bleiben | Doku `chat.md`, CHANGELOG |
| CPU-Rückfall | ja, jede Funktion läuft ohne GPU; Threads = Zahl der Leistungskerne, `n_threads` einstellbar | Doku |
| Nebenläufigkeit | `create`/`ask` sind asynchron (eigener Rust-Thread), der Spiel-Thread blockiert nicht | Doku |
| Einschränkung | Werkzeug-Aufrufe ohne Zeitlimit; **wir nutzen keine Werkzeug-Aufrufe**, sondern JSON-Schema-Zwang (`constrain_with_json_schema`) – das Modell kann dann nur einen Eintrag aus unserer festen Liste ausgeben | Doku `sampling.md` |

### 3.1 VRAM auf GTX 1660 (6 GB) – Schätzung

| Posten | Qwen2.5-1.5B Q4_K_M | Qwen2-0.5B Q4_K_M |
|---|---|---|
| Gewichte | ≈ 1,0 GB | ≈ 0,4 GB |
| KV-Cache bei `n_ctx = 1024` | ≈ 30 MB (28 Schichten × 2 KV-Köpfe × 128 × fp16) | ≈ 12 MB |
| Rechenpuffer Vulkan | ≈ 0,2–0,3 GB | ≈ 0,15 GB |
| **Summe KI-Sprache** | **≈ 1,3 GB** | **≈ 0,6 GB** |

Unser Spiel auf „Mittel“: nach den Einträgen im Änderungsprotokoll grob 2,5–3,5 GB (Schatten 4096², Texturen 1K,
volumetrische Wolken optional) – **nie gemessen**. Rest bei 1.5B: etwa 1–2 GB. Das passt, ist aber eng mit
volumetrischen Wolken und „Hoch“-Texturen. Folge: bei < 2 GB freiem VRAM automatisch CPU (`use_gpu: false`).

### 3.2 Antwortzeit und Ladezeit – Schätzung

Kurzantwort = ≈ 150 Prompt-Token (Systemtext + Lage) und ≤ 30 Antwort-Token.

| Rechner | 0.5B | 1.5B |
|---|---|---|
| GTX 1660, Vulkan | ≈ 0,1–0,2 s | ≈ 0,2–0,4 s |
| 6-Kern-CPU (Spieler ohne GPU-Rest) | ≈ 0,5–1 s | ≈ 1,5–3 s |
| dieser 2-Kern-Rechner (CPU) | ≈ 1,5–3 s | ≈ 4–8 s |
| Modell laden (SSD) | ≈ 0,3–1 s | ≈ 1–2 s (+≈ 1 s Vulkan-Anpassung) |

Nicht messbar hier, weil das Modell fehlt. Folge für den Entwurf: **Funkzeile nie auf das Modell warten lassen
länger als 2,5 s** – sonst kommt der Textbaustein (§4).

CPU-Last: Während einer Antwort belegt die Inferenz die Leistungskerne. Auf 4-Kern-Rechnern `n_threads = 2`,
damit Physik/Rendern nicht stocken. Auf dem 2-Kern-Rechner KI-Sprache nur mit GPU sinnvoll.

## 4. Einbau (nur Sprechschicht)

```
CrewRoster (Server, deterministisch) ──said(nation, pid, text, concept)──► MatchSetup._on_crew_said / CrewFigures
                                                                            │
                                                         KI-Sprache „An“?  ▼
                                                  CrewVoice.rephrase(Textbaustein + Lage) ──► Modell (async)
                                                                            │   ≤ 2,5 s, geprüft
                                                          Anzeige: Modelltext  oder  Textbaustein (Rückfall)
```

- **Entscheidungen bleiben bei CrewRoster/Rollen-KI.** Das Modell bekommt die schon gewählte Zeile als Inhalt und
  formuliert sie nur um. Der Inhalt (wer, was, warum) kommt aus der Simulation, nicht aus dem Modell.
- **Nichts fließt zurück:** kein SimRng, kein Zustand in `CrewRoster.to_array()`/Partie-Hash, `talk_log` bleibt der
  Textbaustein. Die Umformulierung gilt nur für die Anzeige auf diesem Rechner.
- **Prüfung der Modell-Ausgabe:** eine Zeile, ≤ 120 Zeichen, **keine Ziffern** (Realismus-HUD), kein Englisch-
  Verdacht, keine neuen Eigennamen außer dem Sprecher → sonst Textbaustein.
- **Befehle in natürlicher Sprache:** Texteingabe im Ansprechen-Menü. Zuerst ein fester Stichwort-Abgleich
  (ohne Modell), dann – bei An – das Modell mit JSON-Schema-Zwang `{"befehl": <eine der erlaubten Optionen>|"keiner"}`.
  Das Ergebnis wird gegen die **im Menü gerade erlaubten** Optionen geprüft und geht wie ein Tastendruck über
  `ServerRequests.crew_talk` – der Server prüft wie immer. Funkbefehle lassen sich mit derselben Funktion abbilden
  (Optionsliste = Einträge des Funkkanals); im Prototyp nur am Ansprechen-Menü angeschlossen.
- **Mehrspieler:** Server autoritativ. Das Modell läuft nur beim jeweiligen Spieler; Umformulierungen sind rein
  kosmetisch und werden nicht übertragen; Befehle kommen als normale, geprüfte Anfrage an. Ein Spieler ohne
  KI-Sprache sieht die Textbausteine.

## 5. Verteilung

- **Eigener, optionaler Download „KI-Sprache“** (nicht im Grundspiel, nicht in einer `.pck`):
  `ki_sprache/nobodywho.gdextension`, `ki_sprache/<dll>`, `ki_sprache/LICENSE-EUPL-1.2.txt`,
  `ki_sprache/modell.gguf`, `ki_sprache/LICENSE-Modell.txt`, `ki_sprache/QUELLE.txt` (Tag + Quellverweis). Ablage
  neben der `.exe` oder in `user://ki_sprache/`. Größe ≈ 1,2–1,3 GB (1.5B) bzw. ≈ 0,55 GB (0.5B).
- **Nicht** unter `res://addons/` exportieren: liegt eine `.gdextension` im Projekt, lädt Godot sie bei jedem Start
  (146 MB RAM/Plattenplatz für alle). Stattdessen lädt `CrewVoice` sie erst, wenn die Einstellung „An“ ist.
- Die Bibliotheken (> 100 MB) kommen nicht ins Git-Repo (GitHub-Grenze 100 MB je Datei). Im Repo liegen nur die
  `.gdextension`-Vorlage, die Lizenz und diese Anleitung (`game/addons/nobodywho/`).
- **Abschaltbar:** Einstellung „KI-Sprache: Aus/An“, Standard **Aus**. Fehlt der Download, lädt das Modell nicht
  oder ist es zu langsam → stiller Rückfall auf die Textbausteine (Meldung einmal im Protokoll).

## 6. Ergebnis der Prüfung

Kein K.-o.-Grund für einen **Prototyp**. Für eine **Auslieferung** gibt es zwei harte Bedingungen:

1. **Eigener Build ohne `kokoro`** (GPL-3 espeak-ng raus) – die Vorab-DLL nicht ausliefern.
2. **Modell-Download freigeben** (Host `huggingface.co` + CDN) und echte Messungen auf GTX 1660 und einem
   CPU-Rechner machen, bevor die Einstellung im Menü sichtbar wird.

Prototyp-Umsetzung und Messwerte: §7.

## 7. Prototyp (Phase 2)

| Datei | Aufgabe |
|---|---|
| `game/ai/crewmates/crew_voice.gd` | Adapter `CrewVoice`: `rephrase()` (Zeitlimit 2,5 s, höchstens eine wartende Anfrage, gleiche Zeile nur einmal), `shown()` für Sprechzettel, `sanitize()`, `parse_command()`; `ensure()` legt den Knoten nur bei „An“ an |
| `game/ai/crewmates/crew_voice_backend.gd` | Schnittstelle (nur Text) |
| `game/ai/crewmates/crew_voice_nobodywho.gd` | echtes Plugin: Ordnersuche, `load_extension`, nur lokale `.gguf`, `n_ctx` 1024, Regex-Zwang `LINE_REGEX`, JSON-Schema für Befehle |
| `game/ai/crewmates/crew_voice_mock.gd` | Attrappen-Modell für Tests |
| `game/ai/crewmates/crew_voice_commands.gd` | Stichwörter → fester Befehl, Prüfung gegen angebotene Optionen |
| `game/ui/crewmates/crew_talk_menu.gd` | Texteingabe „Befehl in eigenen Worten“ (nur bei „An“) |
| `game/ui/crewmates/crew_figures.gd`, `game/world/match/match_setup.gd` | Sprechzettel/Funkzeile über `CrewVoice` (bei Aus unverändert) |
| `game/ui/menu/game_settings.gd` | `[ki] ki_sprache` aus/an, Standard aus; `--ki_sprache=an` zum Testen |
| `game/tools/ki_sprache_probe.gd` | Messung mit echtem Plugin + Modell |
| `game/addons/nobodywho/` | Lizenz, `.gdextension`-Vorlage, Anleitung (keine Binärdateien) |

**Messwerte hier (2-Kern-Rechner, Linux, headless, CPU):**

- Plugin laden (`load_extension`): **53 ms**; Klassen registriert; im Spielprojekt über `CrewVoiceNobodyWho` ebenfalls
  geladen („NobodyWho Godot version: 14.0.0“).
- Fehlendes oder kaputtes Modell: sauberer Rückfall („kein lokales Modell“ bzw. „not a gguf file“), kein Absturz.
- **Antwortzeit mit Modell: nicht gemessen** (Modell-Host gesperrt). Nachholen mit
  `godot --headless --path game --script res://tools/ki_sprache_probe.gd -- --ki_sprache_dir=<ordner> --ki_sprache_cpu`.

**Tests:** fast-Lauf 822/822 grün (mit „Aus“), davon 10 neue in `crewmates/test_crew_voice.gd` (Attrappe: Aus ohne
Knoten, Umformulierung + Kontext, Prüfregeln, Verwerfen, Zeitlimit mit Abbruch, Zusammenfassen/Warteschlange,
Stichwörter, Modellauswahl geprüft, Menü-Texteingabe, Simulation und Sprechprotokoll mit/ohne KI-Sprache gleich).
Partie-Hash (Selbsttest Seed 1, 75 min) unverändert **3795061986**.

**Offen im Prototyp:** Funkbefehle (RadioPanel) noch nicht an `parse_command` angeschlossen (Funktion ist
generisch); Einstellung steht im Menü, obwohl der Download fehlt (Vorschlag: erst zeigen, wenn `ki_sprache/`
gefunden wird); GPU-Abschaltung nach freiem VRAM noch nicht automatisch (nur `--ki_sprache_cpu`); Vulkan-
Nebenbetrieb mit unserem Renderer nicht geprüft (kein GPU-Rechner hier).

## 8. Empfehlung

**Einbauen: ja – als optionales Zusatzpaket, noch nicht im Standardspiel.** Bedingungen:

1. Eigener Plugin-Build ohne `kokoro` (kein GPL-3), Drittlizenz-Liste erzeugen, EUPL-Hinweise + Quellverweis im
   Spiel und im Download; EULA-Ausnahme für Drittkomponenten.
2. Host `huggingface.co` (+ CDN) freigeben, Modell laden, auf GTX 1660 (Vulkan, Grafik „Mittel“, volumetrische
   Wolken an/aus) und einem 4–6-Kern-Rechner ohne GPU messen: Ziel ≤ 1 s Antwort, ≤ 1,5 GB VRAM, keine
   Bildrate-Einbrüche > 2 ms. Erst danach die Einstellung sichtbar machen.
3. Deutsche Qualität am echten Modell prüfen (Sprechproben der PO); fällt sie bei 1.5B zu schwach aus, lieber
   beim Textbaustein-Ansatz bleiben und das Modell nur offline zum Schreiben neuer Zeilen-Varianten nutzen.
4. Entscheidungen bleiben beim Rollen-KI/CrewRoster; Mehrspieler: nur lokale Anzeige, Befehle über ServerRequests.
