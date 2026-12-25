class_name WeatherNoise
extends RefCounted
## Grafik G9: kachelbares Rauschen für die Verwitterungs-Shader, einmal prozedural erzeugt
## (keine Bilddatei). R = große Flecken, G = mittlere, B = feines Korn (Abplatzer), A = Risse/Adern.

const SIZE := 256
static var _tex: ImageTexture


static func texture() -> ImageTexture:
	if _tex == null:
		var ch: Array[PackedByteArray] = []
		for spec in [[3, 0.012, 4], [11, 0.035, 4], [29, 0.14, 2], [47, 0.03, 3]]:
			var n := FastNoiseLite.new()
			n.seed = spec[0]
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = spec[1]
			n.fractal_octaves = spec[2]
			var img := n.get_seamless_image(SIZE, SIZE)
			img.convert(Image.FORMAT_L8)
			ch.append(img.get_data())
		var data := PackedByteArray()
		data.resize(SIZE * SIZE * 4)
		for i in SIZE * SIZE:
			for c in 4:
				data[i * 4 + c] = ch[c][i]
		var out := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, data)
		out.generate_mipmaps()
		_tex = ImageTexture.create_from_image(out)
	return _tex
