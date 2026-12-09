extends RefCounted
## Paints the lower half of the five bipedal enemies from an alternating gait.
## Canvas positions use the same logical board rectangle as the painted torso.

const GroundedGait = preload("res://game/grounded_gait.gd")
const SOLE_Y := 0.985
const BOOT_CONTOUR := [Vector2(-0.48, -0.03), Vector2(-0.57, -0.26), Vector2(-0.43, -0.51),
	Vector2(-0.08, -0.55), Vector2(0.12, -0.97), Vector2(0.38, -0.94),
	Vector2(0.52, -0.42), Vector2(0.47, -0.09), Vector2(0.29, 0.00), Vector2(-0.37, 0.00)]
# Heel strike, toe-off (radians), loaded knee travel and drape flex (sprite fractions).
const MOTION := {
	"walker": Vector4(0.24, 0.32, 0.013, 0.017),
	"runner": Vector4(0.27, 0.39, 0.020, 0.025),
	"armor": Vector4(0.16, 0.24, 0.010, 0.009),
	"shield": Vector4(0.19, 0.27, 0.012, 0.011),
	"boss": Vector4(0.13, 0.22, 0.015, 0.018),
}
const PAINT_ATLASES := {
	"walker": preload("res://assets/arena/walk/walker.png"),
	"runner": preload("res://assets/arena/walk/runner.png"),
	"armor": preload("res://assets/arena/walk/armor.png"),
	"shield": preload("res://assets/arena/walk/shield.png"),
	"boss": preload("res://assets/arena/walk/boss.png"),
}
# Small opaque sections of original key cell 1, from thigh, shin and boot.
const PAINT_PATCHES := {
	"walker": [Rect2(54, 134, 13, 17), Rect2(56, 155, 10, 14), Rect2(46, 173, 19, 5)],
	"runner": [Rect2(60, 125, 19, 17), Rect2(66, 154, 11, 14), Rect2(56, 173, 20, 5)],
	"armor": [Rect2(47, 134, 21, 22), Rect2(51, 161, 16, 19), Rect2(40, 184, 24, 5)],
	"shield": [Rect2(47, 133, 16, 21), Rect2(53, 160, 8, 17), Rect2(43, 184, 20, 5)],
	"boss": [Rect2(43, 196, 21, 22), Rect2(50, 229, 15, 19), Rect2(36, 252, 25, 5)],
}
# Preserve the painted ragged hem, mostly to the right of the articulated
# knees. Descending X keeps this a simple polygon even on deeply torn capes.
const HEM := {
	"walker": [Vector2(1.0, 0.78), Vector2(0.90, 0.84), Vector2(0.80, 0.79), Vector2(0.74, 0.82),
		Vector2(0.68, 0.76), Vector2(0.62, 0.724), Vector2(0.57, 0.745), Vector2(0.50, 0.69),
		Vector2(0.40, 0.70), Vector2(0.34, 0.666), Vector2(0.22, 0.68), Vector2(0.0, 0.67)],
	"runner": [Vector2(1.0, 0.66), Vector2(0.70, 0.655), Vector2(0.64, 0.683), Vector2(0.55, 0.698),
		Vector2(0.48, 0.664), Vector2(0.41, 0.697), Vector2(0.34, 0.656), Vector2(0.25, 0.679), Vector2(0.0, 0.65)],
	"armor": [Vector2(1.0, 0.73), Vector2(0.79, 0.78), Vector2(0.70, 0.77), Vector2(0.64, 0.80),
		Vector2(0.59, 0.75), Vector2(0.52, 0.77), Vector2(0.46, 0.69), Vector2(0.39, 0.732),
		Vector2(0.31, 0.71), Vector2(0.22, 0.675), Vector2(0.0, 0.70)],
	"shield": [Vector2(1.0, 0.80), Vector2(0.90, 0.82), Vector2(0.79, 0.81), Vector2(0.74, 0.803),
		Vector2(0.67, 0.77), Vector2(0.58, 0.77), Vector2(0.54, 0.72), Vector2(0.43, 0.755),
		Vector2(0.36, 0.738), Vector2(0.27, 0.71), Vector2(0.0, 0.71)],
	"boss": [Vector2(1.0, 0.82), Vector2(0.91, 0.86), Vector2(0.84, 0.86), Vector2(0.77, 0.835),
		Vector2(0.71, 0.79), Vector2(0.66, 0.76), Vector2(0.60, 0.78), Vector2(0.54, 0.725),
		Vector2(0.49, 0.77), Vector2(0.43, 0.69), Vector2(0.35, 0.73), Vector2(0.25, 0.697),
		Vector2(0.0, 0.69)],
}
const PROFILES := {
	"walker": {
		"split": 0.67, "hip": Vector2(0.51, 0.59), "duty": 0.58, "lift": 0.095,
		"thigh": 0.107, "shin": 0.076, "boot": 0.183, "foot": 0.105,
		"cloth": Color("#51463c"), "skin": Color("#81765d"), "boot_color": Color("#544135"),
		"trim": Color("#947561"), "plate": Color("#62584b"), "armor": false,
	},
	"runner": {
		"split": 0.65, "hip": Vector2(0.50, 0.56), "duty": 0.52, "lift": 0.150,
		"thigh": 0.101, "shin": 0.060, "boot": 0.158, "foot": 0.095,
		"cloth": Color("#594537"), "skin": Color("#8d785b"), "boot_color": Color("#634332"),
		"trim": Color("#a07b61"), "plate": Color("#654f3f"), "armor": false,
	},
	"armor": {
		"split": 0.70, "hip": Vector2(0.50, 0.61), "duty": 0.61, "lift": 0.075,
		"thigh": 0.119, "shin": 0.090, "boot": 0.180, "foot": 0.113,
		"cloth": Color("#4c423d"), "skin": Color("#77654d"), "boot_color": Color("#625044"),
		"trim": Color("#9d8064"), "plate": Color("#70635a"), "armor": true,
	},
	"shield": {
		"split": 0.71, "hip": Vector2(0.53, 0.60), "duty": 0.60, "lift": 0.083,
		"thigh": 0.107, "shin": 0.075, "boot": 0.182, "foot": 0.101,
		"cloth": Color("#48443b"), "skin": Color("#746d52"), "boot_color": Color("#574b3a"),
		"trim": Color("#8d7a58"), "plate": Color("#625e4c"), "armor": false,
	},
	"boss": {
		"split": 0.69, "hip": Vector2(0.47, 0.57), "duty": 0.63, "lift": 0.077,
		"thigh": 0.124, "shin": 0.094, "boot": 0.169, "foot": 0.109,
		"cloth": Color("#49372c"), "skin": Color("#766553"), "boot_color": Color("#6a4e39"),
		"trim": Color("#b38d65"), "plate": Color("#80634b"), "armor": true,
	},
}


