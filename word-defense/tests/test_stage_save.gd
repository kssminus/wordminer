extends SceneTree
## Run: godot --headless --path word-defense --script res://tests/test_stage_save.gd

const Save := preload("res://game/stage_save.gd")
const Battle := preload("res://game/battle_model.gd")
const Quiz := preload("res://game/quiz_bank.gd")
const Course := preload("res://game/course.gd")
const BASIC := {"id": "default", "name": "기본 단어장", "entries": []}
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
	_test_reset_and_custom_book()
	_test_capacity_migration()
	_test_shared_capacity_migration()
	_test_time_migration()
	_test_schedule_migration()
	_test_morning_formation()
	_test_rhythm_migration()
	if Course.is_vietnamese():
		_test_vietnamese_prompts()
		_test_previous_xp_balance()
		_test_practice_progress()
		_test_max_level_word()
	_test_other_language_listening()
	_test_running_wave()
	_test_failure()
	_test_boss_checkpoint()
	_test_stage_rewards_and_survival()
	_test_invalid_saves()
	for path in _paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Stage saves: %d/%d assertions passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_reset_and_custom_book() -> void:
	var path := _test_path("reset")
	var store := Save.new(path)
	var bank := Quiz.new(123)
	var battle := Battle.new()
	_check(store.load_progress() == {"checkpoint": {}, "last_clear": {}} and not FileAccess.file_exists(path),
		"missing save reads as a fresh game without writing")
	_check(not store.save_checkpoint(battle, bank, BASIC), "ready has no active save")
	var wordbook_path := _test_path("books")
	var books := DefenseWordbooks.new(wordbook_path)
	var id := books.create(CUSTOM.name)
	for row: Dictionary in CUSTOM.entries:
		_check(books.put_entry(id, row.word, row.meaning), "create custom wordbook")
	var book := books.get_book(id)
	var original := FileAccess.get_file_as_string(wordbook_path)
	for version in range(1, Save.LEGACY_FORMAT):
		var legacy := JSON.stringify({"version": version, "checkpoint": {"coins": 800, "wave": 5}})
		_write(path, legacy)
		_check(store.load_progress().checkpoint.is_empty() and FileAccess.get_file_as_string(path) == legacy,
			"discard legacy progress v%d without destructive writes" % version)
	_check(FileAccess.get_file_as_string(wordbook_path) == original, "personal wordbook survives campaign reset")
	_check(bank.set_custom_words(book.entries), "activate custom book after reset")
	battle.begin_next_wave()
	for mode in ["meaning", "reverse", "tone" if Course.is_vietnamese() else "listening"]:
		var question := bank.make_question(mode)
		bank.record(question, mode in ["meaning", "reverse"])
	_check(store.save_checkpoint(battle, bank, book), "the new campaign overwrites old progress")
	var saved := Save.new(path).load_progress()
	_check(saved.checkpoint.get("source") == book, "source and personal vocabulary round trip")
	_check(not store.restore(saved.checkpoint, Battle.new(), Quiz.new(10)), "cannot load custom progress into default deck")
	_write_snapshot(path, 6, _v6_snapshot(saved.checkpoint))
	saved.checkpoint.current._legacy_schedule = true
	_check(store.load_progress().checkpoint == saved.checkpoint, "v6 personal book survives the capacity migration")
	var restored := Quiz.new(11)
	restored.set_custom_words(book.entries)
	_check(store.restore(saved.checkpoint, Battle.new(), restored) and restored.quiz_state() == bank.quiz_state(),
		"personal cards and bundled fallback retain independent answer records")
	battle.award_study_xp(battle.xp_needed())
	_check(store.capture_checkpoint(battle, bank, book).is_empty(), "a personal deck still requires its full level count")
	bank.unlock_level(battle.study_level)
	var personal := store.capture_checkpoint(battle, bank, book)
	_check(not personal.is_empty() and bank.unlocked_count == 9, "a correctly advanced personal book is valid")
	personal.quiz.unlocked_count -= 1
	_check(not store.restore(personal, Battle.new(), restored), "cannot restore fewer words for a personal book")
	_check(FileAccess.get_file_as_string(wordbook_path) == original, "save replacement never touches the book file")


func _v6_snapshot(state: Dictionary, ranks := {}) -> Dictionary:
	var legacy := state.duplicate(true)
	legacy.current.erase("_legacy_schedule")
	legacy.permanent.erase("capacity_rank")
	for id: String in Battle.RANGED_WEAPONS:
		var weapon: Dictionary = legacy.permanent.weapons[id]
		weapon.capacity = ranks.get(id, 0)
		weapon.ammo_capacity = Battle.magazine_capacity(id, weapon.capacity)
		weapon.level += weapon.capacity
	return legacy


func _write_snapshot(path: String, version: int, state: Dictionary) -> void:
	if version <= 8:
		state = state.duplicate(true)
		state.erase("unlocked_floor")
	var payload := Marshalls.variant_to_base64(state, false)
	_write(path, JSON.stringify({"version": version, "payload": payload, "checksum": payload.sha256_text()}))


func _reject_snapshot(store: Save, path: String, version: int, state: Dictionary, reason: String) -> void:
	_write_snapshot(path, version, state)
	var original := FileAccess.get_file_as_string(path)
	_check(store.load_progress().checkpoint.is_empty() and FileAccess.get_file_as_string(path) == original,
		"invalid v%d %s rejected without rewriting the file" % [version, reason])


