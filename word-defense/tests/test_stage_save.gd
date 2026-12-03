extends SceneTree
## Run: godot --headless --path word-defense --script res://tests/test_stage_save.gd

const Save := preload("res://game/stage_save.gd")
const Battle := preload("res://game/battle_model.gd")
const Quiz := preload("res://game/quiz_bank.gd")
const BASIC := {"id": "vi-default", "name": "기본 베트남어", "entries": []}
const CUSTOM := {
	"id": "lesson",
	"name": "베트남 여행 단어장",
	"entries": [
		{"word": "khách sạn", "meaning": "호텔"},
		{"word": "sân bay", "meaning": "공항"},
		{"word": "hộ chiếu", "meaning": "여권"},
		{"word": "tiền", "meaning": "돈"},
		{"word": "bản đồ", "meaning": "지도"},
		{"word": "vé", "meaning": "표"},
		{"word": "ghế", "meaning": "의자"},
		{"word": "hành lý", "meaning": "짐"},
		{"word": "địa chỉ", "meaning": "주소"},
	],
}

var _checks := 0
var _failures := 0
var _paths: Array[String] = []


func _initialize() -> void:
	_test_wave_checkpoint()
	_test_custom_source_and_fallback_stats()
	_test_stage_boundaries_and_restarts()
	_test_invalid_saves()
	for path: String in _paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Stage saves: %d/%d assertions passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_wave_checkpoint() -> void:
	var path := _test_path("wave")
	var persistence := Save.new(path)
	_check(persistence.load_progress() == {"checkpoint": {}, "last_clear": {}},
		"opening a new save returns no checkpoint without creating a file")
	_check(not FileAccess.file_exists(path), "save service never writes on construction or load")
	var battle := Battle.new()
	var bank := Quiz.new(17)
	_check(not persistence.save_checkpoint(battle, bank, BASIC), "ready phase is not persistable")
	_check(battle.begin_next_wave() and not persistence.save_checkpoint(battle, bank, BASIC),
		"active wave is not used to checkpoint transient battle state")
	battle.step(85.0)
	_check(battle.phase == "intermission" and battle.wave == 1, "fixture completes a whole first wave")
	battle.award_study_xp(10)
	_check(battle.upgrade_weapon("bow", "capacity") and battle.upgrade_weapon("sling", "rate"),
		"fixture has actual spent XP and equipment ranks")
	_check(battle.purchase("crossbow", "unlock") and battle.reload_weapon("crossbow") == 2,
		"fixture buys and reloads the previously locked crossbow")
	bank.unlock_more(2)
	bank.record(bank.make_question("meaning"), true)
	bank.record(bank.make_question("reverse"), false)
	var stats := bank.stats.duplicate(true)
	var weapons := battle.weapons.duplicate(true)
	var last_id := bank._last_id
	_check(persistence.save_checkpoint(battle, bank, BASIC), "combat and quiz progression writes successfully")
	var saved := Save.new(path).load_progress()
	var checkpoint: Dictionary = saved["checkpoint"]
	_check(checkpoint.get("wave") == 1 and checkpoint.get("stage") == 1 and checkpoint.get("stage_wave") == 1
		and checkpoint.get("wave_count") == 5 and saved["last_clear"].is_empty(),
		"full disk round trip captures local and global intermission context")
	if checkpoint.is_empty():
		return
	_check(checkpoint["phase"] == "intermission" and checkpoint["source"] == BASIC
		and checkpoint["coins"] == battle.coins and checkpoint["wall_hp"] == battle.wall_hp
		and checkpoint["barricade_hp"] == battle.barricade_hp and checkpoint["kills"] == battle.kills,
		"checkpoint retains source and permanent battle counters")
	_check(checkpoint["study_level"] == 3 and checkpoint["xp"] == 2 and checkpoint["upgrade_points"] == 0
		and checkpoint["weapons"] == weapons, "XP and all weapon fields round trip")
	_check(checkpoint["quiz"]["turn"] == 2 and checkpoint["quiz"]["unlocked_count"] == 10
		and checkpoint["quiz"]["stats"] == stats, "quiz cadence, unlocked count, and mode stats round trip")

	var resumed := Battle.new()
	var resumed_bank := Quiz.new(42)
	_check(persistence.restore(checkpoint, resumed, resumed_bank), "new instances can restore a save")
	_check(resumed.weapons == weapons and (resumed.enemies.is_empty() and resumed.traps.is_empty()),
		"resumed battle is equivalent and does not resume active projectiles")
	_check(resumed_bank.stats == stats and resumed_bank._last_id == last_id and resumed_bank.turn == 2,
		"resumed quiz stats retain the previous question identity")
	_check(resumed.begin_next_wave() and resumed.wave == 2 and resumed.phase == "wave",
		"resumed intermission begins the following wave, not the previous fight")


