extends SceneTree

const Arena = preload("res://game/battle_view.gd")
var _count := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		push_error(message)


func _run() -> void:
	var field := Arena.new()
	root.add_child(field)
	field.sound_enabled = false
	field.set_process(false)
	field.consume_event({"type": "fire", "x": 0.66, "enemy_id": 20, "weapon": "bow"})
	var shot: Dictionary = field._shots.front()
	var fixed_target: Vector2 = shot.target
	for field_size: Vector2 in [Vector2(1000, 420), Vector2(1267, 415), Vector2(1216, 543),
			Vector2(1216, 1290), Vector2(1415, 415)]:
		field.size = field_size
		var world: Rect2 = field._world
		var zoom: float = field._zoom
		var scale_xy := field_size / world.size
		_check(is_equal_approx(scale_xy.x, scale_xy.y) and is_equal_approx(zoom, scale_xy.x),
			"Castle, road and moving actors share a uniform scale at %s" % field_size)
		_check(world.end.y >= 419.99 and world.position.y <= 0.01 and world.size.x >= 999.99,
			"The complete tower and battle lane fit %s" % field_size)
		var sky_size := Vector2(world.size.x, 200.0 - world.position.y)
		var source: Rect2 = field._backdrop.sky_region(sky_size)
		var painted := Rect2(Vector2.ZERO, field._backdrop.VALLEY.get_size())
		_check(painted.grow(0.01).encloses(source) and is_equal_approx(source.size.aspect(), sky_size.aspect()),
			"Painting fills the horizon with the source aspect at %s" % field_size)
		_check(field._lane_point(field._at(0.0)).x == field.WALL_X and
			is_equal_approx(field._lane_point(field._at(1.0)).x, world.end.x - 22.0),
			"Wall and spawning edge stay aligned through rotation")
		_check(shot.target == fixed_target and is_equal_approx(field._lane_point(shot.target).x,
			field._lane_point(field._foe_feet(0.66, 20)).x),
			"Shots in flight and enemy feet remain aligned when the viewport changes")
		var sprite: Texture2D = field.ENEMY_SPRITES["walker"]
		_check(is_equal_approx(field._zombie_width("walker", sprite) / field._zombie_height("walker"),
			sprite.get_size().aspect()), "Characters retain the art aspect")
	field.queue_free()
	await process_frame
	print("Arena framing: %d/%d checks." % [_count - _failed, _count])
	quit(1 if _failed else 0)
