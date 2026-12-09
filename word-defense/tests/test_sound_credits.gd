extends SceneTree
## Visit the real credits panel without opening the browser or writing player data.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)
	call_deferred("_run")


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)


func _check_credit(game: Control, index: int, title: String, creator: String, license_title: String,
		origin: String, license: String, edits: Array[String]) -> void:
	var card := game._overlay_body.find_child("SoundCredit%d" % index, true, false) as PanelContainer
	_expect(card != null and card.is_visible_in_tree(), "Credit card %d is visible" % index)
	if card == null:
		return
	var details := card.get_child(0)
	var heading := details.get_child(0) as Label
	var usage := details.get_child(1) as Label
	_expect(heading != null and heading.text.contains(title) and heading.text.contains(creator),
		"Credit names the original title and creator")
	_expect(usage != null and edits.all(func(edit: String) -> bool: return usage.text.contains(edit)),
		"Credit identifies the sound's purpose and edits")
	var origin_link := card.find_child("Origin", true, false) as LinkButton
	var license_link := card.find_child("License", true, false) as LinkButton
	_expect(origin_link != null and origin_link.uri == origin and origin_link.is_visible_in_tree(),
		"Original sound link targets the official clip page")
	_expect(license_link != null and license_link.uri == license and license_link.text == license_title
		and license_link.is_visible_in_tree(), "License link displays the right title and targets Creative Commons")


