extends SceneTree

const Field = preload("res://game/field.gd")
const Edition = preload("res://game/edition.gd")
var FONT = load(Edition.font_path)
var field := Field.new()
var failures := 0
var impacts := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	field.font = FONT
	field.impact.connect(func(_speed): impacts += 1)
	root.add_child(field)
	if Edition.japanese:
		var lesson := preload("res://game/lesson.gd").new()
		for level in range(1,31):
			lesson.start(level)
			for id in lesson.new_words():
				var word := lesson.word(id)
				var b = field.put(id,word,0,Vector2(355,200))
				var width: float = FONT.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,b._font_size).x
				_check(width*b._caption_scale <= b.radius*1.72 and b._font_size >= 14,word+" fits bubble")
				_check(field.hit(b.position+Vector2(width*.46,0))==b,word+" touch near last kana")
				field.clear()
	var lower = field.put("a", "苹果", 0, Vector2(355, 200))
	_check(lower._skin.polygon.size() == 32 and lower._skin.uv.size() == 32, "32 mapped control points")
	var stretch := 0.0
	var squash := 0.0
	var rebound := 0.0
	for i in 160:
		await physics_frame
		stretch = maxf(stretch, lower._stretch[8])
		squash = minf(squash, lower._stretch[8])
		rebound = minf(rebound, lower.linear_velocity.y)
	_check(stretch > 0.05 and squash < -0.06 and rebound < -100.0 and impacts > 0,
			"fall stretches, floor strike compresses, bounces and emits impact")
	_check(absf(lower._velocity[8]) < 0.01 and lower._stretch[8] < 0, "settles with a flat contact patch")
	var unloaded: float = lower._stretch[8]
	var upper = field.put("b", "牛奶", 1, Vector2(355, 350))
	await _ticks(180)
	_check(lower._stretch[8] < unloaded and lower._stretch[24] < 0, "stacked weight compresses both sides")
	var old_y: float = upper.position.y
	for i in 5:
		lower.wrong(Vector2.RIGHT * 25)
		_check(lower._stretch[0] < -0.06, "finger dents the touched side")
		for frame in 30:
			await physics_frame
			_check(is_equal_approx(lower.radius, lower._circle.radius), "collision radius follows inflation")
		_check(is_equal_approx(lower.radius, Field.R * (1.1 + i * 0.1)), "persistent 10 percent growth")
	_check(upper.position.y < old_y - 45.0, "growth lifts the supported bubble")
	_check(field.hit(lower.position + Vector2.RIGHT * 70.0) == lower, "new area is touchable")
	lower.wrong(Vector2.ZERO)
	await _ticks(3)
	_check(absf(lower._skin.position.x) > 0.1 and lower.mistakes == 5, "still shakes at cap")
	await _ticks(90)
	_check(is_equal_approx(lower.radius, Field.R * 1.5) and lower._skin.position.x == 0, "cap and recovery")
	field.burst(lower)
	await _ticks(3)
	_check(is_instance_valid(lower) and lower._skin.scale.x > 1, "pop anticipation")
	await _ticks(180)
	_check(not is_instance_valid(lower) and upper.position.y > Field.BOTTOM - Field.R - 2,
			"sleeping pile wakes and falls after support pops")
	field.clear()
	var left = field.put("c", "茶", 2, Vector2(Field.LEFT + Field.R, Field.BOTTOM - Field.R))
	var right = field.put("d", "水", 3, Vector2(Field.LEFT + 3 * Field.R, Field.BOTTOM - Field.R))
	await _ticks(60)
	var old_x: float = right.position.x
	for i in 6:
		left.wrong(Vector2.UP)
	for i in 150:
		var previous: float = left.radius
		await physics_frame
		_check(left.radius - previous < 0.5, "queued inflation stays bounded")
		_check(left.position.x > Field.LEFT + left.radius - 3 and left.position.y < Field.BOTTOM - left.radius + 3,
				"growth stays within the tank walls")
	_check(right.position.x > old_x + 45.0 and right.position.x < Field.RIGHT - Field.R, "sideways push")
	field.clear()
	var restored = field.put("e", "鸡蛋", 4, Vector2(400, 240), 3)
	_check(restored.mistakes == 3 and is_equal_approx(restored.radius, Field.R * 1.3), "restore saved growth")
	field.clear()
	await _test_overfill()
	if failures == 0:
		print("Bubble: deformation, impact, load, cap, growth, hit, push, pop, release, restore and overfill passed")
	quit(1 if failures else 0)


func _test_overfill() -> void:
	# A deliberately impossible pack tests containment under sustained pressure.
	var tank := Rect2(Field.LEFT, Field.TOP, Field.RIGHT - Field.LEFT, Field.BOTTOM - Field.TOP)
	for row in 6:
		for column in 8:
			var at := Vector2(Field.LEFT + (2 * column + 1) * Field.R, Field.BOTTOM - (2 * row + 1) * Field.R)
			var ball = field.put("a", "苹果", column, at)
			if column == 1 or column == 5:
				for i in 5:
					ball.wrong(Vector2.UP)
	for i in 150:
		await physics_frame
		for ball in field.balls:
			if not tank.grow(1.5 - ball.radius).has_point(ball.position):
				_check(false, "no inflated body can leave the tank")
				return
