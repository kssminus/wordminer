extends SceneTree
## Drive the real scene through the same handlers used by touch.

const AMBIENT_TRACK := "res://assets/music/dread-watch.ogg"
const BOSS_TRACK := "res://assets/music/boss-siege.ogg"
const STARTING_AMMO := 10
const ENEMY_KINDS := ["walker", "runner", "armor", "dog", "shield", "bear", "boss"]
const GroundedGait = preload("res://game/grounded_gait.gd")
const BipedWalk = preload("res://game/biped_walk.gd")
const SupplyQuizFixture = preload("res://tests/supply_quiz_fixture.gd")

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
	elif game._dock_stats.is_visible_in_tree():
		for item in game._dock_stats.find_children("*", "Control", true, false):
			if (item is Label or item is Button) and item.is_visible_in_tree():
				var bounds: Rect2 = item.get_global_rect()
				_expect(bounds.has_area() and expected[0].encloses(bounds), "%s fits %s in the dock" % [step, item.name])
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


func _equip_for_fixture(game: Control, weapon: String) -> void:
	game.battle.weapons[weapon]["level"] = 1
	game._refresh()


func _expect_weapon_stats(game: Control, weapon: String) -> void:
	var panel: Control = game._dock_stats
	_expect(game._inspected_weapon == weapon and game._dock_frame.is_ancestor_of(panel) and panel.is_visible_in_tree()
		and not game._upgrade_open and not game._overlay.visible and not game._dock_idle.visible and not game._dock_quiz.visible,
		"Inspecting %s uses only the supply dock and leaves the battlefield visible" % weapon)
	var title := panel.find_child("WeaponStats", true, false) as Label
	var gear: Dictionary = game.battle.weapons[weapon]
	var status := "Lv.%d" % gear.level if gear.level > 0 else "미보유"
	_expect(title != null and title.is_visible_in_tree() and title.text.begins_with(game.WEAPON_NAMES[weapon])
		and title.text.contains(status), "%s shows the current weapon level or ownership" % weapon)
	for branch in ["power", "range", "rate", "capacity"]:
		var stat := panel.find_child("Stat_" + branch, true, false) as Label
		var value := game._stats_values.get(branch) as Label
		var rank: int = game.battle.upgrade_rank(weapon, branch)
		_expect(stat != null and stat.is_visible_in_tree() and stat.text.contains(game.BRANCH_NAMES[branch])
			and stat.text.contains("%d/%d" % [rank, DefenseBattle.RANK_CAPS[branch]])
			and value != null and value.is_visible_in_tree() and value.text == game._upgrade_value(weapon, branch, rank)
			and title != null and not title.text.contains(game.BRANCH_NAMES[branch]),
			"%s shows its current %s rank and value separately from the title" % [weapon, branch])


func _shows_shared_ammo(game: Control, amount: int, capacity: int) -> bool:
	return game.battle.ammo == amount and game.battle.ammo_capacity() == capacity \
		and game._supply_button.text.contains("%d / %d" % [amount, capacity]) \
		and game._ammo_bar.value == amount and game._ammo_bar.max_value == capacity


func _range_format(reach: float) -> String:
	return "%.3f%%" % (reach * 100.0 / DefenseBattle.SPAWN_REACH)


func _expect_first_upgrade(game: Control, branch: String, cap: int) -> void:
	var choice := _branch_button(game, branch)
	var text := choice.text if choice != null else ""
	var preview := text.replace("\n→ ", " → ").get_slice("\n", 1).split(" → ")
	_expect(choice != null and not choice.disabled and text.contains("0/%d" % cap)
		and preview.size() == 2 and preview[0] != preview[1],
		"The first %s upgrade shows the %d-rank limit and a visible stat change" % [branch, cap])


func _targets(game: Control, x: float, kind: String = "walker") -> void:
	game.battle.enemies.clear()
	game.battle._spawn_enemy(kind, x)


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


func _choices_ready(game: Control) -> bool:
	return not game._answer_buttons.is_empty() and game._answer_buttons.all(
		func(button: Button) -> bool: return button.is_visible_in_tree() and not button.disabled)


func _answer_voice_path(game: Control) -> String:
	return game._voice.stream.resource_path if game._voice_is_answer and game._voice.stream != null else ""


func _asks(game: Control, mode: String, clue: String, answer: String) -> bool:
	var options: Array = game.quiz.get("options", [])
	var answer_index: int = game.quiz.get("answer_index", -1)
	return game.quiz.get("mode") == mode and options.size() == 4 and answer_index >= 0 and answer_index < options.size() \
		and game._quiz_prompt.text.contains(str(game.quiz.get(clue, ""))) and options[answer_index] == game.quiz.get(answer) \
		and game._answer_buttons.all(func(button: Button) -> bool: return button.get_theme_font_size("font_size") == 26)


func _has_tone_choices(game: Control) -> bool:
	var options: Array = game.quiz.get("options", [])
	return game.quiz.get("mode") == "tone" and options.size() in [2, 4] \
		and options[game.quiz.answer_index] == game.quiz.word and game.quiz.audio.is_empty() \
		and game._quiz_prompt.text == DefenseQuizBank.tone_prompt(game.quiz.word, game.quiz.meaning) \
		and game._quiz_replay.visible and not game._audio_blocks_choices \
		and game._answer_buttons.all(func(button: Button) -> bool: return button.get_theme_font_size("font_size") == 26)


func _expect_practice_progress() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._begin_wave()
	game.battle.award_study_xp(game.battle.xp_needed())
	game._deliver_events()
	_expect(game.bank.unlocked_count == 8 and _required_modal(game) and _branch_button(game, "power") != null,
		"Leveling before six correct answers gives an upgrade without an extra word")
	game._purchase("sling", "power")
	game.battle.study_level = DefenseBattle.max_level()
	game.battle.upgrade_points = game.battle.study_level - 2
	game.battle.ammo = 0
	game.bank.listening_enabled = false
	game._open_supply()
	for i in 5:
		_correct(game)
	_expect(game.bank.practice_correct == 5 and not _required_modal(game), "Five correct answers keep the current word set")
	_wrong(game)
	_correct(game)
	_expect(game.bank.unlocked_count == 9 and game._word_only and game._unlocked_preview.size() == 1,
		"At max level six correct answers open one word without waiting for a level")
	var points: int = game.battle.upgrade_points
	game._reset_run()
	game._continue_saved_game()
	_expect(game._word_only and game._unlocked_preview.size() == 1, "A pending word-only reward survives a restart")
	game._confirm_level_words()
	_expect(not _required_modal(game) and game.battle.upgrade_points == points and game.bank.practice_correct == 0
		and game._saved_progress.checkpoint.levels.is_empty(), "Acknowledging a word alone grants no extra upgrade")
	game.queue_free()


