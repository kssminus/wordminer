extends SceneTree
## Route real button presses through the menu, pause overlay, quiz and armory.
class Recorder extends Node:
	var calls: Array[String] = []

	func play(key: String) -> void:
		calls.append(key)

	func duck_for_voice(_active: bool) -> void:
		pass

	func set_enabled(_active: bool) -> void:
		pass

var _errors := 0
var _checks := 0


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _heard(recorder: Recorder, expected: Array, message: String) -> void:
	_checks += 1
	if recorder.calls != expected:
		_errors += 1
		push_error("%s: heard %s, expected %s" % [message, recorder.calls, expected])
	recorder.calls.clear()


func _run() -> void:
	var game: Control = preload("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	var recorder := Recorder.new()
	game.field.add_child(recorder)
	game.field._audio = recorder
	game._overlay.find_child("WordbooksMenu", true, false).pressed.emit()
	_heard(recorder, ["menu_click"], "Open wordbooks")
	game._overlay.find_child("BackFromWordbooks", true, false).pressed.emit()
	_heard(recorder, ["menu_click"], "Back from the wordbook editor")
	game._overlay.find_child("NewGame", true, false).pressed.emit()
	_heard(recorder, [], "Starting a wave is silent")
	game._pause_button.pressed.emit()
	game._pause_battle()
	_heard(recorder, ["retro_click"], "Pause and ignore repeated request")
	game._resume_button.pressed.emit()
	game._resume_battle()
	_heard(recorder, ["retro_click"], "Resume and ignore repeated request")
	game._effects_button.pressed.emit()
	_heard(recorder, [], "Turning off sound keeps the interface quiet")
	game._effects_button.pressed.emit()
	_heard(recorder, ["menu_click"], "Re-enable sound")
	game.battle.ammo = 0
	game._weapons[1].pressed.emit()
	_heard(recorder, ["menu_click"], "Opening weapon stats plays exactly one menu click")
	game._dock_stats.find_child("CloseWeaponStats", true, false).pressed.emit()
	_heard(recorder, ["menu_click"], "Closing the stats dock plays one click")
	game._weapons[2].pressed.emit()
	_heard(recorder, ["menu_click"], "Previewing unowned weapon stats also plays just one menu click")
	game._supply_button.pressed.emit()
	_heard(recorder, ["menu_click"], "Shared ammo replaces stats with a quiz in one click")
	if game._audio_blocks_choices:
		game._voice_finished()
	var answer := int(game.quiz.answer_index)
	var wrong := (answer + 1) % int(game.quiz.options.size())
	game._answer_buttons[wrong].pressed.emit()
	_heard(recorder, ["wrong"], "Wrong answer gets only error feedback")
	game._quiz_cancel.pressed.emit()
	_heard(recorder, ["menu_click"], "Closing an unanswered question plays only a menu click")
	game.battle.xp = game.battle.xp_needed() - 1
	game._supply_button.pressed.emit()
	_heard(recorder, ["menu_click"], "Shared ammo reopens the same quiz with one click")
	if game._audio_blocks_choices:
		game._voice_finished()
	recorder.calls.clear()
	game._answer_buttons[int(game.quiz.answer_index)].pressed.emit()
	_heard(recorder, ["ui"], "A correct answer plays only the supply cue")
	if game.bank.uses_practice_pacing():
		game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()
	_heard(recorder, ["level_up"], "Combat XP plays the level-up cue separately")
	game._overlay.find_child("ConfirmLevelWords", true, false).pressed.emit()
	_heard(recorder, ["menu_click"], "Acknowledging the unlocked word plays only a menu click")
	game._overlay.find_child("Upgrade_range", true, false).pressed.emit()
	_heard(recorder, ["upgrade"], "Confirming a mandatory upgrade uses the metal strike alone")
	game._close_quiz()
	game.battle.enemies.clear()
	game.battle._spawn_index = game.battle._active_schedule.size()
	game._process(0.02)
	game.battle.barriers.append({"level": 1, "hp": 0})
	game.battle.coins = 0
	game._open_armory()
	game._select_shop("defense")
	recorder.calls.clear()
	game._overlay.find_child("Repair0", true, false).pressed.emit()
	_heard(recorder, [], "Unaffordable barricade repair")
	game.battle.coins = game.battle.defense_cost(0, true)
	game._refresh_overlay()
	game._overlay.find_child("Repair0", true, false).pressed.emit()
	_heard(recorder, ["barricade_repair"], "Paid repair has only its dedicated sound")
	game.queue_free()
	await process_frame
	print("Menu sound routes: %d/%d checks." % [_checks - _errors, _checks])
	quit(1 if _errors else 0)
