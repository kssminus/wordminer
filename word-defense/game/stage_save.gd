class_name DefenseStageSave
extends RefCounted
## v6 uses per-weapon capacity ranks. v7 shares ranks. v8 reduces base capacity.
## v9 adds a time slot between each pair of existing campaign stages.
## Preferences and wordbooks live in separate files. Variant encoding preserves
## combat timers, typed arrays and the full RNG state.

const DEFAULT_PATH := "user://stage-progress-v1.json"
const LEGACY_FORMAT := 6
const SHARED_FORMAT := 7
const TWENTY_MINUTE_FORMAT := 8
const TWENTY_MINUTE_STAGES := 70
const SAVE_FORMAT := 9
const Battle = preload("res://game/battle_model.gd")
const Course = preload("res://game/course.gd")
const PERMANENT := ["weapons", "capacity_rank", "coins", "study_level", "xp", "upgrade_points", "wall_level", "play_seconds", "kills"]
const CURRENT := ["wave", "phase", "endless", "wall_hp", "barriers", "ammo", "enemies", "_elapsed",
	"_spawn_index", "_next_id", "_next_shot_id", "_projectiles", "_cooldowns", "_cooldown_lengths", "last_reward"]
const SURVIVAL := ["best_wave", "endless_kills"]

var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


static func _group(battle: DefenseBattle, keys: Array) -> Dictionary:
	var data := {}
	for key in keys:
		data[key] = battle.get(key)
	return data.duplicate(true)


## The original v6 count is still valid, but a practice-paced learner can
## have fewer open words than their combat level would otherwise allow.
static func _matches_vocabulary(bank: DefenseQuizBank, level: int, count: Variant) -> bool:
	var limit := bank.words_for_level(level)
	if bank.uses_practice_pacing():
		return _counter(count, limit) and count >= DefenseQuizBank.INITIAL_WORDS
	return count == limit


func capture_checkpoint(battle: DefenseBattle, bank: DefenseQuizBank, source: Dictionary) -> Dictionary:
	if battle == null or bank == null or battle.phase == "ready" or source.is_empty():
		return {}
	if not _matches_vocabulary(bank, battle.study_level, bank.unlocked_count):
		return {}
	var current := _group(battle, CURRENT)
	current._legacy_schedule = battle._legacy_schedule and battle.phase == "wave"
	current._previous_formation = battle._previous_formation and battle.phase == "wave"
	current._rhythm_seed = battle._rhythm_seed
	return {
		"language": Course.data.language, "source": source.duplicate(true),
		"permanent": _group(battle, PERMANENT), "current": current,
		"survival": _group(battle, SURVIVAL), "quiz": bank.quiz_state(),
		"clears": battle.clears.duplicate(), "last_clear": battle.last_clear,
		"unlocked_floor": battle.unlocked_floor,
		"bestiary": battle.kill_counts.duplicate(), "phase": battle.phase,
		"stage": battle.stage_number(), "stage_wave": battle.stage_wave(), "wave_count": Battle.Campaign.WAVES,
		"saved_at": int(Time.get_unix_time_from_system()),
	}


func save_checkpoint(battle: DefenseBattle, bank: DefenseQuizBank, source: Dictionary) -> bool:
	return persist_checkpoint(capture_checkpoint(battle, bank, source))


func persist_checkpoint(checkpoint: Dictionary) -> bool:
	if _path.is_empty() or not _valid(checkpoint):
		return false
	var payload := Marshalls.variant_to_base64(checkpoint, false)
	return _write_atomic({"version": SAVE_FORMAT, "payload": payload, "checksum": payload.sha256_text()})


static func progress(checkpoint: Dictionary) -> Dictionary:
	var last := {}
	if checkpoint.get("last_clear", 0) > 0:
		last = {"stage": checkpoint.last_clear, "source_name": checkpoint.source.name}
	return {"checkpoint": checkpoint, "last_clear": last}


