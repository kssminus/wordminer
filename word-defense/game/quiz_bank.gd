class_name DefenseQuizBank
extends RefCounted

const Course = preload("res://game/course.gd")
const INITIAL_WORDS := 8
const MIN_CUSTOM_CHOICES := 4
const STAGE_FOCUS_BONUS := 45.0
const MODE_NAMES := {
	"meaning": "뜻 고르기",
	"listening": "듣고 단어 고르기",
	"cloze": "예문 빈칸 채우기",
	"reverse": "단어 고르기",
	"tone": "듣고 성조 고르기",
}
# Columns are ngang, huyền, sắc, hỏi, ngã, nặng. Column zero keeps the
# vowel's own shape (for example ă is not a and ơ is not o).
const TONE_FAMILIES := [
	"aàáảãạ", "ăằắẳẵặ", "âầấẩẫậ", "eèéẻẽẹ", "êềếểễệ", "iìíỉĩị",
	"oòóỏõọ", "ôồốổỗộ", "ơờớởỡợ", "uùúủũụ", "ưừứửữự", "yỳýỷỹỵ",
]
const COMBINING_TONES := [0, 0x0300, 0x0301, 0x0309, 0x0303, 0x0323]
const COMBINING_SHAPES := {
	0x0302: {"a": "â", "e": "ê", "o": "ô"},
	0x0306: {"a": "ă"},
	0x031b: {"o": "ơ", "u": "ư"},
}
const CHECKED_TONES := [2, 5]
const CHECKED_ENDINGS := ["p", "t", "c", "ch"]
const SYLLABLE_POSITIONS := ["첫 번째", "두 번째", "세 번째", "네 번째"]

var entries: Array[Dictionary] = []:
	set(value):
		entries = value
		_cached_tone_limit = -1
var unlocked_count := 0
var turn := 0
var stats: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _initial_seed := 0
var _last_id := ""
var _is_custom := false
var _fallback_entries: Array[Dictionary] = []
var _bundled_audio: Dictionary = {}
var _stage_focus: Dictionary = {}
var _cached_tones: Dictionary = {}
var _cached_tone_limit := -1


func _init(seed_value: int = -1) -> void:
	if seed_value < 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_initial_seed = _rng.seed
	for item: Dictionary in Course.data["entries"]:
		if _valid_entry(item):
			entries.append(item)
	if entries.size() < INITIAL_WORDS:
		push_error("Course has too few valid entries: " + Course.PATH)
	for entry in entries:
		if ResourceLoader.exists(entry.audio, "AudioStream"):
			_bundled_audio[wordbook_word_key(entry.word)] = entry.audio
		if _fallback_entries.size() < INITIAL_WORDS:
			var fallback := entry.duplicate()
			fallback.id = "builtin:" + String(entry.id)
			_fallback_entries.append(fallback)
	unlock_more(INITIAL_WORDS)


static func clean_wordbook_text(text: String) -> String:
	return " ".join(text.replace("\r", " ").replace("\n", " ").replace("\t", " ").replace("\u00A0", " ").split(" ", false))


static func wordbook_word_key(word: String) -> String:
	var clean := clean_wordbook_text(word).to_lower()
	if not Course.is_vietnamese():
		return clean
	var syllables := clean.split(" ", false)
	for index in syllables.size():
		var profile := _tone_profile(syllables[index])
		if not profile.is_empty():
			syllables[index] = _spell_tone(profile.plain, profile.carrier, profile.tone)
	return " ".join(syllables)


static func clean_wordbook_rows(rows: Array) -> Array[Dictionary]:
	var valid: Array[Dictionary] = []
	var words := {}
	for row: Variant in rows:
		if not row is Dictionary or not row.get("word") is String or not row.get("meaning") is String:
			continue
		var word := clean_wordbook_text(row.word)
		var meaning := clean_wordbook_text(row.meaning)
		var key := wordbook_word_key(word)
		if key.is_empty() or meaning.is_empty() or words.has(key):
			continue
		words[key] = true
		valid.append({"word": word, "meaning": meaning})
	return valid


static func can_play_custom_words(rows: Array) -> bool:
	var clean_rows := clean_wordbook_rows(rows)
	return clean_rows.size() == rows.size() and _has_enough_meanings(clean_rows)


static func _has_enough_meanings(rows: Array[Dictionary]) -> bool:
	var meanings := {}
	for row in rows:
		meanings[String(row.meaning).to_lower()] = true
	return meanings.size() >= MIN_CUSTOM_CHOICES


