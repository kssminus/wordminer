extends Control
## Correct answers reload the shared magazine. Only defeated enemies grant XP.
## The selected combat speed applies throughout a wave. Pronunciation uses real time.

const UI = preload("res://game/interface_text.gd")
const Course = preload("res://game/course.gd")
const StageStore = preload("res://game/stage_save.gd")
const Campaign = preload("res://game/campaign.gd")
const Specimen = preload("res://game/specimen.gd")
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
const DOCK_HEIGHT := 235.0
const BATTLE_SPEEDS: Array[float] = [1.0, 1.2, 1.5, 2.0]
const ANSWER_FONT_SIZE := 26
const WEAPONS: Array[String] = ["bow", "sling", "crossbow"]
const AUTOMATIC_WEAPONS: Array[String] = ["bow", "sling", "crossbow"]
const ANSWER_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R]
const WEAPON_NAMES := {"bow": "활", "sling": "새총", "crossbow": "쇠뇌", "defense": "방어 시설",
	"multishot": "다중탄", "fire_arrow": "불화살", "piercing": "관통"}
const ABILITY_HINTS := {
	"multishot": "새총이 한 번에 두 발을 발사합니다. 탄약은 한 발만 소모합니다.",
	"fire_arrow": "활에 불화살을 달면 명중한 적에게 3초 동안 화상을 입힙니다.",
	"piercing": "쇠뇌의 화살이 첫 번째 적을 관통해 뒤의 적까지 맞힙니다.",
}
const BRANCH_NAMES := {"power": "공격력", "range": "사거리", "rate": "발사 간격", "projectiles": "추가탄",
	"capacity": "공용 탄약고", "burn": "화상 피해", "pierce": "관통"}
const RESUMABLE_PHASES := ["intermission", "stage_clear", "wave", "lost", "won"]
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
		"usage": "보스 등장음·격퇴음  ·  으르렁 구간 발췌, 신음 합성, 음량 보정, 모노 WAV 변환",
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
		"usage": "시간대 방어 성공음  ·  음량 보정, WAV 변환",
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
var _listening := true
var _save_elapsed := 0.0
var _selected_stage := 1
var _specimen_index := 0
var _pending_source := {}
var _new_game_confirmed := false
var quiz: Dictionary = {}
var _pending_question: Dictionary = {}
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
var _question_generation := 0
var _audio_blocks_choices := false
var _prompt_after_answer := false
var _shop_choice: String = "sling"
var _shop_status: String = ""
var _upgrade_open := false
var _required_upgrade := false
var _resume_listening := false
var _battle_paused := false
var _prior_focus: Control
var _session_modal := ""
var _session_overlay: PauseOverlay
var _session_focus: Control
var _session_focus_was_visible := false
var _battle_navigation: HBoxContainer
var _speed_index := 0
var _speed_button: Button
# Delay the result until final hit/reward feedback is visible. Boss collapse
# also uses this hold if a result is delivered without a final kill event.
var _boss_clear_delay := 0.0
var _last_wave_reward := 0
var _unlocked_preview: Array[Dictionary] = []
var _pending_levels: Array[Dictionary] = []
var _preview_level := 1
var _word_only := false

var _hud_wave: Label
var _hud_wall: Label
var _hud_coins: Label
var _hud_kills: Label
var _hud_study: Label
var _study_bar: ProgressBar
var _pause_button: Button
var _pause_overlay: PauseOverlay
var _resume_button: Button
var _barricade_panel: PanelContainer
var _barricade_info: Label
var _weapons: Array[Button] = []
var _ammo_bar: ProgressBar
var _supply_button: Button
var _weapon_styles: Dictionary = {}
var _answer_buttons: Array[Button] = []
var _answer_grid: GridContainer
var _dock_frame: PanelContainer
var _dock_idle: VBoxContainer
var _dock_quiz: VBoxContainer
var _dock_stats: VBoxContainer
var _inspected_weapon := ""
var _stats_title: Label
var _stats_grid: GridContainer
var _stats_labels := {}
var _stats_values := {}
var _stats_detail: Label
var _spend_upgrade: Button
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
	_stage_store = StageStore.new(stage_save_path)
	if not stage_save_path.is_empty():
		_saved_progress = _stage_store.load_progress()
	_wordbooks = WordbookStore.new(wordbooks_path)
	_build_ui()
	resized.connect(_layout_quiz_and_weapons)
	_layout_quiz_and_weapons()
	_load_preferences()
	_reset_run()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and battle != null and battle.phase != "ready":
		_save_checkpoint()


func _save_preferences() -> void:
	if stage_save_path.is_empty():
		return
	var config := ConfigFile.new()
	for key in ["effects_on", "music_on", "motion_reduced", "_speed_index", "_listening"]:
		config.set_value("options", key, get(key))
	config.save(stage_save_path + ".cfg")


func _load_preferences() -> void:
	var config := ConfigFile.new()
	if stage_save_path.is_empty() or config.load(stage_save_path + ".cfg") != OK:
		return
	_listening = config.get_value("options", "_listening", true)
	_speed_index = clampi(config.get_value("options", "_speed_index", 0), 0, BATTLE_SPEEDS.size() - 1)
	_speed_button.text = _speed_caption()
	var effects: bool = config.get_value("options", "effects_on", true)
	var music: bool = config.get_value("options", "music_on", true)
	var motion: bool = config.get_value("options", "motion_reduced", false)
	if effects != effects_on:
		_toggle_effects()
	if music != music_on:
		_toggle_music()
	if motion != motion_reduced:
		_toggle_motion()


func _toggle_listening() -> void:
	_listening = not _listening
	bank.listening_enabled = _listening
	_save_preferences()


func _exit_tree() -> void:
	# This scene is the pause owner only if it actually stopped the tree.
	if _battle_paused or not _session_modal.is_empty():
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
	_style_button(control, kind)
	control.pressed.connect(action)
	if menu_click:
		control.pressed.connect(_play_menu_click)
	return control


func _style_button(control: Button, kind: String) -> void:
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		if kind == "unowned":
			control.add_theme_color_override(state, MUTED)
		elif control.has_theme_color_override(state):
			control.remove_theme_color_override(state)
	if kind == "purchase":
		control.add_theme_stylebox_override("normal", _style(GOLD, Color("#ffcf8e")))
		control.add_theme_stylebox_override("hover", _style(Color("#ffce83"), Color("#fff0cc")))
		control.add_theme_stylebox_override("pressed", _style(Color("#e89539"), GOLD))
		control.add_theme_stylebox_override("disabled", _style(Color("#131d2e"), EDGE))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			control.add_theme_color_override(state, Color("#261907"))
		control.add_theme_color_override("font_disabled_color", DISABLED_INK)
		return
	if kind == "unowned":
		var face := _style(Color("#1b2028"), Color("#46505b"))
		for state in ["normal", "hover", "pressed", "disabled"]:
			control.add_theme_stylebox_override(state, face)
		var outline := _style(Color.TRANSPARENT, MUTED)
		outline.set_border_width_all(2)
		control.add_theme_stylebox_override("focus", outline)
		control.add_theme_color_override("font_color", MUTED)
		control.self_modulate = Color("#c4c9cf")
		return
	control.self_modulate = Color.WHITE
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
	_battle_navigation = _hbox(7)
	_battle_navigation.name = "BattleNavigation"
	field.add_child(_battle_navigation)
	_battle_navigation.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_battle_navigation.offset_left = -521
	_battle_navigation.offset_right = -12
	_battle_navigation.offset_top = 12
	_battle_navigation.offset_bottom = 64
	_speed_button = _button(_speed_caption(), _cycle_battle_speed)
	_speed_button.name = "CycleBattleSpeed"
	_speed_button.add_theme_font_size_override("font_size", 17)
	_battle_navigation.add_child(_speed_button)
	_add_study_navigation(_battle_navigation)
	_pause_button = _button(UI.text("일시정지"), _pause_battle, "normal", false)
	_pause_button.name = "PauseBattle"
	_pause_button.tooltip_text = UI.text("전투와 문제 풀이를 멈춥니다. (Esc)")
	_pause_button.add_theme_font_size_override("font_size", 17)
	_pause_button.custom_minimum_size.y = 52
	_battle_navigation.add_child(_pause_button)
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

	var controls := _hbox(7)
	layout.add_child(controls)
	_supply_button = _button("", _open_supply, "strong", false)
	_supply_button.name = "SharedAmmo"
	_supply_button.add_theme_color_override("font_disabled_color", INK)
	controls.add_child(_supply_button)
	_ammo_bar = _meter(GOOD, 6.0)
	_supply_button.add_child(_ammo_bar)
	_ammo_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_ammo_bar.offset_left = 14
	_ammo_bar.offset_right = -14
	_ammo_bar.offset_top = -11
	_ammo_bar.offset_bottom = -5
	for id in WEAPONS:
		var weapon_control := _button("", _weapon_pressed.bind(id), "normal", false)
		weapon_control.custom_minimum_size.y = 76
		weapon_control.icon = load("res://assets/icons/%s.svg" % id) as Texture2D
		weapon_control.add_theme_constant_override("icon_max_width", 38)
		controls.add_child(weapon_control)
		_weapons.append(weapon_control)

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
	_idle_title = _label("", 24, GOLD)
	_idle_status = _label("", 18, MUTED)
	_idle_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_idle.add_child(_idle_title)
	_dock_idle.add_child(_idle_status)

	_build_weapon_dock(dock_contents)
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

	_combat_overlay = _make_screen_overlay(_game_screen)
	_build_pause_overlay()
	_build_session_overlay()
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


func _build_session_overlay() -> void:
	_session_overlay = PauseOverlay.new()
	_session_overlay.name = "BattleSessionModal"
	_session_overlay.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_session_overlay.resume_requested.connect(_close_session_modal)
	_game_screen.add_child(_session_overlay)
	_session_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_session_overlay.hide()


