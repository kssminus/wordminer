class_name DefenseWordbookMenu
extends PanelContainer
## Editor for locally stored wordbooks in the active course.

signal back_requested
signal start_requested(book: Dictionary)
signal menu_clicked

const UI = preload("res://game/interface_text.gd")
const Course = preload("res://game/course.gd")
const INK := Color("#ecf3ff")
const MUTED := Color("#9eafc8")
const GOLD := Color("#ffbf73")
const EDGE := Color("#344967")
const GREEN := Color("#74e9b1")
const RED := Color("#ff9b99")
const SCROLL_TARGET_SIZE := 48.0

var _store: DefenseWordbooks
var _selected_id := ""
var _edit_index := -1
var _book_rows: VBoxContainer
var _entry_rows: VBoxContainer
var _new_name: LineEdit
var _book_name: LineEdit
var _word: LineEdit
var _meaning: LineEdit
var _count: Label
var _entry_caption: Label
var _status: Label
var _requirement: Label
var _rename: Button
var _delete_book: Button
var _save_entry: Button
var _cancel_edit: Button
var _start: Button
var _confirmation: HBoxContainer
const REVIEW_PAGE_SIZE := 10
var _review_bank: DefenseQuizBank
var _review_rows: Array[Dictionary] = []
var _review_page := 0
var _review_search: LineEdit
var _review_prev: Button
var _review_next: Button
var _review_scroll_rows: VBoxContainer
var _review_detail: RichTextLabel
var _review_stats: Label
var _review_listen: Button
var _review_audio: AudioStreamPlayer
var _review_clip := ""


## Can be called before adding this panel to a scene or on an existing panel.
func setup(store: DefenseWordbooks) -> void:
	_store = store
	if is_node_ready():
		_choose_initial_book()


## The battle browser is read-only and owns its own voice player, so it cannot
## interrupt or unlock the paused quiz's pronunciation gate.
func setup_review(bank: DefenseQuizBank) -> void:
	_review_bank = bank


func _ready() -> void:
	if _review_bank != null:
		_build_review()
		return
	name = "WordbookMenu"
	custom_minimum_size = Vector2(874, 622)
	add_theme_stylebox_override("panel", _panel_style(Color("#162338"), GOLD, 20, 20))
	var content := _vbox(11)
	add_child(content)
	content.add_child(_label(UI.text("학습 모드  /  ") + Course.label(), 15, GOLD))
	content.add_child(_label(UI.text("내 단어장"), 31))
	content.add_child(_label(UI.text("%s 단어와 한국어 뜻을 짝지어 나만의 보급 퀴즈를 만들어요.") % Course.label(), 16, MUTED))

	var body := _hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	_build_library(body)
	_build_editor(body)

	_status = _label("", 15, MUTED)
	_status.name = "WordbookStatus"
	_status.custom_minimum_size.y = 24
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(_status)
	var footer := _hbox(10)
	content.add_child(footer)
	footer.add_child(_button("BackFromWordbooks", UI.text("메인 메뉴"), func() -> void: back_requested.emit(), Vector2(119, 44)))
	_requirement = _label("", 15, MUTED)
	_requirement.name = "WordbookRequirement"
	_requirement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_requirement.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_requirement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_requirement)
	_start = _button("StartWordbook", UI.text("이 단어장으로 시작"), _start_selected, Vector2(206, 44), true, false, false)
	footer.add_child(_start)
	_choose_initial_book()


