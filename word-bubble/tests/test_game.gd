extends SceneTree
## Run with --headless --fixed-fps 60. Uses an isolated checkpoint.
const Edition = preload("res://game/edition.gd")
const Main = preload("res://game/main.gd")
var checkpoint_path := "user://word-bubble-test-%d.cfg" % OS.get_process_id()
var g
var failures := 0


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	call_deferred("run")


func load_game() -> void:
	g = Main.new()
	g.record.path = checkpoint_path
	g.record.music = false
	g.record.sfx = false
	root.add_child(g)


func run() -> void:
	seed(214)
	DirAccess.remove_absolute(checkpoint_path)
	load_game()
	g.start(1)
	await frames(120)
	var wrong = g.field.find_answer(g.lesson.word(Edition.word_id(98)))
	var touch := InputEventScreenTouch.new()
	touch.position = wrong.position
	touch.pressed = true
	g._input(touch)
	touch.pressed = false
	g._input(touch)
	check(wrong.mistakes == 1 and g.steps == 0 and g.score == 0, "one mistake per touch")
	g.tap(wrong.position)
	check(g.field.find_answer(g.lesson.word(Edition.word_id(100))).hint and wrong.mistakes == 2,"hint after two errors")
	await frames(50)
	g.navigate("pause")
	var at: Vector2 = wrong.position
	await frames(80)
	check(wrong.position == at and g.field.balls.size() == 5, "pause physics and spawning")
	g.navigate("home")
	g.queue_free()
	await frames(2)
	load_game()
	check(not g.record.resume.is_empty() and not g.record.music, "persistent settings and checkpoint")
	g.start(1,true)
	wrong = g.field.find_answer(g.lesson.word(Edition.word_id(98)))
	check(wrong.position.distance_to(at) < 1 and is_equal_approx(wrong.radius,61.2), "load position and growth")
	g.tap(g.field.find_answer(g.lesson.word(Edition.word_id(100))).position)
	await frames(15)
	g.navigate("pause")
	g.navigate("home")
	g.start(1,true)
	await frames(24)
	check(g.steps == 1 and g.lesson.answer() == g.lesson.word(Edition.word_id(98)), "resume during flight")
	g.tap(g.field.find_answer(g.lesson.word(Edition.word_id(98))).position)
	await frames(40)
	check(g.steps == 2 and g.score == 0 and g.field.balls.size() >= 5, "large bubble no bonus")
	await all_stages()
	await entrance()
	await idle()
	check_updated_words()
	g.queue_free()
	await create_timer(.35).timeout
	DirAccess.remove_absolute(checkpoint_path)
	if failures == 0:
		print("Game: touch, growth, hints, pause, restore, 1180 answers, listening, scoring, cleanup, unlock, loss and rescue passed")
	quit(1 if failures else 0)


func check_updated_words() -> void:
	check(g._restored_caption("en-258", "여권") == "여권", "English passport unchanged")
	if Edition.english:
		return
	for item in [[28, "zh-258", "护照", "여권", "地图", "지도"],
			[29, "zh-258", "护照", "여권", "地图", "지도"],
			[30, "zh-950", "祝福", "축복하다", "气球", "풍선"]]:
		var stage: int = item[0]
		var id: String = item[1]
		g.lesson.start(stage)
		var steps := 0
		while not g.lesson.finished() and g.lesson.current_id() != id:
			g.lesson.advance()
			steps += 1
		var pos := Vector2(200, 400)
		g.record.resume = {"stage": stage, "steps": steps, "clock": 1.5, "misses": 2,
			"balls": [[id, item[2], 0, pos, 1, 55.0], [id, item[3], 1, Vector2(450, 400), 0]]}
		g.start(stage, true)
		var ball = g.field.balls[0]
		check(ball.caption == item[4] and ball.hint and g.lesson.answer() == item[4], id + " answer restored")
		check(ball.position == pos and ball.radius == 55.0 and ball.mistakes == 1, id + " physics kept")
		check(g.field.balls[1].caption == item[5] and g.lesson.prompt() == item[5], id + " Korean restored")
		g.tap(pos)
		check(not g.reward.is_empty(), id + " old save is playable")
		g.checkpoint()
		g.record.resume.reward.text = item[2]
		g.record.resume.reward.target = item[2]
		g.start(stage, true)
		check(g.reward.text == item[4] and g.reward.target == item[4], id + " reward updated")
		g.start(stage, true)
		check(g.reward.text == item[4] and g.field.balls[0].caption == item[5], id + " repeat resume")


func all_stages() -> void:
	for stage in range(1,31):
		g.start(stage)
		var tier := mini(2,(stage-1)/3)
		check(g.interval == 3.0 - tier * .5 and g.field.balls.size() == 5 + tier*2, "difficulty")
		await frames(90)
		var count := 0
		while not g.lesson.finished() and count < 41:
			var ball = g.field.find_answer(g.lesson.answer())
			if ball == null:
				check(false, "missing required answer")
				return
			var before: int = g.score
			var listening: bool = g.lesson.prompt().is_empty()
			if listening:
				g.speak()
				g.speak()
				check(g.sound._voice.playing, "pronunciation independently of music and effects")
			g.tap(ball.position)
			if g.reward.is_empty():
				check(false,"tap missed at stage %d step %d" % [stage,count])
				return
			await frames(29)
			check(g.score == before, "no early points")
			await frames(35 if listening else 10)
			check(g.score == before + (400 if listening else 0), "arrival award")
			count += 1
		check(g.steps == g.lesson.total*4 and g.score == 400*g.lesson.total,"stage points")
		check(g.screen == "play" and not g.field.balls.is_empty(), "cleanup required")
		var n: int = g.field.balls.size()
		await frames(185)
		check(g.field.balls.size() == n, "no new bubbles during cleanup")
		for b in g.field.balls.duplicate():
			g.tap(b.position)
		await frames(40)
		check(g.screen == "win" and g.record.unlocked == mini(30,stage+1) and g.record.resume.is_empty(),"win and unlock")


func entrance() -> void:
	g.start(1)
	var f = g.field
	f.clear()
	for i in 8:
		f.put(Edition.word_id(100),g.lesson.word(Edition.word_id(100)),i,Vector2(94+i*103,183))
	f.measure(.3)
	check(not f.full and f.gaps(false).is_empty(), "airborne exclusion")
	for i in 15:
		f.measure(1.0/60)
	check(f.full, "settled full")
	g.tap(f.balls.back().position)
	f.burst(f.balls.back())
	f.measure(.016)
	check(f.countdown == 0 and not f.full, "room on one side cancels countdown")
	g.start(1)
	f.clear()
	for i in 8:
		f.put(Edition.word_id(98),g.lesson.word(Edition.word_id(98)),i,Vector2(94+i*103,183))
	g.ensure_answer()
	check(f.find_answer(g.lesson.word(Edition.word_id(100))) != null and f.balls.size()==8, "answer guaranteed with blocked entrance")


func idle() -> void:
	g.start(1)
	var first_full := -1
	for frame in 12000:
		await physics_frame
		if g.field.full and first_full == -1:
			first_full = frame
			print("Natural full: ", g.field.balls.size(), " bubbles after ", frame/60.0, " seconds")
		if g.screen == "lose":
			check(first_full >= 0 and frame-first_full >= 179, "3 seconds before loss")
			break
	check(g.screen == "lose" and g.record.resume.is_empty(), "natural overflow")
	g.start(1)
	check(g.score == 0 and g.steps == 0 and g.field.balls.size()==5, "retry")
