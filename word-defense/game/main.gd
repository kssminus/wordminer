extends Control
## Quiz answers resupply automatic weapons and grow the player's study level.
## Movement, projectiles and audio keep independent clocks while reading.

const StageStore = preload("res://game/stage_save.gd")
const StageCatalog = preload("res://game/stage_catalog.gd")
const WordbookStore = preload("res://game/wordbooks.gd")
const WordbookMenu = preload("res://game/wordbook_menu.gd")
const MENU_ART := preload("res://assets/arena/twilight-valley.jpg")

const INK := Color("#ecf3ff")
const MUTED := Color("#9eafc8")
const SURFACE := Color("#172237")
const EDGE := Color("#344967")
const GOLD := Color("#ffbf73")
const MUSIC_VOLUME := -20.0
const MUSIC_DUCKED := -35.0
const MUSIC_FADE_TIME := 0.48
const MUSIC_SILENT := -80.0
const HINT := Color("#a9d9fa")
const GOOD := Color("#74e9b1")
const BAD := Color("#ff9b99")
const DISABLED_INK := Color("#67788e")
const WRONG_FEEDBACK_SECONDS := 1.55
const DOCK_HEIGHT := 207.0
const WEAPONS: Array[String] = ["bow", "sling", "crossbow", "trap"]
const AUTOMATIC_WEAPONS: Array[String] = ["bow", "sling", "crossbow"]
const UPGRADE_BRANCHES: Array[String] = ["range", "rate", "power", "projectiles", "capacity"]
const QUIZ_MODES := {"bow": "reverse", "sling": "meaning", "crossbow": "tone"}
const ANSWER_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
const WEAPON_NAMES := {"bow": "활", "sling": "새총", "crossbow": "쇠뇌", "trap": "감속 덫"}
const BRANCH_NAMES := {"power": "공격력", "range": "사거리", "rate": "발사 속도", "projectiles": "발사 수", "capacity": "최대 탄약"}

var battle: DefenseBattle
var bank: DefenseQuizBank
var field: DefenseBattleView
@export var stage_save_path := "user://stage-progress-v1.json"
@export var wordbooks_path := "user://wordbooks-v1.json"
const CENTER_TRACK := 0
var quiz: Dictionary = {}
var quiz_weapon: String = ""
var effects_on := true
var music_on := true
var motion_reduced := false

var _phase_seen := ""
var _status := ""
var _menu_page := "home"
var _menu_notice := ""
var _checkpoint_notice := ""
var _stage_store: DefenseStageSave
var _wordbooks: DefenseWordbooks
var _saved_progress: Dictionary = {}
var _active_source: Dictionary = {}
var _answer_locked := false
var _audio_blocks_choices := false
var _transition: String = ""
var _transition_left := 0.0
var _shop_choice: String = "bow"
var _shop_status: String = ""
var _upgrade_open := false
var _required_upgrade := false
var _resume_listening := false
var _boss_clear_delay := 0.0
var _last_wall_repair := 0
var _unlocked_preview: Array[Dictionary] = []

var _hud_wave: Label
var _hud_wall: Label
var _hud_coins: Label
var _hud_kills: Label
var _hud_study: Label
var _study_bar: ProgressBar
var _upgrade_button: Button
var _barricade_panel: PanelContainer
var _barricade_info: Label
var _barricade_button: Button
var _weapons: Array[Button] = []
var _ammo_bars: Array[ProgressBar] = []
var _ammo_empty_states: Dictionary = {}
var _answer_buttons: Array[Button] = []
var _answer_grid: GridContainer
var _dock_frame: PanelContainer
var _dock_idle: VBoxContainer
var _dock_quiz: VBoxContainer
var _idle_title: Label
var _idle_status: Label
var _quiz_step: Label
var _quiz_supply: Label
var _quiz_prompt: Label
var _quiz_context: Label
var _quiz_feedback: Label
var _quiz_replay: Button
var _quiz_cancel: Button
var _menu_screen: Control
var _game_screen: Control
var _menu_overlay: CenterContainer
var _combat_overlay: CenterContainer
var _overlay: CenterContainer
var _overlay_body: VBoxContainer
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _boss_music: AudioStreamPlayer
var _boss_music_active := false
var _boss_music_mix := 0.0
var _music_base_level := MUSIC_VOLUME
var _voice_playing := false
var _voice_is_answer := false
var _headless_voice_timer: Timer
var _effects_button: Button
var _music_button: Button
var _motion_button: Button


func _ready() -> void:
	_fit_mac_window()
	if not stage_save_path.is_empty():
		_stage_store = StageStore.new(stage_save_path)
		_saved_progress = _stage_store.load_progress()
	_wordbooks = WordbookStore.new(wordbooks_path)
	_build_ui()
	_reset_run()


func _fit_mac_window() -> void:
	if DisplayServer.get_name() != "macOS" or Engine.is_editor_hint():
		return
	var window := get_window()
	var default_size := Vector2i(
		int(ProjectSettings.get_setting("display/window/size/window_width_override")),
		int(ProjectSettings.get_setting("display/window/size/window_height_override"))
	)
	# Keep an explicit launch resolution, an embedded viewport or fullscreen as given.
	if window == null or window != get_tree().root or window.mode != Window.MODE_WINDOWED or window.size != default_size:
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var dpi_scale := DisplayServer.screen_get_scale(screen)
	if usable.size.x <= 0 or usable.size.y <= 0 or dpi_scale <= 0.0:
		return
	# Window sizes and screen bounds are backing pixels on Retina. Size from
	# the logical design dimensions, then clamp to the actual screen work area.
	var decoration_size := DisplayServer.window_get_size_with_decorations() - window.size
	var decoration_offset := window.position - DisplayServer.window_get_position_with_decorations()
	var available := Vector2(usable.size) * 0.86 - Vector2(decoration_size)
	var fit := minf(dpi_scale, minf(available.x / default_size.x, available.y / default_size.y))
	if fit <= 0.0:
		return
	window.size = Vector2i(Vector2(default_size) * fit)
	window.position = usable.position + (usable.size - window.size - decoration_size) / 2 + decoration_offset


