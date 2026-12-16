extends SceneTree
## Exercise pause with real frame processing and actual viewport key events.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)


func _key(keycode: Key) -> void:
	var press := InputEventKey.new()
	press.pressed = true
	press.physical_keycode = keycode
	root.push_input(press)


func _click(control: Control) -> void:
	var at := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for down: bool in [true, false]:
		_mouse_at(at, down)


func _mouse_at(point: Vector2, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = point
	mouse.global_position = point
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	mouse.pressed = down
	root.push_input(mouse, true)


func _run() -> void:
	var scene := load("res://game/main.tscn") as PackedScene
	if scene == null:
		_expect(false, "The actual game scene loads")
		quit(1)
		return
	var game: Control = scene.instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	_expect(not game._pause_button.is_visible_in_tree() and not game._pause_overlay.is_visible_in_tree(),
		"Pause is only offered during combat")
	_key(KEY_ESCAPE)
	_expect(not paused and game.battle.phase == "ready", "Escape in the main menu does not pause")
	game._begin_wave()
	await process_frame
	await process_frame
	var field_rect: Rect2 = game.field.get_global_rect()
	var dock_rect: Rect2 = game._dock_frame.get_global_rect()
	var pause_rect: Rect2 = game._pause_button.get_global_rect()
	_expect(game._pause_button.is_visible_in_tree() and not game._pause_button.disabled
		and pause_rect.size.y >= 45.0 and field_rect.encloses(pause_rect),
		"Combat shows a touch-sized pause button inside the battlefield HUD")
	game._open_upgrade()
	_expect(not game._upgrade_open, "No optional upgrade opens without a saved point")
	game.battle.upgrade_points = 1
	game._refresh()
	game._open_upgrade()
	game._pause_button.pressed.emit()
	_expect(game._upgrade_open and not paused, "The upgrade modal retains control of the paused battle")
	_key(KEY_ESCAPE)
	_expect(not game._upgrade_open and not paused and game.battle.upgrade_points == 1,
		"Escape closes an optional upgrade without spending the saved point or toggling pause")
	game.battle.upgrade_points = 0
	game._refresh()

	game.battle._spawn_index = game.battle._active_schedule.size()
	var enemies: Array[Dictionary] = [{"id": 90, "x": 0.28, "kind": "walker", "lane": 0, "hp": 800, "max_hp": 800, "stun": 0.0}]
	game.battle.enemies = enemies
	game.battle.ammo = 1
	game.bank = preload("res://tests/supply_quiz_fixture.gd").new()
	game.bank.fixed_mode = "tone"
	game._open_supply()
	game._process(0.02)
	_expect(game.quiz.get("mode") == "tone" and game.quiz.audio.is_empty()
		and not game._voice_playing and not game._audio_blocks_choices
		and game._quiz_replay.is_visible_in_tree() and game._quiz_replay.text == "발음 듣기"
		and not game._answer_buttons[0].disabled,
		"A tone question starts silently with optional pronunciation while the automatic weapon fires")
	var stem: String = game._quiz_prompt.text.get_slice("·", 0).strip_edges()
	var tone_marks := RegEx.new()
	tone_marks.compile("[àáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]")
	_expect(game._quiz_prompt.text == game.quiz.prompt and not stem.is_empty()
		and tone_marks.search(stem.to_lower()) == null and game._quiz_prompt.text.contains(game.quiz.meaning)
		and game._quiz_prompt.text.contains("성조"),
		"The question pairs a toneless Vietnamese spelling with its Korean meaning")
	_expect(game.field._shots.size() == 1 and game.battle._projectiles.size() == 1,
		"The fixture contains an in-flight sling shot in both simulation and rendering")

	game._toggle_music()
	_click(game._pause_button)
	game.set_process(true)
	_expect(paused and game._battle_paused and game._pause_overlay.is_visible_in_tree()
		and not game.can_process() and not game.field.can_process() and game._resume_button.can_process(),
		"Pause stops game nodes but leaves the Continue modal interactive")
	_expect(root.gui_get_focus_owner() == game._resume_button,
		"Keyboard focus moves to Continue on the pause modal")
	var clock: float = game.field._clock
	var wave_elapsed: float = game.battle._elapsed
	var old_enemies: Array = game.battle.enemies.duplicate(true)
	var shots: Array = game.field._shots.duplicate(true)
	var projectiles: Array = game.battle._projectiles.duplicate(true)
	var cooldowns: Dictionary = game.battle._cooldowns.duplicate()
	var current_quiz: Dictionary = game.quiz.duplicate(true)
	_key(KEY_3)
	_key(KEY_Q)
	_click(game._weapons[2])
	await create_timer(0.28).timeout
	_expect(game.battle._elapsed == wave_elapsed and game.battle.enemies == old_enemies
		and not game._upgrade_open and not game._dock_stats.is_visible_in_tree(),
		"Time, enemies and weapon shortcuts do not advance during pause")
	_expect(game.field._clock == clock and game.field._shots == shots
		and game.battle._projectiles == projectiles and game.battle._cooldowns == cooldowns,
		"The traveling shot, impact time, and next-fire progress stay frozen together")
	_expect(game.quiz == current_quiz and not game._audio_blocks_choices and not game._voice_playing
		and not game._answer_buttons[0].disabled, "The silent quiz ignores input during pause")
	_expect(game.field.get_global_rect() == field_rect and game._dock_frame.get_global_rect() == dock_rect,
		"The modal does not resize the battlefield or quiz")
	_key(KEY_ESCAPE)
	_expect(not paused and not game._battle_paused and not game._pause_overlay.is_visible_in_tree(),
		"Escape resumes without reopening the modal for the same keypress")
	_expect(not game.music_on and (game._music.stream_paused or DisplayServer.get_name() == "headless"),
		"Resuming respects a previously muted soundtrack")
	await create_timer(0.15).timeout
	_expect(game.battle._elapsed > wave_elapsed and game.field._clock > clock
		and game.battle.enemies != old_enemies, "Combat and animation continue from their frozen values")
	_expect(game.quiz == current_quiz and game._dock_quiz.is_visible_in_tree(), "The same quiz remains open after resuming")

	game.set_process(false)
	await _check_manual_pronunciation(game, current_quiz)
	var incorrect: int = (int(game.quiz["answer_index"]) + 1) % game.quiz["options"].size()
	_click(game._answer_buttons[incorrect])
	var next_quiz: Dictionary = game.quiz.duplicate(true)
	_expect(next_quiz.turn == current_quiz.turn + 1 and next_quiz.mode == "tone"
		and game._voice_is_answer and game._voice_playing and game._voice.stream.resource_path == current_quiz.word_audio
		and not game._answer_buttons[0].disabled and game._quiz_feedback.text.contains("오답"),
		"The intended pronunciation plays even after a mistake, with the next tone question already selectable")
	var timer: Timer = game._headless_voice_timer
	var voice_left := timer.time_left if timer != null else 0.0
	_key(KEY_ESCAPE)
	game.set_process(true)
	await create_timer(0.2).timeout
	_expect(paused and game.quiz == next_quiz and game._voice_is_answer
		and (timer.time_left == voice_left if timer != null else game._voice.stream_paused),
		"Pause holds the new question and the previous answer's unfinished pronunciation")
	_click(game._resume_button)
	await create_timer(0.15).timeout
	_expect(not paused and game.quiz == next_quiz and not game._answer_buttons[0].disabled,
		"Continue returns to the selectable question")
	game.set_process(false)
	await _check_battle_wordbook(game, current_quiz)
	await _check_choice_replacement(game)
	game.bank.fixed_mode = "meaning"
	await _check_level_up_wordbook(game)
	await _check_orientation_layout(game)

	game._pause_button.pressed.emit()
	_expect(paused, "Pause can be toggled repeatedly")
	game.queue_free()
	await process_frame
	await process_frame
	_expect(not paused, "Removing the paused game releases the tree pause")
	print("Word Defense pause: %d/%d checks." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check_manual_pronunciation(game: Control, question: Dictionary) -> void:
	var learning: Dictionary = game.bank.quiz_state()
	var ammo: int = game.battle.ammo
	_click(game._quiz_replay)
	_expect(game._voice_playing and not game._voice_is_answer and game._voice.stream.resource_path == question.word_audio
		and not game._audio_blocks_choices and game._answer_buttons.all(func(button: Button): return not button.disabled),
		"Hear pronunciation plays the tone recording on demand without blocking any choice")
	var timer: Timer = game._headless_voice_timer
	var remaining := timer.time_left if timer != null else 0.0
	_key(KEY_ESCAPE)
	await create_timer(0.16).timeout
	_expect(paused and game.quiz == question and game._voice_playing
		and (timer.time_left == remaining if timer != null else game._voice.stream_paused),
		"Pause freezes manual pronunciation and the unanswered question")
	_click(game._resume_button)
	await process_frame
	await process_frame
	_expect(not paused and game._voice_playing and not game._answer_buttons[0].disabled
		and (timer.time_left < remaining if timer != null else not game._voice.stream_paused),
		"Continue resumes the pronunciation with the choices still available")
	game._quiz_cancel.pressed.emit()
	_key(KEY_Q)
	await process_frame
	await process_frame
	_expect(not game._dock_quiz.is_visible_in_tree() and not game._voice_playing and game._voice.stream == null
		and game._supply_button.is_visible_in_tree() and not game._supply_button.disabled
		and game.bank.quiz_state() == learning and game.battle.ammo == ammo,
		"Closing during pronunciation silences it and hidden answers cannot earn ammo or change progress")
	var saved: Dictionary = game._saved_progress.checkpoint
	_expect(saved.get("question_hidden", false) and saved.get("question") == question and saved.quiz == learning,
		"Closing immediately checkpoints the hidden question with the exact pre-answer learning state")
	_click(game._supply_button)
	await process_frame
	await process_frame
	_expect(game._dock_quiz.is_visible_in_tree() and game.quiz == question and not game._voice_playing
		and game._quiz_replay.is_visible_in_tree() and game.bank.quiz_state() == learning,
		"Reopening restores the same silent tone prompt, choices and answer without issuing a new turn")
	_click(game._quiz_replay)
	_expect(game._voice_playing and not game._audio_blocks_choices, "The reopened question accepts a touch during playback")


func _check_battle_wordbook(game: Control, answered_quiz: Dictionary) -> void:
	var enemy: Dictionary = game.battle.enemies[0]
	enemy.merge({"burn_left": 2.0, "burn_damage": 15.0, "burn_until_tick": 0.4}, true)
	game.field.consume_event({"type": "hit", "weapon": "bow", "kind": "walker", "x": enemy.x,
		"damage": 15, "enemy_id": enemy.id, "burn": true})
	var quiz: Dictionary = game.quiz.duplicate(true)
	var turn: int = game.bank.turn
	var stats: Dictionary = game.bank.stats.duplicate(true)
	var clock: float = game.field._clock
	var effects: Array = game.field._effects.duplicate(true)
	var elapsed: float = game.battle._elapsed
	var nav := game._battle_navigation.get_node("OpenBattleWordbook") as Button
	_click(nav)
	await process_frame
	await process_frame
	var overlay: Control = game._session_overlay
	var book := overlay.find_child("BattleWordbook", true, false) as DefenseWordbookMenu
	_expect(paused and book != null and book.get_global_rect().size.x >= 810 and not game.field.can_process(),
		"The battle wordbook pauses everything but remains interactive")
	if book == null:
		return
	_expect(book.find_child("AddWord", true, false) == null and book._review_rows.size() == game.bank.unlocked_count,
		"Battle wordbook is read-only and lists only unlocked campaign terms")
	var latest: Dictionary = game.bank.entries[game.bank.unlocked_count - 1]
	_expect(book._review_rows.front().id == latest.id and book._review_detail.text.begins_with(latest.word + "\n")
		and book._review_rows.back().id == game.bank.entries.front().id, "Newest unlocked word appears first and opens automatically")
	var total := book.find_child("UnlockedWordCount", true, false) as Label
	var expected_total := "보유 단어 %d개" % game.bank.unlocked_count
	_expect(total != null and total.is_visible_in_tree() and total.text == expected_total,
		"The wordbook header shows the total unlocked vocabulary")
	book._review_search.text = "no-such-word-000"
	book._review_search.text_changed.emit(book._review_search.text)
	_expect(total != null and total.text == expected_total and book._count.text == "검색 결과 0개  ·  1/1",
		"An empty search result leaves the owned total visible")
	var word := String(answered_quiz["word"])
	book._review_search.text = word
	book._review_search.text_changed.emit(word)
	await process_frame
	for button: Button in book._review_scroll_rows.get_children():
		if not button.text.begins_with(word + "  ·  "):
			continue
		_click(button)
		break
	_expect(book._review_detail.text.contains(word) and book._review_detail.text.contains(String(answered_quiz["meaning"]))
		and book._review_stats.text.contains("시도 1회") and book._review_stats.text.contains("0%"),
		"Search opens word and meaning details with the right attempt count and rate")
	_expect(book._review_detail.text.contains("예문") and not book._review_listen.disabled,
		"The unlocked word can show an example and has its own pronunciation")
	_expect(book._review_prev.size.x >= 78 and book._review_next.size.x >= 78 and book._review_next.size.y >= 44,
		"The page-navigation buttons remain legible, full-size touch targets")
	_click(book._review_listen)
	_expect(book._review_audio.stream != null and game.quiz == quiz,
		"The review voice uses a separate audio player without advancing the quiz")
	await create_timer(0.16).timeout
	_expect(game.battle._elapsed == elapsed and enemy.burn_left == 2.0 and game.field._clock == clock
		and game.field._effects == effects and game.bank.turn == turn and game.bank.stats == stats,
		"Arena motion, burn, damage feedback and quiz progress stay frozen while reviewing")
	_click(book.find_child("CloseBattleWordbook", true, false) as Button)
	_expect(not paused and game.quiz == quiz and not game._answer_buttons[0].disabled and game._quiz_feedback.text.contains("오답"),
		"Close restores the next question with the previous answer's verdict")


func _check_choice_replacement(game: Control) -> void:
	await process_frame
	await process_frame
	var old := game._answer_buttons[0] as Button
	var point := old.get_global_transform_with_canvas() * (old.size * 0.5)
	_mouse_at(point, true)
	var quiz_turn: int = game.bank.turn
	var previous: Dictionary = game.quiz
	game._answer_pressed((int(previous.answer_index) + 1) % previous.options.size())
	_expect(game._voice_is_answer and game._voice.stream.resource_path == previous.word_audio
		and not game._audio_blocks_choices and game._quiz_replay.visible,
		"Only the just-answered word plays and the next tone card offers manual pronunciation")
	game._voice_finished()
	game._process(0.5)
	_expect(not game._voice_playing, "There is silence after the answer pronunciation")
	_key(KEY_ESCAPE)
	game._process(1.0)
	_expect(paused and not game._voice_playing, "Pause never starts a tone prompt")
	_key(KEY_ESCAPE)
	game._process(1.0)
	_expect(not game._voice_playing and not game._answer_buttons[0].disabled,
		"Resuming past the listening delay does not autoplay the next tone prompt")
	var current: Dictionary = game.quiz
	var answer_row: Array = game._answer_buttons
	_expect(game.bank.turn == quiz_turn + 1 and not answer_row.has(old), "The next question uses fresh answer controls")
	old.pressed.emit()
	await process_frame
	await process_frame
	_mouse_at(point, false)
	_expect(not game._answer_buttons[0].disabled and game.quiz == current
		and int(game.bank.stats[current.id].answered_turn) < int(current.turn),
		"Neither a stale callback nor a held pointer released on the new question claims an answer")
	for choice: Button in game._answer_buttons:
		_expect(not choice.has_focus() and not choice.button_pressed and not choice.text.contains("오답") and not choice.text.contains("정답"),
			"A new answer has no stale focus, press, or grading labels")
	_click(game._answer_buttons[int(current.answer_index)])
	var following: Dictionary = game.quiz
	_expect(following.turn == current.turn + 1 and game._voice_is_answer
		and game._voice.stream.resource_path == current.word_audio and not game._answer_buttons[0].disabled,
		"A correct touch launches only the answer pronunciation and immediately enables the next card")
	await process_frame
	await process_frame
	_expect(game._voice_playing and game._voice_is_answer, "The previous pronunciation is still playing at the next touch")
	_click(game._answer_buttons[int(following.answer_index)])
	_expect(game.quiz.turn == following.turn + 1 and game._voice_is_answer
		and game._voice.stream.resource_path == following.word_audio and not game._audio_blocks_choices,
		"A consecutive touch replaces the previous feedback with the newly answered word")
	game._voice_finished()
	game._process(1.0)
	_expect(not game._voice_playing and game._voice.stream == null and game._quiz_replay.visible,
		"Neither successful answer queues a spoken prompt")
	var unanswered: Dictionary = game.quiz.duplicate(true)
	var learning: Dictionary = game.bank.quiz_state()
	game._quiz_cancel.pressed.emit()
	game._process(1.0)
	_expect(not game._dock_quiz.is_visible_in_tree() and not game._voice_playing, "Closing a tone quiz leaves no pending audio")
	await _check_weapon_dock(game, learning)
	_click(game._weapons[1])
	_click(game._supply_button)
	_expect(game.quiz == unanswered and game.bank.quiz_state() == learning and not game._dock_stats.is_visible_in_tree()
		and game._dock_quiz.is_visible_in_tree() and not game._voice_playing,
		"Shared ammo restores the same unanswered quiz directly from weapon stats")


func _check_weapon_dock(game: Control, learning: Dictionary) -> void:
	var dock: Rect2 = game._dock_frame.get_global_rect()
	_click(game._weapons[1])
	await process_frame
	await process_frame
	var panel: Control = game._dock_stats
	var title := panel.find_child("WeaponStats", true, false) as Label
	_expect(not game._upgrade_open and not paused and game._inspected_weapon == "sling"
		and panel.is_visible_in_tree() and dock.encloses(panel.get_global_rect()) and game._dock_frame.get_global_rect() == dock
		and title != null and title.text.contains("새총") and title.text.contains("Lv.1")
		and not game._dock_idle.is_visible_in_tree() and not game._dock_quiz.is_visible_in_tree() and game.bank.quiz_state() == learning,
		"The sling opens its stats inside the existing dock without pausing or issuing a question")
	var captions := {"power": "공격력", "range": "사거리", "rate": "발사 간격", "capacity": "공용 탄약고"}
	for branch in captions:
		var label := panel.find_child("Stat_" + branch, true, false) as Label
		var value: Label = game._stats_values[branch]
		_expect(label != null and label.is_visible_in_tree() and dock.encloses(label.get_global_rect())
			and label.text.contains(captions[branch]) and label.text.contains("0/%d" % DefenseBattle.RANK_CAPS[branch])
			and value.is_visible_in_tree() and dock.encloses(value.get_global_rect())
			and value.text == game._upgrade_value("sling", branch, 0) and not title.text.contains(captions[branch]),
			"The %s stat has its own visible label, rank and value" % branch)
	_key(KEY_ESCAPE)
	_expect(paused and game._battle_paused and game._pause_overlay.is_visible_in_tree(),
		"Escape pauses combat while viewing stats")
	_key(KEY_ESCAPE)
	_expect(not paused and panel.is_visible_in_tree() and game._inspected_weapon == "sling",
		"Resume keeps the inspected weapon visible")
	_click(game._weapons[1])
	_expect(not panel.is_visible_in_tree() and game._dock_idle.is_visible_in_tree(),
		"Selecting the same weapon returns to the idle dock")
	_key(KEY_3)
	await process_frame
	await process_frame
	title = panel.find_child("WeaponStats", true, false) as Label
	_expect(not game._upgrade_open and game._inspected_weapon == "crossbow" and title != null and title.is_visible_in_tree()
		and title.text.contains("쇠뇌") and title.text.contains("미보유")
		and panel.find_child("Buy_crossbow", true, false) == null and game.bank.quiz_state() == learning,
		"An unowned weapon shortcut previews its stats without offering a purchase during combat")
	_click(panel.find_child("CloseWeaponStats", true, false) as Button)
	_expect(not panel.is_visible_in_tree() and game._dock_idle.is_visible_in_tree() and not game._supply_button.disabled,
		"Leaving weapon stats returns to the closed quiz dock")


func _trigger_level_up(game: Control) -> void:
	game.battle.xp = game.battle.xp_needed() - 1
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()


func _check_level_up_wordbook(game: Control) -> void:
	game._discard_quiz()
	game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	_trigger_level_up(game)
	await process_frame
	await process_frame
	var words := game._overlay.find_child("LevelWordsPanel", true, false) as PanelContainer
	_expect(words != null and game._required_upgrade, "An ordinary level up presents the unlocked word first")
	if words == null:
		return
	_click(words.find_child("OpenBattleWordbook", true, false) as Button)
	_key(KEY_ESCAPE)
	_expect(not paused and words.is_visible_in_tree(), "Closing the wordbook returns to the unconfirmed new word")
	_click(words.find_child("ConfirmLevelWords", true, false) as Button)
	await process_frame
	await process_frame
	var panel := game._overlay.find_child("LevelUpPanel", true, false) as PanelContainer
	_expect(panel != null and game._required_upgrade and game.battle.upgrade_points > 0,
		"An ordinary level up displays the free upgrade panel")
	if panel == null:
		return
	var upgrade := panel.find_child("Upgrade_range", true, false) as Button
	var coins: int = game.battle.coins
	var points: int = game.battle.upgrade_points
	_click(panel.find_child("OpenBattleWordbook", true, false) as Button)
	await process_frame
	await process_frame
	_expect(paused and game._required_upgrade, "The level-up panel offers the wordbook without spending a point")
	_key(KEY_ESCAPE)
	_expect(not paused and panel.is_visible_in_tree() and game._required_upgrade and game.battle.upgrade_points == points,
		"Escape returns to the exact level-up panel and available choices")
	_click(upgrade)
	_expect(not game._required_upgrade and game.battle.coins == coins and game.battle.upgrade_points == points - 1,
		"The choice after returning costs one point but no coins")

	game.battle.weapons["crossbow"]["level"] = 1
	for id in ["sling", "crossbow"]:
		for branch in game.battle.upgrade_branches(id):
			if branch == "capacity":
				game.battle.capacity_rank = DefenseBattle.RANK_CAPS[branch]
			else:
				game.battle.weapons[id][branch] = DefenseBattle.RANK_CAPS[branch]
	game.bank.unlock_more(game.bank.entries.size())
	_trigger_level_up(game)
	await process_frame
	await process_frame
	var keep := game._overlay.find_child("KeepUpgradePoint", true, false) as Button
	_expect(game._overlay.find_child("ConfirmLevelWords", true, false) == null,
		"An exhausted wordbook advances directly to the level-up reward")
	points = game.battle.upgrade_points
	_expect(keep != null and not keep.disabled, "A capped loadout has a way to dismiss a level-up prompt")
	if keep != null:
		_click(keep)
	_expect(not game._required_upgrade and game.battle.upgrade_points == points,
		"Dismissing an all-maxed level-up keeps the new upgrade point")


func _check_orientation_layout(game: Control) -> void:
	_expect(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == DisplayServer.SCREEN_SENSOR,
		"The packaged Android app allows both portrait and landscape rotation")
	var original_size := root.size
	var original_mode := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	game._discard_quiz()
	game.battle.ammo = 0
	game._open_supply()
	var landscape_height := 0.0
	for resolution: Vector2i in [Vector2i(1280, 800), Vector2i(800, 1280)]:
		root.size = resolution
		await process_frame
		await process_frame
		var landscape := resolution.x > resolution.y
		var viewport: Vector2 = game.get_global_rect().size
		_expect((viewport.x > viewport.y) == landscape, "The UI probe uses the requested tablet aspect ratio")
		var nav: Control = game._battle_navigation
		_expect(nav.is_visible_in_tree() and game.field.get_global_rect().encloses(nav.get_global_rect()),
			"Tablet %s keeps navigation inside the battlefield" % resolution)
		var weapon: Button = game._weapons[0]
		var supply: Rect2 = game._supply_button.get_global_rect()
		_expect(game.get_global_rect().encloses(supply) and supply.encloses(game._ammo_bar.get_global_rect())
			and not supply.intersects(weapon.get_global_rect()),
			"Tablet %s fits the shared ammo gauge beside the weapon buttons" % resolution)
		var height := weapon.get_global_rect().size.y * float(root.size.y) / viewport.y
		if landscape:
			landscape_height = height
		else:
			_expect(height > landscape_height, "Portrait weapon buttons gain actual screen height after rotation")
		_expect(game._answer_grid.columns == (2 if landscape else 1) and game._answer_buttons.size() == 4,
			"Tablet %s uses the orientation's answer column count for four options" % resolution)
		var first: Rect2 = game._answer_buttons[0].get_global_rect()
		for i in game._answer_buttons.size():
			var answer: Button = game._answer_buttons[i]
			var rect := answer.get_global_rect()
			_expect(answer.get_theme_font_size("font_size") == 26 and game._dock_frame.get_global_rect().encloses(rect),
				"Tablet %s fits the full-size Korean answer inside the dock" % resolution)
			if i > 0:
				var prior: Rect2 = game._answer_buttons[i - 1].get_global_rect()
				if landscape and i % 2 == 1:
					_expect(is_equal_approx(rect.position.y, prior.position.y) and rect.position.x >= prior.end.x,
						"Landscape choices share each row without overlapping")
				else:
					_expect(is_equal_approx(rect.position.x, first.position.x) and rect.position.y >= prior.end.y,
						"Each new answer row begins below the preceding row")
		var question: Dictionary = game.quiz.duplicate(true)
		var dock: Rect2 = game._dock_frame.get_global_rect()
		_click(game._weapons[1])
		await process_frame
		await process_frame
		_expect(game._dock_stats.is_visible_in_tree() and not game._dock_quiz.is_visible_in_tree()
			and game._stats_grid.columns == (4 if landscape else 2) and game._dock_frame.get_global_rect() == dock,
			"Tablet %s lays out weapon stats without changing the dock height" % resolution)
		for branch in DefenseBattle.COMMON_BRANCHES:
			var value: Label = game._stats_values[branch]
			_expect(value.is_visible_in_tree() and dock.encloses(value.get_global_rect())
				and value.text == game._upgrade_value("sling", branch, DefenseBattle.RANK_CAPS[branch]),
				"Tablet %s fits the maxed %s value in the dock" % [resolution, branch])
		_click(game._supply_button)
		_expect(game._dock_quiz.is_visible_in_tree() and game.quiz == question and not game._dock_stats.is_visible_in_tree(),
			"Tablet %s returns directly to the original question via shared ammo" % resolution)
		_click(nav.get_node("OpenBattleWordbook") as Button)
		await process_frame
		await process_frame
		var book := game._session_overlay.find_child("BattleWordbook", true, false) as DefenseWordbookMenu
		_expect(paused and book != null and game.get_global_rect().encloses(book.get_global_rect()),
			"Tablet %s fits the unlocked wordbook on screen" % resolution)
		var total := book.find_child("UnlockedWordCount", true, false) as Label
		_click(book.find_child("NextWordPage", true, false) as Button)
		_expect(book._review_page == 1 and total != null and total.text == "보유 단어 %d개" % game.bank.unlocked_count,
			"Paging the fully unlocked collection keeps its total on tablet %s" % resolution)
		var next_word: Dictionary = game.bank.entries[game.bank.unlocked_count - 1 - book.REVIEW_PAGE_SIZE]
		_expect(book._review_detail.text.begins_with(next_word.word + "\n"), "Page two continues the most-recent-first order")
		var expected: Array = game.bank.entries.filter(func(entry: Dictionary) -> bool:
			return entry.word.to_lower().contains("a") or entry.meaning.to_lower().contains("a"))
		expected.reverse()
		book._review_search.text = "a"
		book._review_search.text_changed.emit("a")
		_expect(expected.size() > 1 and book._review_rows == expected and book._review_page == 0,
			"Filtering retains reverse unlock order and starts at the newest matching term")
		_key(KEY_ESCAPE)
	root.content_scale_mode = original_mode
	root.size = original_size
