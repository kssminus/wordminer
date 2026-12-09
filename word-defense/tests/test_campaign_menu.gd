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


func _click_caption(game: Control, caption: String) -> void:
	for child in game._overlay.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == caption and button.is_visible_in_tree():
			await _click_control(button, caption)
			return
	_expect(false, "An active button labeled %s is available" % caption)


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
		"quiz dock": game.get("_dock_frame"), "weapon controls": game._weapons[0]}
	for name: String in surfaces:
		var surface := surfaces[name] as Control
		_expect(surface != null and surface.is_visible_in_tree() == in_combat,
			"%s shows %s only in combat" % [step, name])


func _contains_visible_label(game: Control, query: String) -> bool:
	for label: Label in game._overlay.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(query):
			return true
	return false


func _where(game: Control, stage: int, local_wave: int, total: int) -> bool:
	return (game.battle.stage_number() == stage and game.battle.stage_wave() == local_wave
		and game.battle.stage_limit() == total and game._hud_wave.text == "스테이지 %d\n웨이브 %d/%d" % [stage, local_wave, total])


func _complete_boss_fixture(game: Control, global_wave: int) -> void:
	# Skip the intervening waves, but let the real model issue the final hit,
	# wave end and checkpoint events rather than writing a simulated save.
	game.battle.phase = "intermission"
	game.battle.wave = global_wave - 1
	game._begin_wave()
	var final_enemy: Dictionary = {"id": 9001, "lane": 0, "kind": "boss", "x": 0.85,
		"hp": 60.0, "max_hp": 60.0, "stun": 0.0}
	var enemies: Array[Dictionary] = [final_enemy]
	game.battle.enemies = enemies
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle._apply_hit(final_enemy, "crossbow", 1000.0)
	_advance(game, 0.02)