func _style(color: Color, border: Color, radius := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_corner_radius_all(radius)
	box.set_border_width_all(1)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _button(text: String, action: Callable, kind := "normal") -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size = Vector2(0, 45)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.add_theme_font_size_override("font_size", 19)
	var emphasis := kind == "strong"
	control.add_theme_stylebox_override("normal",
		_style(Color("#5e3b2e") if emphasis else Color("#1b2b46"), GOLD if emphasis else EDGE))
	control.add_theme_stylebox_override("hover",
		_style(Color("#76503b") if emphasis else Color("#253b59"), GOLD if emphasis else HINT))
	control.add_theme_stylebox_override("pressed", _style(Color("#374c65"), GOLD))
	control.add_theme_stylebox_override("disabled", _style(Color("#131d2e"), Color("#25344b")))
	var focus := _style(Color(0, 0, 0, 0), GOLD)
	focus.set_border_width_all(2)
	control.add_theme_stylebox_override("focus", focus)
	control.add_theme_color_override("font_color", INK)
	control.add_theme_color_override("font_disabled_color", DISABLED_INK)
	control.pressed.connect(action)
	return control


func _label(value: String, size_px: int, tint := INK) -> Label:
	var line := Label.new()
	line.text = value
	line.add_theme_font_size_override("font_size", size_px)
	line.add_theme_color_override("font_color", tint)
	return line


func _meter(fill: Color, height: float) -> ProgressBar:
	var track := ProgressBar.new()
	track.show_percentage = false
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.custom_minimum_size.y = height
	track.add_theme_stylebox_override("background", _meter_style(Color("#101827")))
	track.add_theme_stylebox_override("fill", _meter_style(fill))
	return track


func _meter_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style


func _panel(color := SURFACE, border := EDGE, radius := 14) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _style(color, border, radius))
	return frame


