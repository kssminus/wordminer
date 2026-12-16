extends SceneTree
## Exercise the input and combat events whose audio routing spans several screens.
const Arena = preload("res://game/battle_view.gd")
const Feedback = preload("res://game/feedback_audio.gd")

class Recorder extends Node:
	var calls: Array[String] = []

	func play(key: String) -> void:
		calls.append(key)

	func duck_for_voice(_active: bool) -> void:
		pass


var _count := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, detail: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		push_error(detail)


func _check_event(arena: Arena, recorder: Recorder, event: Dictionary, expected: Array) -> void:
	recorder.calls.clear()
	arena.consume_event(event)
	_expect(recorder.calls == expected, "%s produced %s, expected %s" % [event, recorder.calls, expected])
	for key in recorder.calls:
		_expect(key in Feedback.KEYS, "%s is registered with the audio player" % key)


func _check_shop_audio() -> void:
	var game: Control = preload("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	var recorder := Recorder.new()
	game.field.add_child(recorder)
	game.field._audio = recorder
	game._begin_wave()
	recorder.calls.clear()
	game.battle.enemies.clear()
	game.battle._spawn_index = game.battle._active_schedule.size()
	game._process(0.02)
	game._open_armory()
	_expect(game._upgrade_open and game.battle.phase == "intermission", "Wave completion opens the optional armory on request")
	game.battle.barriers.append({"level": 1, "hp": 0})
	game._select_shop("defense")
	recorder.calls.clear()
	game.battle.coins = 0
	game._improve_defense(0, true)
	_expect(recorder.calls.is_empty() and game.battle.barriers[0].hp == 0, "An unaffordable barricade repair is silent")
	game.battle.coins = game.battle.defense_cost(0, true)
	game._improve_defense(0, true)
	game._improve_defense(0, true)
	_expect(recorder.calls == ["barricade_repair"] and game.battle.coins == 0, "A paid repair produces one hammering sequence; retrying a full barricade is silent")
	recorder.calls.clear()
	game.battle.coins = 0
	game._select_shop("crossbow")
	game._purchase("crossbow", "unlock")
	_expect(recorder.calls.is_empty(), "Browsing and an unaffordable purchase are silent")
	game.battle.coins = game.battle.get_cost("crossbow")
	game._purchase("crossbow", "unlock")
	game._purchase("crossbow", "unlock")
	_expect(recorder.calls == ["purchase"] and game.battle.coins == 0, "A paid unlock sounds once, including when retried")
	recorder.calls.clear()
	game._purchase("sling", "power")
	_expect(recorder.calls.is_empty(), "An upgrade without points is silent")
	game.battle.upgrade_points = 1
	game._purchase("sling", "power")
	_expect(recorder.calls == ["upgrade"] and game.battle.weapons["sling"].power == 1, "An optional upgrade sounds once")
	game._close_upgrade()
	game._begin_wave()
	game.battle.xp = game.battle.xp_needed() - 1
	game.battle.ammo = 0
	game._open_supply()
	if game._audio_blocks_choices:
		game._voice_finished()
	recorder.calls.clear()
	game._answer_pressed(int(game.quiz.get("answer_index", -1)))
	_expect(recorder.calls.count("ui") == 1 and not recorder.calls.has("menu_click"), "A correct answer that replenishes ammunition produces one reward cue")
	_expect(not game._required_upgrade and not recorder.calls.has("level_up"), "A correct answer does not trigger a level-up")
	if game.bank.uses_practice_pacing():
		game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()
	_expect(game._required_upgrade and recorder.calls.count("level_up") == 1, "Combat XP opens the mandatory upgrade with the celebration")
	game._overlay.find_child("ConfirmLevelWords", true, false).pressed.emit()
	recorder.calls.clear()
	game._purchase("sling", "unlock")
	game._purchase("sling", "invalid")
	_expect(recorder.calls.is_empty(), "A mandatory upgrade rejects invalid input silently")
	game._purchase("sling", "range")
	game._purchase("sling", "range")
	_expect(recorder.calls == ["upgrade"] and not game._upgrade_open and game.battle.weapons["sling"].range == 1,
		"Confirming the mandatory choice sounds once and closes the panel")
	game.queue_free()


func _run() -> void:
	var arena := Arena.new()
	root.add_child(arena)
	for key: String in ["purchase", "upgrade", "barricade_hit", "barricade_break", "barricade_repair", "breach", "ui", "boss_spawn", "boss_defeat", "menu_click", "wave_clear", "stage_clear", "coin", "game_over", "retro_click"]:
		var index := Feedback.KEYS.find(key)
		var player: AudioStreamPlayer = arena._audio._players[key]
		_expect(player.stream == Feedback.CLIPS[key], "%s uses the selected recorded clip" % key)
		arena._audio.duck_for_voice(true)
		_expect(is_equal_approx(player.volume_db, Feedback.LEVELS[index] - Feedback.VOICE_DUCK_DB), "%s leaves room for pronunciation" % key)
		arena._audio.duck_for_voice(false)
	_expect(arena._audio._players["menu_click"].process_mode == Node.PROCESS_MODE_ALWAYS, "Menu clicks can finish while the game is paused")
	var audio := arena._audio as Feedback
	var defeat: AudioStreamPlayer = audio._players.boss_defeat
	_expect(defeat.stream != audio._players.boss_spawn.stream and is_equal_approx(defeat.stream.get_length(), 1.68)
		and defeat.volume_db > audio._players.boss_spawn.volume_db, "A distinct, prominent defeat groan")
	var normal_db: float = audio._players.stage_clear.volume_db
	audio._make_room_for_groan()
	_expect(audio._players.stage_clear.volume_db == normal_db - 8.0, "The first beat leaves room for the groan")
	audio.duck_for_voice(true)
	audio._celebration_fade.custom_step(1.2)
	_expect(is_equal_approx(audio._players.stage_clear.volume_db, normal_db - Feedback.VOICE_DUCK_DB),
		"Restoring the fanfare still respects pronunciation")
	audio.duck_for_voice(false)
	audio._make_room_for_groan()
	audio.set_enabled(false)
	_expect(audio._players.stage_clear.volume_db == normal_db and not audio._celebration_fade.is_valid(),
		"Muting effects resets the temporary mix")
	audio.set_enabled(true)
	var recorder := Recorder.new()
	arena.add_child(recorder)
	arena._audio = recorder
	_check_event(arena, recorder, {"type": "wave_start"}, [])
	_check_event(arena, recorder, {"type": "wave_end", "stage_clear": false}, ["wave_clear"])
	_check_event(arena, recorder, {"type": "wave_end", "stage_clear": true}, ["stage_clear"])
	_check_event(arena, recorder, {"type": "wave_end", "stage_clear": true, "won": true}, ["stage_clear"])
	for index in 3:
		_check_event(arena, recorder, {"type": "fire", "weapon": "bow", "salvo_index": index, "salvo_size": 3},
			["bow"] if index == 0 else [])
	for boss in DefenseBattle.BOSS_ROTATION:
		_check_event(arena, recorder, {"type": "spawn", "kind": boss}, ["boss_spawn"])
		_check_event(arena, recorder, {"type": "kill", "kind": boss, "coins": 15}, ["boss_defeat", "coin"])
	_check_event(arena, recorder, {"type": "kill", "kind": "farmer", "burn": true}, ["boss_defeat"])
	_check_event(arena, recorder, {"type": "spawn", "kind": "walker"}, [])
	var finale := DefenseBattle.new()
	var last := finale._spawn_enemy("apocalypse", 0.35)
	finale.drain_events()
	recorder.calls.clear()
	for form in range(1, 4):
		finale._apply_hit(last, "bow", 100000.0)
		for event in finale.drain_events():
			arena.consume_event(event)
		_expect(recorder.calls.count("boss_defeat") == int(form == 3), "No groan until the last form falls")
	_check_event(arena, recorder, {"type": "kill", "coins": 5}, ["coin"])
	_check_event(arena, recorder, {"type": "level_up"}, ["level_up"])
	var battle := DefenseBattle.new()
	battle.begin_next_wave()
	battle.wall_hp = 1
	battle.ammo = 0
	recorder.calls.clear()
	for delta in [75.0, 1.0]:
		battle.step(delta)
		for event in battle.drain_events():
			arena.consume_event(event)
	_expect(battle.phase == "lost" and recorder.calls.count("game_over") == 1, "Reaching zero wall HP plays game over exactly once")
	_expect(not recorder.calls.has("stage_clear") and not recorder.calls.has("wave_clear"), "A lost wave does not play a victory cue")
	_check_event(arena, recorder, {"type": "barricade_hit", "hp": 7}, ["barricade_hit"])
	_check_event(arena, recorder, {"type": "barricade_hit", "hp": 0}, [])
	_check_event(arena, recorder, {"type": "barricade_broken", "hp": 0}, ["barricade_break"])
	_check_event(arena, recorder, {"type": "barricade_repaired", "hp": 8}, ["barricade_repair"])
	_check_event(arena, recorder, {"type": "breach"}, ["breach"])
	recorder.calls.clear()
	arena.play_interface_feedback(true)
	arena.play_interface_feedback(false)
	_expect(recorder.calls == ["ui", "wrong"], "Correct and incorrect answers play distinct feedback")
	arena.queue_free()
	_check_shop_audio()
	await process_frame
	print("Sound routing: %d/%d checks." % [_count - _failed, _count])
	quit(1 if _failed else 0)
