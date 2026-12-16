class_name DefenseQuizBank
extends RefCounted

const Course = preload("res://game/course.gd")
const INITIAL_WORDS := 8
const MAX_LEVEL := 930
const CORRECT_PER_WORD := 6
const RECENT_LEVELS := 3
const GROWTH := {"recent": 7, "missed": 6, "oldest": 4, "random": 3}
const REVIEW := {"missed": 8, "oldest": 8, "random": 4}
const MIN_CUSTOM_CHOICES := 4
const MODE_NAMES := {
	"meaning": "뜻 고르기",
	"listening": "듣고 단어 고르기",
	"tone": "성조 고르기",
	"cloze": "예문 빈칸 채우기",
	"reverse": "단어 고르기",
}
const LEGACY_MODE := "listening"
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

static var _vietnamese_pairs := _composition_pairs()

var entries: Array[Dictionary] = []
var unlocked_count := 0
var practice_correct := 0
var turn := 0
var stats: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _initial_seed := 0
var _last_id := ""
var _supply_order: Array[String] = []
var _is_custom := false
var _fallback_entries: Array[Dictionary] = []
var _bundled_audio: Dictionary = {}
var _bundled_examples: Dictionary = {}
var _deck_key := ""
var _aliases: Dictionary = {}
var _tone_profiles: Dictionary = {}
var _categories: Array[String] = []
var _category := ""
var _previous_mode := ""
var listening_enabled := true:
	set(value):
		if listening_enabled != value and not Course.is_vietnamese():
			_supply_order.clear()
		listening_enabled = value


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
		var key := wordbook_word_key(entry.word)
		if ResourceLoader.exists(entry.audio, "AudioStream"):
			_bundled_audio[key] = entry.audio
		_bundled_examples[key] = {"example": entry.get("example", ""), "translation": entry.get("translation", "")}
		if _fallback_entries.size() < INITIAL_WORDS:
			var fallback := entry.duplicate()
			fallback.id = "builtin:" + String(entry.id)
			_fallback_entries.append(fallback)
	_deck_key = Course.data.language
	unlock_more(INITIAL_WORDS)


static func clean_wordbook_text(text: String) -> String:
	return " ".join(text.replace("\r", " ").replace("\n", " ").replace("\t", " ").replace("\u00A0", " ").split(" ", false))


## Custom card IDs and audio lookups must match accented vowels typed using
## either precomposed letters or combining marks, including dot-before-breve.
static func _composition_pairs() -> Dictionary:
	var pairs := {}
	var vowels := {}
	for family: String in TONE_FAMILIES:
		vowels[family[0]] = family
		for i in range(1, COMBINING_TONES.size()):
			pairs[family[0] + String.chr(COMBINING_TONES[i])] = family[i]
	for mark: int in COMBINING_SHAPES:
		for base: String in COMBINING_SHAPES[mark]:
			var shaped: String = COMBINING_SHAPES[mark][base]
			for i in vowels[base].length():
				pairs[vowels[base][i] + String.chr(mark)] = vowels[shaped][i]
	return pairs


static func wordbook_word_key(word: String) -> String:
	var clean := clean_wordbook_text(word).to_lower()
	if not Course.is_vietnamese():
		return clean
	var result := ""
	for letter: String in clean:
		var code := letter.unicode_at(0)
		if not result.is_empty() and code >= 0x0300 and code <= 0x036f:
			var pair := result.right(1) + letter
			if _vietnamese_pairs.has(pair):
				result = result.left(-1) + _vietnamese_pairs[pair]
				continue
		result += letter
	return result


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
		var entry := {"id": "custom:" + key.sha256_text(), "word": row.word,
			"meaning": row.meaning, "audio": _bundled_audio.get(key, "")}
		entry.merge(_bundled_examples.get(key, {}))
		custom_entries.append(entry)
	_ensure_distinct_early_meanings(custom_entries)
	entries = custom_entries
	_is_custom = true
	_deck_key = JSON.stringify(clean_rows).sha256_text()
	# The same term can be a custom card and an audio fallback with a different ID.
	_aliases.clear()
	for builtin in _fallback_entries:
		var alias := "custom:" + wordbook_word_key(builtin.word).sha256_text()
		_aliases[builtin.id] = alias
		_aliases[alias] = builtin.id
	stats = {}
	turn = 0
	practice_correct = 0
	_last_id = ""
	_supply_order.clear()
	_previous_mode = ""
	_categories.clear()
	_rng.seed = _initial_seed
	unlocked_count = 0
	unlock_more(INITIAL_WORDS)
	return true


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