func _add_study_navigation(row: Container) -> void:
	var wordbook := _button(UI.text("단어장"), _open_battle_wordbook, "normal", false)
	wordbook.name = "OpenBattleWordbook"
	var main_menu := _button(UI.text("메인으로"), _request_main_menu, "normal", false)
	main_menu.name = "ReturnToMain"
	for button in [wordbook, main_menu]:
		button.add_theme_font_size_override("font_size", 17)
		button.custom_minimum_size.y = 52
		row.add_child(button)


func _open_session_modal(mode: String) -> CenterContainer:
	if get_tree().paused or battle.phase == "ready":
		return null
	_session_focus = get_viewport().gui_get_focus_owner()
	_session_focus_was_visible = _session_focus != null and _session_focus.has_focus(true)
	_session_modal = mode
	_play_menu_click()
	var dimmer := ColorRect.new()
	dimmer.color = Color("#0b1224db")
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_session_overlay.add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_session_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_session_overlay.show()
	get_tree().paused = true
	return center


func _close_session_modal(restore_focus := true) -> void:
	if _session_modal.is_empty():
		return
	_session_modal = ""
	_session_overlay.hide()
	for child in _session_overlay.get_children():
		_session_overlay.remove_child(child)
		child.queue_free()
	get_tree().paused = false
	_music.stream_paused = not music_on
	_boss_music.stream_paused = not music_on
	if restore_focus and is_instance_valid(_session_focus) and _session_focus.is_visible_in_tree():
		_session_focus.grab_focus(not _session_focus_was_visible)
	_session_focus = null


func _open_battle_wordbook() -> void:
	var center := _open_session_modal("wordbook")
	if center == null:
		return
	var review := WordbookMenu.new()
	review.setup_review(bank)
	review.back_requested.connect(_close_session_modal)
	center.add_child(review)
	var close := review.find_child("CloseBattleWordbook", true, false) as Button
	close.grab_focus()


func _request_main_menu() -> void:
	if battle.phase == "ready" or get_tree().paused:
		return
	if battle.phase != "wave":
		_save_checkpoint()
		_reset_run()
		return
	var center := _open_session_modal("leave")
	if center == null:
		return
	var panel := _panel(SURFACE, GOLD, 16)
	panel.custom_minimum_size.x = 540
	center.add_child(panel)
	var body := _vbox(13)
	panel.add_child(body)
	body.add_child(_label(UI.text("메인으로 나갈까요?"), 31, GOLD))
	var warning := _label(UI.text("현재 전투와 획득한 보상을 저장합니다. 이어서 하면 이 지점에서 계속합니다."), 20)
	warning.name = "WaveRestartWarning"
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(warning)
	var actions := _hbox(10)
	body.add_child(actions)
	var cancel := _button(UI.text("취소"), _close_session_modal, "normal", false)
	cancel.name = "CancelBattleExit"
	actions.add_child(cancel)
	var confirm := _button(UI.text("메인으로"), _confirm_battle_exit, "strong", false)
	confirm.name = "ConfirmBattleExit"
	actions.add_child(confirm)
	cancel.grab_focus()


func _confirm_battle_exit() -> void:
	if _session_modal != "leave":
		return
	_save_checkpoint()
	_close_session_modal(false)
	_reset_run()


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
	bank.listening_enabled = _listening
	_active_source = source.duplicate(true)
	_menu_page = "home"
	_menu_notice = ""
	_checkpoint_notice = ""
	_upgrade_open = false
	_required_upgrade = false
	_resume_listening = false
	_boss_clear_delay = 0.0
	_last_wave_reward = 0
	field.reset_feedback()
	_word_only = false
	_pending_levels.clear()
	_unlocked_preview.clear()
	_shop_choice = "sling"
	_inspected_weapon = ""
	_shop_status = ""
	_phase_seen = ""
	_status = UI.text("공용 탄약고를 누르면 보급 문제가 열려요.")
	_discard_quiz()
	_refresh()


func _make_bank_for(source: Dictionary) -> DefenseQuizBank:
	var new_bank := DefenseQuizBank.new()
	var rows: Array = source.get("entries", [])
	if not rows.is_empty() and not new_bank.set_custom_words(rows):
		return null
	return new_bank


func _start_with_wordbook(book: Dictionary) -> void:
	if battle.phase != "ready" or book.get("entries", []).is_empty():
		return
	if _make_bank_for(book) == null:
		_menu_notice = UI.text("사용할 수 있는 단어와 뜻이 각각 4개 이상 있어야 합니다.")
		_open_menu_page("home")
		return
	_request_new_run(book)


func _request_new_run(source := {}) -> void:
	_pending_source = source
	if not _saved_progress.get("checkpoint", {}).is_empty():
		_open_menu_page("replace")
	else:
		_new_run()


func _new_run() -> void:
	if _pending_source.is_empty():
		_reset_run()
	else:
		_activate_run(DefenseBattle.new(), _make_bank_for(_pending_source), _pending_source)
	_pending_source = {}
	_new_game_confirmed = true
	_begin_wave()


func _continue_saved_game(number := 0, survival := false) -> void:
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	var next := DefenseBattle.new()
	var source: Dictionary = checkpoint.get("source", _active_source)
	var new_bank := _make_bank_for(source)
	if not checkpoint.is_empty() and (new_bank == null or not _stage_store.restore(checkpoint, next, new_bank)):
		_menu_notice = UI.text("저장된 진행 상황을 불러올 수 없습니다.")
		_open_menu_page("home")
		return
	var restart := number > 0 or next.phase == "lost" or survival
	if restart:
		if not next.start_stage(number if number > 0 else next.stage_number(), survival or (number == 0 and next.endless)):
			return
	elif checkpoint.is_empty():
		return
	_activate_run(next, new_bank, source)
	_last_wave_reward = next.last_reward
	_checkpoint_notice = UI.text("저장한 진행 상황을 불러왔어요.")
	if battle.phase == "wave":
		field.prepare_wave_art(battle.wave_enemy_kinds())
		_status = UI.text("좀비를 처치하면 경험치를 얻어요.") if restart else _checkpoint_notice
	var question: Dictionary = checkpoint.get("question", {})
	if not question.is_empty() and question.mode in Course.supply_modes(_listening):
		if not Course.is_vietnamese() and checkpoint.quiz.listening_enabled != _listening:
			bank.resume_mode(question.mode)
		if restart or battle.phase != "wave" or checkpoint.get("question_hidden", false):
			_pending_question = question.duplicate(true)
		else:
			_show_question(false, question)
	if restart:
		_save_checkpoint()
	else:
		field.restore_flight(battle.projectiles_in_flight())
		_pending_levels.assign(checkpoint.get("levels", []))
		if not _pending_levels.is_empty():
			_present_level()
	_refresh()
	_refresh_overlay()


func _save_checkpoint() -> void:
	if _stage_store == null or battle.phase == "ready":
		return
	_save_elapsed = 0.0
	var checkpoint := _stage_store.capture_checkpoint(battle, bank, _active_source)
	if checkpoint.is_empty():
		return
	var question := _pending_question if quiz.is_empty() else quiz
	if not question.is_empty():
		checkpoint.question = question.duplicate(true)
		# Wave-end events save before the dock closes.
		if quiz.is_empty() or battle.phase != "wave":
			checkpoint.question_hidden = true
	checkpoint.levels = _pending_levels.duplicate(true)
	if _required_upgrade:
		var current := {"level": _preview_level, "words": _unlocked_preview.duplicate(true)}
		if _word_only:
			current.word_only = true
		checkpoint.levels.push_front(current)
	_saved_progress = StageStore.progress(checkpoint)
	if stage_save_path.is_empty():
		return
	_checkpoint_notice = UI.text("진행 상황을 저장했어요.") if _stage_store.persist_checkpoint(checkpoint) else UI.text("진행 상황을 저장하지 못했어요.")


func _process(delta: float) -> void:
	if battle == null or _battle_paused or not _session_modal.is_empty():
		return
	_update_music_mix(delta)
	# There is no simulation to advance on these screens. Their input callbacks
	# update the UI without repeatedly rebuilding labels on slower devices.
	if battle.phase == "ready" or _upgrade_open:
		return
	var step_time := minf(delta, 0.08)
	if _boss_clear_delay > 0.0:
		_boss_clear_delay = maxf(0.0, _boss_clear_delay - step_time)
		if _boss_clear_delay <= 0.0:
			if _pending_levels.is_empty():
				_refresh_overlay()
			else:
				_present_level()
	var battle_time := step_time * BATTLE_SPEEDS[_speed_index]
	if battle.phase == "wave":
		battle.play_seconds += delta
		_save_elapsed += delta
	battle.step(battle_time, battle_time)
	_deliver_events()
	if _save_elapsed >= 5.0 and battle.phase == "wave":
		_save_checkpoint()
	_refresh()


