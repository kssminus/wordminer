extends SceneTree
## Campaign navigation and durable checkpoints against the real main scene.

var _checks := 0
var _failures := 0
var _stage_path := ""
var _books_path := ""


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)


func _settle() -> void:
	await process_frame
	await process_frame


func _advance(game: Control, seconds: float) -> void:
	for _frame in ceili(seconds / 0.02):
		game._process(0.02)
		if game._required_upgrade:
			var confirm := _button(game, "ConfirmLevelWords")
			if confirm != null:
				confirm.pressed.emit()
			var reward := _button(game, "Upgrade_power")
			if reward == null:
				_expect(false, "A level-up has a usable reward action")
				return
			reward.pressed.emit()


func _spawn_scene() -> Control:
	var scene := load("res://game/main.tscn") as PackedScene
	if scene == null:
		_expect(false, "The campaign scene must load")
		return null
	var game: Control = scene.instantiate()
	game.set("stage_save_path", _stage_path)
	game.set("wordbooks_path", _books_path)
	if game.get("stage_save_path") != _stage_path or game.get("wordbooks_path") != _books_path:
		game.free()
		_expect(false, "Campaign fixtures must use isolated test files")
		return null
	root.add_child(game)
	game.set_process(false)
	if game.get("battle") == null or game.get("_overlay") == null:
		game.queue_free()
		_expect(false, "The campaign scene must build successfully")
		return null
	return game


func _button(game: Control, node_name: String) -> Button:
	return game._overlay.find_child(node_name, true, false) as Button


func _click(game: Control, node_name: String) -> void:
	await _click_control(_button(game, node_name), node_name)


func _click_control(button: Button, description: String) -> void:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		_expect(false, "%s must be visible and enabled" % description)
		return
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		button.get_viewport().push_input(event, true)
	await _settle()


func _expect_screen(game: Control, in_combat: bool, step: String) -> void:
	var menu := game.get("_menu_screen") as Control
	var combat := game.get("_game_screen") as Control
	var menu_overlay := game.get("_menu_overlay") as Control
	var combat_overlay := game.get("_combat_overlay") as Control
	_expect(menu != null and combat != null and menu_overlay != null and combat_overlay != null
		and menu_overlay != combat_overlay and menu.is_visible_in_tree() != in_combat
		and combat.is_visible_in_tree() == in_combat
		and game._overlay == (combat_overlay if in_combat else menu_overlay),
		"%s switches the live screen and routes overlays to the selected screen" % step)
	var surfaces := {"battlefield": game.get("field"), "HUD": game.get("_hud_wave"),
		"quiz dock": game.get("_dock_frame"), "weapon controls": game._weapons[0],
		"shared supply": game._supply_button, "shared ammo bar": game._ammo_bar}
	for name: String in surfaces:
		var surface := surfaces[name] as Control
		_expect(surface != null and surface.is_visible_in_tree() == in_combat,
			"%s shows %s only in combat" % [step, name])


func _contains_visible_label(game: Control, query: String, detail := "") -> bool:
	for label: Label in game._overlay.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(query) and (detail.is_empty() or label.text.contains(detail)):
			return true
	return false


func _where(game: Control, stage: int, local_wave: int, total: int) -> bool:
	return (game.battle.stage_number() == stage and game.battle.stage_wave() == local_wave
		and game.battle.stage_limit() == total and game._hud_wave.text == "%s\n웨이브 %d/%d" % [game.Campaign.time_for(stage), local_wave, total])


func _set_fixture_paths() -> void:
	var token := Crypto.new().generate_random_bytes(8).hex_encode()
	_stage_path = "user://campaign-menu-test-%s.json" % token
	_books_path = "user://campaign-books-test-%s.json" % token


func _timetable_at(game: Control, number: int) -> bool:
	var cell := _button(game, "Stage%d" % number)
	var start := _button(game, "StartStage")
	return cell != null and cell.is_visible_in_tree() and cell.text.contains(game.Campaign.time_for(number)) \
		and start != null and start.is_visible_in_tree() and game._selected_stage == number


