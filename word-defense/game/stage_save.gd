class_name DefenseStageSave
extends RefCounted
## One explicit checkpoint plus the most recent stage clear, written as one file.

const DEFAULT_PATH := "user://stage-progress-v1.json"
const SAVE_FORMAT := 1
const INTEGER_LIMIT := 2147483647
const WEAPONS := ["bow", "sling", "crossbow", "trap"]
const WEAPON_FIELDS := ["level", "power", "range", "rate", "projectiles", "capacity", "ammo", "ammo_capacity"]
const PROGRESS_FIELDS := [
	"stage", "stage_wave", "wave_count", "wave", "coins", "wall_hp", "max_wall_hp",
	"barricade_hp", "kills", "study_level", "xp", "upgrade_points", "saved_at",
]
const QUIZ_FIELDS := ["issued", "last_turn", "answered_turn", "streak", "due"]
const Course = preload("res://game/course.gd")
const VI_050_FINAL_STAGE := 64
const VI_050_FINAL_WAVE := 346
const VI_050_WORD_COUNT := 810

var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


func load_progress() -> Dictionary:
	var empty := {"checkpoint": {}, "last_clear": {}}
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return empty
	var decoder := JSON.new()
	var raw_text := file.get_as_text()
	file.close()
	if decoder.parse(raw_text) != OK or not decoder.data is Dictionary:
		return empty
	var document: Dictionary = decoder.data
	if not _integer(document.get("version"), SAVE_FORMAT, SAVE_FORMAT):
		return empty
	var checkpoint: Variant = document.get("checkpoint")
	if checkpoint is Dictionary and _previous_victory(checkpoint):
		checkpoint["phase"] = "stage_clear"
	return {
		"checkpoint": _checked_checkpoint(checkpoint),
		"last_clear": _checked_clear(document.get("last_clear")),
	}


## Only shipped campaign endings can change from a terminal victory to a resumable clear.
## The usual checkpoint validation still verifies stage-local counters, stats and equipment.
static func _previous_victory(state: Dictionary) -> bool:
	if state.get("phase") != "won" or state.get("wave") == DefenseBattle.total_waves():
		return false
	if state.get("stage") == 10 and state.get("wave") == DefenseBattle.INTRO_TOTAL:
		return DefenseBattle.stage_count() > 10
	if not Course.is_vietnamese() or DefenseBattle.stage_count() <= VI_050_FINAL_STAGE:
		return false
	if state.get("stage") != VI_050_FINAL_STAGE or state.get("wave") != VI_050_FINAL_WAVE:
		return false
	var source: Variant = state.get("source")
	var quiz: Variant = state.get("quiz")
	if not source is Dictionary or not source.get("entries") is Array or not quiz is Dictionary:
		return false
	return not source.entries.is_empty() or quiz.get("unlocked_count") == VI_050_WORD_COUNT


func save_checkpoint(battle: DefenseBattle, bank: DefenseQuizBank, source: Dictionary) -> bool:
	if battle == null or bank == null or battle.phase not in ["intermission", "stage_clear", "won"]:
		return false
	var checkpoint := _checked_checkpoint({
		"stage": battle.stage_number(),
		"stage_wave": battle.stage_wave(),
		"wave_count": battle.stage_limit(),
		"wave": battle.wave,
		"phase": battle.phase,
		"coins": battle.coins,
		"wall_hp": battle.wall_hp,
		"max_wall_hp": battle.max_wall_hp,
		"barricade_hp": battle.barricade_hp,
		"kills": battle.kills,
		"study_level": battle.study_level,
		"xp": battle.xp,
		"upgrade_points": battle.upgrade_points,
		"weapons": battle.weapons,
		"quiz": {"unlocked_count": bank.unlocked_count, "turn": bank.turn, "stats": bank.stats},
		"source": source,
		"saved_at": int(Time.get_unix_time_from_system()),
	})
	if checkpoint.is_empty() or not _matches_bank(checkpoint["quiz"], checkpoint["source"], bank):
		return false
	var last_clear: Dictionary = {}
	if battle.phase in ["stage_clear", "won"]:
		last_clear = {
			"stage": checkpoint["stage"],
			"stage_wave": checkpoint["stage_wave"],
			"wave_count": checkpoint["wave_count"],
			"wave": checkpoint["wave"],
			"source_id": checkpoint["source"]["id"],
			"source_name": checkpoint["source"]["name"],
			"kills": checkpoint["kills"],
			"wall_hp": checkpoint["wall_hp"],
			"max_wall_hp": checkpoint["max_wall_hp"],
			"study_level": checkpoint["study_level"],
			"cleared_at": checkpoint["saved_at"],
		}
	else:
		last_clear = load_progress()["last_clear"]
	return _write_atomic({"version": SAVE_FORMAT, "checkpoint": checkpoint, "last_clear": last_clear})


