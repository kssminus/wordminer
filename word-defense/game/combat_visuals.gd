class_name DefenseCombatVisuals
extends RefCounted
## Logical-board drawing only. The battle model determines launch and impact time.

const INK := Color("#281c25")
const ARROW := Color("#f8d483")
const STONE := Color("#b5e7ce")
const BOLT := Color("#e9b9fa")
const METAL := Color("#ffda88")
const WOOD := Color("#e8ae71")
const DUST := Color("#cad0ae")
const PARCHMENT := Color("#fff5d8")


static func projectile_position(origin: Vector2, end: Vector2, t: float, weapon: String, fan: float) -> Vector2:
	if t <= 0.0:
		return origin
	if t >= 1.0:
		return end
	var travel := end - origin
	var span := absf(travel.x)
	var front_load := 0.16
	var height := minf(42.0, span * 0.13)
	match weapon:
		"sling":
			front_load = 0.30
			height = minf(52.0, span * 0.19)
		"crossbow":
			front_load = 0.34
			height = minf(11.0, span * 0.052)
	var u := t + front_load * t * (1.0 - t)
	var lift := 4.0 * t * (1.0 - t)
	var fanned := clampf(fan, -span * 0.40, span * 0.40)
	return origin + travel * u + Vector2(0.0, (fanned - height) * lift)


static func draw_projectile(canvas: CanvasItem, origin: Vector2, end: Vector2, t: float, weapon: String,
		fan: float, alpha: float, reduced_motion: bool) -> void:
	var visibility := clampf(alpha, 0.0, 1.0)
	if visibility <= 0.0:
		return
	var p := projectile_position(origin, end, t, weapon, fan)
	var previous := projectile_position(origin, end, t - 0.013, weapon, fan)
	var ahead := projectile_position(origin, end, t + 0.013, weapon, fan)
	var direction := (ahead - previous).normalized()
	if direction.is_zero_approx():
		direction = (end - origin).normalized()
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	if not reduced_motion:
		_draw_trail(canvas, origin, end, t, weapon, fan, visibility)
	match weapon:
		"sling":
			_draw_stone(canvas, p, direction, visibility, t if not reduced_motion else 0.0)
		"crossbow":
			_draw_bolt(canvas, p, direction, visibility)
		_:
			_draw_arrow(canvas, p, direction, visibility)


static func impact_duration(material: String, stronger: bool) -> float:
	var extra := 0.08 if stronger else 0.0
	match material:
		"metal":
			return 0.40 + extra
		"wood":
			return 0.36 + extra
		_:
			return 0.30 + extra


static func draw_impact(canvas: CanvasItem, p: Vector2, age: float, material: String, weapon: String,
		stronger: bool, reduced_motion: bool, seed: int) -> void:
	var duration := impact_duration(material, stronger)
	if age < 0.0 or age >= duration:
		return
	var progress := age / duration
	var strength := (1.18 if stronger else 1.0) * (1.13 if weapon == "crossbow" else 1.0)
	var tint := METAL if material == "metal" else (WOOD if material == "wood" else DUST)
	var flash := 1.0 - smoothstep(0.0, 0.50, progress)
	if reduced_motion:
		var focus := 1.0 - smoothstep(0.06, 0.90, progress)
		canvas.draw_circle(p, 10.0, Color(INK, focus * 0.30), true, -1.0, true)
		canvas.draw_circle(p, 8.5, Color(tint, focus * 0.70), false, 1.5, true)
		_glint(canvas, p, Vector2.RIGHT, 4.0, Color(PARCHMENT, focus * 0.85))
		return
	match material:
		"metal":
			_draw_metal(canvas, p, progress, strength, tint, seed)
		"wood":
			_draw_wood(canvas, p, progress, strength, tint, seed)
		_:
			_draw_dust(canvas, p, progress, strength, tint, seed)
	# The sharpest point is exactly where the shot terminates. The rest can fan out.
	if flash > 0.0:
		var core := (4.5 if material == "flesh" else 6.0) * strength * (0.68 + flash * 0.32)
		canvas.draw_circle(p, core * 1.7, Color(tint, flash * 0.21), true, -1.0, true)
		_glint(canvas, p, Vector2(1.0, -0.33).normalized(), core, Color(PARCHMENT, flash * 0.92))


static func _draw_trail(canvas: CanvasItem, origin: Vector2, end: Vector2, t: float, weapon: String,
		fan: float, alpha: float) -> void:
	var tint := ARROW
	var length := 70.0
	var haze := 5.2
	match weapon:
		"sling":
			tint = STONE
			length = 49.0
			haze = 4.5
		"crossbow":
			tint = BOLT
			length = 80.0
			haze = 6.0
	var past := minf(0.30, length / maxf(48.0, origin.distance_to(end)))
	var start := maxf(0.0, t - past)
	if t - start < 0.012:
		return
	var point := projectile_position(origin, end, start, weapon, fan)
	for index in 4:
		var q := float(index + 1) / 4.0
		var next := projectile_position(origin, end, lerpf(start, t, q), weapon, fan)
		canvas.draw_line(point, next, Color(tint, alpha * q * 0.18), haze * q + 1.0, true)
		canvas.draw_line(point, next, Color(tint.lerp(PARCHMENT, 0.37), alpha * q * q * 0.70), 1.0 + q, true)
		point = next