func set_custom_words(rows: Array) -> bool:
	var clean_rows := clean_wordbook_rows(rows)
	if clean_rows.size() != rows.size() or not _has_enough_meanings(clean_rows):
		return false
	var custom_entries: Array[Dictionary] = []
	for row in clean_rows:
		var key := wordbook_word_key(row.word)
		custom_entries.append({"id": "custom:" + key.sha256_text(), "word": row.word,
			"meaning": row.meaning, "audio": _bundled_audio.get(key, "")})
	_ensure_distinct_early_meanings(custom_entries)
	entries = custom_entries
	_is_custom = true
	_cached_tone_limit = -1
	stats = {}
	turn = 0
	_last_id = ""
	_rng.seed = _initial_seed
	unlocked_count = 0
	unlock_more(INITIAL_WORDS)
	return true


func set_stage_focus(ids: Array) -> void:
	var focused := {}
	for id: Variant in ids:
		if id is String or id is StringName:
			var key := String(id)
			if not key.is_empty():
				focused[key] = true
	if focused != _stage_focus:
		_stage_focus = focused
		_cached_tone_limit = -1


## Introduce a stage's cards in small batches. Experience can open a card early.
func apply_campaign_stage(stage: Dictionary, local_wave: int, waves: int) -> void:
	if _is_custom:
		set_stage_focus([])
		return
	set_stage_focus(stage["words"])
	if stage.has("unlockThrough"):
		var end := mini(entries.size(), int(stage.unlockThrough))
		var count: int = stage.words.size()
		var reached := end - count + ceili(float(count * clampi(local_wave, 1, waves)) / waves)
		unlock_more(reached - unlocked_count)


static func _ensure_distinct_early_meanings(pool: Array[Dictionary]) -> void:
	var initial_limit := mini(INITIAL_WORDS, pool.size())
	var meanings := {}
	var spare_slots: Array[int] = []
	for index in initial_limit:
		var meaning := String(pool[index].meaning).to_lower()
		if meanings.has(meaning):
			spare_slots.append(index)
		else:
			meanings[meaning] = true
	# Keep first appearances in order. Only promote later cards into redundant
	# slots if the initial hand cannot otherwise give four unambiguous choices.
	for index in range(initial_limit, pool.size()):
		if meanings.size() >= MIN_CUSTOM_CHOICES:
			break
		var meaning := String(pool[index].meaning).to_lower()
		if not meanings.has(meaning):
			var slot: int = spare_slots.pop_back()
			var displaced := pool[slot]
			pool[slot] = pool[index]
			pool[index] = displaced
			meanings[meaning] = true


func unlock_more(amount: int = 2) -> Array[Dictionary]:
	var opened: Array[Dictionary] = []
	var limit := mini(entries.size(), unlocked_count + maxi(amount, 0))
	while unlocked_count < limit:
		opened.append(entries[unlocked_count].duplicate())
		unlocked_count += 1
	return opened


func make_question(mode: String) -> Dictionary:
	var active_mode := mode if MODE_NAMES.has(mode) else "meaning"
	if active_mode == "tone":
		if Course.is_vietnamese():
			return _make_tone_question()
		active_mode = "listening"
	var fallback := _is_custom and active_mode in ["listening", "cloze"]
	var source := _fallback_entries if fallback else entries
	var limit := source.size() if fallback else unlocked_count
	if limit < 2:
		return {}
	turn += 1
	var indexes: Array[int] = []
	for index in limit:
		if active_mode != "cloze" or not String(source[index].get("cloze", "")).is_empty():
			indexes.append(index)
	if indexes.is_empty():
		return make_question("meaning")
	var target := source[_pick_target(indexes, source, not fallback)]
	var answer := _choice_text(target, active_mode)
	var options: Array[String] = [answer]
	var compare_meanings := active_mode in ["meaning", "reverse"]
	var target_meaning := String(target.meaning).to_lower()
	var same_group: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for index in limit:
		var candidate := source[index]
		if candidate.id == target.id:
			continue
		if active_mode == "reverse" and String(candidate.meaning).to_lower() == target_meaning:
			continue
		if active_mode == "cloze" and target.contrast != "" and target.contrast == candidate.contrast:
			same_group.append(candidate)
		else:
			others.append(candidate)
	_shuffle(others)
	others.append_array(same_group)
	var option_keys: Dictionary = {}
	option_keys[answer.to_lower() if compare_meanings and active_mode == "meaning" else answer] = true
	for candidate in others:
		var candidate_text := _choice_text(candidate, active_mode)
		var key := candidate_text.to_lower() if compare_meanings and active_mode == "meaning" else candidate_text
		if not option_keys.has(key):
			options.append(candidate_text)
			option_keys[key] = true
		if options.size() == 4:
			break
	_shuffle(options)

	var prompt: String
	var context := ""
	var clip := ""
	match active_mode:
		"meaning":
			prompt = ("What does ‘%s’ mean?" if Course.english_interface() else "‘%s’의 뜻은?") % target.word
		"listening":
			prompt = ("Choose the %s word you heard." if Course.english_interface() else "들은 %s 단어를 고르세요.") % Course.label()
			clip = target.audio
		"cloze":
			prompt = target.cloze
			context = target.translation
			if context.is_empty():
				context = ("Meaning: %s" if Course.english_interface() else "단어 뜻 · %s") % target.meaning
		_: # reverse
			prompt = ("How do you say ‘%s’ in %s?" if Course.english_interface() else "‘%s’를 %s로?") % [target.meaning, Course.label()]

	return _finish_question(target, active_mode, prompt, context, options, answer, clip)