func _refresh() -> void:
	var in_menu := battle.phase == "ready"
	_menu_screen.visible = in_menu
	_game_screen.visible = not in_menu
	_overlay = _menu_overlay if in_menu else _combat_overlay
	_hud_wave.text = UI.text("%s\n웨이브 %d/%d") % [Campaign.time_for(battle.stage_number()), battle.stage_wave(), battle.stage_limit()]
	if battle.endless:
		_hud_wave.text = UI.text("무한 생존") + "\n" + UI.text("%d웨이브") % battle.wave
	_hud_wall.text = UI.text("성벽 %d / %d") % [battle.wall_hp, battle.max_wall_hp]
	_hud_coins.text = UI.text("코인 %s") % _format_coins(battle.coins)
	_hud_kills.text = UI.text("남은 적 %d") % battle.remaining_enemies() if battle.phase == "wave" else UI.text("격퇴 %d") % battle.kills
	_hud_study.text = UI.text("전투 Lv.%d  ·  %d/%d XP") % [battle.study_level, battle.xp, battle.xp_needed()]
	_study_bar.max_value = maxi(1, battle.xp_needed())
	_study_bar.value = battle.xp
	if battle.study_level >= DefenseBattle.max_level():
		_hud_study.text = "Lv.%d  ·  MAX" % battle.study_level
		_study_bar.value = _study_bar.max_value
	_battle_navigation.visible = battle.phase == "wave" and not _upgrade_open
	_pause_button.disabled = _upgrade_open
	field.set_battle_state(battle)
	field.sync_projectile_flight(battle.projectiles_in_flight())
	field.set_emplacements(battle.weapons, battle.ammo, {
		"bow": battle.weapon_cooldown_progress("bow"),
		"sling": battle.weapon_cooldown_progress("sling"),
		"crossbow": battle.weapon_cooldown_progress("crossbow"),
	})
	_refresh_barricade()

	var capacity := battle.ammo_capacity()
	if battle.phase != "wave" or _upgrade_open:
		_inspected_weapon = ""
	var can_supply := battle.ammo < capacity if quiz.is_empty() else not _inspected_weapon.is_empty()
	_supply_button.disabled = battle.phase != "wave" or _upgrade_open or not can_supply
	_supply_button.text = UI.text("공용 탄약고\n보급  ·  %d / %d") % [battle.ammo, capacity]
	_supply_button.tooltip_text = UI.text("정답 한 개로 최대 %d발 보급") % DefenseBattle.reload_amount(capacity)
	_ammo_bar.max_value = capacity
	_ammo_bar.value = battle.ammo
	_idle_title.text = UI.text("탄약이 없어요. 공용 탄약고를 눌러 보급하세요.") if battle.ammo <= 0 else UI.text("정답을 맞히면 공용 탄약고가 10% 채워져요.")
	for i in WEAPONS.size():
		_refresh_weapon(i)
	_idle_status.text = _status
	_set_quiz_dock(not quiz.is_empty())
	if not quiz.is_empty():
		_refresh_supply_preview()

	if _required_upgrade:
		return
	if battle.phase != _phase_seen:
		_phase_seen = battle.phase
		if battle.phase in ["stage_clear", "won", "lost"] and not battle.endless:
			var next := battle.stage_number() + (1 if battle.phase == "stage_clear" else 0)
			_selected_stage = mini(next, battle.unlocked_stage())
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
	var caption := ""
	if level == 0:
		caption = UI.text("정비소  ·  %s코인") % _format_coins(battle.get_cost(id))
	var ammo_out := false
	if level > 0:
		ammo_out = battle.ammo <= 0
		caption = UI.text("사거리 %d%%") % roundi(100.0 * battle.weapon_reach(id) / DefenseBattle.SPAWN_REACH)
	var control := _weapons[index]
	var name_text := UI.text(WEAPON_NAMES[id])
	if level == 0:
		name_text += "  ·  " + UI.text("미보유")
	if id == "bow" and bool(gear["fire_arrow"]):
		name_text = UI.text("불화살 활")
	control.text = ("%s  ·  Lv.%d" % [name_text, level] if level > 0 else name_text) + "\n" + caption
	control.tooltip_text = UI.text("무기 능력치") + "\n" + UI.text("사거리 %d%%  ·  공격력 %.2f") % [
		roundi(100.0 * battle.weapon_reach(id) / DefenseBattle.SPAWN_REACH), battle.weapon_damage(id)]
	control.disabled = battle.phase != "wave" or _upgrade_open
	var kind := "normal"
	if id == _inspected_weapon:
		kind = "strong"
	elif level == 0:
		kind = "unowned"
	elif ammo_out:
		kind = "empty"
	if _weapon_styles.get(id) == kind:
		return
	_weapon_styles[id] = kind
	_style_button(control, kind)
	if kind == "empty":
		control.add_theme_color_override("font_color", BAD)
		control.add_theme_stylebox_override("normal", _style(Color("#4b262b"), BAD))


func _set_quiz_dock(active: bool) -> void:
	if _dock_frame == null:
		return
	var available := battle.phase == "wave" and not _upgrade_open
	_dock_stats.visible = available and not _inspected_weapon.is_empty()
	_dock_idle.visible = available and not _dock_stats.visible and not active
	_dock_quiz.visible = available and not _dock_stats.visible and active


func _layout_quiz_and_weapons() -> void:
	var portrait := size.y > size.x
	var columns := 2 if portrait else 4
	if _stats_grid.columns != columns:
		_stats_grid.columns = columns
		_stats_title.add_theme_font_size_override("font_size", 32 if portrait else 23)
		_stats_detail.add_theme_font_size_override("font_size", 24 if portrait else 17)
		for branch in _stats_labels:
			_stats_labels[branch].add_theme_font_size_override("font_size", 28 if portrait else 17)
			_stats_values[branch].add_theme_font_size_override("font_size", 44 if portrait else 28)
	_answer_grid.columns = 1 if portrait else 2
	_answer_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL
	_answer_grid.add_theme_constant_override("v_separation", 10 if portrait else 5)
	_dock_frame.custom_minimum_size.y = maxf(440.0, size.y * 0.40) if portrait else DOCK_HEIGHT
	_supply_button.custom_minimum_size.y = clampf(size.y * 0.08, 128.0, 176.0) if portrait else 76.0
	for weapon in _weapons:
		weapon.custom_minimum_size.y = _supply_button.custom_minimum_size.y
	for answer in _answer_buttons:
		answer.custom_minimum_size.y = 64.0 if portrait else 39.0
		answer.size_flags_vertical = Control.SIZE_EXPAND_FILL if portrait else Control.SIZE_FILL


func _refresh_supply_preview() -> void:
	var rounds := battle.reload_preview()
	_quiz_supply.text = UI.text("·  정답 시 +%d발") % rounds


func _build_weapon_dock(parent: Control) -> void:
	_dock_stats = _vbox(8)
	_dock_stats.name = "WeaponDetails"
	parent.add_child(_dock_stats)
	_dock_stats.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header := _hbox()
	_dock_stats.add_child(header)
	_stats_title = _label("", 23, GOLD)
	_stats_title.name = "WeaponStats"
	_stats_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_stats_title)
	_spend_upgrade = _button("", _open_upgrade, "strong")
	_spend_upgrade.size_flags_horizontal = Control.SIZE_SHRINK_END
	header.add_child(_spend_upgrade)
	var close := _button(UI.text("닫기"), _close_weapon_stats)
	close.name = "CloseWeaponStats"
	close.custom_minimum_size.x = 100
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	header.add_child(close)
	_stats_grid = GridContainer.new()
	_stats_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_grid.add_theme_constant_override("h_separation", 8)
	_stats_grid.add_theme_constant_override("v_separation", 8)
	_dock_stats.add_child(_stats_grid)
	for branch: String in DefenseBattle.COMMON_BRANCHES:
		var card := _panel(SURFACE, EDGE, 10)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_stats_grid.add_child(card)
		var body := _vbox(2)
		body.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(body)
		var title := _label("", 16, HINT)
		title.name = "Stat_" + branch
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var value := _label("", 28, GOOD if branch == "capacity" else INK)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(title)
		body.add_child(value)
		_stats_labels[branch] = title
		_stats_values[branch] = value
	_stats_detail = _label("", 17, HINT)
	_stats_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dock_stats.add_child(_stats_detail)


func _weapon_pressed(weapon: String) -> void:
	if _battle_paused or not _session_modal.is_empty() or battle.phase != "wave" or _upgrade_open:
		return
	_play_menu_click()
	if weapon == _inspected_weapon:
		_close_weapon_stats()
		return
	_inspected_weapon = weapon
	var gear: Dictionary = battle.weapons[weapon]
	_stats_title.text = UI.text(WEAPON_NAMES[weapon]) + (" Lv.%d" % gear.level if gear.level > 0 else "  ·  " + UI.text("미보유"))
	_spend_upgrade.visible = battle.upgrade_points > 0 and gear.level > 0 and _can_spend_upgrade()
	_spend_upgrade.text = UI.text("강화 %d점") % battle.upgrade_points
	for branch: String in DefenseBattle.COMMON_BRANCHES:
		var rank := battle.upgrade_rank(weapon, branch)
		_stats_labels[branch].text = "%s   %d/%d" % [UI.text(BRANCH_NAMES[branch]), rank, DefenseBattle.RANK_CAPS[branch]]
		_stats_values[branch].text = _upgrade_value(weapon, branch, rank)
	var ability: String = DefenseBattle.SPECIAL_ABILITIES[weapon]
	if gear.level == 0:
		_stats_detail.text = UI.text("웨이브 사이 정비소에서 구매하세요.")
	elif gear[ability]:
		var branch: String = DefenseBattle.SPECIAL_BRANCHES[weapon]
		_stats_detail.text = "%s  ·  %s     %s  ·  %s" % [UI.text(WEAPON_NAMES[ability]), _ability_value(ability, gear.extra),
			UI.text(BRANCH_NAMES[branch]), _upgrade_value(weapon, branch, gear[branch])]
	else:
		_stats_detail.text = "%s  ·  %s     %s" % [UI.text(WEAPON_NAMES[ability]), UI.text("미보유"), UI.text(ABILITY_HINTS[ability])]
	_refresh()


func _close_weapon_stats() -> void:
	_inspected_weapon = ""
	_refresh()


func _open_supply() -> void:
	if _battle_paused or not _session_modal.is_empty() or battle.phase != "wave" or _upgrade_open:
		return
	if not quiz.is_empty():
		if not _inspected_weapon.is_empty():
			_play_menu_click()
			_close_weapon_stats()
		return
	if battle.reload_preview() <= 0:
		_status = UI.text("공용 탄약고가 가득 찼어요.")
		return
	_inspected_weapon = ""
	_play_menu_click()
	_show_question(false, _pending_question)


func _quiz_header() -> void:
	_quiz_step.text = UI.text("공용 보급  ·  %s") % quiz["mode_name"]