func _test_custom_source_and_fallback_stats() -> void:
	var path := _test_path("custom")
	var persistence := Save.new(path)
	var bank := Quiz.new(22)
	_check(bank.set_custom_words(CUSTOM["entries"]), "fixture uses the real custom bank normalizer")
	bank.unlock_more(1)
	bank.record(bank.make_question("meaning"), true)
	bank.record(bank.make_question("listening"), true)
	bank.record(bank.make_question("cloze"), false)
	var stats := bank.stats.duplicate(true)
	_check(stats.keys().any(func(id: String) -> bool: return id.begins_with("custom:"))
		and stats.keys().any(func(id: String) -> bool: return id.begins_with("builtin:")),
		"the quiz has both custom and built-in fallback histories")
	var battle := _battle_at("intermission", 3)
	_check(persistence.save_checkpoint(battle, bank, CUSTOM), "custom and fallback stats can be stored together")
	var checkpoint: Dictionary = persistence.load_progress()["checkpoint"]
	_check(not checkpoint.is_empty() and checkpoint["source"] == CUSTOM, "source rows and label remain intact on disk")
	if checkpoint.is_empty():
		return
	var restored_battle := Battle.new()
	var restored_bank := Quiz.new(88)
	_check(not persistence.restore(checkpoint, restored_battle, restored_bank) and restored_battle.phase == "ready",
		"restore cannot apply a custom save to the default word bank")
	_check(restored_bank.set_custom_words(checkpoint["source"]["entries"])
		and persistence.restore(checkpoint, restored_battle, restored_bank), "configured custom bank resumes successfully")
	_check(restored_bank.stats == stats and restored_bank.turn == 3 and restored_bank.unlocked_count == 9,
		"custom source, learned words, and built-in fallback progress are restored")


func _test_stage_boundaries_and_restarts() -> void:
	var path := _test_path("clear")
	var persistence := Save.new(path)
	var bank := Quiz.new(11)
	var first_clear := _battle_at("stage_clear", 5)
	first_clear.kills = 30
	_check(persistence.save_checkpoint(first_clear, bank, BASIC), "stage one clear writes both fields")
	var result := persistence.load_progress()
	var clear: Dictionary = result["last_clear"]
	_check(clear.get("stage") == 1 and clear.get("wave") == 5 and clear.get("stage_wave") == 5
		and clear.get("wave_count") == 5 and clear.get("source_name") == BASIC["name"] and clear.get("kills") == 30,
		"stage one clear record exposes completion metadata")
	var resumed := Battle.new()
	_check(persistence.restore(result["checkpoint"], resumed, Quiz.new(55))
		and resumed.phase == "stage_clear" and resumed.begin_next_stage()
		and resumed.wave == 6 and resumed.stage_number() == 2 and resumed.stage_wave() == 1,
		"restarting at a saved stage boundary opens the next stage")

	var stage_four := _battle_at("stage_clear", 22)
	stage_four.kills = 210
	_check(persistence.save_checkpoint(stage_four, bank, BASIC), "replacement atomically saves a later stage clear")
	result = persistence.load_progress()
	clear = result["last_clear"]
	_check(clear.get("stage") == 4 and clear.get("wave") == 22 and clear.get("stage_wave") == 7 and clear.get("wave_count") == 7,
		"stage four clear uses its local seven waves and global wave 22")

	var fresh := _battle_at("intermission", 1)
	_check(persistence.save_checkpoint(fresh, bank, BASIC), "new game may replace the current checkpoint")
	result = persistence.load_progress()
	_check(result["last_clear"] == clear and result["checkpoint"].get("wave") == 1,
		"new unfinished game never erases the last clear")

	var final := _battle_at("won", 76)
	final.kills = 2000
	_check(persistence.save_checkpoint(final, bank, BASIC), "final victory is persistable")
	result = persistence.load_progress()
	_check(result["last_clear"].get("stage") == 10 and result["last_clear"].get("wave") == 76
		and result["last_clear"].get("stage_wave") == 10 and result["checkpoint"].get("phase") == "won",
		"the last stage is recorded as completion at global wave 76")
	_check(not persistence.restore(result["checkpoint"], Battle.new(), Quiz.new(11)),
		"final victory is never reopened as a resumable intermission")