func _expect_mixed_supply() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._begin_wave()
	for weapon: String in DefenseBattle.RANGED_WEAPONS:
		_equip_for_fixture(game, weapon)
	var capacity: int = game.battle.ammo_capacity()
	var rounds := DefenseBattle.reload_amount(capacity)
	for weapon: String in DefenseBattle.RANGED_WEAPONS:
		var ammo := capacity - 3 * rounds
		game.battle.ammo = ammo
		var turn: int = game.bank.turn
		game._weapons[game.WEAPONS.find(weapon)].pressed.emit()
		_expect_weapon_stats(game, weapon)
		_expect(game.quiz.is_empty() and game.bank.turn == turn and not game._supply_button.disabled,
			"Inspecting an owned weapon issues no question and keeps supply available")
		game._supply_button.pressed.emit()
		_expect(game._dock_quiz.visible and not game._dock_stats.visible and game.bank.turn == turn + 1,
			"Shared supply switches directly from stats to one new question")
		var modes := []
		for index in 3:
			var pending: Dictionary = game.quiz.duplicate(true)
			var history: Dictionary = game.bank.quiz_state()
			var generation: int = game._question_generation
			var key := InputEventKey.new()
			key.pressed = true
			key.physical_keycode = KEY_1 + index
			game._unhandled_input(key)
			_expect_weapon_stats(game, game.WEAPONS[index])
			for answer_key in [KEY_Q, KEY_W, KEY_E, KEY_R]:
				key.physical_keycode = answer_key
				game._unhandled_input(key)
			game._answer_pressed(pending.answer_index)
			game._replay_question()
			_expect(game.bank.quiz_state() == history and game.quiz == pending and game.battle.ammo == ammo
				and not game._voice_playing, "Hidden questions ignore keyboard, answer and replay requests")
			if index == 0:
				game._weapons[index].pressed.emit()
			elif index == 1:
				game._close_weapon_stats()
			else:
				_expect(not game._supply_button.disabled, "Shared supply can return to a hidden question")
				game._supply_button.pressed.emit()
			_expect(game._inspected_weapon.is_empty() and not game._dock_stats.visible and game._dock_quiz.visible
				and game.quiz == pending and game._question_generation == generation and game.bank.quiz_state() == history,
				"Returning from weapon stats keeps the current question and answer buttons")
			var mode: String = game.quiz.get("mode", "")
			modes.append(mode)
			_expect(game._quiz_step.text == "공용 보급  ·  %s" % game.quiz.get("mode_name", "")
				and _offer(game) == "정답 시 +%d발" % rounds,
				"After checking %s, shared supply shows the current %s question and refill amount" % [weapon, mode])
			_expect((mode == "meaning" and _asks(game, mode, "word", "meaning"))
				or (mode == "reverse" and _asks(game, mode, "meaning", "word"))
				or _has_tone_choices(game), "The %s prompt and choices match %s" % [weapon, mode])
			var clip: String = game.quiz.get("word_audio", "")
			_expect(not game._voice_playing and game._quiz_replay.visible == (mode != "reverse"),
				"Vietnamese prompts start silently and offer optional audio only for a written word")
			_expect(_choices_ready(game), "All choices are available for %s on %s" % [mode, weapon])
			_correct(game)
			ammo += rounds
			_expect(not clip.is_empty() and _answer_voice_path(game) == clip,
				"The answer plays the %s word even when the next mode changes" % mode)
			_expect(_shows_shared_ammo(game, ammo, capacity) and game.battle.xp == 0,
				"Answering %s after inspecting %s refills shared ammo exactly once without awarding XP" % [mode, weapon])
			if index < 2:
				_expect(_choices_ready(game), "The next question is immediately playable during answer audio")
			game._voice_finished()
			_expect(not game._voice_playing and not game._prompt_after_answer, "Finishing feedback never starts a second recording")
		modes.sort()
		_expect(modes == ["meaning", "reverse", "tone"] and game.quiz.is_empty() and game.battle.ammo == capacity,
			"Three consecutive correct answers on %s cover every type and end at full capacity" % weapon)
	game.battle.ammo = 0
	game.battle.capacity_rank = 6
	game._open_supply()
	_expect(_shows_shared_ammo(game, 0, 45) and _offer(game) == "정답 시 +4발",
		"A 4.5-round refill preview rounds down at the exact midpoint")
	_correct(game)
	_expect(_shows_shared_ammo(game, 4, 45), "The rounded-down preview matches the actual refill")
	game.battle.capacity_rank = 7
	game._refresh()
	_expect(_shows_shared_ammo(game, 4, 46) and _offer(game) == "정답 시 +5발",
		"The next capacity rank raises the preview to five rounds without granting ammo")
	_correct(game)
	_expect(_shows_shared_ammo(game, 9, 46), "A 4.6-round refill rounds up")
	game.queue_free()


func _expect_tone_resume() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._open_menu_page("options")
	_expect(game._overlay.find_child("ToggleListening", true, false) == null, "Vietnamese has no unused listening toggle")
	game._open_menu_page("home")
	game.bank = SupplyQuizFixture.new(92)
	game.bank.fixed_mode = "tone"
	game._begin_wave()
	game._open_supply()
	var pending: Dictionary = game.quiz.duplicate(true)
	game._save_checkpoint()
	game._reset_run()
	game._listening = false
	game._continue_saved_game()
	_expect(game.battle.phase == "wave" and game.quiz == pending and _has_tone_choices(game)
		and not game._voice_playing and _choices_ready(game), "Silent tone spelling remains playable after a restart")
	_correct(game)
	_expect(_answer_voice_path(game) == pending.word_audio, "Restored questions still play the original after a choice")
	game.queue_free()