func _test_capacity_migration() -> void:
	var path := _test_path("capacity")
	var store := Save.new(path)
	var battle := Battle.new()
	var bank := Quiz.new(27)
	battle.phase = "intermission"
	battle.wave = 1
	battle.coins = Battle.Economy.total_cost()
	battle.study_level = 80
	battle.upgrade_points = 79
	bank.unlock_level(battle.study_level)
	var unowned := _v6_snapshot(store.capture_checkpoint(battle, bank, BASIC), {"bow": 1})
	unowned.permanent.upgrade_points -= 1
	_reject_snapshot(store, path, 6, unowned, "capacity on a locked weapon")
	for item in ["bow", "crossbow", "multishot"]:
		_check(battle.purchase(item), "v6 fixture owns " + item)
	_check(battle.purchase_extra("multishot") and battle.upgrade_weapon("sling", "projectiles")
		and battle.upgrade_weapon("bow", "power") and battle.upgrade_weapon("crossbow", "rate"),
		"non-capacity ranks and paid extras coexist with the shared upgrade")
	for i in 35:
		battle.upgrade_weapon("sling", "capacity")
	battle.ammo = 101 # full v6 magazines at ranks 4/11/20: 25 + 39 + 37
	var expected := store.capture_checkpoint(battle, bank, BASIC)
	var legacy := _v6_snapshot(expected, {"sling": 4, "bow": 11, "crossbow": 20})
	_write_snapshot(path, 6, legacy)
	expected.current.ammo = 83 # 36 base plus 47 from 35 ranks
	var migrated: Dictionary = store.load_progress().checkpoint
	_check(migrated == expected, "v6 merges capacity ranks, removes their level contributions and trims excess rounds")
	var rewritten := FileAccess.get_file_as_string(path)
	var doc: Dictionary = JSON.parse_string(rewritten)
	_check(doc.version == Save.SAVE_FORMAT and doc.checksum == doc.payload.sha256_text()
		and Marshalls.base64_to_variant(doc.payload, false) == expected, "migration upgrades the envelope and its checksum")
	_check(Save.new(path).load_progress().checkpoint == expected and FileAccess.get_file_as_string(path) == rewritten,
		"loading a migrated save twice never reapplies the conversion")
	var partial := legacy.duplicate(true)
	partial.current.ammo = 72
	_write_snapshot(path, 6, partial)
	_check(store.load_progress().checkpoint.current.ammo == 72, "v6 migration never refills a partially used reserve")
	var resumed := Battle.new()
	if not _resume(store, migrated, resumed, Quiz.new(17)):
		return
	_check(resumed.capacity_rank == 35 and resumed.ammo == 83 and resumed.ammo_capacity() == 83
		and resumed.weapons == battle.weapons and resumed.upgrade_points == 41, "retain ammo, equipment and unspent points")
	_check(resumed.upgrade_weapon("bow", "capacity") and resumed.capacity_rank == 36
		and resumed.upgrade_points == 40 and resumed.weapons == battle.weapons and store.save_checkpoint(resumed, bank, BASIC),
		"spending a shared rank after migration changes no individual weapon level")
	var again := Battle.new()
	_check(store.restore(store.load_progress().checkpoint, again, Quiz.new(3)) and again.capacity_rank == 36
		and again.ammo == 83 and again.upgrade_points == 40, "shared upgrades persist on the next save")
	for i in 25:
		battle.upgrade_weapon("crossbow", "capacity")
	battle.ammo = 134
	var maxed := store.capture_checkpoint(battle, bank, BASIC)
	_write_snapshot(path, 6, _v6_snapshot(maxed, {"sling": 20, "bow": 20, "crossbow": 20}))
	maxed.current.ammo = 114
	_check(store.load_progress().checkpoint == maxed and maxed.permanent.capacity_rank == 60,
		"full v6 magazines keep 60 shared ranks and trim 134 rounds to 114")

	for patch in [{"capacity": -1}, {"capacity": 21}, {"capacity": 4.0}, {"capacity": "4"},
			{"ammo_capacity": 26}, {"ammo_capacity": 25.0}, {"level": 4}, {"level": 7}]:
		var broken := legacy.duplicate(true)
		broken.permanent.weapons.sling.merge(patch, true)
		_reject_snapshot(store, path, 6, broken, str(patch))
	var invalid := legacy.duplicate(true)
	invalid.current.ammo = 102 # below v7 capacity but above the old limit
	_reject_snapshot(store, path, 6, invalid, "overfilled magazines")
	invalid = legacy.duplicate(true)
	invalid.permanent.upgrade_points += 1
	_reject_snapshot(store, path, 6, invalid, "point budget")
	invalid = legacy.duplicate(true)
	invalid.permanent.capacity_rank = 0
	_reject_snapshot(store, path, 6, invalid, "hybrid schema")
	invalid = legacy.duplicate(true)
	invalid.quiz.rng_state = "broken"
	_reject_snapshot(store, path, 6, invalid, "learning history")
	invalid = legacy.duplicate(true)
	invalid.permanent.weapons.bow.erase("capacity")
	_reject_snapshot(store, path, 6, invalid, "missing rank")
	invalid = expected.duplicate(true)
	invalid.permanent.weapons.sling.capacity = 0
	_check(not store.persist_checkpoint(invalid), "current format rejects stale per-weapon capacity fields")
	invalid = expected.duplicate(true)
	invalid.permanent.erase("capacity_rank")
	_check(not store.persist_checkpoint(invalid), "current format requires a shared capacity rank")
	invalid = maxed.duplicate(true)
	invalid.permanent.capacity_rank = 61
	invalid.permanent.upgrade_points -= 1
	_check(not store.persist_checkpoint(invalid), "current format rejects a rank over 60 even with a balanced point budget")


