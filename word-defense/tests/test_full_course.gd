extends SceneTree
## Run against each staged course. Campaign length and max level are shared,
## while individual levels unlock different numbers of words in each language.

const Course = preload("res://game/course.gd")
const Battle = preload("res://game/battle_model.gd")
const Quiz = preload("res://game/quiz_bank.gd")
const EXPECTED := {"vi": [843, 937], "en": [2697, 3000], "ja": [904, 1005], "zh": [904, 1005], "ko": [899, 1000]}
var failures := 0


func _initialize() -> void:
	var bank := Quiz.new(97)
	var battle := Battle.new()
	var counts: Array = EXPECTED[Course.data.language]
	_check(bank.unlocked_count == 8 and bank.entries.size() == counts[1], "initial and total vocabulary")
	_check(bank.uses_practice_pacing() == (Course.data.language == "vi"), "only bundled Vietnamese is practice-paced")
	_check(Battle.max_level() == 930 and Battle.stage_count() == 139 and Battle.total_waves() == 695, "shared limits")
	for wave in range(1, Battle.total_waves() + 1):
		_check(Battle.stage_for_wave(wave) == ceili(wave / 5.0) and Battle.stage_wave_for_wave(wave) == 1 + (wave - 1) % 5, "wave boundaries")
	for level in range(2, 931):
		var before := bank.unlocked_count
		battle.award_study_xp(battle.xp_needed())
		var events := battle.drain_events()
		_check(events.size() == 1 and events[0].type == "level_up" and events[0].level == level, "level event")
		if Course.is_vietnamese():
			for i in 6:
				bank.record(bank.make_supply_question(), true)
			_check(bank.unlocked_count == before, "practice waits for a level-up")
		var unlocked := bank.unlock_practiced(level)
		var expected := 8 + floori(float(counts[1] - 8) * (level - 1) / 929)
		_check(bank.unlocked_count == expected and unlocked.size() == expected - before, "level %d unlock count" % level)
		_check(bank.unlock_practiced(level).is_empty(), "repeated level event is idempotent")
		if level == 836:
			_check(bank.unlocked_count == counts[0], "level 836 ceiling with sufficient practice")
	_check(battle.upgrade_points == 929 and not battle.award_study_xp(10000), "max level stops growing")
	_check(bank.unlocked_count == counts[1], "full deck unlocked")
	for entry in bank.entries:
		_check(ResourceLoader.exists(entry.audio, "AudioStream"), "recording for " + entry.id)
	for listening in [true, false]:
		bank.listening_enabled = listening
		var modes := Course.supply_modes(listening)
		if Course.is_vietnamese():
			_check(modes == ["meaning", "reverse", "tone"], "Vietnamese uses silent written tone choices")
		else:
			_check(modes == (["meaning", "reverse", "listening"] if listening else ["meaning", "reverse"]), "optional listening")
			var state := {"previous_mode": "listening", "supply_order": ["meaning", "listening"]}
			_check(not Quiz.migrate_legacy_modes(state), "other languages keep pending listening slots")
		for i in modes.size():
			var card := bank.make_supply_question()
			_check(card.mode in modes and card.answer_index >= 0, "enabled question")
			_check(card.category != "recent", "max level review")
			if card.mode == "listening":
				_check(listening and not Course.is_vietnamese() and card.audio == card.word_audio, "listening only on enabled courses")
			else:
				_check(card.audio.is_empty(), "written prompts do not play audio")
			modes.erase(card.mode)
			bank.record(card, false)
		_check(modes.is_empty(), "mode coverage")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(bank.quiz_state()))
	var resumed := Quiz.new(1)
	_check(resumed.restore_quiz(saved) and resumed.make_supply_question() == bank.make_supply_question(), "max level restore")
	print("Course %s: Lv.836 ceiling %d / Lv.930 %d, %d errors" % [Course.data.language, bank.words_for_level(836), bank.unlocked_count, failures])
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
