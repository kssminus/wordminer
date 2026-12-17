extends SceneTree
## Exercise the actual HUD and audio with store access disabled.
const Main = preload("res://game/main.gd")
var game := Main.new()
var failures := 0
var glyphs := {}
var clips := {}
var rounds := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func tap(key: String) -> void:
	await process_frame
	await process_frame
	if not game.hud.buttons.has(key):
		check(false,"missing " + key)
		return
	var rect: Rect2 = game.hud.buttons[key]
	check(rect.size.x >= 48 and rect.size.y >= 48 and Rect2(0,0,1280,800).encloses(rect),key)
	check(game.hud.action_at(rect.get_center()) == key,"overlap " + key)
	game.tap(rect.get_center())


func voice(index: int) -> void:
	var path := "res://content/kana/%s.mp3" % game.kana.letters[index][2]
	var player := game.sound._voice
	check(player.playing and player.stream.resource_path == path and player.stream.get_length() > .05,path)
	clips[path] = true


func quiz() -> void:
	var k := game.kana
	var seen := {}
	var before := k.selected
	await tap("quiz")
	check(k.questions.size()==5,"five questions")
	for n in k.questions.size():
		var answer: int = k.questions[n]
		var path := k.audio_path(answer)
		check(not seen.has(path) and k.question==n and not k.solved,"new question")
		seen[path] = true
		voice(answer)
		check(k.choices.size()==3 and k.choices.has(answer),"three choices including answer")
		var sounds := {}
		var miss := -1
		for index in k.choices:
			check(k._pool().has(index) and not sounds.has(k.audio_path(index)),"distinct choices in group")
			sounds[k.audio_path(index)] = true
			if index != answer:
				miss = index
		await tap("repeat")
		voice(answer)
		if n == 0:
			await tap("answer_%d"%miss)
			check(k.wrong.has(miss) and not k.solved and k.question==0,"wrong answer allows retry")
			voice(answer)
		await tap("answer_%d"%answer)
		check(k.solved and k.first_try == n,"first-try score")
		voice(answer)
		if n < 4:
			await tap("next")
		rounds += 1
	await tap("quiz")
	check(k.question==0 and k.first_try==0 and k.wrong.is_empty(),"fresh quiz")
	await tap("chart")
	check(k.questions.is_empty() and not game.sound.is_speaking() and k.selected==before,"return to chart")


func run() -> void:
	game.record.path = "user://kana-%d.cfg" % OS.get_process_id()
	game.record.muted = true
	root.add_child(game)
	if Main.Lesson.Edition.language != "ja":
		await process_frame
		await process_frame
		check(not game.hud.buttons.has("kana"),"Japanese only")
	else:
		game.access.limited = true
		game.access.full = false
		await tap("kana")
		var k := game.kana
		check(game.screen=="kana" and k.letters.size()==104,"free kana chart")
		# Force お/を, じ/ぢ and ず/づ together, even if the random quiz
		# never draws these pairs.
		check(k._different_sounds([4,44,52,57,53,58],3)==[4,52,53],"homophones")
		for script_index in 2:
			await tap("script_%d"%script_index)
			check(k.script_index==script_index,"script tab")
			for group in 3:
				await tap("group_%d"%group)
				var pool := k._pool()
				check(k.group==group and pool.size()==[46,25,33][group],"group size")
				for i in pool:
					var glyph: String = k.letters[i][script_index]
					check(not glyphs.has(glyph) and glyph.length()==(2 if group==2 else 1),glyph)
					glyphs[glyph] = true
					for j in glyph.length():
						check(k.letters[i][1].unicode_at(j) == k.letters[i][0].unicode_at(j)+0x60,glyph)
						check(game.font.has_char(glyph.unicode_at(j)),"font "+glyph)
					await tap("letter_%d"%i)
					check(k.selected==i and not k._tip().is_empty(),"selected "+glyph)
					voice(i)
				await tap("repeat")
				voice(pool.back())
				await quiz()
		check(glyphs.size()==208 and clips.size()==101 and rounds==30,"complete practice")
		await tap("back")
		check(game.screen=="home","return home")
		await tap("start")
		game.study.index = 2
		await tap("kana")
		await tap("quiz")
		game.back()
		check(game.screen=="kana" and k.questions.is_empty(),"back to chart")
		game.back()
		check(game.screen=="study" and game.study.page=="meet" and game.study.index==2,"restore study cursor")
		check(not FileAccess.file_exists(game.record.path),"no progress written")
	game.sound.stop_voice()
	OS.delay_msec(250)
	game.queue_free()
	await create_timer(.5).timeout
	print("Kana: %d glyphs, %d clips, %d questions, %d failures" % [glyphs.size(),clips.size(),rounds,failures])
	quit(1 if failures else 0)