func _test_shared_capacity_migration() -> void:
	var path := _test_path("shared-capacity")
	var store := Save.new(path)
	# Purchased weapons, shared ranks, v7 limit, v8 limit.
	for fixture: Array in [
		[[], 0, 20, 20], [["bow"], 0, 44, 28], [["crossbow"], 0, 32, 28],
		[["bow", "crossbow"], 35, 103, 83], [["bow", "crossbow"], 60, 134, 114],
	]:
		var battle := Battle.new()
		var bank := Quiz.new(42)
		battle.phase = "intermission"
		battle.wave = 1
		battle.coins = Battle.Economy.total_cost()
		battle.study_level = 80
		battle.upgrade_points = 79
		bank.unlock_level(battle.study_level)
		for id in fixture[0]:
			_check(battle.purchase(id), "v7 fixture owns " + id)
		_check(battle.purchase("multishot") and battle.purchase_extra("multishot")
			and battle.upgrade_weapon("sling", "projectiles"), "v7 has paid and free upgrades")
		for i in fixture[1]:
			battle.upgrade_weapon("sling", "capacity")
		var old_limit: int = fixture[2]
		var new_limit: int = fixture[3]
		_check(battle.capacity_rank == fixture[1] and battle.ammo_capacity() == new_limit, "v8 capacity by loadout")
		battle.begin_next_wave()
		battle.step(0.5)
		var question := bank.make_question("meaning")
		var snapshot := store.capture_checkpoint(battle, bank, BASIC)
		snapshot.question = question
		snapshot.question_hidden = true
		for rounds in [0, new_limit - 1, new_limit, old_limit]:
			snapshot.current.ammo = rounds
			_write_snapshot(path, 7, snapshot)
			var expected := snapshot.duplicate(true)
			expected.current.ammo = mini(rounds, new_limit)
			var loaded := store.load_progress()
			_check(loaded.checkpoint == expected, "v7 preserves the entire wave, hidden prompt and ranks at %d/%d" % [rounds, old_limit])
			var rewritten := FileAccess.get_file_as_string(path)
			var doc: Dictionary = JSON.parse_string(rewritten)
			_check(doc.version == Save.SAVE_FORMAT and doc.checksum == doc.payload.sha256_text()
				and Marshalls.base64_to_variant(doc.payload, false) == expected, "v7 is rewritten in the current format once")
			_check(Save.new(path).load_progress() == loaded and FileAccess.get_file_as_string(path) == rewritten,
				"reload leaves the migrated file unchanged")
		var resumed := Battle.new()
		if not _resume(store, store.load_progress().checkpoint, resumed, Quiz.new(25)):
			return
		_check(resumed.ammo == new_limit and resumed.weapons == battle.weapons
			and resumed.capacity_rank == battle.capacity_rank and resumed.upgrade_points == battle.upgrade_points,
			"the migrated battle resumes with only excess rounds removed")
		var invalid := snapshot.duplicate(true)
		invalid.current.ammo = old_limit + 1
		_reject_snapshot(store, path, 7, invalid, "overfilled original reserve")
		invalid.current.ammo = new_limit + 1
		_reject_snapshot(store, path, 8, invalid, "overfilled current reserve")
		_check(not store.persist_checkpoint(invalid) and not store.restore(invalid, Battle.new(), bank),
			"direct save and restore never clamp invalid rounds")
		invalid.current.ammo = old_limit
		invalid.permanent.capacity_rank = 61
		_reject_snapshot(store, path, 7, invalid, "out-of-range capacity rank")
		invalid = snapshot.duplicate(true)
		invalid.quiz.rng_state = "broken"
		_reject_snapshot(store, path, 7, invalid, "invalid learning history")
		_reject_snapshot(store, path, Save.SAVE_FORMAT + 1, snapshot, "unsupported future format")


func _test_time_migration() -> void:
	var path := _test_path("times")
	var store := Save.new(path)
	var bank := Quiz.new(43)
	var battle := Battle.new()
	battle.begin_next_wave()
	var old := store.capture_checkpoint(battle, bank, BASIC)
	old.stage = 16
	old.stage_wave = 3
	old.current.wave = 78
	old.current._rhythm_seed = 123
	old.current._spawn_index = 7
	old.clears = {"1": 4, "2": 1, "15": 2}
	old.last_clear = 2
	old.permanent.coins = 982
	old.permanent.xp = 5
	for version in [6, 7, 8]:
		_write_snapshot(path, version, _v6_snapshot(old) if version == 6 else old)
		var migrated := store.load_progress()
		var resumed := Battle.new()
		if not _resume(store, migrated.checkpoint, resumed, Quiz.new(47)):
			return
		_check(resumed.wave == 153 and resumed.stage_wave() == 3 and Battle.Campaign.time_for(resumed.stage_number()) == "11:00"
			and resumed.unlocked_stage() == 31 and resumed._spawn_index == 7
			and resumed._active_schedule == Battle.Campaign.schedule(153, false, false, false, 123),
			"v%d resumes the 11:00 wave and its original spawn cursor" % version)
		_check(resumed.clears == {"1": 4, "3": 1, "29": 2} and resumed.last_clear == 3
			and migrated.last_clear == {"stage": 3, "source_name": BASIC.name}
			and resumed.coins == 982 and resumed.xp == 5 and migrated.checkpoint.quiz == old.quiz,
			"v%d keeps counts, replay time, rewards and study progress without clearing new slots" % version)
		var rewritten := FileAccess.get_file_as_string(path)
		_check(JSON.parse_string(rewritten).version == Save.SAVE_FORMAT and Save.new(path).load_progress() == migrated
			and FileAccess.get_file_as_string(path) == rewritten, "v%d changes the time grid only once" % version)
		var replay := Battle.new()
		_check(resumed.start_stage(30) and Battle.Campaign.time_for(resumed.stage_number()) == "10:50"
			and store.save_checkpoint(resumed, bank, BASIC) and store.restore(store.load_progress().checkpoint, replay, bank)
			and replay.unlocked_stage() == 31, "new slots can be replayed without losing access to the old next time")
	for key in ["01", "0", "71", "bogus", 1]:
		var broken := old.duplicate(true)
		broken.clears[key] = 1
		_reject_snapshot(store, path, 8, broken, "old clear key %s" % str(key))
	var invalid := old.duplicate(true)
	invalid.current.wave = 83
	_reject_snapshot(store, path, 8, invalid, "mismatched old wave and time")
	invalid = old.duplicate(true)
	invalid.current._spawn_index = 1 + Battle.Campaign.enemy_count(153)
	_reject_snapshot(store, path, 8, invalid, "cursor past the old wave end")
	var cleared := old.duplicate(true)
	cleared.stage_wave = 5
	cleared.current.wave = 80
	cleared.current._spawn_index = Battle.Campaign.enemy_count(155)
	cleared.current.enemies.clear()
	cleared.phase = "stage_clear"
	cleared.current.phase = "stage_clear"
	cleared.clears["16"] = 1
	cleared.last_clear = 16
	_write_snapshot(path, 8, cleared)
	var next := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, next, bank):
		return
	_check(next.last_clear == 31 and next.unlocked_stage() == 33 and next.begin_next_stage()
		and next.wave == 156 and Battle.Campaign.time_for(next.stage_number()) == "11:10"
		and next.coins == 982 and not next.clears.has("32"),
		"the next stage after an old 11:00 clear is 11:10, with 11:20 still unlocked")
	old.stage = 70
	old.stage_wave = 5
	old.current.wave = 350
	old.current._spawn_index = 110
	old.current.enemies.clear()
	old.phase = "won"
	old.current.phase = "won"
	old.clears["70"] = 3
	old.last_clear = 70
	_write_snapshot(path, 8, old)
	var victory := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, victory, bank):
		return
	_check(victory.wave == 695 and victory.last_clear == 139 and victory.clears["139"] == 3
		and victory.phase == "won" and victory.start_stage(1, true), "a 05:00 victory still unlocks survival")
	old.current.endless = true
	old.current.wave = 701
	old.stage_wave = 1
	old.survival.best_wave = 700
	old.survival.endless_kills = 37000
	old.phase = "wave"
	old.current.phase = "wave"
	_write_snapshot(path, 8, old)
	var survival := Battle.new()
	if _resume(store, store.load_progress().checkpoint, survival, bank):
		_check(survival.endless and survival.wave == 701 and survival.best_wave == 700
			and survival.last_clear == 139 and survival.endless_kills == 37000 and survival._spawn_index == 110,
			"survival retains absolute wave indices, records and the existing cursor")


