extends SceneTree
## Exercise the real touch targets and voices. Never save to the player's path.
const Main = preload("res://game/main.gd")
var game := Main.new()
var errors := 0
var parts := 0
var samples := {}
var words := {}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)


func tap(key: String) -> void:
	await process_frame
	await process_frame
	var controls := game.hud.buttons
	if not controls.has(key):
		check(false, "missing " + key)
		return
	var point: Vector2 = controls[key].get_center()
	check(game.hud.action_at(point) == key, "overlap " + key)
	game.tap(point)


func voice(path: String) -> void:
	var player := game.sound._voice
	check(player.playing and player.stream.resource_path == path, path)


func run() -> void:
	game.record.path = "user://phonics-%d.cfg" % OS.get_process_id()
	game.record.muted = true
	root.add_child(game)
	var study := game.study
	var lesson := study.lesson
	if not Main.Lesson.Edition.has_reading_help:
		study.open(1,"home")
		await process_frame
		await process_frame
		check(not game.hud.buttons.has("phonics") and not game.hud.buttons.has("slow"),"Chinese unchanged")
		check(lesson.word("zh-100") == "苹果" and lesson.reading("zh-100") == "píngguǒ","Chinese reading")
	else:
		for level in range(1,31):
			study.open(level,"home")
			for i in 5:
				study.index = i
				var id: String = study.fresh[i]
				var word := lesson.word(id)
				var reading := lesson.reading(id)
				var chunks := reading.replace(" ","·").split("·")
				check(reading.replace("·","") == word and not words.has(word),word)
				words[word] = true
				check(not lesson.reading_tip(id).is_empty(),word)
				await tap("slow")
				voice(lesson.slow_path(id))
				var normal := load(lesson.audio_path(id)) as AudioStream
				check(game.sound._voice.stream.get_length() > normal.get_length(),"slow " + word)
				await tap("phonics")
				check(study.page == "phonics" and study.phonics_id == id,word)
				for j in chunks.size():
					var sound := lesson.sound_for(id,j)
					await tap("piece_%d" % j)
					check(study.part == j and not sound.guide.is_empty(),word)
					parts += 1
					if sound.example.is_empty():
						check(not game.sound.is_speaking(),"silent " + word)
					else:
						voice(sound.audio)
						check(sound.start >= 0 and sound.length > 0 and sound.start + sound.length <= sound.example.length(),word)
						samples[sound.audio] = true
						await tap("example")
						voice(sound.audio)
				await tap("replay")
				voice(lesson.audio_path(id))
				await tap("close_phonics")
				check(study.page == "meet" and study.index == i and not game.sound.is_speaking(),"return " + word)
			study.show_page("overview")
			study.include_review = true
			var last: String = study.words.back()
			await tap("phonics_"+last)
			check(study.phonics_id == last, "overview")
			game.back()
			check(study.page == "overview" and study.include_review, "scope")
		if Main.Lesson.Edition.japanese:
			check(words.size()==150 and parts==433 and samples.size()==116,"complete Japanese course")
			check(lesson.reading("ja-102")=="ぎゅ·う·にゅ·う","contracted vowels")
			check(lesson.sound_for("ja-001",4).audio.ends_with("/wa.mp3"),"greeting particle")
			for pair in [["ja-181",1],["ja-098",1],["ja-076",1]]:
				check(lesson.sound_for(pair[0],pair[1]).audio==lesson.slow_path(pair[0]),"pause or long vowel")
		else:
			check(words.size()==150 and parts==611 and samples.size()==45,"complete English course")
		study.open(1,"home")
		study.phonics(Main.Lesson.introduced_at(30)[0])
		check(study.page=="meet","no unlisted entry")
	check(not FileAccess.file_exists(game.record.path),"no progress written")
	game.sound.stop_voice()
	# The audio mixer runs in real time even when test frames run unrestricted.
	for frame in 20:
		OS.delay_msec(15)
		await process_frame
	game.queue_free()
	await create_timer(.5).timeout
	print("Phonics: %s / %d words, %d chunks, %d sample clips, %d failures" % [
		Main.Lesson.Edition.language,words.size(),parts,samples.size(),errors])
	quit(1 if errors else 0)
