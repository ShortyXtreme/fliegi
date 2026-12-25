class_name SynthBells
extends RefCounted
## M4.8 (Teil B, Gefechtsstand): Glocken- und Klingeltöne, zur Laufzeit synthetisiert (keine Downloads, keine Dateien).
## Physikalisch angelehnt: eine Glocke ist eine Summe gedämpfter, leicht unharmonischer Teiltöne (Hum, Grundton,
## kleine Terz, Quinte, Oktave, …) mit kurzer Anschlag-Rauschspitze; höhere Teiltöne klingen schneller ab.
##  * council_bell – Tischglocke (Messing) der Lagebesprechung: drei Schläge.
##  * phone_ring   – Feldtelefon: Klöppel schlägt mit 20 Hz zwischen zwei kleinen Schalen, 2 × 0,9 s.
## Die Alarmstart-Glocke der Flugleitung ist die echte Aufnahme „alarm_bell“ (assets/audio/real, CC0).
## register() legt die Klänge unter ihren Namen in GameAudio ab (SoundDirector.play_2d/play_3d wie alle Klänge).

const RATE := 16000
## [Frequenzverhältnis, Pegel, Abklingzeit s] einer kleinen Messingglocke.
const PARTIALS := [[0.5, 0.35, 1.6], [1.0, 1.0, 1.2], [1.19, 0.55, 0.9], [1.5, 0.35, 0.7], [2.0, 0.45, 0.55],
	[2.51, 0.22, 0.4], [3.01, 0.15, 0.3], [4.1, 0.08, 0.2]]


static func register() -> void:
	if GameAudio.stream("council_bell") == null:
		GameAudio.register_stream("council_bell", council_bell())
	if GameAudio.stream("phone_ring") == null:
		GameAudio.register_stream("phone_ring", phone_ring())


## Glockenschlag(e): base = Grundton (Hz), strikes = Anschlagzeiten (s), length = Gesamtlänge (s).
static func bell(base: float, strikes: Array, length: float, gain := 0.5) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1933
	for st in strikes:
		var i0 := int(float(st) * RATE)
		for i in range(i0, n):
			var t := float(i - i0) / RATE
			var v := 0.0
			for p in PARTIALS:
				v += float(p[1]) * exp(-t / float(p[2])) * sin(TAU * base * float(p[0]) * t)
			if t < 0.004:                       # Anschlag (Klöppel auf Messing)
				v += rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.004) * 0.8
			out[i] += v * gain
	return out


static func council_bell() -> AudioStreamWAV:
	return _wav(bell(1046.0, [0.0, 0.42, 0.84], 2.4, 0.22))


static func phone_ring() -> AudioStreamWAV:
	var n := int(2.4 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for burst in [0.0, 1.3]:
		var hits := 18
		for k in hits:
			var t0 := float(burst) + k / 20.0
			var f := 1180.0 if k % 2 == 0 else 1420.0     # zwei Schalen
			var i0 := int(t0 * RATE)
			for i in range(i0, mini(n, i0 + int(0.35 * RATE))):
				var t := float(i - i0) / RATE
				out[i] += 0.16 * exp(-t / 0.08) * (sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.76 * t))
	return _wav(out)


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in samples.size():
		pcm.encode_s16(i * 2, clampi(int(samples[i] * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = pcm
	return w
