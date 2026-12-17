extends Node2D

const Lesson = preload("res://game/lesson.gd")
const Field = preload("res://game/field.gd")
const Hud = preload("res://game/hud.gd")
const World = preload("res://game/world.gd")
const Sound = preload("res://game/sound.gd")
const Record = preload("res://game/record.gd")
const PAUSED := ["pause", "paused_settings", "retry_confirm"]
var lesson := Lesson.new()
var field := Field.new()
var hud := Hud.new()
var world := World.new()
var sound := Sound.new()
var record := Record.new()
var access := preload("res://game/access.gd").new()
var shop_origin := "home"
var guard_question := ""
var guard_input := ""
var guard_message := ""
var _answer := 0
var _approved_until := 0
var screen := "home"
var _closing := false
var stage_page := 0
var steps := 0
var score := 0
var misses := 0
var spawn_time := 0.0
var interval := 3.0
var tint := 0
var reward := {}
var bursts := []
var wait_clear := 0.0
var flash := 0.0
var voice_time := 0.0
var kana := preload("res://game/kana.gd").new()
var study := preload("res://game/study.gd").new()
var font := FontVariation.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("macos"):
		get_tree().auto_accept_quit = false
	record.read()
	var ko := FontVariation.new()
	ko.base_font = load("res://content/fonts/ko.ttf")
	ko.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): 750}
	font.base_font = load(Lesson.Edition.font_path)
	font.variation_opentype = ko.variation_opentype
	font.fallbacks = [ko]
	field.font = font
	add_child(world)
	sync_sound()
	add_child(sound)
	add_child(field)
	field.impact.connect(func(speed):
		if speed > 155 and screen == "play":
			sound.play("bounce"))
	study.game = self
	kana.game = self
	hud.game = self
	add_child(hud)
	access.resolved.connect(_store_result)
	access.connect_store()


func sync_sound() -> void:
	sound.configure(record.sfx and not record.muted, record.music and not record.muted)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if screen == "play":
			navigate("pause")
		if screen == "confirm_purchase" and not access.busy:
			_approved_until = 0
			navigate("shop")
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		access.refresh()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		_close_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()