func _build_review() -> void:
	name = "BattleWordbook"
	custom_minimum_size = Vector2(810, 545)
	add_theme_stylebox_override("panel", _panel_style(Color("#162338"), GOLD, 20, 20))
	var content := _vbox(10)
	add_child(content)
	var header := _hbox(10)
	content.add_child(header)
	var title := _label(UI.text("단어장"), 31, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var total := _label(UI.text("보유 단어 %d개") % _review_bank.unlocked_count, 21, INK)
	total.name = "UnlockedWordCount"
	header.add_child(total)
	header.add_child(_button("CloseBattleWordbook", UI.text("닫기"), func() -> void: back_requested.emit(), Vector2(115, 46)))
	content.add_child(_label(UI.text("해금한 단어를 복습하세요. 단어장 편집은 메인 메뉴에서 할 수 있어요."), 16, MUTED))
	_review_search = _make_input("SearchUnlockedWords", UI.text("단어 또는 뜻 검색"))
	_review_search.custom_minimum_size.y = 46
	_review_search.text_changed.connect(_search_review)
	content.add_child(_review_search)

	var body := _hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	var results := _subpanel()
	results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(results)
	var list := _vbox(8)
	results.add_child(list)
	_review_scroll_rows = _scroll_rows(list, "UnlockedWordRows", 170)
	var pages := _hbox(7)
	list.add_child(pages)
	_review_prev = _button("PreviousWordPage", UI.text("이전"), _change_review_page.bind(-1), Vector2(78, 44))
	pages.add_child(_review_prev)
	_count = _label("", 15, MUTED)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pages.add_child(_count)
	_review_next = _button("NextWordPage", UI.text("다음"), _change_review_page.bind(1), Vector2(78, 44))
	pages.add_child(_review_next)

	var details := _subpanel()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(details)
	var detail := _vbox(8)
	details.add_child(detail)
	_review_detail = RichTextLabel.new()
	_review_detail.name = "UnlockedWordDetails"
	_review_detail.add_theme_font_size_override("normal_font_size", 21)
	_review_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_scroll_bar(_review_detail.get_v_scroll_bar())
	detail.add_child(_review_detail)
	_review_stats = _label("", 16, GREEN)
	_review_stats.name = "UnlockedWordStats"
	_review_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_review_stats)
	_review_listen = _button("HearUnlockedWord", UI.text("발음 듣기"), _play_review_clip, Vector2(0, 46))
	detail.add_child(_review_listen)
	_review_audio = AudioStreamPlayer.new()
	add_child(_review_audio)
	_search_review("")


func _search_review(query: String) -> void:
	_review_rows = _review_bank.unlocked_entries_matching(query)
	_review_page = 0
	_refresh_review_page()


func _change_review_page(direction: int) -> void:
	var last := maxi(0, ceili(float(_review_rows.size()) / REVIEW_PAGE_SIZE) - 1)
	_review_page = clampi(_review_page + direction, 0, last)
	_refresh_review_page()


func _refresh_review_page() -> void:
	_clear_rows(_review_scroll_rows)
	var scroller := _review_scroll_rows.get_parent() as ScrollContainer
	scroller.scroll_vertical = 0
	var pages := maxi(1, ceili(float(_review_rows.size()) / REVIEW_PAGE_SIZE))
	var first := _review_page * REVIEW_PAGE_SIZE
	var last := mini(first + REVIEW_PAGE_SIZE, _review_rows.size())
	var page_number := "%d/%d" % [_review_page + 1, pages]
	_count.text = page_number if _review_search.text.strip_edges().is_empty() else UI.text("검색 결과 %d개  ·  %s") % [_review_rows.size(), page_number]
	_review_prev.disabled = _review_page <= 0
	_review_next.disabled = _review_page >= pages - 1
	for index in range(first, last):
		var row := _review_rows[index]
		var button := _button("UnlockedWord_%d" % index, "%s  ·  %s" % [row.word, row.meaning],
			_show_review_entry.bind(row), Vector2(0, 42), false, false, false)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = button.text
		_review_scroll_rows.add_child(button)
	_show_review_entry(_review_rows[first] if first < last else {})


func _show_review_entry(entry: Dictionary) -> void:
	_review_audio.stop()
	_review_clip = String(entry.get("audio", ""))
	_review_listen.disabled = _review_clip.is_empty() or not ResourceLoader.exists(_review_clip, "AudioStream")
	_review_stats.hide()
	if entry.is_empty():
		_review_detail.text = UI.text("검색 결과가 없어요.")
		return
	_review_detail.text = "%s\n%s" % [entry.word, entry.meaning]
	var example := String(entry.get("example", ""))
	if example.is_empty():
		_review_detail.text += "\n\n" + UI.text("등록된 예문이 없어요.")
	else:
		_review_detail.text += "\n\n" + UI.text("예문") + "\n" + example
		var translation := String(entry.get("translation", ""))
		if not translation.is_empty():
			_review_detail.text += "\n" + translation
	var accuracy := _review_bank.word_accuracy(entry.id)
	_review_stats.text = (UI.text("정답 %d회  ·  시도 %d회  ·  정답률 %d%%") % [accuracy.correct, accuracy.tries, accuracy.percent]
		if accuracy.tries > 0 else UI.text("정답 0회  ·  시도 0회  ·  정답률 —"))
	_review_stats.show()


func _play_review_clip() -> void:
	if _review_listen.disabled:
		return
	var clip := load(_review_clip) as AudioStream
	if clip != null:
		_review_audio.stream = clip
		if DisplayServer.get_name() != "headless":
			_review_audio.play()