func _expect_tone_layouts() -> void:
	var chapter := _instantiate_without_saves()
	if chapter == null:
		return
	root.add_child(chapter)
	chapter.set_process(false)
	chapter.bank = SupplyQuizFixture.new(91)
	chapter.bank.fixed_mode = "tone"
	chapter._begin_wave()
	await _settle_layout()
	var stable_layout := _layout_rects(chapter)
	chapter.battle.weapons["crossbow"]["level"] = 1
	var long_phrases: Array[Dictionary] = []
	for entry in chapter.bank.entries:
		if entry.word in ["rất vui được gặp bạn", "địa chỉ người nhận", "gửi tiền vào tài khoản", "nạp tiền điện thoại"]:
			long_phrases.append(entry)
	_expect(long_phrases.size() == 4, "The course contains four long Vietnamese phrases")
	chapter.bank.entries = long_phrases
	chapter.bank.unlocked_count = long_phrases.size()
	chapter._open_supply()
	_expect(_has_tone_choices(chapter) and chapter._quiz_prompt.text.contains(chapter.quiz.meaning),
		"The entire tone-free phrase and its Korean meaning appear above the written choices")
	await _same_layout(chapter, stable_layout, "Long Vietnamese phrase options")
	var previous_size := root.size
	var previous_mode := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.size = Vector2i(800, 1280)
	await _settle_layout()
	_expect(chapter._answer_grid.columns == 1 and _has_tone_choices(chapter),
		"Rotating an open question stacks the full Vietnamese phrases")
	for button: Button in chapter._answer_buttons:
		var font := button.get_theme_font("font")
		var full_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var margins := button.get_theme_stylebox("normal").get_minimum_size().x
		_expect(full_width + margins <= button.size.x, "The complete phrase fits the portrait answer face")
	chapter._voice_finished()
	var previous_turn: int = chapter.quiz.turn
	_mouse_click(chapter._answer_buttons.back())
	_expect(int(chapter.quiz.turn) > previous_turn and _choices_ready(chapter),
		"Tapping the last portrait row immediately opens the next playable question")
	await _same_layout(chapter, _layout_rects(chapter), "Portrait long phrases after grading")
	chapter.queue_free()
	root.content_scale_mode = previous_mode
	root.size = previous_size
	await _settle_layout()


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
	_expect(age != null and is_equal_approx(float(age), 0.0), "%s triggers the battlefield celebration on the level-up frame" % step)


func _trigger_level_up(game: Control) -> void:
	if game.bank.uses_practice_pacing():
		game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	# Inject the last kill's XP independently of the current supply question.
	game.battle.xp = game.battle.xp_needed() - 1
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()


func _confirm_level_words(game: Control) -> void:
	var latest: Dictionary = game.bank.entries[game.bank.unlocked_count - 1]
	var points: int = game.battle.upgrade_points
	var unlocked: int = game.bank.unlocked_count
	_expect(_overlay_shows_text(game, latest.word) and _overlay_shows_text(game, latest.meaning)
		and _branch_button(game, "range") == null, "The first panel presents the new word and meaning before any upgrade choices")
	game._purchase("sling", "range")
	_expect(game.battle.upgrade_points == points, "Upgrade points cannot be spent before acknowledging the new word")
	await _click_overlay_button(game._overlay.find_child("ConfirmLevelWords", true, false) as Button, "Confirm the new word")
	_expect(_required_modal(game) and _branch_button(game, "range") != null
		and game._overlay.find_child("LevelWordsPanel", true, false) == null and not _overlay_shows_text(game, latest.word),
		"Confirmation replaces the new-word panel with the weapon upgrade choices")
	_expect(game.bank.unlocked_count == unlocked and game.battle.upgrade_points == points,
		"Confirming the word preserves the awarded word and the unspent point")


func _overlay_shows_text(game: Control, value: String) -> bool:
	for label: Label in game._overlay.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(value):
			return true
	return false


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


func _expect_required_frozen(game: Control) -> void:
	var game_time: float = game.battle._elapsed
	var frozen_quiz: Dictionary = game.quiz.duplicate(true)
	var wave: int = game.battle.wave
	var initial_xp: int = game.battle.xp
	var start_ammo: int = game.battle.ammo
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
	_advance(game, 0.64)
	_expect(game.quiz == frozen_quiz and is_equal_approx(game.battle._elapsed, game_time)
		and game.battle.xp == initial_xp and game.battle.ammo == start_ammo,
		"A required upgrade freezes the wave, quiz and awarded XP and ammunition")


func _expect_level_then_wave_result() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._begin_wave()
	_equip_for_fixture(game, "bow")
	_targets(game, 0.40)
	game.battle.enemies[0]["hp"] = 1.0
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.ammo = 1
	game.battle.xp = game.battle.xp_needed() - 1
	game._open_supply()
	if game._audio_blocks_choices:
		game._voice_finished()
	_advance(game, 0.04)
	_expect(not game.battle.projectiles_in_flight().is_empty(), "An arrow is airborne toward the last enemy")
	await _settle_layout()
	_mouse_click(game._answer_buttons[int(game.quiz["answer_index"])])
	_expect(not _required_modal(game) and game.battle.xp == game.battle.xp_needed() - 1,
		"A correct answer one XP from leveling only supplies ammo")
	_trigger_level_up(game)
	_advance(game, 0.80)
	_expect(game._overlay.find_child("LevelWordsPanel", true, false) != null and _required_modal(game)
		and game.battle.phase == "wave" and game.battle.remaining_enemies() == 1,
		"The level-up panel holds the airborne last shot until a stat is chosen")
	_expect(game._overlay.find_child("OpenArmory", true, false) == null
		and _overlay_button(game, "다음 웨이브") == null and _overlay_button(game, "메인 메뉴") == null,
		"A mandatory upgrade cannot skip directly to the next wave")
	await _confirm_level_words(game)
	game.battle.coins = game.battle.get_cost("fire_arrow")
	game._select_shop("bow")
	var fire_offer := game._overlay.find_child("Buy_fire_arrow", true, false) as Button
	_expect((fire_offer == null or fire_offer.disabled) and _branch_button(game, "burn") == null,
		"The free upgrade screen leaves coin purchases and unowned upgrades unavailable")
	game._purchase("fire_arrow", "unlock")
	_expect(not game.battle.weapons.bow.fire_arrow and game._session_modal.is_empty() and game.battle.upgrade_points == 1,
		"The required upgrade rejects an attachment purchase without dismissing the free choice")
	await _click_overlay_button(_branch_button(game, "range"), "The required range choice")
	_advance(game, 0.8)
	_expect(game.battle.phase == "intermission" and not game._overlay.visible,
		"The last kill's coin feedback is not immediately covered by the result")
	_advance(game, 2.2)
	var newest_word: String = game.bank.entries[game.bank.unlocked_count - 1]["word"]
	_expect(game.battle.phase == "intermission" and game._overlay.find_child("WaveResult", true, false) != null
		and not _overlay_shows_text(game, newest_word) and game._overlay.find_child("LevelUpPanel", true, false) == null and _branch_button(game, "range") == null
		and _overlay_button(game, "새 단어") == null and _overlay_button(game, "다음 웨이브") != null,
		"The last hit opens only the wave result with its next-wave action")
	_expect(game.battle.upgrade_points == 0 and game.battle.weapons["bow"]["range"] == 1
		and game.battle.study_level == 2 and game.bank.unlocked_count == 9,
		"Closing both events in sequence preserves one level, one word and one spent upgrade")
	game.queue_free()