func _show_question(continuing := false, restored := {}) -> void:
	if not continuing:
		_stop_voice()
		_quiz_feedback.text = ""
	quiz = bank.make_supply_question() if restored.is_empty() else restored.duplicate(true)
	_pending_question = {}
	if quiz.is_empty():
		_status = UI.text("출제할 단어를 찾지 못했어요.")
		_discard_quiz()
		return
	_quiz_header()
	_quiz_prompt.text = str(quiz["prompt"])
	_quiz_context.text = str(quiz.get("context", ""))
	_quiz_context.visible = not _quiz_context.text.is_empty()
	var listening := _has_listening_prompt()
	_quiz_replay.text = UI.text("다시 듣기" if listening else "발음 듣기")
	var pronunciation := str(quiz.get("word_audio", ""))
	_quiz_replay.visible = listening or (quiz.mode in ["meaning", "tone"] and not pronunciation.is_empty() \
		and ResourceLoader.exists(pronunciation, "AudioStream"))
	_quiz_cancel.disabled = false
	_clear_answer_controls()
	var options: Array = quiz["options"]
	for i in options.size():
		var item := _button(String.chr(65 + i) + "  " + str(options[i]), _answer_pressed.bind(i, _question_generation), "normal", false)
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.add_theme_font_size_override("font_size", ANSWER_FONT_SIZE)
		if OS.has_feature("mobile"):
			# The emulated mouse stays at the last touch position on mobile.
			item.add_theme_stylebox_override("hover", item.get_theme_stylebox("normal"))
		item.tooltip_text = str(options[i])
		_answer_grid.add_child(item)
		_answer_buttons.append(item)
	_layout_quiz_and_weapons()
	if listening:
		if continuing and _voice_is_answer:
			_prompt_after_answer = true
		else:
			_play_question_audio(not continuing)
	_refresh()


func _clear_answer_controls() -> void:
	# Reusing an input control can carry a held press/focus into the next quiz.
	# A detached generation cannot claim an answer even if its callback arrives late.
	_question_generation += 1
	for button in _answer_buttons:
		button.release_focus()
		_answer_grid.remove_child(button)
		button.queue_free()
	_answer_buttons.clear()


func _answer_pressed(index: int, generation := -1) -> void:
	if (generation >= 0 and generation != _question_generation) or _battle_paused or not _session_modal.is_empty() \
		or quiz.is_empty() or not _inspected_weapon.is_empty() or _audio_blocks_choices or _upgrade_open or battle.phase != "wave":
		return
	var options: Array = quiz["options"]
	if index < 0 or index >= options.size():
		return
	var correct := index == int(quiz["answer_index"])
	var spoken := str(quiz.get("word_audio", ""))
	bank.record(quiz, correct)
	_stop_voice()
	field.play_interface_feedback(correct)
	if correct:
		var rounds := battle.reload_ammo()
		_quiz_feedback.add_theme_color_override("font_color", GOOD)
		_quiz_feedback.text = UI.text("탄약 +%d발") % rounds
		_status = _quiz_feedback.text
	else:
		_quiz_feedback.add_theme_color_override("font_color", BAD)
		_quiz_feedback.text = UI.text("오답  ·  정답은 %s") % quiz["hint"]
	_play_voice(spoken, true)
	if correct and battle.reload_preview() == 0:
		_discard_quiz(true)
	else:
		_show_question(true)
	# At the level cap there will be no more level-up events to introduce words.
	if correct and battle.study_level == DefenseBattle.max_level() and bank.uses_practice_pacing():
		var opened := bank.unlock_practiced(battle.study_level)
		if not opened.is_empty():
			_pending_levels.append({"level": battle.study_level, "words": opened, "word_only": true})
	_deliver_events()
	_refresh()


func _close_quiz(keep_answer_voice := false) -> void:
	if _required_upgrade or quiz.is_empty():
		return
	var unanswered := quiz
	_discard_quiz(keep_answer_voice)
	_pending_question = unanswered
	if battle.phase == "wave":
		_save_checkpoint()
		_refresh()


func _discard_quiz(keep_answer_voice := false) -> void:
	_pending_question = {}
	quiz = {}
	_clear_answer_controls()
	_prompt_after_answer = false
	if not keep_answer_voice or not _voice_is_answer:
		_stop_voice()
	_set_quiz_dock(false)


func _has_listening_prompt() -> bool:
	return not str(quiz.get("audio", "")).is_empty()


func _replay_question() -> void:
	if quiz.is_empty() or not _inspected_weapon.is_empty() or not _quiz_replay.visible or _battle_paused or _upgrade_open or not _session_modal.is_empty() or battle.phase != "wave":
		return
	if _has_listening_prompt():
		_play_question_audio(true)
	else:
		_play_voice(str(quiz.word_audio))


func _play_question_audio(block_choices: bool) -> void:
	if quiz.is_empty():
		return
	_prompt_after_answer = false
	_audio_blocks_choices = block_choices
	for item in _answer_buttons:
		item.disabled = block_choices
	if not _play_voice(str(quiz["audio"])):
		_quiz_context.text = UI.text("음성을 불러오지 못했어요. 다시 듣기를 눌러 주세요.")
		_quiz_context.show()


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
		for item in _answer_buttons:
			item.disabled = false
	if _prompt_after_answer and not _upgrade_open:
		_play_question_audio(false)


func _stop_voice() -> void:
	_prompt_after_answer = false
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
	var events := battle.drain_events()
	var has_kill := events.any(func(event: Dictionary) -> bool: return event.get("type") == "kill")
	for event in events:
		if event.get("type") == "level_up":
			# Unlock now, before a wave-end checkpoint, even for multiple kills in one frame.
			_pending_levels.append({"level": event["level"], "words": bank.unlock_practiced(int(event.level))})
		elif event.get("type") == "wave_end":
			_last_wave_reward = int(event["coins"])
			_save_checkpoint()
			if has_kill:
				# Do not cover the last kill's coin reward with the result panel.
				_boss_clear_delay = DefenseBattleView.COIN_FLOAT_SECONDS
			elif not Campaign.boss_for_wave(battle.wave, battle.endless).is_empty():
				# Keep the board visible until the last boss has finished collapsing.
				_boss_clear_delay = 0.86
		elif event.get("type") == "spawn" and DefenseBattle.is_boss_kind(str(event.get("kind"))):
			_status = UI.text("보스 등장 · %s") % UI.text(DefenseBattle.enemy_name(str(event["kind"])))
		elif event.get("type") == "barricade_broken":
			_status = UI.text("바리케이드가 부서졌어요. 정비소에서 수리하세요.")
		elif event.type == "lost":
			_save_checkpoint()
		field.consume_event(event)
	if not _pending_levels.is_empty() and not _upgrade_open and _boss_clear_delay <= 0.0 and battle.phase != "lost":
		_present_level()
		_save_checkpoint()


func _present_level() -> void:
	var reward: Dictionary = _pending_levels.pop_front()
	_preview_level = reward["level"]
	_word_only = reward.get("word_only", false)
	_unlocked_preview.assign(reward["words"])
	if _upgrade_open:
		_required_upgrade = true
		_refresh_overlay()
	else:
		_open_upgrade_panel(true)


func _refresh_barricade() -> void:
	_barricade_panel.visible = not battle.barriers.is_empty()
	var parts := PackedStringArray()
	for row in battle.barriers:
		parts.append("%d/%d" % [row.hp, DefenseBattle.BARRIER_HP[row.level]])
	var value := UI.text("바리케이드") + "  " + " · ".join(parts)
	if _barricade_info.text != value:
		_barricade_info.text = value
		_barricade_panel.call_deferred("reset_size")


func _begin_wave() -> void:
	if _upgrade_open or _boss_clear_delay > 0.0 or _menu_page != "home":
		return
	if battle.phase == "ready" and not _saved_progress.get("checkpoint", {}).is_empty() and _active_source.id == "default" and not _new_game_confirmed:
		_request_new_run()
		return
	_new_game_confirmed = false
	var started := battle.start_stage(_selected_stage) if battle.phase == "stage_clear" else battle.begin_next_wave()
	if started:
		field.prepare_wave_art(battle.wave_enemy_kinds())
		_save_checkpoint()
		_unlocked_preview.clear()
		_status = UI.text("좀비를 처치하면 경험치를 얻어요.")
		_overlay.hide()
		_refresh()


func _open_upgrade() -> void:
	if battle.phase != "wave" or _upgrade_open or battle.upgrade_points <= 0:
		return
	if not _inspected_weapon.is_empty():
		_shop_choice = _inspected_weapon
	_open_upgrade_panel(false)
	_refresh()


func _open_armory() -> void:
	if battle.phase not in ["intermission", "stage_clear"] or _upgrade_open or _boss_clear_delay > 0.0:
		return
	_upgrade_open = true
	_shop_status = ""
	_refresh_overlay()


func _open_upgrade_panel(required: bool) -> void:
	_upgrade_open = true
	_required_upgrade = required
	_shop_status = ""
	if _shop_choice not in AUTOMATIC_WEAPONS or int(battle.weapons[_shop_choice]["level"]) == 0:
		_shop_choice = "sling"
	_resume_listening = _has_listening_prompt() and not _voice_is_answer and (_voice_playing or _audio_blocks_choices)
	if not _voice_is_answer:
		var was_blocking := _audio_blocks_choices
		_stop_voice()
		_audio_blocks_choices = was_blocking
	_refresh_overlay()


func _close_upgrade() -> void:
	if not _upgrade_open or _required_upgrade:
		return
	if not _pending_levels.is_empty():
		_present_level()
		return
	_upgrade_open = false
	_overlay.hide()
	if _resume_listening or (_prompt_after_answer and not _voice_is_answer):
		_play_question_audio(_audio_blocks_choices)
	elif not _voice_is_answer:
		_stop_voice()
	_resume_listening = false
	_refresh()
	if battle.phase in ["intermission", "stage_clear", "won"] and _boss_clear_delay <= 0.0:
		_refresh_overlay()