func _build_library(body: HBoxContainer) -> void:
	var frame := _subpanel()
	frame.custom_minimum_size.x = 234
	body.add_child(frame)
	var library := _vbox(8)
	frame.add_child(library)
	var title := _hbox(5)
	library.add_child(title)
	var heading := _label(UI.text("단어장 목록"), 18)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	_count = _label("", 14, MUTED)
	title.add_child(_count)
	_book_rows = _scroll_rows(library, "WordbookRows", 125)
	library.add_child(_label(UI.text("새 단어장"), 15, MUTED))
	_new_name = _make_input("NewWordbookName", UI.text("예: 여행 ") + Course.label())
	_new_name.text_submitted.connect(func(_text: String) -> void: _create_book())
	library.add_child(_new_name)
	library.add_child(_button("CreateWordbook", UI.text("단어장 만들기"), _create_book))


func _build_editor(body: HBoxContainer) -> void:
	var frame := _subpanel()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(frame)
	var editor := _vbox(8)
	frame.add_child(editor)
	var header := _hbox(7)
	editor.add_child(header)
	var heading := _label(UI.text("단어장 편집"), 18)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_entry_caption = _label("", 14, MUTED)
	header.add_child(_entry_caption)

	var name_row := _hbox(7)
	editor.add_child(name_row)
	_book_name = _make_input("EditWordbookName", UI.text("단어장 이름"))
	_book_name.text_submitted.connect(func(_text: String) -> void: _rename_selected())
	name_row.add_child(_book_name)
	_rename = _button("RenameWordbook", UI.text("이름 저장"), _rename_selected, Vector2(94, 38))
	name_row.add_child(_rename)
	_delete_book = _button("DeleteWordbook", UI.text("단어장 삭제"), _ask_delete_book, Vector2(102, 38), false, true)
	name_row.add_child(_delete_book)

	_confirmation = _hbox(6)
	_confirmation.name = "ConfirmWordbookDeletion"
	editor.add_child(_confirmation)
	var warning := _label(UI.text("등록한 단어도 함께 삭제돼요."), 14, RED)
	warning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_confirmation.add_child(warning)
	_confirmation.add_child(_button("ConfirmDeleteWordbook", UI.text("삭제하기"), _remove_selected, Vector2(84, 36), false, true))
	_confirmation.add_child(_button("CancelDeleteWordbook", UI.text("취소"), func() -> void: _confirmation.hide(), Vector2(58, 36)))
	_confirmation.hide()

	var columns := _hbox(8)
	editor.add_child(columns)
	columns.add_child(_column(Course.label(), 14, MUTED))
	columns.add_child(_column(UI.text("한국어 뜻"), 14, MUTED))
	var actions := Control.new()
	actions.custom_minimum_size.x = 107
	columns.add_child(actions)
	_entry_rows = _scroll_rows(editor, "WordRows", 110)

	var entry_form := _hbox(7)
	editor.add_child(entry_form)
	_word = _make_input("VietnameseWord", Course.label() + UI.text(" 단어 또는 구절"))
	_word.text_submitted.connect(func(_text: String) -> void: _meaning.grab_focus())
	entry_form.add_child(_word)
	_meaning = _make_input("KoreanMeaning", UI.text("한국어 뜻"))
	_meaning.text_submitted.connect(func(_text: String) -> void: _save_word())
	entry_form.add_child(_meaning)
	_save_entry = _button("SaveWord", UI.text("단어 추가"), _save_word, Vector2(93, 38), true)
	entry_form.add_child(_save_entry)
	_cancel_edit = _button("CancelWordEdit", UI.text("취소"), _reset_entry_form, Vector2(58, 38))
	entry_form.add_child(_cancel_edit)
	_cancel_edit.hide()