## Use a fresh battle and the quiz bank already built from checkpoint.source.
## Validate the complete input before changing anything in either instance.
func restore(checkpoint: Dictionary, battle: DefenseBattle, bank: DefenseQuizBank) -> bool:
	if battle == null or bank == null or battle.phase not in ["ready", "intermission", "stage_clear"]:
		return false
	var state := _checked_checkpoint(checkpoint)
	if state.is_empty() or state["phase"] not in ["intermission", "stage_clear"]:
		return false
	var quiz: Dictionary = state["quiz"]
	if not _matches_bank(quiz, state["source"], bank):
		return false
	battle.phase = state["phase"]
	battle.wave = state["wave"]
	battle.coins = state["coins"]
	battle.wall_hp = state["wall_hp"]
	battle.max_wall_hp = state["max_wall_hp"]
	battle.barricade_hp = state["barricade_hp"]
	battle.kills = state["kills"]
	battle.study_level = state["study_level"]
	battle.xp = state["xp"]
	battle.upgrade_points = state["upgrade_points"]
	battle.weapons = state["weapons"]
	battle.enemies.clear()
	battle.traps.clear()
	battle.trap_uses.clear()
	battle.drain_events()
	bank.unlocked_count = quiz["unlocked_count"]
	bank.turn = quiz["turn"]
	bank.stats = quiz["stats"]
	bank._last_id = _last_question_id(bank.stats)
	return true


