extends SceneTree
## Drive the real scene through the same handlers used by touch.

const AMBIENT_TRACK := "res://assets/music/dread-watch.ogg"
const BOSS_TRACK := "res://assets/music/boss-siege.ogg"
const ENEMY_KINDS := ["walker", "runner", "armor", "dog", "shield", "bear", "boss"]
const GroundedGait = preload("res://game/grounded_gait.gd")
const BipedWalk = preload("res://game/biped_walk.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	# Native input smoke tests exercise real player state without playing audio
	# through the host speakers.
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _instantiate_without_saves() -> Control:
	var scene := load("res://game/main.tscn") as PackedScene
	if scene == null:
		_expect(false, "The game scene loads")
		return null
	var game: Control = scene.instantiate()
	game.set("stage_save_path", "")
	game.set("wordbooks_path", "")
	# Never attach a fixture that may still be pointing at application storage.
	if game.get("stage_save_path") != "" or game.get("wordbooks_path") != "":
		game.free()
		_expect(false, "The scene fixture must disable writing to real application data")
		return null
	return game


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)


func _advance(game: Control, seconds: float) -> void:
	for _frame in ceili(seconds / 0.02):
		game._process(0.02)


func _settle_layout() -> void:
	await process_frame
	await process_frame


func _layout_rects(game: Control) -> Array[Rect2]:
	return [game._dock_frame.get_global_rect(), game.field.get_global_rect()]


func _same_layout(game: Control, expected: Array[Rect2], step: String) -> void:
	await _settle_layout()
	_expect(_layout_rects(game) == expected, "%s keeps the dock and battlefield rectangles fixed" % step)
	if game._upgrade_open:
		_expect(not game._dock_quiz.is_visible_in_tree(), "%s keeps quiz choices behind the modal hidden" % step)
	elif not game.quiz.is_empty():
		var answer_rects: Array[Rect2] = []
		for answer in game._answer_buttons:
			if not answer.is_visible_in_tree():
				continue
			var rect: Rect2 = answer.get_global_rect()
			_expect(rect.has_area() and expected[0].encloses(rect), "%s keeps every answer inside the dock" % step)
			for previous in answer_rects:
				_expect(not previous.intersects(rect), "%s leaves distinct touch bounds for each choice" % step)
			answer_rects.append(rect)
		_expect(answer_rects.size() == game.quiz.get("options", []).size(), "%s shows one control for each choice" % step)


func _ammo(game: Control, weapon: String) -> int:
	return int(game.battle.weapons[weapon]["ammo"])


func _capacity(game: Control, weapon: String) -> int:
	return int(game.battle.weapons[weapon]["ammo_capacity"])


func _range_format(reach: float) -> String:
	return "%d%%" % roundi(reach * 100.0 / DefenseBattle.SPAWN_REACH)


func _targets(game: Control, x: float, kind: String = "walker") -> void:
	var enemies: Array[Dictionary] = [
		{"id": 901, "lane": 0, "kind": kind, "x": x, "hp": 8, "max_hp": 8, "stun": 0.0},
	]
	game.battle.enemies = enemies


func _has_mount_shot(game: Control, weapon: String) -> bool:
	var muzzle: Vector2 = game.field.weapon_muzzle(weapon)
	var shot_at_muzzle: bool = game.field._shots.any(func(shot: Dictionary) -> bool:
		return shot.get("weapon") == weapon and shot.get("origin") == muzzle and int(shot.get("shot_id", -1)) > 0)
	var flash_at_muzzle: bool = game.field._effects.any(func(effect: Dictionary) -> bool:
		return effect.get("type") == "muzzle" and effect.get("weapon") == weapon and effect.get("at") == muzzle)
	return shot_at_muzzle and flash_at_muzzle


func _expect_enemy_gaits(game: Control) -> void:
	const FIXED_X := 0.74
	const ENEMY_ID := 17
	_expect(GroundedGait.frame_index(-0.01, 12) == 11 and GroundedGait.frame_index(1.0, 12) == 0
		and GroundedGait.frame_index(1.99, 12) == 11 and GroundedGait.frame_index(0.98, 6) == 5,
		"Both smooth and legacy gait indices wrap by distance, including a negative phase")
	_expect_planted_runner()
	_expect_biped_footfalls()
	var planted: Dictionary = {}
	for kind in ENEMY_KINDS:
		_expect_gait_atlas(kind)
		var pose := game.field._walk_sprite(kind, FIXED_X, ENEMY_ID) as AtlasTexture
		_expect(game.field.get_gait_frame_count(kind) == 12 and pose != null and pose.atlas != null
			and pose.atlas.resource_path == "res://assets/arena/walk_smooth/%s.png" % kind,
			"Enemy %s loads all twelve poses from its own smooth atlas, not a fallback" % kind)
		var cycles: float = game.field._gait_cycles(kind, FIXED_X, ENEMY_ID)
		var expected_region: int = GroundedGait.frame_index(cycles, 12)
		planted[kind] = game.field.gait_frame_index(kind, FIXED_X, ENEMY_ID)
		_expect(pose != null and planted[kind] == expected_region
			and is_equal_approx(pose.region.position.x, expected_region * pose.region.size.x),
			"Enemy %s draws the atlas cell selected by the grounded phase" % kind)
	var before: float = game.field._clock
	for _tick in 16:
		game.field._process(0.04)
	_expect(game.field._clock > before + 0.5, "The battlefield clock advances during the gait probe")
	for kind in ENEMY_KINDS:
		_expect(game.field.gait_frame_index(kind, FIXED_X, ENEMY_ID) == planted[kind],
			"Enemy %s keeps its planted pose when only time changes" % kind)
		var traveled := false
		for distance in range(1, 17):
			var x := FIXED_X - distance * 0.002
			if game.field.gait_frame_index(kind, x, ENEMY_ID) != planted[kind]:
				traveled = true
				break
		_expect(traveled, "Enemy %s advances its gait only by traveling along the lane" % kind)
	game._motion_button.pressed.emit()
	for kind in ENEMY_KINDS:
		var still_pose := game.field._walk_sprite(kind, 0.31, ENEMY_ID) as AtlasTexture
		_expect(game.field.gait_frame_index(kind, 0.31, ENEMY_ID) == 0 and still_pose != null
			and is_zero_approx(still_pose.region.position.x), "Reduced motion uses atlas pose zero for %s" % kind)
	game._motion_button.pressed.emit()


func _expect_biped_footfalls() -> void:
	for kind in ["walker", "runner", "armor", "shield", "boss"]:
		var near_first := BipedWalk.sample_feet(kind, 0.04)
		var far_first := BipedWalk.sample_feet(kind, 0.54)
		var near: Vector2 = near_first["near"]
		var far: Vector2 = near_first["far"]
		_expect(near.x < far.x and far_first["far"].x < far_first["near"].x
			and near.is_equal_approx(far_first["far"]),
			"%s swaps which physical foot leads after half a cycle" % kind)
		var planted := BipedWalk.sample_feet(kind, 0.20)
		var planted_next := BipedWalk.sample_feet(kind, 0.28)
		var step: Vector2 = planted_next["near"] - planted["near"]
		_expect(planted["near_planted"] and planted_next["near_planted"] and is_zero_approx(step.y)
			and is_equal_approx(step.x, GroundedGait.stride_fraction(kind) * 0.08),
			"%s keeps the same foot on the ground as the sprite travels left" % kind)
		var swing := BipedWalk.sample_feet(kind, 0.80)
		_expect(not swing["near_planted"] and swing["near"].y < BipedWalk.SOLE_Y and swing["far_planted"],
			"%s raises the unweighted foot while the other foot supports the body" % kind)
	_expect(not BipedWalk.supports("dog") and not BipedWalk.supports("bear"),
		"Quadrupeds retain their distinct four-legged walk")