func _test_schedule_migration() -> void:
	var path := _test_path("spawn-order")
	var store := Save.new(path)
	var bank := Quiz.new(43)
	var battle := Battle.new()
	battle.wave = 10
	battle.clears = {"1": 1, "2": 1}
	battle.last_clear = 2
	battle.begin_next_wave()
	var original := Battle.Campaign.schedule(21, false, true)
	battle._active_schedule = original
	battle.step(original[6][0] + 0.01)
	bank.unlock_level(battle.study_level)
	var cursor := battle._spawn_index
	_check(cursor == 7 and original[6][1] == "dog" and Battle.Campaign.schedule(21)[6][1] != "dog",
		"resume after the early hound has already spawned in v6")
	_write_snapshot(path, 6, _v6_snapshot(store.capture_checkpoint(battle, bank, BASIC)))
	var migrated := store.load_progress()
	var resumed := Battle.new()
	if not _resume(store, migrated.checkpoint, resumed, bank):
		return
	_check(resumed.wave == 21 and resumed._legacy_schedule and resumed._active_schedule == original and resumed._spawn_index == cursor
		and resumed.enemies == battle.enemies, "the v6 cursor and existing actors retain their original wave order")
	_check(Save.new(path).load_progress() == migrated and store.save_checkpoint(resumed, bank, BASIC),
		"the converted and immediately re-saved snapshots preserve the order")
	var again := Battle.new()
	if not _resume(store, Save.new(path).load_progress().checkpoint, again, bank):
		return
	var remaining := []
	for row in original.slice(cursor):
		remaining.append(row[1])
	for second in 120:
		if again.phase != "wave":
			break
		again.reload_ammo()
		again.step(1.0)
	var spawned := []
	for event in again.drain_events():
		if event.type == "spawn":
			spawned.append(event.kind)
	_check(again.phase == "intermission" and spawned == remaining,
		"reopening emits every remaining v6 enemy exactly once")
	bank.unlock_level(again.study_level)
	_check(store.save_checkpoint(again, bank, BASIC) and not store.load_progress().checkpoint.current._legacy_schedule,
		"intermission no longer needs the original order")
	_check(again.begin_next_wave() and not again._legacy_schedule and again._active_schedule == Battle.Campaign.schedule(22, false, false, false, again.kills)
		and again._active_schedule != Battle.Campaign.schedule(22, false, true), "the next wave uses the new schedule")
	for wave in [35, 36]:
		var edge := Battle.new()
		edge.wave = wave - 1
		edge.begin_next_wave()
		_write_snapshot(path, 6, _v6_snapshot(store.capture_checkpoint(edge, Quiz.new(5), BASIC)))
		_check(store.load_progress().checkpoint.current._legacy_schedule == (wave == 35),
			"v6 early order applies through wave 35 only, checking wave %d" % wave)
	var survival := Battle.new()
	survival.clears[str(Battle.stage_count())] = 1
	survival.start_stage(1, true)
	var endless := store.capture_checkpoint(survival, Quiz.new(23), BASIC)
	endless.unlocked_floor = Battle.stage_count()
	var old_endless := _v6_snapshot(endless)
	old_endless.stage = 70
	old_endless.clears = {"70": 1}
	_write_snapshot(path, 6, old_endless)
	_check(store.load_progress().checkpoint == endless, "survival wave 1 retains its normal schedule")
	endless.current._legacy_schedule = true
	_check(not store.persist_checkpoint(endless), "survival cannot force the v6 campaign schedule")


func _test_morning_formation() -> void:
	var path := _test_path("morning-order")
	var store := Save.new(path)
	var battle := Battle.new()
	for n in range(1, 8):
		battle.clears[str(n)] = 1
	battle.start_stage(8)
	var bank := Quiz.new(91)
	var checkpoint := store.capture_checkpoint(battle, bank, BASIC)
	var original := Battle.Campaign.schedule(71, false, false, true)
	_check(original != battle._active_schedule and original[2][1] == "herbalist", "08:20 changed its morning roster")
	# 0.6.4 had already spawned a 215 HP pilgrim. Preserve its live state.
	checkpoint.current.erase("_previous_formation")
	checkpoint.current.enemies[0].max_hp = 215.0
	checkpoint.current.enemies[0].hp = 96.0
	_write_snapshot(path, 8, checkpoint)
	checkpoint = store.load_progress().checkpoint
	var resumed := Battle.new()
	_check(store.restore(checkpoint, resumed, bank) and resumed._active_schedule == original
		and resumed.enemies[0].hp == 96.0 and resumed.enemies[0].max_hp == 215.0, "Resume an old wave without resetting live HP")
	_check(store.save_checkpoint(resumed, bank, BASIC) and store.restore(store.load_progress().checkpoint, battle, bank)
		and battle._active_schedule == original, "Saving again retains the old spawn cursor and order")
	battle._spawn_index = original.size()
	battle.enemies.clear()
	battle.step(0.05)
	_check(battle.begin_next_wave() and battle._active_schedule == Battle.Campaign.schedule(72)
		and battle.wave_enemy_kinds().has("smith"), "Use the revised roster after the resumed wave")
	_check(store.save_checkpoint(battle, bank, BASIC) and store.restore(store.load_progress().checkpoint, resumed, bank)
		and resumed._active_schedule == battle._active_schedule, "New waves keep the revised order when resumed")


