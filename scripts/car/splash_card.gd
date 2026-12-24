extends RefCounted
## The mud card on each flank on the Low setting, where the car shader has no dirt of its own: one small printed picture with a ragged top,
## pale dried edges and dark wet mud behind the wheels. Made once per stage colour and shared by every car.

const SIZE := Vector2i(192, 64)
static var _card: ImageTexture
static var _card_mud := Color.BLACK


## Wet mud and dry dust in the stage's own colours: the road's, pulled a little towards plain earth.
static func tones(stage: Stage) -> Array[Color]:
	var road := Color("#b8946a") if stage == null else Color(stage.def["pal"]["road"])
	return [road.darkened(0.62).lerp(Color(0.24, 0.17, 0.11), 0.35), road.lightened(0.22).lerp(Color(0.84, 0.76, 0.60), 0.30)]


static func picture(mud: Color, dust: Color) -> ImageTexture:
	if _card != null and _card_mud == mud:
		return _card
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for x in SIZE.x:
		for y in SIZE.y:
			var up := 1.0 - float(y) / SIZE.y
			var along := float(x) / SIZE.x
			# Thickest behind each wheel, which sit near the two ends of the card.
			var behind := maxf(1.0 - absf(along - 0.20) * 4.2, 1.0 - absf(along - 0.80) * 4.2)
			var ends := smoothstep(0.0, 0.05, along) * smoothstep(1.0, 0.95, along)
			var thick := (0.62 - up * 0.95 + maxf(behind, 0.0) * 0.30 + noise.get_noise_2d(x + y * 0.6, y * 1.5) * 0.75) * ends
			var colour := dust.lerp(mud, 0.35)
			if thick > 0.28:
				colour = mud.lerp(mud.lightened(0.18), 0.5 + 0.5 * noise.get_noise_2d(x * 3.0, y * 3.0))
			colour.a = smoothstep(0.12, 0.17, thick)
			img.set_pixel(x, y, colour)
	img.generate_mipmaps()
	_card = ImageTexture.create_from_image(img)
	_card_mud = mud
	return _card
