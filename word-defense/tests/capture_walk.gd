extends SceneTree
## Produces a repeatable render of the live arena's distance-driven sprite loops.
## Launch with --write-movie build/walk-demo.avi --fixed-fps 24, then pass -- walkers or -- beasts.

const DEMO_FPS := 24


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game: Control = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game._begin_wave()
	game.battle.weapons["crossbow"]["level"] = 1
	for weapon in ["bow", "sling", "crossbow"]:
		game.battle.weapons[weapon]["ammo"] = 0
	game.battle._spawn_index = game.battle._active_schedule.size()
	var groups := [
		[["runner", 0.36], ["walker", 0.56], ["armor", 0.76], ["shield", 0.92]],
		[["dog", 0.41], ["bear", 0.65], ["boss", 0.88]],
	]
	var use_beasts := "beasts" in OS.get_cmdline_user_args()
	for group_index in [1 if use_beasts else 0]:
		game.battle.wave = 4 + group_index
		var group: Array = groups[group_index]
		var enemies: Array[Dictionary] = []
		for i in group.size():
			enemies.append({"id": 40 + i, "kind": group[i][0], "lane": 0, "x": group[i][1],
				"hp": 12.0, "max_hp": 12.0, "stun": 0.0, "trap_slow": 0.0})
		game.battle.enemies = enemies
		game._refresh()
		for _frame in 90:
			game.battle.step(1.0 / DEMO_FPS, 1.0 / DEMO_FPS)
			game._deliver_events()
			game._refresh()
			await process_frame
	game._music.stop()
	game._boss_music.stop()
	game.queue_free()
	await process_frame
	await process_frame
	quit()
