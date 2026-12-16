extends SceneTree
## Exercise the actual settings buttons, including mobile input with mouse emulation off.
var game := preload("res://game/main.gd").new()
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)


func frame() -> void:
	await process_frame
	await process_frame


func tap(key: String) -> void:
	var buttons := game.hud.buttons
	check(buttons.has(key), "Missing button " + key)
	if buttons.has(key):
		game.tap(buttons[key].get_center())
	await frame()


func run() -> void:
	game.record.path = "user://word-bubble-licenses-%d.cfg" % OS.get_process_id()
	game.record.muted = true
	root.add_child(game)
	game.access.limited = true
	game.access.full = false
	await frame()
	await tap("settings")
	check(game.hud.buttons.has("shop"), "Restore remains available")
	await tap("licenses")
	var view := game.hud.licenses
	check(view.text == Engine.get_license_text() and not view.bbcode_enabled, "MIT plain text")
	await tap("license_tab1")
	for lang in ["ko", game.Lesson.Edition.language]:
		var notice := FileAccess.get_file_as_string("res://content/fonts/%s-OFL.txt" % lang)
		check(not notice.is_empty() and view.text.contains(notice), "OFL " + lang)
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(522, 484)
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(0, -136)
	drag.position = touch.position + drag.relative
	root.push_input(drag, true)
	touch.pressed = false
	root.push_input(touch, true)
	await frame()
	check(view.get_v_scroll_bar().value > 0 and view.finger == -1, "Touch scroll and release")
	for tab in [2, 3]:
		await tap("license_tab%d" % tab)
		var content := ""
		check(not game.hud.buttons.has("license_prev"), "First page")
		for page in view.pages:
			if page > 0:
				await tap("license_next")
			check(view.page == page and view.get_v_scroll_bar().value == 0, "Page starts at top")
			content += view.text
		if tab == 2:
			for component in Engine.get_copyright_info():
				check(content.contains(component.name), component.name)
		else:
			for license_text in Engine.get_license_info().values():
				check(content.contains(license_text), "Complete license text")
		check(not game.hud.buttons.has("license_next"), "Last page")
		await tap("license_prev")
		check(view.page == view.pages - 2, "Previous page")
	await tap("back")
	check(game.screen == "settings" and game.hud.licenses == null, "Back to settings")
	game.access.limited = false
	await frame()
	check(not game.hud.buttons.has("shop"), "No store on desktop")
	await tap("licenses")
	check(game.hud.licenses.tab == 0, "Reopen reader")
	game.back()
	await frame()
	check(game.screen == "settings" and game.hud.licenses == null, "System back")
	await tap("back")
	check(game.screen == "home" and not FileAccess.file_exists(game.record.path), "No checkpoint changes")
	game.queue_free()
	await create_timer(.2).timeout
	print("Licenses: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
