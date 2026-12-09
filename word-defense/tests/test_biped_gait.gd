extends SceneTree

const Biped = preload("res://game/biped_walk.gd")
const Gait = preload("res://game/grounded_gait.gd")
const KINDS := ["walker", "runner", "armor", "shield", "boss"]
var checks := 0
var failures := 0


func _initialize() -> void:
	for kind: String in KINDS:
		_check_cycle(kind)
	var runner: Vector2 = Biped.sample_feet("runner", 0.73).near
	var boss: Vector2 = Biped.sample_feet("boss", 0.78).near
	_expect(runner.y < boss.y - 0.05, "the runner recovers its foot higher than the boss")
	_expect(Biped.sample_feet("dog", 0.2).is_empty() and Biped.sample_body("bear", 0.4) == Vector4.ZERO,
		"quadrupeds retain the existing atlas walk")
	print("Biped gait: %d/%d checks." % [checks - failures, checks])
	quit(1 if failures else 0)


func _check_cycle(kind: String) -> void:
	var profile: Dictionary = Biped.PROFILES[kind]
	var duty := float(profile.duty)
	var stride := Gait.stride_fraction(kind)
	const EPS := 0.0001
	var start := Biped.sample_feet(kind, 0.0)
	var halfway := Biped.sample_feet(kind, 0.50)
	var flat := Biped.sample_feet(kind, 0.22)
	var push := Biped.sample_feet(kind, duty - 0.012)
	_expect(start.near_angle > 0.1 and is_zero_approx(flat.near_angle) and push.near_angle < -0.10,
		"heel strike, full sole and toe-off remain distinct for " + kind)
	_expect(start.near == halfway.far and start.far == halfway.near, "opposite legs swap roles in " + kind)
	for due in [0.0, duty]:
		var before := Biped.sample_feet(kind, due - EPS)
		var at := Biped.sample_feet(kind, due)
		var after := Biped.sample_feet(kind, due + EPS)
		var before_center: Vector2 = before.near
		var at_center: Vector2 = at.near
		var after_center: Vector2 = after.near
		_expect(absf((at_center.x - before_center.x) / EPS - stride) < 0.005
			and absf((after_center.x - at_center.x) / EPS - stride) < 0.005,
			"one-way foot velocity meets the fixed-contact leg at phase %.2f in %s" % [due, kind])
		_expect(before_center.distance_to(after_center) < 0.0005 and absf(before.near_angle - after.near_angle) < 0.0005,
			"shoe posture does not snap entering or leaving stance for " + kind)
	var base_center: Vector2 = start.near
	var waist := float(profile.hip.y)
	var stance := Biped.sample_body(kind, 0.14)
	var crest_point := Vector2(0.5, 0.0)
	var waist_point := Vector2(0.5, waist)
	var head := Biped._drape_point(crest_point, waist, stance)
	var hips := Biped._drape_point(waist_point, waist, stance)
	_expect(is_equal_approx(Biped._drape_point(crest_point, waist, stance, 0.4).x - head.x, 0.15)
		and is_equal_approx(Biped._drape_point(crest_point, waist, stance, -0.4).x - head.x, -0.15),
		"directional impact bend is compelled to the safe range for " + kind)
	_expect(Biped._drape_point(waist_point, waist, stance, -0.15) == hips
		and Biped._drape_point(waist_point, waist, stance, 0.15) == hips,
		"torso recoil and lunge do not move the pelvis relative to the legs")
	for step in 120:
		var t := float(step) / 120.0
		var pose := Biped.sample_feet(kind, t)
		var next_body := Biped.sample_body(kind, t + EPS)
		var body := Biped.sample_body(kind, t)
		var wrapped_body := Biped.sample_body(kind, t + 3.0)
		_expect(pose.near_planted or pose.far_planted, "at least one leg supports " + kind)
		_expect(is_equal_approx(pose.near.y, Biped.SOLE_Y) if pose.near_planted else pose.near.y <= Biped.SOLE_Y + 0.00001,
			"plant follows the road while recovery clears it for " + kind)
		if pose.near_planted:
			_expect(absf(pose.near.x - stride * t - base_center.x) < 0.00005,
				"a planted coordinate is fixed in the world for " + kind)
		var angles: Array[float] = [pose.near_angle, pose.far_angle]
		for angle in angles:
			for scale in [Vector2(0.08, 0.1), Vector2(0.17, 0.10), Vector2(0.27, 0.1)]:
				var shift := Biped._boot_roll_shift(scale.x, scale.y, angle)
				var deepest := -INF
				for point: Vector2 in Biped.BOOT_CONTOUR:
					deepest = maxf(deepest, (point * scale).rotated(angle).y + shift.y)
				_expect(absf(deepest) <= 0.00001, "rotated boot cannot draw below its contact plane")
		_expect(body.distance_to(wrapped_body) < 0.00005 and body.distance_to(next_body) < 0.00010,
			"pelvis, shoulders and cape follow continuous repeating distance phase for " + kind)
		var crest := Biped._drape_point(Vector2(0.5, 0.0), float(profile.hip.y), body)
		_expect(absf(crest.y) < 0.007, "weight transfer does not bounce the entire upper body")
		if step % 8 == 0:
			var outline: Array = [Vector2.ZERO, Vector2.RIGHT]
			outline.append_array(Biped.HEM[kind])
			var drape := PackedVector2Array()
			for point: Vector2 in outline:
				drape.append(Biped._drape_point(point, float(profile.hip.y), body))
			_expect(Geometry2D.triangulate_polygon(drape).size() == (outline.size() - 2) * 3,
				"animated painted hem never self-intersects in " + kind)


func _expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