func _write_atomic(document: Dictionary) -> bool:
	var temporary_path := "%s.tmp-%d-%d" % [_path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return false
	var wrote := file.store_string(JSON.stringify(document))
	file.flush()
	var status := file.get_error()
	file.close()
	var absolute_temp := ProjectSettings.globalize_path(temporary_path)
	if not wrote or status != OK:
		DirAccess.remove_absolute(absolute_temp)
		return false
	if DirAccess.rename_absolute(absolute_temp, ProjectSettings.globalize_path(_path)) != OK:
		DirAccess.remove_absolute(absolute_temp)
		return false
	return true


static func _checked_checkpoint(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var state := _read_counters(raw, PROGRESS_FIELDS)
	if state.is_empty() or not _matches_stage(state):
		return {}
	var phase: Variant = raw.get("phase")
	if not phase is String or not _valid_phase(state, phase):
		return {}
	if state["wall_hp"] < 1 or state["wall_hp"] > state["max_wall_hp"] or state["study_level"] < 1:
		return {}
	if state["barricade_hp"] > DefenseBattle.BARRICADE_MAX_HP or state["xp"] >= 3 + 2 * (state["study_level"] - 1):
		return {}
	var source := _checked_source(raw.get("source"))
	var weapons := _checked_weapons(raw.get("weapons"))
	var quiz := _checked_quiz(raw.get("quiz"))
	if source.is_empty() or weapons.is_empty() or quiz.is_empty():
		return {}
	state["phase"] = phase
	state["source"] = source
	state["weapons"] = weapons
	state["quiz"] = quiz
	return state


static func _checked_clear(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var clear := _read_counters(raw, [
		"stage", "stage_wave", "wave_count", "wave", "kills", "wall_hp", "max_wall_hp", "study_level", "cleared_at",
	])
	if clear.is_empty() or not _matches_stage(clear) or clear["stage_wave"] != clear["wave_count"]:
		return {}
	if clear["wall_hp"] < 1 or clear["wall_hp"] > clear["max_wall_hp"] or clear["study_level"] < 1:
		return {}
	if not _nonempty_string(raw.get("source_name")) or not _nonempty_string(raw.get("source_id")):
		return {}
	clear["source_name"] = raw["source_name"]
	clear["source_id"] = raw["source_id"]
	return clear


static func _checked_source(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not _nonempty_string(raw.get("id")) or not _nonempty_string(raw.get("name")):
		return {}
	var entries: Variant = raw.get("entries")
	if not entries is Array:
		return {}
	if not entries.is_empty() and not DefenseQuizBank.can_play_custom_words(entries):
		return {}
	return raw.duplicate(true)


static func _checked_weapons(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var weapons := {}
	for id: String in WEAPONS:
		var data: Variant = raw.get(id)
		if not data is Dictionary:
			return {}
		var state := _read_counters(data, WEAPON_FIELDS)
		if state.is_empty() or state["ammo"] > state["ammo_capacity"]:
			return {}
		if state["rate"] > DefenseBattle.MAX_RATE_RANK or state["projectiles"] > DefenseBattle.MAX_EXTRA_PROJECTILES:
			return {}
		if state["level"] == 0 and (id != "crossbow" or state["ammo"] != 0):
			return {}
		weapons[id] = state
	return weapons


static func _checked_quiz(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var quiz := _read_counters(raw, ["unlocked_count", "turn"])
	var stats: Variant = raw.get("stats")
	if quiz.is_empty() or not stats is Dictionary:
		return {}
	var clean_stats := {}
	for id: Variant in stats:
		var record: Variant = stats[id]
		if not _nonempty_string(id) or not record is Dictionary:
			return {}
		var clean_record := _read_counters(record, QUIZ_FIELDS)
		var modes: Variant = record.get("modes")
		if clean_record.is_empty() or not modes is Dictionary:
			return {}
		if clean_record["issued"] > quiz["turn"] or clean_record["last_turn"] > quiz["turn"] or clean_record["answered_turn"] > clean_record["last_turn"]:
			return {}
		var clean_modes := {}
		for mode: Variant in modes:
			var value: Variant = modes[mode]
			if not _nonempty_string(mode) or not value is Dictionary:
				return {}
			var clean_mode := _read_counters(value, ["tries", "correct"])
			if clean_mode.is_empty() or clean_mode["correct"] > clean_mode["tries"] or clean_mode["tries"] > clean_record["issued"]:
				return {}
			clean_modes[mode] = clean_mode
		clean_record["modes"] = clean_modes
		clean_stats[id] = clean_record
	quiz["stats"] = clean_stats
	return quiz


static func _matches_bank(quiz: Dictionary, source: Dictionary, bank: DefenseQuizBank) -> bool:
	var unlocked_count: int = quiz["unlocked_count"]
	var rows: Array = source["entries"]
	if unlocked_count > bank.entries.size() or bank._is_custom != (not rows.is_empty()):
		return false
	if bank._is_custom:
		if bank.entries.size() != rows.size():
			return false
		var clean_rows := DefenseQuizBank.clean_wordbook_rows(rows)
		var meanings := {}
		for row: Dictionary in clean_rows:
			var id := "custom:" + DefenseQuizBank.wordbook_word_key(row["word"]).sha256_text()
			meanings[id] = row["meaning"]
		for entry: Dictionary in bank.entries:
			var id: Variant = entry.get("id")
			if not meanings.has(id) or meanings[id] != entry.get("meaning"):
				return false
	var unlocked := {}
	for index in unlocked_count:
		var id: Variant = bank.entries[index].get("id")
		if not _nonempty_string(id):
			return false
		unlocked[id] = true
	# Custom listening, cloze, and tone cards use separately identified
	# packaged vocabulary; their legitimate review stats must resume too.
	if bank._is_custom:
		for fallback: Dictionary in bank._fallback_entries:
			unlocked[fallback["id"]] = true
	for id: String in quiz["stats"]:
		if not unlocked.has(id):
			return false
	return true


static func _last_question_id(stats: Dictionary) -> String:
	var previous_id := ""
	var previous_turn := 0
	for id: String in stats:
		var last_turn: int = stats[id]["last_turn"]
		if last_turn > previous_turn:
			previous_id = id
			previous_turn = last_turn
	return previous_id


static func _matches_stage(state: Dictionary) -> bool:
	var wave: int = state["wave"]
	var stage: int = state["stage"]
	if wave < 1 or wave > DefenseBattle.total_waves() or stage < 1 or stage > DefenseBattle.stage_count():
		return false
	return (stage == DefenseBattle.stage_for_wave(wave)
		and state["stage_wave"] == DefenseBattle.stage_wave_for_wave(wave)
		and state["wave_count"] == DefenseBattle.waves_in_stage(stage))


static func _valid_phase(state: Dictionary, phase: String) -> bool:
	match phase:
		"intermission":
			return state["stage_wave"] < state["wave_count"]
		"stage_clear":
			return state["wave"] < DefenseBattle.total_waves() and state["stage_wave"] == state["wave_count"]
		"won":
			return state["wave"] == DefenseBattle.total_waves() and state["stage_wave"] == state["wave_count"]
		_:
			return false


static func _read_counters(raw: Dictionary, fields: Array) -> Dictionary:
	var result := {}
	for field: String in fields:
		var value: Variant = raw.get(field)
		if not _integer(value):
			return {}
		result[field] = int(value)
	return result


static func _integer(value: Variant, low: int = 0, high: int = INTEGER_LIMIT) -> bool:
	if value is int:
		return value >= low and value <= high
	if value is float:
		return is_finite(value) and value >= low and value <= high and value == floorf(value)
	return false


static func _nonempty_string(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()
