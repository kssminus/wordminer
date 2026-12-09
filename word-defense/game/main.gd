extends Control
## Quiz answers resupply automatic weapons and grow the player's study level.
## Movement, projectiles and audio keep independent clocks while reading.

const UI = preload("res://game/interface_text.gd")
const Course = preload("res://game/course.gd")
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
const ANSWER_FONT_SIZE := 17
const VI_WORD_FONT_SIZE := 26
const VI_TONE_FONT_SIZE := 28
const WEAPONS: Array[String] = ["bow", "sling", "crossbow", "trap"]
const AUTOMATIC_WEAPONS: Array[String] = ["bow", "sling", "crossbow"]
const UPGRADE_BRANCHES: Array[String] = ["range", "rate", "power", "projectiles", "capacity"]
const QUIZ_MODES := {"bow": "reverse", "sling": "meaning"}
const ANSWER_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
const WEAPON_NAMES := {"bow": "활", "sling": "새총", "crossbow": "쇠뇌", "trap": "감속 덫"}
const BRANCH_NAMES := {"power": "공격력", "range": "사거리", "rate": "발사 속도", "projectiles": "발사 수", "capacity": "최대 탄약"}
const SOUND_CREDITS := [
	{
		"title": "Bow Releases.wav",
		"creator": "Benboncan",
		"origin": "https://freesound.org/people/Benboncan/sounds/85019/",
		"license": "CC BY 4.0",
		"license_url": "https://creativecommons.org/licenses/by/4.0/",
		"usage": "쇠뇌 발사음  ·  구간 발췌, EQ·음량 보정, 형식 변환",
	},
	{
		"title": "Melon_Impact_2.wav",
		"creator": "DaleT92",
		"origin": "https://freesound.org/people/DaleT92/sounds/207805/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "비장갑 적중음 2종  ·  구간 발췌, EQ·음량 보정, 형식 변환",
	},
	{
		"title": "ARROW_WOOD_IMPACT_SINGLE_ARCHERY_01.wav",
		"creator": "JoeDinesSound",
		"origin": "https://freesound.org/people/JoeDinesSound/sounds/534956/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "나무 방패 적중음  ·  구간 발췌, EQ·음량 보정, 형식 변환",
	},
	{
		"title": "Mechanism Activation Sequence",
		"creator": "qubodup",
		"origin": "https://freesound.org/people/qubodup/sounds/752067/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "덫 설치음  ·  구간 발췌, EQ·음량 보정, 형식 변환",
	},
	{
		"title": "Purchase Ka-Ching",
		"creator": "Qvantor",
		"origin": "https://freesound.org/people/Qvantor/sounds/878619/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "새 무기 구매 확인음  ·  끝 잔향 정리, 음량 보정, WAV 변환",
	},
	{
		"title": "Metal Plate Hit 5",
		"creator": "loganzsound",
		"origin": "https://freesound.org/people/loganzsound/sounds/784156/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "무기 강화 완료음  ·  끝 잔향 정리, 음량 보정, WAV 변환",
	},
	{
		"title": "Longbow Release 1.wav",
		"creator": "saturdaysoundguy",
		"origin": "https://freesound.org/people/saturdaysoundguy/sounds/394178/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "활 발사음  ·  구간 발췌, EQ·음량 보정, 짧은 페이드, WAV 변환",
	},
	{
		"title": "Rubberband Snapping",
		"creator": "8bitmyketison",
		"origin": "https://freesound.org/people/8bitmyketison/sounds/701064/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "새총 발사음  ·  구간 발췌, EQ·음량 보정, 짧은 페이드, 모노 WAV 변환",
	},
	{
		"title": "HAMMER_HIT_VARIATIONS_1-2.aif",
		"creator": "mistorcaveman",
		"origin": "https://freesound.org/people/mistorcaveman/sounds/154703/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "바리케이드 피격음  ·  한 타 발췌, 음량 보정, 모노 WAV 변환",
	},
	{
		"title": "Door Smash 1",
		"creator": "qubodup",
		"origin": "https://freesound.org/people/qubodup/sounds/218890/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "성문 돌파음  ·  닫히는 순간 발췌, EQ·음량 보정, 끝 페이드, 모노 WAV 변환",
	},
	{
		"title": "R29-04-Crashing Collapse of Wood Building.wav",
		"creator": "craigsmith",
		"origin": "https://freesound.org/people/craigsmith/sounds/487142/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "바리케이드 파괴음  ·  붕괴 구간 발췌, 음량 보정, 모노 WAV 변환",
	},
	{
		"title": "Hammer on Wood",
		"creator": "L.i.Z.e.L.l.E_+",
		"origin": "https://freesound.org/people/L.i.Z.e.L.l.E_%2B/sounds/707864/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "바리케이드 수리음  ·  망치질 발췌, 음량 보정, 끝 페이드, 모노 WAV 변환",
	},
	{
		"title": "Colossal growl.wav",
		"creator": "Tmd17",
		"origin": "https://freesound.org/people/Tmd17/sounds/411753/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "보스 등장음  ·  으르렁 구간 발췌, 음량 보정, 모노 WAV 변환",
	},
	{
		"title": "Button Click",
		"creator": "michorvath",
		"origin": "https://freesound.org/people/michorvath/sounds/269504/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "일반 메뉴 클릭음  ·  음량 보정, 모노 WAV 변환",
	},
	{
		"title": "Correct Answer Ding",
		"creator": "Qvantor",
		"origin": "https://freesound.org/people/Qvantor/sounds/878603/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "정답과 탄약 보급음  ·  음량 보정, WAV 변환",
	},
	{
		"title": "Stage Clear",
		"creator": "Qvantor",
		"origin": "https://freesound.org/people/Qvantor/sounds/878611/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "웨이브 클리어음  ·  첫 화음 발췌, 음량 보정, 끝 페이드, WAV 변환",
	},
	{
		"title": "Victory Fanfare",
		"creator": "Qvantor",
		"origin": "https://freesound.org/people/Qvantor/sounds/878608/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "스테이지 승리음  ·  음량 보정, WAV 변환",
	},
	{
		"title": "Coins",
		"creator": "altfuture",
		"origin": "https://freesound.org/people/altfuture/sounds/174629/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "적 격퇴 보상음  ·  동전 한 번 발췌, 음량 보정, 끝 페이드, 모노 WAV 변환",
	},
	{
		"title": "End Game - Fail",
		"creator": "davidbain",
		"origin": "https://freesound.org/people/davidbain/sounds/135831/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "패배음  ·  음량 보정, WAV 변환",
	},
	{
		"title": "Retro_UI_Click_42",
		"creator": "SignatureSoundsOrg",
		"origin": "https://freesound.org/people/SignatureSoundsOrg/sounds/881010/",
		"license": "CC0 1.0",
		"license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
		"usage": "레트로 클릭음  ·  첫 울림 발췌, 음량 보정, 끝 페이드, WAV 변환",
	},
]