func _run() -> void:
	var token := Crypto.new().generate_random_bytes(8).hex_encode()
	_stage_path = "user://campaign-menu-test-%s.json" % token
	_books_path = "user://campaign-books-test-%s.json" % token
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

	await _click(game, "OptionsMenu")
	_expect(game.battle.phase == "ready" and game._menu_page == "options" and _contains_visible_label(game, "옵션"),
		"Options opens a dedicated page without starting the campaign")
	_expect_screen(game, false, "Options submenu")
	game._open_menu_page("home")
	await _settle()
	await _click(game, "StagesMenu")
	_expect(game._menu_page == "stages" and _contains_visible_label(game, DefenseStageCatalog.get_stage(1)["name"])
		and _contains_visible_label(game, "스테이지 10") and _contains_visible_label(game, DefenseStageCatalog.get_stage(10)["name"]),
		"The stage list exposes vocabulary themes from the first through the tenth stage")
	await _click(game, "NextStages")
	_expect(game._overlay.find_child("StageRow11", true, false) != null and _contains_visible_label(game, DefenseStageCatalog.get_stage(11).name),
		"page two lists playable expansion stages")
	await _click(game, "PreviousStages")
	_expect_screen(game, false, "Stage guide")
	game._open_menu_page("home")
	await _settle()
	await _click(game, "WordbooksMenu")
	var children: Array[Node] = game._overlay.find_children("WordbookMenu", "", true, false)
	_expect(game._menu_page == "wordbooks" and children.size() == 1 and children[0] is DefenseWordbookMenu,
		"Wordbooks opens the reusable editor inside the title overlay")
	_expect_screen(game, false, "Wordbook editor")
	await _click(game, "BackFromWordbooks")
	_expect(game._menu_page == "home" and game.battle.phase == "ready", "Returning from Wordbooks leaves the title idle")
	_expect_screen(game, false, "Back from Wordbooks")

	await _click(game, "NewGame")
	_expect(game.battle.phase == "wave" and game.battle.wave == 1 and _where(game, 1, 1, 5)
		and game.bank._stage_focus.has("xin-chao"), "New Game starts stage 1 wave 1 and applies the greetings practice focus")
	_expect_screen(game, true, "New Game")
	_expect(not FileAccess.file_exists(_stage_path), "Starting an active wave does not create a resumable checkpoint")
	game._weapon_pressed("bow")
	_expect(not game.quiz.is_empty() and game._dock_quiz.is_visible_in_tree(),
		"The first weapon can show its quiz after entering combat")
	var studied_id: String = game.quiz.get("id", "")
	game._answer_pressed(int(game.quiz.get("answer_index", -1)))
	game._voice_finished()
	game._close_quiz()
	game.battle.coins = 17
	game.battle.barricade_hp = 6
	game.battle.wall_hp = 13
	game.battle.study_level = 2
	game.battle.xp = 1
	game.battle.upgrade_points = 1
	for _tick in 850:
		if game.battle.phase != "wave":
			break
		if int(game.battle.weapons["bow"]["ammo"]) <= 4:
			game.battle.reload_weapon("bow")
		_advance(game, 0.18)
	_expect(game.battle.phase == "intermission" and game._overlay.visible, "Finishing a normal wave opens intermission")
	var disk := DefenseStageSave.new(_stage_path)
	var progress := disk.load_progress()
	var checkpoint: Dictionary = progress["checkpoint"]
	var expected_coins: int = game.battle.coins
	var expected_bow: int = game.battle.weapons["bow"]["ammo"]
	var expected_wall: int = game.battle.wall_hp
	_expect(checkpoint.get("wave") == 1 and checkpoint.get("stage_wave") == 1 and checkpoint.get("phase") == "intermission"
		and checkpoint.get("coins") == expected_coins and progress["last_clear"].is_empty(),
		"The real intermission persists stage-local progress without marking the whole stage cleared")
	_expect_screen(game, true, "Intermission")
	await _click_caption(game, "메인 메뉴")
	_expect(game.battle.phase == "ready" and game._menu_page == "home", "Leaving intermission returns to the title")
	_expect_screen(game, false, "Return from combat")
	game.queue_free()
	await _settle()

	game = _spawn_scene()
	if game == null:
		_finish()
		return
	await _settle()
	continue_button = _button(game, "ContinueGame")
	_expect(continue_button != null and continue_button.text.contains("스테이지 1") and continue_button.text.contains("1/5"),
		"Continue describes the saved stage and its local wave progress")
	_expect_screen(game, false, "Title with a saved game")
	await _click(game, "ContinueGame")
	_expect(game.battle.phase == "intermission" and game.battle.coins == expected_coins
		and int(game.battle.weapons["bow"]["ammo"]) == expected_bow and game.battle.wall_hp == expected_wall
		and game.battle.study_level == 2 and game.battle.xp == 1 and game.battle.upgrade_points == 1,
		"Reopening and continuing restores resource, equipment and study state at intermission")
	_expect_screen(game, true, "Continue at intermission")
	_expect(game._overlay.find_child("WaveResult", true, false) != null and _button(game, "OpenArmory") != null
		and _button(game, "Upgrade_range") == null and game._overlay.find_child("LevelUpPanel", true, false) == null,
		"Continuing a checkpoint with an unspent point opens the wave result")
	var studied: Dictionary = game.bank.stats.get(studied_id, {})
	_expect(not studied_id.is_empty() and int(studied.get("streak", 0)) == 1 and game.bank.turn == 1,
		"Continuing restores the prior quiz turn and correct-answer history")
	game._begin_wave()
	_expect(game.battle.phase == "wave" and game.battle.wave == 2 and _where(game, 1, 2, 5),
		"Starting after a restored intermission continues from the next local wave")

	_complete_boss_fixture(game, 5)
	_expect(game.battle.phase == "stage_clear" and not game._overlay.visible, "The last boss clears stage 1 before its popup")
	_advance(game, 0.94)
	_expect(game._overlay.visible and _contains_visible_label(game, "스테이지 1 클리어!"),
		"The stage-clear popup identifies stage 1")
	progress = disk.load_progress()
	_expect(progress["checkpoint"].get("phase") == "stage_clear" and progress["last_clear"].get("stage") == 1
		and progress["last_clear"].get("wave") == 5, "The stage clear is both resumable and kept as the latest record")
	game.queue_free()
	await _settle()

	game = _spawn_scene()
	if game == null:
		_finish()
		return
	await _settle()
	continue_button = _button(game, "ContinueGame")
	_expect(continue_button != null and continue_button.text.contains("스테이지 1 클리어"),
		"Continue identifies a completed stage instead of presenting it as an unfinished wave")
	await _click(game, "ContinueGame")
	_expect(game.battle.phase == "stage_clear" and _contains_visible_label(game, "스테이지 1 클리어!"),
		"Continuing after a stage clear restores the correct decision point")
	_expect_screen(game, true, "Continue at stage clear")
	game._begin_wave()
	_expect(game.battle.wave == 6 and game.battle.phase == "wave" and _where(game, 2, 1, 5)
		and game.bank._stage_focus.has("an") and not game.bank._stage_focus.has("xin-chao"),
		"Continuing after the clear enters stage 2 wave 1 with its own vocabulary theme")

	_complete_boss_fixture(game, DefenseBattle.total_waves())
	_advance(game, 0.94)
	progress = disk.load_progress()
	_expect(game.battle.phase == "won" and game.battle.wave == DefenseBattle.total_waves() and _where(game, DefenseBattle.stage_count(), 5, 5)
		and _contains_visible_label(game, "스테이지 %d 클리어!" % DefenseBattle.stage_count()), "The final boss produces the stage 10 completion screen")
	_expect(progress["last_clear"].get("stage") == DefenseBattle.stage_count() and progress["last_clear"].get("wave") == DefenseBattle.total_waves(),
		"The final clear remains available as a record")
	game.queue_free()
	await _settle()

	game = _spawn_scene()
	if game == null:
		_finish()
		return
	await _settle()
	continue_button = _button(game, "ContinueGame")
	game._continue_saved_game()
	_expect((continue_button == null or continue_button.disabled) and game.battle.phase == "ready"
		and disk.load_progress()["last_clear"].get("stage") == DefenseBattle.stage_count(),
		"A completed campaign cannot be resumed, but its record persists")
	_expect(_contains_visible_label(game, "최근 클리어") and _contains_visible_label(game, "스테이지 %d" % DefenseBattle.stage_count()),
		"The main menu displays the final clear as a record")

	var fixture: DefenseWordbooks = game._wordbooks
	var id := fixture.create("개인 연습")
	for entry in [["ăn", "먹다 연습"], ["uống", "마시다 연습"], ["nước", "물 연습"], ["bạn", "친구 연습"]]:
		fixture.put_entry(id, entry[0], entry[1])
	await _click(game, "WordbooksMenu")
	_expect_screen(game, false, "Personal book selection")
	await _click(game, "StartWordbook")
	_expect(game.battle.phase == "wave" and game.battle.wave == 1 and game.bank._is_custom
		and game._active_source.get("id") == id and game.bank.entries.size() == 4,
		"Starting through the real Wordbooks page runs the chosen personal vocabulary")
	_expect_screen(game, true, "Personal wordbook start")
	_expect(disk.load_progress()["last_clear"].get("stage") == DefenseBattle.stage_count(),
		"The previous completion record remains while a personal campaign starts")
	game.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	for path in [_stage_path, _books_path]:
		if not path.is_empty() and FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Word Defense campaign menu: %d/%d checks." % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)
