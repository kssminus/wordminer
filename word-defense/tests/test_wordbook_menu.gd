extends SceneTree
## Native viewport smoke for the reusable wordbook editor and its public signals.

var _checks := 0
var _failures := 0
var _started: Array[Dictionary] = []
var _back_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)


func _settle() -> void:
	await process_frame
	await process_frame


func _button(menu: DefenseWordbookMenu, node_name: String) -> Button:
	return menu.find_child(node_name, true, false) as Button


func _input(menu: DefenseWordbookMenu, node_name: String) -> LineEdit:
	return menu.find_child(node_name, true, false) as LineEdit


func _click(menu: DefenseWordbookMenu, node_name: String) -> void:
	var button := _button(menu, node_name)
	if button == null or not button.is_visible_in_tree():
		_expect(false, "%s exists and is visible to click" % node_name)
		return
	var point: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	for pressed in [true, false]:
		var input := InputEventMouseButton.new()
		input.position = point
		input.global_position = point
		input.button_index = MOUSE_BUTTON_LEFT
		input.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		input.pressed = pressed
		button.get_viewport().push_input(input, true)
	await _settle()


func _add_word(menu: DefenseWordbookMenu, word: String, meaning: String) -> void:
	_input(menu, "VietnameseWord").text = word
	_input(menu, "KoreanMeaning").text = meaning
	await _click(menu, "SaveWord")