func _expect_gait_atlas(kind: String) -> void:
	# Compare source PNG pixels, before texture import fixes transparent fringes.
	var original := _source_png("res://assets/arena/walk/%s.png" % kind)
	var smooth := _source_png("res://assets/arena/walk_smooth/%s.png" % kind)
	var aligned := original != null and smooth != null and not original.is_empty() and not smooth.is_empty() \
		and original.get_width() % 6 == 0 and smooth.get_width() == original.get_width() * 2 \
		and smooth.get_height() == original.get_height()
	_expect(aligned, "The smooth atlas for %s doubles frame count without scaling its originals" % kind)
	if not aligned:
		return
	var cell := Vector2i(floori(float(original.get_width()) / 6.0), original.get_height())
	var original_pixels: Array[PackedByteArray] = []
	var smooth_pixels: Array[PackedByteArray] = []
	for pose in 6:
		original_pixels.append(original.get_region(Rect2i(Vector2i(cell.x * pose, 0), cell)).get_data())
	for pose in 12:
		var image := smooth.get_region(Rect2i(Vector2i(cell.x * pose, 0), cell))
		smooth_pixels.append(image.get_data())
		var grounding := GroundedGait.sample(kind, (float(pose) + 0.5) / 12.0, 12)
		var painted_ground := float(image.get_used_rect().end.y) / float(cell.y)
		_expect(grounding.is_finite() and int(grounding.x) == pose
			and absf(grounding.y - painted_ground) <= 0.04 and absf(grounding.z) <= 0.20,
			"Frame %d of %s uses an in-range contact near its painted feet with bounded horizontal compensation" % [pose, kind])
	for pose in 6:
		_expect(smooth_pixels[pose * 2] == original_pixels[pose],
			"Smooth pose %d preserves the pixels of original %s pose %d" % [pose * 2, kind, pose])
		_expect(smooth_pixels[pose * 2 + 1] != original_pixels[pose]
			and smooth_pixels[pose * 2 + 1] != original_pixels[(pose + 1) % 6],
			"Odd %s pose %d is a new in-between, not a duplicate of either neighbor" % [kind, pose * 2 + 1])


