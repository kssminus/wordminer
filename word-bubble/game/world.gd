extends Node2D
## Static sky and meadow. The HUD draws the animated mascot on its own canvas.

const INK := Color("544572")
const PINK := Color("ff96b1")


func _draw() -> void:
	var sky := PackedVector2Array([Vector2.ZERO, Vector2(1280, 0), Vector2(1280, 800), Vector2(0, 800)])
	var zenith := Color("93dbff")
	var horizon := Color("fffbd7")
	draw_polygon(sky, PackedColorArray([zenith, zenith, horizon, horizon]))
	var colors := ["ffa3b5", "ffc893", "fff094", "97ecc3", "8bd6ff", "c6b5ff"]
	var center := Vector2(285, 426)
	draw_arc(center, 298, PI, TAU, 100, Color(1, 1, 1, .55), 95, true)
	for i in colors.size():
		draw_arc(center, 335 - i * 15, PI, TAU, 100, Color(colors[i], .88), 16, true)
	_cloud(Vector2(38, 437), 1.24)
	_cloud(Vector2(594, 445), 1.12)
	_cloud(Vector2(722, 131), .58)
	_cloud(Vector2(1286, 182), 1.6)
	_cloud(Vector2(943, 437), .92)
	_cloud(Vector2(286, 536), .58)
	for pos in [Vector2(225, 69), Vector2(491, 137), Vector2(753, 359), Vector2(342, 264),
			Vector2(1054, 79), Vector2(157, 450), Vector2(660, 530), Vector2(1259, 302)]:
		_star(self, pos, 10, Color(1, 1, 1, .82))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12401
	for i in 40:
		draw_circle(Vector2(rng.randf_range(0, 1280), rng.randf_range(10, 590)),
			rng.randf_range(1.6, 4), Color(1, 1, 1, .6), true, -1, true)
	for hill in [Vector3(-10, 518, 370), Vector3(530, 590, 388), Vector3(1100, 490, 372)]:
		_hill(hill, Color("98e4c0"), Color("c1f7bf"))
	for hill in [Vector3(1280, 582, 452), Vector3(295, 575, 478), Vector3(766, 666, 355)]:
		_hill(hill, Color("aae588"), Color("d6f994"))
	_hill(Vector3(30, 668, 432), Color("72dba3"), Color("b2f297"))
	_hill(Vector3(1120, 674, 590), Color("72dba3"), Color("b2f297"))
	for i in 64:
		var pos := Vector2(rng.randf_range(0, 1280), rng.randf_range(727, 795))
		var width := rng.randf_range(2, 5)
		draw_line(pos, pos + Vector2(-width, -width), Color("54c297"), 3, true)
		draw_line(pos, pos + Vector2(width, -width * 1.6), Color("54c297"), 3, true)
	for i in 26:
		var pos := Vector2(i * 51 + rng.randf_range(-15, 15), rng.randf_range(762, 800))
		_flower(self, pos, rng.randf_range(6, 12), Color.WHITE if i % 3 else Color("ffd3da"))
	_flower(self, Vector2(14, 714), 13, Color.WHITE)
	_flower(self, Vector2(1264, 698), 10, Color("fff5aa"))


func _hill(hill: Vector3, shade: Color, light: Color) -> void:
	var peak := Vector2(hill.x, hill.y)
	draw_circle(peak + Vector2.DOWN * hill.z, hill.z, shade, true, -1, true)
	draw_arc(peak + Vector2.DOWN * hill.z, hill.z - 4, PI, TAU, 90, light, 7, true)


func _cloud(pos: Vector2, scale_factor: float) -> void:
	draw_set_transform(pos, 0, Vector2.ONE * scale_factor)
	var lobes := [Vector3(-80, -28, 28), Vector3(-33, -49, 49), Vector3(19, -67, 67),
		Vector3(67, -39, 39), Vector3(98, -25, 25)]
	for offset in [8, 0]:
		var shade := Color("d0f2ff") if offset else Color("fbfeff")
		draw_rect(Rect2(-80, -25 + offset, 178, 25), shade)
		for lobe in lobes:
			draw_circle(Vector2(lobe.x, lobe.y + offset), lobe.z, shade, true, -1, true)
	draw_set_transform(Vector2.ZERO)


func _flower(c: CanvasItem, pos: Vector2, r: float, color: Color) -> void:
	for i in 5:
		c.draw_circle(pos + Vector2.UP.rotated(TAU * i / 5) * r * .56, r * .46, color, true, -1, true)
	c.draw_circle(pos, r * .39, Color("ffb436"), true, -1, true)