func _test_rhythm_migration() -> void:
	var path := _test_path("rhythm")
	var store := Save.new(path)
	var bank := Quiz.new(41)
	var battle := Battle.new()
	battle.wave = 41
	battle.begin_next_wave()
	var old := Battle.Campaign.schedule(82, false, false, false, Battle.Campaign.OLD_TIMING)
	battle._active_schedule = old
	battle.step(5.0)
	var checkpoint := store.capture_checkpoint(battle, bank, BASIC)
	checkpoint.current.erase("_rhythm_seed")
	_write_snapshot(path, 8, checkpoint)
	checkpoint = store.load_progress().checkpoint
	var resumed := Battle.new()
	_check(store.restore(checkpoint, resumed, bank) and resumed._active_schedule == old
		and resumed._spawn_index == battle._spawn_index, "0.6.5 keeps the old clock in the active 08:40 wave")
	_check(store.save_checkpoint(resumed, bank, BASIC) and store.restore(store.load_progress().checkpoint, battle, bank)
		and battle._active_schedule == old, "saving an old wave again keeps its schedule")
	battle._spawn_index = old.size()
	battle.enemies.clear()
	battle.step(0.05)
	_check(battle.begin_next_wave() and battle._active_schedule != Battle.Campaign.schedule(83, false, false, false, -1),
		"the following wave switches to variable gaps")
	battle.enemies[0].x = 0.2
	battle.enemies[0].hp = 1.0
	battle.step(8.0)
	bank.unlock_level(battle.study_level)
	_check(battle.kills > battle._rhythm_seed and store.save_checkpoint(battle, bank, BASIC)
		and store.restore(store.load_progress().checkpoint, resumed, bank)
		and resumed._active_schedule == battle._active_schedule and resumed._spawn_index == battle._spawn_index,
		"mid-wave kills cannot move spawns on resume")


func _test_vietnamese_prompts() -> void:
	var path := _test_path("vi-prompts")
	var store := Save.new(path)
	var battle := Battle.new()
	var bank := Quiz.new(29)
	for number in range(1, 25):
		battle.clears[str(number)] = 2
	battle.last_clear = 24
	battle.coins = 8000
	battle.award_study_xp(9000)
	bank.unlock_level(battle.study_level)
	battle.start_stage(25)
	battle.step(2.0)
	_check(battle.upgrade_weapon("sling", "capacity"), "v6 tone fixture includes a capacity upgrade")
	battle.play_seconds = 12000.25
	# Previous sessions could include scores for both retired listening and tone.
	var answered := bank.make_question("meaning")
	bank.record(answered, true)
	for answer in 5:
		bank.record(bank.make_question("tone"), true)
	var active := bank.make_question("tone")
	var snapshot := store.capture_checkpoint(battle, bank, BASIC)
	var history: Dictionary = snapshot.quiz.stats[answered.id].modes
	history.listening = history.meaning
	history.erase("meaning")
	snapshot.question = active
	snapshot.quiz.previous_mode = "tone"
	snapshot.quiz.supply_order.assign(["meaning", "reverse"])
	_check(active.mode == "tone" and active.audio.is_empty() and not active.word_audio.is_empty()
		and active.prompt.contains(active.meaning), "written tone keeps word audio without an automatic listening prompt")
	_check(store.persist_checkpoint(snapshot) and store.load_progress().checkpoint == snapshot,
		"the exact written prompt, choices, correct index and feedback audio remain open")
	var hidden := snapshot.duplicate(true)
	hidden.question_hidden = true
	_check(store.persist_checkpoint(hidden) and store.load_progress().checkpoint == hidden,
		"Hidden prompts preserve the question and its visibility across disk saves")
	hidden.question_hidden = "true"
	_check(not store.persist_checkpoint(hidden), "Reject malformed prompt visibility")
	hidden.question_hidden = true
	hidden.erase("question")
	_check(not store.persist_checkpoint(hidden), "Reject a hidden prompt without a matching question")
	var muted := snapshot.duplicate(true)
	muted.quiz.listening_enabled = false
	_check(store.persist_checkpoint(muted) and store.load_progress().checkpoint == muted
		and store.restore(muted, Battle.new(), Quiz.new(91)), "legacy listening preference cannot suppress written tone")
	var migrated := snapshot.duplicate(true)
	migrated.stage = 49
	migrated.unlocked_floor = 49
	migrated.current.wave = 241
	migrated.last_clear = 47
	migrated.clears.clear()
	for number in range(1, 48, 2):
		migrated.clears[str(number)] = 2
	for mode in ["listening", "tone"]:
		var legacy := snapshot.duplicate(true)
		legacy.question.mode = mode
		legacy.question.audio = active.word_audio
		legacy.quiz.previous_mode = mode
		legacy.quiz.supply_order.append("tone" if mode == "listening" else "listening")
		_write_snapshot(path, 6, _v6_snapshot(legacy, {"sling": 1}))
		var loaded := store.load_progress()
		var expected := migrated.duplicate(true)
		expected.erase("question")
		if mode == "listening":
			expected.quiz.previous_mode = ""
			expected.quiz.supply_order.append("tone")
		_check(loaded.checkpoint == expected and loaded.last_clear.get("stage") == 47,
			"discard obsolete %s prompt and listening slots only" % mode)
		var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(envelope.version == Save.SAVE_FORMAT and envelope.checksum == envelope.payload.sha256_text()
			and Marshalls.base64_to_variant(envelope.payload, false) == expected,
			"first load atomically migrates old %s prompt" % mode)
		var resumed := Battle.new()
		var quiz := Quiz.new(31)
		if not _resume(store, Save.new(path).load_progress().checkpoint, resumed, quiz):
			return
		_check(quiz.stats == legacy.quiz.stats and quiz.turn == legacy.quiz.turn and quiz.practice_correct == 6
			and quiz.unlocked_count == bank.unlocked_count and resumed.coins == battle.coins
			and resumed.capacity_rank == 1 and resumed.ammo == battle.ammo
			and resumed.enemies == battle.enemies and resumed.clears == migrated.clears,
			"later launches preserve ammo, upgrades, six correct answers and both historical modes")
		for turn in 12:
			var next := quiz.make_supply_question()
			_check(next.mode in ["meaning", "reverse", "tone"] and next.audio.is_empty(),
				"no Vietnamese audio prompt after restart")
			quiz.record(next, true)
	var queued := snapshot.duplicate(true)
	queued.quiz.supply_order.append("listening")
	_write_snapshot(path, 6, _v6_snapshot(queued, {"sling": 1}))
	_check(store.load_progress().checkpoint == migrated, "queued listening is removed without dropping an open written tone")


func _test_other_language_listening() -> void:
	# Simulate another course's mode selection without replacing the packaged deck.
	var language: String = Course.data.language
	for code in ["en", "ja", "zh", "ko"]:
		Course.data.language = code
		_check_listening_roundtrip(code)
	Course.data.language = language