static func supports(kind: String) -> bool:
	return PROFILES.has(kind)


static func art_split(kind: String) -> float:
	return float(PROFILES[kind]["split"]) if supports(kind) else 1.0


## Normalized sole centers plus stance and rotation. A grounded foot advances
## right within the sprite exactly as fast as the enemy travels left.
static func sample_feet(kind: String, cycles: float) -> Dictionary:
	if not supports(kind):
		return {}
	var profile: Dictionary = PROFILES[kind]
	var style: Vector4 = MOTION[kind]
	var stride := GroundedGait.stride_fraction(kind)
	var duty := float(profile["duty"])
	var near_phase := fposmod(cycles, 1.0)
	var far_phase := fposmod(cycles + 0.5, 1.0)
	var near := _foot(profile, style, stride, near_phase)
	var far := _foot(profile, style, stride, far_phase)
	return {
		"near": Vector2(near.x, near.y), "near_planted": near_phase < duty, "near_angle": near.z, "near_swing": near.w,
		"far": Vector2(far.x, far.y), "far_planted": far_phase < duty, "far_angle": far.z, "far_swing": far.w,
		"near_load": _contact_load(near_phase, duty), "far_load": _contact_load(far_phase, duty),
	}


static func _foot(profile: Dictionary, style: Vector4, stride: float, phase: float) -> Vector4:
	var hip: Vector2 = profile["hip"]
	var duty := float(profile["duty"])
	var front := hip.x - stride * duty * 0.48
	if phase < duty:
		# Positive pitch puts the heel down while the toe points up to the
		# left. End in toe support. The planted contact does not travel.
		var heel := style.x * (1.0 - smoothstep(0.0, 0.09, phase))
		var toe := style.y * smoothstep(duty - 0.12, duty, phase)
		return Vector4(front + stride * phase, SOLE_Y, heel - toe, 0.0)
	var recovery := (phase - duty) / (1.0 - duty)
	# Zero world velocity at both transitions. A linear endpoint tangent in
	# local space precisely cancels the character's leftward lane movement.
	var tangent := stride * (1.0 - duty)
	var square := recovery * recovery
	var cube := square * recovery
	var x := front + (2.0 * cube - 3.0 * square + 1.0) * stride * duty + (2.0 * cube - 3.0 * square + recovery) * tangent
	var lift := smoothstep(0.0, 0.34, recovery) * (1.0 - smoothstep(0.39, 1.0, recovery))
	var angle := lerpf(-style.y, style.x, smoothstep(0.13, 0.91, recovery))
	# The boot trails the heel briefly as it clears the ground, then arrives
	# in the very same heel angle used by the next stance.
	angle -= style.y * 0.16 * smoothstep(0.0, 0.16, recovery) * (1.0 - smoothstep(0.16, 0.39, recovery))
	return Vector4(x, SOLE_Y - float(profile["lift"]) * lift, angle, lift)