func _star(c: CanvasItem, pos: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.push_back(pos + Vector2.UP.rotated(TAU * i / 8) * Vector2(.8, 1) * (r if i % 2 == 0 else r * .34))
	c.draw_colored_polygon(pts, color)
	pts.push_back(pts[0])
	c.draw_polyline(pts, color, 1, true)


func _oval(c: CanvasItem, pos: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 40:
		pts.push_back(pos + Vector2.from_angle(TAU * i / 40) * Vector2(rx, ry))
	c.draw_colored_polygon(pts, color)
	pts.push_back(pts[0])
	c.draw_polyline(pts, color, .85, true)


## Paws rest on the lower edge. Moods: calm, worried, full, celebrating.
func draw_bunny(c: CanvasItem, center: Vector2, size: float, mood: int, time: float) -> void:
	var scale_factor := Vector2.ONE * size / 100.0
	var worried := mood == 1 or mood == 2
	var yay := mood == 3
	var bob := sin(time * 2.65) * 1.65 - (5 * absf(sin(time * 6)) if yay else 0.0)
	var head := center + Vector2(1.35 * sin(time * 32) if mood == 2 else 0.0, bob) * scale_factor
	var tilt := .07 * sin(time * 3) if not worried else -.05
	var outline := Color("7865a0")
	for side in [-1, 1]:
		var anchor := Vector2(18 * side, -22).rotated(tilt)
		var wiggle: float = (.23 + sin(time * 3.4 + side) * .06 + (.33 if worried else 0.0)) * side
		c.draw_set_transform(head + anchor * scale_factor, tilt + wiggle, scale_factor)
		_oval(c, Vector2.ZERO, 13.5, 31, outline)
		_oval(c, Vector2.ZERO, 10.8, 28.3, Color.WHITE)
		_oval(c, Vector2(0, -3), 6, 20, PINK)
	c.draw_set_transform(head, tilt, scale_factor)
	_oval(c, Vector2(0, 14), 47, 37.5, outline)
	_oval(c, Vector2(0, 14), 44.2, 34.8, Color("f2eaff"))
	_oval(c, Vector2(0, 11), 43.3, 31.7, Color.WHITE)
	_flower(c, Vector2(30, -14), 11.5, Color("ff99bc"))
	_flower(c, Vector2(30, -14), 9.5, Color("ffe583"))
	for side in [-1, 1]:
		var eye := Vector2(17 * side, 12)
		_oval(c, Vector2(29 * side, 21), 8, 4.8, Color("ffb6c4"))
		if yay or fmod(time, 3.8) < .12:
			c.draw_arc(eye + Vector2(0, 3), 5.2, PI + .26, TAU - .26, 12, INK, 3, true)
		else:
			_oval(c, eye, 4.4, 6 if worried else 5.2, INK)
			c.draw_circle(eye - Vector2(1, 2), 1.8, Color.WHITE, true, -1, true)
		if worried:
			c.draw_line(eye + Vector2(-4 * side, -12), eye + Vector2(5 * side, -9), INK, 2.4, true)
	if worried:
		if mood == 2:
			_oval(c, Vector2(0, 25), 4.8, 5.7, INK)
			c.draw_line(Vector2(-43, -31), Vector2(-39, -22), Color("ff7356"), 5, true)
			c.draw_circle(Vector2(-37, -17), 2.5, Color("ff7356"), true, -1, true)
		else:
			c.draw_arc(Vector2(0, 28), 5.5, PI + .14, TAU - .14, 14, INK, 2.65, true)
		_oval(c, Vector2(-32, 3 + 3 * sin(time * 5)), 3.4, 5, Color("61c3f4"))
	elif yay:
		_oval(c, Vector2(0, 25), 6.5, 6.6, INK)
		_oval(c, Vector2(0, 27), 4, 3, PINK)
		_star(c, Vector2(-41, -15), 10 + 2 * sin(time * 8), Color("ffba35"))
		_star(c, Vector2(44, -2), 7 - 2 * sin(time * 8), Color("ffba35"))
	else:
		for side in [-1, 1]:
			c.draw_arc(Vector2(4.6 * side, 18), 4.6, 0, PI, 12, INK, 2.5, true)
	_oval(c, Vector2(0, 15.5), 3.1, 2.3, Color("db719b"))
	c.draw_set_transform(center, 0, scale_factor)
	for side in [-1, 1]:
		var paw := Vector2(side * 26, 45 - (10 * absf(sin(time * 6 + side)) if yay else 0))
		_oval(c, paw, 12.6, 10.7, outline)
		_oval(c, paw, 10.1, 8, Color.WHITE)
		for i in [-1, 1]:
			c.draw_line(paw + Vector2(i * 3, 3), paw + Vector2(i * 3, 7), Color("dbcff3"), 1.5, true)
	c.draw_set_transform(Vector2.ZERO)
