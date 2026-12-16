extends RefCounted
## An edition is selected at build time and never changes under a saved game.
static var language := String(ProjectSettings.get_setting("word_bubble/language", "zh"))
static var english := language == "en"
static var font_path := "res://content/fonts/%s.ttf" % language


static func word_id(number: int) -> String:
	return "%s-%03d" % [language, number]