static func _contact_load(phase: float, duty: float) -> float:
	return smoothstep(0.0, 0.10, phase) * (1.0 - smoothstep(0.50, duty, phase))


## Pelvis x/y, tiny shoulder counter-rotation and trailing cloth wave. All
## four are functions of distance phase and freeze with the planted feet.
static func sample_body(kind: String, cycles: float) -> Vector4:
	if not supports(kind):
		return Vector4.ZERO
	var profile: Dictionary = PROFILES[kind]
	var hip: Vector2 = profile["hip"]
	var style: Vector4 = MOTION[kind]
	var duty := float(profile["duty"])
	var near_phase := fposmod(cycles, 1.0)
	var stride := GroundedGait.stride_fraction(kind)
	return _body_motion(hip.x, style, duty, stride, near_phase)


static func _body_motion(hip_x: float, style: Vector4, duty: float, stride: float, phase: float) -> Vector4:
	var strike := fposmod(phase, 0.5)
	var cushion := smoothstep(0.0, 0.058, strike) * (1.0 - smoothstep(0.058, 0.209, strike))
	# Transfer weight slightly after a heel strike. A whole-step curve lets
	# the mass ease from one foot to the other even on the runner's narrow
	# double-support interval, where averaging contacts would look like a snap.
	var transfer := sin(TAU * (phase * 2.0 - 0.22 - (duty - 0.52) * 0.30))
	var sway := transfer * minf(0.022, 0.009 + stride * 0.013) - 0.004 * cushion
	sway += sin(TAU * (phase - 0.18)) * 0.003
	var shoulder := sin(TAU * (phase - 0.13)) * (0.009 + style.z * 0.48)
	var cloth := style.w * sin(TAU * (phase - 0.27))
	return Vector4(clampf(hip_x + sway, 0.36, 0.64) - hip_x, style.z * cushion, shoulder, cloth)


static func draw_legs(canvas: CanvasItem, kind: String, rect: Rect2, cycles: float, tint: Color) -> void:
	if not supports(kind) or not rect.has_area() or tint.a <= 0.0:
		return
	var profile: Dictionary = PROFILES[kind]
	var pose := sample_feet(kind, cycles)
	var body := sample_body(kind, cycles)
	var pelvis := Vector2(body.x, body.y)
	_draw_leg(canvas, kind, profile, rect, pelvis, pose["far"], pose["far_angle"], pose["far_swing"], pose["far_load"], false, tint)
	_draw_leg(canvas, kind, profile, rect, pelvis, pose["near"], pose["near_angle"], pose["near_swing"], pose["near_load"], true, tint)


