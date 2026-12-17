extends SceneTree
## Use an isolated save. Click the same HUD targets as the player.
const Edition = preload("res://game/edition.gd")
const Game = preload("res://game/main.gd")
var checkpoint_path := "user://wb-study-test-%d.cfg" % OS.get_process_id()
var game
var study
var failures := 0
var reviewed := 0
var practiced := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func launch() -> void:
	game = Game.new()
	game.record.path = checkpoint_path
	game.record.muted = true
	root.add_child(game)
	study = game.study
	await process_frame
	await process_frame


func tap(action: String) -> void:
	await process_frame
	await process_frame
	if not game.hud.buttons.has(action):
		check(false, "Missing %s on %s/%s" % [action,game.screen,study.page])
		return
	var touch := InputEventScreenTouch.new()
	touch.position = game.hud.buttons[action].get_center()
	touch.pressed = true
	game._input(touch)
	touch.pressed = false
	game._input(touch)
	await process_frame


func voice(id: String) -> void:
	check(game.sound.is_speaking() and game.sound._voice.stream.resource_path == study.lesson.audio_path(id),
		"Expected audio %s" % id)


func run() -> void:
	seed(123)
	DirAccess.remove_absolute(checkpoint_path)
	await launch()
	var seen := {}
	for level in range(1,31):
		await tap("start" if level == 1 else "next")
		check(game.screen == "study" and study.page == "meet" and study.lesson.stage == level, "first visit")
		check(study.fresh.size() == 5, "new count")
		for i in study.fresh.size():
			var id: String = study.fresh[i]
			check(not seen.has(id), "already known")
			seen[id] = true
			check(study.index == i, "intro cursor")
			voice(id)
			await tap("repeat")
			voice(id)
			if i == 1:
				await tap("previous")
				voice(study.fresh[0])
				await tap("forward")
				await create_timer(.32).timeout
				voice(id)
			await tap("forward")
			await create_timer(.32).timeout
		check(study.page == "overview" and game.record.introduced == level, "introduction complete")
		for id in study.words:
			check(seen.has(id), "unexpected word")
			var pic = study.pictures[id]
			check(pic is Texture2D and pic.get_size() == Vector2(256,256), "illustration "+id)
			var reading: String = study.lesson.reading(id)
			check(not reading.is_empty() and reading.count(" ") == study.lesson.word(id).count(" "), "word reading")
			for letter in reading:
				check(game.font.base_font.has_char(letter.unicode_at(0)) or game.font.fallbacks[0].has_char(letter.unicode_at(0)), "reading glyph "+letter)
			await tap("hear_"+id)
			voice(id)
			reviewed += 1
		await tap("train")
		check(study.questions.size() == study.fresh.size(), "practice defaults to new")
		if level > 1:
			await tap("back")
			await tap("scope")
			await tap("train")
		check(study.questions.size() == study.words.size(), "all words requested")
		var visited := {}
		for i in study.words.size():
			var target: String = study.questions[i]
			check(study.index == i and not visited.has(target), "one question per item")
			visited[target] = true
			var choices: Array = study.choices.duplicate()
			choices.erase(target)
			check(choices.size() == 2 and choices[0] != choices[1] and not choices.has(target), "distinct options")
			await tap("pick_"+choices[0])
			voice(choices[0])
			check(not study.correct() and study.index == i, "retry on wrong")
			await tap("pick_"+target)
			voice(target)
			check(study.correct(), "recognized correct")
			# Simulate playback end for an accelerated run without a real audio clock.
			game.sound.stop_voice()
			await create_timer(.75).timeout
			practiced += 1
		check(study.page == "ready" and game.field.balls.is_empty() and game.record.resume.is_empty(),
			"no time pressure, board or save during practice")
		await tap("begin")
		check(game.screen == "play" and game.lesson.stage == level and game.score == 0, "game begins fresh")
		game._finish(true)
		await tap("review")
		check(study.reviewing and study.page == "overview", "post-game review")
		await tap("finish_review")
		check(game.screen == "win" and game.lesson.stage == level, "preserve results")
	check(seen.size() == 150 and reviewed == 295 and practiced == 295,"course totals")
	await check_collection()
	await check_routes()
	game.queue_free()
	await create_timer(.32).timeout
	if Edition.english:
		check_table_tennis_save()
	DirAccess.remove_absolute(checkpoint_path)
	if failures == 0:
		print("Study: 150 introductions, 295 overview cards, 295 practice questions, audio, retries, post-game, old saves passed")
	quit(1 if failures else 0)