func _finish_first_stage(game: Control) -> void:
	# Shorten the horde, leaving the actual kill, wave-end, save and UI paths intact.
	for wave in range(1, 6):
		_expect(_where(game, 1, wave, 5), "First stage reaches wave %d" % wave)
		if game.battle.enemies.is_empty():
			_expect(false, "A new wave starts with a live target")
			return
		game.battle._spawn_index = game.battle._active_schedule.size()
		var foe: Dictionary = game.battle.enemies.front()
		game.battle._apply_hit(foe, "sling", foe.max_hp)
		_advance(game, 3.0)
		await _settle()
		if wave < 5:
			_expect(game.battle.phase == "intermission" and _button(game, "OpenArmory") != null
				and _button(game, "StartStage") == null, "Wave %d offers maintenance without a timetable" % wave)
			var next := _button(game, "NextWave")
			var stages := _button(game, "StagesMenu")
			_expect(next != null and stages != null and stages.text == "스테이지 선택"
				and next.get_parent() == stages.get_parent() and next.position.y == stages.position.y
				and next.position.x + next.size.x <= stages.position.x, "Stage selection sits beside next wave %d" % wave)
			await _click(game, "NextWave")


func _test_stage_result_navigation() -> void:
	_set_fixture_paths()
	var game := _spawn_scene()
	if game == null:
		return
	await _settle()
	await _click(game, "NewGame")
	game.battle.coins = game.battle.get_cost("bow")
	for answer in 6:
		game.bank.record(game.bank.make_question("meaning"), true)
	# Finish on a level-up to cover the delayed transition after the reward panel.
	game.battle.xp = game.battle.xp_needed() - 5
	await _finish_first_stage(game)
	_expect(game.battle.phase == "stage_clear" and game.battle.clears == {"1": 1}
		and _timetable_at(game, 2), "Clearing 06:00 opens the timetable at 06:10 after the reward")
	if not _timetable_at(game, 2):
		game.queue_free()
		await _settle()
		return
	_expect(_contains_visible_label(game, "06:00 클리어!") and _button(game, "StartStage").text.contains("06:10")
		and not _contains_visible_label(game, "스테이지"), "Result distinguishes the cleared time from the next time")
	_expect(not _button(game, "StartStage").disabled and game.battle.study_level == 2
		and game.bank.unlocked_count == 9, "Next stage is playable and earned growth is visible")
	await _click(game, "Stage3")
	_expect(_timetable_at(game, 3) and _button(game, "StartStage").disabled, "06:20 is preview-only")
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_SPACE
	shortcut.pressed = true
	game._unhandled_input(shortcut)
	_expect(game.battle.phase == "stage_clear" and _timetable_at(game, 3), "Space cannot bypass a locked time")
	await _click(game, "Period5")
	_expect(_timetable_at(game, game.Campaign.STAGES) and _button(game, "StartStage").disabled, "Final battle remains locked")
	await _click(game, "Period0")
	await _click(game, "Stage1")
	var price: int = game.battle.get_cost("bow")
	var coins: int = game.battle.coins
	await _click(game, "OpenArmory")
	_expect(_button(game, "Shop_bow").text.contains("구매 가능") and _button(game, "Shop_bow").get_theme_color("font_color") == game.GOLD,
		"An available first purchase is called out in the inventory")
	_expect(not _button(game, "Shop_fire_arrow").text.contains("구매 가능"), "A missing required weapon prevents the purchase highlight")
	await _click(game, "Shop_bow")
	var buy := _button(game, "Buy_bow")
	_expect(buy.text.contains("공용 용량 +8발  ·  즉시 지급 6발"), "The offer distinguishes capacity from immediate ammo")
	_expect(buy.text.contains("신규 구매") and buy.get_theme_stylebox("normal").bg_color == game.GOLD and not buy.disabled,
		"A new purchase has a gold action distinct from normal upgrades")
	var before_bow: int = game.battle.ammo
	await _click(game, "Buy_bow")
	_expect(game.battle.ammo_capacity() == 28 and game.battle.ammo == before_bow + 6,
		"A bow adds eight spaces and immediately supplies six rounds")
	_expect(_button(game, "Buy_bow") == null and _button(game, "Shop_bow").text.contains("보유 중"), "The purchase mark clears after buying")
	var ability := _button(game, "Buy_fire_arrow")
	_expect(ability.disabled and ability.text.contains("부족") and ability.get_theme_stylebox("normal").bg_color != game.GOLD,
		"Unaffordable offers are muted, disabled and show how many coins are missing")
	await _click(game, "BackToWaveResult")
	_expect(_timetable_at(game, 1) and game.battle.coins == coins - price,
		"Workshop returns to the chosen time and charges the purchase once")
	var progress: Dictionary = game.bank.quiz_state()
	var weapons: Dictionary = game.battle.weapons.duplicate(true)
	await _click(game, "StartStage")
	_expect(game.battle.phase == "wave" and _where(game, 1, 1, 5) and game.battle.kills == 5
		and game.battle.weapons == weapons and game.bank.quiz_state() == progress,
		"Replaying the cleared hour keeps purchases, kills and the complete study state")
	_expect(game.battle.ammo == 14 and game._supply_button.text.contains("14 / 28"),
		"Replaying an hour starts at half the equipped capacity, replacing the workshop balance")
	await _finish_first_stage(game)
	_expect(game.battle.clears == {"1": 2} and game.battle.last_reward == game.Campaign.stage(1).clear
		and _timetable_at(game, 2), "Replay opens the next time without paying the first-clear bonus twice")
	coins = game.battle.coins
	await _click(game, "StartStage")
	_expect(game.battle.phase == "wave" and _where(game, 2, 1, 5) and game.battle.kills == 10
		and game.battle.coins == coins and game.battle.weapons == weapons and game.bank.quiz_state() == progress,
		"06:10 starts at wave one with all permanent progress")
	_expect(game.battle.ammo == 14, "The next time slot also starts with half of 28 rounds")
	game.battle.award_study_xp(game.battle.xp_needed())
	game._deliver_events()
	game._refresh()
	await _settle()
	await _click(game, "Upgrade_capacity")
	_expect(game.battle.ammo_capacity() == 29 and game.battle.ammo == 14,
		"Upgrading shared capacity during a wave does not grant extra ammo")
	game.battle.ammo = 0
	game.battle.wall_hp = 1
	game.battle.enemies[0].x = 0.0
	_advance(game, 0.2)
	await _settle()
	_expect(game.battle.phase == "lost" and _timetable_at(game, 2) and not _button(game, "StartStage").disabled
		and _button(game, "StartStage").text.contains("다시 도전") and _button(game, "StartStage").text.contains("06:10"),
		"Defeat returns to the failed time for a retry")
	await _click(game, "StartStage")
	_expect(game.battle.phase == "wave" and _where(game, 2, 1, 5) and game.battle.wall_hp == game.battle.max_wall_hp
		and game.battle.clears == {"1": 2} and game.battle.coins == coins and game.bank.quiz_state() == progress,
		"Retry restores the wall but neither skips a stage nor awards another clear")
	_expect(game.battle.ammo == 15 and game._supply_button.text.contains("15 / 29"),
		"Retry rounds half of the upgraded odd capacity up")
	game._request_main_menu()
	game._confirm_battle_exit()
	await _settle()
	var resume := _button(game, "ContinueGame")
	_expect(resume != null and resume.text.contains("06:10") and not resume.text.contains("스테이지")
		and _contains_visible_label(game, "최근 클리어", "06:00")
		and not _contains_visible_label(game, "스테이지"), "Home distinguishes the current time and last clear")
	await _click(game, "ContinueGame")
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.enemies.clear()
	_advance(game, 0.2)
	await _settle()
	await _click(game, "StagesMenu")
	_expect(_timetable_at(game, 2), "The wave result highlights the current time")
	await _click(game, "Stage1")
	_expect(_button(game, "StartStage").text == "06:00  ·  1웨이브부터 시작", "Switching advertises a wave-one restart")
	await _click(game, "StartStage")
	_expect(_where(game, 1, 1, 5) and game.battle.phase == "wave" and game.battle.ammo == 15
		and game.battle.clears == {"1": 2} and game.battle.weapons.bow.level > 0
		and game._stage_store.load_progress().checkpoint.stage == 1, "Switching time keeps purchases and saves wave one")
	game.queue_free()
	await _settle()