static func draw_torso(canvas: CanvasItem, kind: String, rect: Rect2, sprite: Texture2D, tint: Color,
		cycles: float = 0.0, reaction_lean: float = 0.0) -> void:
	if not supports(kind):
		canvas.draw_texture_rect(sprite, rect, false, tint)
		return
	var texture := sprite
	var region := Rect2(Vector2.ZERO, sprite.get_size())
	if sprite is AtlasTexture and sprite.atlas != null:
		texture = sprite.atlas
		region = sprite.region
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var outline: Array = [Vector2.ZERO, Vector2.RIGHT]
	outline.append_array(HEM[kind])
	var texture_size := texture.get_size()
	var body := sample_body(kind, cycles)
	var hip: Vector2 = PROFILES[kind]["hip"]
	for point: Vector2 in outline:
		points.append(rect.position + rect.size * _drape_point(point, hip.y, body, reaction_lean))
		uvs.append((region.position + Vector2(0.5, 0.5) + point * (region.size - Vector2.ONE)) / texture_size)
	canvas.draw_polygon(points, PackedColorArray([tint]), uvs, texture)


static func _drape_point(point: Vector2, waist: float, body: Vector4, reaction_lean: float = 0.0) -> Vector2:
	var upper := 1.0 - smoothstep(0.0, waist, point.y)
	var trail := smoothstep(0.53, 0.98, point.x) * smoothstep(0.10, 0.66, point.y)
	var lean := clampf(reaction_lean, -0.15, 0.15) * upper
	# Shoulders counter the hips while the hem trails late. Deform one painted
	# atlas slice. Recoil adds a bend around the pelvis without sliding it.
	return point + Vector2(body.x + body.z * upper + body.w * trail * 0.58 + lean,
		body.y * (1.0 - upper * 0.69) - body.z * upper * (point.x - 0.5) * 0.27 + body.w * trail)


static func _draw_leg(canvas: CanvasItem, kind: String, profile: Dictionary, rect: Rect2, pelvis: Vector2,
		normalized_foot: Vector2, angle: float, swing: float, load: float, near: bool, tint: Color) -> void:
	var hip_local: Vector2 = profile["hip"]
	hip_local += pelvis + (Vector2(0.014, -0.003) if near else Vector2(-0.025, -0.017))
	var hip := rect.position + rect.size * hip_local
	var sole := rect.position + rect.size * normalized_foot
	var length := rect.size.x * float(profile["boot"]) * (1.0 if near else 0.92)
	var height := rect.size.y * float(profile["foot"])
	sole += _boot_roll_shift(length, height, angle)
	var ankle := sole + Vector2(length * 0.21, -height * 0.65).rotated(angle)
	var knee := _knee_between(hip, ankle, rect.size.y * (0.92 - hip_local.y), swing, load)
	var full_armor: bool = profile["armor"]
	var thigh := rect.size.x * float(profile["thigh"]) * (1.0 if near else 0.90)
	var shin := rect.size.x * float(profile["shin"]) * (1.0 if near else 0.90)
	var pants := _color(profile["cloth"], near, tint)
	var exposed := _color(profile["skin"], near, tint)
	var boot := _color(profile["boot_color"], near, tint)
	var trim := _color(profile["trim"], near, tint)
	var plate := _color(profile["plate"], near, tint)
	var outline := _color(Color("#262019"), near, tint)
	_segment(canvas, hip, knee, thigh, thigh * 0.68, pants, outline)
	_segment(canvas, knee, ankle, shin * 1.16, shin * 0.75, exposed if not full_armor else plate, outline)
	var material := Color(tint.r, tint.g, tint.b, tint.a * 0.67) if near else \
		Color(tint.r * 0.70, tint.g * 0.70, tint.b * 0.70, tint.a * 0.63)
	_limb_paint(canvas, hip, knee, thigh * 0.82, thigh * 0.56, kind, 0, material)
	if full_armor:
		_plate(canvas, hip.lerp(knee, 0.28), knee.lerp(hip, 0.10), thigh * 0.74, plate, trim, outline)
		_plate(canvas, knee.lerp(ankle, 0.07), ankle.lerp(knee, 0.15), shin * 0.74, plate, trim, outline)
		_plate(canvas, hip.lerp(knee, 0.88), knee.lerp(ankle, 0.29), shin * 0.94, plate.lightened(0.07), trim, outline)
	else:
		_ragged_hem(canvas, hip.lerp(knee, 0.86), knee.lerp(ankle, 0.19), thigh * 0.65, pants, trim)
		_boot_wrappings(canvas, knee.lerp(ankle, 0.62), ankle, shin * 0.71, boot, trim)
	_limb_paint(canvas, knee.lerp(ankle, 0.25), ankle, shin * 0.76, shin * 0.56, kind, 1, material)
	_draw_boot(canvas, sole, length, height, angle, boot, trim, outline, kind, material)