func _open_menu_page(page: String) -> void:
	if battle.phase == "intermission":
		if page not in ["home", "stages"] or _upgrade_open:
			return
		if page == "stages":
			_selected_stage = battle.stage_number()
	elif battle.phase != "ready" or page not in ["home", "options", "credits", "stages", "wordbooks", "bestiary", "replace"]:
		return
	elif page == "stages":
		_selected_stage = _frontier()
	_menu_page = page
	_refresh_overlay()


func _checkpoint_line(checkpoint: Dictionary) -> String:
	if checkpoint.get("phase") == "won":
		return UI.text("엔딩 다시 보기")
	if checkpoint.get("current", {}).get("endless", false):
		return UI.text("무한 생존") + " · " + (UI.text("다시 도전") if checkpoint.phase == "lost" else UI.text("%d웨이브") % checkpoint.current.wave)
	var time := Campaign.time_for(checkpoint.stage)
	if checkpoint.get("phase") == "lost":
		return UI.text("다시 도전") + " · " + time
	if checkpoint.get("phase", "") == "stage_clear":
		return UI.text("이어서 하기  ·  %s 클리어") % time
	return UI.text("이어서 하기  ·  %s  ·  웨이브 %d/%d") % [
		time, int(checkpoint["stage_wave"]), int(checkpoint["wave_count"])]


func _show_home_menu() -> void:
	_overlay_body.add_child(_label("Word Zombie Defence", 44))
	_overlay_body.add_child(_label(UI.text("%s  ·  %s ~ 다음 날 %s  ·  %d웨이브") % [
		Course.label(), Campaign.time_for(1), Campaign.time_for(Campaign.STAGES), DefenseBattle.total_waves()], 19, HINT))
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	if checkpoint.get("phase", "") in RESUMABLE_PHASES:
		var resume := _button(_checkpoint_line(checkpoint), _continue_saved_game, "strong")
		resume.name = "ContinueGame"
		_overlay_body.add_child(resume)
		var source: Dictionary = checkpoint.get("source", {})
		_overlay_body.add_child(_label(UI.text("저장한 단어장  ·  %s") % source.get("name", UI.text("기본 단어장")), 16, MUTED))
	var start := _button(UI.text("새 게임"), _request_new_run, "strong" if not _overlay_body.has_node("ContinueGame") else "normal", false)
	start.name = "NewGame"
	start.custom_minimum_size.y = 54
	_overlay_body.add_child(start)
	var menu := _hbox(8)
	_overlay_body.add_child(menu)
	for link in [[UI.text("내 단어장"), "wordbooks", "WordbooksMenu"], [UI.text("스테이지 선택"), "stages", "StagesMenu"], [UI.text("좀비 도감"), "bestiary", "BestiaryMenu"], [UI.text("옵션"), "options", "OptionsMenu"]]:
		var item := _button(link[0], _open_menu_page.bind(link[1]))
		item.name = link[2]
		menu.add_child(item)
	if checkpoint.get("clears", {}).has(str(Campaign.STAGES)):
		var survival := _button(UI.text("무한 생존  ·  최고 %d웨이브  ·  %d마리 격퇴") % [checkpoint.survival.best_wave, checkpoint.survival.endless_kills], _continue_saved_game.bind(Campaign.STAGES, true), "strong")
		survival.name = "StartSurvival"
		_overlay_body.add_child(survival)
	var record: Dictionary = _saved_progress.get("last_clear", {})
	if not record.is_empty():
		_overlay_body.add_child(_label(UI.text("최근 클리어  ·  %s  ·  %s") % [
			Campaign.time_for(record.stage), record["source_name"]], 17, GOOD))
	if not _menu_notice.is_empty():
		_overlay_body.add_child(_label(_menu_notice, 17, BAD))


func _show_options_menu() -> void:
	_overlay_body.add_child(_label(UI.text("옵션"), 37))
	var speed := _button(_speed_caption(), _change_menu_option.bind(_cycle_battle_speed))
	speed.name = "CycleMenuSpeed"
	_overlay_body.add_child(speed)
	_overlay_body.add_child(_button(UI.text("배경음  ·  %s") % (UI.text("켜짐") if music_on else UI.text("꺼짐")), _change_menu_option.bind(_toggle_music)))
	_overlay_body.add_child(_button(UI.text("효과음  ·  %s") % (UI.text("켜짐") if effects_on else UI.text("꺼짐")), _change_menu_option.bind(_toggle_effects)))
	_overlay_body.add_child(_button(UI.text("화면 흔들림  ·  %s") % (UI.text("줄임") if motion_reduced else UI.text("켜짐")), _change_menu_option.bind(_toggle_motion)))
	if not Course.is_vietnamese():
		var listening := _button(UI.text("듣기 문제") + "  ·  " + UI.text("켜짐" if _listening else "꺼짐"), _change_menu_option.bind(_toggle_listening))
		listening.name = "ToggleListening"
		_overlay_body.add_child(listening)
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


func _frontier() -> int:
	var checkpoint: Dictionary = _saved_progress.get("checkpoint", {})
	var saved := maxi(int(checkpoint.get("stage", 1)), int(checkpoint.get("unlocked_floor", 1)))
	return maxi(DefenseBattle.frontier_for(checkpoint.get("clears", {})), saved)


func _select_stage(number: int) -> void:
	_selected_stage = number
	var picker := _overlay_body.get_node_or_null("ResultTimes") as VBoxContainer
	if picker == null:
		_refresh_overlay()
		return
	# Leave the result and sunrise animation intact when changing the time.
	for child in picker.get_children():
		picker.remove_child(child)
		child.queue_free()
	_fill_result_times(picker)


func _add_time_choices(parent: Container, period: int, clears: Dictionary, frontier: int) -> void:
	var labels := Campaign.PERIOD_EN if Course.english_interface() else Campaign.PERIOD_NAMES
	var tabs := _hbox(6)
	parent.add_child(tabs)
	for i in labels.size():
		var tab := _button(labels[i], _select_stage.bind(Campaign.PERIOD_START[i]), "strong" if i == period else "normal")
		tab.name = "Period%d" % i
		tabs.add_child(tab)
	var grid := GridContainer.new()
	# Keep each hour together. The ending also needs room for the sunrise and summary.
	grid.columns = Campaign.STAGES_PER_HOUR * (2 if battle.phase == "won" else 1)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	var limit := Campaign.STAGES + 1
	if period + 1 < Campaign.PERIOD_START.size():
		limit = Campaign.PERIOD_START[period + 1]
	for number in range(Campaign.PERIOD_START[period], limit):
		var label := Campaign.time_for(number)
		if not Campaign.boss_for_wave(number * Campaign.WAVES).is_empty():
			label += "  ★"
		var cell := _button(label, _select_stage.bind(number), "strong" if number == _selected_stage else "normal")
		cell.name = "Stage%d" % number
		cell.add_theme_font_size_override("font_size", 17)
		if number != _selected_stage:
			var tint := INK if number < frontier else GOLD if number == frontier else MUTED
			cell.add_theme_color_override("font_color", GOOD if clears.has(str(number)) else tint)
		grid.add_child(cell)


func _add_stage_start(parent: Container, clears: Dictionary, frontier: int) -> void:
	var retry := clears.has(str(_selected_stage)) or (battle.phase == "lost" and _selected_stage == battle.stage_number())
	var label := UI.text("다시 도전") if retry else UI.text("전투 시작")
	if _selected_stage > frontier:
		label = UI.text("이전 시간대를 클리어하세요.")
	elif battle.phase == "intermission":
		label = UI.text("%s  ·  1웨이브부터 시작") % Campaign.time_for(_selected_stage)
	elif battle.phase != "ready":
		label = Campaign.time_for(_selected_stage) + "  ·  " + label
	var action := _begin_wave if battle.phase == "stage_clear" else _continue_saved_game.bind(_selected_stage)
	var start := _button(label, action, "strong")
	start.name = "StartStage"
	start.disabled = _selected_stage > frontier
	parent.add_child(start)


func _show_stage_menu() -> void:
	var stage := Campaign.stage(_selected_stage)
	var period := int(stage.period)
	var clears: Dictionary = _saved_progress.get("checkpoint", {}).get("clears", {})
	var frontier := _frontier()
	_add_time_choices(_overlay_body, period, clears, frontier)
	var info := _hbox(18)
	_overlay_body.add_child(info)
	var image := Specimen.preview(period)
	image.custom_minimum_size = Vector2(245, 168)
	info.add_child(image)
	var details := _vbox(7)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(details)
	details.add_child(_label("%s  ·  %s" % [stage.time, UI.text("클리어 %d회") % int(clears.get(str(_selected_stage), 0))], 21, GOLD))
	var roster := PackedStringArray()
	for kind in stage.kinds:
		if kind != stage.boss:
			roster.append(DefenseBattle.enemy_name(kind))
	var kinds := _label(", ".join(roster), 16, INK)
	kinds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(kinds)
	details.add_child(_label(UI.text("보스 없음") if stage.boss == "" else "★ " + DefenseBattle.enemy_name(stage.boss), 18, HINT))
	details.add_child(_label(UI.text("클리어 +%d코인  ·  최초 +%d코인") % [stage.clear, stage.first], 17, GOOD))
	_add_stage_start(_overlay_body, clears, frontier)
	var source: Dictionary = Course.data.get("source", {})
	if Course.english_interface() and source.has("url"):
		var reference := _credit_link(source.title, source.url, "CurriculumSource")
		reference.tooltip_text = "%s\n%s" % [source.edition, source.scope]
		_overlay_body.add_child(reference)
		_overlay_body.add_child(_label("%s  ·  %s" % [source.author, source.license], 15, MUTED))
	if battle.phase == "intermission":
		var back := _button(UI.text("방어 결과로 돌아가기"), _open_menu_page.bind("home"))
		back.name = "BackToWaveResult"
		_overlay_body.add_child(back)
	else:
		_overlay_body.add_child(_button(UI.text("메인 메뉴"), _open_menu_page.bind("home")))