static func _draw_arrow(canvas: CanvasItem, p: Vector2, direction: Vector2, alpha: float) -> void:
	var side := direction.orthogonal()
	var tail := p - direction * 37.0
	var neck := p - direction * 10.0
	canvas.draw_line(tail, neck, Color(INK, alpha), 5.2, true)
	canvas.draw_line(tail, neck, Color("#c58d62", alpha), 2.5, true)
	canvas.draw_line(tail - side * 0.65, neck - side * 0.65, Color("#fff0bc", alpha), 1.0, true)
	var feather := p - direction * 27.0
	_polygon(canvas, [tail - direction * 2.0, tail - side * 6.0, feather - side * 3.5,
		feather + direction * 3.0, feather + side * 3.4, tail + side * 5.7], Color(INK, alpha))
	_polygon(canvas, [tail - direction * 0.3, tail - side * 4.4, feather - side * 2.6,
		feather + direction * 2.2, feather + side * 2.6, tail + side * 4.3], Color("#d87e68", alpha))
	canvas.draw_line(tail - side * 2.7, feather + direction * 2.0, Color("#ffce98", alpha), 1.4, true)
	_polygon(canvas, [p, neck - side * 5.1, neck + direction * 1.5, neck + side * 5.1], Color(INK, alpha))
	_polygon(canvas, [p, neck - side * 3.7, neck + side * 3.7], Color(ARROW, alpha))
	_polygon(canvas, [p, neck - side * 3.7, neck + direction * 1.0], Color("#fff8d4", alpha))


static func _draw_bolt(canvas: CanvasItem, p: Vector2, direction: Vector2, alpha: float) -> void:
	var side := direction.orthogonal()
	var tail := p - direction * 29.0
	var neck := p - direction * 13.0
	canvas.draw_line(tail, neck, Color(INK, alpha), 7.2, true)
	canvas.draw_line(tail, neck, Color("#d5bdcf", alpha), 3.1, true)
	var vane := p - direction * 20.5
	_polygon(canvas, [tail - direction * 1.8, tail - side * 5.3, vane - side * 4.6, vane + direction * 1.8,
		vane + side * 4.6, tail + side * 5.3], Color(INK, alpha))
	_polygon(canvas, [tail, tail - side * 3.8, vane - side * 3.1, vane + direction, vane + side * 3.1,
		tail + side * 3.8], Color("#9587c9", alpha))
	var barb := p - direction * 8.0
	_polygon(canvas, [p, barb - side * 5.4, neck - side * 5.4, neck + side * 5.4, barb + side * 5.4], Color(INK, alpha))
	_polygon(canvas, [p, barb - side * 4.0, neck - side * 3.5, neck + side * 3.5, barb + side * 4.0], Color(BOLT, alpha))
	_polygon(canvas, [p, barb - side * 4.0, neck - side * 3.5, neck], Color("#f9f1ff", alpha))
	canvas.draw_line(neck - direction * 2.7, neck + direction * 2.5, Color("#fff1c5", alpha), 1.2, true)


static func _draw_stone(canvas: CanvasItem, p: Vector2, direction: Vector2, alpha: float, t: float) -> void:
	var center := p - direction * 7.7
	var rolling := direction.rotated(t * TAU * 1.25)
	var side := rolling.orthogonal()
	var point_a := center + rolling * 7.2 - side * 2.4
	var point_b := center + rolling * 3.4 - side * 6.7
	var point_c := center - rolling * 4.5 - side * 5.6
	var point_d := center - rolling * 6.7 + side * 1.8
	var point_e := center - rolling * 2.7 + side * 6.1
	var point_f := center + rolling * 5.0 + side * 4.6
	canvas.draw_circle(center, 8.3, Color("#203136", alpha), true, -1.0, true)
	_polygon(canvas, [point_a, point_b, point_c, point_d, point_e, point_f], Color("#829983", alpha))
	_polygon(canvas, [point_a, point_b, point_c, center - side * 1.1], Color("#c6d5ab", alpha))
	_polygon(canvas, [point_a, center - side * 1.1, point_d, point_e, point_f], Color("#617675", alpha))
	canvas.draw_line(point_c.lerp(point_b, 0.17), point_c.lerp(point_b, 0.76), Color("#f1edc3", alpha), 1.4, true)