func words_for_level(level: int) -> int:
	var initial := mini(INITIAL_WORDS, entries.size())
	var gained := clampi(level, 1, MAX_LEVEL) - 1
	@warning_ignore("integer_division")
	var count := initial + (entries.size() - initial) * gained / (MAX_LEVEL - 1)
	# Preserve single-card advancement for small personal books.
	return mini(entries.size(), maxi(count, initial + gained)) if _is_custom else count


func unlock_level(level: int) -> Array[Dictionary]:
	return unlock_more(words_for_level(level) - unlocked_count)


func uses_practice_pacing() -> bool:
	return Course.is_vietnamese() and not _is_custom


## A completed practice block earns one card at the next level-up. At the
## level cap the caller can keep checking this after each correct answer.
func unlock_practiced(level: int) -> Array[Dictionary]:
	if not uses_practice_pacing():
		return unlock_level(level)
	if practice_correct < CORRECT_PER_WORD or unlocked_count >= words_for_level(level):
		return []
	return unlock_more(1)


func unlock_more(amount: int) -> Array[Dictionary]:
	var opened: Array[Dictionary] = []
	var limit := mini(entries.size(), unlocked_count + maxi(amount, 0))
	if limit > unlocked_count:
		practice_correct = 0
	if limit == entries.size() and unlocked_count < limit:
		_categories.clear() # Change to the review mix immediately.
	while unlocked_count < limit:
		opened.append(entries[unlocked_count].duplicate())
		unlocked_count += 1
	return opened


## A restored, still-open question occupies a slot in the new mode bag
## when the player changed the listening preference in the main menu.
func resume_mode(mode: String) -> void:
	_supply_order = Course.supply_modes(listening_enabled)
	if mode not in _supply_order:
		_supply_order.clear()
		_previous_mode = ""
		return
	_supply_order.erase(mode)
	_shuffle(_supply_order)
	_previous_mode = mode


## One shuffled mode bag across all weapons, independent of the practice mix.
func make_supply_question() -> Dictionary:
	if _supply_order.is_empty():
		_supply_order = Course.supply_modes(listening_enabled)
		_shuffle(_supply_order)
		if _supply_order[-1] == _previous_mode:
			var other := _rng.randi_range(0, _supply_order.size() - 2)
			_supply_order[-1] = _supply_order[other]
			_supply_order[other] = _previous_mode
	_previous_mode = _supply_order.pop_back()
	return make_question(_previous_mode)