class PauseOverlay extends Control:
	signal resume_requested

	func _input(event: InputEvent) -> void:
		if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			resume_requested.emit()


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
const STAGES_PER_PAGE := 10
var _stage_page := 0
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
var _battle_paused := false
var _prior_focus: Control
var _boss_clear_delay := 0.0
var _last_wave_reward := 0
var _last_wall_repair := 0
var _unlocked_preview: Array[Dictionary] = []

var _hud_wave: Label
var _hud_wall: Label
var _hud_coins: Label
var _hud_kills: Label
var _hud_study: Label
var _study_bar: ProgressBar
var _upgrade_button: Button
var _pause_button: Button
var _pause_overlay: PauseOverlay
var _resume_button: Button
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


func _exit_tree() -> void:
	# This scene is the pause owner only if it actually stopped the tree.
	if _battle_paused:
		get_tree().paused = false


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


func _button(text: String, action: Callable, kind := "normal", menu_click := true) -> Button:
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
	if menu_click:
		control.pressed.connect(_play_menu_click)
	return control


func _play_menu_click(key := "menu_click") -> void:
	if effects_on:
		field._play(key)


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
	var ui_font := load("res://assets/fonts/NotoSansKR.ttf") as Font
	if ResourceLoader.exists("res://assets/fonts/CourseFallback.ttf"):
		ui_font.fallbacks = [load("res://assets/fonts/CourseFallback.ttf") as Font]
	elif Course.is_vietnamese() and ResourceLoader.exists("res://content/gloss-fallback.ttf"):
		ui_font.fallbacks = [load("res://content/gloss-fallback.ttf") as Font]
	theme.default_font = ui_font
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
	brand.add_child(_label("Word Zombie", 17, GOLD))
	brand.add_child(_label("Defence", 22))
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
	_upgrade_button = _button(UI.text("무기 능력치"), _open_upgrade, "strong")
	_upgrade_button.custom_minimum_size.x = 116
	_upgrade_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_upgrade_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_upgrade_button.add_theme_font_size_override("font_size", 16)
	hud.add_child(_upgrade_button)
	_effects_button = _button(UI.text("효과음 ON"), _toggle_effects)
	_music_button = _button(UI.text("배경음 ON"), _toggle_music)
	_motion_button = _button(UI.text("흔들림 ON"), _toggle_motion)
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
	_pause_button = _button(UI.text("일시정지"), _pause_battle, "normal", false)
	_pause_button.name = "PauseBattle"
	_pause_button.tooltip_text = UI.text("전투와 문제 풀이를 멈춥니다. (Esc)")
	_pause_button.add_theme_font_size_override("font_size", 17)
	field.add_child(_pause_button)
	_pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.offset_left = -130
	_pause_button.offset_right = -12
	_pause_button.offset_top = 12
	_pause_button.offset_bottom = 57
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
	_barricade_button = _button(UI.text("수리"), _repair_barricade, "strong", false)
	_barricade_button.custom_minimum_size.y = 43
	_barricade_button.add_theme_font_size_override("font_size", 15)
	_barricade_button.tooltip_text = UI.text("코인을 사용해 바리케이드를 완전히 복구합니다.")
	barricade_row.add_child(_barricade_button)

	var controls := _hbox(7)
	layout.add_child(controls)
	for id in WEAPONS:
		var weapon_control := _button("", _weapon_pressed.bind(id), "strong" if id == "crossbow" else "normal", false)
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
	_idle_title = _label(UI.text("무기를 선택하세요"), 24, GOLD)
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
	_quiz_replay = _button(UI.text("다시 듣기"), _replay_question, "normal", false)
	_quiz_cancel = _button(UI.text("닫기"), _close_quiz)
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
		var answer_button := _button("", _answer_pressed.bind(i), "normal", false)
		answer_button.custom_minimum_size.y = 39
		answer_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		answer_button.add_theme_font_size_override("font_size", ANSWER_FONT_SIZE)
		_answer_grid.add_child(answer_button)
		_answer_buttons.append(answer_button)

	_combat_overlay = _make_screen_overlay(_game_screen)
	_build_pause_overlay()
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


