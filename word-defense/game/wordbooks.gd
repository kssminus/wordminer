class_name DefenseWordbooks
extends RefCounted
## Local-only catalog. The writable path is independent of the packaged deck.

const UI = preload("res://game/interface_text.gd")
const Course = preload("res://game/course.gd")
const QuizBank = preload("res://game/quiz_bank.gd")
const SAVE_VERSION := 1

var books: Array[Dictionary]:
	get:
		return _books.duplicate(true)
var last_error := ""

var _path: String
var _books: Array[Dictionary] = []
var _preserve_source := false
var _crypto := Crypto.new()


func _init(path: String = "user://wordbooks-v1.json") -> void:
	_path = ProjectSettings.globalize_path(path)
	_load()


func create(name: String) -> String:
	last_error = ""
	var clean := QuizBank.clean_wordbook_text(name)
	if not _check_name(clean):
		return ""
	var id := _crypto.generate_random_bytes(16).hex_encode()
	while id.is_empty() or _index_of(id) >= 0:
		id = _crypto.generate_random_bytes(16).hex_encode()
	var changed := _books.duplicate(true)
	changed.append({"id": id, "name": clean, "entries": []})
	return id if _commit(changed) else ""


func rename(id: String, name: String) -> bool:
	last_error = ""
	var index := _index_of(id)
	if index < 0:
		return _unknown_book()
	var clean := QuizBank.clean_wordbook_text(name)
	if not _check_name(clean, id):
		return false
	if _books[index].name == clean:
		return true
	var changed := _books.duplicate(true)
	changed[index].name = clean
	return _commit(changed)


func remove(id: String) -> bool:
	last_error = ""
	var index := _index_of(id)
	if index < 0:
		return _unknown_book()
	var changed := _books.duplicate(true)
	changed.remove_at(index)
	return _commit(changed)


func get_book(id: String) -> Dictionary:
	var index := _index_of(id)
	return _books[index].duplicate(true) if index >= 0 else {}


func put_entry(id: String, word: String, meaning: String, index: int = -1) -> bool:
	last_error = ""
	var book_index := _index_of(id)
	if book_index < 0:
		return _unknown_book()
	var current: Array = _books[book_index].entries
	if index < -1 or index >= current.size():
		last_error = UI.text("수정할 단어를 찾을 수 없어요.")
		return false
	var clean_word := QuizBank.clean_wordbook_text(word)
	var clean_meaning := QuizBank.clean_wordbook_text(meaning)
	if clean_word.is_empty() or clean_meaning.is_empty():
		last_error = UI.text("%s 단어와 한국어 뜻을 모두 입력해주세요.") % Course.label()
		return false
	var key := QuizBank.wordbook_word_key(clean_word)
	for position in current.size():
		if position != index and key == QuizBank.wordbook_word_key(current[position].word):
			last_error = UI.text("이미 단어장에 있는 단어예요.")
			return false
	var changed := _books.duplicate(true)
	var row := {"word": clean_word, "meaning": clean_meaning}
	if index >= 0:
		changed[book_index].entries[index] = row
	else:
		changed[book_index].entries.append(row)
	return _commit(changed)


func delete_entry(id: String, index: int) -> bool:
	last_error = ""
	var book_index := _index_of(id)
	if book_index < 0:
		return _unknown_book()
	if index < 0 or index >= _books[book_index].entries.size():
		last_error = UI.text("삭제할 단어를 찾을 수 없어요.")
		return false
	var changed := _books.duplicate(true)
	changed[book_index].entries.remove_at(index)
	return _commit(changed)


func is_playable(id: String) -> bool:
	var index := _index_of(id)
	return index >= 0 and QuizBank.can_play_custom_words(_books[index].entries)


func _index_of(id: String) -> int:
	for index in _books.size():
		if _books[index].id == id:
			return index
	return -1


func _check_name(name: String, ignored_id: String = "") -> bool:
	if name.is_empty():
		last_error = UI.text("단어장 이름을 입력해주세요.")
		return false
	for book in _books:
		if book.id != ignored_id and String(book.name).to_lower() == name.to_lower():
			last_error = UI.text("같은 이름의 단어장이 이미 있어요.")
			return false
	return true


func _unknown_book() -> bool:
	last_error = UI.text("단어장을 찾을 수 없어요.")
	return false


func _load() -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		_invalid_source()
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		_invalid_source()
		return
	var doc: Dictionary = json.data
	var version: Variant = doc.get("version")
	var saved: Variant = doc.get("books")
	if not (version is int or version is float) or version != SAVE_VERSION or not saved is Array:
		_invalid_source()
		return
	var loaded: Array[Dictionary] = []
	var ids := {}
	var names := {}
	for value: Variant in saved:
		if not value is Dictionary:
			_invalid_source()
			return
		var id: Variant = value.get("id")
		var name: Variant = value.get("name")
		var saved_rows: Variant = value.get("entries")
		if not id is String or id.is_empty() or ids.has(id) or not name is String or not saved_rows is Array:
			_invalid_source()
			return
		var clean_name := QuizBank.clean_wordbook_text(name)
		var key := clean_name.to_lower()
		var clean_rows := QuizBank.clean_wordbook_rows(saved_rows)
		if clean_name.is_empty() or names.has(key) or clean_rows.size() != saved_rows.size():
			_invalid_source()
			return
		ids[id] = true
		names[key] = true
		loaded.append({"id": id, "name": clean_name, "entries": clean_rows})
	_books = loaded


func _invalid_source() -> void:
	last_error = UI.text("저장한 단어장을 읽을 수 없어요. 새로 저장할 때 원본을 별도 보관해요.")
	_preserve_source = true


func _commit(changed: Array[Dictionary]) -> bool:
	if DirAccess.make_dir_recursive_absolute(_path.get_base_dir()) != OK:
		return _save_failed()
	var temp := _path + ".tmp-" + _crypto.generate_random_bytes(8).hex_encode()
	var output := FileAccess.open(temp, FileAccess.WRITE)
	if output == null:
		return _save_failed()
	var wrote := output.store_string(JSON.stringify({"version": SAVE_VERSION, "books": changed}))
	output.flush()
	var success := wrote and output.get_error() == OK
	output.close()
	if not success:
		DirAccess.remove_absolute(temp)
		return _save_failed()
	if _preserve_source and FileAccess.file_exists(_path):
		var backup := _path + ".unreadable-" + _crypto.generate_random_bytes(8).hex_encode()
		if DirAccess.copy_absolute(_path, backup) != OK:
			DirAccess.remove_absolute(temp)
			last_error = UI.text("이전 단어장 파일을 보관할 수 없어 새 내용을 저장하지 않았어요.")
			return false
	# Rename a completely written sibling into place, preserving the original
	# file and the in-memory catalog if writing or replacing it fails.
	if DirAccess.rename_absolute(temp, _path) != OK:
		DirAccess.remove_absolute(temp)
		return _save_failed()
	_books = changed
	_preserve_source = false
	return true


func _save_failed() -> bool:
	last_error = UI.text("단어장을 저장할 수 없어요. 이전 내용은 그대로 남아 있어요.")
	return false