func make_question(mode: String) -> Dictionary:
	var active_mode := mode if MODE_NAMES.has(mode) else "meaning"
	if active_mode in ["tone", "listening"]:
		if Course.is_vietnamese():
			return _make_tone_question()
		active_mode = "listening"
	var fallback := _is_custom and active_mode in ["listening", "cloze"]
	var source := _fallback_entries if fallback else entries
	var limit := source.size() if fallback else unlocked_count
	if limit < 2:
		return {}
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
	turn += 1
	var progress := _stat(target.id)
	progress.issued = int(progress.issued) + 1
	progress.last_turn = turn
	_last_id = target.id
	var question := {
		"id": target.id,
		"category": _category,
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
	# Reinforce the intended answer even when the selected spelling was wrong.
	return String(question.get("word_audio", ""))


## Remove marks from the entire phrase, retaining vowel shapes, letter case
## and separators. The original recording is available on demand and after grading.
static func tone_prompt(word: String, meaning: String) -> String:
	var plain := word
	var parts := _syllable_parts(word)
	for index in range(parts.size() - 1, -1, -1):
		var part := parts[index]
		var profile := _tone_profile(part.text)
		if not profile.is_empty():
			plain = plain.left(part.offset) + profile.plain + plain.substr(part.offset + part.length)
	return "%s  ·  %s   올바른 성조를 고르세요." % [plain, meaning]


func _make_tone_question() -> Dictionary:
	var source := _fallback_entries if _is_custom else entries
	var limit := source.size() if _is_custom else unlocked_count
	var indexes: Array[int] = []
	for index in limit:
		var word: String = source[index].word
		if not _tone_profiles.has(word):
			var parts := _syllable_parts(word)
			var profiles: Array[Dictionary] = []
			for i in parts.size():
				var profile := _target_profile(parts, i)
				if not profile.is_empty():
					profiles.append(profile)
			_tone_profiles[word] = profiles
		if not _tone_profiles[word].is_empty():
			indexes.append(index)
	if indexes.is_empty():
		return {}
	var entry := source[_pick_target(indexes, source, not _is_custom)]
	var syllables: Array = _tone_profiles[entry.word]
	var profile: Dictionary = syllables[_rng.randi_range(0, syllables.size() - 1)]
	var distractors := _tone_spelling_options(entry.word, profile)
	distractors.erase(entry.word)
	_shuffle(distractors)
	var options: Array[String] = [entry.word]
	options.append_array(distractors.slice(0, 3))
	_shuffle(options)
	return _finish_question(entry, "tone", tone_prompt(entry.word, entry.meaning), "", options, entry.word, "")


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


## Reading the unlocked vocabulary never issues a question or changes practice state.
func unlocked_entries_matching(query: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var filter := clean_wordbook_text(query).to_lower()
	# Entries unlock in deck order. Reverse only the review list.
	for i in range(mini(unlocked_count, entries.size()) - 1, -1, -1):
		var entry := entries[i]
		if filter.is_empty() or String(entry.word).to_lower().contains(filter) or String(entry.meaning).to_lower().contains(filter):
			result.append(entry.duplicate())
	return result


func word_accuracy(id: String) -> Dictionary:
	var modes: Dictionary = stats.get(id, {}).get("modes", {})
	var tries := 0
	var correct := 0
	for mode: Dictionary in modes.values():
		tries += int(mode.get("tries", 0))
		correct += int(mode.get("correct", 0))
	return {"correct": correct, "tries": tries, "percent": roundi(100.0 * correct / tries) if tries > 0 else 0}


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
		if uses_practice_pacing() and unlocked_count < entries.size():
			practice_correct = mini(CORRECT_PER_WORD, practice_correct + 1)
	else:
		progress.streak = 0
	mode_stats[focused_mode] = mode


func _recent_start() -> int:
	# Three levels of new vocabulary, scaled to the size of this course.
	var per_level := maxi(1, ceili(float(entries.size() - INITIAL_WORDS) / (MAX_LEVEL - 1)))
	return maxi(INITIAL_WORDS, unlocked_count - RECENT_LEVELS * per_level)


func _mix() -> Dictionary:
	return REVIEW if unlocked_count == entries.size() else GROWTH


func _pick_target(indexes: Array[int], source: Array[Dictionary], active: bool) -> int:
	if _categories.is_empty():
		var mix := _mix()
		for category: String in mix:
			for _i in int(mix[category]):
				_categories.append(category)
		_shuffle(_categories)
	_category = _categories.pop_back()
	var alias: String = _aliases.get(_last_id, "")
	var pool: Array[int] = []
	for index in indexes:
		var id: String = source[index].id
		if id != _last_id and id != alias:
			pool.append(index)
	if pool.is_empty(): # Only possible for a single eligible entry.
		return indexes[0]
	var target := _target_in_category(pool, source, active)
	if target == -1:
		# An empty recent or mistake pool must not interrupt a reload or repeat
		# the previous card. Use one of the always-available review categories.
		_category = "oldest" if _rng.randf() < 0.6 else "random"
		target = _target_in_category(pool, source, active)
	return target


func _target_in_category(pool: Array[int], source: Array[Dictionary], active: bool) -> int:
	if _category == "random":
		return pool[_rng.randi_range(0, pool.size() - 1)]
	var recent_start := _recent_start()
	var best := -INF
	var tied: Array[int] = []
	for index in pool:
		var id: String = source[index].id
		var progress: Dictionary = stats.get(id, {})
		var score := -float(progress.get("last_turn", 0))
		match _category:
			"recent":
				if not active or index < recent_start:
					continue
				# Introduce untested cards first, then rotate the least-seen ones.
				score -= int(progress.get("issued", 0)) * (turn + 1)
			"missed":
				if progress.is_empty() or int(progress.streak) >= 3:
					continue
				var result := word_accuracy(id)
				var errors := int(result.tries) - int(result.correct)
				if errors == 0:
					continue
				score = float(errors) / (int(result.tries) + 1) / (1 + int(progress.streak))
		if score > best:
			best = score
			tied.clear()
		if score == best:
			tied.append(index)
	return -1 if tied.is_empty() else tied[_rng.randi_range(0, tied.size() - 1)]


func _stat(id: String) -> Dictionary:
	if not stats.has(id):
		stats[id] = {"issued": 0, "last_turn": 0, "answered_turn": 0, "streak": 0, "modes": {}}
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


func accuracy() -> float:
	var tries := 0
	var correct := 0
	for id: String in stats:
		var result := word_accuracy(id)
		tries += int(result.tries)
		correct += int(result.correct)
	return 100.0 * correct / tries if tries > 0 else 0.0


func quiz_state() -> Dictionary:
	return {
		"deck": _deck_key, "unlocked_count": unlocked_count, "turn": turn,
		"practice_correct": practice_correct,
		"stats": stats.duplicate(true), "rng_state": str(_rng.state), "last_id": _last_id,
		"listening_enabled": listening_enabled, "supply_order": _supply_order.duplicate(),
		"previous_mode": _previous_mode, "categories": _categories.duplicate(),
	}


static func _count(value: Variant, limit := 2147483647) -> bool:
	return (value is int or value is float) and value >= 0 and value <= limit and value == int(value)


static func _valid_progress(progress: Variant, total: int) -> bool:
	if not progress is Dictionary or not progress.get("modes") is Dictionary:
		return false
	for key in ["issued", "answered_turn", "last_turn", "streak"]:
		if not _count(progress.get(key), total):
			return false
	if progress.issued < 1 or progress.issued > progress.last_turn or progress.answered_turn > progress.last_turn:
		return false
	var tries := 0
	var correct := 0
	for mode: Variant in progress.modes:
		if not MODE_NAMES.has(mode):
			return false
		var result: Variant = progress.modes[mode]
		if not result is Dictionary or not _count(result.get("tries"), int(progress.issued)) or not _count(result.get("correct"), int(result.tries)):
			return false
		tries += int(result.tries)
		correct += int(result.correct)
	return tries <= progress.issued and progress.streak <= correct and (tries == 0) == (progress.answered_turn == 0)


## Earlier Vietnamese saves can contain listening prompts or queued listening slots.
## Leave historical answers in stats so prior accuracy and streaks survive.
static func migrate_legacy_modes(state: Dictionary) -> bool:
	if not Course.is_vietnamese():
		return false
	var changed := false
	if state.get("previous_mode") == LEGACY_MODE:
		state.previous_mode = ""
		changed = true
	if state.get("supply_order") is Array and LEGACY_MODE in state.supply_order:
		var order: Array = state.supply_order.duplicate()
		order.erase(LEGACY_MODE)
		state.supply_order = order
		changed = true
	return changed


## Validate the entire snapshot before committing any part. A separate save-file
## check ties the unlocked count to the battle level.
func restore_quiz(state: Dictionary) -> bool:
	if state.get("deck") != _deck_key or not _count(state.get("turn")) or not _count(state.get("unlocked_count"), entries.size()):
		return false
	if state.unlocked_count < mini(INITIAL_WORDS, entries.size()) or not state.get("stats") is Dictionary:
		return false
	var practice: Variant = state.get("practice_correct", 0)
	if not _count(practice, CORRECT_PER_WORD) or (practice > 0 and (not uses_practice_pacing() or state.unlocked_count == entries.size())):
		return false
	var rng_state: Variant = state.get("rng_state")
	if not rng_state is String or not rng_state.is_valid_int() or str(rng_state.to_int()) != rng_state:
		return false
	if not state.get("listening_enabled") is bool or not state.get("supply_order") is Array or not state.get("categories") is Array:
		return false
	state = state.duplicate()
	migrate_legacy_modes(state)
	var modes := Course.supply_modes(state.listening_enabled)
	if state.get("previous_mode") != "" and state.get("previous_mode") not in Course.supply_modes():
		return false
	for mode: Variant in state.supply_order:
		if mode not in modes:
			return false
		modes.erase(mode)
	var mix := REVIEW if state.unlocked_count == entries.size() else GROWTH
	if state.categories.size() >= 20:
		return false
	for category: Variant in state.categories:
		if not mix.has(category) or state.categories.count(category) > int(mix[category]):
			return false
	var eligible := {}
	for index in int(state.unlocked_count):
		eligible[entries[index].id] = true
	if _is_custom:
		for entry in _fallback_entries:
			eligible[entry.id] = true
	var total := 0
	var last := ""
	for id: Variant in state.stats:
		var progress: Variant = state.stats[id]
		if not eligible.has(id) or not _valid_progress(progress, int(state.turn)):
			return false
		total += int(progress.issued)
		if progress.last_turn == state.turn:
			if not last.is_empty():
				return false
			last = id
	if total != state.turn or last != state.get("last_id") or (total > 0 and last.is_empty()):
		return false
	unlocked_count = int(state.unlocked_count)
	practice_correct = int(practice)
	turn = int(state.turn)
	stats = state.stats.duplicate(true)
	_last_id = last
	_rng.state = rng_state.to_int()
	listening_enabled = state.listening_enabled
	_supply_order.assign(state.supply_order)
	_previous_mode = state.previous_mode
	_categories.assign(state.categories)
	return true