func _scroll_rows(parent: Control, node_name: String, height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = node_name + "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = height
	scroll.follow_focus = true
	_style_scroll_bar(scroll.get_v_scroll_bar())
	parent.add_child(scroll)
	var rows := _vbox(5)
	rows.name = node_name
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


func _style_scroll_bar(bar: VScrollBar) -> void:
	var track := _panel_style(Color("#1b2b46"), EDGE, 10, 0)
	track.content_margin_left = SCROLL_TARGET_SIZE / 2.0
	track.content_margin_right = SCROLL_TARGET_SIZE / 2.0
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var tint := MUTED if state == "grabber" else GOLD
		var thumb := _panel_style(tint, EDGE, 10, 0)
		thumb.content_margin_top = SCROLL_TARGET_SIZE / 2.0
		thumb.content_margin_bottom = SCROLL_TARGET_SIZE / 2.0
		bar.add_theme_stylebox_override(state, thumb)


func _choose_initial_book() -> void:
	if _store == null or _store.books.is_empty():
		_select_book("")
	elif _store.get_book(_selected_id).is_empty():
		_select_book(str(_store.books[0]["id"]))
	else:
		_select_book(_selected_id)


func _select_book(id: String) -> void:
	_selected_id = id
	_confirmation.hide()
	_reset_entry_form()
	_notice("")
	_refresh_all()


func _refresh_all() -> void:
	var books: Array[Dictionary] = []
	if _store != null:
		books = _store.books
	var selected := _store.get_book(_selected_id) if _store != null else {}
	var entries: Array = selected.get("entries", [])
	var exists := not selected.is_empty()
	_clear_rows(_book_rows)
	_count.text = UI.text("%d개") % books.size()
	if books.is_empty():
		var empty := _label(UI.text("아직 단어장이 없어요.\n아래에 이름을 입력해 만들어 보세요."), 15, MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_book_rows.add_child(empty)
	else:
		for index in books.size():
			var book := books[index]
			var id := str(book["id"])
			var choose := _button("ChooseWordbook_%d" % index, UI.text("%s · %d개") % [book["name"], book["entries"].size()],
				_select_book.bind(id), Vector2(0, 39), id == _selected_id)
			choose.alignment = HORIZONTAL_ALIGNMENT_LEFT
			choose.tooltip_text = str(book["name"])
			_book_rows.add_child(choose)

	_book_name.text = str(selected.get("name", ""))
	_book_name.editable = exists
	_rename.disabled = not exists
	_delete_book.disabled = not exists
	_word.editable = exists
	_meaning.editable = exists
	_save_entry.disabled = not exists
	_entry_caption.text = UI.text("%d개 등록") % entries.size() if exists else UI.text("단어장을 선택하세요")
	_clear_rows(_entry_rows)
	if entries.is_empty():
		_entry_rows.add_child(_label(UI.text("아래 입력칸에서 첫 단어를 추가하세요.") if exists else UI.text("왼쪽에서 단어장을 만들거나 선택하세요."), 15, MUTED))
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var row := _hbox(7)
		_entry_rows.add_child(row)
		row.add_child(_column(str(entry["word"]), 16))
		row.add_child(_column(str(entry["meaning"]), 16, MUTED))
		row.add_child(_button("EditWord_%d" % index, UI.text("수정"), _edit_word.bind(index), Vector2(50, 34)))
		row.add_child(_button("DeleteWord_%d" % index, UI.text("삭제"), _remove_word.bind(index), Vector2(50, 34), false, true))
	var can_start := exists and _store.is_playable(_selected_id)
	_start.disabled = not can_start
	_requirement.text = UI.text("단어장 퀴즈를 시작할 수 있어요.") if can_start else UI.text("서로 다른 %s 단어와 한국어 뜻이 각각 4개 필요해요.") % Course.label()
	_requirement.add_theme_color_override("font_color", GREEN if can_start else MUTED)


func _create_book() -> void:
	if _store == null:
		return
	var id := _store.create(_new_name.text)
	if id.is_empty():
		_notice_store_error()
		return
	_new_name.clear()
	_select_book(id)
	_notice(UI.text("새 단어장을 만들었어요."), GREEN)
	_word.grab_focus()


func _rename_selected() -> void:
	if _selected_id.is_empty():
		return
	if not _store.rename(_selected_id, _book_name.text):
		_notice_store_error()
		return
	_refresh_all()
	_notice(UI.text("단어장 이름을 저장했어요."), GREEN)


func _ask_delete_book() -> void:
	if not _selected_id.is_empty():
		_confirmation.show()


func _remove_selected() -> void:
	if not _confirmation.visible or _selected_id.is_empty():
		return
	if not _store.remove(_selected_id):
		_notice_store_error()
		return
	_choose_initial_book()
	_notice(UI.text("단어장을 삭제했어요."), GREEN)


func _edit_word(index: int) -> void:
	var book := _store.get_book(_selected_id)
	var entries: Array = book.get("entries", [])
	if index < 0 or index >= entries.size():
		return
	_edit_index = index
	_word.text = str(entries[index]["word"])
	_meaning.text = str(entries[index]["meaning"])
	_save_entry.text = UI.text("변경 저장")
	_cancel_edit.show()
	_notice(UI.text("단어 또는 뜻을 고친 뒤 변경 내용을 저장하세요."))
	_word.grab_focus()
	_word.caret_column = _word.text.length()


func _save_word() -> void:
	if _selected_id.is_empty():
		return
	var editing := _edit_index >= 0
	if not _store.put_entry(_selected_id, _word.text, _meaning.text, _edit_index):
		_notice_store_error()
		return
	_reset_entry_form()
	_refresh_all()
	_notice(UI.text("단어 변경 내용을 저장했어요.") if editing else UI.text("단어를 추가했어요."), GREEN)
	_word.grab_focus()


func _remove_word(index: int) -> void:
	if _selected_id.is_empty():
		return
	if not _store.delete_entry(_selected_id, index):
		_notice_store_error()
		return
	if _edit_index == index:
		_reset_entry_form()
	elif _edit_index > index:
		_edit_index -= 1
	_refresh_all()
	_notice(UI.text("단어를 삭제했어요."), GREEN)


func _reset_entry_form() -> void:
	_edit_index = -1
	_word.clear()
	_meaning.clear()
	_save_entry.text = UI.text("단어 추가")
	_cancel_edit.hide()


func _start_selected() -> void:
	if _store != null and _store.is_playable(_selected_id):
		start_requested.emit(_store.get_book(_selected_id).duplicate(true))


func _notice(value: String, tint := MUTED) -> void:
	_status.text = value
	_status.tooltip_text = value
	_status.add_theme_color_override("font_color", tint)


func _notice_store_error() -> void:
	_notice(_store.last_error if not _store.last_error.is_empty() else UI.text("변경 내용을 저장하지 못했어요."), RED)


func _clear_rows(rows: VBoxContainer) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()


func _subpanel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color("#111d31"), EDGE, 12, 12))
	return panel


