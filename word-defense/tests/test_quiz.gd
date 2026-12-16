extends SceneTree

const QuizBank = preload("res://game/quiz_bank.gd")
const Course = preload("res://game/course.gd")
var failures := 0


func _initialize() -> void:
	var bank := QuizBank.new(12345)
	_check(bank.entries.size() == 937,
		"the final Vietnamese review includes all original and extension words")
	_check(bank.unlocked_count == 8, "initially eight words are open")
	for mode in ["meaning", "cloze", "reverse"]:
		var previous := ""
		for attempt in 36:
			var question: Dictionary = bank.make_question(mode)
			_check(question.mode == mode, "requested mode is preserved")
			_check(question.id != previous, "does not repeat the last word")
			previous = question.id
			_check(question.options.size() == 4, "four choices")
			_check(question.answer_index in range(4), "correct answer index exists")
			var unique := {}
			for option: String in question.options:
				unique[option] = true
			_check(unique.size() == 4, "choices are distinct")
			_check(question.options[question.answer_index] == (question.meaning if mode == "meaning" else question.word),
				"correct answer is the expected word or meaning")
			_check(ResourceLoader.exists(question.word_audio), "every word has an imported clip")
			_check(question.audio.is_empty(), "written prompts stay silent")
			if mode == "cloze":
				_check(String(question.prompt).count("_____") == 1, "cloze has one target")
				_check(not question.context.is_empty(), "cloze has a Korean translation")
			_check(_has_open_word(bank, question.id), "question targets only unlocked words")
			bank.record(question, true)

	var fresh := QuizBank.new(703)
	var missed: Dictionary = fresh.make_question("meaning")
	fresh.record(missed, false)
	fresh.record(missed, true)
	_check(fresh.stats[missed.id].modes.meaning.tries == 1, "duplicate answer is ignored")
	_check(fresh.stats[missed.id].modes.meaning.correct == 0, "duplicate does not change outcome")
	var intervening: Dictionary = fresh.make_question("meaning")
	fresh.record(intervening, true)
	_check(fresh.accuracy() == 50.0, "overall accuracy counts only answered prompts")

	_test_supply_order()
	_test_tones()
	_test_legacy_quiz()
	_test_choice_audio()
	_test_mix()
	_test_save()
	_test_practice_pacing()

	var unlocked := bank.unlock_level(3)
	_check(unlocked.size() == 2 and bank.unlocked_count == 10, "level three allows ten Vietnamese words in a legacy save")
	_check(not String(unlocked[0].word).is_empty() and not String(unlocked[0].audio).is_empty(), "preview has word and audio")
	var newly_tested := false
	for attempt in 70:
		var question: Dictionary = bank.make_question("meaning")
		bank.record(question, true)
		newly_tested = newly_tested or question.id == unlocked[0].id or question.id == unlocked[1].id
	_check(newly_tested, "new words enter the rotating question pool")
	_check(bank.unlock_more(9999).size() == bank.entries.size() - 10 and bank.unlocked_count == bank.entries.size(), "unlock never exceeds pack size")
	_test_expansion_words(bank)
	if failures == 0:
		print("QuizBank: silent tone choices, mode and review mixes, legacy saves, answer audio, six-correct pacing and save continuity verified.")
	quit(1 if failures else 0)


func _test_supply_order() -> void:
	var bank := QuizBank.new(450)
	var previous := ""
	var previous_id := ""
	for listening in [true, false, true]:
		bank.listening_enabled = listening
		var expected := ["meaning", "reverse", "tone"]
		_check(Course.supply_modes(listening) == expected, "the Vietnamese shuffle always contains three silent modes")
		for batch in 20:
			var remaining := expected.duplicate()
			for index in remaining.size():
				if index == 1:
					bank.listening_enabled = not bank.listening_enabled
				var question := bank.make_supply_question()
				_check(question.audio.is_empty(), "all Vietnamese prompts are silent")
				_check(question.mode != previous and question.mode in remaining, "each enabled mode once per shuffled batch")
				_check(question.id != previous_id, "no consecutive terms across modes")
				previous = question.mode
				previous_id = question.id
				remaining.erase(previous)
				bank.record(question, (batch + index) % 4 != 0)
			_check(remaining.is_empty(), "all enabled modes tested")


func _has_open_word(bank: DefenseQuizBank, question_id: String) -> bool:
	for index in bank.unlocked_count:
		if bank.entries[index].id == question_id:
			return true
	return false