func _expect_multiword_level() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	# Exercise the same 3–4 word unlock curve as the 3,000-card English pack.
	var rows := []
	for i in 3000:
		rows.append({"word": "word %04d" % i, "meaning": "뜻 %04d" % i})
	game._start_with_wordbook({"id": "long-deck", "name": "Long deck", "entries": rows})
	_expect(game.battle.phase == "wave" and game.bank.entries.size() == 3000, "The large practice book is playable")
	for level in range(2, 7):
		var first: int = game.bank.unlocked_count
		_trigger_level_up(game)
		var count: int = game.bank.unlocked_count - first
		_expect(count in [3, 4], "A large course opens three or four words at this level")
		for index in range(first, first + count):
			var card: Dictionary = game.bank.entries[index]
			_expect(_overlay_shows_text(game, card.word) and _overlay_shows_text(game, card.meaning)
				and _branch_button(game, "power") == null and game.battle.upgrade_points == 1,
				"Each newly open card is presented before the single free choice")
			await _click_overlay_button(game._overlay.find_child("ConfirmLevelWords", true, false), "Acknowledge card %d" % index)
			if level == 2 and index == first:
				game._save_checkpoint()
				game._reset_run()
				game._continue_saved_game()
				_expect(_required_modal(game) and game.bank.unlocked_count == first + count
					and game.battle.upgrade_points == 1 and game._unlocked_preview.size() == count - 1,
					"Resuming a partially read list preserves exactly the unseen words and one free point")
		await _click_overlay_button(_branch_button(game, "power"), "Use one upgrade after the complete word list")
		_expect(game.battle.upgrade_points == 0 and game.battle.weapons.sling.power == level - 1
			and not _required_modal(game), "A multiword level grants exactly one upgrade")
		if level == 2:
			game._reset_run()
			game._continue_saved_game()
			_expect(not _required_modal(game) and game.battle.weapons.sling.power == 1
				and game.battle.upgrade_points == 0, "Restoring the completed choice cannot grant a second point")
	game.queue_free()


func _expect_saved_upgrade() -> void:
	var game := _instantiate_without_saves()
	if game == null:
		return
	root.add_child(game)
	game.set_process(false)
	game._begin_wave()
	# All currently available branches are maxed, while the other two weapons
	# and the sling's special are still locked.
	var total := 0
	for branch in DefenseBattle.COMMON_BRANCHES:
		total += int(DefenseBattle.RANK_CAPS[branch])
		if branch == "capacity":
			game.battle.capacity_rank = DefenseBattle.RANK_CAPS.capacity
		else:
			game.battle.weapons.sling[branch] = DefenseBattle.RANK_CAPS[branch]
	game.battle.weapons.sling.level = total + 1 - game.battle.capacity_rank
	game.battle.study_level = total + 1
	game.bank.unlock_level(total + 1)
	_trigger_level_up(game)
	game._confirm_level_words()
	await _click_overlay_button(game._overlay.find_child("KeepUpgradePoint", true, false), "Keep unavailable upgrade")
	_expect(not _required_modal(game) and game.battle.upgrade_points == 1, "The unspent point is retained")
	_equip_for_fixture(game, "bow")
	await _click_overlay_button(game._weapons[0], "Inspect the bow with a saved point")
	_expect_weapon_stats(game, "bow")
	await _click_overlay_button(game._spend_upgrade, "Open upgrades from the weapon dock")
	_expect(game._upgrade_open and game._shop_choice == "bow" and not game._dock_stats.visible
		and game.battle.upgrade_points == 1, "Opening the selected upgrade panel preserves the saved point")
	await _click_overlay_button(_branch_button(game, "power"), "Spend a retained point on a newly available branch")
	_expect(game.battle.upgrade_points == 0 and game.battle.weapons.bow.power == 1, "The stored point remains usable")
	game.queue_free()