func _finish_question(target: Dictionary, mode: String, prompt: String, context: String,
		options: Array[String], answer: String, clip: String) -> Dictionary:
	var progress := _stat(target.id)
	progress.issued = int(progress.issued) + 1
	progress.last_turn = turn
	_last_id = target.id
	var question := {
		"id": target.id,
		"mode": mode,
		"mode_name": _mode_name(mode),
		"prompt": prompt,
		"context": context,
		"options": options,
		"answer_index": options.find(answer),
		"audio": clip,
		"word_audio": target.audio,
		"hint": "%s · %s" % [target.word, target.meaning],
		"word": target.word,
		"meaning": target.meaning,
		"turn": turn,
	}
	if _is_custom:
		question["source"] = "builtin" if String(target.id).begins_with("builtin:") else "custom"
	return question


static func _mode_name(mode: String) -> String:
	if Course.english_interface():
		return {"meaning": "Choose the meaning", "listening": "Listen and choose", "cloze": "Fill in the blank",
			"reverse": "Choose the Korean word"}.get(mode, mode)
	return Course.label() + " 단어 고르기" if mode == "reverse" else MODE_NAMES[mode]


func voice_for_choice(question: Dictionary, index: int) -> String:
	var options: Array = question.get("options", [])
	if index < 0 or index >= options.size():
		return ""
	# In tone mode use the original recording, not an invented word or phrase
	# from a distractor. Meaning choices are Korean and also play the item.
	if question.get("mode") != "reverse" or index == int(question.get("answer_index", -1)):
		return String(question.get("word_audio", ""))
	# In the other direction the choice itself is a Vietnamese word or phrase.
	for i in unlocked_count:
		if entries[i]["word"] == options[index]:
			return String(entries[i]["audio"])
	return ""


func _make_tone_question() -> Dictionary:
	var candidates := _tone_candidates()
	if candidates.is_empty():
		return {}
	var source := _fallback_entries if _is_custom else entries
	var limit := source.size() if _is_custom else unlocked_count
	var indexes: Array[int] = []
	for index in limit:
		if candidates.has(index):
			indexes.append(index)
	turn += 1
	var index := _pick_target(indexes, source, true)
	var entry := source[index]
	var syllables: Array = candidates[index]
	var profile: Dictionary = syllables[_rng.randi_range(0, syllables.size() - 1)]
	var selected_syllable := int(profile.syllable)
	var prompt := "‘%s’의 성조는?" % profile.plain
	if int(profile.total) > 1:
		var position_name := "%d번째" % (selected_syllable + 1)
		if selected_syllable < SYLLABLE_POSITIONS.size():
			position_name = SYLLABLE_POSITIONS[selected_syllable]
		prompt = "%s 음절 ‘%s’의 성조는?" % [position_name, profile.plain]
	var options := _tone_spelling_options(entry.word, profile)
	_shuffle(options)
	return _finish_question(entry, "tone", prompt, "", options, entry.word, entry.audio)