func _test_invalid_saves() -> void:
	var path := _test_path("invalid")
	var persistence := Save.new(path)
	var bank := Quiz.new(35)
	_check(not persistence.save_checkpoint(_battle_at("lost", 2), bank, BASIC), "defeat is not a checkpoint")
	_check(not persistence.save_checkpoint(_battle_at("stage_clear", 1), bank, BASIC),
		"stage clear is rejected between ordinary waves")
	_check(not persistence.save_checkpoint(_battle_at("intermission", 5), bank, BASIC),
		"the actual last wave of a stage cannot masquerade as a normal intermission")
	_check(persistence.save_checkpoint(_battle_at("stage_clear", 5), bank, BASIC), "valid fixture establishes prior data")
	var original := FileAccess.get_file_as_string(path)
	_check(not persistence.save_checkpoint(_battle_at("intermission", 1), bank, {"id": 8, "name": false, "entries": []})
		and FileAccess.get_file_as_string(path) == original, "bad input never overwrites the previous atomic save")
	var state := persistence.load_progress()
	var invalid: Dictionary = state["checkpoint"].duplicate(true)
	invalid["coins"] = "4000"
	var untouched := Battle.new()
	_check(not persistence.restore(invalid, untouched, bank) and untouched.phase == "ready" and untouched.coins == 0,
		"mismatched field types cannot partially restore")
	invalid = state["checkpoint"].duplicate(true)
	invalid["weapons"]["bow"]["ammo"] = 999999
	_check(not persistence.restore(invalid, untouched, bank) and untouched.weapons["bow"]["ammo"] == 6,
		"invalid ammo capacity is rejected before touching battle state")
	invalid = state["checkpoint"].duplicate(true)
	invalid["quiz"]["stats"] = {"bad": {"issued": []}}
	_write(path, JSON.stringify({"version": 1, "checkpoint": invalid, "last_clear": state["last_clear"]}))
	state = persistence.load_progress()
	_check(state["checkpoint"].is_empty() and state["last_clear"].get("stage") == 1,
		"malformed progress does not erase an independently valid last clear")
	_write(path, "{ broken JSON")
	_check(persistence.load_progress() == {"checkpoint": {}, "last_clear": {}},
		"damaged user file returns empty state without a crash")
	_check(FileAccess.get_file_as_string(path) == "{ broken JSON", "loading damaged user data does not overwrite it")
	var missing := Save.new(path + ".missing/file.json")
	_check(not missing.save_checkpoint(_battle_at("intermission", 1), bank, BASIC),
		"cannot write to a missing parent directory and returns false")


func _battle_at(phase: String, wave: int) -> DefenseBattle:
	var battle := Battle.new()
	battle.phase = phase
	battle.wave = wave
	return battle


func _test_path(suffix: String) -> String:
	var path := "user://stage-save-test-%d-%d-%s.json" % [OS.get_process_id(), Time.get_ticks_usec(), suffix]
	_paths.append(path)
	return path


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
