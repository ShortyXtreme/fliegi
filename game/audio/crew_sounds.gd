class_name CrewSounds
extends RefCounted
## KI-Mitspieler (PO F4/F5): Gemurmel zu Sprechzetteln und Funkrauschen zu Funkzeilen – zur Laufzeit synthetisiert
## (keine Dateien, keine Downloads), wie SynthBells.
##  * crew_mumble_0..3 – Silbenfolge aus einem Stimm-Pulsgenerator (Grundton 95–140 Hz) durch zwei wandernde
##    Formantfilter (Vokal-Wechsel je Silbe), leise, nicht verständlich – „jemand spricht“.
##  * radio_static – Funkrauschen: Bandpass-Rauschen mit Knacken am Anfang und Ende (Sprechtaste).

const RATE := 16000
const MUMBLES := 4
## Vokal-Formanten [F1, F2] (Hz): a, e, o, u, i – grob nach Peterson/Barney.
const VOWELS := [[730.0, 1090.0], [530.0, 1840.0], [570.0, 840.0], [300.0, 870.0], [270.0, 2290.0]]


static func register() -> void:
	for k in MUMBLES:
		var nm := "crew_mumble_%d" % k
		if GameAudio.stream(nm) == null:
			GameAudio.register_stream(nm, SynthBells._wav(mumble(k)))
	if GameAudio.stream("radio_static") == null:
		GameAudio.register_stream("radio_static", SynthBells._wav(radio_static()))


## Silbenfolge (deterministisch je Variante k).
static func mumble(k: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + k
	var f0 := 95.0 + 15.0 * k
	var syl := 5 + k
	var out := PackedFloat32Array()
	var phase := 0.0
	var y1 := [0.0, 0.0]
	var y2 := [0.0, 0.0]
	for s in syl:
		var dur := rng.randf_range(0.11, 0.2)
		var v: Array = VOWELS[rng.randi_range(0, VOWELS.size() - 1)]
		var n := int(dur * RATE)
		var pitch := f0 * rng.randf_range(0.92, 1.12)
		for i in n:
			var t := float(i) / n
			var env := sin(PI * t) * (0.6 + 0.4 * sin(PI * t))
			phase += pitch / RATE
			var src := (fmod(phase, 1.0) * 2.0 - 1.0) * 0.7 + rng.randf_range(-0.08, 0.08)   # Sägezahn + Hauch
			var x := src * env
			var acc := 0.0
			for f in 2:
				var fr: float = float(v[f])
				var r := 0.965
				var c1 := 2.0 * r * cos(TAU * fr / RATE)
				var c2 := -r * r
				var y: float = x * (1.0 - r) + c1 * float(y1[f]) + c2 * float(y2[f])
				y2[f] = y1[f]
				y1[f] = y
				acc += y * (1.0 if f == 0 else 0.6)
			out.append(acc * 0.5)
		for i in int(rng.randf_range(0.03, 0.08) * RATE):     # Pause zwischen Silben
			out.append(0.0)
	return out


static func radio_static() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := int(0.9 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (w - lp)
		var band := lp - hp
		hp += 0.05 * (lp - hp)
		var t := float(i) / RATE
		var env := clampf(t / 0.04, 0.0, 1.0) * clampf((0.9 - t) / 0.08, 0.0, 1.0)
		out[i] = band * 0.35 * env
	for c in [0.0, 0.86]:                 # Sprechtaste: Knacken
		var i0 := int(c * RATE)
		for i in range(i0, mini(n, i0 + 80)):
			out[i] += (0.6 if (i - i0) % 7 < 3 else -0.6) * (1.0 - float(i - i0) / 80.0)
	return out
