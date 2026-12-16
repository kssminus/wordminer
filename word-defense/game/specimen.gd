extends Control
## A single atlas per selection. No battle or simulation is run behind the guide.

const Campaign = preload("res://game/campaign.gd")
const BossVisuals = preload("res://game/boss_visuals.gd")
const Roster = preload("res://game/roster_motion.gd")
const Valley = preload("res://game/valley_sky.gd")
var _kind := ""
var _known := false
var _atlas: Texture2D
var _grid := Vector2i(6, 6)
var _clock := 0.0


static func preview(period: int, sunrise := false) -> Control:
	var sky := Valley.new()
	sky.sunrise = sunrise
	sky.setup(period)
	return sky


func _ready() -> void:
	set_process(_known)


func setup(kind: String, known: bool) -> void:
	_kind = kind
	_known = known
	_clock = 0
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var skin := BossVisuals.skin(kind)
	var folder := "roster_walk" if Roster.supports(skin) else "walk_mobile"
	if skin in ["dog", "bear"]:
		folder = "walk_smooth"
	_grid = Vector2i(12, 1) if folder == "walk_smooth" else Vector2i(6, 6)
	_atlas = load("res://assets/arena/%s/%s.png" % [folder, skin])
	set_process(known)
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree() and _known:
		_clock += delta
		queue_redraw()


func _draw() -> void:
	if not _atlas or minf(size.x, size.y) <= 1:
		return
	var is_boss := _kind in Campaign.BOSSES
	var active := fmod(_clock, 4.8) > 2.4
	var form := 1 + floori(fmod(_clock, 14.4) / 4.8) if _kind == "apocalypse" else 1
	var enemy := {
		"kind": _kind, "form": form,
		"warning": clampf(2.4 - fmod(_clock, 4.8), 0, 2) if _known else 0,
		"active": 1 if active else 0,
		"hidden": active and _kind in ["shadow", "nightmare"],
		"shield": 1 if active and _kind in ["stone", "bone", "emperor"] else 0,
	}
	var frame_size := _atlas.get_size() / Vector2(_grid)
	var frame_count := _grid.x * _grid.y
	var frame := floori(_clock * 0.8 * frame_count) % frame_count
	var cell := Vector2(frame % _grid.x, floori(float(frame) / _grid.x))
	var src := Rect2(frame_size * cell, frame_size)
	var height := minf(size.y * 0.78, size.x * 0.82 / maxf(frame_size.aspect(), 1.0))
	var box := Vector2(height * frame_size.aspect(), height)
	var feet := Vector2(size.x * 0.5, (size.y + height) * 0.5)
	var tint := BossVisuals.paint(_kind, form) if _known else Color("#070e19")
	var accent := BossVisuals.color(_kind, form) if _known else Color("#7690ac")
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0c1728"))
	draw_circle(size * 0.5, height * 0.67, Color(accent, 0.055))
	draw_circle(size * 0.5, height * 0.56, Color(accent, 0.075))
	draw_arc(size * 0.5, height * 0.61, 0.0, TAU, 56, Color(accent, 0.21), 1.0, true)
	draw_line(feet - Vector2(box.x * 0.4, 0), feet + Vector2(box.x * 0.4, 0), Color("#08111c"), 5.0, true)
	if is_boss and _known:
		BossVisuals.back(self, enemy, feet, height, _clock)
	if enemy.hidden:
		tint.a = 0.24
	var rect := Rect2(feet - box * Vector2(0.5, 1), box)
	if _kind == "twins":
		var echo := Rect2(rect.position + Vector2(box.x * 0.26, -4), rect.size)
		draw_texture_rect_region(_atlas, echo, src, Color(tint, 0.56))
		rect.position.x -= box.x * 0.24
	draw_texture_rect_region(_atlas, rect, src, tint)
	if is_boss and _known:
		BossVisuals.front(self, enemy, feet, height, _clock)