func _run() -> void:
	var scratch := "user://wordbook-menu-smoke-%s.json" % Crypto.new().generate_random_bytes(8).hex_encode()
	var store := DefenseWordbooks.new(scratch)
	var anchor := CenterContainer.new()
	root.add_child(anchor)
	anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anchor.theme = Theme.new()
	anchor.theme.default_font = load("res://assets/fonts/NotoSansKR.ttf") as Font
	var menu := DefenseWordbookMenu.new()
	menu.setup(store)
	menu.start_requested.connect(func(book: Dictionary) -> void: _started.append(book))
	menu.back_requested.connect(func() -> void: _back_count += 1)
	anchor.add_child(menu)
	await _settle()

	_expect(menu.size.x >= 800.0 and menu.size.x <= 900.0 and menu.size.y >= 580.0 and menu.size.y <= 650.0,
		"The editor fits its intended overlay size")
	_expect(_button(menu, "StartWordbook").disabled and not _input(menu, "VietnameseWord").editable,
		"An empty library cannot start a game or add an orphan word")
	await _click(menu, "StartWordbook")
	_expect(_started.is_empty(), "Clicking a disabled start button does not signal the main menu")
	await _click(menu, "CreateWordbook")
	_expect(store.books.is_empty() and not String(menu.find_child("WordbookStatus", true, false).text).is_empty(),
		"Blank creation shows the validation error")
	_input(menu, "NewWordbookName").text = "  베트남 여행  "
	await _click(menu, "CreateWordbook")
	_expect(store.books.size() == 1 and _input(menu, "EditWordbookName").text == "베트남 여행"
		and _input(menu, "VietnameseWord").editable, "Creating a book selects it and enables the editor")
	if store.books.is_empty():
		_finish(scratch)
		return
	var first: String = store.books[0]["id"]
	_input(menu, "EditWordbookName").text = "베트남어 여행 단어"
	await _click(menu, "RenameWordbook")
	_expect(store.get_book(first).get("name") == "베트남어 여행 단어", "The name edit is persisted")

	await _add_word(menu, "ăn", "먹다")
	await _add_word(menu, "uống", "마시다")
	await _add_word(menu, "nước", "물")
	await _add_word(menu, "tôi", "물")
	_expect(store.get_book(first)["entries"].size() == 4 and _button(menu, "StartWordbook").disabled,
		"Four words with only three distinct meanings cannot start four-option quizzes")
	await _click(menu, "EditWord_3")
	_expect(_input(menu, "VietnameseWord").text == "tôi" and _input(menu, "KoreanMeaning").text == "물"
		and _button(menu, "SaveWord").text == "변경 저장", "Edit loads both Vietnamese and Korean into the form")
	_input(menu, "KoreanMeaning").text = "나"
	await _click(menu, "SaveWord")
	_expect(store.get_book(first)["entries"][3]["meaning"] == "나" and not _button(menu, "StartWordbook").disabled,
		"Four distinct spellings and meanings enable game start")
	await _click(menu, "StartWordbook")
	_expect(_started.size() == 1 and _started[0].get("id") == first and _started[0].get("entries", []).size() == 4,
		"Starting emits the chosen book and its entries")
	if not _started.is_empty():
		_started[0]["entries"][0]["word"] = "changed by caller"
	_expect(store.get_book(first)["entries"][0]["word"] == "ăn", "The emitted book is an independent snapshot")

	await _click(menu, "EditWord_3")
	_input(menu, "VietnameseWord").text = "written only in the form"
	await _click(menu, "CancelWordEdit")
	_expect(store.get_book(first)["entries"][3]["word"] == "tôi" and _input(menu, "VietnameseWord").text.is_empty(),
		"Canceling an entry edit leaves the stored text unchanged")
	await _click(menu, "DeleteWord_3")
	_expect(store.get_book(first)["entries"].size() == 3 and _button(menu, "StartWordbook").disabled,
		"Deleting a word immediately recalculates readiness")

	_input(menu, "NewWordbookName").text = "두 번째 단어장"
	await _click(menu, "CreateWordbook")
	_expect(store.books.size() == 2 and _input(menu, "EditWordbookName").text == "두 번째 단어장",
		"The second book is selectable independently")
	await _click(menu, "ChooseWordbook_0")
	_expect(_input(menu, "EditWordbookName").text == "베트남어 여행 단어"
		and menu.find_child("EditWord_0", true, false) != null, "Selecting the first book restores its own entries")
	await _click(menu, "DeleteWordbook")
	_expect(store.books.size() == 2 and _button(menu, "ConfirmDeleteWordbook").is_visible_in_tree(),
		"Deleting a book requests confirmation before changing storage")
	await _click(menu, "CancelDeleteWordbook")
	_expect(store.books.size() == 2 and not _button(menu, "ConfirmDeleteWordbook").is_visible_in_tree(),
		"Cancel dismisses the confirmation without deleting anything")
	await _click(menu, "DeleteWordbook")
	await _click(menu, "ConfirmDeleteWordbook")
	_expect(store.books.size() == 1 and store.get_book(first).is_empty()
		and _input(menu, "EditWordbookName").text == "두 번째 단어장", "Confirmation deletes the selected book and chooses the other one")
	await _click(menu, "BackFromWordbooks")
	_expect(_back_count == 1 and _started.size() == 1, "Back signals the parent without starting a game")

	var reopened := DefenseWordbooks.new(scratch)
	_expect(reopened.books.size() == 1 and reopened.books[0]["name"] == "두 번째 단어장", "Changes are readable after reopening the store")
	for index in 22:
		reopened.put_entry(str(reopened.books[0]["id"]), "từ %d" % index, "단어 %d" % index)
	anchor.remove_child(menu)
	menu.queue_free()
	var reattached := DefenseWordbookMenu.new()
	anchor.add_child(reattached)
	reattached.setup(reopened)
	await _settle()
	var scroll := reattached.find_child("WordRowsScroll", true, false) as ScrollContainer
	_expect(scroll != null and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
		"Loading after attachment still works and a long entry list scrolls inside the panel")
	var bar := scroll.get_v_scroll_bar()
	_expect(bar.size.x >= 48, "The visible scrollbar provides a wide drag target")
	var start := bar.get_global_rect().position + Vector2(4, 12)
	var end := start + Vector2(0, bar.size.y * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = start
	root.push_input(press, true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = end
	drag.relative = end - start
	root.push_input(drag, true)
	press.position = end
	press.pressed = false
	root.push_input(press, true)
	await _settle()
	_expect(scroll.scroll_vertical > 0, "Dragging near the left edge of the thumb scrolls the word list")
	_expect(reattached.size.y <= 650.0 and reattached.size.x <= 900.0, "A long list stays inside the editor instead of extending it")
	anchor.queue_free()
	await process_frame
	_finish(scratch)


func _finish(scratch: String) -> void:
	if FileAccess.file_exists(scratch):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	print("Word Defense wordbook menu: %d/%d checks." % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)