func _vbox(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


func _hbox(gap: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


func _column(value: String, font_size: int, tint := INK) -> Label:
	var text := _label(value, font_size, tint)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.tooltip_text = value
	return text


func _label(value: String, font_size: int, tint := INK) -> Label:
	var text := Label.new()
	text.text = value
	text.add_theme_font_size_override("font_size", font_size)
	text.add_theme_color_override("font_color", tint)
	return text


func _make_input(node_name: String, placeholder: String) -> LineEdit:
	var control := LineEdit.new()
	control.name = node_name
	control.placeholder_text = placeholder
	control.tooltip_text = placeholder
	control.custom_minimum_size.y = 38
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.add_theme_font_size_override("font_size", 16)
	control.add_theme_color_override("font_color", INK)
	control.add_theme_color_override("font_placeholder_color", MUTED)
	control.add_theme_stylebox_override("normal", _panel_style(Color("#17263e"), EDGE, 8, 9))
	control.add_theme_stylebox_override("read_only", _panel_style(Color("#121c2d"), EDGE, 8, 9))
	control.add_theme_stylebox_override("focus", _panel_style(Color.TRANSPARENT, GOLD, 8, 9))
	return control


func _button(node_name: String, value: String, action: Callable, floor_size := Vector2(0, 38),
		primary := false, danger := false, menu_click := true) -> Button:
	var control := Button.new()
	control.name = node_name
	control.text = value
	control.custom_minimum_size = floor_size
	control.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	control.add_theme_font_size_override("font_size", 15)
	control.add_theme_color_override("font_color", RED if danger else INK)
	control.add_theme_color_override("font_disabled_color", Color("#75849a"))
	control.add_theme_stylebox_override("normal", _panel_style(Color("#5e3b2e") if primary else Color("#1b2b46"),
		GOLD if primary else EDGE, 8, 7))
	control.add_theme_stylebox_override("hover", _panel_style(Color("#76503b") if primary else Color("#253b59"), GOLD, 8, 7))
	control.add_theme_stylebox_override("pressed", _panel_style(Color("#374c65"), GOLD, 8, 7))
	control.add_theme_stylebox_override("disabled", _panel_style(Color("#131d2e"), EDGE, 8, 7))
	var focus := _panel_style(Color.TRANSPARENT, GOLD, 8, 7)
	focus.set_border_width_all(2)
	control.add_theme_stylebox_override("focus", focus)
	if menu_click:
		control.pressed.connect(menu_clicked.emit)
	control.pressed.connect(action)
	return control


func _panel_style(fill: Color, border: Color, radius: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_corner_radius_all(radius)
	box.set_border_width_all(1)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	return box