static func _knee_between(hip: Vector2, ankle: Vector2, standing_height: float, swing: float, load: float) -> Vector2:
	var span := ankle - hip
	var reach := maxf(span.length(), 0.01)
	var direction := span / reach
	var forward := Vector2(-direction.y, direction.x)
	var upper := maxf(standing_height * 0.58, reach * 0.51)
	var lower := maxf(standing_height * 0.57, reach * 0.51)
	var along := (reach * reach + upper * upper - lower * lower) / (2.0 * reach)
	var bend := sqrt(maxf(upper * upper - along * along, 0.0))
	return hip + direction * along + forward * minf(bend, standing_height * (0.24 + swing * 0.22 + load * 0.08))


static func _color(base: Color, near: bool, tint: Color) -> Color:
	var shade := base if near else base.darkened(0.32)
	return Color(shade.r * tint.r, shade.g * tint.g, shade.b * tint.b, shade.a * tint.a)


static func _faded(color: Color, amount: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * amount)


static func _normal(from: Vector2, to: Vector2) -> Vector2:
	var span := (to - from).normalized()
	return Vector2(-span.y, span.x)


static func _paint(canvas: CanvasItem, points: Array[Vector2], colors: Array[Color]) -> void:
	canvas.draw_polygon(PackedVector2Array(points), PackedColorArray(colors))


static func _limb_paint(canvas: CanvasItem, from: Vector2, to: Vector2, root_width: float,
		tip_width: float, kind: String, patch: int, material: Color) -> void:
	var normal := _normal(from, to)
	var a := normal * root_width * 0.5
	var b := normal * tip_width * 0.5
	_texture_patch(canvas, [from + a, from - a, to - b, to + b], kind, patch, material)


static func _texture_patch(canvas: CanvasItem, quad: Array[Vector2], kind: String, patch: int, material: Color) -> void:
	var atlas: Texture2D = PAINT_ATLASES[kind]
	var region: Rect2 = PAINT_PATCHES[kind][patch]
	region.position.x += atlas.get_width() / 6.0
	var size := atlas.get_size()
	var uvs := PackedVector2Array([region.position / size, Vector2(region.end.x, region.position.y) / size,
		region.end / size, Vector2(region.position.x, region.end.y) / size])
	var edge := _faded(material, 0.75)
	canvas.draw_polygon(PackedVector2Array(quad), PackedColorArray([edge, edge, material, material]), uvs, atlas)


static func _segment(canvas: CanvasItem, from: Vector2, to: Vector2, root_width: float,
		tip_width: float, base: Color, outline: Color) -> void:
	var normal := _normal(from, to)
	var a := normal * root_width * 0.5
	var b := normal * tip_width * 0.5
	_paint(canvas, [from + a, from - a, to - b, to + b], [outline, base.darkened(0.30), outline, outline])
	_paint(canvas, [from + a * 0.86, from - a * 0.78, to - b * 0.78, to + b * 0.84],
		[base.lightened(0.17), base.darkened(0.16), base.darkened(0.24), base])
	canvas.draw_line(from.lerp(to, 0.15) + a * 0.38, from.lerp(to, 0.71) + b * 0.22,
		_faded(base.lightened(0.36), 0.50), maxf(0.65, tip_width * 0.12), true)
	canvas.draw_line(from.lerp(to, 0.44) - a * 0.51, from.lerp(to, 0.58) + b * 0.31,
		_faded(outline, 0.44), maxf(0.65, tip_width * 0.11), true)


