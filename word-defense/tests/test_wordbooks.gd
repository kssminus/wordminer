extends SceneTree

const Wordbooks = preload("res://game/wordbooks.gd")
const QuizBank = preload("res://game/quiz_bank.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	var path := "user://test-wordbooks-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var absolute := ProjectSettings.globalize_path(path)
	var file := path.path_join("catalog.json")
	_test_catalog(file)
	_test_invalid_file(path.path_join("broken.json"))
	_test_vietnamese_keys()
	_test_custom_pack()
	_test_custom_resume()
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
	print("Wordbooks: %d/%d checks." % [checks - failures, checks])
	quit(1 if failures else 0)


func _test_catalog(path: String) -> void:
	var store := Wordbooks.new(path)
	_check(store.books.is_empty() and store.last_error.is_empty(), "new catalog starts empty without an error")
	_check(store.create(" \t ").is_empty() and not store.last_error.is_empty(), "empty name is rejected in Korean")
	var primary := store.create("  베트남어\t수업  ")
	var spare := store.create("복습")
	_check(not primary.is_empty() and not spare.is_empty() and primary != spare, "two books have distinct stable IDs")
	_check(store.get_book(primary).name == "베트남어 수업", "book names remove accidental whitespace")
	_check(store.create("베트남어 수업").is_empty() and not store.rename(spare, "베트남어 수업"), "duplicate names rejected")
	_check(store.rename(primary, "내 단어장") and store.get_book(primary).id == primary, "renaming retains the book ID")
	_check(not store.put_entry(primary, "nước", "") and not store.put_entry(primary, "", "물"), "both text fields required")
	for pair: Array in [["ba\u0323n", "친구"], ["ăn", "먹다"], ["uống", "마시다"], ["nước", "물"], ["đồ uống", "물"]]:
		_check(store.put_entry(primary, pair[0], pair[1]), "add " + pair[0])
	_check(not store.put_entry(primary, "  BẠN  ", "다른 뜻"), "canonical spelling and case detect duplicate Vietnamese words")
	_check(store.is_playable(primary) and not store.is_playable(spare), "requires four distinct words and meanings")
	_check(store.put_entry(primary, "nước", "물이요", 3), "edit keeps the row at its index")
	_check(not store.put_entry(primary, "ăn", "이미 존재", 3), "edit cannot duplicate another entry")
	_check(not store.delete_entry(primary, -1) and not store.delete_entry(primary, 123), "out-of-range edits are rejected")
	var copy := store.get_book(primary)
	copy.entries.clear()
	_check(store.get_book(primary).entries.size() == 5, "a caller cannot mutate persisted entries via get_book")
	var copy_of_catalog := store.books
	copy_of_catalog[0].entries.clear()
	_check(store.get_book(primary).entries.size() == 5, "catalog exposure is a detached snapshot")
	var reloaded := Wordbooks.new(path)
	_check(reloaded.books == store.books and reloaded.last_error.is_empty(), "book IDs, names, unicode and row order round-trip")
	_check(reloaded.delete_entry(primary, 4) and reloaded.delete_entry(primary, 3), "delete cards")
	_check(not reloaded.is_playable(primary), "deleting cards can make a book too small to play")
	_check(reloaded.remove(spare) and reloaded.get_book(spare).is_empty(), "delete a book without touching other books")
	_check(not reloaded.remove("missing") and not reloaded.rename("missing", "이름"), "missing IDs have safe failure")
	_check(Wordbooks.new(path).books == reloaded.books, "removals persist")

	var absolute := ProjectSettings.globalize_path(path)
	var displaced := absolute + ".saved"
	_check(DirAccess.rename_absolute(absolute, displaced) == OK, "create failed-save fixture")
	_check(DirAccess.make_dir_absolute(absolute) == OK, "block atomic replacement with a directory")
	var snapshot := reloaded.books
	_check(not reloaded.put_entry(primary, "một", "하나") and reloaded.books == snapshot,
		"failed replacement does not publish the in-memory mutation")
	_check(not reloaded.last_error.is_empty(), "save errors are surfaced to the editor")
	_check(DirAccess.remove_absolute(absolute) == OK and DirAccess.rename_absolute(displaced, absolute) == OK,
		"restore last saved fixture")
	_check(Wordbooks.new(path).books == snapshot, "snapshot remains readable after a failed replacement")


func _test_invalid_file(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	var raw := "{\"version\":1,\"books\":[{\"id\":\"broken\"}]}"
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	file.store_string(raw)
	file.close()
	var store := Wordbooks.new(path)
	_check(store.books.is_empty() and not store.last_error.is_empty(), "schema-invalid catalog loads safely with an explanation")
	_check(FileAccess.get_file_as_string(absolute) == raw, "loading a damaged file never changes it")
	_check(not store.create("새 단어장").is_empty(), "user can continue after a bad catalog")
	var kept := false
	for name in DirAccess.get_files_at(absolute.get_base_dir()):
		if name.begins_with(absolute.get_file() + ".unreadable-"):
			kept = FileAccess.get_file_as_string(absolute.get_base_dir().path_join(name)) == raw
	_check(kept and Wordbooks.new(path).books.size() == 1, "the damaged original is preserved alongside the recovered catalog")


func _test_vietnamese_keys() -> void:
	for pair: Array in [
		["a\u0323\u0306n", "ặn"], ["uô\u0301ng", "uống"],
		["n\u0075\u031b\u006f\u031b\u0301c", "nước"],
		["  CA\u0309M  ƠN ", "cảm ơn"], ["Wi-Fi", "wi-fi"],
	]:
		_check(QuizBank.wordbook_word_key(pair[0]) == pair[1], "canonical Vietnamese spelling for " + pair[1])
	_check(QuizBank.wordbook_word_key("bạn") != QuizBank.wordbook_word_key("bàn"), "different words remain distinct")
	for entry: Dictionary in QuizBank.Course.data.entries:
		_check(QuizBank.wordbook_word_key(entry.word) == QuizBank.clean_wordbook_text(entry.word).to_lower(),
			"bundled word ID spelling is preserved for " + entry.word)


func _test_custom_pack() -> void:
	var bank := QuizBank.new(37)
	var default_question := bank.make_question("meaning")
	bank.record(default_question, true)
	var rows: Array[Dictionary] = [
		{"word": "BẠN", "meaning": "친구", "audio": "user://user-supplied.mp3"},
		{"word": "bạn bè", "meaning": "친구"},
		{"word": "bằng hữu", "meaning": "친구"},
		{"word": "hảo hữu", "meaning": "친구"},
		{"word": "cố hữu", "meaning": "친구"},
		{"word": "đồng bọn", "meaning": "친구"},
		{"word": "đồng môn", "meaning": "친구"},
		{"word": "đồng đội", "meaning": "친구"},
		{"word": "cơm", "meaning": "밥", "audio": "res://content/audio/ban.mp3"},
		{"word": "rau", "meaning": "채소"},
		{"word": "bánh mì", "meaning": "빵"},
	]
	_check(not bank.set_custom_words(rows.slice(0, 8)) and bank.turn == 1 and bank.entries.size() == QuizBank.Course.data.entries.size(),
		"insufficient distinct meanings reject a deck without mutating the built-in run")
	_check(bank.set_custom_words(rows) and bank.turn == 0 and bank.stats.is_empty() and bank.unlocked_count == 8,
		"replacing the deck resets progress, turn and initial range")
	var lookup := {}
	for row in bank.entries:
		lookup[row.word] = row
	_check(lookup["BẠN"].audio == "res://content/audio/ban.mp3" and lookup["cơm"].audio == "res://content/audio/com.mp3",
		"bundled audio matches actual normalized words; custom audio paths cannot be injected")
	var first := bank.make_question("reverse")
	var seen := {}
	for index in 64:
		var mode := "reverse" if index % 2 == 0 else "meaning"
		var question := bank.make_question(mode)
		_check(question.source == "custom" and String(question.id).begins_with("custom:") and question.options.size() == 4,
			"only the custom source provides four valid options")
		_check(question.word_audio == lookup[question.word].audio and question.audio.is_empty(),
			"reading tasks preserve any eligible pronunciation without autoplay")
		var choice := 0
		for option: String in question.options:
			if mode == "reverse":
				_check(lookup.has(option) and (option == question.word or lookup[option].meaning != question.meaning),
					"reverse distractors never share the correct meaning")
				_check(bank.voice_for_choice(question, choice) == lookup[question.word].audio,
					"reverse feedback plays the target recording, including for a distractor")
			choice += 1
		seen[question.word] = true
		bank.record(question, true)
	_check(seen.has("cơm") and seen.has("rau") and seen.has("bánh mì"), "distinct meanings are promoted to the initial question pool")
	var tone := bank.make_question("tone")
	_check(tone.source == "builtin" and String(tone.id).begins_with("builtin:") and tone.audio.is_empty() and ResourceLoader.exists(tone.word_audio),
		"tone falls back to a packaged recording under a separate stats ID")
	bank.record(tone, false)
	bank.record(tone, true)
	_check(bank.stats[tone.id].modes.tone.tries == 1 and bank.stats[tone.id].modes.tone.correct == 0,
		"fallback maintains independent stats and ignores duplicate answers")
	_check(bank.voice_for_choice(tone, tone.answer_index) == tone.word_audio and bank.unlocked_count == 8,
		"tone choice uses the full original recording and never opens custom cards")
	var later := bank.unlock_more(99)
	_check(later.size() == 3 and String(later[0].id).begins_with("custom:") and later[0].has("audio"),
		"advancement unlocks only remaining custom cards with the expected schema")
	_check(bank.set_custom_words(rows) and bank.make_question("reverse") == first,
		"reselecting a deck restores its initial deterministic random seed")
	var resume := QuizBank.new(52)
	_check(resume.set_custom_words(rows) and resume.entries[0].id == bank.entries[0].id,
		"rebuilding a saved deck keeps stable checkpoint IDs independent of quiz RNG")


func _test_custom_resume() -> void:
	var rows := [{"word": "tôi", "meaning": "저"}, {"word": "rau", "meaning": "채소"},
		{"word": "cơm", "meaning": "밥"}, {"word": "bánh mì", "meaning": "빵"}]
	var bank := QuizBank.new(921)
	var restored := QuizBank.new(732)
	bank.set_custom_words(rows)
	restored.set_custom_words(rows)
	for index in 27:
		var question := bank.make_supply_question()
		bank.record(question, index % 3 != 0)
	var state: Dictionary = JSON.parse_string(JSON.stringify(bank.quiz_state()))
	_check(not QuizBank.new(4).restore_quiz(state), "custom progress is rejected by the bundled deck")
	_check(restored.restore_quiz(state), "custom stats and fallback questions restore together")
	var previous := ""
	for index in 80:
		var next := restored.make_supply_question()
		_check(next == bank.make_supply_question(), "restored custom supply preserves the next question")
		_check(next.word != previous, "custom and bundled aliases never repeat consecutively")
		previous = next.word
	rows[0].meaning = "나"
	var changed := QuizBank.new(1)
	changed.set_custom_words(rows)
	_check(not changed.restore_quiz(state), "a changed deck may not silently reuse stats")


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
