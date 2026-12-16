extends SceneTree
## Run with -- --render for arena/roster contact sheets and --stress for a desktop load check.

const Arena = preload("res://game/battle_view.gd")
const Specimen = preload("res://game/specimen.gd")
const Boss = preload("res://game/boss_visuals.gd")
const Campaign = preload("res://game/campaign.gd")
var _checks := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(description)


func _run() -> void:
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.size = Vector2i(1200, 1030)
	root.add_child(view)
	var battle := DefenseBattle.new()
	var arena := Arena.new()
	arena.sound_enabled = false
	arena.size = Vector2(1200, 420)
	view.add_child(arena)
	var cards := GridContainer.new()
	cards.columns = 9
	cards.position.y = 426
	view.add_child(cards)
	var profiles := {}
	for kind: String in Campaign.SPECS:
		var card := Specimen.new()
		card.custom_minimum_size = Vector2(129, 144)
		card.setup(kind, false)
		cards.add_child(card)
		_check(not card.is_processing() and card._atlas != null, "Still silhouette for " + kind)
		card.setup(kind, true)
		_check(card.is_processing() and card._atlas != null, "Animated entry for " + kind)
		if kind in Campaign.BOSSES:
			var signature := Boss.skin(kind) + Boss.color(kind).to_html()
			_check(not profiles.has(signature), "Distinct sprite and palette for " + kind)
			profiles[signature] = true
	var roster: Array[String] = []
	roster.assign(Campaign.SPECS.keys())
	arena.prepare_wave_art(roster)
	for kind in roster:
		_check(arena._walk_sprite(kind, 0.45, 3) is AtlasTexture, "Atlas in battle for " + kind)
	battle.barriers.assign([{"level": 1, "hp": 8}, {"level": 3, "hp": 10}, {"level": 5, "hp": 50}])
	for period in 6:
		battle.wave = int(Campaign.PERIOD_START[period]) * 5
		battle.wall_level = period + 1
		battle.max_wall_hp = DefenseBattle.WALL_HP[battle.wall_level]
		battle.wall_hp = roundi(battle.max_wall_hp * (1 - (period % 3) * 0.27))
		battle.enemies.clear()
		var kind: String = Campaign.BOSSES[[0, 5, 11, 15, 21, 22][period]]
		var boss := battle._spawn_enemy(kind, 0.72)
		boss.active = 2
		boss.form = 3 if period == 5 else 1
		for i in 8:
			battle._spawn_enemy(roster[i], 0.2 + i * 0.11)
		arena.set_battle_state(battle)
		_check(arena._backdrop.sky.period == period and arena._backdrop.wall_level == period + 1,
			"Period and wall stage %d" % period)
		_check(arena._backdrop.damage == period % 3, "Visible wall damage at period %d" % period)
		var preview := Specimen.preview(period)
		_check(preview.material.get_shader_parameter("shadow") == arena._backdrop.sky.material.get_shader_parameter("shadow"),
			"Preview and battle use the same sky at period %d" % period)
		preview.free()
		await process_frame
		if "--render" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
			var output := "res://build/arena-%d.png" % period
			_check(view.get_texture().get_image().save_png(output) == OK, "Capture " + output)
	battle.wall_hp = 0
	battle.barriers[1].hp = 0
	arena.set_battle_state(battle)
	arena.consume_event({"type": "barricade_broken", "index": 1})
	_check(arena._effects.back().level == 3 and arena._effects.back().at == arena._at(DefenseBattle.BARRIER_X[1]),
		"Only the broken row scatters fragments of its own material")
	_check(arena._backdrop.damage == 4, "Wall collapses at zero durability")
	await process_frame
	if "--stress" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		cards.hide()
		await _stress(view, arena)
	view.queue_free()
	await process_frame
	print("Campaign art: %d/%d checks" % [_checks - _failed, _checks])
	quit(1 if _failed else 0)


func _stress(view: SubViewport, arena: Arena) -> void:
	# Force all 110 scheduled actors into the scene together. Use the mobile
	# atlases, UVs, z-order and board scaling without claiming tablet timings.
	arena._load_mobile_walk_frames()
	var battle := DefenseBattle.new()
	battle.wave = DefenseBattle.total_waves()
	battle.wall_level = 6
	battle.wall_hp = 90
	battle.max_wall_hp = 90
	for row: Array in Campaign.schedule(battle.wave):
		var x := 0.025 + fposmod(0.037 * battle.enemies.size(), 0.96)
		battle._spawn_enemy(row[1], x)
	arena.set_battle_state(battle)
	for dimensions in [Vector2i(1216, 405), Vector2i(744, 760)]:
		view.size = dimensions
		arena.size = dimensions
		var elapsed := PackedFloat64Array()
		for frame in 135:
			var start := Time.get_ticks_usec()
			for enemy in battle.enemies:
				enemy.x = fposmod(float(enemy.x) - 0.0007, 1.0)
			await process_frame
			await RenderingServer.frame_post_draw
			if frame >= 15:
				elapsed.append((Time.get_ticks_usec() - start) / 1000.0)
		elapsed.sort()
		_check(elapsed.size() == 120, "All arena stress samples rendered at %s" % dimensions)
		print("Desktop mobile-atlas stress • %d actors • %s • %d frames • median %.2f ms • 95th %.2f ms"
			% [battle.enemies.size(), dimensions, elapsed.size(), elapsed[59], elapsed[113]])