static func _draw_metal(canvas: CanvasItem, p: Vector2, progress: float, strength: float,
		tint: Color, seed: int) -> void:
	var fade := 1.0 - smoothstep(0.18, 1.0, progress)
	var spread := 1.0 - (1.0 - progress) * (1.0 - progress)
	var ring := (8.0 + 34.0 * spread) * strength
	var lean := (_unit(seed, 0) - 0.5) * 0.45
	canvas.draw_arc(p, ring, -1.06 + lean, 0.89 + lean, 13, Color(tint, fade * 0.77), 2.1, true)
	canvas.draw_arc(p, ring * 0.80, 2.15 + lean, 3.94 + lean, 11, Color("#e4d8fc", fade * 0.54), 1.4, true)
	for index in 8:
		var direction := Vector2.from_angle(-2.62 + index * 0.70 + (_unit(seed, index + 4) - 0.5) * 0.49)
		var reach := (21.0 + _unit(seed, index + 13) * 32.0) * strength
		var point := p + direction * (4.0 + reach * spread) + Vector2(3.0 * progress, 16.0 * progress * progress)
		var streak := direction * (7.0 + _unit(seed, index + 30) * 12.0) * fade
		canvas.draw_line(point - streak * 0.6, point + streak * 0.4, Color(tint, fade * 0.92), 1.8, true)
		if index % 2 == 0:
			canvas.draw_line(point - streak * 0.13, point + streak * 0.4, Color(PARCHMENT, fade), 1.15, true)


static func _draw_wood(canvas: CanvasItem, p: Vector2, progress: float, strength: float,
		tint: Color, seed: int) -> void:
	var fade := 1.0 - smoothstep(0.17, 1.0, progress)
	var spread := 1.0 - pow(1.0 - progress, 2.10)
	canvas.draw_arc(p, (8.0 + spread * 24.0) * strength, -1.30, 0.86, 12, Color(tint, fade * 0.44), 1.8, true)
	for index in 6:
		var direction := Vector2.from_angle(-2.34 + index * 0.47 + (_unit(seed, index + 4) - 0.5) * 0.41)
		var drift := p + direction * (5.0 + (16.0 + _unit(seed, index + 12) * 26.0) * spread * strength)
		drift += Vector2(10.0 * progress, 23.0 * progress * progress)
		var grain := direction.rotated(progress * (2.0 if index % 2 == 0 else -1.3))
		var tip := grain * (5.0 + _unit(seed, index + 20) * 5.0) * (0.6 + 0.4 * fade)
		var edge := grain.orthogonal() * (1.3 + _unit(seed, index + 43) * 2.0)
		_polygon(canvas, [drift - tip, drift - edge, drift + tip, drift + edge * 0.65], Color("#855642", fade * 0.95))
		_polygon(canvas, [drift - tip, drift - edge, drift + tip, drift + edge * 0.06], Color(tint, fade))
	for index in 3:
		var fleck := p + Vector2((12.0 + index * 8.0) * spread, (-12.0 + index * 8.0) * spread)
		canvas.draw_circle(fleck, 2.0 + spread * 2.2, Color(PARCHMENT, fade * 0.26), true, -1.0, true)


static func _draw_dust(canvas: CanvasItem, p: Vector2, progress: float, strength: float,
		tint: Color, seed: int) -> void:
	# Opaque body thud, but no red spray or gore: muted dust and fabric-like flecks.
	var fade := 1.0 - smoothstep(0.10, 1.0, progress)
	var spread := 1.0 - pow(1.0 - progress, 2.2)
	canvas.draw_circle(p + Vector2(2.0 + spread * 4.0, 0.0), (7.0 + 17.0 * spread) * strength,
		Color("#4b4541", fade * 0.44), true, -1.0, true)
	canvas.draw_arc(p, (10.0 + 22.0 * spread) * strength, -1.22, 0.98, 12, Color(tint, fade * 0.54), 2.25, true)
	canvas.draw_arc(p, (8.0 + 14.0 * spread) * strength, 2.32, 3.88, 9, Color(tint, fade * 0.31), 1.4, true)
	for index in 5:
		var direction := Vector2.from_angle(-1.71 + index * 0.62 + (_unit(seed, index + 5) - 0.5) * 0.42)
		var distance := (14.0 + 14.0 * _unit(seed, index + 25)) * strength
		var point := p + direction * (5.0 + distance * spread) + Vector2(4.0 * progress, 10.0 * progress * progress)
		var size := (1.6 + _unit(seed, index + 41) * 3.1) * (0.8 + spread * 0.55)
		canvas.draw_circle(point, size, Color(tint.lerp(PARCHMENT, index * 0.08), fade * (0.51 if index % 2 == 0 else 0.29)), true, -1.0, true)


static func _glint(canvas: CanvasItem, point: Vector2, axis: Vector2, size: float, tint: Color) -> void:
	var side := axis.orthogonal()
	_polygon(canvas, [point - axis * size, point - axis * size * 0.15 - side * size * 0.17,
		point - side * size * 0.68, point + axis * size * 0.12 - side * size * 0.15,
		point + axis * size * 1.12, point + axis * size * 0.12 + side * size * 0.16,
		point + side * size * 0.70, point - axis * size * 0.15 + side * size * 0.16], tint)


static func _polygon(canvas: CanvasItem, points: Array[Vector2], color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(points), color)


static func _unit(seed: int, index: int) -> float:
	var value := posmod(seed, 65521) + index * 227
	value = posmod((value ^ (value >> 7)) * 25173 + 13849, 65521)
	return float(value) / 65521.0