func _test_mix() -> void:
	var bank := QuizBank.new(41)
	for i in 20:
		var question := bank.make_question("meaning")
		_check(question.category in ["oldest", "random"], "unavailable categories are redistributed")
		bank.record(question, true)
	for i in 20:
		bank.record(bank.make_question("meaning"), false)
	bank.unlock_level(9)
	for expected: Dictionary in [{"recent": 7, "missed": 6, "oldest": 4, "random": 3},
			{"missed": 8, "oldest": 8, "random": 4}]:
		var counts := {}
		var previous := ""
		for i in 20:
			var question := bank.make_question("meaning")
			_check(previous != question.id, "no word is repeated back-to-back")
			counts[question.category] = int(counts.get(question.category, 0)) + 1
			if question.category == "recent":
				_check(bank.entries.slice(13, 16).any(func(entry): return entry.id == question.id), "recent practice selects newly opened words")
			if question.category == "missed":
				var result := bank.word_accuracy(question.id)
				_check(result.correct < result.tries, "mistake practice selects an actual error")
			if question.category == "oldest" and bank.unlocked_count == bank.entries.size():
				_check(bank.stats[question.id].issued == 1, "unseen cards take priority in oldest practice")
			bank.record(question, false)
			previous = question.id
		_check(counts == expected, "twenty-card practice mix: %s" % [counts])
		bank.make_supply_question()
		bank.unlock_level(930)


func _test_save() -> void:
	var bank := QuizBank.new(286)
	bank.unlock_level(47)
	for i in 37:
		bank.record(bank.make_supply_question(), i % 4 != 0)
	var state: Dictionary = JSON.parse_string(JSON.stringify(bank.quiz_state()))
	var restored := QuizBank.new(11)
	_check(restored.restore_quiz(state), "JSON snapshot restores")
	_check(restored.accuracy() == bank.accuracy(), "overall accuracy is preserved")
	for i in 47:
		var expected := bank.make_supply_question()
		var actual := restored.make_supply_question()
		_check(actual == expected, "saved mode, practice mix, last word and RNG continue exactly")
		bank.record(expected, i % 3 != 0)
		restored.record(actual, i % 3 != 0)
	var snapshot := restored.quiz_state()
	for bad: Dictionary in [{"turn": -1}, {"unlocked_count": 5000}, {"last_id": "unknown"}, {"rng_state": "2.2"},
			{"supply_order": ["reverse", "reverse"]}, {"categories": ["unknown"]}, {"categories": ["random", "random", "random", "random"]}]:
		var copy := state.duplicate(true)
		copy.merge(bad, true)
		_check(not restored.restore_quiz(copy) and restored.quiz_state() == snapshot, "bad snapshot leaves active quiz unchanged")
	state.stats[state.last_id].streak = 5000
	_check(not restored.restore_quiz(state), "reject impossible answer streak")


func _test_practice_pacing() -> void:
	var bank := QuizBank.new(905)
	_check(bank.uses_practice_pacing() and bank.practice_correct == 0, "Vietnamese starts without practice credit")
	for i in 5:
		var question := bank.make_supply_question()
		bank.record(question, true)
		bank.record(question, true)
		bank.record(bank.make_supply_question(), false)
		_check(bank.practice_correct == i + 1, "errors and duplicate callbacks leave credit unchanged")
		_check(bank.unlock_practiced(i + 2).is_empty(), "levels alone cannot open unpracticed words")
	var state: Dictionary = JSON.parse_string(JSON.stringify(bank.quiz_state()))
	var resumed := QuizBank.new(906)
	_check(resumed.restore_quiz(state) and resumed.practice_correct == 5, "partially completed practice survives a restart")
	for invalid in [-1, 7, 3.5, "5", null]:
		var bad := state.duplicate()
		bad.practice_correct = invalid
		_check(not resumed.restore_quiz(bad) and resumed.practice_correct == 5, "invalid practice credit cannot replace a valid save")
	for i in 10:
		resumed.record(resumed.make_supply_question(), true)
	_check(resumed.practice_correct == 6 and resumed.unlocked_count == 8, "correct answers bank at most one word without immediately opening it")
	_check(resumed.unlock_practiced(1).is_empty() and resumed.practice_correct == 6, "the level ceiling cannot consume credit")
	_check(resumed.unlock_practiced(7).size() == 1 and resumed.unlocked_count == 9 and resumed.practice_correct == 0,
		"one word opens even when the level allows several")
	_check(resumed.unlock_practiced(8).is_empty(), "a second level in the same frame does not reuse the block")
	resumed.record(resumed.make_supply_question(), true)
	var legacy := resumed.quiz_state()
	legacy.erase("practice_correct")
	_check(bank.restore_quiz(legacy) and bank.unlocked_count == 9 and bank.practice_correct == 0,
		"existing progress keeps its vocabulary and starts the new counter at zero")
	bank.unlock_level(928)
	for i in 12:
		bank.record(bank.make_supply_question(), true)
		var opened := bank.unlock_practiced(930)
		_check(opened.size() == int(i == 5 or i == 11), "at max level every sixth correct answer releases one remaining word")
	bank.record(bank.make_supply_question(), true)
	_check(bank.unlocked_count == 937 and bank.practice_correct == 0 and bank.unlock_practiced(930).is_empty(),
		"full-course review does not bank unusable credit")
	var rows := []
	for i in 12:
		rows.append({"word": "word%d" % i, "meaning": "뜻%d" % i})
	_check(resumed.set_custom_words(rows) and not resumed.uses_practice_pacing() and resumed.practice_correct == 0,
		"personal books do not inherit practice credit")
	resumed.record(resumed.make_supply_question(), true)
	_check(resumed.unlock_practiced(4).size() == 3 and resumed.practice_correct == 0,
		"personal books keep their original unlock cadence")


