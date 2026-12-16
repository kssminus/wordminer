extends SceneTree
## Check battle speed through the same options and combat controls used during play.

const FRAME := 0.025

var checks := 0
var failures := 0


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var game: Control = load("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	var speeds: Array = Array(game.get_script().get_script_constant_map().get("BATTLE_SPEEDS", []))
	_expect(speeds == [1.0, 1.2, 1.5, 2.0], "The speed cycle offers exactly 1, 1.2, 1.5 and 2 times normal speed")
	game._open_menu_page("options")
	var menu := game.find_child("CycleMenuSpeed", true, false) as Button
	var hud := game.find_child("CycleBattleSpeed", true, false) as Button
	_expect(menu != null and menu.is_visible_in_tree() and hud != null, "Both speed controls exist in the game scene")
	if failures == 0:
		var labels: Array[String] = []
		for speed in speeds:
			menu = game.find_child("CycleMenuSpeed", true, false)
			_expect(menu.text.contains(("%.2f" % speed).rstrip("0").rstrip(".")) and not labels.has(menu.text), "The menu labels its current multiplier")
			labels.append(menu.text)
			menu.pressed.emit()
		menu = game.find_child("CycleMenuSpeed", true, false)
		_expect(menu.text == labels[0], "Cycling the menu returns to 1×")
		menu.pressed.emit()
		game._open_menu_page("home")
		game._begin_wave()
		_expect(hud.is_visible_in_tree(), "The speed button is available on the battlefield")
		var hud_labels: Array[String] = []
		for step in speeds.size():
			var speed: float = speeds[(step + 1) % speeds.size()]
			_expect(hud.text.contains(("%.2f" % speed).rstrip("0").rstrip(".")) and not hud_labels.has(hud.text),
				"The combat control labels its current multiplier")
			hud_labels.append(hud.text)
			_check_clocks(game, speed)
			hud.pressed.emit()
		_expect(hud.text == hud_labels[0], "The HUD cycles back to the speed originally selected in options")
		game.battle.weapons.bow.level = 1
		game._refresh()
		game._supply_button.pressed.emit()
		if game._audio_blocks_choices:
			game._voice_finished()
		var elapsed: float = game.battle._elapsed
		var question: Dictionary = game.quiz.duplicate(true)
		var enemy_x: float = game.battle.enemies[0].x
		game._weapons[0].pressed.emit()
		game._answer_pressed(int(question.answer_index))
		_expect(game.quiz == question and game.bank.turn == question.turn, "A concealed question ignores answer shortcuts")
		for frame in 3:
			game._process(FRAME)
			_expect(not game._upgrade_open and game._inspected_weapon == "bow" and game._dock_stats.is_visible_in_tree()
				and not game._dock_quiz.is_visible_in_tree() and game.battle.enemies[0].x < enemy_x
				and is_equal_approx(game.battle._elapsed - elapsed, (frame + 1) * FRAME * float(speeds[1])),
				"Combat advances at the selected speed throughout frame %d of weapon inspection" % (frame + 1))
			enemy_x = game.battle.enemies[0].x
		game._close_weapon_stats()
		_expect(not game._dock_stats.is_visible_in_tree() and hud.text == hud_labels[0] and game.quiz == question
			and game._dock_quiz.is_visible_in_tree() and not game._answer_buttons[0].disabled,
			"Returning from weapon stats preserves the multiplier and the open question")
		elapsed = game.battle._elapsed
		var turn: int = game.quiz.turn
		game._answer_pressed(int(game.quiz.answer_index))
		_expect(game.quiz.turn == turn + 1 and not game._answer_buttons[0].disabled and game._voice_is_answer,
			"The next quiz accepts answers while pronunciation plays at the selected battle speed")
		game._process(FRAME)
		_expect(game.quiz.turn == turn + 1, "A combat tick does not advance the quiz a second time")
		_expect(is_equal_approx(game.battle._elapsed - elapsed, FRAME * float(speeds[1])),
			"Movement while a question is open uses the selected combat speed")
		_expect(is_equal_approx(game._voice.pitch_scale, 1.0) and is_equal_approx(Engine.time_scale, 1.0),
			"Pronunciation and engine time stay at normal speed")
		var before_pause := hud.text
		elapsed = game.battle._elapsed
		var pose_progress: float = game.field._emplacement_cooldown.sling
		game._pause_button.pressed.emit()
		game._process(FRAME)
		_expect(game.field._emplacement_cooldown.sling == pose_progress, "Pause freezes the mount animation")
		_expect(paused and game.battle._elapsed == elapsed, "Pause freezes the battle at a non-default speed")
		game._resume_button.pressed.emit()
		game._process(FRAME)
		_expect(not paused and hud.text == before_pause
			and is_equal_approx(game.battle._elapsed - elapsed, FRAME * float(speeds[1])),
			"Resuming continues at the previously selected speed")
	game.queue_free()
	await process_frame
	print("Battle speed: %d/%d checks." % [checks - failures, checks])
	quit(1 if failures else 0)


func _check_clocks(game: Control, speed: float) -> void:
	var elapsed: float = game.battle._elapsed
	game.battle.enemies[0].x = 0.30
	game.battle.enemies[0].hp = 2000.0
	game.battle._cooldowns["sling"] = 0.0
	game.battle._projectiles.clear()
	game._process(0.0)
	var cooldown: float = game.battle._cooldowns.sling
	var flight: float = game.battle._projectiles[0].remaining
	game._process(FRAME)
	_expect(is_equal_approx(game.battle._elapsed - elapsed, speed * FRAME),
		"Movement and spawning advance at %s×" % speed)
	_expect(is_equal_approx(game.field._emplacement_cooldown.sling, speed * FRAME / cooldown),
		"The visible release matches the model at %s×" % speed)
	_expect(is_equal_approx(game.battle._cooldowns.sling, cooldown - speed * FRAME)
		and is_equal_approx(game.battle._projectiles[0].remaining, flight - speed * FRAME),
		"Reload cadence and projectile flight both advance at %s×" % speed)
