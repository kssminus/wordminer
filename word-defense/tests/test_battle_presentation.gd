extends SceneTree

const Vfx = preload("res://game/combat_visuals.gd")
const Arena = preload("res://game/battle_view.gd")

var _tests := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(test: bool, label: String) -> void:
	_tests += 1
	if not test:
		_failures += 1
		push_error(label)


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game: Control = load("res://game/main.tscn").instantiate()
	game.stage_save_path = ""
	game.wordbooks_path = ""
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game._begin_wave()
	var field: Arena = game.field
	field._load_mobile_walk_frames()
	for kind in ["walker", "runner", "armor", "shield", "boss"]:
		var frames: Array[AtlasTexture] = field._mobile_walk_frames.get(kind, [] as Array[AtlasTexture])
		_expect(frames.size() == 36, "%s has a 36-frame mobile atlas" % kind)
		if frames.size() == 36:
			var cell := frames[0].region.size
			_expect(frames[6].region.position == Vector2(0.0, cell.y) and frames[35].region.end == cell * 6.0,
				"Mobile atlas advances row-major for %s" % kind)
	game.battle.weapons["sling"]["ammo"] = 0
	game.battle._spawn_index = game.battle._active_schedule.size()
	var enemies: Array[Dictionary] = [{
		"id": 42, "kind": "shield", "lane": 0, "x": 0.40,
		"hp": 5.0, "max_hp": 5.0, "stun": 0.0, "trap_slow": 0.0,
	}]
	game.battle.enemies = enemies
	var times := PackedFloat64Array()
	var last_point := Vector2.ZERO
	var monotonic := true
	var same_clock := true
	for _i in 36:
		game._process(1.0 / 60.0)
		var shots: Array[Dictionary] = game.battle.projectiles_in_flight()
		if shots.is_empty():
			continue
		if field._shots.size() != 1:
			same_clock = false
			continue
		var shot: Dictionary = field._shots[0]
		var age := float(shot["age"])
		var flight := float(shot["flight"])
		var t := age / flight
		var p := Vfx.projectile_position(shot["origin"], shot["target"], t, "bow", 0.0)
		same_clock = same_clock and is_equal_approx(age, flight - float(shots[0]["remaining"]))
		if not times.is_empty():
			monotonic = monotonic and age > times[-1] and p.x > last_point.x
		times.append(age)
		last_point = p
	_expect(same_clock and times.size() >= 31 and monotonic,
		"Bow uses the real flight clock with distinct advancing positions at 60 Hz")
	_expect(field._shots.is_empty() and game.battle.projectiles_in_flight().is_empty(),
		"Impact retires both the visible arrow and the simulation shot")
	var impacts := field._effects.filter(func(effect: Dictionary) -> bool: return effect["type"] == "impact")
	_expect(impacts.size() == 1 and impacts[0]["text"] == "wood",
		"An actual arrow landing on a shield produces a wood impact")
	var x_before := float(game.battle.enemies[0]["x"])
	field._process(0.055)
	var recoil := field._foe_reaction_pose(42)
	_expect(recoil.x > 0.0 and recoil.z > 0.0 and is_equal_approx(x_before, float(game.battle.enemies[0]["x"])),
		"The enemy visibly recoils without changing the simulated position")
	_expect(field._hit_impulse("boss", true).x < field._hit_impulse("walker", true).x,
		"Heavy enemies react less than regular zombies")
	field.consume_event({"type": "barricade_hit", "enemy_id": 57})
	field._process(0.09)
	_expect(field._foe_reaction_pose(57).z < 0.0,
		"Barrier contact gives the attacker an opposite lean toward the wall")
	field.reduced_motion = true
	_expect(field._foe_reaction_pose(57) == Vector3.ZERO and field._foe_reaction_pose(42) == Vector3.ZERO,
		"Reduced motion skips both body motions")
	var previous_height := field._zombie_height("shield")
	var previous_recoil := field._hit_impulse("walker", true).x
	for kind: String in DefenseBattle.BOSS_ROTATION:
		var height := field._zombie_height(kind)
		_expect(height >= previous_height + 18.0 and field._hit_impulse(kind, true).x < previous_recoil,
			"%s is visibly taller and heavier than the previous tier" % kind)
		_expect(field.ROUTE_Y - 7.0 - height - 7.0 > 62.0,
			"Even in the far row, %s and its health strip clear the bottom of the boss HUD" % kind)
		previous_height = height
		previous_recoil = field._hit_impulse(kind, true).x
	var new_kinds: Array[String] = ["courier", "herbalist", "smith", "ferryman", "pilgrim",
		"banshee", "matriarch", "warden", "staglord"]
	field.prepare_wave_art(new_kinds)
	for kind in new_kinds:
		var pose := field._walk_sprite(kind, 0.8, 5) as AtlasTexture
		_expect(field.get_gait_frame_count(kind) == 36 and pose != null
			and pose.atlas.resource_path == "res://assets/arena/roster_walk/%s.png" % kind,
			"%s renders its own 36 poses on both platforms" % kind)
		_expect(pose != null and pose.region.position == Vector2.ZERO,
			"%s has a still first pose with reduced motion" % kind)
	field.reduced_motion = false
	var next_kinds: Array[String] = ["courier", "walker"]
	field.prepare_wave_art(next_kinds)
	_expect(field.get_gait_frame_count("courier") == 36 and field.get_gait_frame_count("warden") == 0
		and field.get_gait_frame_count("walker") == 12,
		"The next wave keeps shared sheets and releases departing roster enemies")
	game.queue_free()
	print("Word Defense battle presentation: %d/%d checks (%d distinct flight samples)." %
		[_tests - _failures, _tests, times.size()])
	quit(1 if _failures else 0)