func _source_png(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	return image if not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK else null


func _expect_planted_runner() -> void:
	# The first stance has heel x=.158 in key pose zero and sole x=.362 in
	# key pose one. Compare the 1→2 smooth poses, both inside that stance.
	const A := 1.5 / 12.0
	const B := 2.5 / 12.0
	const CONTACT_A := (0.158 + 0.362) * 0.5
	const CONTACT_B := 0.362
	var lane_delta := -GroundedGait.stride_fraction("runner") * (B - A)
	var ungrounded_slip := CONTACT_B - CONTACT_A + lane_delta
	var pose_a := GroundedGait.sample("runner", A, 12)
	var pose_b := GroundedGait.sample("runner", B, 12)
	var grounded_slip := ungrounded_slip + pose_b.z - pose_a.z
	_expect(absf(ungrounded_slip) > 0.01 and absf(grounded_slip) < absf(ungrounded_slip) * 0.25,
		"The grounded correction removes most visible runner foot slip within one stance")
	_expect(is_zero_approx(GroundedGait.sample("runner", 5.5 / 12.0, 12).z)
		and is_zero_approx(GroundedGait.sample("runner", 11.5 / 12.0, 12).z),
		"The runner releases its old contact at both stance handoffs instead of pinning a different foot")


func _correct(game: Control) -> void:
	game._answer_pressed(int(game.quiz.get("answer_index", -1)))


func _wrong_index(game: Control) -> int:
	var option_count: int = game.quiz.get("options", []).size()
	return (int(game.quiz.get("answer_index", -1)) + 1) % option_count if option_count > 1 else -1


func _wrong(game: Control) -> void:
	game._answer_pressed(_wrong_index(game))


func _answer_palette(button: Button) -> Array:
	var style := button.get_theme_stylebox("disabled") as StyleBoxFlat
	return [button.get_theme_color("font_disabled_color"), style.bg_color if style else Color.TRANSPARENT,
		style.border_color if style else Color.TRANSPARENT]


func _answer_palettes(game: Control) -> Array:
	var palettes: Array = []
	for button in game._answer_buttons:
		palettes.append(_answer_palette(button))
	return palettes


func _red_tint(value: Color) -> bool:
	return value.r > value.g + 0.02 and value.r > value.b + 0.02


func _green_tint(value: Color) -> bool:
	return value.g > value.r + 0.02 and value.g > value.b + 0.02


func _has_answer_badge(button: Button, badge: String) -> bool:
	return button.text.replace(" ", "").ends_with("·" + badge)


func _expect_wrong_highlights(game: Control, wrong_index: int, original_palettes: Array) -> void:
	var right_index: int = game.quiz["answer_index"]
	var chosen: Button = game._answer_buttons[wrong_index]
	var answer: Button = game._answer_buttons[right_index]
	var wrong_colors := _answer_palette(chosen)
	var right_colors := _answer_palette(answer)
	_expect(game._quiz_feedback.text.begins_with("오답") and game._quiz_feedback.text.contains("정답은")
		and game._quiz_feedback.text.contains(str(game.quiz["options"][right_index]))
		and _red_tint(game._quiz_feedback.get_theme_color("font_color")),
		"Wrong feedback explicitly says the answer was wrong and identifies the correct option")
	_expect(chosen.disabled and _has_answer_badge(chosen, "오답") and _red_tint(wrong_colors[0]) and _red_tint(wrong_colors[1]),
		"The selected wrong answer is visibly labeled and uses red text and a red-tinted background")
	_expect(answer.disabled and _has_answer_badge(answer, "정답") and _green_tint(right_colors[0]) and _green_tint(right_colors[1]),
		"The actual correct answer is visibly labeled and uses green text and a green-tinted background")
	for index in game.quiz["options"].size():
		if index != wrong_index and index != right_index:
			_expect(_answer_palette(game._answer_buttons[index]) == original_palettes[index],
				"Unrelated options do not inherit the wrong or correct highlight")


func _expect_highlights_reset(game: Control, original_palettes: Array) -> void:
	var has_marked_choice := false
	for button in game._answer_buttons:
		if button.is_visible_in_tree() and (_has_answer_badge(button, "오답") or _has_answer_badge(button, "정답")):
			has_marked_choice = true
	_expect(game._quiz_feedback.text.is_empty() and not has_marked_choice,
		"A new question clears the prior verdict and answer badges")
	_expect(_answer_palettes(game) == original_palettes, "A new question restores every answer's normal palette")


func _answer_voice_path(game: Control) -> String:
	return game._voice.stream.resource_path if game._voice_is_answer and game._voice.stream != null else ""


func _choice_audio(game: Control, index: int) -> String:
	var options: Array = game.quiz.get("options", [])
	if index < 0 or index >= options.size():
		return ""
	for entry in game.bank.entries:
		if entry["word"] == options[index]:
			return str(entry["audio"])
	return ""


func _asks(game: Control, mode: String, clue: String, answer: String) -> bool:
	var options: Array = game.quiz.get("options", [])
	var answer_index: int = game.quiz.get("answer_index", -1)
	return game.quiz.get("mode") == mode and options.size() == 4 and answer_index >= 0 and answer_index < options.size() \
		and game._quiz_prompt.text.contains(str(game.quiz.get(clue, ""))) and options[answer_index] == game.quiz.get(answer)


func _has_tone_spellings(game: Control) -> bool:
	var options: Array = game.quiz.get("options", [])
	var answer_index: int = game.quiz.get("answer_index", -1)
	var word: String = game.quiz.get("word", "")
	if (game.quiz.get("mode") != "tone" or options.size() not in [2, 6] or answer_index < 0
			or answer_index >= options.size() or options[answer_index] != word):
		return false
	if game._answer_grid.columns != (3 if options.size() == 6 else 2):
		return false
	var syllables := word.split(" ", false).size()
	var found: Dictionary = {}
	for index in options.size():
		var spelling := String(options[index])
		var button: Button = game._answer_buttons[index]
		if spelling.is_empty() or spelling.contains("·") or spelling.split(" ", false).size() != syllables \
				or not button.is_visible_in_tree() or not button.text.ends_with(spelling) or button.tooltip_text != spelling \
				or button.get_theme_font_size("font_size") < 28:
			return false
		found[spelling] = true
	return found.size() == options.size()


func _expect_tone_spelling_layouts() -> void:
	var chapter := _instantiate_without_saves()
	if chapter == null:
		return
	root.add_child(chapter)
	chapter.set_process(false)
	chapter._begin_wave()
	await _settle_layout()
	var stable_layout := _layout_rects(chapter)
	var content: Array[Dictionary] = chapter.bank.entries.duplicate()
	chapter.battle.weapons["crossbow"]["level"] = 1
	for fixture in [
		{"word": "tôi", "spellings": ["tôi", "tồi", "tối", "tổi", "tỗi", "tội"]},
		{"word": "ăn", "spellings": ["ăn", "ằn", "ắn", "ẳn", "ẵn", "ặn"]},
		{"word": "nước", "spellings": ["nước", "nược"]},
	]:
		var entries: Array[Dictionary] = []
		for entry in content:
			if entry["word"] == fixture["word"]:
				entries.append(entry)
		_expect(entries.size() == 1, "The vocabulary includes the fixture ‘%s’" % fixture["word"])
		chapter.bank.entries = entries
		chapter.bank.unlocked_count = entries.size()
		chapter._weapon_pressed("crossbow")
		var options: Array = chapter.quiz.get("options", [])
		var spellings: Array = fixture["spellings"]
		_expect(_has_tone_spellings(chapter) and options.size() == spellings.size()
			and spellings.all(func(spelling: String) -> bool: return options.has(spelling)),
			"Crossbow shows exactly the %d written spellings for ‘%s’" % [spellings.size(), fixture["word"]])
		_expect(chapter._audio_blocks_choices and ResourceLoader.exists(chapter.quiz.get("audio", "")),
			"The written choices for ‘%s’ still wait for the original recording" % fixture["word"])
		await _same_layout(chapter, stable_layout, "%d-choice spelling question for %s" % [spellings.size(), fixture["word"]])
		chapter._close_quiz()
	var long_phrase: Array[Dictionary] = []
	for entry in content:
		if entry.word == "gửi tiền vào tài khoản":
			long_phrase.append(entry)
	_expect(long_phrase.size() == 1, "The full campaign contains the long tone phrase")
	chapter.bank.entries = long_phrase
	chapter.bank.unlocked_count = long_phrase.size()
	chapter._weapon_pressed("crossbow")
	_expect(_has_tone_spellings(chapter) and chapter.quiz.options.size() == 6,
		"Six enlarged full-length phrases retain their tone marks")
	await _same_layout(chapter, stable_layout, "Six long Vietnamese phrase options")
	chapter._voice_finished()
	chapter._answer_pressed((int(chapter.quiz.answer_index) + 1) % 6)
	await _same_layout(chapter, stable_layout, "Vietnamese phrases with both verdict badges")
	chapter.queue_free()


func _required_modal(game: Control) -> bool:
	return game.get("_required_upgrade") == true and game.get("_upgrade_open") == true and game._overlay.visible


func _branch_button(game: Control, branch: String) -> Button:
	return game._overlay.find_child("Upgrade_" + branch, true, false) as Button


func _overlay_button(game: Control, prefix: String) -> Button:
	for button: Button in game._overlay.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text.begins_with(prefix):
			return button
	return null


func _click_overlay_button(button: Button, description: String) -> void:
	await _settle_layout()
	if button == null or not button.is_visible_in_tree() or button.disabled:
		_expect(false, description + " must be visible and enabled")
		return
	_mouse_click(button)
	await _settle_layout()


func _offer(game: Control) -> String:
	var supply := game.get("_quiz_supply") as Label
	return supply.text.strip_edges().trim_prefix("·").strip_edges() if supply != null and supply.is_visible_in_tree() else ""


func _expect_level_up_effect(game: Control, step: String) -> void:
	var age: Variant = game.field.get("_celebration_age")
	_expect(age != null and is_equal_approx(float(age), 0.0), "%s triggers the battlefield celebration on the answer frame" % step)
	var latest_word: String = game.bank.entries[game.bank.unlocked_count - 1]["word"]
	_expect(_overlay_shows_text(game, latest_word), "%s previews the new word in the required upgrade panel" % step)


func _overlay_shows_text(game: Control, value: String) -> bool:
	for label: Label in game._overlay.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(value):
			return true
	return false


func _shows_barricade_health(game: Control, hp: int) -> bool:
	var status: Label = game._barricade_info
	return status.is_visible_in_tree() and status.text.replace(" ", "").contains("%d/%d" % [hp, DefenseBattle.BARRICADE_MAX_HP])


func _mouse_click(button: Button) -> void:
	if button == null:
		return
	var viewport := button.get_viewport()
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		viewport.push_input(event, true)


func _repair_price_is(button: Button, coins: int) -> bool:
	return button != null and button.is_visible_in_tree() and button.text.replace(" ", "").contains("%d코인" % coins)


func _expect_barricade_repair(game: Control, stable_layout: Array[Rect2]) -> void:
	var max_hp: int = DefenseBattle.BARRICADE_MAX_HP
	var wall_before: int = game.battle.wall_hp
	for fixture in [Vector2i(7, 2), Vector2i(4, 6), Vector2i(0, 12)]:
		var hp: int = fixture.x
		var cost: int = fixture.y
		game.battle.barricade_hp = hp
		game.battle.coins = cost - 1
		game._refresh()
		await _settle_layout()
		_expect(game.battle.barricade_repair_cost() == cost and _shows_barricade_health(game, hp)
			and _repair_price_is(game._barricade_button, cost) and game._barricade_button.disabled,
			"The battle HUD shows %d HP and a disabled %d-coin repair when funds are short" % [hp, cost])
		_mouse_click(game._barricade_button)
		_expect(game.battle.barricade_hp == hp and game.battle.coins == cost - 1,
			"A click with insufficient funds cannot repair %d HP or consume coins" % hp)
		game.battle.coins = cost + 5
		game._refresh()
		_expect(not game._barricade_button.disabled, "A %d-coin repair becomes enabled as soon as affordable" % cost)
		await _same_layout(game, stable_layout, "Barricade damaged to %d HP" % hp)
		_mouse_click(game._barricade_button)
		_expect(game.battle.barricade_hp == max_hp and game.battle.coins == 5 and game.battle.wall_hp == wall_before
			and _shows_barricade_health(game, max_hp), "A viewport click repairs %d HP to full, for exactly %d coins" % [hp, cost])
	_expect(game.battle.barricade_repair_cost() == 0, "Full barricade health has no repair cost")
	game._barricade_button.pressed.emit()
	_expect((not game._barricade_button.is_visible_in_tree() or game._barricade_button.disabled)
		and game.battle.barricade_hp == max_hp and game.battle.coins == 5,
		"No second charge is possible when already at full health")
	await _same_layout(game, stable_layout, "Repaired barricade")


func _expect_intermission_repair(game: Control, stable_layout: Array[Rect2]) -> void:
	var prior_coins: int = game.battle.coins
	var prior_hp: int = game.battle.barricade_hp
	var wall_before: int = game.battle.wall_hp
	game.battle.barricade_hp = 4
	game.battle.coins = 5
	game._refresh_overlay()
	game._refresh()
	await _settle_layout()
	var repair := game._overlay.find_child("RepairBarricade", true, false) as Button
	_expect(_repair_price_is(repair, 6) and repair.disabled and not game._barricade_button.visible,
		"The intermission shows the partial repair centrally, disabled at five coins")
	_mouse_click(repair)
	_expect(game.battle.barricade_hp == 4 and game.battle.coins == 5,
		"An unaffordable intermission repair cannot alter health or coins")
	game.battle.coins = 10
	game._refresh_overlay()
	game._refresh()
	await _same_layout(game, stable_layout, "Intermission partial repair")
	repair = game._overlay.find_child("RepairBarricade", true, false) as Button
	_expect(_repair_price_is(repair, 6) and not repair.disabled, "The central repair displays and enables the six-coin price")
	_mouse_click(repair)
	_expect(game.battle.phase == "intermission" and game.battle.barricade_hp == DefenseBattle.BARRICADE_MAX_HP
		and game.battle.coins == 4 and game.battle.wall_hp == wall_before
		and game._overlay.find_child("RepairBarricade", true, false) == null,
		"The central repair restores full HP, deducts exactly six coins and removes the redundant action")
	game.battle.coins = prior_coins
	game.battle.barricade_hp = prior_hp
	game._refresh_overlay()
	game._refresh()


func _expect_required_frozen(game: Control) -> void:
	var pending_time: float = game._transition_left
	var game_time: float = game.battle._elapsed
	var frozen_quiz: Dictionary = game.quiz.duplicate(true)
	var wave: int = game.battle.wave
	var initial_xp: int = game.battle.xp
	var start_ammo := _ammo(game, "bow")
	var expected_range: int = int(game.battle.weapons["bow"]["range"])
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.physical_keycode = KEY_ESCAPE
	game._close_upgrade()
	_expect(_required_modal(game), "Close handler cannot dismiss a required upgrade")
	game._unhandled_input(escape)
	_expect(_required_modal(game), "Escape cannot dismiss a required upgrade")
	game._close_quiz()
	game._begin_wave()
	_expect(_required_modal(game) and game.quiz == frozen_quiz and game.battle.wave == wave,
		"Closing the completed quiz or starting another wave cannot bypass a required upgrade")
	game._purchase("bow", "invalid_branch")
	game._purchase("crossbow", "range")
	_expect(_required_modal(game) and game.battle.upgrade_points == 1
		and int(game.battle.weapons["bow"]["range"]) == expected_range
		and int(game.battle.weapons.get("crossbow", {}).get("level", -1)) == 0,
		"Invalid branches and unowned weapons cannot dismiss a required upgrade")
	var previous_hp: int = game.battle.barricade_hp
	var previous_coins: int = game.battle.coins
	game.battle.barricade_hp = 4
	game.battle.coins = maxi(previous_coins, game.battle.barricade_repair_cost())
	var available_coins: int = game.battle.coins
	game._refresh()
	_expect(game._barricade_button.disabled, "Barricade repair is disabled during a required upgrade even if affordable")
	game._repair_barricade()
	_expect(_required_modal(game) and game.quiz == frozen_quiz and game.battle.barricade_hp == 4
		and game.battle.coins == available_coins, "An affordable repair cannot bypass the required upgrade or consume coins")
	game.battle.barricade_hp = previous_hp
	game.battle.coins = previous_coins
	game._refresh()
	_advance(game, 0.64)
	_expect(is_equal_approx(game._transition_left, pending_time) and is_equal_approx(game.battle._elapsed, game_time)
		and game.battle.xp == initial_xp and _ammo(game, "bow") == start_ammo,
		"A required upgrade freezes both the wave and the completed answer's transition timer")


func _expect_level_then_wave_result() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._begin_wave()
	_targets(game, 0.40)
	game.battle.enemies[0]["hp"] = 1.0
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.weapons["sling"]["ammo"] = 0
	game.battle.xp = game.battle.xp_needed() - 1
	game._weapon_pressed("bow")
	_advance(game, 0.04)
	_expect(not game.battle.projectiles_in_flight().is_empty(), "An arrow is airborne toward the last enemy")
	await _settle_layout()
	_mouse_click(game._answer_buttons[int(game.quiz["answer_index"])])
	_advance(game, 0.80)
	_expect(game._overlay.find_child("LevelUpPanel", true, false) != null and _required_modal(game)
		and game.battle.phase == "wave" and game.battle.remaining_enemies() == 1,
		"The level-up panel holds the airborne last shot until a stat is chosen")
	_expect(game._overlay.find_child("OpenArmory", true, false) == null
		and _overlay_button(game, "다음 웨이브") == null and _overlay_button(game, "메인 메뉴") == null,
		"A mandatory upgrade exposes only its own actions")
	await _click_overlay_button(_branch_button(game, "range"), "The required range choice")
	_advance(game, 0.8)
	var newest_word: String = game.bank.entries[game.bank.unlocked_count - 1]["word"]
	_expect(game.battle.phase == "intermission" and game._overlay.find_child("WaveResult", true, false) != null
		and not _overlay_shows_text(game, newest_word) and game._overlay.find_child("LevelUpPanel", true, false) == null and _branch_button(game, "range") == null
		and _overlay_button(game, "새 단어") == null and _overlay_button(game, "다음 웨이브") != null,
		"The last hit opens only the wave result with its next-wave action")
	_expect(game.battle.upgrade_points == 0 and game.battle.weapons["bow"]["range"] == 1
		and game.battle.study_level == 2 and game.bank.unlocked_count == 9,
		"Closing both events in sequence preserves one level, one word and one spent upgrade")
	game.queue_free()


func _expect_boss_music_blend() -> void:
	var chapter := _instantiate_without_saves()
	if chapter == null:
		return
	root.add_child(chapter)
	chapter.set_process(false)
	chapter._begin_wave()
	_advance(chapter, 0.04)
	var ambient_normal: float = chapter._music.volume_db
	var boss_hidden: float = chapter._boss_music.volume_db
	_expect(not chapter._boss_music_active and is_zero_approx(chapter._boss_music_mix)
		and boss_hidden < ambient_normal, "Normal waves play the ambient track with the boss track quiet")
	_targets(chapter, 1.12, "boss")
	_advance(chapter, 0.10)
	_expect(chapter._boss_music_active and chapter._boss_music_mix > 0.0 and chapter._boss_music_mix < 1.0
		and chapter._music.volume_db < ambient_normal and chapter._boss_music.volume_db > boss_hidden,
		"Boss entry raises the boss track and lowers the ambient track without a hard cut")
	_advance(chapter, 1.65)
	var boss_normal: float = chapter._boss_music.volume_db
	_expect(chapter._boss_music_mix > 0.97 and boss_normal > chapter._music.volume_db + 3.0,
		"The boss soundtrack becomes dominant while the boss remains on the field")
	chapter._music_button.pressed.emit()
	_expect(not chapter.music_on and chapter.field.sound_enabled and
		(DisplayServer.get_name() == "headless" or (chapter._music.stream_paused and chapter._boss_music.stream_paused)),
		"Muting during a boss fight pauses both active soundtrack players without muting effects")
	chapter._music_button.pressed.emit()
	_expect(chapter.music_on and not chapter._music.stream_paused and not chapter._boss_music.stream_paused,
		"Unmuting during a boss fight resumes both soundtrack players")
	chapter._weapon_pressed("bow")
	_correct(chapter)
	_advance(chapter, 0.12)
	_expect(chapter._voice_playing and chapter._boss_music.volume_db < boss_normal - 3.0
		and not chapter._boss_music.stream_paused and chapter._boss_music_mix > 0.97,
		"An answer pronunciation ducks the boss music without pausing it or changing the selected track")
	chapter._voice_finished()
	_advance(chapter, 0.16)
	_expect(not chapter._voice_playing and is_equal_approx(chapter._boss_music.volume_db, boss_normal),
		"The boss soundtrack restores when the pronunciation finishes")
	chapter._close_quiz()
	_targets(chapter, 1.12, "walker")
	_advance(chapter, 0.10)
	_expect(chapter.battle.phase == "wave" and not chapter._boss_music_active
		and chapter._boss_music_mix > 0.0 and chapter._boss_music_mix < 1.0,
		"If the boss is gone but other enemies are still alive the mix fades back gradually")
	_advance(chapter, 1.65)
	_expect(chapter._boss_music_mix < 0.03 and is_equal_approx(chapter._music.volume_db, ambient_normal)
		and chapter._boss_music.volume_db < chapter._music.volume_db - 3.0,
		"Ambient volume returns after the boss is gone, even in the same wave")
	chapter.queue_free()


func _expect_boss_clear_hold() -> void:
	var chapter := _instantiate_without_saves()
	if chapter == null:
		return
	root.add_child(chapter)
	chapter.set_process(false)
	var finale := DefenseBattle.total_waves()
	for boss_wave in [5, 10, 15, 20, 27, finale]:
		_expect(DefenseBattle.is_boss_wave(boss_wave), "The chosen fixture wave %d is a stage-local boss wave" % boss_wave)
		chapter._reset_run()
		chapter.battle.wave = boss_wave - 1
		chapter._begin_wave()
		# Jump to the last enemy. Use the model's regular lethal hit and
		# end-of-wave events, leaving an answer sound active over the clear.
		var boss_kind := DefenseBattle.boss_kind_for_wave(boss_wave)
		_targets(chapter, 1.12, boss_kind)
		chapter.battle._spawn_index = chapter.battle._active_schedule.size()
		_advance(chapter, 1.65)
		chapter._weapon_pressed("bow")
		_correct(chapter)
		var answer_audio := _answer_voice_path(chapter)
		chapter.battle._apply_hit(chapter.battle.enemies[0], "bow", 100.0)
		_advance(chapter, 0.02)
		var expected_phase := "intermission"
		if boss_wave == finale:
			expected_phase = "won"
		elif chapter.battle.stage_wave() == chapter.battle.stage_limit():
			expected_phase = "stage_clear"
		var has_collapse: bool = chapter.field._effects.any(func(effect: Dictionary) -> bool:
			return effect["type"] == "collapse" and effect["text"] == boss_kind)
		_expect(chapter.battle.phase == expected_phase and chapter._boss_clear_delay > 0.0
			and not chapter._overlay.visible and has_collapse, "Wave %d shows its boss collapse before the result panel" % boss_wave)
		_expect(chapter.quiz.is_empty() and not answer_audio.is_empty() and _answer_voice_path(chapter) == answer_audio,
			"Clearing boss wave %d closes the question without cutting its answer audio" % boss_wave)
		chapter._begin_wave()
		_advance(chapter, 0.68)
		_expect(chapter.battle.wave == boss_wave and not chapter._overlay.visible,
			"Boss wave %d cannot skip its collapse by starting the next wave" % boss_wave)
		_expect(chapter._boss_music_active and chapter._boss_music_mix > 0.97,
			"Boss wave %d keeps the boss soundtrack through the collapse hold" % boss_wave)
		_advance(chapter, 0.22)
		_expect(chapter._overlay.visible and chapter.battle.phase == expected_phase,
			"Boss wave %d shows its result panel after the delay" % boss_wave)
		_advance(chapter, 1.65)
		_expect(not chapter._boss_music_active and chapter._boss_music_mix < 0.03,
			"Boss wave %d fades back to the ambient soundtrack after the result panel appears" % boss_wave)
		if boss_wave < finale:
			chapter._begin_wave()
			_expect(chapter.battle.wave == boss_wave + 1 and not chapter._overlay.visible,
				"Wave %d can start normally once the boss result is shown" % (boss_wave + 1))
	chapter.queue_free()


func _run() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		quit(1)
		return
	root.add_child(game)
	game.set_process(false)
	if game.get("field") == null or game.get("_overlay") == null:
		push_error("The game scene failed to build its field or HUD")
		quit(1)
		return
	await _settle_layout()
	_expect(game.battle.phase == "ready" and game._overlay.visible, "Shows ready screen")
	_expect(game.bank.unlocked_count == 8 and game.battle.study_level == 1, "Starts at study level 1 with eight words")
	_expect(_ammo(game, "bow") == 6 and _ammo(game, "sling") == 4, "Starts with loaded bow and sling")
	_expect_enemy_gaits(game)
	var music: AudioStreamOggVorbis = game._music.stream as AudioStreamOggVorbis
	var boss_music: AudioStreamOggVorbis = game._boss_music.stream as AudioStreamOggVorbis
	var normal_music_volume: float = game._music.volume_db
	_expect(music != null and music.get_length() > 0.0 and music.loop and music.resource_path == AMBIENT_TRACK,
		"Normal background music is a real imported looping OGG")
	_expect(boss_music != null and boss_music.get_length() > 0.0 and boss_music.loop and boss_music.resource_path == BOSS_TRACK,
		"Boss background music is a real imported looping OGG")
	var ambient_hash := FileAccess.get_sha256(AMBIENT_TRACK)
	var boss_hash := FileAccess.get_sha256(BOSS_TRACK)
	_expect(music != boss_music and not ambient_hash.is_empty() and not boss_hash.is_empty() and ambient_hash != boss_hash,
		"Ambient and boss players load different recordings")
	_expect(game.music_on and game.field.sound_enabled and not game._music.stream_paused and not game._boss_music.stream_paused,
		"Both music players and effects default on")
	game._music_button.pressed.emit()
	_expect(not game.music_on and game.field.sound_enabled and game._music_button.text == "배경음 OFF"
		and (DisplayServer.get_name() == "headless" or game._music.stream_paused),
		"Turning off the ambient soundtrack leaves effects active")
	game._effects_button.pressed.emit()
	game._music_button.pressed.emit()
	_expect(game.music_on and not game.field.sound_enabled and not game._music.stream_paused
		and not game._boss_music.stream_paused and game._music_button.text == "배경음 ON",
		"Turning both soundtrack players back on leaves muted effects off")
	game._effects_button.pressed.emit()
	_expect(game._weapons[2].icon != null and game._weapons[2].text.begins_with("쇠뇌"),
		"The third weapon presents the crossbow name and imported icon")
	var bow_muzzle: Vector2 = game.field.weapon_muzzle("bow")
	var sling_muzzle: Vector2 = game.field.weapon_muzzle("sling")
	var crossbow_muzzle: Vector2 = game.field.weapon_muzzle("crossbow")
	_expect(bow_muzzle.y < sling_muzzle.y and sling_muzzle.y < crossbow_muzzle.y,
		"The field mounts bow at the top, sling in the middle and crossbow below")
	_expect(game.field.is_weapon_mounted("bow") and game.field.is_weapon_mounted("sling")
		and not game.field.is_weapon_mounted("crossbow"), "Initial field mounts reflect owned weapons and the locked crossbow")
	_expect(is_equal_approx(game.field.weapon_gauge_fill("bow"), 1.0)
		and is_equal_approx(game.field.weapon_gauge_fill("sling"), 1.0)
		and is_zero_approx(game.field.weapon_gauge_fill("crossbow")),
		"The two loaded mounts start with filled gauges; the locked crossbow has none")
	game._begin_wave()
	_expect(game.battle.wave == 1 and not game._overlay.visible and game.battle.remaining_enemies() > 0
		and game._hud_kills.text == "남은 적 %d" % game.battle.remaining_enemies(),
		"Wave opens with all remaining enemies tracked")
	_expect(game._hud_wave.text == "스테이지 %d\n웨이브 %d/%d" % [game.battle.stage_number(), game.battle.stage_wave(), game.battle.stage_limit()],
		"The scene displays stage number and local wave count rather than the global wave index")
	_expect((not game._barricade_button.is_visible_in_tree() or game._barricade_button.disabled)
		and _shows_barricade_health(game, DefenseBattle.BARRICADE_MAX_HP), "The barricade starts intact and cannot be repaired unnecessarily")
	await _settle_layout()
	var stable_layout := _layout_rects(game)
	_expect(stable_layout[0].has_area() and stable_layout[1].has_area(), "The fixed rectangles really contain visible UI")
	_advance(game, 0.3)
	_expect(_ammo(game, "bow") == 6 and game.battle.kills == 0, "The first enemy starts beyond the shorter bow range")
	var bow_mount_fired := false
	var bow_charge_seen := false
	for _tick in 380:
		if game.battle.kills > 0:
			break
		_advance(game, 0.04)
		bow_mount_fired = bow_mount_fired or _has_mount_shot(game, "bow")
		var bow_charge: float = game.field.weapon_gauge_fill("bow")
		bow_charge_seen = bow_charge_seen or (bow_charge > 0.08 and bow_charge < 0.88)
	_expect(_ammo(game, "bow") <= 4 and game.battle.kills == 1 and game.quiz.is_empty(),
		"The first enemy must approach, then takes at least two automatic bow shots without a quiz")
	_expect(bow_mount_fired, "An actual autonomous bow shot and flash start at the upper mount")
	_expect(bow_charge_seen, "The bow gauge visibly advances during its actual fire interval")
	_expect(game.battle.xp == 0, "Automatic kills do not unlock vocabulary")
	game._weapon_pressed("trap")
	_expect(game.battle.trap_lanes() == [0] and game.quiz.is_empty(), "Trap still places manually without a quiz")

	_targets(game, 1.12)
	game.battle.weapons["bow"]["ammo"] = 0
	game._weapon_pressed("bow")
	_expect(_asks(game, "reverse", "meaning", "word"),
		"Empty bow offers four Vietnamese spellings from a Korean meaning, even without a target")
	_expect(_offer(game) == "정답 시 +4발" and game._weapons[0].tooltip_text.contains("4발")
		and game._weapons[1].tooltip_text.contains("4발"), "Bow and sling advertise their standard refill; the quiz shows the exact amount")
	if game.quiz.is_empty():
		quit(1)
		return
	await _same_layout(game, stable_layout, "Bow reverse question")
	var default_answer_palettes := _answer_palettes(game)
	var selected_wrong_index := _wrong_index(game)
	var wrong_audio := _choice_audio(game, selected_wrong_index)
	var wrong_bow_turn: int = game.quiz.get("turn", -1)
	_wrong(game)
	_expect(_ammo(game, "bow") == 0 and game.battle.xp == 0 and not game._quiz_feedback.text.is_empty(),
		"Wrong answer shows feedback but grants neither ammo nor XP")
	_expect_wrong_highlights(game, selected_wrong_index, default_answer_palettes)
	_expect(not wrong_audio.is_empty() and wrong_audio != str(game.quiz.get("word_audio", ""))
		and _answer_voice_path(game) == wrong_audio, "An incorrect bow tap reads the selected Vietnamese option, not the correct word")
	_advance(game, 1.66)
	_expect(int(game.quiz.get("turn", -1)) == wrong_bow_turn and game._answer_locked,
		"The wrong-answer feedback remains past 1.55 seconds if the selected pronunciation has not finished")
	await _same_layout(game, stable_layout, "Wrong answer highlights")
	game._voice_finished()
	_advance(game, 0.04)
	_expect(game.quiz.get("mode") == "reverse" and int(game.quiz.get("turn", -1)) > wrong_bow_turn,
		"Wrong bow answer retries the same type once its audio and minimum feedback finish")
	_expect_highlights_reset(game, default_answer_palettes)
	var first_bow_turn: int = game.quiz.get("turn", -1)
	var before := Time.get_ticks_usec()
	var answer: int = game.quiz["answer_index"]
	_correct(game)
	var handled_us := Time.get_ticks_usec() - before
	game._answer_pressed(answer)
	_expect(_ammo(game, "bow") == 4 and game.battle.xp == 1 and handled_us < 100_000,
		"One correct tap quickly grants four ammo and one XP with no double award")
	_expect(game.field._shots.is_empty(), "Refill by itself does not fire at a distant target")
	_expect(_answer_voice_path(game) == str(game.quiz.get("word_audio", "")), "A correct bow tap reads the selected Vietnamese word")
	game._voice_finished()
	_advance(game, 0.20)
	_expect(game._answer_locked and int(game.quiz.get("turn", -1)) == first_bow_turn,
		"Finishing pronunciation early does not skip the minimum feedback time")
	_advance(game, 0.24)
	_expect(_asks(game, "reverse", "meaning", "word") and int(game.quiz.get("turn", -1)) > first_bow_turn
		and _ammo(game, "bow") == 4 and game.battle.xp == 1, "A correct answer brings a new bow question while more ammo can fit")
	await _same_layout(game, stable_layout, "Consecutive bow question")
	game._quiz_cancel.pressed.emit()
	_expect(game.quiz.is_empty(), "The visible close button exits consecutive supply")
	await _same_layout(game, stable_layout, "Manual return from continuous quiz")
	game.battle.weapons["bow"]["ammo"] = _capacity(game, "bow") - 2
	game._weapon_pressed("bow")
	_expect(_offer(game) == "정답 시 +2발" and game.battle.reload_preview("bow") == 2,
		"A near-full bow previews the actual two-round refill, not its standard four")
	_correct(game)
	_expect(_ammo(game, "bow") == _capacity(game, "bow"), "The near-full refill matches its preview")
	_expect(game.battle.study_level == 1 and game.bank.unlocked_count == 8 and not game._overlay.visible,
		"No new words or enhancement dialog before reaching the XP threshold")
	game._voice_finished()
	_advance(game, 0.44)
	_expect(game.quiz.is_empty(), "Continuous supply returns to battle once the magazine reaches capacity")

	game.battle.weapons["bow"]["ammo"] = 0
	game._weapon_pressed("bow")
	_targets(game, 1.12)
	var first_range: float = game.battle.weapon_reach("bow")
	var previewed_range: float = game.battle.next_weapon_reach("bow")
	var leveled_bow_turn: int = game.quiz.get("turn", -1)
	var leveled_bow_audio: String = game.quiz.get("word_audio", "")
	_correct(game)
	_expect(game.battle.study_level == 2 and game.battle.xp == 0 and game.battle.xp_needed() == 5,
		"Third correct answer levels up and increases the next threshold")
	_expect(game.battle.upgrade_points == 1 and game.bank.unlocked_count == 9 and _ammo(game, "bow") == 4,
		"A level-up completes the answer's ammo and immediate word unlock before mandatory selection")
	_expect(_required_modal(game) and not game.quiz.is_empty(),
		"Required selection opens on the level-up answer's own frame before the quiz transitions")
	_expect(not leveled_bow_audio.is_empty() and _answer_voice_path(game) == leveled_bow_audio,
		"Opening the required upgrade does not stop the selected answer's pronunciation")
	_expect_level_up_effect(game, "Bow level-up")
	for branch in ["range", "rate", "power", "projectiles", "capacity"]:
		var choice := _branch_button(game, branch)
		_expect(choice != null and not choice.disabled, "Required modal offers the eligible %s branch" % branch)
	var range_button := _branch_button(game, "range")
	var shown_range := range_button.text if range_button != null else ""
	_expect(shown_range.contains(_range_format(first_range)) and shown_range.contains("→"),
		"The range choice displays its actual previous value and a new value")
	var power_button := _branch_button(game, "power")
	var power_preview := "%.2f → %.2f" % [game.battle.weapon_damage("bow"), game.battle.next_weapon_damage("bow")]
	_expect(power_button != null and power_button.text.contains(power_preview),
		"The power choice displays the actual previous and next damage as decimals")
	await _same_layout(game, stable_layout, "Required modal")
	_expect_required_frozen(game)
	var coins: int = game.battle.coins
	_targets(game, (first_range + previewed_range) * 0.5)
	_expect(not game.battle.has_target("bow", 0), "A target beyond the original range is not targetable before spending")
	if range_button != null:
		range_button.pressed.emit()
	var bow: Dictionary = game.battle.weapons["bow"]
	var upgraded_range: float = game.battle.weapon_reach("bow")
	_expect(not _required_modal(game) and not game._overlay.visible,
		"A valid enhancement closes the required modal automatically")
	_expect(_answer_voice_path(game) == leveled_bow_audio, "Confirming the upgrade preserves the active answer pronunciation")
	_expect(bow["range"] == 1 and bow["power"] == 0 and bow["projectiles"] == 0 and bow["rate"] == 0
		and int(bow.get("capacity", 0)) == 0, "Spending one point upgrades only the selected stat")
	_expect(upgraded_range > first_range and shown_range.contains(_range_format(upgraded_range))
		and game.battle.has_target("bow", 0), "The previewed range becomes real targeting reach")
	_expect(game.battle.upgrade_points == 0 and game.battle.coins == coins and game.bank.unlocked_count == 9,
		"Stat upgrade spends one point but does not spend coins or unlock vocabulary")
	game._purchase("bow", "power")
	_expect(bow["power"] == 0, "A second stat cannot be bought without another point")
	_targets(game, 1.12)
	_advance(game, 0.34)
	_expect(int(game.quiz.get("turn", -1)) == leveled_bow_turn and game._answer_locked,
		"Resumed supply still waits for the selected pronunciation to finish")
	game._voice_finished()
	_advance(game, 0.04)
	_expect(_asks(game, "reverse", "meaning", "word") and int(game.quiz.get("turn", -1)) > leveled_bow_turn,
		"Supply resumes on a new question after the required choice without a second close action")
	await _same_layout(game, stable_layout, "Consecutive question after required enhancement")

	game.battle.weapons["bow"]["ammo"] = 0
	game._weapon_pressed("bow")
	game.battle.traps.clear()
	_targets(game, game.battle.weapon_reach("sling") - 0.04)
	var sling_ammo := _ammo(game, "sling")
	_advance(game, 0.04)
	_expect(_has_mount_shot(game, "sling"), "An actual autonomous sling shot and flash start at the middle mount")
	_expect(game.quiz.get("mode") == "reverse" and _ammo(game, "sling") < sling_ammo,
		"Other loaded weapons keep firing during a study question")
	_correct(game)
	game._voice_finished()
	_advance(game, 0.44)
	_targets(game, 1.12)
	game.battle.weapons["sling"]["ammo"] = _capacity(game, "sling") - 4
	game._weapon_pressed("sling")
	_expect(game.quiz_weapon == "sling" and _asks(game, "meaning", "word", "meaning") and _offer(game) == "정답 시 +4발",
		"Switching weapons interrupts bow supply with the sling's four Korean meanings and four-ammo preview")
	await _same_layout(game, stable_layout, "Sling meaning question")
	var sling_audio: String = game.quiz.get("word_audio", "")
	var sling_wrong_turn: int = game.quiz.get("turn", -1)
	_wrong(game)
	_expect(not sling_audio.is_empty() and _answer_voice_path(game) == sling_audio,
		"Selecting a Korean meaning reads the question's Vietnamese word even for a wrong answer")
	game._voice_finished()
	_advance(game, 1.52)
	_expect(int(game.quiz.get("turn", -1)) == sling_wrong_turn and game._answer_locked
		and game._quiz_feedback.text.begins_with("오답"), "A completed pronunciation still leaves the verdict visible before 1.55 seconds")
	_advance(game, 0.06)
	_expect(int(game.quiz.get("turn", -1)) > sling_wrong_turn and not game._answer_locked,
		"Wrong-answer feedback permits a new question after 1.55 seconds once pronunciation has ended")
	game._close_quiz()
	_expect(game._ammo_bars[0].max_value == 12.0 and game._ammo_bars[1].max_value == 10.0,
		"Each weapon maintains its own ammo gauge capacity")

	for _iteration in range(850):
		if game.battle.phase != "wave":
			break
		if _ammo(game, "bow") <= 4:
			game.battle.reload_weapon("bow")
		_advance(game, 0.18)
	_expect(game.battle.phase == "intermission" and game._overlay.visible, "Wave ends on the separate result screen")
	await _expect_intermission_repair(game, stable_layout)
	if not game.battle.weapons.has("crossbow"):
		push_error("The crossbow must be available in the loadout")
		quit(1)
		return
	var unlock_cost: int = game.battle.get_cost("crossbow")
	var saved_coins: int = game.battle.coins
	_expect(unlock_cost == 24 and not game.battle.weapons.has("cannon"), "The crossbow replaces the old third weapon at a fixed 24 coins")
	await _click_overlay_button(game._overlay.find_child("OpenArmory", true, false) as Button, "Open the armory")
	_expect(game._overlay.find_child("WeaponArmory", true, false) != null and
		game._overlay.find_child("WaveResult", true, false) == null and _overlay_button(game, "다음 웨이브") == null,
		"The optional armory has its own controls and does not display wave navigation")
	await _click_overlay_button(_overlay_button(game, "쇠뇌"), "Select the unowned crossbow")
	await _click_overlay_button(_overlay_button(game, "쇠뇌 도입"), "Purchase the crossbow")
	_expect(game.battle.weapons["crossbow"]["level"] == 1 and _ammo(game, "crossbow") == 1
		and _capacity(game, "crossbow") == 6 and game.battle.coins == saved_coins - 24,
		"Buying the crossbow spends its coin cost and starts with one loaded bolt out of six")
	_expect(game.field.is_weapon_mounted("crossbow"),
		"Buying the crossbow immediately fills the lower mount on the field")
	_expect(game.bank.unlocked_count == 9 and game.battle.study_level == 2,
		"Buying the crossbow does not open new vocabulary")
	await _click_overlay_button(game._overlay.find_child("BackToWaveResult", true, false) as Button, "Leave the armory")
	_expect(game._overlay.find_child("WaveResult", true, false) != null and game.battle.wave == 1,
		"Returning from the armory restores the same wave result")
	await _click_overlay_button(_overlay_button(game, "다음 웨이브"), "Start the next wave")
	await _expect_barricade_repair(game, stable_layout)
	_targets(game, 1.12)
	game.field.reset_feedback()
	game._weapon_pressed("crossbow")
	_expect(_has_tone_spellings(game) and ResourceLoader.exists(game.quiz.get("audio", "")),
		"Crossbow opens a bundled listening question with two or six written spellings")
	_expect(_offer(game) == "정답 시 +2발" and game._weapons[2].tooltip_text.contains("2발"),
		"Crossbow advertises two bolts for a single correct answer")
	if game.quiz.is_empty():
		quit(1)
		return
	_expect(game._audio_blocks_choices, "Tone choices wait for the first playback")
	var crossbow_xp: int = game.battle.xp
	_correct(game)
	_expect(game._audio_blocks_choices and not game._answer_locked and _ammo(game, "crossbow") == 1
		and game.battle.xp == crossbow_xp, "A tone cannot be answered before its first playback")
	_advance(game, 0.12)
	_expect(game._voice_playing and game._music.volume_db < normal_music_volume - 3.0 and not game._music.stream_paused,
		"The music ducks without pausing while the listening clip plays")
	await _same_layout(game, stable_layout, "Crossbow tone-spelling question")
	game._voice_finished()
	_advance(game, 0.12)
	_expect(not game._voice_playing and is_equal_approx(game._music.volume_db, normal_music_volume),
		"The music volume restores as soon as the voice playback ends")
	var first_tone_turn: int = game.quiz.get("turn", -1)
	var first_tone_audio: String = game.quiz.get("word_audio", "")
	_wrong(game)
	_expect(_ammo(game, "crossbow") == 1 and game.battle.xp == crossbow_xp and not _required_modal(game),
		"A wrong tone grants neither bolts nor XP")
	_expect(not first_tone_audio.is_empty() and _answer_voice_path(game) == first_tone_audio,
		"Selecting a tone spelling replays the original recorded Vietnamese word")
	game._voice_finished()
	_advance(game, 1.66)
	_expect(_has_tone_spellings(game) and int(game.quiz.get("turn", -1)) > first_tone_turn and game._audio_blocks_choices,
		"A failed tone spelling is replaced by a fresh listening question")
	game.battle.xp = game.battle.xp_needed() - 1
	var crossbow_capacity := _capacity(game, "crossbow")
	var crossbow_level: int = game.battle.study_level
	var leveled_tone_turn: int = game.quiz.get("turn", -1)
	game._voice_finished()
	_correct(game)
	_expect(_ammo(game, "crossbow") == 3 and game.battle.study_level == crossbow_level + 1 and game.bank.unlocked_count == 10,
		"One correct tone immediately adds two bolts and unlocks vocabulary if it levels the player")
	_expect(game.field._shots.is_empty() and is_equal_approx(game._ammo_bars[2].value, 3.0),
		"Tone feedback immediately updates the third ammo gauge without producing a shot")
	_expect(_required_modal(game) and game.quiz.get("mode") == "tone",
		"A crossbow level-up opens its own required selection on the answer frame")
	_expect_level_up_effect(game, "Crossbow level-up")
	var modal_quiz: Dictionary = game.quiz.duplicate(true)
	_advance(game, 0.45)
	_expect(_required_modal(game) and game.quiz == modal_quiz,
		"The completed tone question does not advance while a required choice is pending")
	game._select_shop("crossbow")
	var capacity_button := _branch_button(game, "capacity")
	_expect(capacity_button != null and not capacity_button.disabled and capacity_button.text.contains("+2"),
		"The crossbow upgrade choice previews two additional bolts of capacity")
	if capacity_button != null:
		capacity_button.pressed.emit()
	_expect(not game._overlay.visible and _capacity(game, "crossbow") == crossbow_capacity + 2 and _ammo(game, "crossbow") == 3,
		"Crossbow capacity increases by two while preserving its three loaded bolts")
	game._voice_finished()
	_advance(game, 0.34)
	_expect(_has_tone_spellings(game) and int(game.quiz.get("turn", -1)) > leveled_tone_turn and game._audio_blocks_choices,
		"Crossbow opens another spelling question with gated playback once the required point is spent")
	await _same_layout(game, stable_layout, "Consecutive tone question")
	game._close_quiz()
	game.battle.weapons["crossbow"]["ammo"] = _capacity(game, "crossbow") - 1
	game._weapon_pressed("crossbow")
	_expect(_offer(game) == "정답 시 +1발" and game.battle.reload_preview("crossbow") == 1,
		"A nearly loaded crossbow accurately previews one bolt, not its standard two")
	game._voice_finished()
	_correct(game)
	game._voice_finished()
	_advance(game, 0.34)
	_expect(game.quiz.is_empty() and _ammo(game, "crossbow") == _capacity(game, "crossbow"),
		"The final correct tone caps the magazine and stops consecutive supply")
	await _same_layout(game, stable_layout, "Return after filling the crossbow")
	game.battle.weapons["crossbow"]["ammo"] = 3
	game.battle.weapons["bow"]["ammo"] = 0
	game.battle.weapons["sling"]["ammo"] = 0
	_targets(game, 0.25, "armor")
	_advance(game, 0.04)
	_expect(_ammo(game, "crossbow") == 2 and game.field._shots.size() == 1 and game.field._shots[0]["weapon"] == "crossbow",
		"Crossbow automatically consumes one loaded bolt when a target enters range")
	_expect(_has_mount_shot(game, "crossbow"), "An actual autonomous crossbow shot and flash start at the lower mount")
	_expect(not game.field._shots.is_empty() and is_equal_approx(float(game.field._shots[0]["flight"]), 0.66),
		"The arena gives each displayed bolt the model's readable flight duration")
	_expect(game.field.weapon_gauge_fill("crossbow") <= 0.05 and game.field.weapon_gauge_fill("bow") == 0.0
		and game.field.weapon_gauge_fill("sling") == 0.0,
		"The live crossbow gauge empties on fire while unstocked weapons stay empty")

	_targets(game, 1.12)
	game.battle.weapons["bow"]["ammo"] = 1
	var bow_capacity := _capacity(game, "bow")
	game.battle.xp = game.battle.xp_needed() - 1
	game._weapon_pressed("bow")
	_correct(game)
	_expect(_required_modal(game) and _ammo(game, "bow") == 5,
		"Later levels still require a new selection while keeping the latest bow refill")
	game._purchase("bow", "capacity")
	_expect(not game._overlay.visible and _capacity(game, "bow") == bow_capacity + 4 and _ammo(game, "bow") == 5,
		"Bow capacity increases by four while preserving its current rounds")
	game._voice_finished()
	_advance(game, 0.34)
	_expect(_asks(game, "reverse", "meaning", "word"), "The expanded bow magazine can continue to accept supply after leveling")
	game.battle.weapons["bow"]["ammo"] = _capacity(game, "bow") - 1
	game.battle.xp = game.battle.xp_needed() - 1
	# The preceding selection opened the next quiz. A final refill can both
	# max the magazine and require spending another upgrade point.
	_correct(game)
	_expect(_required_modal(game) and _ammo(game, "bow") == _capacity(game, "bow"),
		"A correct answer that fills the magazine still opens its own mandatory upgrade")
	var previewed_power: float = game.battle.next_weapon_damage("bow")
	game._select_shop("bow")
	var apply_power := _branch_button(game, "power")
	if apply_power != null:
		apply_power.pressed.emit()
	game._voice_finished()
	_advance(game, 0.34)
	_expect(game.quiz.is_empty() and not game._overlay.visible
		and is_equal_approx(game.battle.weapon_damage("bow"), previewed_power),
		"Spending the mandatory point applies the stated damage and closes supply if the magazine is full")
	game._weapon_pressed("bow")
	_expect(game.quiz.is_empty() and _ammo(game, "bow") == _capacity(game, "bow"),
		"A full magazine does not open another supply question")
	game._toggle_effects()
	game._toggle_motion()
	_expect(not game.field.sound_enabled and game.field.reduced_motion, "Accessibility settings still reach the field")
	game._reset_run()
	_expect(game.battle.wave == 0 and game.bank.unlocked_count == 8 and game.battle.study_level == 1
		and game.battle.upgrade_points == 0 and _ammo(game, "bow") == 6 and not game.get("_required_upgrade")
		and game.battle.barricade_hp == DefenseBattle.BARRICADE_MAX_HP,
		"New run resets study, mandatory selection and battle together")
	_expect(not game.field.is_weapon_mounted("crossbow"), "A new run empties and relocks the lower weapon mount")
	game.queue_free()
	await process_frame
	await _expect_tone_spelling_layouts()
	await process_frame
	await _expect_level_then_wave_result()
	await process_frame
	_expect_boss_music_blend()
	await process_frame
	_expect_boss_clear_hold()
	await process_frame
	print("Word Defense scene integration: %d/%d checks; tap handler %d us." % [_checks - _failures, _checks, handled_us])
	quit(1 if _failures > 0 else 0)
