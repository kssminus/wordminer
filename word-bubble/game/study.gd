extends RefCounted
## Owns a separate course cursor. Looking through words cannot advance or
## replace a saved round, even when studying a different stage.
const Lesson = preload("res://game/lesson.gd")
const LEAVING := 0.28

var game
var lesson := Lesson.new()
var words: Array[String] = []
var fresh: Array[String] = []
var pictures := {}
var origin := ""
var page := ""
var index := 0
var elapsed := 0.0
var leaving := 0.0
var include_review := false
var questions: Array[String] = []
var choices: Array[String] = []
var selected := ""
var response_time := 0.0
var speaking := ""
var pulse := 0.0
var reviewing := false
var collection := false
var reviewed_count := 0
var retry_words := {}
var phonics_origin := ""
var phonics_id := ""
var part := 0


func open(stage: int, source: String, overview := false) -> void:
	if not game.access.allows(stage):
		game.show_shop()
		return
	collection = false
	origin = source
	reviewing = source in ["win","pause"] and overview
	lesson.start(stage, overview and game.lesson.legacy)
	words = lesson.stage_words()
	fresh = lesson.new_words()
	_load_pictures()
	include_review = false
	game.navigate("study")
	if overview:
		show_page("overview")
	elif stage <= game.record.introduced:
		show_page("choice")
	else:
		show_page("meet")


func _load_pictures() -> void:
	pictures.clear()
	for id in words:
		pictures[id] = load(lesson.image_path(id))


func collect() -> void:
	origin = "home"
	collection = true
	reviewing = true
	include_review = true
	var level: int = game.accessible_stage(game.record.introduced)
	lesson.start(level)
	words = game.record.review_set(level)
	reviewed_count = game.record.review_count(level)
	fresh.clear()
	_load_pictures()
	game.navigate("study")
	show_page("overview")


func show_page(to: String) -> void:
	game.sound.stop_voice()
	page = to
	index = 0
	elapsed = 0
	leaving = 0
	pulse = 0
	selected = ""
	speaking = ""
	if page == "meet":
		pronounce(fresh[index])
	elif page == "practice":
		retry_words.clear()
		questions = words.duplicate() if include_review else fresh.duplicate()
		questions.shuffle()
		prepare_choices()


func pronounce(id: String) -> void:
	speaking = id
	pulse = 0.45
	game.sound.speak(lesson.audio_path(id))


func phonics(id: String) -> void:
	if not Lesson.Edition.has_reading_help or not words.has(id) or page not in ["meet", "overview"]:
		return
	# Preserve the introduction cursor and practice scope while exploring sounds.
	phonics_origin = page
	phonics_id = id
	part = 0
	page = "phonics"
	pronounce(id)


func _example() -> void:
	var sample := lesson.sound_for(phonics_id,part)
	if sample.example.is_empty():
		game.sound.stop_voice()
		return
	game.sound.speak(sample.audio)


func _read_action(key: String) -> void:
	match key:
		"repeat", "replay": pronounce(phonics_id)
		"slow": game.sound.speak(lesson.slow_path(phonics_id))
		"example": _example()
		_:
			if key.begins_with("piece_"):
				part = key.trim_prefix("piece_").to_int()
				_example()


func prepare_choices() -> void:
	var other := words.duplicate()
	other.erase(questions[index])
	other.shuffle()
	choices = [questions[index], other[0], other[1]]
	choices.shuffle()
	selected = ""
	elapsed = 0


func correct() -> bool:
	return page == "practice" and selected == questions[index]


func tick(dt: float) -> void:
	elapsed += dt
	pulse = maxf(0, pulse - dt)
	if leaving > 0:
		leaving = maxf(0, leaving - dt)
		if leaving == 0:
			index += 1
			if index == fresh.size():
				if game.record.introduced < lesson.stage:
					game.record.introduced = lesson.stage
					game.record.write()
				show_page("overview")
			else:
				elapsed = 0
				pronounce(fresh[index])
	elif page == "practice" and not selected.is_empty():
		response_time += dt
		if correct():
			# Wait for the whole recording, even when clips have different lengths.
			if response_time >= .65 and not game.sound.is_speaking():
				index += 1
				if index == questions.size():
					if collection:
						for id in questions:
							game.record.reviewed[id] = true
							if not retry_words.has(id):
								game.record.missed.erase(id)
						reviewed_count = game.record.review_count(lesson.stage)
						game.record.write()
					show_page("ready")
					game.sound.play("complete")
				else:
					prepare_choices()
		elif response_time > 1.4:
			selected = ""


func back() -> void:
	match page:
		"phonics":
			page = phonics_origin
			phonics_id = ""
			speaking = ""
			pulse = 0
			game.sound.stop_voice()
		"practice", "ready": show_page("overview")
		_: game.navigate(origin)


func play_stage() -> void:
	if not game.record.resume.is_empty():
		if game.record.resume.stage != lesson.stage:
			game.navigate("replace")
			return
		game.start(lesson.stage, true)
	else:
		game.start(lesson.stage)


func action(key: String) -> void:
	if key in ["back","close_phonics"]:
		back()
		return
	if leaving > 0:
		return
	if page == "phonics":
		_read_action(key)
		return
	match key:
		"another": collect()
		"review": show_page("overview")
		"introduce": show_page("meet")
		"repeat", "replay": pronounce(fresh[index])
		"slow": game.sound.speak(lesson.slow_path(fresh[index]))
		"phonics": phonics(fresh[index])
		"previous":
			if index == 0:
				return
			index -= 1
			elapsed = 0
			pronounce(fresh[index])
		"forward": leaving = LEAVING
		"scope": include_review = not include_review
		"train": show_page("practice")
		"begin": play_stage()
		"finish_review": game.navigate(origin)
		_:
			if key.begins_with("phonics_"):
				phonics(key.trim_prefix("phonics_"))
			elif key.begins_with("hear_"):
				pronounce(key.trim_prefix("hear_"))
			elif key.begins_with("pick_") and not correct():
				selected = key.trim_prefix("pick_")
				response_time = 0
				pronounce(selected)
				if correct():
					game.sound.play("pop")
				else:
					var target: String = questions[index]
					retry_words[target] = true
					if not game.record.missed.has(target):
						game.record.missed[target] = true
						game.record.write()