func _tone_candidates() -> Dictionary:
	var candidates: Dictionary = {}
	var single_coverage: Dictionary = {}
	var multi_parts: Dictionary = {}
	var source := _fallback_entries if _is_custom else entries
	var limit := source.size() if _is_custom else unlocked_count
	if _cached_tone_limit == limit:
		return _cached_tones
	for index in limit:
		var word := String(source[index].word)
		if String(source[index].audio).is_empty():
			continue
		var syllables := _syllable_parts(word)
		if syllables.size() == 1:
			var profile := _target_profile(syllables, 0)
			if not profile.is_empty():
				candidates[index] = [profile]
				single_coverage[profile.tone] = true
		elif syllables.size() > 1:
			multi_parts[index] = syllables
	# Practice all eligible syllables of a current stage phrase. Outside that stage,
	# a phrase fills gaps in the tone coverage of unlocked single-syllable words.
	for index: int in multi_parts.keys():
		var focused := not _is_custom and _stage_focus.has(source[index].id)
		if not focused and single_coverage.size() == 6:
			continue
		var syllables: Array[Dictionary] = multi_parts[index]
		var profiles: Array[Dictionary] = []
		for syllable in syllables.size():
			var profile := _target_profile(syllables, syllable)
			if profile.is_empty() or (not focused and single_coverage.has(profile.tone)):
				continue
			profiles.append(profile)
		if not profiles.is_empty():
			candidates[index] = profiles
	_cached_tone_limit = limit
	_cached_tones = candidates
	return candidates


static func _syllable_parts(word: String) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var start := -1
	for index in word.length() + 1:
		if index == word.length() or word[index] in [" ", "\t", "\u00A0"]:
			if start >= 0:
				parts.append({"text": word.substr(start, index - start), "offset": start, "length": index - start})
				start = -1
		elif start < 0:
			start = index
	return parts


static func _target_profile(parts: Array[Dictionary], index: int) -> Dictionary:
	var part := parts[index]
	var profile := _tone_profile(part.text)
	if not profile.is_empty():
		profile.merge({"syllable": index, "total": parts.size(), "offset": part.offset, "length": part.length})
	return profile


static func _tone_spelling_options(word: String, profile: Dictionary) -> Array[String]:
	var options: Array[String] = []
	var valid_tones: Array = CHECKED_TONES if profile.checked else range(TONE_FAMILIES[0].length())
	for tone: int in valid_tones:
		if tone == int(profile.tone):
			options.append(word)
		else:
			var replacement := _spell_tone(profile.plain, profile.carrier, tone)
			options.append(word.left(profile.offset) + replacement + word.substr(profile.offset + profile.length))
	return options


static func _spell_tone(plain: String, carrier: int, tone: int) -> String:
	var vowel := plain[carrier]
	for family: String in TONE_FAMILIES:
		if vowel.to_lower() == family[0]:
			var marked := family[tone]
			if vowel == vowel.to_upper():
				marked = marked.to_upper()
			return plain.left(carrier) + marked + plain.substr(carrier + 1)
	return plain


static func _tone_profile(syllable: String) -> Dictionary:
	var plain := ""
	var tone := 0
	var carrier := -1
	var vowels: Array[int] = []
	var last_is_vowel := false
	for index in syllable.length():
		var letter := syllable[index]
		var codepoint := syllable.unicode_at(index)
		var lower := letter.to_lower()
		var combining := COMBINING_TONES.find(codepoint)
		if combining > 0:
			if not last_is_vowel or tone != 0:
				return {}
			tone = combining
			carrier = plain.length() - 1
			continue
		if COMBINING_SHAPES.has(codepoint):
			if not last_is_vowel:
				return {}
			var previous := plain.right(1)
			var forms: Dictionary = COMBINING_SHAPES[codepoint]
			var shaped: String = forms.get(previous.to_lower(), "")
			if shaped.is_empty():
				return {}
			plain = plain.left(-1) + (shaped.to_upper() if previous == previous.to_upper() else shaped)
			continue
		last_is_vowel = false
		for family: String in TONE_FAMILIES:
			var found := family.find(lower)
			if found < 0:
				continue
			if found > 0:
				if tone != 0:
					return {}
				tone = found
				carrier = plain.length()
			var vowel := family[0]
			vowels.append(plain.length())
			plain += vowel.to_upper() if letter == letter.to_upper() else vowel
			last_is_vowel = true
			break
		if not last_is_vowel:
			if (lower < "a" or lower > "z") and lower != "đ":
				return {}
			plain += letter
	if vowels.is_empty():
		return {}
	var normalized := plain.to_lower()
	var checked := false
	for ending: String in CHECKED_ENDINGS:
		if normalized.ends_with(ending):
			checked = true
			break
	if checked and tone not in CHECKED_TONES:
		return {}
	if carrier < 0:
		carrier = _unmarked_carrier(normalized, vowels)
	return {"plain": plain, "tone": tone, "carrier": carrier, "checked": checked}


