class_name CrewVoiceMock
extends CrewVoiceBackend
## KI-Sprache: Attrappen-Modell für Tests. Antwortet über eine Callable (system, user) -> String bzw.
## (system, user, choices) -> String, optional nach delay_s Sekunden (SceneTree-Timer). Zählt Aufrufe.

var reply: Callable = func(_s: String, u: String) -> String: return u
var pick: Callable = func(_s: String, _u: String, _c: Array) -> String: return ""
var delay_s := 0.0
var tree: SceneTree
var ready := true
var calls := 0
var cancels := 0
var last_system := ""
var last_user := ""


func is_ready() -> bool:
	return ready


func generate(system: String, user: String) -> String:
	calls += 1
	last_system = system
	last_user = user
	if delay_s > 0.0 and tree != null:
		await tree.create_timer(delay_s).timeout
	return String(reply.call(system, user))


func choose(system: String, user: String, choices: Array) -> String:
	calls += 1
	last_system = system
	last_user = user
	if delay_s > 0.0 and tree != null:
		await tree.create_timer(delay_s).timeout
	return String(pick.call(system, user, choices))


func cancel() -> void:
	cancels += 1


func describe() -> String:
	return "Attrappe"