func _hbox(gap := 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	return row


func _vbox(gap := 6) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	return column


func _make_screen(screen_name: String) -> Control:
	var screen := Control.new()
	screen.name = screen_name
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return screen


func _make_screen_overlay(screen: Control) -> CenterContainer:
	var overlay := CenterContainer.new()
	overlay.name = "Overlay"
	screen.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return overlay


func _build_menu_screen() -> void:
	_menu_screen = _make_screen("MenuScreen")
	var panorama := TextureRect.new()
	panorama.texture = MENU_ART
	panorama.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panorama.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	panorama.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_screen.add_child(panorama)
	panorama.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tone := Gradient.new()
	tone.set_color(0, Color("#142239", 0.16))
	tone.set_color(1, Color("#090f1d", 0.86))
	var tint := GradientTexture2D.new()
	tint.gradient = tone
	tint.fill_from = Vector2.ZERO
	tint.fill_to = Vector2(0.0, 1.0)
	var veil := TextureRect.new()
	veil.texture = tint
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_screen.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_overlay = _make_screen_overlay(_menu_screen)


func _build_ui() -> void:
	theme = Theme.new()
	theme.default_font = load("res://assets/fonts/NotoSansKR.ttf") as Font
	theme.default_font_size = 20

	var background := ColorRect.new()
	background.color = Color("#0d1423")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_build_menu_screen()
	_game_screen = _make_screen("GameScreen")

	var margins := MarginContainer.new()
	for side in ["left", "right"]:
		margins.add_theme_constant_override("margin_" + side, 18)
	for side in ["top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 12)
	_game_screen.add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := _vbox(8)
	margins.add_child(layout)

	var hud_frame := _panel()
	layout.add_child(hud_frame)
	var hud := _hbox(10)
	hud_frame.add_child(hud)
	var brand := _vbox(0)
	brand.add_child(_label("WORD DEFENSE", 13, GOLD))
	brand.add_child(_label("단어 성벽", 23))
	brand.custom_minimum_size.x = 124
	hud.add_child(brand)
	_hud_wave = _label("", 20, HINT)
	_hud_wave.add_theme_font_size_override("font_size", 16)
	_hud_wall = _label("", 20, GOOD)
	_hud_coins = _label("", 20, GOLD)
	_hud_kills = _label("", 19, MUTED)
	for value_label in [_hud_wave, _hud_wall, _hud_coins, _hud_kills]:
		value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hud.add_child(value_label)
	var study := _vbox(4)
	study.custom_minimum_size.x = 155
	study.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_study = _label("", 16, GOOD)
	_study_bar = _meter(GOOD, 6.0)
	study.add_child(_hud_study)
	study.add_child(_study_bar)
	hud.add_child(study)
	_upgrade_button = _button("무기 능력치", _open_upgrade, "strong")
	_upgrade_button.custom_minimum_size.x = 116
	_upgrade_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_upgrade_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_upgrade_button.add_theme_font_size_override("font_size", 16)
	hud.add_child(_upgrade_button)
	_effects_button = _button("효과음 ON", _toggle_effects)
	_music_button = _button("배경음 ON", _toggle_music)
	_motion_button = _button("흔들림 ON", _toggle_motion)
	for setting in [_effects_button, _music_button, _motion_button]:
		setting.size_flags_horizontal = Control.SIZE_SHRINK_END
		setting.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		setting.custom_minimum_size.x = 96
		setting.add_theme_font_size_override("font_size", 15)
		hud.add_child(setting)

	var field_frame := PanelContainer.new()
	field_frame.clip_contents = true
	field_frame.add_theme_stylebox_override("panel", _style(Color("#131d30"), EDGE))
	field_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field_frame.custom_minimum_size.y = 300
	layout.add_child(field_frame)
	field = DefenseBattleView.new()
	field_frame.add_child(field)
	_barricade_panel = _panel(Color("#162338", 0.90), EDGE, 10)
	_barricade_panel.position = Vector2(12, 12)
	_barricade_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(_barricade_panel)
	var barricade_row := _hbox(9)
	barricade_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barricade_panel.add_child(barricade_row)
	_barricade_info = _label("", 17, HINT)
	_barricade_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_barricade_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	barricade_row.add_child(_barricade_info)
	_barricade_button = _button("수리", _repair_barricade, "strong")
	_barricade_button.custom_minimum_size.y = 43
	_barricade_button.add_theme_font_size_override("font_size", 15)
	_barricade_button.tooltip_text = "코인을 사용해 바리케이드를 완전히 복구합니다."
	barricade_row.add_child(_barricade_button)

	var controls := _hbox(7)
	layout.add_child(controls)
	for id in WEAPONS:
		var weapon_control := _button("", _weapon_pressed.bind(id), "strong" if id == "crossbow" else "normal")
		weapon_control.custom_minimum_size.y = 76
		weapon_control.icon = load("res://assets/icons/%s.svg" % id) as Texture2D
		weapon_control.add_theme_constant_override("icon_max_width", 31)
		controls.add_child(weapon_control)
		_weapons.append(weapon_control)
		var bar := _meter(GOLD if id == "crossbow" else HINT, 5.0)
		weapon_control.add_child(bar)
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_left = 14
		bar.offset_right = -14
		bar.offset_top = -11
		bar.offset_bottom = -6
		_ammo_bars.append(bar)

	_dock_frame = _panel(Color("#131d30"), EDGE)
	_dock_frame.custom_minimum_size.y = DOCK_HEIGHT
	layout.add_child(_dock_frame)
	# The panel only measures this neutral wrapper, never the currently shown content.
	var dock_contents := Control.new()
	_dock_frame.add_child(dock_contents)
	_dock_idle = _vbox(8)
	_dock_idle.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_contents.add_child(_dock_idle)
	_dock_idle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_idle_title = _label("무기를 선택하세요", 24, GOLD)
	_idle_status = _label("", 18, MUTED)
	_idle_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_idle.add_child(_idle_title)
	_dock_idle.add_child(_idle_status)

	_dock_quiz = _vbox(2)
	dock_contents.add_child(_dock_quiz)
	_dock_quiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var quiz_head := _hbox(6)
	_dock_quiz.add_child(quiz_head)
	_quiz_step = _label("", 17, GOLD)
	quiz_head.add_child(_quiz_step)
	_quiz_supply = _label("", 17, GOOD)
	quiz_head.add_child(_quiz_supply)
	_quiz_feedback = _label("", 16, HINT)
	_quiz_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quiz_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quiz_head.add_child(_quiz_feedback)
	_quiz_replay = _button("다시 듣기", _replay_question)
	_quiz_cancel = _button("닫기", _close_quiz)
	for quiz_control in [_quiz_replay, _quiz_cancel]:
		quiz_control.custom_minimum_size = Vector2(94, 32)
		quiz_control.add_theme_font_size_override("font_size", 15)
		quiz_control.size_flags_horizontal = Control.SIZE_SHRINK_END
		quiz_head.add_child(quiz_control)
	_quiz_prompt = _label("", 21)
	_quiz_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_quiz.add_child(_quiz_prompt)
	_quiz_context = _label("", 15, MUTED)
	_quiz_context.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_quiz.add_child(_quiz_context)
	_answer_grid = GridContainer.new()
	_answer_grid.columns = 2
	_answer_grid.add_theme_constant_override("h_separation", 6)
	_answer_grid.add_theme_constant_override("v_separation", 5)
	_dock_quiz.add_child(_answer_grid)
	for i in 6:
		var answer_button := _button("", _answer_pressed.bind(i))
		answer_button.custom_minimum_size.y = 39
		answer_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		answer_button.add_theme_font_size_override("font_size", 17)
		_answer_grid.add_child(answer_button)
		_answer_buttons.append(answer_button)

	_combat_overlay = _make_screen_overlay(_game_screen)
	_overlay = _menu_overlay
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	_voice.finished.connect(_voice_finished)
	_music = _make_music_player("DreadWatch", "res://assets/music/dread-watch.ogg", MUSIC_VOLUME)
	_boss_music = _make_music_player("BossSiege", "res://assets/music/boss-siege.ogg", MUSIC_SILENT)
	if _music.stream != null and DisplayServer.get_name() != "headless":
		_music.play()
	if DisplayServer.get_name() == "headless":
		# The dummy audio driver has no reliable playback lifecycle. Preserve the
		# same listening gate while testing without opening the audio device.
		_headless_voice_timer = Timer.new()
		_headless_voice_timer.one_shot = true
		add_child(_headless_voice_timer)
		_headless_voice_timer.timeout.connect(_voice_finished)


func _make_music_player(player_name: String, path: String, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.volume_db = volume
	add_child(player)
	var track := load(path) as AudioStreamOggVorbis
	if track != null:
		track.loop = true
		player.stream = track
	return player


func _reset_run() -> void:
	_activate_run(DefenseBattle.new(), DefenseQuizBank.new(), {"id": "default", "name": "기본 단어장", "entries": []})


func _activate_run(new_battle: DefenseBattle, new_bank: DefenseQuizBank, source: Dictionary) -> void:
	battle = new_battle
	bank = new_bank
	_active_source = source.duplicate(true)
	_menu_page = "home"
	_menu_notice = ""
	_checkpoint_notice = ""
	_upgrade_open = false
	_required_upgrade = false
	_resume_listening = false
	_boss_clear_delay = 0.0
	_last_wall_repair = 0
	field.reset_feedback()
	_unlocked_preview.clear()
	_shop_choice = "bow"
	_shop_status = ""
	_phase_seen = ""
	_status = "무기는 자동으로 발사해요. 탄약이 줄면 무기를 눌러 보급하세요."
	_close_quiz()
	_apply_stage_focus()
	_refresh()


func _apply_stage_focus() -> void:
	bank.set_stage_focus(StageCatalog.get_stage(battle.stage_number())["words"])


func _make_bank_for(source: Dictionary) -> DefenseQuizBank:
	var new_bank := DefenseQuizBank.new()
	var rows: Array = source.get("entries", [])
	if not rows.is_empty() and not new_bank.set_custom_words(rows):
		return null
	return new_bank


func _start_with_wordbook(book: Dictionary) -> void:
	if battle.phase != "ready":
		return
	var new_bank := _make_bank_for(book)
	if new_bank == null or book.get("entries", []).is_empty():
		_menu_notice = "사용할 수 있는 단어와 뜻이 각각 4개 이상 있어야 합니다."
		_open_menu_page("home")
		return
	_activate_run(DefenseBattle.new(), new_bank, book)
	_begin_wave()


func _continue_saved_game() -> void:
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	if _stage_store == null or checkpoint.get("phase", "") not in ["intermission", "stage_clear"]:
		return
	var source: Dictionary = checkpoint["source"]
	var new_battle := DefenseBattle.new()
	var new_bank := _make_bank_for(source)
	if new_bank == null or not _stage_store.restore(checkpoint, new_battle, new_bank):
		_menu_notice = "저장된 진행 상황을 불러올 수 없습니다."
		_refresh_overlay()
		return
	_activate_run(new_battle, new_bank, source)
	_checkpoint_notice = "저장한 진행 상황을 불러왔어요."
	_refresh_overlay()


func _save_checkpoint() -> void:
	if _stage_store == null:
		return
	if _stage_store.save_checkpoint(battle, bank, _active_source):
		_saved_progress = _stage_store.load_progress()
		_checkpoint_notice = "진행 상황을 저장했어요."
	else:
		_checkpoint_notice = "진행 상황을 저장하지 못했어요."


func _process(delta: float) -> void:
	if battle == null:
		return
	_update_music_mix(delta)
	if _upgrade_open:
		_refresh()
		return
	var reading := not quiz.is_empty()
	var step_time := minf(delta, 0.08)
	if _boss_clear_delay > 0.0:
		_boss_clear_delay = maxf(0.0, _boss_clear_delay - step_time)
		if _boss_clear_delay <= 0.0:
			_refresh_overlay()
	battle.step(step_time * (0.40 if reading else 1.0), step_time)
	_deliver_events()
	_transition_left = maxf(0.0, _transition_left - step_time)
	if not _transition.is_empty() and _transition_left <= 0.0 and not _voice_is_answer:
		var next := _transition
		_transition = ""
		if battle.phase == "wave" and (next == "continue" or
				(next == "resupply" and battle.reload_preview(quiz_weapon) > 0)):
			_show_question()
		else:
			_close_quiz()
	_refresh()


func _refresh() -> void:
	var in_menu := battle.phase == "ready"
	_menu_screen.visible = in_menu
	_game_screen.visible = not in_menu
	_overlay = _menu_overlay if in_menu else _combat_overlay
	_hud_wave.text = "스테이지 %d\n웨이브 %d/%d" % [battle.stage_number(), battle.stage_wave(), battle.stage_limit()]
	_hud_wall.text = "성벽 %d / %d" % [battle.wall_hp, battle.max_wall_hp]
	_hud_coins.text = "코인 %d" % battle.coins
	_hud_kills.text = "남은 적 %d" % battle.remaining_enemies() if battle.phase == "wave" else "격퇴 %d" % battle.kills
	_hud_study.text = "학습 Lv.%d  ·  %d/%d XP" % [battle.study_level, battle.xp, battle.xp_needed()]
	_study_bar.max_value = maxi(1, battle.xp_needed())
	_study_bar.value = battle.xp
	_upgrade_button.text = "강화 %d점" % battle.upgrade_points if battle.upgrade_points > 0 else "무기 능력치"
	_upgrade_button.disabled = battle.phase != "wave" or _answer_locked or _upgrade_open
	field.set_state(battle.enemies, CENTER_TRACK, battle.traps, battle.wall_hp, battle.max_wall_hp,
		battle.barricade_hp, DefenseBattle.BARRICADE_MAX_HP)
	field.set_emplacements(battle.weapons)
	_refresh_barricade()

	for i in WEAPONS.size():
		_refresh_weapon(i)
	_idle_status.text = _status
	_set_quiz_dock(not quiz.is_empty())
	if not quiz.is_empty() and not _answer_locked:
		_refresh_supply_preview()

	if battle.phase != _phase_seen:
		_phase_seen = battle.phase
		if battle.phase != "wave":
			_upgrade_open = false
			_required_upgrade = false
			_resume_listening = false
			_close_quiz(true)
			if _boss_clear_delay <= 0.0:
				_refresh_overlay()
		else:
			_overlay.hide()


func _refresh_weapon(index: int) -> void:
	var id := WEAPONS[index]
	var gear: Dictionary = battle.weapons[id]
	var level := int(gear["level"])
	var caption := "상점에서 도입"
	var ammo_out := false
	var bar := _ammo_bars[index]
	bar.visible = id != "trap" and level > 0
	if id == "trap" and level > 0:
		var left := DefenseBattle.MAX_TRAPS_PER_WAVE - int(battle.trap_uses.get(CENTER_TRACK, 0))
		caption = "설치됨  ·  남은 %d개" % left if battle.traps.has(CENTER_TRACK) else "남은 덫 %d개" % left
	elif level > 0:
		var ammo := int(gear["ammo"])
		var capacity := int(gear["ammo_capacity"])
		ammo_out = ammo <= 0
		bar.max_value = maxi(1, capacity)
		bar.value = ammo
		caption = "탄약 %d / %d" % [ammo, capacity]
		if ammo_out:
			caption += "  ·  보급 필요"
	var control := _weapons[index]
	control.text = ("%s  ·  Lv.%d" % [WEAPON_NAMES[id], level] if level > 0 else WEAPON_NAMES[id]) + "\n" + caption
	if id in AUTOMATIC_WEAPONS:
		var amount := int(DefenseBattle.WEAPON_SPECS[id]["reload"])
		var details := "사거리 %d%%  ·  공격력 %.2f" % [
			roundi(100.0 * battle.weapon_reach(id) / DefenseBattle.SPAWN_REACH), battle.weapon_damage(id)]
		control.tooltip_text = "%s\n정답 한 개로 최대 %d발 보급" % [details, amount]
	elif id == "trap":
		control.tooltip_text = "문제 없이 설치하며, 웨이브가 시작할 때 덫 2개가 보충됩니다."
	control.disabled = battle.phase != "wave" or level == 0 or _answer_locked or _upgrade_open
	if ammo_out == bool(_ammo_empty_states.get(id, false)):
		return
	_ammo_empty_states[id] = ammo_out
	var emphasis := id == "crossbow"
	control.add_theme_color_override("font_color", BAD if ammo_out else INK)
	control.add_theme_stylebox_override("normal", _style(
		Color("#4b262b") if ammo_out else (Color("#5e3b2e") if emphasis else Color("#1b2b46")),
		BAD if ammo_out else (GOLD if emphasis else EDGE)))
	bar.add_theme_stylebox_override("background", _meter_style(Color("#a45a60") if ammo_out else Color("#101827")))


func _set_quiz_dock(active: bool) -> void:
	if _dock_frame == null:
		return
	_dock_idle.visible = not active
	_dock_quiz.visible = active


func _refresh_supply_preview() -> void:
	var rounds := battle.reload_preview(quiz_weapon)
	_quiz_supply.text = "·  정답 시 +%d발" % rounds


func _weapon_pressed(weapon: String) -> void:
	if battle.phase != "wave" or _answer_locked or _upgrade_open or int(battle.weapons[weapon]["level"]) == 0:
		return
	if weapon == "trap":
		_close_quiz()
		if battle.strike("trap", CENTER_TRACK):
			_status = "진입로에 덫을 설치했어요."
			_deliver_events()
		elif battle.traps.has(CENTER_TRACK):
			_status = "설치한 덫이 아직 남아 있어요."
		else:
			_status = "이번 웨이브의 덫을 모두 썼어요. 다음 웨이브에 2개 보충됩니다."
		return
	if weapon == quiz_weapon and not quiz.is_empty():
		return
	var gear: Dictionary = battle.weapons[weapon]
	if int(gear["ammo"]) >= int(gear["ammo_capacity"]):
		_close_quiz()
		_status = "%s의 탄약이 가득 찼어요. 발사 후에 보급할 수 있습니다." % WEAPON_NAMES[weapon]
		return
	quiz_weapon = weapon
	_show_question()


func _quiz_header() -> void:
	_quiz_step.text = "%s 보급  ·  %s" % [WEAPON_NAMES[quiz_weapon], quiz["mode_name"]]


func _show_question() -> void:
	_stop_voice()
	_answer_locked = false
	_quiz_feedback.text = ""
	var mode: String = QUIZ_MODES[quiz_weapon]
	quiz = bank.make_question(mode)
	if quiz.is_empty():
		_status = "출제할 단어를 찾지 못했어요."
		_close_quiz()
		return
	_quiz_header()
	_quiz_prompt.text = str(quiz["prompt"])
	_quiz_context.text = str(quiz.get("context", ""))
	_quiz_context.visible = not _quiz_context.text.is_empty()
	_quiz_replay.visible = not str(quiz.get("audio", "")).is_empty()
	_quiz_cancel.disabled = false
	_answer_grid.columns = 3 if quiz["options"].size() > 4 else 2
	for i in _answer_buttons.size():
		var item := _answer_buttons[i]
		var options: Array = quiz["options"]
		item.visible = i < options.size()
		if item.visible:
			item.text = "%s   %s" % [String.chr(65 + i), str(options[i])]
			item.tooltip_text = str(options[i])
		item.add_theme_stylebox_override("disabled", _style(Color("#131d2e"), Color("#25344b")))
		item.add_theme_color_override("font_disabled_color", DISABLED_INK)
		item.disabled = false
	if _quiz_replay.visible:
		_replay_question()
	_refresh()


func _answer_pressed(index: int) -> void:
	if quiz.is_empty() or _answer_locked or _audio_blocks_choices or _upgrade_open or battle.phase != "wave":
		return
	var options: Array = quiz["options"]
	if index < 0 or index >= options.size():
		return
	_answer_locked = true
	var correct := index == int(quiz["answer_index"])
	var spoken := bank.voice_for_choice(quiz, index)
	bank.record(quiz, correct)
	_stop_voice()
	for item in _answer_buttons:
		item.disabled = true
	if not correct:
		field.play_interface_feedback(false)
		_quiz_feedback.add_theme_color_override("font_color", BAD)
		_quiz_feedback.text = "오답  ·  정답은 %s" % quiz["hint"]
		var rejected := _answer_buttons[index]
		rejected.text += "  ·  오답"
		rejected.add_theme_stylebox_override("disabled", _style(Color("#532b32"), BAD))
		rejected.add_theme_color_override("font_disabled_color", BAD)
		var accepted := _answer_buttons[int(quiz["answer_index"])]
		accepted.text += "  ·  정답"
		accepted.add_theme_stylebox_override("disabled", _style(Color("#26463a"), GOOD))
		accepted.add_theme_color_override("font_disabled_color", GOOD)
		_schedule("continue", WRONG_FEEDBACK_SECONDS)
		_play_voice(spoken, true)
		return

	var last_level := battle.study_level
	var study_gain := _credit_study_answer()
	_quiz_feedback.add_theme_color_override("font_color", GOOD)
	var rounds := battle.reload_weapon(quiz_weapon)
	field.play_interface_feedback()
	_quiz_feedback.text = "탄약 +%d발  ·  %s" % [rounds, study_gain]
	_status = "%s 보급 완료  ·  %s" % [WEAPON_NAMES[quiz_weapon], _quiz_feedback.text]
	_schedule("resupply", 0.32)
	_finish_correct_answer(last_level)
	_play_voice(spoken, true)


func _finish_correct_answer(previous_level: int) -> void:
	_deliver_events()
	if battle.study_level > previous_level:
		_open_upgrade_panel(true)
	_refresh()


func _credit_study_answer() -> String:
	if not battle.award_study_xp(1):
		return "+1 XP"
	var opened := bank.unlock_more(1)
	_unlocked_preview.append_array(opened)
	if opened.is_empty():
		return "학습 Lv.%d  ·  강화 +1점" % battle.study_level
	return "Lv.%d  ·  새 단어 %s  ·  강화 +1점" % [battle.study_level, opened[0]["word"]]


func _schedule(action: String, duration: float) -> void:
	_transition = action
	_transition_left = duration


func _close_quiz(keep_answer_voice := false) -> void:
	if _required_upgrade:
		return
	quiz = {}
	quiz_weapon = ""
	_answer_locked = false
	_transition = ""
	_transition_left = 0.0
	if not keep_answer_voice or not _voice_is_answer:
		_stop_voice()
	_set_quiz_dock(false)


func _replay_question() -> void:
	if quiz.is_empty() or _answer_locked:
		return
	if _play_voice(str(quiz["audio"])):
		_audio_blocks_choices = true
		for item in _answer_buttons:
			item.disabled = true
	else:
		_quiz_context.text = "음성을 불러오지 못했어요. 다시 듣기를 눌러 주세요."
		_quiz_context.show()
		_audio_blocks_choices = true
		for item in _answer_buttons:
			item.disabled = true


func _play_voice(path: String, is_answer := false) -> bool:
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var audio := load(path) as AudioStream
	if audio == null:
		return false
	_voice.stream = audio
	_voice_playing = true
	_voice_is_answer = is_answer
	field.set_voice_active(true)
	if _headless_voice_timer != null:
		_headless_voice_timer.start(maxf(0.05, audio.get_length()))
	else:
		_voice.play()
	return true


func _voice_finished() -> void:
	if _headless_voice_timer != null:
		_headless_voice_timer.stop()
	_voice.stream = null
	_voice_playing = false
	_voice_is_answer = false
	field.set_voice_active(false)
	if _audio_blocks_choices:
		_audio_blocks_choices = false
		if not _answer_locked:
			for item in _answer_buttons:
				item.disabled = false


func _stop_voice() -> void:
	_audio_blocks_choices = false
	_voice_playing = false
	_voice_is_answer = false
	if _headless_voice_timer != null:
		_headless_voice_timer.stop()
	if _voice != null:
		_voice.stop()
		_voice.stream = null
	if field != null:
		field.set_voice_active(false)


func _deliver_events() -> void:
	for event in battle.drain_events():
		if event.get("type") == "wave_end":
			_last_wall_repair = int(event.get("repair", 0))
			_save_checkpoint()
			if DefenseBattle.is_boss_wave(battle.wave):
				# Keep the board visible until the last boss has finished collapsing.
				_boss_clear_delay = 0.86
		elif event.get("type") == "spawn" and event.get("kind") == "boss":
			_status = "보스 좀비가 나타났어요!"
		elif event.get("type") == "barricade_broken":
			_status = "바리케이드가 부서졌어요. %d코인으로 수리할 수 있어요." % DefenseBattle.BARRICADE_REPAIR_COST
		field.consume_event(event)


func _refresh_barricade() -> void:
	var cost := battle.barricade_repair_cost()
	var broken := battle.barricade_hp <= 0
	var label := "바리케이드 %d/%d%s" % [battle.barricade_hp, DefenseBattle.BARRICADE_MAX_HP,
		" · 파괴됨" if broken else ""]
	var show_repair := cost > 0 and battle.phase == "wave"
	var price := "수리 %d코인" % cost
	if label != _barricade_info.text or show_repair != _barricade_button.visible or price != _barricade_button.text:
		_barricade_info.text = label
		_barricade_info.add_theme_color_override("font_color", BAD if broken else GOLD if cost > 0 else HINT)
		_barricade_button.text = price
		_barricade_button.visible = show_repair
		_barricade_panel.call_deferred("reset_size")
	_barricade_button.disabled = _upgrade_open or not show_repair or battle.coins < cost


func _repair_barricade() -> void:
	if _upgrade_open or _boss_clear_delay > 0.0:
		return
	var cost := battle.barricade_repair_cost()
	if not battle.repair_barricade():
		return
	_status = "바리케이드를 수리했어요.  ·  %d코인 사용" % cost
	_deliver_events()
	if battle.phase in ["intermission", "stage_clear"]:
		_save_checkpoint()
		_shop_status = _status
		_refresh_overlay()
	_refresh()


func _begin_wave() -> void:
	if _required_upgrade or _boss_clear_delay > 0.0 or _menu_page != "home":
		return
	var started := battle.begin_next_stage() if battle.phase == "stage_clear" else battle.begin_next_wave()
	if started:
		_apply_stage_focus()
		_unlocked_preview.clear()
		_last_wall_repair = 0
		_status = "사거리 안의 좀비를 자동 공격해요. 무기를 눌러 탄약을 보급하세요."
		_overlay.hide()
		_refresh()


func _open_upgrade() -> void:
	if battle.phase != "wave" or _answer_locked or _upgrade_open:
		return
	_open_upgrade_panel(false)
	_refresh()


func _open_upgrade_panel(required: bool) -> void:
	_upgrade_open = true
	_required_upgrade = required
	_shop_status = ""
	if int(battle.weapons[_shop_choice]["level"]) == 0:
		_shop_choice = "bow"
	_resume_listening = _audio_blocks_choices
	_stop_voice()
	_audio_blocks_choices = _resume_listening
	_refresh_overlay()


func _close_upgrade() -> void:
	if not _upgrade_open or _required_upgrade:
		return
	_upgrade_open = false
	_overlay.hide()
	if not _voice_is_answer:
		_stop_voice()
	if _resume_listening and not quiz.is_empty():
		_replay_question()
	_resume_listening = false
	_refresh()


func _open_menu_page(page: String) -> void:
	if battle.phase != "ready" or page not in ["home", "options", "stages", "wordbooks"]:
		return
	_menu_page = page
	_refresh_overlay()


func _checkpoint_line(checkpoint: Dictionary) -> String:
	if checkpoint.get("phase", "") == "stage_clear":
		return "이어서 하기  ·  스테이지 %d 클리어" % int(checkpoint["stage"])
	return "이어서 하기  ·  스테이지 %d  ·  웨이브 %d/%d" % [
		int(checkpoint["stage"]), int(checkpoint["stage_wave"]), int(checkpoint["wave_count"])]


func _show_home_menu() -> void:
	_overlay_body.add_child(_label("단어 성벽", 44))
	_overlay_body.add_child(_label("베트남어  ·  10스테이지  ·  %d웨이브" % DefenseBattle.MAX_WAVES, 19, HINT))
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	if checkpoint.get("phase", "") in ["intermission", "stage_clear"]:
		var resume := _button(_checkpoint_line(checkpoint), _continue_saved_game, "strong")
		resume.name = "ContinueGame"
		_overlay_body.add_child(resume)
		var source: Dictionary = checkpoint.get("source", {})
		_overlay_body.add_child(_label("저장한 단어장  ·  %s" % source.get("name", "기본 단어장"), 16, MUTED))
	var start := _button("새 게임", _begin_wave, "strong" if not _overlay_body.has_node("ContinueGame") else "normal")
	start.name = "NewGame"
	start.custom_minimum_size.y = 54
	_overlay_body.add_child(start)
	var menu := _hbox(8)
	_overlay_body.add_child(menu)
	for link in [["내 단어장", "wordbooks", "WordbooksMenu"], ["스테이지 안내", "stages", "StagesMenu"], ["옵션", "options", "OptionsMenu"]]:
		var item := _button(link[0], _open_menu_page.bind(link[1]))
		item.name = link[2]
		menu.add_child(item)
	var record: Dictionary = _saved_progress.get("last_clear", {})
	if not record.is_empty():
		_overlay_body.add_child(_label("최근 클리어  ·  스테이지 %d  ·  %s" % [
			int(record["stage"]), record["source_name"]], 17, GOOD))
	if not _menu_notice.is_empty():
		_overlay_body.add_child(_label(_menu_notice, 17, BAD))


func _show_options_menu() -> void:
	_overlay_body.add_child(_label("옵션", 37))
	_overlay_body.add_child(_button("배경음  ·  %s" % ("켜짐" if music_on else "꺼짐"), _change_menu_option.bind(_toggle_music)))
	_overlay_body.add_child(_button("효과음  ·  %s" % ("켜짐" if effects_on else "꺼짐"), _change_menu_option.bind(_toggle_effects)))
	_overlay_body.add_child(_button("화면 흔들림  ·  %s" % ("줄임" if motion_reduced else "켜짐"), _change_menu_option.bind(_toggle_motion)))
	_overlay_body.add_child(_button("메인 메뉴", _open_menu_page.bind("home")))


func _change_menu_option(action: Callable) -> void:
	action.call()
	_refresh_overlay()


func _show_stage_menu() -> void:
	_overlay_body.add_child(_label("스테이지 안내", 37))
	_overlay_body.add_child(_label("주제 단어를 먼저 연습하고, 이전 단어도 함께 복습해요.", 17, HINT))
	var list := _vbox(4)
	_overlay_body.add_child(list)
	for index in DefenseBattle.STAGE_WAVES.size():
		var stage := StageCatalog.get_stage(index + 1)
		var line := _hbox(10)
		var number := _label("스테이지 %d" % (index + 1), 17, GOLD)
		number.custom_minimum_size.x = 107
		line.add_child(number)
		var theme_name := _label(stage["name"], 17)
		theme_name.custom_minimum_size.x = 164
		line.add_child(theme_name)
		var sample := _label(stage["sample"], 15, MUTED)
		sample.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(sample)
		line.add_child(_label("%d웨이브" % DefenseBattle.STAGE_WAVES[index], 17, HINT))
		list.add_child(line)
	_overlay_body.add_child(_button("메인 메뉴", _open_menu_page.bind("home")))


func _add_repair_action() -> void:
	var repair_cost := battle.barricade_repair_cost()
	if repair_cost <= 0:
		return
	var repair := _button("바리케이드 수리 %d코인" % repair_cost, _repair_barricade, "strong")
	repair.name = "RepairBarricade"
	repair.disabled = battle.coins < repair_cost
	_overlay_body.add_child(repair)


func _refresh_overlay() -> void:
	for child in _overlay.get_children():
		_overlay.remove_child(child)
		child.queue_free()
	_overlay.show()
	if battle.phase == "ready" and _menu_page == "wordbooks":
		var editor := WordbookMenu.new()
		editor.setup(_wordbooks)
		editor.back_requested.connect(_open_menu_page.bind("home"))
		editor.start_requested.connect(_start_with_wordbook)
		_overlay.add_child(editor)
		return
	var frame := _panel(Color("#162338"), GOLD, 20)
	frame.custom_minimum_size.x = 810 if _upgrade_open or battle.phase == "intermission" or _menu_page == "stages" else 675
	_overlay.add_child(frame)
	_overlay_body = _vbox(11)
	frame.add_child(_overlay_body)
	var kicker := _label("LEVEL UP  /  새 단어와 강화점" if _required_upgrade else "황혼의 성문  /  베트남어", 16, GOLD)
	_overlay_body.add_child(kicker)
	if battle.phase == "ready":
		match _menu_page:
			"options":
				_show_options_menu()
			"stages":
				_show_stage_menu()
			_:
				_show_home_menu()
		return
	if battle.phase in ["stage_clear", "won", "lost"]:
		var failed := battle.phase == "lost"
		var stage := StageCatalog.get_stage(battle.stage_number())
		_overlay_body.add_child(_label("성문이 무너졌어요" if failed else "스테이지 %d 클리어!" % battle.stage_number(),
			39, INK if failed else GOLD))
		_overlay_body.add_child(_label("%s  ·  웨이브 %d/%d  ·  누적 %d마리 격퇴" % [
			stage["name"], battle.stage_wave(), battle.stage_limit(), battle.kills], 19, MUTED))
		if battle.phase == "won":
			_overlay_body.add_child(_label("10스테이지를 모두 방어했어요!", 20, GOOD))
		if not failed and not _checkpoint_notice.is_empty():
			_overlay_body.add_child(_label(_checkpoint_notice, 17, HINT))
		if battle.phase == "stage_clear":
			_add_repair_action()
			_overlay_body.add_child(_button("다음 스테이지 시작", _begin_wave, "strong"))
		elif failed and _saved_progress.get("checkpoint", {}).get("phase", "") in ["intermission", "stage_clear"]:
			_overlay_body.add_child(_button("마지막 저장 지점부터 다시", _continue_saved_game, "strong"))
		_overlay_body.add_child(_button("메인 메뉴", _reset_run))
		return

	var between_waves := battle.phase == "intermission"
	if not between_waves and not _upgrade_open:
		_overlay.hide()
		return
	var heading := "무기 능력치  ·  일시 정지"
	if _required_upgrade:
		heading = "학습 Lv.%d 달성!" % battle.study_level
	elif between_waves:
		heading = "웨이브 %d 방어 성공" % battle.stage_wave()
	_overlay_body.add_child(_label(heading, 35, GOLD if _required_upgrade else INK))
	if between_waves and _last_wall_repair > 0:
		_overlay_body.add_child(_label("성벽 +%d 회복 · %d / %d" % [_last_wall_repair, battle.wall_hp, battle.max_wall_hp], 17, GOOD))
	if between_waves and not _checkpoint_notice.is_empty():
		_overlay_body.add_child(_label(_checkpoint_notice, 17, HINT))
	if _required_upgrade:
		_overlay_body.add_child(_label("전투를 계속하려면 무기 하나와 강화할 능력치 하나를 선택하세요.", 19, HINT))
	else:
		_overlay_body.add_child(_label("보유 %d 코인  ·  남은 강화 %d점" % [battle.coins, battle.upgrade_points], 19, GOLD))
		_overlay_body.add_child(_label("새 무기는 코인으로 도입하고, 능력치 하나를 올리는 데 강화점 1점이 들어요." if between_waves else
			"레벨이 오르면 원하는 무기의 능력치 하나를 강화할 수 있어요.", 17, MUTED))
	var inventory := _hbox(6)
	_overlay_body.add_child(inventory)
	for id in AUTOMATIC_WEAPONS:
		var level: int = battle.weapons[id]["level"]
		if not between_waves and level == 0:
			continue
		var gear := _button("%s %s" % [WEAPON_NAMES[id], "Lv.%d" % level if level > 0 else "미보유"],
			_select_shop.bind(id), "strong" if id == _shop_choice else "normal")
		inventory.add_child(gear)
	var branches := _hbox(6)
	_overlay_body.add_child(branches)
	var selected: Dictionary = battle.weapons[_shop_choice]
	if int(selected["level"]) == 0:
		var cost := battle.get_cost(_shop_choice)
		var buy := _button("%s 도입  ·  %d 코인" % [WEAPON_NAMES[_shop_choice], cost], _purchase.bind(_shop_choice, "unlock"))
		buy.disabled = not between_waves or cost < 0 or battle.coins < cost
		branches.add_child(buy)
	else:
		for branch in UPGRADE_BRANCHES:
			var upgrade := _button(_upgrade_caption(_shop_choice, branch), _purchase.bind(_shop_choice, branch), "strong" if _required_upgrade and branch == "range" else "normal")
			upgrade.name = "Upgrade_" + branch
			upgrade.disabled = not battle.can_upgrade_weapon(_shop_choice, branch)
			upgrade.custom_minimum_size = Vector2(128, 68)
			upgrade.add_theme_font_size_override("font_size", 17)
			upgrade.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if branch == "range":
				upgrade.tooltip_text = "성문부터 적 진입로까지의 길이를 기준으로 한 사거리입니다."
			elif branch == "capacity":
				upgrade.tooltip_text = "보유할 수 있는 최대 탄약입니다. 지금 든 탄약은 그대로 유지됩니다."
			branches.add_child(upgrade)
	if not _shop_status.is_empty():
		_overlay_body.add_child(_label(_shop_status, 17, GOOD))
	if not _unlocked_preview.is_empty():
		var newest: Dictionary = _unlocked_preview.back()
		_overlay_body.add_child(_label("새 단어  ·  " + str(newest["word"]) + "  /  " + str(newest["meaning"]), 21, GOOD))
		if not str(newest.get("audio", "")).is_empty():
			_overlay_body.add_child(_button("새 단어 발음 듣기", _play_voice.bind(str(newest["audio"]))))
	if between_waves:
		_add_repair_action()
		_overlay_body.add_child(_button("다음 웨이브 시작", _begin_wave, "strong"))
		_overlay_body.add_child(_button("메인 메뉴", _reset_run))
	elif not _required_upgrade:
		_overlay_body.add_child(_button("전투로 돌아가기", _close_upgrade, "strong"))


func _upgrade_caption(weapon: String, branch: String) -> String:
	var gear: Dictionary = battle.weapons[weapon]
	if branch == "range":
		var reach := battle.weapon_reach(weapon) / DefenseBattle.SPAWN_REACH
		var next := battle.next_weapon_reach(weapon) / DefenseBattle.SPAWN_REACH
		if is_equal_approx(reach, next):
			return "사거리 강화\n%d%% · 최대" % roundi(reach * 100.0)
		return "사거리 강화\n%d%% → %d%%" % [roundi(reach * 100.0), roundi(next * 100.0)]
	if branch == "power":
		return "공격력 강화\n%.2f → %.2f" % [battle.weapon_damage(weapon), battle.next_weapon_damage(weapon)]
	if branch == "capacity":
		var cap := int(gear["ammo_capacity"])
		var bonus := battle.ammo_capacity_bonus(weapon)
		return "최대 탄약 +%d발\n%d → %d발" % [bonus, cap, cap + bonus]
	return "%s +1\n현재 강화 %d" % [BRANCH_NAMES[branch], int(gear[branch])]


func _select_shop(weapon: String) -> void:
	if weapon not in AUTOMATIC_WEAPONS or (_upgrade_open and int(battle.weapons[weapon]["level"]) == 0):
		return
	_shop_choice = weapon
	_refresh_overlay()


func _purchase(weapon: String, branch: String) -> void:
	if branch == "unlock":
		if battle.phase != "intermission" or not battle.purchase(weapon, "unlock"):
			return
		_shop_status = "%s 도입 완료" % WEAPON_NAMES[weapon]
	else:
		if battle.phase != "intermission" and not _upgrade_open:
			return
		if not battle.upgrade_weapon(weapon, branch):
			return
		_shop_status = "%s %s 강화 완료" % [WEAPON_NAMES[weapon], BRANCH_NAMES[branch]]
		if _required_upgrade:
			_required_upgrade = false
			_deliver_events()
			_close_upgrade()
			return
	if battle.phase == "intermission":
		_save_checkpoint()
	_deliver_events()
	_refresh_overlay()
	_refresh()


func _toggle_effects() -> void:
	effects_on = not effects_on
	field.sound_enabled = effects_on
	_effects_button.text = "효과음 ON" if effects_on else "효과음 OFF"


func _toggle_music() -> void:
	music_on = not music_on
	_music.stream_paused = not music_on
	_boss_music.stream_paused = not music_on
	_music_button.text = "배경음 ON" if music_on else "배경음 OFF"


func _update_music_mix(delta: float) -> void:
	var has_boss := _boss_clear_delay > 0.0
	if not has_boss and battle.phase == "wave":
		for enemy in battle.enemies:
			if enemy["kind"] == "boss" and float(enemy["hp"]) > 0.0:
				has_boss = true
				break
	if has_boss and not _boss_music_active and not _boss_music.playing:
		if _boss_music.stream != null and DisplayServer.get_name() != "headless":
			_boss_music.play()
			_boss_music.stream_paused = not music_on
	_boss_music_active = has_boss
	_music_base_level = move_toward(_music_base_level, MUSIC_DUCKED if _voice_playing else MUSIC_VOLUME, delta * 210.0)
	_boss_music_mix = move_toward(_boss_music_mix, 1.0 if has_boss else 0.0, delta / MUSIC_FADE_TIME)
	# Equal-power overlap keeps the transition smooth without overpowering the voice.
	_music.volume_db = maxf(MUSIC_SILENT, _music_base_level + linear_to_db(maxf(0.0001, sqrt(1.0 - _boss_music_mix))))
	_boss_music.volume_db = maxf(MUSIC_SILENT, _music_base_level + linear_to_db(maxf(0.0001, sqrt(_boss_music_mix))))
	if not has_boss and _boss_music_mix <= 0.0 and _boss_music.playing:
		_boss_music.stop()


func _toggle_motion() -> void:
	motion_reduced = not motion_reduced
	field.reduced_motion = motion_reduced
	_motion_button.text = "흔들림 OFF" if motion_reduced else "흔들림 ON"


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if _upgrade_open:
		if key == KEY_ESCAPE:
			_close_upgrade()
		return
	if battle.phase == "ready" and _menu_page != "home":
		if key == KEY_ESCAPE:
			_open_menu_page("home")
		return
	var answer := ANSWER_KEYS.find(key)
	if answer >= 0:
		_answer_pressed(answer)
		return
	match key:
		KEY_SPACE:
			if battle.phase in ["ready", "intermission", "stage_clear"]:
				_begin_wave()
		KEY_1, KEY_2, KEY_3, KEY_4: _weapon_pressed(WEAPONS[key - KEY_1])
		KEY_U: _open_upgrade()
		KEY_B: _repair_barricade()