func _test_expansion_words(bank: DefenseQuizBank) -> void:
	for index in range(810, bank.entries.size()):
		var card := bank.entries[index]
		_check(ResourceLoader.exists(card.audio), "each extension word has its own pronunciation: " + card.id)
		if not card.cloze.is_empty():
			_check(String(card.cloze).replace("_____", card.word).nocasecmp_to(card.example) == 0,
				"the cloze answer reconstructs the real example: " + card.word)


func _test_choice_audio() -> void:
	var bank := QuizBank.new(481)
	for mode in ["meaning", "reverse", "tone"]:
		for _attempt in 10:
			var question := bank.make_question(mode)
			var options: Array = question["options"]
			for i in options.size():
				var expected: String = question["word_audio"]
				var clip := bank.voice_for_choice(question, i)
				_check(clip == expected and ResourceLoader.exists(clip), "Correct and incorrect taps play the answer recording")
			_check(bank.voice_for_choice(question, -1).is_empty() and bank.voice_for_choice(question, options.size()).is_empty(),
				"An invalid selection cannot play pronunciation")


func _test_tones() -> void:
	for example: Array in [
		["ăn", "ăn", 0], ["cà", "ca", 1], ["uống", "uông", 2],
		["cảm", "cam", 3], ["lỗi", "lôi", 4], ["bạn", "ban", 5],
		["nước", "nươc", 2], ["mệt", "mêt", 5], ["đứng", "đưng", 2],
		["tất", "tât", 2], ["ĐẶNG", "ĐĂNG", 5], ["tôi", "tôi", 0],
		["a\u0323\u0306n", "ăn", 5], ["uô\u0301ng", "uông", 2],
		["n\u0075\u031b\u006f\u031b\u0301c", "nươc", 2],
	]:
		var profile := QuizBank._tone_profile(example[0])
		_check(profile.get("plain") == example[1] and profile.get("tone") == example[2],
			"tone removal preserves vowel letters for " + example[0])
	_check(QuizBank._tone_profile("xin lỗi").is_empty(), "tone extraction parses individual syllables only")
	_check(QuizBank._tone_profile("abc!").is_empty(), "tone extraction rejects nonsyllable input")
	for spelling: Array in [
		["tôi", "tối"], ["ơn", "ớn"], ["tên", "tến"], ["đây", "đấy"], ["ăn", "ắn"], ["hai", "hái"],
		["bao", "báo"], ["nhiêu", "nhiếu"], ["kia", "kía"], ["uông", "uống"], ["lưa", "lứa"],
		["qua", "quá"], ["quy", "quý"], ["gi", "gí"], ["gia", "giá"], ["giêng", "giếng"],
		["hoa", "hoá"], ["khoăn", "khoắn"], ["thuy", "thuý"], ["UÔNG", "UỐNG"],
		["hóa", "hóa"], ["hoá", "hoá"], ["khoẻ", "khoé"], ["khỏe", "khóe"],
		["a\u0323\u0306n", "ắn"], ["n\u0075\u031b\u006f\u031b\u0323c", "nước"],
	]:
		var profile := QuizBank._tone_profile(spelling[0])
		_check(QuizBank._spell_tone(profile.plain, profile.carrier, 2) == spelling[1],
			"accent is placed on the original or main vowel for " + spelling[0])

	for ending: Array in [
		["đáp", ["đáp", "đạp"]], ["mệt", ["mết", "mệt"]], ["nước", ["nước", "nược"]],
		["sách", ["sách", "sạch"]],
	]:
		var parts := QuizBank._syllable_parts(ending[0])
		var profile := QuizBank._target_profile(parts, 0)
		_check(profile.checked and QuizBank._tone_spelling_options(ending[0], profile) == ending[1],
			"only the two permitted tones are offered for a stopped final in " + ending[0])

	var phrase := "  tôi\tbiết\u00A0rồi  "
	var phrase_profile := QuizBank._target_profile(QuizBank._syllable_parts(phrase), 1)
	_check(QuizBank._tone_spelling_options(phrase, phrase_profile) == [phrase, "  tôi\tbiệt\u00A0rồi  "],
		"only the selected syllable changes in a phrase, leaving other tones and separators intact")

	for pair: Array in [
		["bạn", "ban"], ["nước", "nươc"], ["cảm ơn", "cam ơn"], ["ĐẶNG", "ĐĂNG"],
		["gửi tiền vào tài khoản", "gưi tiên vao tai khoan"], ["Wi-Fi miễn phí", "Wi-Fi miên phi"],
	]:
		_check(QuizBank.tone_prompt(pair[0], "뜻") == "%s  ·  뜻   올바른 성조를 고르세요." % pair[1],
			"the entire phrase and hint are shown without tone marks: " + pair[0])
	var bank := QuizBank.new(9127)
	var original := bank.entries
	for card in original:
		# Exercise every bundled spelling, including multi-syllable expressions.
		var single: Array[Dictionary] = [card]
		bank.entries = single
		bank.unlocked_count = 1
		var question := bank.make_question("tone")
		_check(question.get("mode") == "tone" and question.audio.is_empty() and question.context.is_empty()
			and question.word_audio == card.audio and question.prompt.contains(card.meaning), "silent tone prompt: " + card.word)
		if question.is_empty():
			continue
		var options: Array = question.options
		_check(options.size() in [2, 4] and options[question.answer_index] == card.word
			and options.all(func(option): return options.count(option) == 1), "distinct spellings with the exact original answer: " + card.word)
		var parts := QuizBank._syllable_parts(card.word)
		var legal := false
		for i in parts.size():
			var profile := QuizBank._target_profile(parts, i)
			if profile.is_empty():
				continue
			var variants := QuizBank._tone_spelling_options(card.word, profile)
			if options.size() == mini(4, variants.size()) and options.all(func(option): return option in variants):
				legal = true
				break
		_check(legal, "every distractor changes the same single syllable within legal tones: " + card.word)


