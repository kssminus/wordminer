extends RefCounted
## Read notices from the running engine and the same font files shipped in the app.

const Edition = preload("res://game/edition.gd")

static func sections() -> Array[Dictionary]:
	return [
		{"title": "Godot 엔진", "text": Engine.get_license_text()},
		{"title": "글꼴", "text": _fonts()},
		{"title": "저작권 고지", "entries": _notices()},
		{"title": "라이선스 원문", "entries": _licenses()},
	]


static func _fonts() -> String:
	var kr := FileAccess.get_file_as_string("res://content/fonts/ko-OFL.txt")
	if Edition.japanese:
		var jp := FileAccess.get_file_as_string("res://content/fonts/ja-OFL.txt")
		return "Noto Sans KR\n\n" + kr + "\n\nNoto Sans JP\n\n" + jp
	if Edition.english:
		var en := FileAccess.get_file_as_string("res://content/fonts/en-OFL.txt")
		return "Noto Sans KR\n\n" + kr + "\n\nNoto Sans\n\n" + en
	var sc := FileAccess.get_file_as_string("res://content/fonts/zh-OFL.txt")
	if kr == sc:
		return "Noto Sans KR · Noto Sans SC\n\n" + kr
	return "Noto Sans KR\n\n" + kr + "\n\nNoto Sans SC\n\n" + sc


static func _notices() -> PackedStringArray:
	var notices := PackedStringArray()
	for component in Engine.get_copyright_info():
		# Several source files can share the same license and copyright holders.
		var holders_by_license := {}
		for part in component.parts:
			if not holders_by_license.has(part.license):
				holders_by_license[part.license] = []
			for holder in part.copyright:
				if holder not in holders_by_license[part.license]:
					holders_by_license[part.license].append(holder)
		var lines := PackedStringArray([component.name])
		for license_name in holders_by_license:
			lines.append("License: " + license_name)
			for holder in holders_by_license[license_name]:
				lines.append("Copyright (c) " + holder)
		notices.append("\n".join(lines))
	return notices


static func _licenses() -> PackedStringArray:
	var licenses := Engine.get_license_info()
	var names := licenses.keys()
	names.sort()
	var texts := PackedStringArray()
	for license_name in names:
		texts.append(license_name + "\n\n" + licenses[license_name])
	return texts