func load_progress() -> Dictionary:
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return progress({})
	var decoder := JSON.new()
	if decoder.parse(file.get_as_text()) != OK:
		return progress({})
	var doc: Variant = decoder.data
	if not doc is Dictionary or not doc.get("payload") is String:
		return progress({})
	var v6: bool = doc.get("version") == LEGACY_FORMAT
	var old_capacity: bool = v6 or doc.get("version") == SHARED_FORMAT
	var old_grid: bool = old_capacity or doc.get("version") == TWENTY_MINUTE_FORMAT
	if not old_grid and doc.get("version") != SAVE_FORMAT:
		return progress({})
	if doc.payload.sha256_text() != doc.get("checksum"):
		return progress({})
	var state: Variant = Marshalls.base64_to_variant(doc.payload, false)
	if not state is Dictionary:
		return progress({})
	if v6 and not _merge_v6_capacity(state):
		return progress({})
	if old_grid and not _migrate_times(state):
		return progress({})
	var modes_changed := _migrate_modes(state)
	if not _valid(state, old_capacity):
		return progress({})
	if v6:
		# The spawn cursor refers to the old order until this wave ends.
		state.current._legacy_schedule = _uses_v6_order(state.current)
	if old_capacity:
		# Only trim rounds that were valid before the base capacity reduction.
		var p: Dictionary = state.permanent
		state.current.ammo = mini(state.current.ammo, Battle.shared_capacity(p.weapons, p.capacity_rank))
	if old_grid or modes_changed:
		# Validate the source and learning history before replacing the old file.
		# If the atomic write fails, the original remains usable next launch.
		var bank := DefenseQuizBank.new()
		if not state.source.entries.is_empty() and not bank.set_custom_words(state.source.entries):
			return progress({})
		if not _matches_vocabulary(bank, state.permanent.study_level, state.quiz.get("unlocked_count")) or not bank.restore_quiz(state.quiz):
			return progress({})
		persist_checkpoint(state)
	return progress(state)


static func _valid_stage_key(id: Variant, limit: int) -> bool:
	return id is String and id.is_valid_int() and id == str(id.to_int()) and id.to_int() >= 1 and id.to_int() <= limit


## Carry each defense count to its original clock time. The new slots have
## never paid a first-clear reward. Survival has its own absolute wave number.
static func _migrate_times(state: Dictionary) -> bool:
	if not state.get("current") is Dictionary or not state.get("clears") is Dictionary:
		return false
	var c: Dictionary = state.current
	if not _counter(state.get("stage"), TWENTY_MINUTE_STAGES) or state.stage == 0 or not _counter(state.get("last_clear"), TWENTY_MINUTE_STAGES):
		return false
	if not c.get("endless") is bool or not _counter(c.get("wave")) or c.wave == 0:
		return false
	var clears := {}
	for key in state.clears:
		if not _valid_stage_key(key, TWENTY_MINUTE_STAGES):
			return false
		clears[str(2 * key.to_int() - 1)] = state.clears[key]
	state.clears = clears
	# The old next time must stay selectable even after replaying an earlier slot.
	state.unlocked_floor = 1 if clears.is_empty() else mini(Battle.stage_count(), Battle.frontier_for(clears) + 1)
	if state.last_clear > 0:
		state.last_clear = 2 * state.last_clear - 1
	if not c.endless:
		c.wave += (state.stage - 1) * Battle.Campaign.WAVES
	state.stage = 2 * state.stage - 1
	return true


static func _uses_v6_order(current: Dictionary) -> bool:
	# v6 only used the early order through 08:00 (the first seven old slots).
	return current.phase == "wave" and not current.endless and current.wave <= Battle.Campaign.EARLY_WAVES and Battle.stage_for_wave(current.wave) % 2 == 1


## Only the decoded copy is modified. Check the old per-weapon limits first:
## a larger shared capacity must not make an overfilled v6 save look valid.
## _valid then checks the remaining ranks, levels and total point accounting.
static func _merge_v6_capacity(state: Dictionary) -> bool:
	if not state.get("permanent") is Dictionary or not state.get("current") is Dictionary:
		return false
	var p: Dictionary = state.permanent
	if p.has("capacity_rank") or not p.get("weapons") is Dictionary:
		return false
	var rank := 0
	var old_capacity := 0
	for id: String in Battle.RANGED_WEAPONS:
		var gear: Variant = p.weapons.get(id)
		if not gear is Dictionary or not _counter(gear.get("capacity"), Battle.LEGACY_CAPACITY_RANKS):
			return false
		if not _counter(gear.get("level")) or (gear.capacity > 0 and gear.level <= gear.capacity):
			return false
		if not _counter(gear.get("ammo_capacity")) or gear.ammo_capacity != Battle.magazine_capacity(id, gear.capacity):
			return false
		rank += int(gear.capacity)
		if gear.level > 0:
			old_capacity += int(gear.ammo_capacity)
	if not _counter(state.current.get("ammo"), old_capacity):
		return false
	for id: String in Battle.RANGED_WEAPONS:
		var gear: Dictionary = p.weapons[id]
		gear.level -= gear.capacity
		gear.erase("capacity")
		gear.erase("ammo_capacity")
	p.capacity_rank = rank
	return true


