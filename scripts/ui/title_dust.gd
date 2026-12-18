class_name TitleDust
extends Control
## A little life for the painted title screen: soft sand-coloured dust drifting up from both wheels and trailing behind the car, plus a
## few grains flicking off the rear wheel. Laid out in the picture's own pixel space (1280 x 627, a downscale of ui/title_desert.jpg)
## and stretched with the backdrop, so it stays on the wheels at any screen shape. The colours are sampled from the painting's own sand
## and dust, and the puffs are faint so they blend with the dust that is already painted there.

const ART := Vector2(1280.0, 627.0)
const SAND_LIGHT := Color(0.95, 0.85, 0.70)   # the pale haze of the painted dust, lighter than the tracks it rises from
const SAND_SHADE := Color(0.88, 0.72, 0.53)   # dust in the wheel tracks, a little deeper
const FRONT_WHEEL := Vector2(852.0, 586.0)
const REAR_WHEEL := Vector2(1040.0, 530.0)
const TRAIL := Vector2(1105.0, 522.0)
## The start-up "TAP TO START" picture (ui/boot.png) is a different painting, laid out here in 1280 x 720.
const BOOT_ART := Vector2(1280.0, 720.0)
const BOOT_FRONT := Vector2(905.0, 572.0)
const BOOT_REAR := Vector2(1075.0, 520.0)
const BOOT_TRAIL := Vector2(1165.0, 470.0)

## True for the start-up picture, false for the title screen picture.
var boot := false

var _soft: Texture2D
var _grain: Texture2D


func _ready() -> void:
	size = BOOT_ART if boot else ART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = Vector2.ZERO
	_soft = _disc(64, 0.0)
	_grain = _disc(16, 0.55)
	var n := 1.0 if Settings.fx_level() >= 1 else 0.5   # Low graphics: half the puffs, same animation
	var front := BOOT_FRONT if boot else FRONT_WHEEL
	var rear := BOOT_REAR if boot else REAR_WHEEL
	var trail := BOOT_TRAIL if boot else TRAIL
	_puff(front, Vector2(1.0, -0.3), 0.7, SAND_SHADE, int(30 * n), 3.0, 2.0)
	_puff(rear, Vector2(1.0, -0.35), 0.7, SAND_LIGHT, int(34 * n), 3.4, 2.1)
	_puff(trail, Vector2(1.0, -0.22), 0.5, SAND_LIGHT, int(18 * n), 4.2, 2.8)
	_grains(rear + Vector2(6.0, -6.0), int(10 * n))


## A round brush: solid to `hard` of the radius, then fading to nothing at the edge.
func _disc(px: int, hard: float) -> Texture2D:
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = px
	gt.height = px
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	gr.offsets = PackedFloat32Array([0.0, hard, 1.0])
	gt.gradient = gr
	return gt


## Soft puffs that rise, widen and fade as they drift back from the car.
func _puff(at: Vector2, dir: Vector2, alpha: float, col: Color, amount: int, life: float, size_k: float) -> void:
	if amount <= 0:
		return
	var p := CPUParticles2D.new()
	p.position = at
	p.texture = _soft
	p.amount = amount
	p.lifetime = life
	p.preprocess = life   # already in full swing when the screen appears
	p.randomness = 0.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 10.0
	p.direction = dir
	p.spread = 24.0
	p.gravity = Vector2(0.0, -4.0)
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 70.0
	p.damping_min = 6.0
	p.damping_max = 16.0
	p.scale_amount_min = 0.3 * size_k
	p.scale_amount_max = 0.62 * size_k
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 2.4))
	p.scale_amount_curve = grow
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(col, 0.0), Color(col, alpha), Color(col, alpha * 0.5), Color(col, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.62, 1.0])
	p.color_ramp = ramp
	add_child(p)


## A few small grains thrown off the rear wheel that arc and fall back.
func _grains(at: Vector2, amount: int) -> void:
	if amount <= 0:
		return
	var p := CPUParticles2D.new()
	p.position = at
	p.texture = _grain
	p.amount = amount
	p.lifetime = 1.3
	p.preprocess = 1.3
	p.randomness = 0.8
	p.direction = Vector2(1.0, -0.8)
	p.spread = 35.0
	p.gravity = Vector2(0.0, 150.0)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 110.0
	p.scale_amount_min = 0.09
	p.scale_amount_max = 0.2
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(SAND_LIGHT, 0.0), Color(SAND_SHADE, 0.75), Color(SAND_SHADE, 0.6), Color(SAND_SHADE, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.1, 0.7, 1.0])
	p.color_ramp = ramp
	add_child(p)


## Stretch the art-space layer over the backdrop the way the backdrop picture itself is stretched.
static func fit(layer: Control, over: Vector2) -> void:
	layer.scale = Vector2(over.x / ART.x, over.y / ART.y)
	layer.position = Vector2.ZERO


## Same for a picture shown "cover" style (scaled to fill the screen, centred, the overflow cropped), like the start-up art.
static func fit_cover(layer: Control, over: Vector2, tex_size: Vector2) -> void:
	var s := maxf(over.x / tex_size.x, over.y / tex_size.y)
	layer.scale = Vector2.ONE * s * (tex_size.x / BOOT_ART.x)
	layer.position = (over - tex_size * s) * 0.5
