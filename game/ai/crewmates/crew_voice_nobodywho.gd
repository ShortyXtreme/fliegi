class_name CrewVoiceNobodyWho
extends CrewVoiceBackend
## KI-Sprache (docs/ki_sprache_nobodywho.md §3–5): lokales GGUF-Modell über das GDExtension-Plugin NobodyWho
## (EUPL-1.2, github.com/nobodywho-ooo/nobodywho). Das Plugin liegt NICHT in res:// (sonst lädt Godot es bei jedem
## Start), sondern im optionalen Download-Ordner „ki_sprache/“ neben der .exe oder in user://ki_sprache/ und wird erst
## hier zur Laufzeit geladen. Alle Aufrufe gehen über ClassDB (das Skript muss ohne Plugin übersetzbar bleiben).
## Nur lokale Modelldateien: hf://-Pfade und „auto“ (Netz-Download) werden abgelehnt.

const DIR_NAME := "ki_sprache"
const EXT_FILE := "nobodywho.gdextension"
const N_CTX := 1024
## Erlaubte Zeichen einer Sprechzeile (erzwungen): keine Ziffern, kein Zeilenumbruch, höchstens 120 Zeichen.
const LINE_REGEX := "[A-Za-zÄÖÜäöüß ,.!?;:'„“‚‘»«()–-]{2,120}"

var dir := ""
var model_path := ""
var use_gpu := true
var n_threads := 0
var error := ""
var load_ms := 0
var _chat = null
var _line_sampler = null


## Download-Ordner suchen: --ki_sprache_dir=…, neben der .exe, user://ki_sprache. "" = keiner.
static func find_dir(args: PackedStringArray = OS.get_cmdline_user_args()) -> String:
	var cands: Array[String] = []
	for a in args:
		if a.begins_with("--ki_sprache_dir="):
			cands.append(a.substr(17))
	cands.append(OS.get_executable_path().get_base_dir().path_join(DIR_NAME))
	cands.append(ProjectSettings.globalize_path("user://" + DIR_NAME))
	for d in cands:
		if FileAccess.file_exists(d.path_join(EXT_FILE)):
			return d
	return ""


## Modelldatei im Ordner: die erste *.gguf (alphabetisch). "" = keine.
static func find_model(d: String) -> String:
	var files := DirAccess.get_files_at(d)
	var out: Array[String] = []
	for f in files:
		if f.to_lower().ends_with(".gguf"):
			out.append(f)
	out.sort()
	return d.path_join(out[0]) if not out.is_empty() else ""


## Nur lokale, vorhandene .gguf-Datei mit absolutem Pfad (kein Netz-Download über das Plugin).
static func is_local_model(path: String) -> bool:
	return path.is_absolute_path() and not path.contains("://") and path.to_lower().ends_with(".gguf") \
		and FileAccess.file_exists(path)


## Plugin laden und Modell öffnen (Koroutine). true = bereit.
func load_async(p_dir: String) -> bool:
	var t0 := Time.get_ticks_msec()
	dir = p_dir
	if dir == "" or not FileAccess.file_exists(dir.path_join(EXT_FILE)):
		error = "Ordner %s fehlt" % DIR_NAME
		return false
	if not ClassDB.class_exists("NobodyWhoChat"):
		var st := GDExtensionManager.load_extension(dir.path_join(EXT_FILE))
		if st != GDExtensionManager.LOAD_STATUS_OK and st != GDExtensionManager.LOAD_STATUS_ALREADY_LOADED:
			error = "Plugin nicht geladen (%d)" % st
			return false
	if not ClassDB.class_exists("NobodyWhoChat"):
		error = "Plugin ohne NobodyWhoChat"
		return false
	if model_path == "":
		model_path = find_model(dir)
	if not is_local_model(model_path):
		error = "kein lokales Modell (.gguf) in %s" % dir
		return false
	var cfg := {"n_ctx": N_CTX, "use_gpu": use_gpu, "template_variables": {"enable_thinking": false}}
	if n_threads > 0:
		cfg["n_threads"] = n_threads
	_chat = await ClassDB.class_call_static("NobodyWhoChat", "create", model_path, cfg)
	if _chat == null:
		error = "Modell nicht geladen"
		return false
	_line_sampler = ClassDB.class_call_static("NobodyWhoSamplerPresets", "constrain_with_regex", LINE_REGEX)
	load_ms = Time.get_ticks_msec() - t0
	return true


func is_ready() -> bool:
	return _chat != null


func generate(system: String, user: String) -> String:
	if _chat == null:
		return ""
	var cfg := {}
	if _line_sampler != null:
		cfg["sampler"] = _line_sampler
	var stream = await _chat.complete([{"role": "system", "content": system}, {"role": "user", "content": user}], cfg)
	if stream == null:
		return ""
	var t = await stream.completed()
	return String(t) if t != null else ""


func choose(system: String, user: String, choices: Array) -> String:
	if _chat == null or choices.is_empty():
		return ""
	var schema := {"type": "object", "properties": {"befehl": {"type": "string", "enum": choices}}, "required": ["befehl"]}
	var s = ClassDB.class_call_static("NobodyWhoSamplerPresets", "constrain_with_json_schema", JSON.stringify(schema))
	var stream = await _chat.complete([{"role": "system", "content": system}, {"role": "user", "content": user}],
		{"sampler": s} if s != null else {})
	if stream == null:
		return ""
	var t = await stream.completed()
	var j = JSON.parse_string(String(t)) if t != null else null
	return String(j.get("befehl", "")) if j is Dictionary else ""


func cancel() -> void:
	if _chat != null:
		_chat.stop_generation()


func describe() -> String:
	return "%s (%s)" % [model_path.get_file(), "GPU" if use_gpu else "CPU"] if _chat != null else error
