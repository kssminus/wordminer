extends SceneTree
## Run this UI test against each staged course, including the Korean course for English speakers.
const Course = preload("res://game/course.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error(label)


func _named_button(game: Control, id: String) -> Button:
	return game._overlay.find_child(id, true, false) as Button


func _contains_label(parent: Control, value: String) -> bool:
	for item: Label in parent.find_children("*", "Label", true, false):
		if item.is_visible_in_tree() and item.text == value:
			return true
	return false


func _label_includes(parent: Control, parts: Array) -> bool:
	for item: Label in parent.find_children("*", "Label", true, false):
		if item.is_visible_in_tree() and parts.all(func(part: String) -> bool: return item.text.contains(part)):
			return true
	return false


func _expect_clock_labels(game: Control, page: String) -> void:
	var stale := PackedStringArray()
	for item in game._overlay.find_children("*", "Control", true, false):
		if not item.is_visible_in_tree() or not (item is Label or item is Button):
			continue
		var value: String = item.text
		if value in ["스테이지 선택", "Select Stage"]:
			continue
		if value.contains("스테이지") or value.to_lower().contains("stage"):
			stale.append(value)
	_expect(stale.is_empty(), "%s contains outdated stage labels: %s" % [page, ", ".join(stale)])


func _check_saved_times(game: Control, english: bool) -> void:
	var original: Dictionary = game._saved_progress
	var checkpoint := {"phase": "wave", "stage": 109, "stage_wave": 2, "wave_count": 5}
	game._saved_progress = {"checkpoint": checkpoint, "last_clear": {"stage": 108, "source_name": "Test book"}}
	game._open_menu_page("home")
	var resume := _named_button(game, "ContinueGame")
	_expect(resume != null and resume.text.contains("00:00") and resume.text.contains("2/5"),
		"The midnight checkpoint shows the current time and wave")
	_expect(_label_includes(game._overlay, ["Last cleared" if english else "최근 클리어", "23:50", "Test book"]),
		"The previous clear retains its own time and wordbook across midnight")
	_expect_clock_labels(game, "Resume")
	checkpoint.clears = {}
	for previous in range(1, 109, 2):
		checkpoint.clears[str(previous)] = 1
	game._open_menu_page("stages")
	_expect(game._selected_stage == 109 and not _named_button(game, "StartStage").disabled,
		"A migrated midnight checkpoint remains selectable without a clear at 23:50")
	_named_button(game, "Stage108").pressed.emit()
	_expect(not _named_button(game, "StartStage").disabled and _label_includes(game._overlay, ["23:50", "Clears 0" if english else "클리어 0회"]),
		"An inserted time can be played without awarding a clear")
	_named_button(game, "Stage110").pressed.emit()
	_expect(_named_button(game, "StartStage").disabled, "The next time after a migrated checkpoint is locked")
	checkpoint.unlocked_floor = 109
	checkpoint.stage = 1
	game._open_menu_page("stages")
	_expect(game._selected_stage == 109 and not _named_button(game, "StartStage").disabled,
		"Replaying an earlier time preserves the migrated midnight unlock")
	checkpoint.stage = 109
	checkpoint.phase = "stage_clear"
	checkpoint.stage_wave = 5
	game._open_menu_page("home")
	resume = _named_button(game, "ContinueGame")
	_expect(resume != null and resume.text.contains("00:00") and resume.text.contains("cleared" if english else "클리어"),
		"A completed checkpoint names the cleared time")
	_expect_clock_labels(game, "Resume after clear")
	checkpoint.phase = "lost"
	game._open_menu_page("home")
	resume = _named_button(game, "ContinueGame")
	_expect(resume != null and resume.text.contains("00:00") and resume.text.contains("Retry" if english else "다시 도전"),
		"A failed checkpoint offers to retry the same time")
	_expect_clock_labels(game, "Retry")
	game._saved_progress = original
	game._open_menu_page("home")


func _check_quiz_audio(game: Control, english: bool) -> void:
	game.bank = preload("res://tests/supply_quiz_fixture.gd").new(38)
	game.bank.fixed_mode = "meaning"
	game._open_supply()
	var question: Dictionary = game.quiz.duplicate(true)
	var learning: Dictionary = game.bank.quiz_state()
	_expect(game._quiz_prompt.text.contains(question.word) and not game._voice_playing
		and game._quiz_replay.is_visible_in_tree() and game._quiz_replay.text == ("Hear pronunciation" if english else "발음 듣기"),
		"A written word offers localized pronunciation without autoplay")
	game._quiz_replay.pressed.emit()
	_expect(game._voice_playing and game._voice.stream.resource_path == question.word_audio and not game._voice_is_answer
		and not game._audio_blocks_choices and game._answer_buttons.all(func(item: Button): return not item.disabled),
		"The optional recording plays without blocking an answer")
	for attempt in 2:
		game._quiz_cancel.pressed.emit()
		game._supply_button.pressed.emit()
		_expect(game.quiz == question and game.bank.quiz_state() == learning and not game._voice_playing
			and game._quiz_replay.is_visible_in_tree(), "Closing a meaning prompt cannot reroll it or restart pronunciation")
	game._discard_quiz()
	for path in ["", "res://content/audio/missing-pronunciation.mp3"]:
		var silent := question.duplicate(true)
		silent.word_audio = path
		game._show_question(false, silent)
		_expect(not game._quiz_replay.is_visible_in_tree() and not game._voice_playing and not game._answer_buttons[0].disabled,
			"A word with no available pronunciation remains playable without a broken button")
		game._discard_quiz()
	if Course.is_vietnamese():
		return
	game.bank.fixed_mode = "listening"
	game._open_supply()
	_expect(game.quiz.mode == "listening" and game._voice_playing and game._voice.stream.resource_path == game.quiz.audio
		and game._quiz_replay.is_visible_in_tree() and game._quiz_replay.text == ("Listen again" if english else "다시 듣기")
		and game._audio_blocks_choices and game._answer_buttons[0].disabled,
		"Listening questions still autoplay and wait for the recording")
	game._voice_finished()
	_expect(not game._answer_buttons[0].disabled, "Listening choices become available after playback")
	game._quiz_replay.pressed.emit()
	_expect(game._voice_playing and game._audio_blocks_choices and game._answer_buttons[0].disabled,
		"Listen again still replays the original listening question")
	var listening: Dictionary = game.quiz.duplicate(true)
	game._quiz_cancel.pressed.emit()
	game._supply_button.pressed.emit()
	_expect(game.quiz == listening and game.bank.turn == listening.turn and game._voice_playing
		and game._voice.stream.resource_path == listening.audio, "Reopening a listening prompt replays the same clip and choices")
	game._discard_quiz()


func _run() -> void:
	var english: bool = Course.data["language"] == "ko"
	var game: Control = preload("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	var waves := DefenseBattle.total_waves()
	if english:
		_expect(Course.label() == "Korean", "The target language is introduced in English")
	_expect(_named_button(game, "NewGame").text == ("New game" if english else "새 게임"), "Localized main menu")
	_expect(_named_button(game, "StagesMenu").text == ("Select Stage" if english else "스테이지 선택"),
		"The localized stage selection menu keeps its name")
	_expect(_label_includes(game._overlay, [Course.label(), "06:00", "05:00", ("%d waves" if english else "%d웨이브") % waves]),
		"The home menu gives both ends of the day and the wave count")
	_expect_clock_labels(game, "Home")
	_check_saved_times(game, english)
	game._open_menu_page("options")
	var listening := _named_button(game, "ToggleListening")
	_expect((listening != null and listening.is_visible_in_tree()) == (not Course.is_vietnamese()),
		"Only courses with listening questions expose the listening setting")
	game._open_menu_page("credits")
	if english:
		var hangul := RegEx.new()
		hangul.compile("[가-힣]")
		for label: Label in game._overlay.find_children("*", "Label", true, false):
			_expect(hangul.search(label.text) == null, "English sound credits: %s" % label.text)
		_expect(_named_button(game, "BackToOptions").text == "Back to options", "English credits navigation")
	game._open_menu_page("home")
	_named_button(game, "StagesMenu").pressed.emit()
	if english:
		var source: Dictionary = Course.data.source
		var attribution := game._overlay.find_child("CurriculumSource", true, false) as LinkButton
		_expect(attribution != null and attribution.uri == source.url and attribution.text == source.title,
			"The Korean curriculum links directly to its source report")
		_expect(_contains_label(game._overlay, "%s  ·  %s" % [source.author, source.license]),
			"The author and source license are visible in the stage guide")
	var times := 0
	for period in 6:
		_named_button(game, "Period%d" % period).pressed.emit()
		await process_frame
		await process_frame
		var panel_size: Vector2 = game._overlay_body.get_parent().size
		_expect(panel_size.x <= root.content_scale_size.x and panel_size.y <= root.content_scale_size.y,
			"The time grid, details and navigation fit for period %d" % period)
		var choices: Array = game._overlay.find_children("Stage*", "Button", true, false)
		_expect(choices.size() == [30, 36, 18, 36, 18, 1][period], "Time choices in period %d" % period)
		for button: Button in choices:
			times += 1
			var minutes := (360 + (times - 1) * 10) % 1440
			var clock := "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]
			_expect(button.name == "Stage%d" % times and button.text.begins_with(clock), "Time choice %s" % clock)
			_expect(button.text.contains("★") == (times > 1 and minutes % 60 == 0), "Hourly boss marker at %s" % clock)
		_expect_clock_labels(game, "Time period %d" % period)
	_expect(times == 139 and waves == 695, "All 139 ten-minute slots have five waves each")
	_named_button(game, "Period3").pressed.emit()
	_named_button(game, "Stage109").pressed.emit()
	_expect(_label_includes(game._overlay, ["00:00", "Clears" if english else "클리어"]),
		"Selecting midnight shows its time beside the clear count")
	_expect_clock_labels(game, "Midnight details")
	game._open_menu_page("bestiary")
	var first_appearances := {0: "06:00", 11: "07:00", 33: "05:00"}
	for entry in first_appearances:
		_named_button(game, "Entry%d" % entry).pressed.emit()
		var first_seen: String = first_appearances[entry]
		_expect(_label_includes(game._overlay, ["First seen" if english else "첫 등장", first_seen]),
			"The bestiary gives the first appearance at %s" % first_seen)
		_expect_clock_labels(game, "Bestiary %d" % entry)
	game._open_menu_page("wordbooks")
	var wordbook := game._overlay.find_child("WordbookMenu", true, false) as Control
	var target := wordbook.find_child("VietnameseWord", true, false) as LineEdit
	var meaning := wordbook.find_child("KoreanMeaning", true, false) as LineEdit
	_expect(target.placeholder_text == Course.label() + (" word or phrase" if english else " 단어 또는 구절"), "Target-language input")
	_expect(meaning.placeholder_text == ("English meaning" if english else "한국어 뜻"), "Learner-language input")
	game._open_menu_page("home")
	_named_button(game, "NewGame").pressed.emit()
	_expect(game._hud_wave.text == ("06:00\nWave 1/5" if english else "06:00\n웨이브 1/5"), "Localized combat HUD")
	_expect(game._weapons[0].text.begins_with("Bow" if english else "활"), "Localized weapon names")
	_expect(game._supply_button.text.begins_with("Shared ammo\nReload" if english else "공용 탄약고\n보급")
		and game._supply_button.text.contains("10 / 20") and game._hud_study.text.begins_with("Lv.1" if english else "전투 Lv.1"),
		"Localized combat HUD shows a half-full starting reserve")
	for button in game._game_screen.find_children("*", "Button", true, false):
		_expect(not button.is_visible_in_tree() or button.text not in ["무기 능력치", "Weapon stats"],
			"The battlefield HUD has no separate weapon stats button")
	game._weapons[1].pressed.emit()
	_expect(game._dock_stats.is_visible_in_tree() and game._stats_labels.power.text.contains("Damage" if english else "공격력")
		and game._stats_labels.capacity.text.contains("Shared ammo capacity" if english else "공용 탄약고")
		and game._stats_detail.text.contains("Locked" if english else "미보유"), "The inline stats use the interface language")
	game._close_weapon_stats()
	game.battle.phase = "intermission"
	game._open_armory()
	var hangul_label := RegEx.new()
	hangul_label.compile("[가-힣]")
	for ability: String in ["multishot", "fire_arrow", "piercing"]:
		game._select_shop(ability)
		var offer := _named_button(game, "Buy_" + ability)
		_expect(offer != null and offer.text.contains(",000") and offer.text.contains("coins" if english else "코인"),
			"The %s offer shows its price in the interface language" % ability)
		if english:
			for item in game._overlay.find_children("*", "Control", true, false):
				if item is Label or item is Button:
					_expect(hangul_label.search(item.text) == null, "English %s detail: %s" % [ability, item.text])
	game._close_upgrade()
	game.battle.phase = "wave"
	game.battle.weapons["bow"]["level"] = 1
	game.battle.ammo = 0
	game.battle.xp = game.battle.xp_needed() - 1
	_check_quiz_audio(game, english)
	if Course.is_vietnamese():
		# Exercise the English UI and listening gate even with only the local audio deck.
		var local_course := Course.data
		Course.data = local_course.duplicate()
		Course.data.merge({"language": "ko", "label": "Korean", "baseLanguage": "en"}, true)
		_check_quiz_audio(game, true)
		Course.data = local_course
	game.bank = preload("res://tests/supply_quiz_fixture.gd").new()
	game.bank.fixed_mode = "reverse"
	game._open_supply()
	_expect(not game.quiz.is_empty(), "A real supply question opens")
	_expect(game._supply_button.text.contains("0 / 28")
		and game._quiz_supply.text.contains("+3 ammo" if english else "+3발")
		and game._supply_button.tooltip_text.contains("3 rounds" if english else "3발"),
		"The localized preview and tooltip agree on three rounds for the bow and sling")
	_expect(not game.quiz.word_audio.is_empty() and not game._quiz_replay.is_visible_in_tree() and not game._voice_playing,
		"A reverse question keeps the target-word recording hidden until the answer")
	var reverse: Dictionary = game.quiz.duplicate(true)
	game._quiz_cancel.pressed.emit()
	game._supply_button.pressed.emit()
	_expect(game.quiz == reverse and game.bank.turn == reverse.turn and not game._quiz_replay.is_visible_in_tree(),
		"Reopening a reverse question preserves all choices without revealing the answer")
	if english:
		var hangul_word := RegEx.new()
		hangul_word.compile("[가-힣]")
		_expect(game._quiz_prompt.text.begins_with("How do you say") and game._quiz_step.text.begins_with("Shared ammo")
			and game.quiz.options.all(func(option: String) -> bool: return hangul_word.search(option) != null),
			"A reverse question asks in English and offers Korean answers")
	game._answer_pressed(int(game.quiz.get("answer_index", -1)))
	_expect(game._supply_button.text.contains("3 / 28") and game._quiz_feedback.text == ("Ammo +3" if english else "탄약 +3발"),
		"Localized feedback matches the amount added to the reserve")
	_expect(not game._required_upgrade and game.battle.xp == game.battle.xp_needed() - 1,
		"Supplying shared ammo leaves combat XP unchanged")
	if game.bank.uses_practice_pacing():
		game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()
	_expect(_contains_label(game._overlay, "New word unlocked!" if english else "새 단어를 배웠어요!"), "Localized new-word reward")
	var confirm := _named_button(game, "ConfirmLevelWords")
	_expect(confirm != null and confirm.text == ("OK" if english else "확인"), "Localized new-word confirmation")
	while confirm != null:
		confirm.pressed.emit()
		confirm = _named_button(game, "ConfirmLevelWords")
	_expect(_contains_label(game._overlay, "Level up!" if english else "레벨 업!"), "Localized mandatory upgrade")
	game._select_shop("bow")
	game._purchase("bow", "range")
	game.battle.enemies.clear()
	game.battle._spawn_index = game.battle._active_schedule.size()
	game._process(0.02)
	_expect(_contains_label(game._overlay, "Wave cleared" if english else "웨이브 방어 성공"), "Localized wave result")
	var picker := _named_button(game, "StagesMenu")
	_expect(picker.text == ("Select Stage" if english else "스테이지 선택"), "Localized time selector between waves")
	picker.pressed.emit()
	_expect(_named_button(game, "StartStage").text.ends_with("Start from wave 1" if english else "1웨이브부터 시작"),
		"Localized wave-one restart")
	_named_button(game, "BackToWaveResult").pressed.emit()
	_expect(_named_button(game, "NextWave") != null, "Closing the time selector returns to the wave result")
	game.queue_free()
	await process_frame
	print("Course interface (%s): %d/%d checks." % [Course.data.language, _checks - _failed, _checks])
	quit(1 if _failed else 0)
