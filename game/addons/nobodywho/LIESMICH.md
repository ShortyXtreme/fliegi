# NobodyWho (KI-Sprache, optional)

Plugin: NobodyWho Godot v14.0.0, github.com/nobodywho-ooo/nobodywho (Tag `nobodywho-godot-v14.0.0`),
Lizenz **EUPL-1.2** (`LICENSE-EUPL-1.2.txt`). Quelltext: dort frei verfügbar. Prüfung und Bedingungen:
`docs/ki_sprache_nobodywho.md`.

In diesem Ordner liegen **absichtlich keine Bibliotheken** (je ≈ 146–150 MB, GitHub-Grenze 100 MB) und **keine
`.gdextension`-Datei** (sonst lädt Godot das Plugin bei jedem Start, auch bei „KI-Sprache: Aus“).

## Optionaler Download-Ordner `ki_sprache/`

Neben der `.exe` (oder `user://ki_sprache/`, oder `--ki_sprache_dir=<Pfad>`):

```
ki_sprache/
├── nobodywho.gdextension        ← Kopie von nobodywho.gdextension.vorlage
├── libnobodywho-godot-x86_64-pc-windows-msvc-release.dll   (bzw. …-linux-gnu-release.so)
├── LICENSE-EUPL-1.2.txt
├── <modell>.gguf                ← z. B. qwen2.5-1.5b-instruct-q4_k_m.gguf (Apache-2.0)
└── LICENSE-Modell.txt
```

`CrewVoice` lädt das Plugin erst bei „KI-Sprache: An“ mit `GDExtensionManager.load_extension` und öffnet die erste
`*.gguf` im Ordner (nur lokale Dateien, kein Netz). `--ki_sprache_cpu` schaltet die GPU ab.

**Auslieferung nur mit eigenem Build ohne Kokoro/espeak-ng (GPL-3):**
`cargo build -p nobodywho-godot --release --no-default-features` im Ordner `nobodywho/` des Quell-Tags.