func _build_pause_overlay() -> void:
	_pause_overlay = PauseOverlay.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_pause_overlay.resume_requested.connect(_resume_battle)
	_game_screen.add_child(_pause_overlay)
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.hide()

	var dimmer := ColorRect.new()
	dimmer.color = Color("#0b1224c2")
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_pause_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := _panel(SURFACE, HINT)
	panel.custom_minimum_size.x = 342
	center.add_child(panel)
	var content := _vbox(11)
	panel.add_child(content)
	var title := _label(UI.text("일시정지"), 35, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var hint := _label(UI.text("전투와 문제 풀이를 멈췄어요."), 18, HINT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)
	_resume_button = _button(UI.text("계속하기"), _resume_battle, "strong", false)
	_resume_button.name = "ResumeBattle"
	_resume_button.tooltip_text = UI.text("멈춘 지점부터 다시 시작합니다. (Esc)")
	content.add_child(_resume_button)


func _pause_battle() -> void:
	if battle == null or battle.phase != "wave" or _upgrade_open or get_tree().paused:
		return
	_prior_focus = get_viewport().gui_get_focus_owner()
	_battle_paused = true
	_play_menu_click("retro_click")
	_pause_overlay.show()
	get_tree().paused = true
	_resume_button.grab_focus()


func _resume_battle() -> void:
	if not _battle_paused:
		return
	_battle_paused = false
	_pause_overlay.hide()
	get_tree().paused = false
	_play_menu_click("retro_click")
	# Godot resumes paused AudioStreamPlayers, including music already muted by the user.
	_music.stream_paused = not music_on
	_boss_music.stream_paused = not music_on
	if is_instance_valid(_prior_focus) and _prior_focus.is_visible_in_tree():
		_prior_focus.grab_focus()
	_prior_focus = null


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
	_activate_run(DefenseBattle.new(), DefenseQuizBank.new(), {"id": "default", "name": UI.text("기본 단어장"), "entries": []})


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
	_last_wave_reward = 0
	_last_wall_repair = 0
	field.reset_feedback()
	_unlocked_preview.clear()
	_shop_choice = "bow"
	_shop_status = ""
	_phase_seen = ""
	_status = UI.text("무기는 자동으로 발사해요. 탄약이 줄면 무기를 눌러 보급하세요.")
	_close_quiz()
	_apply_stage_focus()
	_refresh()


func _apply_stage_focus() -> void:
	bank.apply_campaign_stage(StageCatalog.get_stage(battle.stage_number()), battle.stage_wave(), battle.stage_limit())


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
		_menu_notice = UI.text("사용할 수 있는 단어와 뜻이 각각 4개 이상 있어야 합니다.")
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
		_menu_notice = UI.text("저장된 진행 상황을 불러올 수 없습니다.")
		_refresh_overlay()
		return
	_activate_run(new_battle, new_bank, source)
	_checkpoint_notice = UI.text("저장한 진행 상황을 불러왔어요.")
	_refresh_overlay()


func _save_checkpoint() -> void:
	if _stage_store == null:
		return
	if _stage_store.save_checkpoint(battle, bank, _active_source):
		_saved_progress = _stage_store.load_progress()
		_checkpoint_notice = UI.text("진행 상황을 저장했어요.")
	else:
		_checkpoint_notice = UI.text("진행 상황을 저장하지 못했어요.")


func _process(delta: float) -> void:
	if battle == null or _battle_paused:
		return
	_update_music_mix(delta)
	# There is no simulation to advance on these screens. Their input callbacks
	# update the UI without repeatedly rebuilding labels on slower devices.
	if battle.phase == "ready" or _upgrade_open:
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
	_hud_wave.text = UI.text("스테이지 %d\n웨이브 %d/%d") % [battle.stage_number(), battle.stage_wave(), battle.stage_limit()]
	_hud_wall.text = UI.text("성벽 %d / %d") % [battle.wall_hp, battle.max_wall_hp]
	_hud_coins.text = UI.text("코인 %d") % battle.coins
	_hud_kills.text = UI.text("남은 적 %d") % battle.remaining_enemies() if battle.phase == "wave" else UI.text("격퇴 %d") % battle.kills
	_hud_study.text = UI.text("학습 Lv.%d  ·  %d/%d XP") % [battle.study_level, battle.xp, battle.xp_needed()]
	_study_bar.max_value = maxi(1, battle.xp_needed())
	_study_bar.value = battle.xp
	_upgrade_button.text = UI.text("강화 %d점") % battle.upgrade_points if battle.upgrade_points > 0 else UI.text("무기 능력치")
	_upgrade_button.disabled = battle.phase != "wave" or _answer_locked or _upgrade_open
	_pause_button.visible = battle.phase == "wave"
	_pause_button.disabled = _upgrade_open
	field.set_state(battle.enemies, CENTER_TRACK, battle.traps, battle.wall_hp, battle.max_wall_hp,
		battle.barricade_hp, DefenseBattle.BARRICADE_MAX_HP)
	field.sync_projectile_flight(battle.projectiles_in_flight())
	field.set_emplacements(battle.weapons, {
		"bow": battle.weapon_cooldown_progress("bow"),
		"sling": battle.weapon_cooldown_progress("sling"),
		"crossbow": battle.weapon_cooldown_progress("crossbow"),
	})
	_refresh_barricade()

	for i in WEAPONS.size():
		_refresh_weapon(i)
	_idle_status.text = _status
	_set_quiz_dock(not quiz.is_empty())
	if not quiz.is_empty() and not _answer_locked:
		_refresh_supply_preview()

	if _required_upgrade:
		return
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
	var caption := UI.text("상점에서 도입")
	var ammo_out := false
	var bar := _ammo_bars[index]
	bar.visible = id != "trap" and level > 0
	if id == "trap" and level > 0:
		var left := DefenseBattle.MAX_TRAPS_PER_WAVE - int(battle.trap_uses.get(CENTER_TRACK, 0))
		caption = UI.text("설치됨  ·  남은 %d개") % left if battle.traps.has(CENTER_TRACK) else UI.text("남은 덫 %d개") % left
	elif level > 0:
		var ammo := int(gear["ammo"])
		var capacity := int(gear["ammo_capacity"])
		ammo_out = ammo <= 0
		bar.max_value = maxi(1, capacity)
		bar.value = ammo
		caption = UI.text("탄약 %d / %d") % [ammo, capacity]
		if ammo_out:
			caption += UI.text("  ·  보급 필요")
	var control := _weapons[index]
	control.text = ("%s  ·  Lv.%d" % [UI.text(WEAPON_NAMES[id]), level] if level > 0 else UI.text(WEAPON_NAMES[id])) + "\n" + caption
	if id in AUTOMATIC_WEAPONS:
		var amount := int(DefenseBattle.WEAPON_SPECS[id]["reload"])
		var details := UI.text("사거리 %d%%  ·  공격력 %.2f") % [
			roundi(100.0 * battle.weapon_reach(id) / DefenseBattle.SPAWN_REACH), battle.weapon_damage(id)]
		control.tooltip_text = UI.text("%s\n정답 한 개로 최대 %d발 보급") % [details, amount]
	elif id == "trap":
		control.tooltip_text = UI.text("문제 없이 설치하며, 웨이브가 시작할 때 덫 2개가 보충됩니다.")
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
	_dock_idle.visible = not active and battle.phase == "wave" and not _upgrade_open
	_dock_quiz.visible = active and battle.phase == "wave" and not _upgrade_open


func _refresh_supply_preview() -> void:
	var rounds := battle.reload_preview(quiz_weapon)
	_quiz_supply.text = UI.text("·  정답 시 +%d발") % rounds


func _weapon_pressed(weapon: String) -> void:
	if _battle_paused or battle.phase != "wave" or _answer_locked or _upgrade_open or int(battle.weapons[weapon]["level"]) == 0:
		return
	if weapon == "trap":
		_close_quiz()
		if battle.strike("trap", CENTER_TRACK):
			_status = UI.text("진입로에 덫을 설치했어요.")
			_deliver_events()
		elif battle.traps.has(CENTER_TRACK):
			_status = UI.text("설치한 덫이 아직 남아 있어요.")
		else:
			_status = UI.text("이번 웨이브의 덫을 모두 썼어요. 다음 웨이브에 2개 보충됩니다.")
		return
	if weapon == quiz_weapon and not quiz.is_empty():
		return
	var gear: Dictionary = battle.weapons[weapon]
	if int(gear["ammo"]) >= int(gear["ammo_capacity"]):
		_close_quiz()
		_status = UI.text("%s의 탄약이 가득 찼어요. 발사 후에 보급할 수 있습니다.") % UI.text(WEAPON_NAMES[weapon])
		return
	quiz_weapon = weapon
	_play_menu_click()
	_show_question()


func _quiz_header() -> void:
	_quiz_step.text = UI.text("%s 보급  ·  %s") % [UI.text(WEAPON_NAMES[quiz_weapon]), quiz["mode_name"]]


func _show_question() -> void:
	_stop_voice()
	_answer_locked = false
	_quiz_feedback.text = ""
	var mode: String = Course.crossbow_mode() if quiz_weapon == "crossbow" else QUIZ_MODES[quiz_weapon]
	quiz = bank.make_question(mode)
	if quiz.is_empty():
		_status = UI.text("출제할 단어를 찾지 못했어요.")
		_close_quiz()
		return
	_quiz_header()
	_quiz_prompt.text = str(quiz["prompt"])
	_quiz_context.text = str(quiz.get("context", ""))
	_quiz_context.visible = not _quiz_context.text.is_empty()
	_quiz_replay.visible = not str(quiz.get("audio", "")).is_empty()
	_quiz_cancel.disabled = false
	_answer_grid.columns = 3 if quiz["options"].size() > 4 else 2
	var answer_size := ANSWER_FONT_SIZE
	if Course.is_vietnamese() and quiz["mode"] != "meaning":
		answer_size = VI_TONE_FONT_SIZE if quiz["mode"] == "tone" else VI_WORD_FONT_SIZE
	for i in _answer_buttons.size():
		var item := _answer_buttons[i]
		var options: Array = quiz["options"]
		item.add_theme_font_size_override("font_size", answer_size)
		item.visible = i < options.size()
		if item.visible:
			var gap := " " if answer_size > ANSWER_FONT_SIZE else "   "
			item.text = String.chr(65 + i) + gap + str(options[i])
			item.tooltip_text = str(options[i])
		item.add_theme_stylebox_override("disabled", _style(Color("#131d2e"), Color("#25344b")))
		item.add_theme_color_override("font_disabled_color", DISABLED_INK)
		item.disabled = false
	if _quiz_replay.visible:
		_replay_question()
	_refresh()


func _answer_pressed(index: int) -> void:
	if _battle_paused or quiz.is_empty() or _answer_locked or _audio_blocks_choices or _upgrade_open or battle.phase != "wave":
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
		_quiz_feedback.text = UI.text("오답  ·  정답은 %s") % quiz["hint"]
		var rejected := _answer_buttons[index]
		rejected.text += UI.text("  ·  오답")
		rejected.add_theme_stylebox_override("disabled", _style(Color("#532b32"), BAD))
		rejected.add_theme_color_override("font_disabled_color", BAD)
		var accepted := _answer_buttons[int(quiz["answer_index"])]
		accepted.text += UI.text("  ·  정답")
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
	_quiz_feedback.text = UI.text("탄약 +%d발  ·  %s") % [rounds, study_gain]
	_status = UI.text("%s 보급 완료  ·  %s") % [UI.text(WEAPON_NAMES[quiz_weapon]), _quiz_feedback.text]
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
	_unlocked_preview.assign(opened)
	if opened.is_empty():
		return UI.text("학습 Lv.%d  ·  강화 +1점") % battle.study_level
	return UI.text("Lv.%d  ·  새 단어 %s  ·  강화 +1점") % [battle.study_level, opened[0]["word"]]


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
		_quiz_context.text = UI.text("음성을 불러오지 못했어요. 다시 듣기를 눌러 주세요.")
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
			_last_wave_reward = int(event["coins"])
			_last_wall_repair = int(event.get("repair", 0))
			_save_checkpoint()
			if DefenseBattle.is_boss_wave(battle.wave):
				# Keep the board visible until the last boss has finished collapsing.
				_boss_clear_delay = 0.86
		elif event.get("type") == "spawn" and DefenseBattle.is_boss_kind(str(event.get("kind"))):
			_status = UI.text("보스 등장 · %s") % UI.text(DefenseBattle.enemy_name(str(event["kind"])))
		elif event.get("type") == "barricade_broken":
			_status = UI.text("바리케이드가 부서졌어요. %d코인으로 수리할 수 있어요.") % DefenseBattle.BARRICADE_REPAIR_COST
		field.consume_event(event)


func _refresh_barricade() -> void:
	var cost := battle.barricade_repair_cost()
	var broken := battle.barricade_hp <= 0
	var label := UI.text("바리케이드 %d/%d%s") % [battle.barricade_hp, DefenseBattle.BARRICADE_MAX_HP,
		UI.text(" · 파괴됨") if broken else ""]
	var show_repair := cost > 0 and battle.phase == "wave"
	var price := UI.text("수리 %d코인") % cost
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
	_status = UI.text("바리케이드를 수리했어요.  ·  %d코인 사용") % cost
	_deliver_events()
	if battle.phase in ["intermission", "stage_clear"]:
		_save_checkpoint()
		_shop_status = _status
		_refresh_overlay()
	_refresh()


func _begin_wave() -> void:
	if _upgrade_open or _boss_clear_delay > 0.0 or _menu_page != "home":
		return
	var started := battle.begin_next_stage() if battle.phase == "stage_clear" else battle.begin_next_wave()
	if started:
		field.prepare_wave_art(battle.wave_enemy_kinds())
		_apply_stage_focus()
		_unlocked_preview.clear()
		_last_wall_repair = 0
		_status = UI.text("사거리 안의 좀비를 자동 공격해요. 무기를 눌러 탄약을 보급하세요.")
		_overlay.hide()
		_refresh()


func _open_upgrade() -> void:
	if battle.phase != "wave" or _answer_locked or _upgrade_open:
		return
	_open_upgrade_panel(false)
	_refresh()


func _open_armory() -> void:
	if battle.phase != "intermission" or _upgrade_open or _boss_clear_delay > 0.0:
		return
	_upgrade_open = true
	_shop_status = ""
	_refresh_overlay()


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
	if battle.phase == "intermission" and _boss_clear_delay <= 0.0:
		_refresh_overlay()


func _open_menu_page(page: String) -> void:
	if battle.phase != "ready" or page not in ["home", "options", "credits", "stages", "wordbooks"]:
		return
	if page == "stages":
		_stage_page = 0
	_menu_page = page
	_refresh_overlay()


func _checkpoint_line(checkpoint: Dictionary) -> String:
	if checkpoint.get("phase", "") == "stage_clear":
		return UI.text("이어서 하기  ·  스테이지 %d 클리어") % int(checkpoint["stage"])
	return UI.text("이어서 하기  ·  스테이지 %d  ·  웨이브 %d/%d") % [
		int(checkpoint["stage"]), int(checkpoint["stage_wave"]), int(checkpoint["wave_count"])]


func _show_home_menu() -> void:
	_overlay_body.add_child(_label("Word Zombie Defence", 44))
	_overlay_body.add_child(_label(UI.text("%s  ·  %d스테이지  ·  %d웨이브") % [
		Course.label(), DefenseBattle.stage_count(), DefenseBattle.total_waves()], 19, HINT))
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	if checkpoint.get("phase", "") in ["intermission", "stage_clear"]:
		var resume := _button(_checkpoint_line(checkpoint), _continue_saved_game, "strong")
		resume.name = "ContinueGame"
		_overlay_body.add_child(resume)
		var source: Dictionary = checkpoint.get("source", {})
		_overlay_body.add_child(_label(UI.text("저장한 단어장  ·  %s") % source.get("name", UI.text("기본 단어장")), 16, MUTED))
	var start := _button(UI.text("새 게임"), _begin_wave, "strong" if not _overlay_body.has_node("ContinueGame") else "normal", false)
	start.name = "NewGame"
	start.custom_minimum_size.y = 54
	_overlay_body.add_child(start)
	var menu := _hbox(8)
	_overlay_body.add_child(menu)
	for link in [[UI.text("내 단어장"), "wordbooks", "WordbooksMenu"], [UI.text("스테이지 안내"), "stages", "StagesMenu"], [UI.text("옵션"), "options", "OptionsMenu"]]:
		var item := _button(link[0], _open_menu_page.bind(link[1]))
		item.name = link[2]
		menu.add_child(item)
	var record: Dictionary = _saved_progress.get("last_clear", {})
	if not record.is_empty():
		_overlay_body.add_child(_label(UI.text("최근 클리어  ·  스테이지 %d  ·  %s") % [
			int(record["stage"]), record["source_name"]], 17, GOOD))
	if not _menu_notice.is_empty():
		_overlay_body.add_child(_label(_menu_notice, 17, BAD))


func _show_options_menu() -> void:
	_overlay_body.add_child(_label(UI.text("옵션"), 37))
	_overlay_body.add_child(_button(UI.text("배경음  ·  %s") % (UI.text("켜짐") if music_on else UI.text("꺼짐")), _change_menu_option.bind(_toggle_music)))
	_overlay_body.add_child(_button(UI.text("효과음  ·  %s") % (UI.text("켜짐") if effects_on else UI.text("꺼짐")), _change_menu_option.bind(_toggle_effects)))
	_overlay_body.add_child(_button(UI.text("화면 흔들림  ·  %s") % (UI.text("줄임") if motion_reduced else UI.text("켜짐")), _change_menu_option.bind(_toggle_motion)))
	var credits := _button(UI.text("음원 크레딧"), _open_menu_page.bind("credits"))
	credits.name = "SoundCredits"
	_overlay_body.add_child(credits)
	_overlay_body.add_child(_button(UI.text("메인 메뉴"), _open_menu_page.bind("home")))


func _show_sound_credits() -> void:
	_overlay_body.add_child(_label(UI.text("음원 크레딧"), 37))
	_overlay_body.add_child(_label(UI.text("링크를 누르면 브라우저에서 원본과 라이선스를 볼 수 있어요."), 16, HINT))
	var scroll := ScrollContainer.new()
	scroll.name = "SoundCreditScroll"
	scroll.custom_minimum_size.y = minf(430.0, get_viewport_rect().size.y * 0.48)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_overlay_body.add_child(scroll)
	var credits_list := _vbox(8)
	credits_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(credits_list)
	for index in SOUND_CREDITS.size():
		var credit: Dictionary = SOUND_CREDITS[index]
		var frame := _panel(Color("#121e30"), EDGE, 10)
		frame.name = "SoundCredit%d" % (index + 1)
		credits_list.add_child(frame)
		var details := _vbox(3)
		frame.add_child(details)
		details.add_child(_label("%s  ·  %s" % [credit["title"], credit["creator"]], 20))
		details.add_child(_label(UI.text(credit["usage"]), 16, MUTED))
		var links := _hbox(24)
		details.add_child(links)
		links.add_child(_credit_link(UI.text("원본 음원"), credit["origin"], "Origin"))
		links.add_child(_credit_link(credit["license"], credit["license_url"], "License"))
	var back := _button(UI.text("옵션으로 돌아가기"), _open_menu_page.bind("options"))
	back.name = "BackToOptions"
	_overlay_body.add_child(back)


func _credit_link(title: String, url: String, link_name: String) -> LinkButton:
	var link := LinkButton.new()
	link.name = link_name
	link.text = title
	link.uri = url
	link.pressed.connect(_play_menu_click)
	link.tooltip_text = url
	link.custom_minimum_size.y = 39
	link.add_theme_font_size_override("font_size", 17)
	link.add_theme_color_override("font_color", HINT)
	link.add_theme_color_override("font_hover_color", GOLD)
	link.add_theme_color_override("font_focus_color", GOLD)
	return link


func _change_menu_option(action: Callable) -> void:
	action.call()
	_refresh_overlay()


func _show_stage_menu() -> void:
	_overlay_body.add_child(_label(UI.text("스테이지 안내"), 37))
	_overlay_body.add_child(_label(UI.text("주제 단어를 먼저 연습하고, 이전 단어도 함께 복습해요."), 17, HINT))
	var list := _vbox(4)
	_overlay_body.add_child(list)
	var count := DefenseBattle.stage_count()
	var first := _stage_page * STAGES_PER_PAGE + 1
	for number_in_course in range(first, mini(count, first + STAGES_PER_PAGE - 1) + 1):
		var stage := StageCatalog.get_stage(number_in_course)
		var line := _hbox(10)
		line.name = "StageRow%d" % number_in_course
		var number := _label(UI.text("스테이지 %d") % number_in_course, 17, GOLD)
		number.custom_minimum_size.x = 107
		line.add_child(number)
		var theme_name := _label(stage["name"], 17)
		theme_name.custom_minimum_size.x = 212
		theme_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		theme_name.tooltip_text = stage["name"]
		line.add_child(theme_name)
		var sample := _label(stage["sample"], 15, MUTED)
		sample.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sample.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sample.tooltip_text = stage["sample"]
		line.add_child(sample)
		line.add_child(_label(UI.text("%d웨이브") % DefenseBattle.waves_in_stage(number_in_course), 17, HINT))
		list.add_child(line)
	var pages := ceili(float(count) / STAGES_PER_PAGE)
	if pages > 1:
		var nav := _hbox(12)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		_overlay_body.add_child(nav)
		var prev := _button(UI.text("이전"), _change_stage_page.bind(-1))
		prev.name = "PreviousStages"
		prev.disabled = _stage_page == 0
		nav.add_child(prev)
		nav.add_child(_label("%d / %d" % [_stage_page + 1, pages], 17, MUTED))
		var next := _button(UI.text("다음"), _change_stage_page.bind(1))
		next.name = "NextStages"
		next.disabled = _stage_page + 1 >= pages
		nav.add_child(next)
	var source: Dictionary = Course.data.get("source", {})
	if Course.english_interface() and source.has("url"):
		var reference := _credit_link(source.title, source.url, "CurriculumSource")
		reference.tooltip_text = "%s\n%s" % [source.edition, source.scope]
		_overlay_body.add_child(reference)
		_overlay_body.add_child(_label("%s  ·  %s" % [source.author, source.license], 15, MUTED))
	_overlay_body.add_child(_button(UI.text("메인 메뉴"), _open_menu_page.bind("home")))


func _change_stage_page(delta: int) -> void:
	var pages := ceili(float(DefenseBattle.stage_count()) / STAGES_PER_PAGE)
	_stage_page = clampi(_stage_page + delta, 0, pages - 1)
	_refresh_overlay()


func _add_repair_action() -> void:
	var repair_cost := battle.barricade_repair_cost()
	if repair_cost <= 0:
		return
	var repair := _button(UI.text("바리케이드 수리 %d코인") % repair_cost, _repair_barricade, "strong", false)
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
		editor.menu_clicked.connect(_play_menu_click)
		editor.back_requested.connect(_open_menu_page.bind("home"))
		editor.start_requested.connect(_start_with_wordbook)
		_overlay.add_child(editor)
		return
	if battle.phase == "ready":
		_start_overlay_panel("MenuPanel", 810 if _menu_page == "stages" else 675, Color("#162338"), GOLD)
		_overlay_body.add_child(_label(UI.text("황혼의 성문  /  ") + Course.label(), 16, GOLD))
		match _menu_page:
			"options":
				_show_options_menu()
			"credits":
				_show_sound_credits()
			"stages":
				_show_stage_menu()
			_:
				_show_home_menu()
		return
	if _required_upgrade:
		_show_level_up()
		return
	if _upgrade_open:
		_show_armory()
		return
	if battle.phase == "intermission":
		_show_wave_result()
		return
	if battle.phase in ["stage_clear", "won", "lost"]:
		_start_overlay_panel("StageResult", 675, Color("#152c36"), GOOD if battle.phase != "lost" else BAD)
		var failed := battle.phase == "lost"
		var stage := StageCatalog.get_stage(battle.stage_number())
		_overlay_body.add_child(_label(UI.text("성문이 무너졌어요") if failed else UI.text("스테이지 %d 클리어!") % battle.stage_number(),
			39, INK if failed else GOLD))
		_overlay_body.add_child(_label(UI.text("%s  ·  웨이브 %d/%d  ·  누적 %d마리 격퇴") % [
			stage["name"], battle.stage_wave(), battle.stage_limit(), battle.kills], 19, MUTED))
		if battle.phase == "won":
			_overlay_body.add_child(_label(UI.text("%d스테이지를 모두 방어했어요!") % DefenseBattle.stage_count(), 20, GOOD))
		if not failed and not _checkpoint_notice.is_empty():
			_overlay_body.add_child(_label(_checkpoint_notice, 17, HINT))
		if battle.phase == "stage_clear":
			_add_repair_action()
			_overlay_body.add_child(_button(UI.text("다음 스테이지 시작"), _begin_wave, "strong", false))
		elif failed and _saved_progress.get("checkpoint", {}).get("phase", "") in ["intermission", "stage_clear"]:
			_overlay_body.add_child(_button(UI.text("마지막 저장 지점부터 다시"), _continue_saved_game, "strong"))
		_overlay_body.add_child(_button(UI.text("메인 메뉴"), _reset_run))
		return

	_overlay.hide()


func _start_overlay_panel(panel_name: String, width: int, color: Color, border: Color) -> void:
	var frame := _panel(color, border, 16)
	frame.name = panel_name
	frame.custom_minimum_size.x = width
	_overlay.add_child(frame)
	_overlay_body = _vbox(11)
	frame.add_child(_overlay_body)


func _show_wave_result() -> void:
	_start_overlay_panel("WaveResult", 525, Color("#142e35"), Color("#65cdb6"))
	_overlay_body.add_child(_label(UI.text("스테이지 %d  ·  웨이브 %d/%d") % [
		battle.stage_number(), battle.stage_wave(), battle.stage_limit()], 17, HINT))
	_overlay_body.add_child(_label(UI.text("웨이브 방어 성공"), 39, GOOD))
	var report := _hbox(22)
	_overlay_body.add_child(report)
	report.add_child(_label(UI.text("성벽  %d / %d") % [battle.wall_hp, battle.max_wall_hp], 22))
	if _last_wave_reward > 0:
		report.add_child(_label(UI.text("방어 보상  +%d코인") % _last_wave_reward, 22, GOLD))
	if _last_wall_repair > 0:
		_overlay_body.add_child(_label(UI.text("성벽 +%d 회복") % _last_wall_repair, 17, GOOD))
	if not _checkpoint_notice.is_empty():
		_overlay_body.add_child(_label(_checkpoint_notice, 17, HINT))
	_add_repair_action()
	var advance := _button(UI.text("다음 웨이브 시작"), _begin_wave, "normal", false)
	advance.add_theme_stylebox_override("normal", _style(Color("#22594f"), GOOD))
	advance.add_theme_stylebox_override("hover", _style(Color("#30695e"), GOOD))
	_overlay_body.add_child(advance)
	var navigation := _hbox()
	_overlay_body.add_child(navigation)
	var armory := _button(UI.text("정비소"), _open_armory)
	armory.name = "OpenArmory"
	navigation.add_child(armory)
	navigation.add_child(_button(UI.text("메인 메뉴"), _reset_run))


func _show_level_up() -> void:
	_start_overlay_panel("LevelUpPanel", 810, Color("#352532"), GOLD)
	_overlay_body.add_child(_label(UI.text("레벨 업!"), 40, GOLD))
	_overlay_body.add_child(_label(UI.text("학습 Lv.%d  →  Lv.%d") % [battle.study_level - 1, battle.study_level], 24))
	if not _unlocked_preview.is_empty():
		var newest: Dictionary = _unlocked_preview.back()
		var entry := _hbox(12)
		_overlay_body.add_child(entry)
		var word := _label(UI.text("새 단어  ·  %s  /  %s") % [newest["word"], newest["meaning"]], 23, GOOD)
		word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		word.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(word)
		if not str(newest.get("audio", "")).is_empty():
			var listen := _button(UI.text("새 단어 발음 듣기"), _play_voice.bind(str(newest["audio"])), "normal", false)
			listen.size_flags_horizontal = Control.SIZE_SHRINK_END
			entry.add_child(listen)
	_overlay_body.add_child(_label(UI.text("무기를 고르고 강화할 능력치 하나를 선택하세요."), 19))
	_add_weapon_choices(false)


func _show_armory() -> void:
	var between_waves := battle.phase == "intermission"
	_start_overlay_panel("WeaponArmory", 810, SURFACE, EDGE)
	_overlay_body.add_child(_label(UI.text("정비소") if between_waves else UI.text("무기 능력치  ·  일시 정지"), 32))
	_overlay_body.add_child(_label(UI.text("보유 %d코인  ·  남은 강화 %d점") % [battle.coins, battle.upgrade_points], 19, HINT))
	_add_weapon_choices(between_waves)
	if not _shop_status.is_empty():
		_overlay_body.add_child(_label(_shop_status, 17, GOOD))
	var back := _button(UI.text("방어 결과로 돌아가기") if between_waves else UI.text("전투로 돌아가기"), _close_upgrade)
	if between_waves:
		back.name = "BackToWaveResult"
	_overlay_body.add_child(back)


func _add_weapon_choices(between_waves: bool) -> void:
	var inventory := _hbox(6)
	_overlay_body.add_child(inventory)
	for id in AUTOMATIC_WEAPONS:
		var level: int = battle.weapons[id]["level"]
		if not between_waves and level == 0:
			continue
		var gear := _button("%s %s" % [UI.text(WEAPON_NAMES[id]), "Lv.%d" % level if level > 0 else UI.text("미보유")],
			_select_shop.bind(id), "strong" if id == _shop_choice else "normal")
		inventory.add_child(gear)
	var branches := _hbox(6)
	_overlay_body.add_child(branches)
	var selected: Dictionary = battle.weapons[_shop_choice]
	if int(selected["level"]) == 0:
		var cost := battle.get_cost(_shop_choice)
		var buy := _button(UI.text("%s 도입  ·  %d 코인") % [UI.text(WEAPON_NAMES[_shop_choice]), cost], _purchase.bind(_shop_choice, "unlock"), "normal", false)
		buy.disabled = not between_waves or cost < 0 or battle.coins < cost
		branches.add_child(buy)
	else:
		for branch in UPGRADE_BRANCHES:
			var upgrade := _button(_upgrade_caption(_shop_choice, branch), _purchase.bind(_shop_choice, branch), "normal", false)
			upgrade.name = "Upgrade_" + branch
			upgrade.disabled = not battle.can_upgrade_weapon(_shop_choice, branch)
			upgrade.custom_minimum_size = Vector2(128, 68)
			upgrade.add_theme_font_size_override("font_size", 17)
			upgrade.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if branch == "range":
				upgrade.tooltip_text = UI.text("성문부터 적 진입로까지의 길이를 기준으로 한 사거리입니다.")
			elif branch == "capacity":
				upgrade.tooltip_text = UI.text("보유할 수 있는 최대 탄약입니다. 지금 든 탄약은 그대로 유지됩니다.")
			branches.add_child(upgrade)


func _upgrade_caption(weapon: String, branch: String) -> String:
	var gear: Dictionary = battle.weapons[weapon]
	if branch == "range":
		var reach := battle.weapon_reach(weapon) / DefenseBattle.SPAWN_REACH
		var next := battle.next_weapon_reach(weapon) / DefenseBattle.SPAWN_REACH
		if is_equal_approx(reach, next):
			return UI.text("사거리 강화\n%d%% · 최대") % roundi(reach * 100.0)
		return UI.text("사거리 강화\n%d%% → %d%%") % [roundi(reach * 100.0), roundi(next * 100.0)]
	if branch == "power":
		return UI.text("공격력 강화\n%.2f → %.2f") % [battle.weapon_damage(weapon), battle.next_weapon_damage(weapon)]
	if branch == "capacity":
		var cap := int(gear["ammo_capacity"])
		var bonus := battle.ammo_capacity_bonus(weapon)
		return UI.text("최대 탄약 +%d발\n%d → %d발") % [bonus, cap, cap + bonus]
	return UI.text("%s +1\n현재 강화 %d") % [UI.text(BRANCH_NAMES[branch]), int(gear[branch])]


func _select_shop(weapon: String) -> void:
	if not _upgrade_open or weapon not in AUTOMATIC_WEAPONS or (battle.phase != "intermission" and int(battle.weapons[weapon]["level"]) == 0):
		return
	_shop_choice = weapon
	_refresh_overlay()


func _purchase(weapon: String, branch: String) -> void:
	if not _upgrade_open:
		return
	if branch == "unlock":
		if _required_upgrade or battle.phase != "intermission" or not battle.purchase(weapon, "unlock"):
			return
		_shop_status = UI.text("%s 도입 완료") % UI.text(WEAPON_NAMES[weapon])
	else:
		if not battle.upgrade_weapon(weapon, branch):
			return
		_shop_status = UI.text("%s %s 강화 완료") % [UI.text(WEAPON_NAMES[weapon]), UI.text(BRANCH_NAMES[branch])]
		if _required_upgrade:
			_required_upgrade = false
			if battle.phase in ["intermission", "stage_clear"]:
				_save_checkpoint()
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
	_effects_button.text = UI.text("효과음 ON") if effects_on else UI.text("효과음 OFF")


func _toggle_music() -> void:
	music_on = not music_on
	_music.stream_paused = not music_on
	_boss_music.stream_paused = not music_on
	_music_button.text = UI.text("배경음 ON") if music_on else UI.text("배경음 OFF")


func _update_music_mix(delta: float) -> void:
	var has_boss := _boss_clear_delay > 0.0
	if not has_boss and battle.phase == "wave":
		for enemy in battle.enemies:
			if DefenseBattle.is_boss_kind(enemy["kind"]) and float(enemy["hp"]) > 0.0:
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
	_motion_button.text = UI.text("흔들림 OFF") if motion_reduced else UI.text("흔들림 ON")


func _unhandled_input(event: InputEvent) -> void:
	if _battle_paused or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if _upgrade_open:
		if key == KEY_ESCAPE:
			_close_upgrade()
		return
	if battle.phase == "ready" and _menu_page != "home":
		if key == KEY_ESCAPE:
			_open_menu_page("options" if _menu_page == "credits" else "home")
		return
	var answer := ANSWER_KEYS.find(key)
	if answer >= 0:
		_answer_pressed(answer)
		return
	match key:
		KEY_ESCAPE:
			if battle.phase == "wave":
				get_viewport().set_input_as_handled()
				_pause_battle()
		KEY_SPACE:
			if battle.phase in ["ready", "intermission", "stage_clear"]:
				_begin_wave()
		KEY_1, KEY_2, KEY_3, KEY_4: _weapon_pressed(WEAPONS[key - KEY_1])
		KEY_U: _open_upgrade()
		KEY_B: _repair_barricade()
