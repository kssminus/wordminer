extends RichTextLabel
## Only mount the reader when opened. The panel uses the same HUD hit targets as the game.
const Data = preload("res://game/license_data.gd")
var sections := Data.sections()
var tab := 0
var page := 0
var pages := 1
var finger := -1


func _ready() -> void:
	position = Vector2(132, 233)
	var face := FontVariation.new()
	face.base_font = ThemeDB.fallback_font
	face.fallbacks = [load("res://content/fonts/ko.ttf")]
	add_theme_font_override("normal_font", face)
	add_theme_font_size_override("normal_font_size", 21)
	add_theme_color_override("default_color", Color("293d63"))
	add_theme_constant_override("line_separation", 5)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bar := get_v_scroll_bar()
	for key in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("e8effb") if key == "scroll" else Color("719ce1")
		style.set_corner_radius_all(6)
		style.content_margin_left = 14
		style.content_margin_top = 30 if key != "scroll" else 0
		bar.add_theme_stylebox_override(key, style)
	_show_page()


func _show_page() -> void:
	var section: Dictionary = sections[tab]
	if section.has("entries"):
		var entries: PackedStringArray = section.entries
		var per_page := 5 if tab == 2 else 1
		pages = ceili(float(entries.size()) / per_page)
		text = "\n\n".join(entries.slice(page * per_page, (page + 1) * per_page))
	else:
		pages = 1
		text = section.text
	size = Vector2(1016, 431 if pages > 1 else 497)
	finger = -1
	get_v_scroll_bar().value = 0


func action(key: String) -> void:
	if key.begins_with("license_tab"):
		tab = key.trim_prefix("license_tab").to_int()
		page = 0
	elif key == "license_next" and page + 1 < pages:
		page += 1
	elif key == "license_prev" and page > 0:
		page -= 1
	else:
		return
	_show_page()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# Touch-to-mouse emulation is off to avoid duplicate taps during play.
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and get_global_rect().has_point(event.position):
			finger = event.index
		elif event.index == finger:
			finger = -1
	elif event is InputEventScreenDrag and event.index == finger:
		get_v_scroll_bar().value -= event.relative.y
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		var bar := get_v_scroll_bar()
		match event.keycode:
			KEY_UP: bar.value -= 40
			KEY_DOWN: bar.value += 40
			KEY_PAGEUP: bar.value -= size.y - 40
			KEY_PAGEDOWN: bar.value += size.y - 40
			KEY_HOME: bar.value = 0
			KEY_END: bar.value = bar.max_value


func draw_panel(h) -> void:
	h.draw_rect(Rect2(0,0,1280,800), Color("263b69",.23))
	h.pill(Rect2(72,28,1136,737), Color("f4faff"),42,9,h.WHITE,5)
	h.icon("back", Vector2(139,88))
	h.label("오픈소스 라이선스",Vector2(640,85),38)
	for i in sections.size():
		h.button("license_tab%d" % i, sections[i].title,Vector2(247 + i*262,164),245,tab == i,60)
	h.pill(Rect2(106,215,1068,size.y+36),h.WHITE,24)
	if pages > 1:
		if page > 0:
			h.button("license_prev","이전",Vector2(438,719),144,false,53)
		h.label("%d / %d" % [page+1,pages],Vector2(640,717),23)
		if page + 1 < pages:
			h.button("license_next","다음",Vector2(842,719),144,false,53)