## This is also an upper bound for every valid v6 distribution of the same ranks.
static func _v7_capacity(p: Dictionary) -> int:
	var total: int = Battle.CAPACITY_BONUS[p.capacity_rank]
	for id: String in Battle.RANGED_WEAPONS:
		if p.weapons[id].level > 0:
			total += int(Battle.LEGACY_CAPACITY[id])
	return total


## Vietnamese v6 used audio prompts for both listening and tone. The new
## written tone question keeps word_audio for manual playback and answer feedback.
static func _migrate_modes(state: Dictionary) -> bool:
	if state.get("language") != "vi" or not state.get("quiz") is Dictionary:
		return false
	var changed := DefenseQuizBank.migrate_legacy_modes(state.quiz)
	var question: Variant = state.get("question")
	if question is Dictionary:
		var mode: Variant = question.get("mode")
		if mode == DefenseQuizBank.LEGACY_MODE or (mode == "tone" and question.get("audio", "") != ""):
			state.erase("question")
			state.erase("question_hidden")
			changed = true
	return changed


static func _counter(value: Variant, limit: int = 2147483647) -> bool:
	return value is int and value >= 0 and value <= limit


static func _amount(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0.0


static func _valid_history(state: Dictionary) -> bool:
	if not _counter(state.quiz.get("practice_correct", 0), DefenseQuizBank.CORRECT_PER_WORD):
		return false
	if not _counter(state.get("last_clear"), Battle.stage_count()) or not state.get("saved_at") is int:
		return false
	for id in state.clears:
		if not _valid_stage_key(id, Battle.stage_count()):
			return false
		if not _counter(state.clears[id]) or state.clears[id] == 0:
			return false
	if state.last_clear > 0 and not state.clears.has(str(state.last_clear)):
		return false
	if not _counter(state.get("unlocked_floor"), Battle.stage_count()) or state.unlocked_floor % 2 == 0:
		return false
	var unlocked: int = state.unlocked_floor
	if unlocked > 1 and not state.clears.has(str(unlocked - 2)) and not (unlocked == Battle.stage_count() and state.clears.has(str(unlocked))):
		return false
	for id in state.bestiary:
		if not Battle.ENEMY_SPECS.has(id) or not _counter(state.bestiary[id]):
			return false
	for key in SURVIVAL:
		if not _counter(state.survival[key]):
			return false
	if not state.get("question_hidden", false) is bool or (state.get("question_hidden", false) and not state.has("question")):
		return false
	if state.has("question"):
		var q: Variant = state.question
		if not q is Dictionary or not q.has_all(["mode", "mode_name", "word_audio", "prompt", "hint", "audio", "id", "turn", "options", "answer_index"]):
			return false
		if q.id != state.quiz.get("last_id") or q.turn != state.quiz.get("turn") or q.mode not in Course.supply_modes():
			return false
		if not q.options is Array or q.options.size() < 2 or not _counter(q.answer_index, q.options.size() - 1):
			return false
	var levels: Variant = state.get("levels", [])
	if not levels is Array:
		return false
	for pending in levels:
		if not pending is Dictionary or not _counter(pending.get("level"), Battle.max_level()) or not pending.get("words") is Array:
			return false
		if not pending.get("word_only", false) is bool:
			return false
		if pending.get("word_only", false):
			if not Course.is_vietnamese() or not state.source.entries.is_empty():
				return false
			if pending.level != Battle.max_level() or state.permanent.study_level != pending.level or pending.words.size() != 1:
				return false
		for word in pending.words:
			if not word is Dictionary or not word.get("word") is String or not word.get("meaning") is String:
				return false
	return true


static func _valid_actor(enemy: Dictionary) -> bool:
	if not Battle.ENEMY_SPECS.has(enemy.get("kind")) or enemy.get("lane") != 0 or not _counter(enemy.get("id")):
		return false
	for key in ["x", "hp", "stun", "max_hp"]:
		if not _amount(enemy.get(key)):
			return false
	if enemy.hp <= 0 or enemy.hp > enemy.max_hp:
		return false
	for key in ["haste", "burn_in", "burn_left", "next_wall_attack"]:
		if enemy.has(key) and not _amount(enemy[key]):
			return false
	if enemy.get("burn_left", 0) > 0 and (not _amount(enemy.get("burn_until_tick")) or not _amount(enemy.get("burn_damage"))):
		return false
	if Battle.is_boss_kind(enemy.kind):
		for key in ["active", "warning", "cast_in", "shield", "summons", "shields", "heals"]:
			if not _amount(enemy.get(key)):
				return false
		if enemy.get("form") not in [1, 2, 3] or not enemy.get("hidden") is bool:
			return false
	return true


static func _valid_shot(shot: Dictionary) -> bool:
	if shot.get("weapon") not in Battle.RANGED_WEAPONS or shot.get("lane") != 0:
		return false
	for key in ["enemy_id", "shot_id", "salvo_size", "salvo_index"]:
		if not _counter(shot.get(key)):
			return false
	for key in ["x", "remaining", "flight", "raw_damage"]:
		if not _amount(shot.get(key)):
			return false
	if shot.flight <= 0.0 or shot.remaining > shot.flight:
		return false
	if shot.has("pierce_count") and (not _counter(shot.pierce_count, 5) or not _amount(shot.get("pierce_ratio")) or not _amount(shot.get("pierce_reach"))):
		return false
	if shot.get("fire_arrow", false) and (not _amount(shot.get("burn_duration")) or not _amount(shot.get("burn_damage"))):
		return false
	return true


static func _valid_combat(c: Dictionary) -> bool:
	if not _amount(c._elapsed) or not _counter(c._next_id) or not _counter(c._next_shot_id) or not _counter(c.last_reward):
		return false
	if not c.enemies is Array[Dictionary] or not c._projectiles is Array[Dictionary]:
		return false
	if not c._cooldowns is Dictionary or not c._cooldown_lengths is Dictionary:
		return false
	for id in c._cooldowns:
		if id not in Battle.RANGED_WEAPONS or not _amount(c._cooldowns[id]):
			return false
		if c._cooldowns[id] > 0 and (not _amount(c._cooldown_lengths.get(id)) or c._cooldown_lengths[id] < c._cooldowns[id]):
			return false
	for enemy in c.enemies:
		if not _valid_actor(enemy):
			return false
	for shot in c._projectiles:
		if not _valid_shot(shot):
			return false
	return true


static func _valid(state: Dictionary, old_capacity := false) -> bool:
	if state.get("language") != Course.data.language or not state.get("source") is Dictionary:
		return false
	if not state.source.get("entries") is Array or not state.source.get("name") is String or not state.source.get("id") is String:
		return false
	for key in ["current", "permanent", "survival", "quiz", "bestiary", "clears"]:
		if not state.get(key) is Dictionary:
			return false
	var c: Dictionary = state.current
	var p: Dictionary = state.permanent
	if not c.has_all(CURRENT) or not p.has_all(PERMANENT) or not state.survival.has_all(SURVIVAL):
		return false
	if not _valid_history(state) or not c.endless is bool or state.get("wave_count") != Battle.Campaign.WAVES:
		return false
	if c.phase != state.get("phase") or c.phase not in ["wave", "intermission", "lost", "stage_clear", "won"]:
		return false
	if not _counter(c.wave) or c.wave == 0 or (not c.endless and c.wave > Battle.total_waves()):
		return false
	var legacy: Variant = c.get("_legacy_schedule", false)
	var rhythm: Variant = c.get("_rhythm_seed", Battle.Campaign.OLD_TIMING)
	if not rhythm is int or (rhythm != Battle.Campaign.OLD_TIMING and not _counter(rhythm)):
		return false
	if not c.get("_previous_formation", false) is bool:
		return false
	if not legacy is bool or (legacy and not _uses_v6_order(c)):
		return false
	if not c.endless and c.phase == "intermission" and c.wave % Battle.Campaign.WAVES == 0:
		return false
	if c.endless and (not state.clears.has(str(Battle.stage_count())) or c.phase in ["won", "stage_clear"] or c.wave > state.survival.best_wave + 1):
		return false
	if state.get("stage") != (Battle.stage_count() if c.endless else Battle.stage_for_wave(c.wave)) or state.get("stage_wave") != Battle.stage_wave_for_wave(c.wave):
		return false
	if c.phase == "won" and c.wave != Battle.total_waves() or c.phase == "stage_clear" and (c.wave % Battle.Campaign.WAVES != 0 or c.wave == Battle.total_waves()):
		return false
	for key in ["study_level", "coins", "xp", "upgrade_points", "kills", "wall_level"]:
		if not _counter(p[key]):
			return false
	if not _amount(p.play_seconds) or not _counter(c.wall_hp) or not _counter(c.ammo) or not _counter(c._spawn_index):
		return false
	if p.study_level < 1 or p.study_level > Battle.max_level() or p.xp >= Battle.level_cost(p.study_level):
		return false
	if p.wall_level < 1 or p.wall_level >= Battle.WALL_HP.size() or c.wall_hp > Battle.WALL_HP[p.wall_level] or (c.wall_hp == 0) != (c.phase == "lost"):
		return false
	if not c.barriers is Array[Dictionary] or c.barriers.size() > 3:
		return false
	for row in c.barriers:
		if not _counter(row.get("level"), 5) or row.level < 1 or not _counter(row.get("hp")) or row.hp > Battle.BARRIER_HP[row.level]:
			return false
	if not p.weapons is Dictionary or p.weapons.size() != 3:
		return false
	if not _counter(p.capacity_rank, Battle.RANK_CAPS.capacity):
		return false
	var spent: int = p.capacity_rank
	for id in Battle.RANGED_WEAPONS:
		var gear: Variant = p.weapons.get(id)
		var ability: String = Battle.SPECIAL_ABILITIES[id]
		if not gear is Dictionary or not gear.get(ability) is bool or not _counter(gear.get("extra"), Battle.Economy.EXTRA[ability].size()):
			return false
		if not _counter(gear.get("level")) or gear.has("capacity") or gear.has("ammo_capacity"):
			return false
		var points := 0
		for branch in Battle.COMMON_BRANCHES + [Battle.SPECIAL_BRANCHES[id]]:
			if branch == "capacity":
				continue
			if not _counter(gear.get(branch), Battle.RANK_CAPS[branch]):
				return false
			points += int(gear[branch])
		if gear.get("level") != points + 1 and (gear.get("level") != 0 or id == "sling" or gear[ability] or points > 0):
			return false
		if not gear[ability] and (gear.extra > 0 or gear[Battle.SPECIAL_BRANCHES[id]] > 0):
			return false
		spent += points
	var capacity := _v7_capacity(p) if old_capacity else Battle.shared_capacity(p.weapons, p.capacity_rank)
	if spent + p.upgrade_points != p.study_level - 1 or c.ammo > capacity:
		return false
	# Keep the write path linear in visible actors. No need to allocate a full
	# schedule on every periodic checkpoint or for an untrusted survival index.
	var count: int = Battle.Campaign.enemy_count(c.wave, c.endless)
	return c._spawn_index <= count and _valid_combat(c)


func restore(checkpoint: Dictionary, battle: DefenseBattle, bank: DefenseQuizBank) -> bool:
	if battle == null or bank == null or not _valid(checkpoint):
		return false
	var quiz: Dictionary = checkpoint.quiz
	if not _matches_vocabulary(bank, checkpoint.permanent.study_level, quiz.get("unlocked_count")) or not bank.restore_quiz(quiz):
		return false
	# The quiz bank already copies its mutable state. Copy only battle containers,
	# keeping the menu checkpoint stable while the resumed session advances.
	var fields := {"current": CURRENT, "permanent": PERMANENT, "survival": SURVIVAL}
	for group in fields:
		for key in fields[group]:
			var value: Variant = checkpoint[group][key]
			battle.set(key, value.duplicate(true) if value is Dictionary or value is Array else value)
	battle.max_wall_hp = Battle.WALL_HP[battle.wall_level]
	battle.clears = checkpoint.clears.duplicate()
	battle.kill_counts = checkpoint.bestiary.duplicate()
	battle.last_clear = checkpoint.last_clear
	battle.unlocked_floor = checkpoint.unlocked_floor
	battle._legacy_schedule = checkpoint.current.get("_legacy_schedule", false)
	# Older v8 files have no formation marker. Only the current wave needs it.
	battle._previous_formation = battle.phase == "wave" and checkpoint.current.get("_previous_formation", true)
	battle._rhythm_seed = checkpoint.current.get("_rhythm_seed", Battle.Campaign.OLD_TIMING)
	battle._active_schedule = Battle.Campaign.schedule(battle.wave, battle.endless,
		battle._legacy_schedule, battle._previous_formation, battle._rhythm_seed)
	battle.drain_events()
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
