extends SceneTree
## Render a representative real scene with the boss, silent tone quiz, and level-up.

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
	game._saved_progress = {"checkpoint": {"clears": {str(DefenseBattle.stage_count()): 1}, "bestiary": {"apocalypse": 1}}}
	game._specimen_index = game.field.Campaign.SPECS.size() - 1
	game._open_menu_page("bestiary")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/bestiary-preview.png")
	game._saved_progress = {}
	var demo_id: String = game._wordbooks.create("나의 베트남어")
	for entry in [["xin chào", "안녕하세요"], ["cảm ơn", "감사합니다"], ["ăn", "먹다"], ["nước", "물"]]:
		game._wordbooks.put_entry(demo_id, entry[0], entry[1])
	game._open_menu_page("wordbooks")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/wordbooks-preview.png")
	game._open_menu_page("home")
	game.battle.phase = "intermission"
	for id in ["bow", "crossbow", "multishot"]:
		game.battle.coins = game.battle.get_cost(id)
		game.battle.purchase(id, "unlock")
	game._begin_wave()
	var rows: Array[Dictionary] = [
		{"id": 12, "x": 0.33, "lane": 0, "kind": "dog", "hp": 200, "max_hp": 300, "stun": 0.0},
		{"id": 13, "x": 0.50, "lane": 0, "kind": "shield", "hp": 300, "max_hp": 400, "stun": 0.0},
		{"id": 14, "x": 0.69, "lane": 0, "kind": "bear", "hp": 600, "max_hp": 700, "stun": 0.0},
		{"id": 15, "x": 0.89, "lane": 0, "kind": "farmer", "hp": 2700, "max_hp": 3200, "stun": 0.0},
	]
	game.battle.wave = 35 # 07:00
	game.battle._active_schedule = game.field.Campaign.schedule(game.battle.wave)
	game.field.prepare_wave_art(game.battle.wave_enemy_kinds())
	game.battle._spawn_index = game.battle._active_schedule.size()
	for row in rows:
		row.max_hp = DefenseBattle.ENEMY_SPECS[row.kind].hp
		row.hp = floori(row.max_hp * 0.82)
	game.battle.coins = 23
	game.battle.kills = 12
	game.battle.enemies = rows
	game.battle.study_level = 3
	game.battle.upgrade_points = 2
	game.battle.xp = 4
	game.bank = preload("res://tests/supply_quiz_fixture.gd").new()
	game.bank.fixed_mode = "tone"
	game.bank.unlock_more(2)
	game.battle.upgrade_weapon("sling", "projectiles")
	game.battle.upgrade_weapon("sling", "capacity")
	game.battle.ammo = 11
	game.battle.barriers.assign([{"hp": 8, "level": 1}])
	game._refresh()
	game._open_supply()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/battle-preview.png")
	game.battle.xp = game.battle.xp_needed() - 1
	game._answer_pressed(int(game.quiz["answer_index"]))
	if game.bank.uses_practice_pacing():
		game.bank.practice_correct = game.bank.CORRECT_PER_WORD
	game.battle.award_study_xp()
	game._deliver_events()
	game._refresh()
	await create_timer(0.92).timeout
	game._overlay.find_child("ConfirmLevelWords", true, false).pressed.emit()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/upgrade-preview.png")
	game._purchase("bow", "range")
	game._discard_quiz()
	game.battle.barriers[0].hp = 0
	game._refresh()
	game.field.consume_event({"type": "barricade_broken", "x": DefenseBattle.BARRIER_X[0], "hp": 0})
	game.field.consume_event({"type": "hit", "lethal": true, "weapon": "bow",
		"kind": "walker", "enemy_id": 61, "x": 0.40, "damage": 115})
	game.field.consume_event({"type": "kill", "weapon": "bow",
		"kind": "walker", "enemy_id": 61, "x": 0.40, "coins": 3})
	await create_timer(0.27).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/defense-preview.png")
	game.bank.fixed_mode = "reverse"
	game._open_supply()
	game._answer_pressed((int(game.quiz["answer_index"]) + 1) % game.quiz["options"].size())
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/wrong-answer-preview.png")
	game._discard_quiz()
	game.battle.wave = DefenseBattle.total_waves()
	game.battle.enemies.clear()
	game.battle.phase = "won"
	game.battle.wall_level = 6
	game.battle.wall_hp = 18
	game.battle.max_wall_hp = 90
	game.battle.barriers.clear()
	game._refresh()
	await create_timer(3.1).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/ending-preview.png")
	game._stop_voice()
	game._music.stop()
	game._boss_music.stop()
	game.field.sound_enabled = false
	await create_timer(0.15).timeout
	game.queue_free()
	await create_timer(0.12).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(preview_book_path))
	quit()
