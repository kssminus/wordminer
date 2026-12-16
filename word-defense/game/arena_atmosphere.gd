extends RefCounted
## Painted lighting for the 1000 × 420 logical arena. All textures are generated
## once, at low resolution, so the per-frame path needs no shader or pixel work.

const BOARD := Vector2(1000.0, 420.0)
const MATTE_SIZE := Vector2i(250, 106)
const FOREGROUND := Color("#0b1724")
const ROAD_SHADOW := Color("#242940")
const MOONLIGHT := Color("#adbce0")
const TORCHLIGHT := Color("#ffc488")
const AIRLIGHT := Color("#9a9ec3")
const EMBER := Color("#ffd695")
const RUSH := Color("#152430")
# Little silhouettes around the near edge of the field. Keep the road clear.
const RUSH_LINES := [
	Vector2(216, 407), Vector2(213, 391), Vector2(217, 404), Vector2(226, 387),
	Vector2(226, 412), Vector2(233, 398), Vector2(236, 416), Vector2(234, 394),
	Vector2(479, 410), Vector2(471, 389), Vector2(482, 411), Vector2(489, 395),
	Vector2(685, 410), Vector2(694, 386), Vector2(682, 416), Vector2(677, 395),
	Vector2(692, 414), Vector2(704, 391), Vector2(695, 416), Vector2(708, 403),
	Vector2(804, 413), Vector2(797, 395), Vector2(809, 414), Vector2(824, 391),
	Vector2(948, 410), Vector2(936, 388), Vector2(950, 416), Vector2(959, 390),
	Vector2(970, 419), Vector2(966, 400),
]

static var _matte: ImageTexture
static var _soft: GradientTexture2D
static var _rush_lines := PackedVector2Array(RUSH_LINES)


static func draw_ambient(canvas: CanvasItem, clock: float, reduced_motion: bool, boss_active: bool, width: float = BOARD.x, period: int = 3) -> void:
	_prepare()
	var motion := 0.0 if reduced_motion else clock
	# Let the far end of the road extend without moving the torch light at the gate.
	var cut := 300.0
	var tex_cut := cut * MATTE_SIZE.x / BOARD.x
	canvas.draw_texture_rect_region(_matte, Rect2(0, 0, cut, BOARD.y), Rect2(0, 0, tex_cut, MATTE_SIZE.y))
	canvas.draw_texture_rect_region(_matte, Rect2(cut, 0, width - cut, BOARD.y),
		Rect2(tex_cut, 0, MATTE_SIZE.x - tex_cut, MATTE_SIZE.y))
	# Broad, low-opacity banks are layered at the hill/foreground seam. Different
	# rates convey parallax while keeping moving detail away from arrows.
	var drift := 38.0 * sin(motion * 0.115)
	var haze := 0.70 + 0.18 * cos(motion * 0.39)
	_draw_soft(canvas, Rect2(-320 + drift, 156, width + 680.0, 88), Color(AIRLIGHT, 0.17 * haze))
	_draw_soft(canvas, Rect2(363 - 0.66 * drift, 201, width - 202.0, 58), Color("#9eb9d4", 0.093 * haze))
	_draw_soft(canvas, Rect2(395 + 0.79 * drift, 327, width - 290.0, 62), Color("#949bc5", 0.106 * haze))
	if period == 4 or period == 5:
		var vapor := Color("#ceecee" if period == 4 else "#feb1ae", 0.45 * haze)
		_draw_soft(canvas, Rect2(-385 - drift, 104, width + 380.0, 138), vapor)
		_draw_soft(canvas, Rect2(100 + drift, 168, width + 130.0, 125), vapor)
		_draw_soft(canvas, Rect2(-80 + drift, 325, width * 0.68, 80), Color(vapor, 0.14))
	# Warm falloff around the masonry window and the gate's contact with the road.
	var flicker := 0.94 + 0.035 * sin(motion * 5.9) + 0.026 * cos(motion * 8.7)
	_draw_soft(canvas, Rect2(9, 100, 141, 132), Color("#ffc291", 0.24 * flicker))
	_draw_soft(canvas, Rect2(17, 198, 243, 173), Color("#efa26e", 0.17 * flicker))
	canvas.draw_multiline(_rush_lines, Color(RUSH, 0.84), 2.0, true)
	if boss_active:
		# In active boss waves, rose light tints the far mist behind the silhouettes,
		# without tinting projectiles, enemy HP, or the interface.
		_draw_soft(canvas, Rect2(512, 126, 635, 232), Color("#a56b8f", 0.24))
	if reduced_motion:
		return
	for i in 4:
		var warm := i < 2
		var phase := 0.5 + 0.5 * sin(motion * (0.77 + i * 0.092) + i * 2.1)
		var anchor := Vector2(113.0 + i * 29.0, 183.0 - i * 31.0) if warm else Vector2(543.0 + i * 75.0, 216.0 + (i % 2) * 9.0)
		var travel := Vector2(sin(motion * 0.56 + i * 2.4) * (8.0 + i * 2.1), -phase * (15.0 if warm else 7.0))
		var alpha := smoothstep(0.0, 0.72, phase) * (1.0 - smoothstep(0.83, 1.0, phase))
		canvas.draw_circle(anchor + travel, 1.15 if warm else 0.9,
			Color(EMBER if warm else AIRLIGHT, (0.55 if warm else 0.30) * alpha))