func _close_game() -> void:
	if _closing:
		return
	_closing = true
	checkpoint()
	if OS.has_feature("macos"):
		# Let the mixer release the looping track before Godot tears down audio.
		set_process_input(false)
		set_physics_process(false)
		sound.stop_voice()
		sound.configure(false, false)
		await get_tree().create_timer(.15).timeout
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			back()
		elif event.keycode == KEY_SPACE:
			if screen == "play":
				speak()
			elif screen == "study" and study.page in ["meet","phonics"]:
				study.action("repeat")
			elif screen == "kana":
				kana.action("repeat")
	elif event is InputEventScreenTouch and event.pressed and not event.canceled:
		tap(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tap(event.position)


func back() -> void:
	match screen:
		"home": _close_game()
		"play": navigate("pause")
		"pause": navigate("play")
		"licenses": navigate("settings")
		"paused_settings", "retry_confirm": navigate("pause")
		"replace": navigate("study")
		"study": study.back()
		"kana": kana.action("back")
		"shop": navigate(shop_origin)
		"guardian", "confirm_purchase":
			_approved_until = 0
			navigate("shop")
		_: navigate("home")


func navigate(to: String) -> void:
	if screen == "licenses" or to == "licenses":
		hud.show_licenses(to == "licenses")
	if screen == "play":
		checkpoint()
	if screen in ["play", "study", "kana"]:
		sound.stop_voice()
	if to == "home":
		field.clear()
		reward = {}
		bursts.clear()
	if to == "stages" and screen == "home":
		stage_page = (accessible_stage(record.unlocked) - 1) / 10
	screen = to
	var paused_review: bool = _in_study(to) and study.origin == "pause"
	field.visible = not paused_review
	get_tree().paused = to in PAUSED or paused_review
	hud.queue_redraw()


func _in_study(page: String) -> bool:
	return page == "study" or (page == "kana" and kana.origin == "study")


func accessible_stage(stage: int) -> int:
	return stage if access.full else mini(access.FREE_LAST, stage)


func show_shop() -> void:
	shop_origin = screen if screen in ["home", "settings", "win", "stages"] else "home"
	_approved_until = 0
	navigate("shop")


func _store_result() -> void:
	# A refund or account switch can arrive while the previous owner is
	# studying. Keep the checkpoint but remove access to paid content.
	if screen in ["guardian", "confirm_purchase"]:
		_approved_until = 0
		navigate("shop")
	elif not access.full:
		if ((_in_study(screen) or screen == "replace") and not access.allows(study.lesson.stage)) \
				or ((screen in PAUSED or screen in ["play", "win", "lose"]) and not access.allows(lesson.stage)):
			navigate("home")
		if shop_origin == "win" and not access.allows(lesson.stage):
			shop_origin = "home"


func _shop_action(action: String) -> void:
	if action in ["back", "shop_close"]:
		back()
		return
	if action == "home":
		navigate("home")
		return
	if access.busy or not access.configured:
		return
	match screen:
		"shop":
			if action == "restore":
				access.restore()
			elif action == "guardian" and not access.full:
				var a := randi_range(24, 55)
				var b := randi_range(17, 43)
				_answer = a + b
				guard_question = "%d + %d =" % [a, b]
				guard_input = ""
				guard_message = ""
				access.message = ""
				navigate("guardian")
		"guardian":
			if action.begins_with("digit") and guard_input.length() < 2:
				guard_message = ""
				guard_input += action.right(1)
			elif action == "erase":
				guard_input = guard_input.left(-1)
			elif action == "check":
				if guard_input != str(_answer):
					guard_input = ""
					guard_message = "답을 다시 확인해 주세요."
					return
				_approved_until = Time.get_ticks_msec() + 60000
				navigate("confirm_purchase")
		"confirm_purchase":
			if action != "buy":
				return
			var valid := _approved_until > Time.get_ticks_msec()
			_approved_until = 0
			navigate("shop")
			if valid:
				access.purchase()
			else:
				access.message = "시간이 지났어요. 보호자 확인을 다시 해 주세요."


func tap(at: Vector2) -> void:
	var action: String = hud.action_at(at)
	if not action.is_empty():
		if screen == "kana":
			kana.action(action)
			return
		if action == "kana" and Lesson.Edition.japanese:
			if screen == "home" or (screen == "study" and study.leaving == 0):
				kana.open()
			return
		if screen == "study":
			study.action(action)
			return
		sound.play("click")
		if screen == "licenses" and action != "back":
			hud.licenses.action(action)
			return
		if screen in ["shop", "guardian", "confirm_purchase"]:
			_shop_action(action)
			return
		match action:
			"shop": show_shop()
			"back", "continue": back()
			"home", "pause", "settings", "licenses", "help", "stages", "paused_settings", "retry_confirm":
				navigate(action)
			"page0", "page1", "page2": stage_page = action.right(1).to_int()
			"collection": study.collect()
			"resume": start(record.resume.stage, true)
			"start": study.open(record.unlocked, screen)
			"retry": start(lesson.stage)
			"next": study.open(lesson.stage + 1, screen)
			"review": study.open(lesson.stage, screen, true)
			"confirm": start(study.lesson.stage)
			"listen": speak()
			"mute":
				record.muted = not record.muted
				if not record.music and not record.sfx:
					record.muted = false
					record.sfx = true
				sync_sound()
				record.write()
			"music", "sfx":
				if record.muted:
					record.music = false
					record.sfx = false
				if action == "music":
					record.music = not record.music
				else:
					record.sfx = not record.sfx
				record.muted = false
				sync_sound()
				record.write()
			_:
				if action.begins_with("stage"):
					var stage := action.trim_prefix("stage").to_int()
					if not access.allows(stage):
						show_shop()
						return
					if stage > record.unlocked:
						return
					if not record.resume.is_empty() and record.resume.stage == stage:
						start(stage, true)
					else:
						study.open(stage, screen)
		return
	if screen != "play" or not reward.is_empty():
		return
	var b = field.hit(at)
	if b == null:
		return
	if lesson.finished() or b.caption == lesson.answer():
		correct(b)
	else:
		misses += 1
		record.missed[lesson.current_id()] = true
		b.wrong(at - b.position)
		sound.play("wrong")
		hint()
		checkpoint()


func speak() -> void:
	if not lesson.finished() and lesson.prompt().is_empty() and reward.is_empty():
		sound.speak(lesson.audio_path(lesson.current_id()))
		voice_time = 0.7


# Older Chinese checkpoints store literal captions in both directions.
# Keep slot IDs, positions and progress, but match their current answers.
func _restored_caption(id: String, caption: String) -> String:
	if (id == "zh-258" and caption == "护照") or (id == "zh-950" and caption == "祝福"):
		return lesson.word(id)
	if (id == "zh-258" and caption == "여권") or (id == "zh-950" and caption == "축복하다"):
		return lesson.ko(id)
	return caption


func start(stage: int, resume := false) -> void:
	if not access.allows(stage):
		show_shop()
		return
	get_tree().paused = false
	field.clear()
	sound.stop_voice()
	reward = {}
	bursts.clear()
	wait_clear = 0
	flash = 0
	voice_time = 0
	steps = 0
	misses = 0
	tint = 0
	screen = "play"
	lesson.start(stage, resume and record.resume.get("legacy", true))
	record.introduced = maxi(stage, record.introduced)
	var tier := mini(2, (stage - 1) / 3)
	interval = 3.0 - tier * 0.5
	spawn_time = interval
	if resume:
		var saved := record.resume
		spawn_time = saved.clock
		misses = saved.misses
		steps = saved.steps
		reward = saved.get("reward", {}).duplicate()
		for i in steps:
			lesson.advance()
		if reward.has_all(["text", "target"]):
			reward.text = _restored_caption(lesson.current_id(), reward.text)
			reward.target = _restored_caption(lesson.current_id(), reward.target)
		for entry in saved.balls:
			var caption := _restored_caption(entry[0], entry[1])
			field.put(entry[0], caption, entry[2], entry[3], entry[4], entry[5] if entry.size() == 6 else INF)
			tint += 1
		field.restore_pressure(saved.get("countdown", 0.0), not reward.is_empty())
		hint()
	else:
		var ids := lesson.active.duplicate()
		ids.shuffle()
		var count := 5 + tier * 2
		# The ninth ball starts on the staggered row, clear of its neighbours.
		var cols := mini(count, 7)
		for i in count:
			var id: String = ids[i % 5]
			var pos := Vector2(40 + (i % cols + 0.5) * 834.0 / cols, Field.ENTRY + randf_range(0, 32))
			if i >= cols:
				pos += Vector2(60, 131)
			field.put(id, lesson.word(id) if i < 5 else lesson.ko(id), tint, pos)
			tint += 1
	score = lesson.done * 400
	checkpoint()


func checkpoint() -> void:
	if screen != "play":
		return
	var balls := []
	for b in field.balls:
		balls.append([b.word_id, b.caption, b.get_meta("tint"), b.position, b.mistakes, b.radius])
	record.resume = {"stage": lesson.stage, "legacy": lesson.legacy, "steps": steps, "balls": balls, "clock": spawn_time,
		"countdown": field.countdown, "misses": misses, "reward": reward.duplicate()}
	record.write()


func hint() -> void:
	var answer = field.find_answer(lesson.answer()) if misses >= 2 else null
	for b in field.balls:
		b.hint = b == answer


func spawn(required: bool) -> bool:
	var id := lesson.current_id()
	var caption := lesson.answer()
	if not required:
		# Replenish unused translations first. This makes future answers
		# arrive before their question instead of always giving them away.
		var ids := lesson.active.duplicate()
		ids.shuffle()
		for candidate in ids:
			id = candidate
			caption = lesson.ko(id) if lesson.progress[id] == 1 else lesson.word(id)
			if not field.find_answer(caption):
				break
		if field.find_answer(caption):
			caption = lesson.word(id) if caption == lesson.ko(id) else lesson.ko(id)
	if not field.drop(id, caption, tint):
		return false
	tint += 1
	hint()
	return true


func ensure_answer() -> void:
	if field.find_answer(lesson.answer()) != null or spawn(true):
		return
	# A blocked entrance must never leave the student without a valid move.
	# Replace one label in place, preserving its accumulated physical size.
	var old = field.balls.front()
	var b = field.put(lesson.current_id(), lesson.answer(), old.get_meta("tint"), old.position, old.mistakes, old.radius)
	b.linear_velocity = old.linear_velocity
	field.balls.erase(old)
	field.quiet.erase(old)
	field.anchors.erase(old)
	field.remove_child(old)
	old.queue_free()
	hint()


func correct(b) -> void:
	sound.stop_voice()
	voice_time = 0
	misses = 0
	bursts.append({"pos": b.position, "t": 0.0, "r": b.radius, "color": b.COLORS[b.get_meta("tint") % 5]})
	sound.play("big" if b.mistakes > 0 else "pop")
	field.burst(b)
	if lesson.finished():
		checkpoint()
		return
	var id := lesson.current_id()
	reward = {"pos": b.position, "t": 0.0, "slot": lesson.active.find(id),
		"text": b.caption, "target": lesson.word(id), "last": lesson.progress[id] == 3}


func _animate_reward(dt: float) -> void:
	var before: float = reward.t
	reward.t += dt
	if before < 0.39 and reward.t >= 0.39:
		sound.play("fill")
	if reward.last and before < 0.56 and reward.t >= 0.56:
		sound.play("complete")
	if reward.t < (1.0 if reward.last else 0.58):
		return
	if reward.last:
		score += 400
		flash = 0.45
		sound.play("score")
	steps += 1
	lesson.advance()
	reward = {}
	if not lesson.finished():
		ensure_answer()
	checkpoint()


func _finish(won: bool) -> void:
	screen = "win" if won else "lose"
	record.resume = {}
	if won:
		record.cleared = maxi(record.cleared, lesson.stage)
		record.unlocked = mini(record.cleared + 1, Lesson.COUNT)
	record.write()
	sound.stop_voice()
	sound.play(screen)
	field.clear()


func _physics_process(dt: float) -> void:
	if screen == "study":
		study.tick(dt)
	if screen != "play":
		return
	flash = maxf(0, flash - dt)
	voice_time = maxf(0, voice_time - dt)
	for burst in bursts:
		burst.t += dt
	while not bursts.is_empty() and bursts[0].t > 0.55:
		bursts.pop_front()
	if not reward.is_empty():
		_animate_reward(dt)
	if lesson.finished():
		if field.balls.is_empty():
			wait_clear += dt
			if wait_clear > 0.55:
				_finish(true)
		return
	var prev := field.countdown
	field.measure(dt)
	if field.full and (prev == 0 or floori(prev) != floori(field.countdown)):
		sound.play("warning")
	if field.countdown >= Field.LOSS_TIME and reward.is_empty():
		_finish(false)
		return
	spawn_time -= dt
	if reward.is_empty() and (spawn_time <= 0 or field.balls.size() < 5):
		if spawn(false):
			spawn_time = interval
			checkpoint()