func _check_listening_roundtrip(code: String) -> void:
	var store := Save.new(_test_path("listening-" + code))
	var battle := Battle.new()
	battle.begin_next_wave()
	var bank := Quiz.new(39)
	var question := bank.make_question("listening")
	var checkpoint := store.capture_checkpoint(battle, bank, BASIC)
	checkpoint.question = question
	checkpoint.quiz.previous_mode = "listening"
	_check(question.mode == "listening" and not question.audio.is_empty() and store.persist_checkpoint(checkpoint),
		"listening remains available in %s" % code)
	var loaded := store.load_progress()
	_check(loaded.checkpoint == checkpoint and store.restore(loaded.checkpoint, Battle.new(), Quiz.new(41)),
		"%s resumes an open listening prompt and keeps its mode history" % code)


func _test_previous_xp_balance() -> void:
	var path := _test_path("xp-balance")
	var store := Save.new(path)
	var battle := Battle.new()
	battle.begin_next_wave()
	battle.study_level = 139
	battle.upgrade_points = 138
	battle.xp = 29 # One point below the v8 threshold.
	var bank := Quiz.new(23)
	bank.unlock_more(67 - bank.unlocked_count)
	for i in 6:
		bank.record(bank.make_supply_question(), true)
	var old := store.capture_checkpoint(battle, bank, BASIC)
	_write_snapshot(path, 8, old)
	var resumed := Battle.new()
	var review := Quiz.new(24)
	if not _resume(store, store.load_progress().checkpoint, resumed, review):
		return
	_check(resumed.study_level == 139 and resumed.xp == 29 and resumed.xp_needed() == 60 and resumed.upgrade_points == 138
		and review.unlocked_count == 67 and review.practice_correct == 6, "Keep earned XP, upgrades and review credit")
	_check(not resumed.award_study_xp(30) and review.unlocked_count == 67, "Practice alone does not open a word")
	_check(resumed.award_study_xp(1) and review.unlock_practiced(resumed.study_level).size() == 1
		and review.unlocked_count == 68 and review.practice_correct == 0, "Only the new level releases the next word")


func _test_practice_progress() -> void:
	var path := _test_path("practice")
	var store := Save.new(path)
	var battle := Battle.new()
	battle.begin_next_wave()
	battle.award_study_xp(300)
	var bank := Quiz.new(41)
	# Old v6 opened every available word immediately and had no answer counter.
	bank.unlock_more(bank.words_for_level(battle.study_level) - bank.unlocked_count)
	var legacy := store.capture_checkpoint(battle, bank, BASIC)
	legacy.quiz.erase("practice_correct")
	_write_snapshot(path, 6, _v6_snapshot(legacy))
	var old := Quiz.new(19)
	if not _resume(store, Save.new(path).load_progress().checkpoint, Battle.new(), old):
		return
	_check(old.practice_correct == 0 and old.unlocked_count == bank.unlocked_count,
		"an old save keeps every word and starts the practice counter at zero")

	var paced := Quiz.new(92)
	for i in 5:
		paced.record(paced.make_supply_question(), true)
	_check(paced.unlocked_count == 8 and paced.practice_correct == 5, "practice can lag well behind combat")
	_check(store.save_checkpoint(battle, paced, BASIC), "persist five correct answers without unlocking")
	var resumed := Quiz.new(15)
	if not _resume(store, Save.new(path).load_progress().checkpoint, Battle.new(), resumed):
		return
	_check(resumed.practice_correct == 5 and resumed.unlocked_count == 8 and resumed.stats == paced.stats,
		"the sixth answer is still required after resuming")
	resumed.record(resumed.make_supply_question(), true)
	_check(store.save_checkpoint(battle, resumed, BASIC), "a full answer counter can wait for a level-up")
	var ready := Quiz.new(16)
	var next := Battle.new()
	if not _resume(store, Save.new(path).load_progress().checkpoint, next, ready):
		return
	_check(ready.practice_correct == 6 and ready.unlocked_count == 8, "resuming alone does not spend practice")
	next.award_study_xp(next.xp_needed())
	var opened := ready.unlock_practiced(next.study_level)
	_check(opened.size() == 1 and ready.unlocked_count == 9 and ready.practice_correct == 0,
		"the next level opens only one word even when well behind")
	var current := store.capture_checkpoint(next, ready, BASIC)
	_check(store.persist_checkpoint(current), "intermediate counts below the level cap are valid")
	var again := Quiz.new(18)
	if not _resume(store, Save.new(path).load_progress().checkpoint, Battle.new(), again):
		return
	_check(again.unlocked_count == 9 and again.unlock_practiced(next.study_level).is_empty(),
		"repeated launches cannot spend six answers twice")
	for count in [7, ready.words_for_level(next.study_level) + 1]:
		var broken := current.duplicate(true)
		broken.quiz.unlocked_count = count
		_check(not store.restore(broken, Battle.new(), again), "reject a count outside the practice range")
	ready.unlock_more(ready.words_for_level(next.study_level))
	_check(store.capture_checkpoint(next, ready, BASIC).is_empty(), "cannot save words above the combat ceiling")


func _test_max_level_word() -> void:
	var store := Save.new(_test_path("word-only"))
	var battle := Battle.new()
	var bank := Quiz.new(808)
	battle.begin_next_wave()
	battle.award_study_xp(1000000)
	for i in Quiz.CORRECT_PER_WORD:
		bank.record(bank.make_supply_question(), true)
	var opened := bank.unlock_practiced(battle.study_level)
	var checkpoint := store.capture_checkpoint(battle, bank, BASIC)
	checkpoint.levels = [{"level": 930, "words": opened, "word_only": true}]
	_check(opened.size() == 1 and store.persist_checkpoint(checkpoint), "persist the final-level word preview")
	var loaded := store.load_progress()
	var resumed := Battle.new()
	var quiz := Quiz.new(809)
	if not _resume(store, loaded.checkpoint, resumed, quiz):
		return
	_check(loaded.checkpoint.levels == checkpoint.levels and quiz.unlocked_count == 9
		and quiz.practice_correct == 0 and resumed.upgrade_points == 929,
		"the word-only preview survives reload without a new upgrade or another word")
	for invalid in [{"words": []}, {"level": 929}, {"word_only": 1}, {"words": opened + opened}]:
		var broken := checkpoint.duplicate(true)
		broken.levels[0].merge(invalid, true)
		_check(not store.persist_checkpoint(broken), "reject an impossible word-only preview")


