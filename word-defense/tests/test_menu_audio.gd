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
	game.battle.barricade_hp = 0
	game.battle.coins = 0
	game._barricade_button.pressed.emit()
	_heard(recorder, [], "Unaffordable barricade repair")
	game.battle.coins = game.battle.barricade_repair_cost()
	game._barricade_button.pressed.emit()
	_heard(recorder, ["barricade_repair"], "Paid repair has only its dedicated sound")
	game.battle.weapons["bow"]["ammo"] = 0
	game._weapons[0].pressed.emit()
	_heard(recorder, ["menu_click"], "Selecting a weapon opens the quiz")
	var answer := int(game.quiz.answer_index)
	var wrong := (answer + 1) % int(game.quiz.options.size())
	game._answer_buttons[wrong].pressed.emit()
	_heard(recorder, ["wrong"], "Wrong answer gets only error feedback")
	game._close_quiz()
	game.battle.xp = game.battle.xp_needed() - 1
	game._weapons[0].pressed.emit()
	recorder.calls.clear()
	game._answer_buttons[int(game.quiz.answer_index)].pressed.emit()
	_heard(recorder, ["ui", "level_up"], "Correct answer and resulting level-up have no ordinary click")
	game._overlay.find_child("Upgrade_range", true, false).pressed.emit()
	_heard(recorder, ["upgrade"], "Confirming a mandatory upgrade uses the metal strike alone")
	game.queue_free()
	await process_frame
	print("Menu sound routes: %d/%d checks." % [_checks - _errors, _checks])
	quit(1 if _errors else 0)
