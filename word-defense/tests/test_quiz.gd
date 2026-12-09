extends SceneTree

const QuizBank = preload("res://game/quiz_bank.gd")
const Course = preload("res://game/course.gd")
var failures := 0


func _initialize() -> void:
	var bank := QuizBank.new(12345)
	_check(bank.entries.size() > 810 and bank.entries.size() == int(Course.data.stages.back().unlockThrough),
		"the final Vietnamese review includes all original and extension words")
	_check(bank.unlocked_count == 8, "initially eight words are open")
	for mode in ["meaning", "listening", "cloze", "reverse"]:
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
			if mode == "listening":
				var clip := ResourceLoader.load(question.audio) as AudioStream
				_check(clip != null and clip.get_length() > 0, "listening clip decodes")
			else:
				_check(question.audio.is_empty(), "does not auto-play non-listening tasks")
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
	_check(fresh.make_question("meaning").id == missed.id, "missed word reappears after intervening practice")

	_test_tones()
	_test_choice_audio()

	var unlocked := bank.unlock_more(2)
	_check(unlocked.size() == 2 and bank.unlocked_count == 10, "upgrades open two words cleanly")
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
		print("QuizBank: all modes, Vietnamese tones, choice audio, unlocks, and spaced retries verified.")
	quit(1 if failures else 0)


func _has_open_word(bank: DefenseQuizBank, question_id: String) -> bool:
	for index in bank.unlocked_count:
		if bank.entries[index].id == question_id:
			return true
	return false


func _test_expansion_words(bank: DefenseQuizBank) -> void:
	var phrase_index := -1
	bank.set_stage_focus([])
	var unfocused := bank._tone_candidates()
	for index in range(810, bank.entries.size()):
		var card := bank.entries[index]
		_check(ResourceLoader.exists(card.audio), "each extension word has its own pronunciation: " + card.id)
		if phrase_index < 0 and not unfocused.has(index) and QuizBank._syllable_parts(card.word).size() > 1:
			phrase_index = index
		if not card.cloze.is_empty():
			_check(String(card.cloze).replace("_____", card.word).nocasecmp_to(card.example) == 0,
				"the cloze answer reconstructs the real example: " + card.word)
	_check(phrase_index >= 0, "the extension includes phrases normally omitted when single words cover all six tones")
	if phrase_index < 0:
		return
	var phrase := bank.entries[phrase_index]
	bank.set_stage_focus([phrase.id])
	var eligible := bank._tone_candidates()
	_check(eligible.has(phrase_index), "a change of focus adds a phrase to the tone pool even without a vocabulary unlock")
	var found := false
	for attempt in 12:
		var question := bank.make_question("tone")
		if question.id == phrase.id:
			_check(question.audio == phrase.audio and question.options.size() in [2, 6]
				and question.options[question.answer_index] == phrase.word, "the focused phrase plays its own recording with legal spellings")
			found = true
			break
	_check(found, "the crossbow actually serves the newly focused phrase")
	bank.set_stage_focus([])
	_check(not bank._tone_candidates().has(phrase_index), "clearing focus restores normal tone review")


func _test_choice_audio() -> void:
	var bank := QuizBank.new(481)
	var audio_by_word: Dictionary = {}
	for i in bank.unlocked_count:
		audio_by_word[bank.entries[i]["word"]] = bank.entries[i]["audio"]
	for mode in ["meaning", "reverse", "tone"]:
		for _attempt in 10:
			var question := bank.make_question(mode)
			var options: Array = question["options"]
			for i in options.size():
				var expected: String = audio_by_word[options[i]] if mode == "reverse" else question["word_audio"]
				var clip := bank.voice_for_choice(question, i)
				_check(clip == expected and ResourceLoader.exists(clip), "The chosen answer resolves to the matching bundled pronunciation")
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

	var bank := QuizBank.new(9127)
	var expected := {
		"an": ["‘ăn’의 성조는?", 0, ["ăn", "ằn", "ắn", "ẳn", "ẵn", "ặn"]],
		"toi": ["‘tôi’의 성조는?", 0, ["tôi", "tồi", "tối", "tổi", "tỗi", "tội"]],
		"uong": ["‘uông’의 성조는?", 2, ["uông", "uồng", "uống", "uổng", "uỗng", "uộng"]],
		"nuoc": ["‘nươc’의 성조는?", 2, ["nước", "nược"]],
		"ban": ["‘ban’의 성조는?", 5, ["ban", "bàn", "bán", "bản", "bãn", "bạn"]],
		"xin-chao": ["두 번째 음절 ‘chao’의 성조는?", 1,
			["xin chao", "xin chào", "xin cháo", "xin chảo", "xin chão", "xin chạo"]],
		"cam-on": ["첫 번째 음절 ‘cam’의 성조는?", 3, ["cam ơn", "càm ơn", "cám ơn", "cảm ơn", "cãm ơn", "cạm ơn"]],
		"xin-loi": ["두 번째 음절 ‘lôi’의 성조는?", 4, ["xin lôi", "xin lồi", "xin lối", "xin lổi", "xin lỗi", "xin lội"]],
	}
	var seen: Dictionary = {}
	var answer_slots: Dictionary = {}
	var previous := ""
	for attempt in 64:
		var question := bank.make_question("tone")
		_check(question.mode == "tone" and _has_open_word(bank, question.id), "tone tests only opened words")
		_check(question.id != previous, "tone mode rotates among eligible terms")
		var exact: Array = expected[question.id]
		_check(question.prompt == exact[0] and String(question.context).is_empty(),
			"prompt shows only the chosen neutral-tone syllable and its position")
		var sorted: Array = question.options.duplicate()
		sorted.sort()
		var sorted_choices: Array = exact[2].duplicate()
		sorted_choices.sort()
		_check(sorted == sorted_choices, "every legal spelling appears exactly once for " + question.word)
		var answer: String = question.options[question.answer_index]
		_check(answer == question.word, "the correct option matches the pronounced word exactly")
		_check(question.hint == "%s · %s" % [question.word, question.meaning], "feedback shows the word and Korean meaning")
		_check(question.audio == question.word_audio, "tone question plays the existing word or full phrase clip")
		var clip := ResourceLoader.load(question.audio) as AudioStream
		_check(clip != null and clip.get_length() > 0.0, "tone clip exists and decodes")
		seen[exact[1]] = true
		answer_slots[question.answer_index] = true
		previous = question.id
		bank.record(question, true)
	_check(seen.size() == 6, "the initially unlocked words cover all six tones via phrase fallback")
	_check(answer_slots.size() == 6, "shuffling can move the right answer to any slot")

	bank.unlock_more(26 - bank.unlocked_count)
	var eligible := bank._tone_candidates()
	_check(not eligible.has(0) and not eligible.has(1) and eligible.has(2),
		"unlocked single-syllable huyền and hỏi are preferred, but ngã still uses its phrase")
	for index in bank.entries.size():
		var word: String = bank.entries[index].word
		var parts := QuizBank._syllable_parts(word)
		for selected in parts.size():
			var profile := QuizBank._target_profile(parts, selected)
			if profile.is_empty():
				_check(parts[selected].text in ["X-quang", "Wi-Fi"], "only loan tokens skip tone practice in " + word)
				continue
			var options := QuizBank._tone_spelling_options(word, profile)
			_check(options.count(word) == 1 and options.size() == (2 if profile.checked else 6),
				"every bundled syllable has one exact answer among its legal spellings in " + word)


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