func _refresh_overlay() -> void:
	for child in _overlay.get_children():
		_overlay.remove_child(child)
		child.queue_free()
	_overlay.show()
	if _boss_clear_delay > 0.0:
		_overlay.hide()
		return
	if battle.phase == "ready" and _menu_page == "wordbooks":
		var editor := WordbookMenu.new()
		editor.setup(_wordbooks)
		editor.menu_clicked.connect(_play_menu_click)
		editor.back_requested.connect(_open_menu_page.bind("home"))
		editor.start_requested.connect(_start_with_wordbook)
		_overlay.add_child(editor)
		return
	if battle.phase == "ready":
		_start_overlay_panel("MenuPanel", 810 if _menu_page in ["stages", "bestiary"] else 675, Color("#162338"), GOLD)
		_overlay_body.add_child(_label(UI.text("황혼의 성문  /  ") + Course.label(), 16, GOLD))
		match _menu_page:
			"options":
				_show_options_menu()
			"credits":
				_show_sound_credits()
			"replace":
				_overlay_body.add_child(_label(UI.text("기존 게임 진행을 초기화할까요?"), 27, GOLD))
				_overlay_body.add_child(_label(UI.text("개인 단어장과 설정은 유지됩니다."), 18, HINT))
				_overlay_body.add_child(_button(UI.text("새 게임"), _new_run))
				_overlay_body.add_child(_button(UI.text("취소"), _open_menu_page.bind("home"), "strong"))
			"bestiary":
				_show_bestiary()
			"stages":
				_show_stage_menu()
			_:
				_show_home_menu()
		return
	if _required_upgrade:
		if _unlocked_preview.is_empty():
			_show_level_up()
		else:
			_show_level_words()
		return
	if _upgrade_open:
		_show_armory()
		return
	if battle.phase == "intermission":
		if _menu_page == "stages":
			_start_overlay_panel("WaveStages", 810, Color("#142e35"), GOOD)
			_overlay_body.add_child(_label(UI.text("스테이지 선택"), 22, GOLD))
			_show_stage_menu()
		else:
			_show_wave_result()
		return
	if battle.phase in ["stage_clear", "won", "lost"]:
		_show_stage_result()
		return
	_overlay.hide()


func _show_stage_result() -> void:
	var failed := battle.phase == "lost"
	var time := Campaign.time_for(battle.stage_number())
	var width := 675 if battle.endless else 1024 if battle.phase == "won" else 800
	_start_overlay_panel("StageResult", width, Color("#152c36"), BAD if failed else GOOD)
	_overlay_body.add_theme_constant_override("separation", 5 if battle.phase == "won" else 8)
	var title := UI.text("성문이 무너졌어요") if failed else UI.text("%s 클리어!") % time
	_overlay_body.add_child(_label(title, 32, INK if failed else GOLD))
	if battle.endless:
		_overlay_body.add_child(_label(UI.text("생존 웨이브 %d") % battle.wave, 19, MUTED))
		_overlay_body.add_child(_label(UI.text("무한 생존  ·  최고 %d웨이브  ·  %d마리 격퇴") % [battle.best_wave, battle.endless_kills], 20, HINT))
		_overlay_body.add_child(_button(UI.text("다시 도전"), _continue_saved_game, "strong"))
	else:
		var result := UI.text("%s  ·  웨이브 %d/%d  ·  누적 %d마리 격퇴") % [time, battle.stage_wave(), battle.stage_limit(), battle.kills]
		if not failed:
			result += "  ·  " + UI.text("방어 보상  +%d코인") % battle.last_reward
		_overlay_body.add_child(_label(result, 18, HINT))
		if battle.phase == "won":
			_show_ending()
		if not _checkpoint_notice.is_empty():
			_overlay_body.add_child(_label(_checkpoint_notice, 16, MUTED))
		_overlay_body.add_child(_label(UI.text("도전할 시간대를 선택하세요"), 21, GOLD))
		var picker := _vbox(8)
		picker.name = "ResultTimes"
		_overlay_body.add_child(picker)
		_fill_result_times(picker)
	var nav := _hbox()
	_overlay_body.add_child(nav)
	if battle.phase == "stage_clear":
		var armory := _button(UI.text("정비소"), _open_armory)
		armory.name = "OpenArmory"
		nav.add_child(armory)
	_add_study_navigation(nav)


func _fill_result_times(picker: VBoxContainer) -> void:
	var stage := Campaign.stage(_selected_stage)
	var frontier := battle.unlocked_stage()
	_add_time_choices(picker, stage.period, battle.clears, frontier)
	var boss := UI.text("보스 없음") if stage.boss == "" else "★ " + DefenseBattle.enemy_name(stage.boss)
	var count := int(battle.clears.get(str(_selected_stage), 0))
	var reward := int(stage["clear"]) + (0 if count > 0 else int(stage.first))
	picker.add_child(_label("%s  ·  %s  ·  %s" % [boss, UI.text("클리어 %d회") % count, UI.text("방어 보상  +%d코인") % reward], 17, HINT))
	_add_stage_start(picker, battle.clears, frontier)


func _start_overlay_panel(panel_name: String, width: int, color: Color, border: Color) -> void:
	var frame := _panel(color, border, 16)
	frame.name = panel_name
	frame.custom_minimum_size.x = width
	_overlay.add_child(frame)
	_overlay_body = _vbox(11)
	frame.add_child(_overlay_body)


func _show_wave_result() -> void:
	_start_overlay_panel("WaveResult", 525, Color("#142e35"), Color("#65cdb6"))
	var caption := UI.text("무한 생존  ·  웨이브 %d") % battle.wave if battle.endless else UI.text("%s  ·  웨이브 %d/%d") % [
		Campaign.time_for(battle.stage_number()), battle.stage_wave(), battle.stage_limit()]
	_overlay_body.add_child(_label(caption, 17, HINT))
	_overlay_body.add_child(_label(UI.text("웨이브 방어 성공"), 39, GOOD))
	var report := _hbox(22)
	_overlay_body.add_child(report)
	report.add_child(_label(UI.text("성벽  %d / %d") % [battle.wall_hp, battle.max_wall_hp], 22))
	if _last_wave_reward > 0:
		report.add_child(_label(UI.text("방어 보상  +%d코인") % _last_wave_reward, 22, GOLD))
	if not _checkpoint_notice.is_empty():
		_overlay_body.add_child(_label(_checkpoint_notice, 17, HINT))
	var actions := _hbox()
	_overlay_body.add_child(actions)
	var advance := _button(UI.text("다음 웨이브 시작"), _begin_wave, "normal", false)
	advance.name = "NextWave"
	advance.add_theme_stylebox_override("normal", _style(Color("#22594f"), GOOD))
	advance.add_theme_stylebox_override("hover", _style(Color("#30695e"), GOOD))
	actions.add_child(advance)
	var stages := _button(UI.text("스테이지 선택"), _open_menu_page.bind("stages"))
	stages.name = "StagesMenu"
	actions.add_child(stages)
	var navigation := _hbox()
	_overlay_body.add_child(navigation)
	var armory := _button(UI.text("정비소"), _open_armory)
	armory.name = "OpenArmory"
	navigation.add_child(armory)
	_add_study_navigation(navigation)


func _show_level_words() -> void:
	_start_overlay_panel("LevelWordsPanel", 630, Color("#352532"), GOLD)
	if not _word_only:
		_overlay_body.add_child(_label(UI.text("전투 Lv.%d  →  Lv.%d") % [_preview_level - 1, _preview_level], 20, GOLD))
	_overlay_body.add_child(_label(UI.text("새 단어를 배웠어요!"), 34))
	var entry: Dictionary = _unlocked_preview.front()
	var card := _panel(SURFACE, EDGE, 12)
	_overlay_body.add_child(card)
	var content := _vbox(6)
	card.add_child(content)
	var word := _label(str(entry["word"]), 44, GOOD)
	word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(word)
	var meaning := _label(str(entry["meaning"]), 25)
	meaning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(meaning)
	var audio := str(entry.get("audio", ""))
	if not audio.is_empty():
		var listen := _button(UI.text("새 단어 발음 듣기"), _play_voice.bind(audio), "normal", false)
		content.add_child(listen)
	var confirm := _button(UI.text("확인"), _confirm_level_words, "strong")
	confirm.name = "ConfirmLevelWords"
	confirm.custom_minimum_size.y = 54
	_overlay_body.add_child(confirm)
	var navigation := _hbox()
	_overlay_body.add_child(navigation)
	_add_study_navigation(navigation)


func _confirm_level_words() -> void:
	if not _required_upgrade or _unlocked_preview.is_empty():
		return
	_unlocked_preview.pop_front()
	if _word_only:
		_word_only = false
		_required_upgrade = false
		_close_upgrade()
		_save_checkpoint()
		return
	_save_checkpoint()
	_refresh_overlay()


func _show_level_up() -> void:
	_start_overlay_panel("LevelUpPanel", 810, Color("#352532"), GOLD)
	_overlay_body.add_child(_label(UI.text("레벨 업!"), 40, GOLD))
	_overlay_body.add_child(_label(UI.text("전투 Lv.%d  →  Lv.%d") % [_preview_level - 1, _preview_level], 24))
	if _can_spend_upgrade():
		_overlay_body.add_child(_label(UI.text("무료 강화  ·  무기와 능력치 하나를 고르세요."), 19))
		_add_weapon_choices(false)
	else:
		_overlay_body.add_child(_label(UI.text("지금 강화할 수 있는 능력치는 모두 최대예요. 강화권은 보관됩니다."), 19, HINT))
		var advance := _button(UI.text("전투로 돌아가기"), _keep_upgrade_point, "strong")
		advance.name = "KeepUpgradePoint"
		_overlay_body.add_child(advance)
	var navigation := _hbox()
	_overlay_body.add_child(navigation)
	_add_study_navigation(navigation)


func _can_spend_upgrade() -> bool:
	for weapon in AUTOMATIC_WEAPONS:
		if battle.can_upgrade_weapon(weapon):
			return true
	return false


