extends RefCounted
## The build selects exactly one manifest and its matching audio directory.
const PATH := "res://content/course.json"
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))


static func label() -> String:
	return data["label"]


static func is_vietnamese() -> bool:
	return data["language"] == "vi"


static func supply_modes(listening_enabled := true) -> Array[String]:
	var modes: Array[String] = ["meaning", "reverse"]
	if is_vietnamese():
		modes.append("tone")
	elif listening_enabled:
		modes.append("listening")
	return modes


static func english_interface() -> bool:
	return data.get("baseLanguage", "ko") == "en"