static func _unmarked_carrier(syllable: String, vowels: Array[int]) -> int:
	var start := 0
	# In qu and gi the first vowel-like letter belongs to the onset when
	# there is another vowel. The i in gì, gìn, etc. carries the tone itself.
	if vowels.size() > 1 and (syllable.begins_with("qu") or syllable.begins_with("gi")):
		start = 1
	# The main vowel convention of Vietnam's education ministry (Decision
	# 1989/QĐ-BGDĐT, art. 8): iê/yê/uô/ươ carry the tone on the second
	# letter, while ia/ua/ưa carry it on the first. ôi/ơi/êu also keep it
	# on the main vowel; a leading glide does not move it (oa/oe/uy).
	for index in range(start, vowels.size()):
		if syllable[vowels[index]] in ["ă", "â", "ê", "ô", "ơ"]:
			return vowels[index]
	if vowels.size() - start > 2:
		return vowels[start + 1]
	if vowels.size() - start == 2 and syllable.substr(vowels[start], 2) in ["oa", "oe", "uy"]:
		return vowels[start + 1]
	return vowels[start]


func record(question: Dictionary, correct: bool) -> void:
	if not stats.has(question.get("id", "")):
		return
	var progress: Dictionary = stats[question.id]
	var answered_turn := int(question.get("turn", -1))
	# Ignore duplicate callbacks from two input events on the same quiz answer.
	if answered_turn != int(progress.last_turn) or answered_turn <= int(progress.answered_turn):
		return
	progress.answered_turn = answered_turn
	var focused_mode := String(question.get("mode", "meaning"))
	var mode_stats: Dictionary = progress.modes
	var mode: Dictionary = mode_stats.get(focused_mode, {"tries": 0, "correct": 0})
	mode.tries = int(mode.tries) + 1
	if correct:
		mode.correct = int(mode.correct) + 1
		progress.streak = int(progress.streak) + 1
		progress.due = turn + mini(12, 4 + int(progress.streak) * 2)
	else:
		progress.streak = 0
		progress.due = turn + 2
	mode_stats[focused_mode] = mode


func _pick_target(indexes: Array[int], source: Array[Dictionary], use_focus: bool = false) -> int:
	var selected := indexes[0]
	var best := -INF
	# On the third turn let normal spaced practice choose freely. The two
	# boosted turns still respect unlocked/eligible cards and no-repeat logic.
	var boost_focus := use_focus and not _is_custom and not _stage_focus.is_empty() and turn % 3 != 0
	for index in indexes:
		var entry := source[index]
		if entry.id == _last_id and indexes.size() > 1:
			continue
		var progress: Dictionary = stats.get(entry.id, {})
		var priority: float
		if progress.is_empty() or int(progress.issued) == 0:
			# Once at least two words are in play, fresh material gets about one
			# opening in three. Other slots are available for spaced retrieval.
			priority = 52.0 if turn <= 2 or turn % 3 == 1 else -36.0
			priority -= minf(float(index) * 0.05, 1.5)
		else:
			priority = minf(float(turn - int(progress.last_turn)), 24.0)
			if int(progress.due) <= turn:
				priority += 12.0
				if int(progress.streak) == 0:
					priority += 20.0
		if boost_focus and _stage_focus.has(entry.id):
			priority += STAGE_FOCUS_BONUS
		priority += _rng.randf_range(0.0, 0.3)
		if priority > best:
			selected = index
			best = priority
	return selected


func _stat(id: String) -> Dictionary:
	if not stats.has(id):
		stats[id] = {"issued": 0, "last_turn": 0, "answered_turn": 0, "streak": 0, "due": 0, "modes": {}}
	return stats[id]


func _choice_text(entry: Dictionary, mode: String) -> String:
	return entry.meaning if mode == "meaning" else entry.word


func _shuffle(items: Array) -> void:
	for index in range(items.size() - 1, 0, -1):
		var other := _rng.randi_range(0, index)
		var temp: Variant = items[index]
		items[index] = items[other]
		items[other] = temp


func _valid_entry(item: Dictionary) -> bool:
	for key in ["id", "word", "meaning", "audio"]:
		if not (item.get(key) is String) or String(item[key]).is_empty():
			return false
	return (item.get("contrast") is String and item.get("translation") is String and item.get("cloze") is String
		and (String(item.cloze).is_empty() or String(item.cloze).count("_____") == 1))
