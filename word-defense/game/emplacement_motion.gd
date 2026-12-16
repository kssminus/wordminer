extends RefCounted
## The sprites share their original SVG canvas. Only the moving layers are posed.
const BASE := {
	"bow": preload("res://assets/arena/emplacements/bow.svg"),
	"sling": preload("res://assets/arena/emplacements/sling.svg"),
	"crossbow": preload("res://assets/arena/emplacements/crossbow.svg"),
}
const CURVE := {
	"bow": preload("res://assets/arena/emplacements/bow_curve.svg"),
	"crossbow": preload("res://assets/arena/emplacements/crossbow_curve.svg"),
}
const POCKET := preload("res://assets/arena/emplacements/sling_pocket.svg")
const LOAD := {
	"bow": preload("res://assets/arena/emplacements/bow_arrow.svg"),
	"sling": preload("res://assets/arena/emplacements/sling_stone.svg"),
	"crossbow": preload("res://assets/arena/emplacements/crossbow_bolt.svg"),
}
const SHADOW := Color(0.08, 0.05, 0.03, 0.28)
const EMPTY := Color(0.77, 0.76, 0.74)


# x is the release pose, y the visibility of the next round. Use the model's
# interval even on the last shot. The gauge reads zero throughout that shot.
static func pose(weapon: String, progress: float, supplied: bool, reduced: bool) -> Vector2:
	if reduced:
		return Vector2(0.0, float(supplied))
	var sling := weapon == "sling"
	var bolt := weapon == "crossbow"
	var snap := 0.105 if sling else 0.058 if bolt else 0.075
	var release := smoothstep(0.0, snap, progress)
	var settle := maxf(0.0, (progress - snap) / snap)
	release += sin(settle * 4.8) * exp(-settle * 1.9) * (0.24 if sling else 0.14)
	if not supplied:
		return Vector2(release, 0.0)
	var recover := smoothstep(0.29 if bolt else 0.23, 0.74 if bolt else 0.94, progress)
	var load_start := 0.7 if bolt else 0.42 if sling else 0.28
	return Vector2(release * (1.0 - recover), smoothstep(load_start, load_start + 0.2, progress))


static func draw(canvas: CanvasItem, weapon: String, bounds: Rect2, progress: float, supplied: bool, reduced: bool) -> void:
	var motion := pose(weapon, progress, supplied, reduced)
	var tint := Color.WHITE if supplied else EMPTY
	var base: Texture2D = BASE[weapon]
	canvas.draw_texture_rect(base, Rect2(bounds.position + Vector2(-1.2, 1.5), bounds.size), false, SHADOW)
	if weapon == "sling":
		canvas.draw_texture_rect(base, bounds, false, tint)
		_draw_sling(canvas, bounds, tint, motion)
		return
	var bow := weapon == "bow"
	var shift := (12.0 if bow else 8.0) * motion.x
	var top := Vector2(27, 4) if bow else Vector2(58, 2)
	var bottom := Vector2(27, 66) if bow else Vector2(55, 45)
	var middle := Vector2(11, 36) if bow else Vector2(27, 24)
	top.x += shift
	bottom.x += shift
	middle.x += (30.0 if bow else 39.0) * motion.x
	var scale := bounds.size / (Vector2(80, 74) if bow else Vector2(92, 52))
	var line := PackedVector2Array([bounds.position + top * scale, bounds.position + middle * scale,
		bounds.position + bottom * scale])
	canvas.draw_polyline(line, Color("#31251e"), 2.5, true)
	canvas.draw_polyline(line, Color("#fff0c9") * tint, 1.15, true)
	canvas.draw_texture_rect(base, bounds, false, tint)
	_draw_curve(canvas, CURVE[weapon], bounds, shift * scale.x, tint)
	if motion.y > 0.0:
		# The bow's arrow follows the draw. The bolt settles into place later.
		var offset := Vector2(motion.x * 30.0, (1.0 - motion.y) * 5.0) if bow else Vector2(0, -8.0 * (1.0 - motion.y))
		canvas.draw_texture_rect(LOAD[weapon], Rect2(bounds.position + offset, bounds.size), false, Color(Color.WHITE, motion.y))


static func _draw_sling(canvas: CanvasItem, bounds: Rect2, tint: Color, motion: Vector2) -> void:
	var scale := bounds.size / Vector2(68, 54)
	var offset := Vector2(29, -12) * motion.x * scale
	var at := bounds.position
	var bands := PackedVector2Array([at + Vector2(29, 6) * scale,
		at + Vector2(16, 21) * scale + offset, at + Vector2(58, 12) * scale])
	canvas.draw_polyline(bands, Color("#2a201c"), 3.6, true)
	canvas.draw_polyline(bands, Color("#f1bd7a") * tint, 1.9, true)
	var pocket := Rect2(at + offset, bounds.size)
	canvas.draw_texture_rect(POCKET, pocket, false, tint)
	if motion.y > 0.0:
		pocket.position.y -= 6.0 * (1.0 - motion.y)
		canvas.draw_texture_rect(LOAD.sling, pocket, false, Color(Color.WHITE, motion.y))


# The two textured halves share a fixed center edge. Moving only the outside
# edges keeps the grip on its stand, including during screen shake.
static func _draw_curve(canvas: CanvasItem, art: Texture2D, bounds: Rect2, shift: float, tint: Color) -> void:
	if is_zero_approx(shift):
		canvas.draw_texture_rect(art, bounds, false, tint)
		return
	var across := Vector2(bounds.size.x, 0)
	var center := bounds.position + Vector2(0, bounds.size.y * 0.5)
	for edge in [0.0, 1.0]:
		var tip := bounds.position + Vector2(shift, bounds.size.y * edge)
		canvas.draw_polygon(PackedVector2Array([center, center + across, tip + across, tip]),
			PackedColorArray([tint]), PackedVector2Array([Vector2(0, 0.5), Vector2(1, 0.5),
				Vector2(1, edge), Vector2(0, edge)]), art)