func _test_running_wave() -> void:
	var path := _test_path("active")
	var store := Save.new(path)
	var battle := Battle.new()
	var bank := Quiz.new(17)
	battle.begin_next_wave()
	for frame in 2000:
		battle.step(0.05)
		battle.play_seconds += 0.05
		if battle.kills > 0 and not battle.projectiles_in_flight().is_empty():
			break
	_check(battle.phase == "wave" and battle.kills > 0 and not battle.projectiles_in_flight().is_empty(),
		"real combat fixture has both rewards and pending shots")
	bank.unlock_level(battle.study_level)
	bank.listening_enabled = false
	for answer in 7:
		bank.record(bank.make_supply_question(), answer % 3 != 0)
	var state := store.capture_checkpoint(battle, bank, BASIC)
	battle.drain_events()
	_check(store.persist_checkpoint(state), "save while a projectile is in flight")
	var saved := Save.new(path).load_progress()
	_check(saved.checkpoint == state and saved.last_clear.is_empty(), "disk snapshot preserves every nested value")
	var resumed := Battle.new()
	var quiz := Quiz.new(777)
	if not _resume(store, saved.checkpoint, resumed, quiz):
		return
	_check(resumed.drain_events().is_empty(), "resuming cannot replay kill or level events")
	_check(resumed.enemies == battle.enemies and resumed._elapsed == battle._elapsed
		and resumed._spawn_index == battle._spawn_index and resumed._active_schedule == battle._active_schedule,
		"the original wave, time and spawn cursor resume")
	_check(resumed.projectiles_in_flight() == battle.projectiles_in_flight() and resumed._cooldowns == battle._cooldowns
		and resumed.weapon_cooldown_progress("sling") == battle.weapon_cooldown_progress("sling"),
		"projectiles and cooldown gauges resume at subsecond precision")
	for turn in 24:
		var expected := bank.make_supply_question()
		var actual := quiz.make_supply_question()
		_check(actual == expected, "restored RNG, question type and 20-question mix at turn %d" % turn)
		bank.record(expected, true)
		quiz.record(actual, true)
	var same := true
	for second in 180:
		if battle.phase != "wave":
			break
		battle.reload_ammo()
		resumed.reload_ammo()
		battle.step(1.0)
		resumed.step(1.0)
		if battle.drain_events() != resumed.drain_events():
			same = false
	_check(same and resumed.phase == "intermission" and resumed.kills == battle.kills
		and resumed.coins == battle.coins and resumed.xp == battle.xp and resumed.study_level == battle.study_level,
		"restored combat exactly matches uninterrupted combat through the wave end")
	_check(state.current.phase == "wave" and state.quiz.turn == 7 and state.current._projectiles.size() > 0,
		"a checkpoint never aliases mutated game or quiz state")
	battle.coins += Battle.Economy.total_cost()
	for item: String in ["bow", "crossbow", "fire_arrow", "multishot", "piercing"]:
		_check(battle.purchase(item), "intermission buys %s" % item)
	for ability: String in Battle.SPECIAL_ABILITIES.values():
		_check(battle.purchase_extra(ability), "purchase one paid extension")
	for index in [-1, 0, 1, 2]:
		_check(battle.improve_defense(index), "upgrade defenses")
	battle.barriers[0].hp = 0
	battle.barriers[1].hp -= 1
	battle.wall_hp -= 3
	battle.award_study_xp(100)
	bank.unlock_level(battle.study_level)
	for weapon: String in Battle.RANGED_WEAPONS:
		_check(battle.upgrade_weapon(weapon, "capacity") and battle.upgrade_weapon(weapon, Battle.SPECIAL_BRANCHES[weapon]),
			"spend free ranks before saving")
	var armory := store.capture_checkpoint(battle, bank, BASIC)
	armory.levels = [{"level": battle.study_level, "words": [bank.entries[bank.unlocked_count - 1]]}]
	_check(store.persist_checkpoint(armory), "persist armory before advancing")
	_check(store.load_progress().checkpoint.get("levels") == armory.levels, "pending level-up words survive restart")
	var next := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, next, Quiz.new(3)):
		return
	_check(next.weapons == battle.weapons and next.capacity_rank == 3 and next.ammo == battle.ammo and next.upgrade_points == battle.upgrade_points
		and next.kill_counts == battle.kill_counts and next.play_seconds == battle.play_seconds, "permanent growth restored")
	_check(next.begin_next_wave() and next.wave == 2 and next.barriers == battle.barriers
		and next.wall_hp == battle.wall_hp and next.max_wall_hp == battle.max_wall_hp,
		"armory resume advances one wave with the saved damage and materials")


func _test_failure() -> void:
	var store := Save.new(_test_path("loss"))
	var battle := Battle.new()
	var bank := Quiz.new(31)
	battle.begin_next_wave()
	battle.step(180.0)
	bank.unlock_level(battle.study_level)
	_check(battle.phase == "lost" and battle.kills > 0 and battle.wall_hp == 0 and battle.clears.is_empty(),
		"exhausting the starting ammunition results in defeat after actual kills")
	_check(store.save_checkpoint(battle, bank, BASIC), "defeat persists kill rewards")
	var retry := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, retry, Quiz.new(4)):
		return
	_check(retry.phase == "lost" and retry.start_stage(1) and retry.wall_hp == retry.max_wall_hp,
		"a defeated run restarts the current stage at full durability")
	_check(retry.kills == battle.kills and retry.coins == battle.coins and retry.xp == battle.xp
		and retry.study_level == battle.study_level and retry.kill_counts == battle.kill_counts,
		"retry carries earned coins, bestiary, and partial XP without a clear payout")


func _test_boss_checkpoint() -> void:
	var store := Save.new(_test_path("boss"))
	var battle := Battle.new()
	var bank := Quiz.new(55)
	for number in range(1, 49):
		battle.clears[str(number)] = 1
	battle.last_clear = 48
	battle.wave = 244
	battle.phase = "intermission"
	battle.begin_next_wave()
	battle.step(4.0)
	var boss := battle.enemies.front() as Dictionary
	_check(boss.kind == "queen" and boss.warning > 0.0, "boss is about to summon")
	_check(store.save_checkpoint(battle, bank, BASIC), "save during warning")
	var resumed := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, resumed, Quiz.new(5)):
		return
	battle.step(1.1)
	resumed.step(1.1)
	_check(resumed.enemies == battle.enemies and resumed.enemies[0].summons == 1
		and resumed.enemies.any(func(enemy): return enemy.summoned), "resuming preserves telegraph and summon timing")
	bank.unlock_level(resumed.study_level)
	_check(store.save_checkpoint(resumed, bank, BASIC), "save summoned actors")
	var again := Battle.new()
	if _resume(store, store.load_progress().checkpoint, again, Quiz.new(6)):
		again.step(0.5)
		_check(again.enemies[0].summons == 1, "no duplicate summon on second launch")


