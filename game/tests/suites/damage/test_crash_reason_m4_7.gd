extends TestSuite
## M4.7 Paket 1 (Feedback M4.6 L21, 15-41-42 „mich hat es gerade einfach zurückgesetzt … tief geflogen und den
## boden berührt“): Bodenberührung über 180 km/h ist ein Absturz – jetzt mit Grund und Wartezeit als Tafel.

const SUITE := "fast"


func test_crash_reason_and_banner() -> Array:
	var a := _spawn(true)
	a.damage._evaluate_ground_contact(Vector3(0.0, -2.0, -72.0))     # 260 km/h Streifberührung
	var why := a.damage.crash_reason
	var crashed := a.damage.outcome == DamageModel.Outcome.CRASHED
	var text := Game.loss_text(a)
	var ch := CombatHud.new()
	ch.show_loss(text, 15.0)
	var banner := ch.loss_text()
	ch.free()
	var b := _spawn(true)
	b.damage._evaluate_ground_contact(Vector3(0.0, -9.0, -30.0))     # langsam, aber zu hart
	var why2 := b.damage.crash_reason
	b.damage.reset()
	var ok: bool = crashed and why.begins_with("zu schnell (259 km/h") and text.begins_with("Bruchlandung – zu schnell") \
		and banner.ends_with("neue Maschine in 15 s") and why2.begins_with("zu hart") and b.damage.crash_reason == ""
	return [ok, "Absturz %s, Grund „%s“, Tafel „%s“; hart: „%s“" % [crashed, why, banner, why2]]