func _keep_upgrade_point() -> void:
	if not _required_upgrade or not _unlocked_preview.is_empty() or _can_spend_upgrade():
		return
	_required_upgrade = false
	_save_checkpoint()
	_close_upgrade()


func _show_armory() -> void:
	var between_waves := battle.phase in ["intermission", "stage_clear"]
	_start_overlay_panel("WeaponArmory", 810, SURFACE, EDGE)
	_overlay_body.add_child(_label(UI.text("정비소") if between_waves else UI.text("무기 능력치  ·  일시 정지"), 32))
	_overlay_body.add_child(_label(UI.text("보유 %s코인  ·  남은 강화 %d점") % [_format_coins(battle.coins), battle.upgrade_points], 19, HINT))
	_add_weapon_choices(between_waves)
	if not _shop_status.is_empty():
		_overlay_body.add_child(_label(_shop_status, 17, GOOD))
	var back := _button(UI.text("방어 결과로 돌아가기") if between_waves else UI.text("전투로 돌아가기"), _close_upgrade)
	if between_waves:
		back.name = "BackToWaveResult"
	var navigation := _hbox()
	_overlay_body.add_child(navigation)
	navigation.add_child(back)
	_add_study_navigation(navigation)


func _add_weapon_choices(between_waves: bool) -> void:
	var inventory := _hbox(6)
	_overlay_body.add_child(inventory)
	for id: String in ["sling", "bow", "crossbow", "defense"]:
		if between_waves or (id in AUTOMATIC_WEAPONS and int(battle.weapons[id]["level"]) > 0):
			_add_shop_button(inventory, id)
	var abilities := _hbox(6)
	_overlay_body.add_child(abilities)
	for id: String in DefenseBattle.SPECIAL_ABILITIES.values():
		if between_waves or battle.get_cost(id) < 0:
			_add_shop_button(abilities, id)
	abilities.visible = abilities.get_child_count() > 0
	var selected := _shop_choice
	if selected == "defense":
		_show_defenses()
		return
	# This is a single reserve, including when previewing an unowned weapon.
	var common := _button(_upgrade_caption("sling", "capacity"), _purchase.bind("sling", "capacity"), "normal", false)
	common.name = "Upgrade_capacity"
	common.disabled = not battle.can_upgrade_weapon("sling", "capacity")
	common.add_theme_font_size_override("font_size", 17)
	common.tooltip_text = UI.text("공용 탄약고의 최대 용량이 늘어납니다. 잔탄은 그대로 유지됩니다.")
	_overlay_body.add_child(common)
	var ability_tab := ABILITY_HINTS.has(selected)
	var stat_weapon := str(DefenseBattle.SPECIAL_ABILITIES.find_key(selected)) if ability_tab else selected
	var price := battle.get_cost(selected)
	if not ability_tab and price >= 0:
		if between_waves:
			_add_unlock_button(selected, price)
		return
	if stat_weapon not in AUTOMATIC_WEAPONS:
		return
	var ability := str(DefenseBattle.SPECIAL_ABILITIES[stat_weapon])
	var ability_price := battle.get_cost(ability)
	if ability_price >= 0 and between_waves:
		var equipped := int(battle.weapons[stat_weapon]["level"]) > 0
		var hint := UI.text(ABILITY_HINTS[ability])
		if not equipped:
			hint = UI.text("필요한 무기 · %s") % UI.text(WEAPON_NAMES[stat_weapon])

		_overlay_body.add_child(_label(hint, 17, HINT))
		_add_unlock_button(ability, ability_price)
		if ability_tab:
			return
	elif ability_price < 0:
		var extra := int(battle.weapons[stat_weapon].extra)
		var price_next := battle.extra_cost(ability)
		var current := _ability_value(ability, extra)
		if between_waves and price_next > 0:
			var buy := _button("%s  ·  %s → %s  ·  %s" % [UI.text(WEAPON_NAMES[ability]), current, _ability_value(ability, extra+1), UI.text("%s코인") % _format_coins(price_next)], _buy_extra.bind(ability), "normal", false)
			buy.name = "Extra_" + ability
			buy.disabled = price_next > battle.coins
			_overlay_body.add_child(buy)
		else:
			_overlay_body.add_child(_label(UI.text(WEAPON_NAMES[ability]) + "  ·  " + current, 18, GOOD))
	var branches := _hbox(6)
	_overlay_body.add_child(branches)
	for branch in battle.upgrade_branches(stat_weapon):
		if branch == "capacity" or (ability_tab and branch != DefenseBattle.SPECIAL_BRANCHES[stat_weapon]):
			continue
		var upgrade := _button(_upgrade_caption(stat_weapon, branch), _purchase.bind(stat_weapon, branch), "normal", false)
		upgrade.name = "Upgrade_" + branch
		upgrade.disabled = not battle.can_upgrade_weapon(stat_weapon, branch)
		upgrade.custom_minimum_size = Vector2(128, 84)
		upgrade.add_theme_font_size_override("font_size", 17)
		if branch == "range":
			upgrade.tooltip_text = UI.text("성문부터 적 진입로까지의 길이를 기준으로 한 사거리입니다.")
		elif branch in ["projectiles", "pierce", "burn"]:
			upgrade.tooltip_text = UI.text("무료 강화로 추가 피해량이 늘어납니다.")
		branches.add_child(upgrade)


func _can_buy_new(id: String, price: int) -> bool:
	if price < 0 or battle.coins < price or battle.phase not in ["intermission", "stage_clear"] or _required_upgrade:
		return false
	var owner: Variant = DefenseBattle.SPECIAL_ABILITIES.find_key(id)
	return owner == null or int(battle.weapons[owner].level) > 0


func _add_shop_button(row: HBoxContainer, id: String) -> void:
	var cost := battle.get_cost(id)
	var suffix := UI.text("보유 중") if cost < 0 else UI.text("%s코인") % _format_coins(cost)
	if id == "defense":
		suffix = UI.text("성벽 · 바리케이드")
	var kind := "strong" if id == _shop_choice else "normal"
	var title := UI.text(WEAPON_NAMES[id])
	var can_buy := _can_buy_new(id, cost)
	if cost >= 0:
		title += "  ·  " + UI.text("구매 가능" if can_buy else "미보유")
		if id != _shop_choice and not can_buy:
			kind = "unowned"
	var gear := _button("%s\n%s" % [title, suffix], _select_shop.bind(id), kind)
	if can_buy:
		gear.add_theme_color_override("font_color", GOLD)
		if id != _shop_choice:
			gear.add_theme_stylebox_override("normal", _style(Color("#342b25"), Color("#c68843")))
	gear.name = "Shop_" + id
	gear.custom_minimum_size.y = 54
	gear.add_theme_font_size_override("font_size", 17)
	row.add_child(gear)


func _add_unlock_button(id: String, price: int) -> void:
	var available := _can_buy_new(id, price)
	var caption := UI.text("%s 신규 구매  ·  %s코인") % [UI.text(WEAPON_NAMES[id]), _format_coins(price)]
	if battle.coins < price:
		caption += "  ·  " + UI.text("%s코인 부족") % _format_coins(price - battle.coins)
	if id in AUTOMATIC_WEAPONS:
		var spec: Dictionary = DefenseBattle.WEAPON_SPECS[id]
		caption += "\n" + UI.text("공용 용량 +%d발  ·  즉시 지급 %d발") % [spec.capacity, spec.get("starter_ammo", 0)]
	var buy := _button(caption, _purchase.bind(id, "unlock"), "purchase" if available else "normal", false)
	buy.name = "Buy_" + id
	buy.custom_minimum_size.y = 54
	buy.disabled = not available
	_overlay_body.add_child(buy)


func _upgrade_caption(weapon: String, branch: String) -> String:
	var rank := battle.upgrade_rank(weapon, branch)
	var cap := int(DefenseBattle.RANK_CAPS[branch])
	var title := "%s  %d/%d" % [UI.text(BRANCH_NAMES[branch]), rank, cap]
	var next := mini(rank + 1, cap)
	var current := _upgrade_value(weapon, branch, rank)
	if rank >= cap:
		return title + "\n" + UI.text("%s  ·  최대") % current
	var future := _upgrade_value(weapon, branch, next)
	var separator := "\n→ " if current.length() + future.length() > 14 else " → "
	return title + "\n" + current + separator + future


func _upgrade_value(weapon: String, branch: String, rank: int) -> String:
	var gear: Dictionary = battle.weapons[weapon]
	match branch:
		"range":
			var reach := battle.weapon_reach(weapon) if rank == int(gear[branch]) else battle.next_weapon_reach(weapon)
			return "%.3f%%" % (reach * 100.0 / DefenseBattle.SPAWN_REACH)
		"power":
			var power := battle.weapon_damage(weapon) if rank == int(gear[branch]) else battle.next_weapon_damage(weapon)
			return _format_stat(power)
		"rate":
			var base: float = DefenseBattle.WEAPON_SPECS[weapon]["cadence"]
			return UI.text("%.3f초") % (base * pow(DefenseBattle.RATE_MULTIPLIER_PER_RANK, rank))
		"capacity":
			return UI.text("%d발") % DefenseBattle.shared_capacity(battle.weapons, rank)
		"projectiles":
			return "%.1f%%" % (DefenseBattle.sling_extra_damage_ratio(rank) * 100)
		"burn":
			return "%.1f%%/s" % (DefenseBattle.burn_dps(rank) * 100)
		"pierce":
			return "%.1f%%" % (DefenseBattle.pierce_damage_ratio(rank) * 100)
	return ""


func _format_coins(amount: int) -> String:
	var digits := str(amount)
	for offset in range(digits.length() - 3, 0, -3):
		digits = digits.insert(offset, ",")
	return digits