static func _draw_soft(canvas: CanvasItem, region: Rect2, tint: Color) -> void:
	canvas.draw_texture_rect(_soft, region, false, tint)


static func _prepare() -> void:
	if _matte != null:
		return
	var pixels := PackedByteArray()
	pixels.resize(MATTE_SIZE.x * MATTE_SIZE.y * 4)
	for py: int in range(MATTE_SIZE.y):
		var y := float(py) * BOARD.y / float(MATTE_SIZE.y - 1)
		for px: int in range(MATTE_SIZE.x):
			var x := float(px) * BOARD.x / float(MATTE_SIZE.x - 1)
			var index := (py * MATTE_SIZE.x + px) * 4
			var pixel := _light_sample(x, y)
			pixels[index] = int(pixel.r * 255.0)
			pixels[index + 1] = int(pixel.g * 255.0)
			pixels[index + 2] = int(pixel.b * 255.0)
			pixels[index + 3] = int(pixel.a * 255.0)
	var sheet := Image.create_from_data(MATTE_SIZE.x, MATTE_SIZE.y, false, Image.FORMAT_RGBA8, pixels)
	_matte = ImageTexture.create_from_image(sheet)
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(Color.WHITE, 0.0))
	fade.add_point(0.35, Color(Color.WHITE, 0.44))
	fade.add_point(0.69, Color(Color.WHITE, 0.105))
	_soft = GradientTexture2D.new()
	_soft.width = 64
	_soft.height = 64
	_soft.gradient = fade
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)


static func _light_sample(x: float, y: float) -> Color:
	# Conform to the road in TwilightBackdrop; all transitions have a soft edge
	# so they don't paint over the irregular cobbles and grass silhouettes.
	var far := smoothstep(245.0, 948.0, x)
	var half_width := lerpf(57.0, 43.0, clampf((x - 126.0) / 876.0, 0.0, 1.0))
	var north := 302.0 - half_width
	var south := 302.0 + half_width
	var road := smoothstep(north - 1.0, north + 7.0, y) * (1.0 - smoothstep(south - 8.0, south + 1.0, y))
	road *= smoothstep(126.0, 165.0, x)
	var depth := smoothstep(294.0, 347.0, y)
	var grain := clampf(0.94 + 0.035 * sin(0.029 * x + 0.089 * y) + 0.025 * sin(0.079 * x - 0.17 * y), 0.86, 1.0)
	var paint := Color(ROAD_SHADOW, road * (0.1 + 0.21 * far + 0.35 * depth) * grain)
	var sky_rim := exp(-pow((y - north - 7.0) / 15.0, 2.0))
	paint = paint.blend(Color(MOONLIGHT, road * sky_rim * (0.05 + far * 0.10)))
	var gate_x := (x - 182.0) / 176.0
	var gate_y := (y - 288.0 - 0.08 * (x - 140.0)) / 33.0
	var torch := exp(-2.4 * gate_x * gate_x - 1.8 * gate_y * gate_y)
	paint = paint.blend(Color(TORCHLIGHT, clampf(road * torch * 0.29 * grain, 0.0, 1.0)))
	var foreground := smoothstep(352.0, 420.0, y)
	return paint.blend(Color(FOREGROUND, 0.43 * foreground))