static func _plate(canvas: CanvasItem, from: Vector2, to: Vector2, width: float,
		base: Color, trim: Color, outline: Color) -> void:
	var n := _normal(from, to) * width * 0.5
	var a := from + n * 0.72
	var b := from - n * 0.64
	var c := from.lerp(to, 0.52) - n
	var d := to - n * 0.67
	var e := to + n * 0.77
	var f := from.lerp(to, 0.39) + n
	_paint(canvas, [a, b, c, d, e, f],
		[base.lightened(0.18), outline, base.darkened(0.22), outline, base, trim])
	canvas.draw_polyline(PackedVector2Array([d, e, f, a]), _faded(trim, 0.76), maxf(0.70, width * 0.12), true)
	canvas.draw_line(from.lerp(to, 0.49) + n * 0.37, from.lerp(to, 0.71) - n * 0.12,
		_faded(base.lightened(0.28), 0.54), maxf(0.55, width * 0.08), true)


static func _ragged_hem(canvas: CanvasItem, from: Vector2, to: Vector2, width: float, pants: Color, trim: Color) -> void:
	var n := _normal(from, to) * width * 0.5
	_paint(canvas, [from + n, from - n, to - n * 0.81, from.lerp(to, 0.61) - n * 0.31,
		to + n * 0.22, from.lerp(to, 0.73) + n * 0.43, to + n * 0.80],
		[pants.lightened(0.12), pants, pants.darkened(0.35), pants, pants.darkened(0.27), pants, pants.darkened(0.28)])
	canvas.draw_line(from + n * 0.84, to + n * 0.70, _faded(trim, 0.61), maxf(0.55, width * 0.10), true)


static func _boot_wrappings(canvas: CanvasItem, from: Vector2, to: Vector2, width: float, boot: Color, trim: Color) -> void:
	var n := _normal(from, to) * width * 0.5
	_paint(canvas, [from + n, from - n, to - n * 0.67, to + n * 0.77],
		[boot.lightened(0.12), boot.darkened(0.27), boot.darkened(0.28), boot])
	for index in 2:
		var seam := from.lerp(to, 0.27 + 0.35 * index)
		canvas.draw_line(seam + n * 0.93, seam - n * 0.75, _faded(trim, 0.58 - index * 0.10),
			maxf(0.55, width * 0.11), true)


static func _boot_roll_shift(length: float, height: float, angle: float) -> Vector2:
	if is_zero_approx(angle):
		return Vector2.ZERO
	var pivot := Vector2(length * (0.29 if angle > 0.0 else -0.37), 0.0)
	var offset := pivot - pivot.rotated(angle)
	var lowest := -INF
	var scale := Vector2(length, height)
	for point: Vector2 in BOOT_CONTOUR:
		lowest = maxf(lowest, (scale * point).rotated(angle).y + offset.y)
	# The actual silhouette follows the pivot without penetrating the lane,
	# even when tiny shoes are stretched on different aspect ratios.
	return offset - Vector2(0.0, lowest)


static func _draw_boot(canvas: CanvasItem, sole: Vector2, length: float, height: float, angle: float,
		boot: Color, trim: Color, outline: Color, kind: String, material: Color) -> void:
	var shape: Array[Vector2] = []
	for point: Vector2 in BOOT_CONTOUR:
		shape.append(sole + (Vector2(length, height) * point).rotated(angle))
	_paint(canvas, shape, [outline, boot, boot.lightened(0.23), boot.lightened(0.08), trim,
		boot.darkened(0.12), boot.darkened(0.40), outline, outline, outline])
	_texture_patch(canvas, [shape[2], shape[6].lerp(shape[4], 0.26), shape[7], shape[0].lerp(shape[9], 0.36)],
		kind, 2, material)
	canvas.draw_line(shape[2].lerp(shape[3], 0.16), shape[3].lerp(shape[4], 0.40),
		_faded(trim, 0.65), maxf(0.55, height * 0.095), true)
	canvas.draw_line(shape[0].lerp(shape[9], 0.56), shape[8].lerp(shape[7], 0.29),
		_faded(boot.lightened(0.44), 0.42), maxf(0.55, height * 0.075), true)