func _format_stat(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else ("%.2f" % value).rstrip("0")


func _select_shop(weapon: String) -> void:
	if not _upgrade_open or not WEAPON_NAMES.has(weapon):
		return
	if battle.phase not in ["intermission", "stage_clear"] and not ABILITY_HINTS.has(weapon):
		if weapon not in AUTOMATIC_WEAPONS or int(battle.weapons[weapon]["level"]) == 0:
			return
	_shop_choice = weapon
	_refresh_overlay()


func _purchase(weapon: String, branch: String) -> void:
	if not _upgrade_open or not _unlocked_preview.is_empty():
		return
	if branch == "unlock":
		if _required_upgrade:
			return
		if battle.phase not in ["intermission", "stage_clear"] or not battle.purchase(weapon, "unlock"):
			return
		_shop_status = UI.text("%s 도입 완료") % UI.text(WEAPON_NAMES[weapon])
	else:
		if not battle.upgrade_weapon(weapon, branch):
			return
		_shop_status = UI.text("%s %s 강화 완료") % [UI.text(WEAPON_NAMES[weapon]), UI.text(BRANCH_NAMES[branch])]
		if _required_upgrade:
			_required_upgrade = false
			_save_checkpoint()
			_deliver_events()
			_close_upgrade()
			return
	_save_checkpoint()
	_deliver_events()
	_refresh_overlay()
	_refresh()


func _speed_caption() -> String:
	return UI.text("전투 속도 %s배") % _format_stat(BATTLE_SPEEDS[_speed_index])


func _cycle_battle_speed() -> void:
	_speed_index = (_speed_index + 1) % BATTLE_SPEEDS.size()
	_speed_button.text = _speed_caption()
	_save_preferences()


func _toggle_effects() -> void:
	effects_on = not effects_on
	field.sound_enabled = effects_on
	_effects_button.text = UI.text("효과음 ON") if effects_on else UI.text("효과음 OFF")
	_save_preferences()


func _toggle_music() -> void:
	music_on = not music_on
	_music.stream_paused = not music_on
	_boss_music.stream_paused = not music_on
	_music_button.text = UI.text("배경음 ON") if music_on else UI.text("배경음 OFF")
	_save_preferences()


func _update_music_mix(delta: float) -> void:
	var has_boss := _boss_clear_delay > 0.0 and not Campaign.boss_for_wave(battle.wave, battle.endless).is_empty()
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
	_save_preferences()


func _unhandled_input(event: InputEvent) -> void:
	if _battle_paused or not _session_modal.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if _upgrade_open:
		if key == KEY_ESCAPE:
			_close_upgrade()
		return
	if battle.phase in ["ready", "intermission"] and _menu_page != "home":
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
		KEY_0: _open_supply()
		KEY_1, KEY_2, KEY_3: _weapon_pressed(WEAPONS[key - KEY_1])


func _select_specimen(index: int) -> void:
	_specimen_index = posmod(index, Campaign.SPECS.size())
	_refresh_overlay()


func _show_bestiary() -> void:
	var saved: Dictionary = _saved_progress.get("checkpoint", {})
	var record := DefenseBattle.new()
	record.kill_counts = saved.get("bestiary", {})
	record.clears = saved.get("clears", {})
	var all := Campaign.SPECS.keys()
	var registered := 0
	for id in all:
		registered += int(record.discovered(id))
	_overlay_body.add_child(_label("%s   %d / %d" % [UI.text("좀비 도감"), registered, all.size()], 32, GOLD))
	var grid := GridContainer.new()
	grid.columns = 9
	_overlay_body.add_child(grid)
	for i in all.size():
		var item := _button("%02d" % (i+1), _select_specimen.bind(i), "strong" if i == _specimen_index else "normal")
		item.name = "Entry%d" % i
		if i != _specimen_index:
			item.add_theme_color_override("font_color", GOOD if record.discovered(all[i]) else MUTED)
		grid.add_child(item)
	var kind: String = all[_specimen_index]
	var spec: Dictionary = Campaign.SPECS[kind]
	var known := record.discovered(kind)
	var boss := DefenseBattle.is_boss_kind(kind)
	var row := _hbox(22)
	_overlay_body.add_child(row)
	var portrait := Specimen.new()
	portrait.setup(kind, known)
	portrait.custom_minimum_size = Vector2(230, 245)
	row.add_child(portrait)
	var info := _vbox(10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var first := 1
	while first < Campaign.STAGES and kind not in Campaign.stage(first).kinds:
		first += 1
	info.add_child(_label(DefenseBattle.enemy_name(kind) if known else "???", 26, INK))
	info.add_child(_label(UI.text("보스" if boss else "일반 좀비") + "  ·  " + UI.text("첫 등장 %s") % Campaign.time_for(first), 19, HINT))
	if known:
		info.add_child(_label(UI.text("체력 %d  ·  이동속도 %.3f") % [spec.hp, spec.speed], 18))
		var note := _label(spec.ability_en if Course.english_interface() else spec.ability, 18, MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(note)
		info.add_child(_label(UI.text("격퇴 %d") % int(record.kill_counts.get(kind, 0)), 20, GOOD))
	else:
		info.add_child(_label(UI.text("해당 시간대 방어 성공 시 등록" if boss else "최초 처치 시 등록"), 18, MUTED))
	var nav := _hbox()
	_overlay_body.add_child(nav)
	nav.add_child(_button(UI.text("이전"), _select_specimen.bind(_specimen_index - 1)))
	nav.add_child(_button(UI.text("메인 메뉴"), _open_menu_page.bind("home"), "strong"))
	nav.add_child(_button(UI.text("다음"), _select_specimen.bind(_specimen_index + 1)))


func _show_ending() -> void:
	var sunrise := Control.new()
	sunrise.clip_contents = true
	sunrise.custom_minimum_size.y = 100
	_overlay_body.add_child(sunrise)
	var twilight := Specimen.preview(5, true)
	var daylight := Specimen.preview(0, true)
	for sky in [twilight, daylight]:
		sunrise.add_child(sky)
		sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	daylight.modulate.a = 0.0
	var sun := Control.new()
	sunrise.add_child(sun)
	sun.draw.connect(func() -> void:
		for i in range(6, 0, -1):
			sun.draw_circle(Vector2.ZERO, 28 + i * 9, Color(1.0, 0.68, 0.27, 0.07))
		sun.draw_circle(Vector2.ZERO, 28, Color("#fff4bc")))
	sun.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	sun.position.y = 136
	var tween := sunrise.create_tween().set_parallel()
	tween.tween_property(daylight, "modulate:a", 1.0, 3.0)
	tween.tween_property(sun, "position:y", 50.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_overlay_body.add_child(_label(UI.text("해가 떠올랐습니다. 성문을 지켜냈어요!"), 24, GOOD))
	_overlay_body.add_child(_label(UI.text("학습 단어 %d개  ·  정답률 %.1f%%") % [bank.unlocked_count, bank.accuracy()], 21))
	_overlay_body.add_child(_label(UI.text("누적 격퇴 %d마리  ·  플레이 %02d:%02d:%02d") % [battle.kills, floori(battle.play_seconds/3600), floori(battle.play_seconds/60) % 60, int(battle.play_seconds) % 60], 20, HINT))
	_overlay_body.add_child(_button(UI.text("무한 생존"), _continue_saved_game.bind(Campaign.STAGES, true), "strong"))


func _ability_value(id: String, extra: int) -> String:
	match id:
		"multishot":
			return UI.text("%d발") % DefenseBattle.sling_projectile_count(extra)
		"piercing":
			return UI.text("%d명") % DefenseBattle.pierce_count(extra)
	return UI.text("%.1f초") % DefenseBattle.burn_duration(extra)


func _buy_extra(id: String) -> void:
	if not _required_upgrade and battle.purchase_extra(id):
		_play_menu_click("purchase")
		_save_checkpoint()
		_refresh_overlay()
		_refresh()


func _show_defenses() -> void:
	var walls := ["", "목책", "강화 목책", "석벽", "강화 석벽", "성곽", "요새"]
	var materials := ["미설치", "나무", "강화목", "철제 보강목", "철제", "강철"]
	for index in range(-1, mini(3, battle.barriers.size() + 1)):
		var wall := index < 0
		var row := _hbox()
		_overlay_body.add_child(row)
		var state := battle.barriers[index] if not wall and index < battle.barriers.size() else {"hp": 0, "level": 0}
		var level := battle.wall_level if wall else int(state.level)
		var title := UI.text("성벽") if wall else UI.text("방어선 %d") % (index + 1)
		var names := walls if wall else materials
		var health := DefenseBattle.WALL_HP if wall else DefenseBattle.BARRIER_HP
		var description := "%s  ·  %s" % [title, UI.text(names[level])]
		if level > 0:
			description += "  %d/%d" % [battle.wall_hp if wall else state.hp, health[level]]
		var label := _label(description, 16, INK)
		label.custom_minimum_size.x = 285
		row.add_child(label)
		var price := battle.defense_cost(index)
		var buy := _button(UI.text("최대") if price < 0 else "%s (%d)  ·  %s" % [UI.text(names[level+1]), health[level+1], UI.text("%s코인") % _format_coins(price)], _improve_defense.bind(index, false), "purchase" if level == 0 and price >= 0 and price <= battle.coins else "normal", false)
		buy.add_theme_font_size_override("font_size", 16)
		buy.name = "Build%d" % index
		buy.disabled = price < 0 or price > battle.coins
		row.add_child(buy)
		var cost := battle.defense_cost(index, true)
		var repair := _button(UI.text("수리") + ("  %d" % cost if cost > 0 else ""), _improve_defense.bind(index, true), "normal", false)
		repair.name = "Repair%d" % index
		repair.disabled = cost <= 0 or cost > battle.coins or battle.phase != "intermission"
		repair.custom_minimum_size.x = 125
		repair.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(repair)


func _improve_defense(index: int, repair: bool) -> void:
	if not _upgrade_open or _required_upgrade or not battle.improve_defense(index, repair):
		return
	if not repair or index == -1:
		_play_menu_click("barricade_repair" if repair else "purchase")
	_deliver_events()
	_save_checkpoint()
	_refresh_overlay()
	_refresh()
