extends SceneTree

const Lesson = preload("res://game/lesson.gd")
var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	var lesson := Lesson.new()
	lesson.start(1)
	var korean := load("res://content/fonts/ko.ttf") as Font
	var target_font := load(Lesson.Edition.font_path) as Font
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/course.json"))
	_check(course.entries.size() == (1005 if Lesson.Edition.language == "zh" else 150), "course vocabulary")
	for entry in course.entries:
		var id: String = entry.id
		_check(lesson.word(id) == entry.word and not lesson.ko(id).is_empty(), id + " translation")
		_check(lesson.audio_path(id) == "res://content/audio/%s.mp3" % id, id + " recording path")
		if Lesson.Edition.japanese:
			_check(lesson.spelling(id) == entry.kanji, id + " Japanese spelling")
			for letter in entry.kanji:
				_check(target_font.has_char(letter.unicode_at(0)), "missing spelling glyph " + letter)
		var clip := load(lesson.audio_path(id)) as AudioStream
		_check(clip != null and clip.get_length() > 0, id + " recording decodes")

	if Lesson.Edition.language == "zh":
		for expected in [[15, "zh-228", "春天", "chūntiān", "봄"], [28, "zh-258", "地图", "dìtú", "지도"], [30, "zh-950", "气球", "qìqiú", "풍선"]]:
			lesson.start(expected[0])
			var target_id: String = expected[1]
			_check(target_id in lesson.new_words(), target_id + " lesson slot")
			_check([lesson.word(target_id), lesson.reading(target_id), lesson.ko(target_id)] == expected.slice(2), target_id + " card")
			_check(load(lesson.image_path(target_id)) is Texture2D, target_id + " artwork")

	var learned := {}
	var questions := 0
	for stage in range(1, 31):
		lesson.start(stage)
		var attempts := {}
		var introduced := 0
		var total := 5 if stage == 1 else 10
		var ko_labels := {}
		var readings := {}
		for word in lesson.stage_words():
			_check(not ko_labels.has(lesson.ko(word)) and not readings.has(lesson.reading(word)), "ambiguous answer")
			ko_labels[lesson.ko(word)] = true
			readings[lesson.reading(word)] = true
		for word in lesson.new_words():
			_check(not learned.has(word), "new word was introduced before")
		for word in lesson.stage_words().slice(5):
			_check(learned.has(word), "review of unseen word")
		if stage > 2:
			var last := Lesson.introduced_at(stage-1)
			var prior := lesson.stage_words().filter(func(id): return last.has(id))
			_check(prior.size() == 2, "two from previous stage")
		_check(lesson.total == total and lesson.stage == stage, "stage size")
		if stage == 1:
			var first := ["물", "달걀", "빵", "생선", "밥"] if Lesson.Edition.japanese else ["사과", "우유", "달걀", "물", "차"]
			_check(lesson.active.map(lesson.ko) == first, "first five")
		for index in total * 4:
			var id := lesson.current_id()
			var step: int = attempts.get(id, 0)
			_check(lesson.active.size() == mini(5, total - lesson.done), "active slots")
			_check(lesson.active.has(id) and lesson.progress.get(id) == step, id + " progress")
			if not learned.has(id):
				introduced += 1
				learned[id] = true
			var target := lesson.word(id)
			var ko := lesson.ko(id)
			for letter in target:
				_check(target_font.has_char(letter.unicode_at(0)), "missing target glyph " + letter)
			for letter in ko:
				_check(korean.has_char(letter.unicode_at(0)), "missing Korean glyph " + letter)
			_check(lesson.prompt() == [ko, target, ko, ""][step], id + " prompt")
			_check(lesson.answer() == [target, ko, target, target][step], id + " answer")
			var preview := lesson.next_prompt()
			var slot := lesson.active.find(id)
			var previous_done := lesson.done
			attempts[id] = step + 1
			lesson.advance()
			questions += 1
			_check(preview == lesson.prompt(), id + " next preview")
			_check(lesson.done == previous_done + int(step == 3), "complete only after listening")
			if step == 3:
				_check(not lesson.active.has(id) and not lesson.progress.has(id), "completed word removed")
				if previous_done < total - 5:
					_check(lesson.progress[lesson.active[slot]] == 0, "fresh target fills vacated slot")
		_check(introduced == 5, "new and review words")
		_check(attempts.size() == total and lesson.finished(), "stage completion")
		lesson.advance()
		_check(lesson.done == total and lesson.next_prompt() == "—", "final question")
	_check(learned.size() == 150 and questions == 1180, "complete campaign")
	for level in range(1,11):
		lesson.start(level,true)
		if Lesson.Edition.japanese:
			_check(not lesson.legacy and lesson.total == (5 if level == 1 else 10), "no legacy stages")
		else:
			_check(lesson.total == [5,6,7,8,8,9,9,10,10,10][level-1], "legacy stage")
		for i in lesson.total*4:
			lesson.advance()
		_check(lesson.finished(), "legacy can finish")
	lesson.start(1)
	lesson.advance()
	lesson.start(1)
	_check(lesson.prompt() == ("물" if Lesson.Edition.japanese else "사과") and lesson.progress[lesson.current_id()] == 0, "retry resets")
	if failures == 0:
		print("Lesson: %d recordings, %d unique targets, %d quizzes in 30 stages verified." % [
			course.entries.size(), learned.size(), questions])
	quit(1 if failures else 0)