func _test_legacy_quiz() -> void:
	var bank := QuizBank.new(195)
	var first := bank.make_question("listening")
	_check(first.mode == "tone" and first.audio.is_empty(), "an old direct request cannot start Vietnamese listening")
	bank.record(first, true)
	bank.record(bank.make_question("meaning"), false)
	var legacy := bank.quiz_state()
	var modes: Dictionary = legacy.stats[first.id].modes
	modes.listening = modes.tone
	modes.erase("tone")
	legacy.previous_mode = "listening"
	legacy.supply_order.assign(["meaning", "tone"])
	var restored := QuizBank.new(721)
	_check(restored.restore_quiz(legacy), "resume after a retired prompt")
	_check(restored.quiz_state().previous_mode == "" and restored.accuracy() == 50.0
		and restored.word_accuracy(first.id).correct == 1 and restored.stats[first.id].modes.listening.correct == 1,
		"retired listening prompts keep their historical accuracy")
	var pending := restored.make_supply_question()
	_check(pending.mode == "tone" and pending.audio.is_empty(), "a queued tone slot now produces a written prompt")
	legacy.listening_enabled = false
	legacy.previous_mode = "tone"
	legacy.supply_order.assign(["reverse", "listening"])
	_check(restored.restore_quiz(legacy) and restored.make_supply_question().mode == "reverse",
		"discard the retired slot and preserve the next enabled prompt")
	_check(legacy.supply_order == ["reverse", "listening"], "restoring does not mutate a saved snapshot")
	_check(QuizBank.migrate_legacy_modes(legacy) and not QuizBank.migrate_legacy_modes(legacy) and legacy.previous_mode == "tone",
		"updating a persisted bag is idempotent and keeps a previous tone mode")
	for i in 40:
		_check(restored.make_supply_question().mode in ["meaning", "reverse", "tone"], "listening stays disabled after migration")
	legacy.supply_order.assign(["listening"])
	_check(restored.restore_quiz(legacy) and restored.make_supply_question().mode != "tone",
		"an emptied bag shuffles without repeating the previous enabled mode")
	legacy.supply_order.assign(["listening", "unknown"])
	_check(not restored.restore_quiz(legacy), "migration does not accept unknown question types")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