func _test_stage_rewards_and_survival() -> void:
	var store := Save.new(_test_path("stages"))
	var battle := Battle.new()
	var bank := Quiz.new(95)
	for attempt in 2:
		_check(battle.start_stage(1), "replay first stage")
		for wave in 5:
			if wave > 0:
				battle.begin_next_wave()
			for second in 180:
				if battle.phase != "wave":
					break
				battle.reload_ammo()
				battle.step(1.0)
		bank.unlock_level(battle.study_level)
		var summary := Battle.Campaign.stage(1)
		var expected := int(summary.clear) + (int(summary.first) if attempt == 0 else 0)
		_check(battle.phase == "stage_clear" and battle.last_reward == expected, "first clear bonus exactly once")
		_check(store.save_checkpoint(battle, bank, BASIC), "save clear")
		var saved := store.load_progress()
		_check(saved.last_clear == {"stage": 1, "source_name": BASIC.name}, "last clear metadata")
		var copy := Battle.new()
		if not _resume(store, saved.checkpoint, copy, bank):
			return
		copy.step(1.0)
		_check(copy.coins == battle.coins and copy.clears == {"1": attempt + 1},
			"restoring a clear never pays its reward twice")
		battle = copy
	_check(battle.begin_next_stage() and battle.wave == 6, "proceed from restored clear")
	for number in range(2, Battle.stage_count() + 1):
		battle.clears[str(number)] = 1
	battle.last_clear = Battle.stage_count()
	battle.phase = "won"
	battle.wave = Battle.total_waves()
	battle.enemies.clear()
	battle._spawn_index = Battle.Campaign.schedule(battle.wave).size()
	_check(store.save_checkpoint(battle, bank, BASIC), "save sunrise victory")
	var endless := Battle.new()
	if not _resume(store, store.load_progress().checkpoint, endless, bank):
		return
	_check(endless.phase == "won" and endless.start_stage(1, true), "survival accessible from saved victory")
	endless.best_wave = 5
	endless.endless_kills = 10
	endless.step(1.0)
	_check(store.save_checkpoint(endless, bank, BASIC), "persist survival")
	var repeat := Battle.new()
	if _resume(store, store.load_progress().checkpoint, repeat, Quiz.new(9)):
		_check(repeat.endless and repeat.best_wave == 5 and repeat.endless_kills == 10 and repeat.last_clear == Battle.stage_count(),
			"separate endless and campaign records survive launch")


func _test_invalid_saves() -> void:
	var path := _test_path("invalid")
	var store := Save.new(path)
	var battle := Battle.new()
	var bank := Quiz.new(57)
	battle.begin_next_wave()
	var checkpoint := store.capture_checkpoint(battle, bank, BASIC)
	_check(store.persist_checkpoint(checkpoint), "valid checkpoint before corruption")
	var original := FileAccess.get_file_as_string(path)
	var envelope: Dictionary = JSON.parse_string(original)
	envelope.checksum = "invalid"
	_write(path, JSON.stringify(envelope))
	_check(store.load_progress().checkpoint.is_empty(), "checksum mismatch rejects damaged state")
	_write(path, "{broken")
	_check(store.load_progress().checkpoint.is_empty() and FileAccess.get_file_as_string(path) == "{broken",
		"malformed file is ignored without overwriting")
	_check(store.persist_checkpoint(checkpoint) and store.load_progress().checkpoint == checkpoint,
		"next valid save recovers from damaged input")
	var missing := Save.new(path + ".missing/file.json")
	_check(not missing.save_checkpoint(battle, bank, BASIC), "a missing parent cannot be written")
	var invalid := checkpoint.duplicate(true)
	invalid.permanent.coins = "100"
	_check(not store.persist_checkpoint(invalid) and store.load_progress().checkpoint == checkpoint,
		"bad game state cannot replace an existing valid checkpoint")
	var untouched := Battle.new()
	var fresh := Quiz.new(31)
	var before := fresh.quiz_state()
	for patch: Dictionary in [
		{"stage": 2}, {"phase": "won"}, {"language": "unknown"}, {"permanent": {"study_level": 931}},
		{"unlocked_floor": 0}, {"unlocked_floor": 2}, {"unlocked_floor": 3}, {"unlocked_floor": 141},
		{"last_clear": 5}, {"levels": [{"level": 2, "words": [{}]}]}, {"permanent": {"coins": "100"}},
		{"current": {"_projectiles": [{}]}}, {"current": {"_cooldowns": {"sling": 0.1}}},
		{"current": {"enemies": 1}}, {"current": {"_elapsed": -0.001}}, {"survival": {"best_wave": []}},
		{"permanent": {"capacity_rank": -1}}, {"permanent": {"capacity_rank": 0.0}}, {"permanent": {"capacity_rank": "0"}},
		{"current": {"ammo": 99999}}, {"current": {"_spawn_index": -1}}, {"current": {"wall_hp": 0}},
		{"current": {"_legacy_schedule": 1}}, {"current": {"_rhythm_seed": -2}}, {"current": {"_rhythm_seed": "3"}},
		{"permanent": {"upgrade_points": 2}}, {"permanent": {"coins": -1}}, {"current": {"endless": true}},
		{"current": {"barriers": [{"level": 5, "hp": 51}]}}, {"quiz": {"unlocked_count": 0}},
		{"quiz": {"practice_correct": -1}}, {"quiz": {"practice_correct": 7}}, {"quiz": {"practice_correct": "1"}},
		{"quiz": {"stats": {"bad": {"issued": []}}}}, {"quiz": {"rng_state": "bogus"}},
	]:
		var broken := checkpoint.duplicate(true)
		for key in patch:
			if patch[key] is Dictionary:
				broken[key].merge(patch[key], true)
			else:
				broken[key] = patch[key]
		_check(not store.restore(broken, untouched, fresh) and untouched.phase == "ready" and fresh.quiz_state() == before,
			"malformed %s cannot partially restore" % str(patch))


func _resume(store: Save, checkpoint: Dictionary, battle: Battle, bank: Quiz) -> bool:
	var ok := store.restore(checkpoint, battle, bank)
	_check(ok, "restore valid checkpoint from disk")
	return ok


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
