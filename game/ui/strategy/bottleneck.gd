class_name Bottleneck
extends RefCounted
## M4 (Strang R): Engpass-Gründe und Fabrik-Betriebsarten als Text (Tafel Nachschub, Karte).

const TEXT := {&"ok": "läuft", &"input_missing": "Eingang fehlt", &"output_full": "Ausgang voll",
	&"damaged": "beschädigt", &"destroyed": "zerstört", &"no_crew": "keine Mannschaft", &"research_idle": "keine Forschung gewählt"}
const MODES := {&"belts": "Gurte", &"mixed": "gemischt", &"bombs": "Bomben", &"heavy": "schwere Bomben"}


static func text(reason: StringName) -> String:
	return String(TEXT.get(reason, String(reason)))


static func mode_text(mode: StringName) -> String:
	return String(MODES.get(mode, String(mode)))