func check_table_tennis_save() -> void:
	var record = Game.Record.new()
	record.path = checkpoint_path
	record.cleared = 21
	record.missed = {"en-719": true}
	record.resume = {"stage": 22, "steps": 2, "clock": 1.0, "misses": 0,
		"balls": [["en-719", "hit", 0, Vector2(200,500), 0], ["en-719", "치다", 1, Vector2(450,500), 0]],
		"reward": {"target": "hit", "text": "치다"}}
	record.write()
	var restored = Game.Record.new()
	restored.path = checkpoint_path
	restored.read()
	check(restored.unlocked == 22 and restored.missed.has("en-719"), "preserve progress and review")
	check(restored.resume.balls[0][1] == "table tennis" and restored.resume.balls[1][1] == "탁구", "update both answers")
	check(restored.resume.reward == {"target": "table tennis", "text": "탁구"}, "update reward")


func check_collection() -> void:
	await tap("home")
	game.record.missed = {Game.Lesson.introduced_at(1)[0]: true}
	var seen := {}
	for batch in 30:
		await tap("collection" if batch == 0 else "another")
		check(study.collection and study.words.size() == 5, "collection size")
		if batch == 0:
			check(study.words[0]==Game.Lesson.introduced_at(1)[0] and study.words.has(Game.Lesson.introduced_at(30)[0]), "mistakes and last stage")
		for id in study.words:
			check(not seen.has(id), "repeat before full cycle")
			seen[id] = true
		await tap("train")
		for i in 5:
			await tap("pick_"+study.questions[i])
			game.sound.stop_voice()
			await create_timer(.75).timeout
		check(study.page == "ready" and game.record.reviewed.size() == (batch+1)*5,"persist completed sets")
		if batch == 1:
			await tap("finish_review")
			game.queue_free()
			await process_frame
			await launch()
			check(game.record.reviewed.size() == 10, "review progress after restart")
			await tap("collection")
			study.show_page("ready")
	check(seen.size() == 150 and not game.record.missed.has(Game.Lesson.introduced_at(1)[0]), "complete review cycle")
	await tap("another")
	check(game.record.reviewed.is_empty() and study.words.size()==5, "new cycle")
	await tap("back")


func check_routes() -> void:
	await tap("stages")
	check(game.stage_page == 2 and game.hud.buttons.has("stage30"),"track unlocked page")
	await tap("page1")
	await process_frame
	check(game.hud.buttons.has("stage11"),"middle page")
	await tap("page0")
	await tap("stage2")
	check(study.page == "choice", "cleared stage choice")
	await tap("review")
	await tap("train")
	await tap("begin")
	check(game.screen == "play", "skip practice")
	game._finish(false)
	await tap("review")
	check(study.page == "overview" and not study.reviewing, "review after loss")
	await tap("back")
	await tap("retry")
	game.tap(game.field.find_answer(game.lesson.answer()).position)
	await create_timer(.75).timeout
	await tap("pause")
	var position: Vector2 = game.field.balls[0].position
	var time_left: float = game.spawn_time
	await tap("review")
	check(study.reviewing and paused and not game.field.visible, "hidden frozen board")
	await tap("train")
	await create_timer(1.0).timeout
	await tap("finish_review")
	check(game.screen == "pause" and game.field.visible and game.field.balls[0].position == position
		and game.spawn_time == time_left, "pause review preserves board and timer")
	await tap("home")
	var saved: Dictionary = game.record.resume.duplicate(true)
	await tap("stages")
	await tap("page0")
	await tap("stage3")
	await tap("review")
	await tap("begin")
	check(game.screen == "replace" and game.record.resume == saved, "protect checkpoint until confirmation")
	await tap("back")
	await tap("back")
	await tap("back")
	check(game.screen == "home" and game.record.resume == saved, "cancel without losing round")
	var legacy_word: String = game.lesson.word(Game.Lesson.introduced_at(2)[1])
	game.queue_free()
	await process_frame
	var cfg := ConfigFile.new()
	cfg.load(checkpoint_path)
	cfg.erase_section_key("game","introduced")
	cfg.set_value("game","cleared",1)
	var old: Dictionary = cfg.get_value("game","resume")
	old.erase("legacy")
	old.balls = [[Game.Lesson.introduced_at(2)[1],legacy_word,1,Vector2(400,500),0]]
	cfg.set_value("game","resume",old)
	cfg.save(checkpoint_path)
	await launch()
	await tap("resume")
	check(game.screen == "play" and game.lesson.stage == 2 and game.steps == 1 and game.lesson.total == (10 if Edition.japanese else 6)
		and game.lesson.legacy != Edition.japanese, "restore a checkpoint without a legacy flag")
	game._finish(false)
	await tap("home")
	await tap("start")
	check(study.page == "choice", "remembered stage after retry")