func _reopen_supply(game: Control, question: Dictionary, progress: Dictionary, step: String) -> void:
	_expect(game._dock_idle.is_visible_in_tree() and not game._dock_quiz.is_visible_in_tree()
		and not game._supply_button.disabled and game.bank.quiz_state() == progress,
		"%s keeps the unanswered question hidden and study history unchanged" % step)
	game._supply_button.pressed.emit()
	_expect(game._dock_quiz.is_visible_in_tree() and game.quiz == question and game.bank.quiz_state() == progress,
		"%s restores the same question, turn and shuffled choices without a new draw" % step)
	var options: Array = question.options
	var ordered: bool = game._answer_buttons.size() == options.size()
	for i in options.size():
		ordered = ordered and game._answer_buttons[i].text.ends_with(options[i])
	_expect(ordered, "%s renders each answer on its original button" % step)


func _test_hidden_supply() -> void:
	_set_fixture_paths()
	var game := _spawn_scene()
	if game == null:
		return
	await _settle()
	await _click(game, "NewGame")
	game._supply_button.pressed.emit()
	# Start with an actual answer on record, then leave the second question pending.
	if game.quiz.is_empty() or game._answer_buttons.is_empty():
		_expect(false, "Opening supply displays the first question and answer buttons")
		game.queue_free()
		await _settle()
		return
	game._answer_buttons[game.quiz.answer_index].pressed.emit()
	var question: Dictionary = game.quiz.duplicate(true)
	var progress: Dictionary = game.bank.quiz_state()
	_expect(progress.turn == 2 and progress.practice_correct == 1, "A real answer precedes the pending question")
	game._quiz_cancel.pressed.emit()
	var closed: Dictionary = game._stage_store.load_progress().checkpoint
	_expect(closed.get("question_hidden", false) and closed.get("question") == question
		and closed.get("quiz") == progress, "Closing writes the unanswered question before autosave or exit")
	_advance(game, 0.02)
	_reopen_supply(game, question, progress, "Closing and reopening")
	game._quiz_cancel.pressed.emit()
	game._request_main_menu()
	game._confirm_battle_exit()
	game.queue_free()
	await _settle()
	game = _spawn_scene()
	if game == null:
		return
	await _settle()
	var saved: Dictionary = game._saved_progress.get("checkpoint", {})
	_expect(saved.get("question_hidden", false) and saved.get("question") == question and saved.get("quiz") == progress,
		"The disk checkpoint distinguishes a hidden question from an open one")
	await _click(game, "ContinueGame")
	_expect(game.battle.ammo == 12, "Continuing a wave keeps the earned rounds above half capacity")
	_reopen_supply(game, question, progress, "Relaunch and continue")
	game._quiz_cancel.pressed.emit()
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.enemies.clear()
	_advance(game, 0.2)
	var intermission: Dictionary = game._saved_progress.checkpoint
	_expect(game.battle.phase == "intermission" and intermission.phase == "intermission"
		and intermission.get("question_hidden", false) and intermission.get("question") == question,
		"The intermission checkpoint retains the pending question")
	await _settle()
	await _click(game, "StagesMenu")
	await _click(game, "Stage2")
	_expect(_timetable_at(game, 2) and _button(game, "StartStage").disabled, "An unfinished hour cannot unlock the next time")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_SPACE
	game._unhandled_input(key)
	_expect(game.battle.phase == "intermission" and _timetable_at(game, 2), "Space cannot skip the time picker")
	key.physical_keycode = KEY_ESCAPE
	game._unhandled_input(key)
	await _settle()
	await _click(game, "StagesMenu")
	await _click(game, "BackToWaveResult")
	_expect(game._saved_progress.checkpoint == intermission and game.battle.phase == "intermission",
		"Previewing times and returning leaves the checkpoint intact")
	await _click(game, "NextWave")
	_expect(_where(game, 1, 2, 5), "A fresh wave starts before reopening supply")
	_expect(game.battle.ammo == 12, "An ordinary wave transition preserves ammo within a time slot")
	_reopen_supply(game, question, progress, "Next wave")
	game._quiz_cancel.pressed.emit()
	game.battle.ammo = 0
	game.battle.wall_hp = 1
	game.battle.enemies[0].x = 0.0
	_advance(game, 0.2)
	await _settle()
	_expect(game.battle.phase == "lost", "The run ends while a question is hidden")
	await _click(game, "StartStage")
	_expect(_where(game, 1, 1, 5), "Retry starts the same battle from wave one")
	_reopen_supply(game, question, progress, "Defeat and retry")
	game._answer_buttons[question.answer_index].pressed.emit()
	_expect(game.bank.turn == progress.turn + 1 and game.bank.practice_correct == 2
		and game.quiz.get("turn") == progress.turn + 1 and game.quiz != question,
		"Answering the restored question records one answer and advances exactly one turn")
	game._quiz_cancel.pressed.emit()
	game._request_main_menu()
	game._confirm_battle_exit()
	await _settle()
	await _click(game, "NewGame")
	game._new_run()
	var fresh: Dictionary = game._saved_progress.checkpoint
	_expect(not fresh.has("question") and not fresh.get("question_hidden", false)
		and game.bank.turn == 0 and game.bank.practice_correct == 0, "New game drops the pending question and study history")
	game._supply_button.pressed.emit()
	_expect(game.quiz.get("turn") == 1 and game.bank.turn == 1, "A new game issues its own first question")
	game.queue_free()
	await _settle()


