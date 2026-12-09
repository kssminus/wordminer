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


func _run() -> void:
	var english: bool = Course.data["language"] == "ko"
	var game: Control = preload("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	var count := DefenseBattle.stage_count()
	var waves := DefenseBattle.total_waves()
	if english:
		_expect(Course.label() == "Korean", "The target language is introduced in English")
	_expect(_named_button(game, "NewGame").text == ("New game" if english else "새 게임"), "Localized main menu")
	var summary := ("%s  ·  %d stages  ·  %d waves" if english else "%s  ·  %d스테이지  ·  %d웨이브") % [Course.label(), count, waves]
	_expect(_contains_label(game._overlay, summary), "The home menu reports this course's stage and wave totals")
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
	for first in range(1, count + 1, 10):
		var last := mini(first + 9, count)
		var rows: Array[Node] = game._overlay.find_children("StageRow*", "HBoxContainer", true, false)
		_expect(rows.size() == last - first + 1, "Page starting at stage %d has only its own rows" % first)
		var row := game._overlay.find_child("StageRow%d" % last, true, false) as Control
		_expect(row != null and _contains_label(row, Course.data.stages[last - 1].name),
			"Stage %d displays the name from the course" % last)
		var expected := ("%d waves" if english else "%d웨이브") % DefenseBattle.waves_in_stage(last)
		_expect(row != null and _contains_label(row, expected), "Stage %d displays its own wave count" % last)
		if count > 10:
			var prev := _named_button(game, "PreviousStages")
			var next := _named_button(game, "NextStages")
			_expect(prev != null and prev.disabled == (first == 1), "Previous page is bounded")
			_expect(next != null and next.disabled == (last == count), "Next page is bounded")
			if next != null and not next.disabled:
				next.pressed.emit()
	if count > 10:
		_named_button(game, "PreviousStages").pressed.emit()
		_expect(game._overlay.find_child("StageRow%d" % count, true, false) == null, "Previous returns to the prior page")
	game._open_menu_page("wordbooks")
	var wordbook := game._overlay.find_child("WordbookMenu", true, false) as Control
	var target := wordbook.find_child("VietnameseWord", true, false) as LineEdit
	var meaning := wordbook.find_child("KoreanMeaning", true, false) as LineEdit
	_expect(target.placeholder_text == Course.label() + (" word or phrase" if english else " 단어 또는 구절"), "Target-language input")
	_expect(meaning.placeholder_text == ("English meaning" if english else "한국어 뜻"), "Learner-language input")
	game._open_menu_page("home")
	_named_button(game, "NewGame").pressed.emit()
	_expect(game._hud_wave.text == ("Stage 1\nWave 1/5" if english else "스테이지 1\n웨이브 1/5"), "Localized combat HUD")
	_expect(game._weapons[0].text.begins_with("Bow" if english else "활"), "Localized weapon names")
	game.battle.weapons["bow"]["ammo"] = 0
	game.battle.xp = game.battle.xp_needed() - 1
	game._weapon_pressed("bow")
	_expect(not game.quiz.is_empty(), "A real supply question opens")
	if english:
		var hangul_word := RegEx.new()
		hangul_word.compile("[가-힣]")
		_expect(game._quiz_prompt.text.begins_with("How do you say") and game._quiz_step.text.begins_with("Bow reload")
			and game.quiz.options.all(func(option: String) -> bool: return hangul_word.search(option) != null),
			"Bow reload asks in English and offers Korean answers")
	game._answer_pressed(int(game.quiz.get("answer_index", -1)))
	_expect(_contains_label(game._overlay, "Level up!" if english else "레벨 업!"), "Localized mandatory upgrade")
	game._purchase("bow", "range")
	game.battle.enemies.clear()
	game.battle._spawn_index = game.battle._active_schedule.size()
	game._process(0.02)
	_expect(_contains_label(game._overlay, "Wave cleared" if english else "웨이브 방어 성공"), "Localized wave result")
	game.queue_free()
	await process_frame
	print("Course interface (%s): %d/%d checks." % [Course.data.language, _checks - _failed, _checks])
	quit(1 if _failed else 0)
