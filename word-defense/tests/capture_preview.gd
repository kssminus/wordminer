extends SceneTree
## Render a representative real scene with the boss, tone quiz, and level-up.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Control = load("res://game/main.tscn").instantiate()
	var preview_book_path := "user://preview-book-%d.json" % OS.get_process_id()
	game.stage_save_path = ""
	game.wordbooks_path = preview_book_path
	root.add_child(game)
	game.set_process(false)
	# The screenshot fixture advances UI state, not audio playback.
	game._music.stop()
	game._music.stream = null
	game.field.sound_enabled = false
	var silent_voice_timer := Timer.new()
	silent_voice_timer.one_shot = true
	game.add_child(silent_voice_timer)
	silent_voice_timer.timeout.connect(game._voice_finished)
	game._headless_voice_timer = silent_voice_timer
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/title-preview.png")
	game._open_menu_page("stages")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/stages-preview.png")
	var demo_id: String = game._wordbooks.create("나의 베트남어")
	for entry in [["xin chào", "안녕하세요"], ["cảm ơn", "감사합니다"], ["ăn", "먹다"], ["nước", "물"]]:
		game._wordbooks.put_entry(demo_id, entry[0], entry[1])
	game._open_menu_page("wordbooks")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/wordbooks-preview.png")
	game._open_menu_page("home")
	game._begin_wave()
	var rows: Array[Dictionary] = [
		{"id": 12, "x": 0.33, "lane": 0, "kind": "dog", "hp": 2, "max_hp": 3, "stun": 0.0},
		{"id": 13, "x": 0.50, "lane": 0, "kind": "shield", "hp": 3, "max_hp": 4, "stun": 0.0},
		{"id": 14, "x": 0.69, "lane": 0, "kind": "bear", "hp": 6, "max_hp": 7, "stun": 0.0},
		{"id": 15, "x": 0.89, "lane": 0, "kind": "boss", "hp": 27, "max_hp": 32, "stun": 0.0},
	]
	game.battle.wave = 5
	game.battle._active_schedule = game.battle._build_late_schedule(5)
	game.battle._spawn_index = game.battle._active_schedule.size()
	game.battle.coins = 23
	game.battle.kills = 12
	game.battle.enemies = rows
	game.battle.award_study_xp(10)
	game.bank.unlock_more(2)
	game.battle.upgrade_weapon("bow", "projectiles")
	game.battle.upgrade_weapon("sling", "capacity")
	game.battle.weapons["bow"]["ammo"] = 7
	game.battle.weapons["sling"]["ammo"] = 3
	game.battle.weapons["crossbow"]["level"] = 1
	game.battle.weapons["crossbow"]["ammo"] = 1
	game.battle.traps[0] = {"x": 0.27}
	game.battle.trap_uses[0] = 1
	game._weapon_pressed("crossbow")
	game._voice_finished()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/battle-preview.png")
	game.battle.xp = game.battle.xp_needed() - 1
	game._answer_pressed(int(game.quiz["answer_index"]))
	await create_timer(0.92).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/upgrade-preview.png")
	game._purchase("bow", "range")
	game._close_quiz()
	game.battle.barricade_hp = 0
	game._refresh()
	game.field.consume_event({"type": "barricade_broken", "x": DefenseBattle.BARRICADE_X, "hp": 0})
	game.field.consume_event({"type": "hit", "lethal": true, "weapon": "bow",
		"kind": "walker", "enemy_id": 61, "x": 0.40, "damage": 1.15})
	await create_timer(0.27).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/defense-preview.png")
	game._weapon_pressed("bow")
	game._answer_pressed((int(game.quiz["answer_index"]) + 1) % game.quiz["options"].size())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/wrong-answer-preview.png")
	game._stop_voice()
	game._music.stop()
	game._boss_music.stop()
	game.field.sound_enabled = false
	await create_timer(0.15).timeout
	game.queue_free()
	await create_timer(0.12).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(preview_book_path))
	quit()