func _run() -> void:
	await _test_hidden_supply()
	_clean_fixtures()
	await _test_stage_result_navigation()
	_clean_fixtures()
	_set_fixture_paths()
	var game := _spawn_scene()
	if game == null:
		_finish()
		return
	await _settle()
	var continue_button := _button(game, "ContinueGame")
	_expect(game.battle.phase == "ready" and game._menu_page == "home" and game._overlay.visible,
		"The first launch opens the home menu without starting a battle")
	_expect_screen(game, false, "Initial title")
	for node_name in ["NewGame", "WordbooksMenu", "OptionsMenu", "StagesMenu"]:
		var button := _button(game, node_name)
		_expect(button != null and button.is_visible_in_tree(), "Title has %s" % node_name)
	_expect(continue_button == null or continue_button.disabled, "Continue is unavailable without a compatible checkpoint")
	_expect(_button(game, "StagesMenu").text == "스테이지 선택", "The time picker keeps its menu name")

	await _click(game, "OptionsMenu")
	_expect(game.battle.phase == "ready" and game._menu_page == "options" and _contains_visible_label(game, "옵션"),
		"Options opens a dedicated page without starting the campaign")
	_expect_screen(game, false, "Options submenu")
	_expect(_button(game, "ToggleListening") == null, "Vietnamese has no listening questions or unused audio toggle")
	await _click(game, "CycleMenuSpeed")
	_expect(game._speed_index == 1, "The battle speed option takes effect")
	game._open_menu_page("home")
	await _settle()
	await _click(game, "BestiaryMenu")
	_expect(_contains_visible_label(game, "0 / 34"), "No entries granted before first kill")
	await _click(game, "Entry33")
	_expect(_contains_visible_label(game, "05:00"), "Last unknown boss hints at final stage")
	game._open_menu_page("home")
	await _settle()
	await _click(game, "StagesMenu")
	await _click(game, "Period3")
	await _click(game, "Stage109")
	_expect(_timetable_at(game, 109) and _contains_visible_label(game, "00:00")
		and not _contains_visible_label(game, "스테이지"), "The midnight time opens without a numeric stage label")
	await _click(game, "Period5")
	_expect(_button(game, "StartStage").disabled, "Locked time is viewable but cannot be started")
	await _click(game, "Period0")
	await _click(game, "StartStage")
	_expect_screen(game, true, "Start from timetable")
	_expect(_where(game, 1, 1, 5), "Starts at 06:00")
	_advance(game, 13.0)
	_expect(game.battle.kills > 0, "At least one real kill")
	game._open_supply()
	var current: Dictionary = game.quiz.duplicate(true)
	var elapsed: float = game.battle._elapsed
	var kills: int = game.battle.kills
	var coins: int = game.battle.coins
	game._request_main_menu()
	game._confirm_battle_exit()
	game.queue_free()
	await _settle()
	game = _spawn_scene()
	await _settle()
	_expect(game._speed_index == 1, "Options survive process restart")
	continue_button = _button(game, "ContinueGame")
	_expect(continue_button != null and continue_button.text.contains("06:00") and continue_button.text.contains("1/5")
		and not continue_button.text.contains("스테이지"), "Restored checkpoint displays its time and wave")
	await _click(game, "BestiaryMenu")
	_expect(_contains_visible_label(game, "격퇴") and not _contains_visible_label(game, "코인"), "Known enemy exposes count, no reward")
	game._open_menu_page("home")
	await _settle()
	await _click(game, "ContinueGame")
	_expect(game.battle.kills == kills and game.battle.coins == coins and is_equal_approx(game.battle._elapsed, elapsed), "Exit and resume preserve exact state")
	_expect(not current.is_empty() and current == game.quiz, "Exit resumes the same open question and turn")
	# Advance to the first workshop and exercise purchases and repairs by touch.
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.enemies.clear()
	game.battle.coins = 50000
	game.battle.wall_hp -= 2
	_advance(game, 3.0)
	await _settle()
	var saved_wave: Dictionary = game._stage_store.load_progress().checkpoint
	_expect(saved_wave.get("question_hidden", false) and saved_wave.get("question") == current,
		"Wave completion saves an open question as hidden even without pressing Close")
	await _click(game, "OpenArmory")
	await _click(game, "Shop_defense")
	await _click(game, "Repair-1")
	_expect(game.battle.wall_hp == 16, "Workshop repairs the wall")
	for i in 3:
		await _click(game, "Build%d" % i)
	await _click(game, "Build1")
	_expect(game.battle.barriers.size() == 3 and game.battle.barriers[1].level == 2, "Independent rows")
	_expect(_button(game, "Shop_bow").text.contains("구매 가능") and _button(game, "Shop_bow").get_theme_color("font_color") == game.GOLD,
		"An available first purchase is called out in the inventory")
	_expect(not _button(game, "Shop_fire_arrow").text.contains("구매 가능"), "A missing required weapon prevents the purchase highlight")
	await _click(game, "Shop_bow")
	var buy := _button(game, "Buy_bow")
	_expect(buy.text.contains("신규 구매") and buy.get_theme_stylebox("normal").bg_color == game.GOLD and not buy.disabled,
		"A new purchase has a gold action distinct from normal upgrades")
	await _click(game, "Buy_bow")
	_expect(_button(game, "Buy_bow") == null and _button(game, "Shop_bow").text.contains("보유 중"), "The purchase mark clears after buying")
	await _click(game, "Shop_fire_arrow")
	_expect(_button(game, "Buy_fire_arrow").get_theme_stylebox("normal").bg_color == game.GOLD, "New special abilities use the same gold action")
	await _click(game, "Buy_fire_arrow")
	await _click(game, "Extra_fire_arrow")
	_expect(game.battle.weapons.bow.extra == 1 and game.battle.weapons.bow.burn == 0, "Extra duration is independent from free damage ranks")
	await _click(game, "Shop_crossbow")
	var before_crossbow: int = game.battle.ammo
	await _click(game, "Buy_crossbow")
	_expect(game.battle.ammo_capacity() == 36 and game.battle.ammo == before_crossbow + 1,
		"A crossbow adds eight spaces and only one immediate round")
	await _click(game, "BackToWaveResult")
	game._request_main_menu()
	game._continue_saved_game()
	_expect(game.battle.weapons.bow.extra == 1 and game.battle.barriers[1].hp == 16, "Purchases restored")
	_expect(game.battle.ammo == before_crossbow + 1 and game.battle.ammo_capacity() == 36,
		"Resuming maintenance neither refills the reserve nor repeats the purchase grant")
	# Complete the last fight using its own transformation and kill rules.
	for n in range(1, game.Campaign.STAGES):
		game.battle.clears[str(n)] = 1
	game.battle.wave = DefenseBattle.total_waves() - 1
	game._begin_wave()
	var boss: Dictionary = game.battle.enemies.front()
	game.battle._spawn_index = game.battle._active_schedule.size()
	for form in 3:
		game.battle._apply_hit(boss, "crossbow", 100000.0)
	_advance(game, 3.5)
	await _settle()
	_expect(game.battle.phase == "won" and _contains_visible_label(game, "정답률"), "Sunrise shows activity summary")
	_expect(_timetable_at(game, game.Campaign.STAGES) and not _button(game, "StartStage").disabled, "Ending offers the final time again")
	_expect(game.battle.discovered("apocalypse"), "Clearing final stage unlocks final boss")
	await _click(game, "Period3")
	await _click(game, "Stage120")
	var panel_size: Vector2 = game._overlay_body.get_parent().size
	_expect(_timetable_at(game, 120) and panel_size.x <= root.content_scale_size.x and panel_size.y <= root.content_scale_size.y,
		"Even the full night grid fits alongside the sunrise and the ending summary")
	game._request_main_menu()
	await _settle()
	await _click(game, "StartSurvival")
	_expect(game.battle.endless and game.battle.wave == 1 and game.battle.weapons.bow.extra == 1, "Endless carries permanent items")
	_expect(game.battle.ammo == 18 and game._supply_button.text.contains("18 / 36"),
		"Survival starts with half the reserve for all three weapons")
	game.battle.ammo = 0
	_advance(game, 95.0)
	_expect(game.battle.phase == "lost" and game.battle.wall_hp == 0, "Cannot survive without resupplying")
	_expect(_button(game, "StartStage") == null, "Survival defeat keeps its own result screen")
	game._request_main_menu()
	game._open_menu_page("stages")
	await _settle()
	await _click(game, "Period0")
	await _click(game, "Stage2")
	await _click(game, "StartStage")
	_expect(_where(game, 2, 1, 5) and game.battle.clears.has(str(game.Campaign.STAGES)) and not game.battle.endless, "Free play after a survival loss")
	game._request_main_menu()
	game._confirm_battle_exit()
	await _settle()
	await _click(game, "NewGame")
	_expect(game._menu_page == "replace", "New game asks before replacing progress")
	game._new_run()
	_expect(game.battle.kills == 0 and game.battle.clears.is_empty() and game._speed_index == 1, "New campaign retains preferences")
	game.queue_free()
	await _settle()
	_finish()


func _clean_fixtures() -> void:
	for path in [_stage_path, _books_path, _stage_path + ".cfg"]:
		if not path.is_empty() and FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _finish() -> void:
	_clean_fixtures()
	print("Word Defense campaign menu: %d/%d checks." % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)