func _run() -> void:
	var packed := load("res://game/main.tscn") as PackedScene
	if packed == null:
		_expect(false, "The game scene loads")
		quit(1)
		return
	var game: Control = packed.instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	await process_frame
	var options := game._overlay_body.find_child("OptionsMenu", true, false) as Button
	_expect(options != null, "Options is reachable from the main menu")
	if options == null:
		quit(1)
		return
	options.pressed.emit()
	var credits := game._overlay_body.find_child("SoundCredits", true, false) as Button
	_expect(game._menu_page == "options" and credits != null and credits.text == "음원 크레딧",
		"Options exposes a clearly named sound credits button")
	if credits == null:
		quit(1)
		return
	credits.pressed.emit()
	await process_frame
	await process_frame
	_expect(game._menu_page == "credits" and game.battle.phase == "ready" and game.battle.wave == 0,
		"Credits navigation does not start battle or alter progress")
	_check_credit(game, 1, "Bow Releases.wav", "Benboncan", "CC BY 4.0",
		"https://freesound.org/people/Benboncan/sounds/85019/", "https://creativecommons.org/licenses/by/4.0/",
		["쇠뇌", "발췌", "EQ", "음량", "변환"])
	_check_credit(game, 2, "Melon_Impact_2.wav", "DaleT92", "CC0 1.0",
		"https://freesound.org/people/DaleT92/sounds/207805/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["비장갑 적중음 2종", "발췌", "EQ", "음량", "변환"])
	_check_credit(game, 3, "ARROW_WOOD_IMPACT_SINGLE_ARCHERY_01.wav", "JoeDinesSound", "CC0 1.0",
		"https://freesound.org/people/JoeDinesSound/sounds/534956/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["나무 방패 적중음", "발췌", "EQ", "음량", "변환"])
	_check_credit(game, 4, "Mechanism Activation Sequence", "qubodup", "CC0 1.0",
		"https://freesound.org/people/qubodup/sounds/752067/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["덫 설치음", "발췌", "EQ", "음량", "변환"])
	_check_credit(game, 5, "Purchase Ka-Ching", "Qvantor", "CC0 1.0",
		"https://freesound.org/people/Qvantor/sounds/878619/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["구매", "잔향", "음량", "변환"])
	_check_credit(game, 6, "Metal Plate Hit 5", "loganzsound", "CC0 1.0",
		"https://freesound.org/people/loganzsound/sounds/784156/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["강화", "잔향", "음량", "변환"])
	_check_credit(game, 7, "Longbow Release 1.wav", "saturdaysoundguy", "CC0 1.0",
		"https://freesound.org/people/saturdaysoundguy/sounds/394178/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["활 발사음", "발췌", "EQ", "음량", "페이드", "변환"])
	_check_credit(game, 8, "Rubberband Snapping", "8bitmyketison", "CC0 1.0",
		"https://freesound.org/people/8bitmyketison/sounds/701064/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["새총 발사음", "발췌", "EQ", "음량", "페이드", "모노", "변환"])
	_check_credit(game, 9, "HAMMER_HIT_VARIATIONS_1-2.aif", "mistorcaveman", "CC0 1.0",
		"https://freesound.org/people/mistorcaveman/sounds/154703/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["바리케이드 피격음", "발췌", "음량", "변환"])
	_check_credit(game, 10, "Door Smash 1", "qubodup", "CC0 1.0",
		"https://freesound.org/people/qubodup/sounds/218890/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["성문 돌파음", "발췌", "음량", "변환"])
	_check_credit(game, 11, "R29-04-Crashing Collapse of Wood Building.wav", "craigsmith", "CC0 1.0",
		"https://freesound.org/people/craigsmith/sounds/487142/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["바리케이드 파괴음", "발췌", "음량", "변환"])
	_check_credit(game, 12, "Hammer on Wood", "L.i.Z.e.L.l.E_+", "CC0 1.0",
		"https://freesound.org/people/L.i.Z.e.L.l.E_%2B/sounds/707864/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["바리케이드 수리음", "발췌", "음량", "변환"])
	_check_credit(game, 13, "Colossal growl.wav", "Tmd17", "CC0 1.0",
		"https://freesound.org/people/Tmd17/sounds/411753/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["보스 등장음", "음량", "변환"])
	_check_credit(game, 14, "Button Click", "michorvath", "CC0 1.0",
		"https://freesound.org/people/michorvath/sounds/269504/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["일반 메뉴 클릭음", "음량", "변환"])
	_check_credit(game, 15, "Correct Answer Ding", "Qvantor", "CC0 1.0",
		"https://freesound.org/people/Qvantor/sounds/878603/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["정답과 탄약 보급음", "음량", "변환"])
	_check_credit(game, 16, "Stage Clear", "Qvantor", "CC0 1.0",
		"https://freesound.org/people/Qvantor/sounds/878611/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["웨이브 클리어음", "음량", "변환"])
	_check_credit(game, 17, "Victory Fanfare", "Qvantor", "CC0 1.0",
		"https://freesound.org/people/Qvantor/sounds/878608/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["스테이지 승리음", "음량", "변환"])
	_check_credit(game, 18, "Coins", "altfuture", "CC0 1.0",
		"https://freesound.org/people/altfuture/sounds/174629/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["적 격퇴 보상음", "음량", "변환"])
	_check_credit(game, 19, "End Game - Fail", "davidbain", "CC0 1.0",
		"https://freesound.org/people/davidbain/sounds/135831/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["패배음", "음량", "변환"])
	_check_credit(game, 20, "Retro_UI_Click_42", "SignatureSoundsOrg", "CC0 1.0",
		"https://freesound.org/people/SignatureSoundsOrg/sounds/881010/", "https://creativecommons.org/publicdomain/zero/1.0/",
		["레트로 클릭음", "음량", "변환"])
	var scroll := game._overlay_body.find_child("SoundCreditScroll", true, false) as ScrollContainer
	var last_card := game._overlay_body.find_child("SoundCredit%d" % game.SOUND_CREDITS.size(), true, false) as Control
	if scroll != null and last_card != null:
		scroll.ensure_control_visible(last_card)
		await process_frame
	_expect(scroll != null and last_card != null and scroll.scroll_vertical > 0
		and scroll.get_global_rect().has_point(last_card.get_global_rect().get_center()),
		"The last credit can be scrolled into view")
	var back := game._overlay_body.find_child("BackToOptions", true, false) as Button
	_expect(back != null and game.get_global_rect().encloses(back.get_global_rect()),
		"Back to Options fits the normal menu and does not require paging")
	if back != null:
		back.pressed.emit()
	_expect(game._menu_page == "options" and not game._game_screen.visible, "Back returns to Options")
	game._open_menu_page("credits")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	_expect(game._menu_page == "options" and not paused, "Escape returns one menu level without toggling combat pause")
	game.queue_free()
	print("Word Defense sound credits: %d/%d checks." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)
