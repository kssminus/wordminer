extends SceneTree
## --headless --fixed-fps 60 --path word-bubble --script res://tests/test_overflow.gd
## All timers, physics and loss transitions run through the normal game loop.
const Game = preload("res://game/main.gd")
const Field = preload("res://game/field.gd")
var g := Game.new()
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func run() -> void:
	seed(74)
	g.record.path = "user://word-bubble-overflow-%s.cfg" % OS.get_process_id()
	g.record.music = false
	g.record.sfx = false
	root.add_child(g)
	await jam(6)
	await jam(5)
	await rescue(false)
	await rescue(true)
	await open_entrance()
	await resume_jam()
	DirAccess.remove_absolute(g.record.path)
	g.queue_free()
	await process_frame
	if failures == 0:
		print("Overflow: repeated mistakes, stability, countdown, rescue, flight, partial pile and resume passed")
	quit(1 if failures else 0)


func load_grid(cols: int, rows := 6, first_row := 0, floor_answer := false) -> void:
	g.start(1)
	g.field.clear()
	for row in range(first_row, rows):
		for col in cols:
			var correct := row == (0 if floor_answer else rows - 1) and col == cols - 1
			var id: String = g.lesson.current_id() if correct else g.lesson.active[1]
			var p := Vector2(Field.LEFT + (2 * col + 1) * Field.R, Field.BOTTOM - (2 * row + 1) * Field.R)
			g.field.put(id, g.lesson.word(id), col, p)


func jam(rows: int) -> void:
	load_grid(8, rows)
	for i in 60:
		await physics_frame
		if g.field.full:
			break
	# Six rows begin jammed. With five, the wrong taps must cause the jam.
	check(g.field.full == (rows == 6), "initial warning should match pile height")
	var warning := 0 if g.field.full else -1
	var step := 13 if rows == 6 else 11
	var elapsed := 0
	var peak := 0.0
	var resets := 0
	var previous := {}
	while g.screen == "play" and elapsed < (360 if rows == 6 else 540):
		# Tap across the pile, including its top. Keep making mistakes through
		# the last second of the warning. Leave the right corner answer intact.
		if elapsed % 3 == 0:
			var target = g.field.balls[(elapsed / 3 * step) % (rows * 8 - 1)]
			g.tap(target.position)
		await physics_frame
		elapsed += 1
		if g.screen != "play":
			break
		if warning == -1:
			if not g.field.full:
				continue
			warning = elapsed
			check(g.field.balls.any(func(b): return b.radius > Field.R), "wrong taps grew bubbles before the jam")
		if not g.field.full:
			resets += 1
		for b in g.field.balls:
			if previous.has(b):
				peak = maxf(peak, b.position.distance_to(previous[b]))
			previous[b] = b.position
	print("Overflow: start=%d taps=%d warning=%d frames=%d warning_lost_frames=%d peak_step=%.2f px"
			% [rows * 8, g.misses, warning, elapsed, resets, peak])
	check(g.misses >= 50 and g.steps == 0, "exercise wrong taps without accidentally solving")
	check(warning >= 0, "repeated growth must eventually block the entrance")
	check(resets == 0, "continued mistakes must not cancel the warning")
	check(peak < 3.0, "compressed bodies should settle without large frame-to-frame jumps")
	check(g.screen == "lose" and elapsed - warning in range(178, 184), "full tank should lose after three seconds")


func rescue(floor_answer: bool) -> void:
	load_grid(8, 6, 0, floor_answer)
	for i in 120:
		await physics_frame
		if g.field.countdown >= 1.0:
			break
	check(g.field.countdown >= 1.0, "rescue fixture should be counting down")
	var answer = g.field.find_answer(g.lesson.answer())
	if answer == null:
		check(false, "missing corner answer")
		return
	g.tap(answer.position)
	# A support pop must allow the column to fall and clear the entrance.
	for i in (60 if floor_answer else 2):
		await physics_frame
		if not g.field.gaps(false).is_empty() and g.field.countdown == 0:
			break
	check(not g.field.gaps(false).is_empty() and g.field.countdown == 0.0, "pop opens entrance and cancels warning")
	# Run past the original loss deadline. A fresh drop can now start its
	# own countdown, but the rescued countdown must not end the stage.
	for i in 140:
		await physics_frame
	check(g.screen == "play" and g.steps == 1, "continue after rescue")


func open_entrance() -> void:
	load_grid(8, 6, 5)
	check(g.field.gaps(false).is_empty(), "falling row should briefly span the entrance")
	for i in 100:
		await physics_frame
		if g.field.full:
			check(false, "airborne row is not a stable obstruction")
			break
	load_grid(4)
	for i in 240:
		await physics_frame
		if g.field.full:
			check(false, "high pile on one side must not start countdown")
			break
	check(g.screen == "play", "one-sided pile allows continuing play")


func resume_jam() -> void:
	load_grid(8)
	# A saved growth target can be larger than the radius at the time of the jam.
	g.tap(g.field.balls.front().position)
	for i in 110:
		await physics_frame
		if g.field.countdown >= 1.0:
			break
	var elapsed := g.field.countdown
	var radius: float = g.field.balls.front().radius
	check(elapsed >= 1.0 and radius < Field.R * 1.1, "pending growth when blocked")
	g.navigate("pause")
	g.navigate("home")
	g.record.resume = {}
	g.record.read()
	if g.record.resume.is_empty():
		check(false, "checkpoint for full board should load")
		return
	g.start(1, true)
	check(is_equal_approx(g.field.countdown, elapsed), "resume remaining warning time")
	check(is_equal_approx(g.field.balls.front().radius, radius), "restore actual size before growth completes")
	var frames := 0
	while g.screen == "play" and frames < 190:
		await physics_frame
		frames += 1
	check(g.screen == "lose" and absf(frames / 60.0 + elapsed - 3.0) < 0.04, "lose at original deadline")
	# Older versions could write impossibly large piles with no countdown.
	load_grid(8)
	g.checkpoint()
	g.record.resume.erase("countdown")
	for entry in g.record.resume.balls:
		entry.resize(5)
		entry[4] = 3
	g.record.write()
	g.record.resume = {}
	g.record.read()
	if g.record.resume.is_empty():
		check(false, "load legacy board")
		return
	g.start(1, true)
	var centre: Vector2 = g.field.balls[10].position
	for i in 60:
		await physics_frame
	check(g.field.full and g.field.balls[10].position == centre, "hold oversized legacy pile on load")
