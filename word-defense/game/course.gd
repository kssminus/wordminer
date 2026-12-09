extends RefCounted
## The build selects exactly one manifest and its matching audio directory.
const PATH := "res://content/course.json"
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))


static func label() -> String:
	return data["label"]


static func is_vietnamese() -> bool:
	return data["language"] == "vi"


static func crossbow_mode() -> String:
	return "tone" if is_vietnamese() else "listening"


static func english_interface() -> bool:
	return data.get("baseLanguage", "ko") == "en"