func _expect_boss_music_blend() -> void:
	var chapter := _instantiate_without_saves()
	if chapter == null:
		return
	root.add_child(chapter)
	chapter.set_process(false)
	# Isolate answer ducking from a follow-up listening prompt.
	chapter.bank = SupplyQuizFixture.new(91)
	chapter.bank.fixed_mode = "meaning"
	chapter._begin_wave()
	_equip_for_fixture(chapter, "bow")
	_advance(chapter, 0.04)
	var ambient_normal: float = chapter._music.volume_db
	var boss_hidden: float = chapter._boss_music.volume_db
	_expect(not chapter._boss_music_active and is_zero_approx(chapter._boss_music_mix)
		and boss_hidden < ambient_normal, "Normal waves play the ambient track with the boss track quiet")
	_targets(chapter, 1.12, "farmer")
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
	chapter._open_supply()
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
	for boss_wave in [35, 155, 335, 425, 605, finale]:
		_expect(DefenseBattle.is_boss_wave(boss_wave), "The chosen fixture wave %d is a stage-local boss wave" % boss_wave)
		# Independent chapter fixture, with no previous run to overwrite.
		chapter._saved_progress.clear()
		chapter._reset_run()
		chapter.battle.wave = boss_wave - 1
		for cleared in range(1, DefenseBattle.stage_for_wave(boss_wave)):
			chapter.battle.clears[str(cleared)] = 1
		chapter.battle.xp = chapter.battle.xp_needed() - 1
		chapter._begin_wave()
		_equip_for_fixture(chapter, "bow")
		# Jump to the last enemy. Use the model's regular lethal hit and
		# end-of-wave events, leaving an answer sound active over the clear.
		var boss_kind := DefenseBattle.boss_kind_for_wave(boss_wave)
		_targets(chapter, 1.12, boss_kind)
		chapter.battle._spawn_index = chapter.battle._active_schedule.size()
		_advance(chapter, 1.65)
		chapter._open_supply()
		if chapter._audio_blocks_choices:
			chapter._voice_finished()
		_correct(chapter)
		var answer_audio := _answer_voice_path(chapter)
		var boss: Dictionary = chapter.battle.enemies[0]
		for _form in (3 if boss_wave == finale else 1):
			chapter.battle._apply_hit(boss, "bow", boss.max_hp * 2.0)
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
		_advance(chapter, 1.54)
		_expect(chapter._overlay.visible and chapter.battle.phase == expected_phase,
			"Boss wave %d waits for the collapse before showing rewards" % boss_wave)
		var earned: int = chapter.battle.study_level - 1
		_expect(earned >= 1 and chapter.battle.upgrade_points == earned,
			"Boss XP on wave %d awards one free upgrade per level" % boss_wave)
		for index in earned:
			_expect(_required_modal(chapter) and chapter._preview_level == index + 2,
				"Boss wave %d presents each earned level in order" % boss_wave)
			chapter._confirm_level_words()
			chapter._purchase("sling", "power")
		_expect(not _required_modal(chapter) and chapter._overlay.visible
			and chapter.battle.upgrade_points == 0 and chapter.battle.weapons.sling.power == earned,
			"Boss wave %d returns to its result after all rewards are acknowledged" % boss_wave)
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
	_expect(game.battle.ammo_capacity() == 20 and game.battle.ammo == STARTING_AMMO and game.battle.weapons.size() == 3 and game._weapons.size() == 3,
		"Shared supply starts at ten rounds out of twenty")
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
	_expect(not game.field.is_weapon_mounted("bow") and game.field.is_weapon_mounted("sling")
		and not game.field.is_weapon_mounted("crossbow"), "Only the sling is initially mounted")
	_expect(is_zero_approx(game.field.weapon_gauge_fill("bow"))
		and is_equal_approx(game.field.weapon_gauge_fill("sling"), 1.0)
		and is_zero_approx(game.field.weapon_gauge_fill("crossbow")),
		"The loaded sling starts with a full gauge; locked weapons have none")
	game.bank = SupplyQuizFixture.new(91)
	game.bank.fixed_mode = "reverse"
	game._begin_wave()
	_expect(game.battle.wave == 1 and not game._overlay.visible and game.battle.remaining_enemies() > 0
		and game._hud_kills.text == "남은 적 %d" % game.battle.remaining_enemies(),
		"Wave opens with all remaining enemies tracked")
	_expect(_shows_shared_ammo(game, STARTING_AMMO, 20) and game._supply_button.is_visible_in_tree()
		and not game._supply_button.disabled, "The shared supply button and gauge show ten of twenty at wave start")
	_expect(game._hud_wave.text == "06:00\n웨이브 1/5", "The combat HUD shows the local wave count")
	_expect(game.battle.barriers.is_empty(), "A new defense starts with no installed barriers")
	await _settle_layout()
	var stable_layout := _layout_rects(game)
	_expect(stable_layout[0].has_area() and stable_layout[1].has_area(), "The fixed rectangles really contain visible UI")
	_advance(game, 0.3)
	_expect(game.battle.ammo == STARTING_AMMO and game.battle.kills == 0, "The first enemy starts beyond sling range")
	var first_kind: String = game.battle.enemies[0].kind
	var needed := ceili(float(DefenseBattle.ENEMY_SPECS[first_kind].hp) / game.battle.weapon_damage("sling"))
	var sling_mount_fired := false
	var sling_charge_seen := false
	for _tick in 380:
		if game.battle.kills > 0:
			break
		_advance(game, 0.04)
		sling_mount_fired = sling_mount_fired or _has_mount_shot(game, "sling")
		var sling_charge: float = game.field.weapon_gauge_fill("sling")
		sling_charge_seen = sling_charge_seen or (sling_charge > 0.08 and sling_charge < 0.88)
	_expect(game.battle.ammo == STARTING_AMMO - needed and game.battle.kills == 1 and game.quiz.is_empty(),
		"The first enemy approaches and takes the expected number of automatic sling shots without a quiz")
	_expect(sling_mount_fired, "An actual autonomous sling shot and flash start at the middle mount")
	_expect(sling_charge_seen, "The sling gauge visibly advances during its actual fire interval")
	_expect(game.battle.xp == 1 and game._hud_study.text.contains("전투 Lv.") and game._hud_study.text.contains("1/%d XP" % game.battle.xp_needed()),
		"The first automatic kill earns one XP on the combat level gauge")
	_equip_for_fixture(game, "bow")
	game.battle._spawn_index = game.battle._active_schedule.size()
	_targets(game, 1.12)
	game.battle.ammo = 0
	game._refresh()
	await _click_overlay_button(game._weapons[2], "Preview a locked weapon while out of ammo")
	_expect_weapon_stats(game, "crossbow")
	await _same_layout(game, stable_layout, "Unowned crossbow")
	var inspected_at: float = game.battle._elapsed
	_advance(game, 0.02)
	_expect(game.battle._elapsed > inspected_at and game._dock_stats.is_visible_in_tree(),
		"The wave continues while the weapon dock stays open")
	_expect(game.quiz.is_empty() and game.bank.turn == 0 and game._dock_stats.find_child("Buy_crossbow", true, false) == null,
		"An unowned weapon shows base stats, with purchases reserved for the armory")
	await _click_overlay_button(game._weapons[1], "Switch directly to the sling")
	_expect_weapon_stats(game, "sling")
	await _click_overlay_button(game._weapons[1], "Toggle the same weapon off")
	_expect(game._dock_idle.is_visible_in_tree() and not game._dock_stats.visible and game.quiz.is_empty(),
		"Closing weapon stats without a question restores the idle supply panel")
	await _click_overlay_button(game._supply_button, "Open shared supply while out of ammo")
	_expect(_asks(game, "reverse", "meaning", "word"),
		"A reverse question offers four Vietnamese spellings for a Korean meaning, even without a target")
	_expect(game.battle.ammo_capacity() == 28 and _offer(game) == "정답 시 +3발"
		and game._supply_button.tooltip_text.contains("3발") and game._weapons[1].tooltip_text.contains("무기 능력치"),
		"The quiz previews 10% of the combined bow and sling capacity")
	if game.quiz.is_empty():
		quit(1)
		return
	await _same_layout(game, stable_layout, "Bow reverse question")
	var wrong_audio: String = game.quiz.word_audio
	var previous_hint: String = game.quiz.hint
	var wrong_bow_turn: int = game.quiz.turn
	_wrong(game)
	_expect(_asks(game, "reverse", "meaning", "word") and int(game.quiz.turn) > wrong_bow_turn and _choices_ready(game),
		"An incorrect reverse answer immediately opens the next playable question")
	_expect(game.battle.ammo == 0 and game.battle.xp == 1 and game._quiz_feedback.text.contains(previous_hint),
		"The next question displays the previous correction without awarding XP or ammo")
	_expect(not wrong_audio.is_empty() and _answer_voice_path(game) == wrong_audio,
		"An incorrect response plays the correct word over the next question")
	var first_bow_turn: int = game.quiz.turn
	var correct_audio: String = game.quiz.word_audio
	var previous_generation: int = game._question_generation
	var selected_button: Button = game._answer_buttons[game.quiz.answer_index]
	var before := Time.get_ticks_usec()
	selected_button.pressed.emit()
	var handled_us := Time.get_ticks_usec() - before
	var next_bow_turn: int = game.quiz.turn
	_expect(next_bow_turn > first_bow_turn and _asks(game, "reverse", "meaning", "word") and _choices_ready(game),
		"The next correct-answer question accepts input on the same frame, even while the previous pronunciation plays")
	selected_button.pressed.emit()
	game._answer_pressed(game.quiz.answer_index, previous_generation)
	_expect(game.quiz.turn == next_bow_turn and game.battle.ammo == 3 and game.battle.xp == 1 and handled_us < 100_000,
		"A detached button or delayed event from the old question cannot award ammo twice or alter kill XP")
	_expect(game.field._shots.is_empty(), "Refill by itself does not fire at a distant target")
	_expect(_answer_voice_path(game) == correct_audio, "A correct bow tap pronounces the answered question's word")
	await _same_layout(game, stable_layout, "Consecutive bow question")
	game._quiz_cancel.pressed.emit()
	_expect(game.quiz.is_empty(), "The visible close button exits consecutive supply")
	await _same_layout(game, stable_layout, "Manual return from continuous quiz")
	game.battle.ammo = game.battle.ammo_capacity() - 2
	game._open_supply()
	_expect(_offer(game) == "정답 시 +2발" and game.battle.reload_preview() == 2,
		"A near-full shared supply previews only the two remaining slots")
	_correct(game)
	_expect(game.battle.ammo == game.battle.ammo_capacity(), "The near-full refill matches its preview")
	_expect(game.battle.study_level == 1 and game.bank.unlocked_count == 8 and not game._overlay.visible,
		"No new words or enhancement dialog before reaching the XP threshold")
	_expect(game.quiz.is_empty(), "Filling the magazine closes supply immediately during the answer pronunciation")

	game.battle.ammo = 0
	game._open_supply()
	_targets(game, 1.12)
	var first_range: float = game.battle.weapon_reach("bow")
	var previewed_range: float = game.battle.next_weapon_reach("bow")
	var leveled_bow_turn: int = game.quiz.get("turn", -1)
	var leveled_bow_audio: String = game.quiz.get("word_audio", "")
	_correct(game)
	_expect(game.battle.study_level == 1 and game.battle.xp == 1 and not _required_modal(game),
		"Three correct answers leave XP at one kill")
	_trigger_level_up(game)
	_expect(game.battle.study_level == 2 and game.battle.xp == 0 and game.battle.xp_needed() == DefenseBattle.level_cost(2),
		"Reaching the kill XP threshold advances the level and shows the next level's requirement")
	_expect(game.battle.upgrade_points == 1 and game.bank.unlocked_count == 9 and game.battle.ammo == 3,
		"A level-up preserves the refill and immediately unlocks a word before mandatory selection")
	_expect(_required_modal(game) and not game.quiz.is_empty(),
		"Required selection opens over the active question on the level-up frame")
	_expect(not leveled_bow_audio.is_empty() and _answer_voice_path(game) == leveled_bow_audio,
		"Opening the required upgrade does not stop the selected answer's pronunciation")
	_expect_level_up_effect(game, "Bow level-up")
	await _confirm_level_words(game)
	var locked_multishot := game._overlay.find_child("Buy_multishot", true, false) as Button
	_expect((locked_multishot == null or locked_multishot.disabled) and _branch_button(game, "projectiles") == null,
		"Free level-ups restrict extra projectile damage until multishot is purchased")
	_expect_first_upgrade(game, "range", 80)
	_expect_first_upgrade(game, "rate", 90)
	_expect_first_upgrade(game, "power", 100)
	_expect_first_upgrade(game, "capacity", 60)
	game._select_shop("bow")
	var range_button := _branch_button(game, "range")
	var shown_range := range_button.text if range_button != null else ""
	_expect(shown_range.contains(_range_format(first_range)) and shown_range.contains("→"),
		"The range choice displays its actual previous value and a new value")
	var power_button := _branch_button(game, "power")
	var power_preview := "%s → %s" % [game._format_stat(game.battle.weapon_damage("bow")), game._format_stat(game.battle.next_weapon_damage("bow"))]
	_expect(power_button != null and power_button.text.contains(power_preview),
		"The power choice displays the actual previous and next damage as decimals")
	await _same_layout(game, stable_layout, "Required modal")
	_expect_required_frozen(game)
	var coins: int = game.battle.coins
	_targets(game, (first_range + previewed_range) * 0.5)
	_expect(game.battle._preferred_target("bow").is_empty(), "A target beyond the original range is not targetable before spending")
	if range_button != null:
		range_button.pressed.emit()
	var bow: Dictionary = game.battle.weapons["bow"]
	var upgraded_range: float = game.battle.weapon_reach("bow")
	_expect(not _required_modal(game) and not game._overlay.visible,
		"A valid enhancement closes the required modal automatically")
	_expect(_answer_voice_path(game) == leveled_bow_audio, "Confirming the upgrade preserves the active answer pronunciation")
	_expect(bow["range"] == 1 and bow["power"] == 0 and not bow.has("projectiles") and bow["rate"] == 0
		and game.battle.capacity_rank == 0, "Spending one point upgrades only the selected stat")
	_expect(upgraded_range > first_range and shown_range.contains(_range_format(upgraded_range))
		and not game.battle._preferred_target("bow").is_empty(), "The previewed range becomes real targeting reach")
	_expect(game.battle.upgrade_points == 0 and game.battle.coins == coins and game.bank.unlocked_count == 9,
		"Stat upgrade spends one point but does not spend coins or unlock vocabulary")
	game._purchase("bow", "power")
	_expect(bow["power"] == 0, "A second stat cannot be bought without another point")
	_targets(game, 1.12)
	_expect(_asks(game, "reverse", "meaning", "word") and int(game.quiz.turn) > leveled_bow_turn and _choices_ready(game),
		"Closing the required upgrade immediately allows the next bow question")
	await _same_layout(game, stable_layout, "Consecutive question after required enhancement")

	# Let the starter sling finish its previous cooldown before a shared volley.
	_advance(game, 1.2)
	_targets(game, game.battle.weapon_reach("sling") - 0.04)
	# A lethal arrow in flight otherwise stops the sling targeting the same enemy.
	game.battle.enemies[0].hp = 500.0
	game.battle.enemies[0].max_hp = 500.0
	var before_shots: int = game.battle.ammo
	_advance(game, 0.02)
	_expect(_has_mount_shot(game, "sling") and _has_mount_shot(game, "bow"),
		"Both mounted weapons draw from the same refill on the same frame")
	_expect(game.quiz.get("mode") == "reverse" and game.battle.ammo == before_shots - 2,
		"Bow and sling each use a shared round while the question stays open")
	game.bank.fixed_mode = "meaning"
	_correct(game)
	game._voice_finished()
	_advance(game, 0.44)
	_targets(game, 1.12)
	var meaning_turn: int = game.quiz.get("turn", -1)
	await _click_overlay_button(game._weapons[1], "Check the sling during a meaning question")
	_expect_weapon_stats(game, "sling")
	await _same_layout(game, stable_layout, "Sling over a meaning question")
	var close_stats := game._dock_stats.find_child("CloseWeaponStats", true, false) as Button
	await _click_overlay_button(close_stats, "Return from weapon stats to the meaning question")
	_expect(game.quiz.get("turn") == meaning_turn and _asks(game, "meaning", "word", "meaning") and _offer(game) == "정답 시 +3발",
		"Tapping the sling preserves the meaning question and the three-round shared refill")
	await _same_layout(game, stable_layout, "Sling meaning question")
	var sling_audio: String = game.quiz.get("word_audio", "")
	var sling_wrong_turn: int = game.quiz.get("turn", -1)
	_wrong(game)
	_expect(not sling_audio.is_empty() and _answer_voice_path(game) == sling_audio,
		"Selecting a Korean meaning reads the question's Vietnamese word even for a wrong answer")
	_expect(int(game.quiz.turn) > sling_wrong_turn and _choices_ready(game) and game._quiz_feedback.text.contains("정답은"),
		"The sling shows the correction with another playable question immediately")
	var next_meaning: Dictionary = game.quiz.duplicate(true)
	var old_choice: Button = game._answer_buttons[game.quiz.answer_index]
	game._quiz_cancel.pressed.emit()
	var supply_key := InputEventKey.new()
	supply_key.pressed = true
	supply_key.physical_keycode = KEY_0
	game._unhandled_input(supply_key)
	old_choice.pressed.emit()
	_expect(game.quiz == next_meaning and not game._voice_playing and _choices_ready(game),
		"Closing after a wrong answer retains its follow-up and ignores detached choice presses")
	game._discard_quiz()
	_expect(game.battle.ammo_capacity() == 28, "The shared supply retains the capacity of both equipped weapons")

	for _iteration in range(850):
		if _required_modal(game):
			game._confirm_level_words()
			game._purchase("sling", "power")
		if game.battle.phase != "wave" and game._boss_clear_delay <= 0.0:
			break
		if game.battle.phase == "wave" and game.battle.ammo <= 4:
			game.battle.reload_ammo()
		_advance(game, 0.18)
	_expect(game.battle.phase == "intermission" and game._overlay.find_child("WaveResult", true, false) != null,
		"Wave ends on the separate result screen after all kill XP awards")
	_expect(game.battle.last_reward == 0, "Intermediate waves grant no stage payout")
	_equip_for_fixture(game, "crossbow")
	game._begin_wave()
	_expect(game.battle.wave == 2 and game.field.is_weapon_mounted("crossbow"), "A second wave can use all three mounts")
	game.battle.ammo = 0
	game._refresh()
	var before_words: int = game.bank.unlocked_count
	_targets(game, 1.12)
	game.field.reset_feedback()
	game.bank.fixed_mode = "tone"
	game._open_supply()
	_expect(_has_tone_choices(game) and ResourceLoader.exists(game.quiz.get("word_audio", "")),
		"A written tone question includes the correct answer recording")
	var before_tone: int = game.battle.ammo
	_expect(_offer(game) == "정답 시 +4발", "All three weapons together allow four rounds per correct answer")
	if game.quiz.is_empty():
		quit(1)
		return
	_expect(_choices_ready(game) and not game._voice_playing, "Tone choices are available without a listening gate")
	var crossbow_xp: int = game.battle.xp
	await _same_layout(game, stable_layout, "Crossbow tone question")
	var first_tone_turn: int = game.quiz.get("turn", -1)
	var first_tone_audio: String = game.quiz.get("word_audio", "")
	_wrong(game)
	_expect(game.battle.ammo == before_tone and game.battle.xp == crossbow_xp and not _required_modal(game),
		"A wrong tone answer grants neither bolts nor XP")
	_expect(not first_tone_audio.is_empty() and _answer_voice_path(game) == first_tone_audio,
		"Selecting a word replays the original recorded Vietnamese word")
	_expect(_has_tone_choices(game) and int(game.quiz.turn) > first_tone_turn and _choices_ready(game),
		"A following tone question is immediately playable during the last answer's audio")
	_advance(game, 0.12)
	_expect(game._voice_playing and game._music.volume_db < normal_music_volume - 3.0 and not game._music.stream_paused,
		"The music ducks without pausing while the answer plays")
	game._voice_finished()
	_advance(game, 0.12)
	_expect(not game._voice_playing and is_equal_approx(game._music.volume_db, normal_music_volume) and _choices_ready(game),
		"Music returns and no second prompt plays after feedback")
	var crossbow_capacity: int = game.battle.ammo_capacity()
	var crossbow_level: int = game.battle.study_level
	var leveled_tone_turn: int = game.quiz.get("turn", -1)
	_correct(game)
	_expect(_shows_shared_ammo(game, before_tone + 4, 36) and game.battle.xp == crossbow_xp,
		"One correct tone answer immediately adds four shared rounds without XP")
	_expect(game.field._shots.is_empty(), "Tone feedback immediately updates supply without producing a shot")
	_trigger_level_up(game)
	_expect(game.battle.study_level == crossbow_level + 1 and game.bank.unlocked_count == before_words + 1,
		"The next level unlocks another word during tone supply")
	_expect(_required_modal(game) and game.quiz.get("mode") == "tone",
		"Leveling during a tone question opens the required selection")
	_expect_level_up_effect(game, "Crossbow level-up")
	var modal_quiz: Dictionary = game.quiz.duplicate(true)
	_advance(game, 0.45)
	_expect(_required_modal(game) and game.quiz == modal_quiz,
		"The completed tone question does not advance while a required choice is pending")
	await _confirm_level_words(game)
	game._select_shop("crossbow")
	var capacity_button := _branch_button(game, "capacity")
	_expect(capacity_button != null and not capacity_button.disabled and capacity_button.text.contains("%d발 → %d발" % [crossbow_capacity, crossbow_capacity + 1]),
		"The crossbow upgrade choice previews one additional shared space")
	if capacity_button != null:
		capacity_button.pressed.emit()
	_expect(not game._overlay.visible and _shows_shared_ammo(game, before_tone + 4, crossbow_capacity + 1),
		"The crossbow upgrade adds one shared space while preserving the current supply")
	_expect(_has_tone_choices(game) and int(game.quiz.turn) > leveled_tone_turn and _choices_ready(game),
		"Spending the required point immediately enables the next tone question")
	_expect(_offer(game) == "정답 시 +4발", "Increasing capacity to 37 keeps the rounded refill at four rounds")
	await _same_layout(game, stable_layout, "Consecutive tone question")
	game._close_quiz()
	game.battle.ammo = game.battle.ammo_capacity() - 1
	game._open_supply()
	_expect(_offer(game) == "정답 시 +1발" and game.battle.reload_preview() == 1,
		"A nearly full shared supply accurately previews its one remaining slot")
	game._voice_finished()
	_correct(game)
	_expect(game.quiz.is_empty() and game._supply_button.disabled and _shows_shared_ammo(game, 37, 37),
		"The final correct tone answer caps the magazine and stops consecutive supply")
	await _same_layout(game, stable_layout, "Return after filling the crossbow")
	game.battle.ammo = 3
	_targets(game, (game.battle.weapon_reach("bow") + game.battle.weapon_reach("crossbow")) * 0.5, "armor")
	_advance(game, 0.04)
	_expect(game.battle.ammo == 2 and game.field._shots.size() == 1 and game.field._shots[0]["weapon"] == "crossbow",
		"The crossbow spends one shared round on a target beyond the other weapons")
	_expect(_has_mount_shot(game, "crossbow"), "An actual autonomous crossbow shot and flash start at the lower mount")
	_expect(not game.field._shots.is_empty() and is_equal_approx(float(game.field._shots[0]["flight"]), 0.66),
		"The arena gives each displayed bolt the model's readable flight duration")
	_expect(game.field.weapon_gauge_fill("crossbow") <= 0.05 and game.field.weapon_gauge_fill("bow") == 1.0
		and game.field.weapon_gauge_fill("sling") == 1.0,
		"The live crossbow gauge empties while the other weapons remain ready")

	_targets(game, 1.12)
	game.battle.ammo = 1
	var bow_capacity: int = game.battle.ammo_capacity()
	game.bank.fixed_mode = "reverse"
	game._open_supply()
	_correct(game)
	_trigger_level_up(game)
	_expect(_required_modal(game) and game.battle.ammo == 5,
		"Later levels still require a new selection while keeping the latest shared refill")
	await _confirm_level_words(game)
	for selected in ["sling", "crossbow", "bow"]:
		game._select_shop(selected)
		var common := _branch_button(game, "capacity")
		_expect(common != null and common.text.contains("공용 탄약고") and common.text.contains("1/60")
			and common.text.contains("37발 → 39발"), "All tabs show the same shared rank and preview")
	var gear_before: Dictionary = game.battle.weapons.duplicate(true)
	_branch_button(game, "capacity").pressed.emit()
	_expect(not game._overlay.visible and _shows_shared_ammo(game, 5, bow_capacity + 2)
		and game.battle.capacity_rank == 2 and game.battle.weapons == gear_before,
		"A second shared upgrade changes no individual weapon stats and keeps the current rounds")
	game._voice_finished()
	_advance(game, 0.34)
	_expect(_asks(game, "reverse", "meaning", "word"), "The expanded shared supply can continue to accept supply after leveling")
	game.battle.ammo = game.battle.ammo_capacity() - 1
	_correct(game)
	_expect(game.quiz.is_empty() and not _required_modal(game), "Filling the shared supply cannot cause a level-up")
	_trigger_level_up(game)
	_expect(_required_modal(game) and game.battle.ammo == game.battle.ammo_capacity(),
		"A level-up with full ammo still opens its own mandatory upgrade")
	await _confirm_level_words(game)
	var previewed_power: float = game.battle.next_weapon_damage("bow")
	game._select_shop("bow")
	var apply_power := _branch_button(game, "power")
	if apply_power != null:
		apply_power.pressed.emit()
	game._voice_finished()
	_expect(game.quiz.is_empty() and not game._overlay.visible
		and is_equal_approx(game.battle.weapon_damage("bow"), previewed_power),
		"Spending the mandatory point applies the stated damage and closes supply if the magazine is full")
	game._weapon_pressed("bow")
	_expect_weapon_stats(game, "bow")
	_expect(game.quiz.is_empty() and game._supply_button.disabled,
		"Weapon information stays available at full ammo")
	game._close_weapon_stats()
	game._open_supply()
	_expect(game.quiz.is_empty() and game.battle.ammo == game.battle.ammo_capacity(),
		"A full magazine does not open another supply question")
	game._toggle_effects()
	game._toggle_motion()
	_expect(not game.field.sound_enabled and game.field.reduced_motion, "Accessibility settings still reach the field")
	game._reset_run()
	_expect(game.battle.wave == 0 and game.bank.unlocked_count == 8 and game.battle.study_level == 1
		and game.battle.upgrade_points == 0 and game.battle.ammo_capacity() == 20
		and game.battle.ammo == STARTING_AMMO and not game.get("_required_upgrade")
		and game.battle.barriers.is_empty() and game.battle.wall_level == 1,
		"New run resets study, mandatory selection and battle together")
	_expect(not game.field.is_weapon_mounted("crossbow"), "A new run empties and relocks the lower weapon mount")
	game.queue_free()
	await process_frame
	_expect_practice_progress()
	await process_frame
	_expect_mixed_supply()
	await process_frame
	await _expect_tone_resume()
	await process_frame
	await _expect_tone_layouts()
	await process_frame
	await _expect_level_then_wave_result()
	await process_frame
	await _expect_multiword_level()
	await process_frame
	await _expect_saved_upgrade()
	await process_frame
	_expect_boss_music_blend()
	await process_frame
	_expect_boss_clear_hold()
	await process_frame
	print("Word Defense scene integration: %d/%d checks; tap handler %d us." % [_checks - _failures, _checks, handled_us])
	quit(1 if _failures > 0 else 0)
