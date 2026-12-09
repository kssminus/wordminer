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
		var mouse := InputEventMouseButton.new()
		mouse.position = at
		mouse.global_position = at
		mouse.button_index = MOUSE_BUTTON_LEFT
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
	game._pause_button.pressed.emit()
	_expect(game._upgrade_open and not paused, "The upgrade modal retains control of the paused battle")
	_key(KEY_ESCAPE)
	_expect(not game._upgrade_open and not paused, "Escape closes an optional upgrade before toggling pause")

	game.battle._spawn_index = game.battle._active_schedule.size()
	var enemies: Array[Dictionary] = [{"id": 90, "x": 0.28, "kind": "walker", "lane": 0, "hp": 8, "max_hp": 8, "stun": 0.0}]
	game.battle.enemies = enemies
	game.battle.weapons["sling"]["ammo"] = 0
	game.battle.weapons["crossbow"]["level"] = 1
	game._weapon_pressed("crossbow")
	game._process(0.02)
	_expect(not game.quiz.is_empty() and game.quiz_weapon == "crossbow" and game._voice_playing
		and game._audio_blocks_choices, "A listening quiz starts while an automatic weapon shoots")
	_expect(game.field._shots.size() == 1 and game.battle._projectiles.size() == 1,
		"The fixture contains an in-flight bow shot in both simulation and rendering")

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
	var timer: Timer = game._headless_voice_timer
	var voice_left := timer.time_left if timer != null else 0.0
	_key(KEY_4)
	_key(KEY_Q)
	_click(game._weapons[3])
	await create_timer(0.28).timeout
	_expect(game.battle._elapsed == wave_elapsed and game.battle.enemies == old_enemies
		and game.battle.traps.is_empty(), "Time, enemies and other hotkeys do not advance during pause")
	_expect(game.field._clock == clock and game.field._shots == shots
		and game.battle._projectiles == projectiles and game.battle._cooldowns == cooldowns,
		"The traveling shot, impact time, and next-fire progress stay frozen together")
	_expect(game.quiz == current_quiz and game._audio_blocks_choices and game._voice_playing
		and (timer.time_left == voice_left if timer != null else game._voice.stream_paused),
		"Quiz options and unfinished pronunciation stay frozen instead of resetting")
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
	_expect(game.quiz == current_quiz and game.quiz_weapon == "crossbow", "The same quiz remains open after resuming")

	game.set_process(false)
	game._voice_finished()
	var incorrect: int = (int(game.quiz["answer_index"]) + 1) % game.quiz["options"].size()
	game._answer_pressed(incorrect)
	var transition_left: float = game._transition_left
	_expect(transition_left > 0.0 and game._answer_locked, "A wrong answer starts its ordinary feedback timer")
	_key(KEY_ESCAPE)
	game.set_process(true)
	await create_timer(0.2).timeout
	_expect(paused and game._transition_left == transition_left and game._answer_locked,
		"Escape can pause during feedback without letting the next question start")
	_click(game._resume_button)
	await create_timer(0.15).timeout
	_expect(not paused and game._transition_left < transition_left,
		"Continue button resumes the same feedback countdown")

	game._pause_button.pressed.emit()
	_expect(paused, "Pause can be toggled repeatedly")
	game.queue_free()
	await process_frame
	await process_frame
	_expect(not paused, "Removing the paused game releases the tree pause")
	print("Word Defense pause: %d/%d checks." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)
