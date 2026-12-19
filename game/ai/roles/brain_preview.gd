class_name BrainPreview
extends RefCounted
## M4.2 (Vertrag §10 R5 / §11 Nr. 6, Notbehelf aufgelöst): Die Rollen-KI „denkt“ auf Knopfdruck auch,
## wenn ein Mensch die Rolle hält – ohne zu handeln. think() läuft mit der Marke „preview“; die Brains
## überspringen dann alles mit Wirkung auf die Welt (Anfragen beantworten, Anfragen stellen) und auf
## ihr eigenes Gedächtnis (Abfahrtssperren, Alarm-Abklingzeit, bestellte Ausrüstung). NationAI/RoleBrain
## bleiben unverändert (eingefroren).


static func active(b: RoleBrain) -> bool:
	return b != null and b.has_meta(&"preview")


## Erster Vorschlag der Rollen-KI jetzt ({cmd, reason} oder {} ohne Vorschlag); legt ihn als
## suggestion ab (Vorschlagsleiste im Reiter).
static func refresh(b: RoleBrain, now_s: float) -> Dictionary:
	if b == null:
		return {}
	b.set_meta(&"preview", true)
	var old := b.suggestion
	var cmds: Array[Dictionary] = b.think(now_s)
	b.remove_meta(&"preview")
	var best := {}
	for c in cmds:
		if RoleCommand.is_allowed(b.role, StringName(c.get("kind", &""))) and c.get("kind", &"") != RoleCommand.SET_MIN_STOCK:
			best = {cmd = c, reason = b.reason_for(c)}
			break
	if best.is_empty() and b.suggestion != old:
		best = b.suggestion     # ReconBrain legt den Vorschlag selbst ab
	b.suggestion = best
	return best
