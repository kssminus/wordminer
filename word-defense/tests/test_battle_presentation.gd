extends SceneTree

const Vfx = preload("res://game/combat_visuals.gd")
const Arena = preload("res://game/battle_view.gd")

# Keep the real board transform, but mask the moving sky and lights behind the mounts.
class MountProbe extends Arena:
	var anchors := {}

	func _draw_emplacements() -> void:
		draw_rect(Rect2(70, 40, 160, 270), Color.BLACK)
		super._draw_emplacements()

	func _draw_mounted_weapon(weapon: String, muzzle: Vector2) -> void:
		anchors[weapon] = muzzle
		super._draw_mounted_weapon(weapon, muzzle)


var _tests := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(test: bool, label: String) -> void:
	_tests += 1
	if not test:
		_failures += 1
		push_error(label)


func _expect_fixed_mounts() -> void:
	const REGION := Rect2i(90, 60, 120, 230)
	var view := SubViewport.new()
	view.size = Vector2i(Arena.BOARD)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var field := MountProbe.new()
	field.size = Arena.BOARD
	field.sound_enabled = false
	view.add_child(field)
	field.set_process(false)
	field.set_emplacements({"bow": {"level": 1}, "sling": {"level": 1}, "crossbow": {"level": 1}}, 10)
	var baseline: Image
	var fired: Image
	for phase in ["idle", "firing", "impact", "ready"]:
		var progress := 0.12 if phase in ["firing", "impact"] else 1.0
		field.set_emplacements({}, 10, {"bow": progress, "sling": progress, "crossbow": progress})
		if phase == "firing":
			for weapon in Arena.EMPLACEMENT_WEAPONS:
				field.consume_event({"type": "fire", "weapon": weapon, "x": 0.6})
			field._process(0.08)
		elif phase == "impact":
			field._process(0.3)
			field.consume_event({"type": "hit", "weapon": "crossbow", "x": 0.6, "damage": 305})
			_expect(field._shake > 0.0, "The impact still shakes the battlefield")
		# Flash and projectiles must not account for a change in the sprite.
		field._effects.clear()
		field._shots.clear()
		field.anchors.clear()
		field.queue_redraw()
		await process_frame
		await process_frame
		_expect(field.anchors == Arena.EMPLACEMENT_MUZZLES, "Fixed mount draw positions during %s" % phase)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var crop := view.get_texture().get_image().get_region(REGION)
			if phase == "idle":
				baseline = crop
				for weapon in Arena.EMPLACEMENT_WEAPONS:
					var at := Vector2i(Arena.EMPLACEMENT_GAUGES[weapon]) - REGION.position + Vector2i(10, 4)
					_expect(crop.get_pixelv(at).v > 0.5, "Reference shows the loaded %s gauge" % weapon)
			elif phase == "firing":
				fired = crop
				for weapon in Arena.EMPLACEMENT_WEAPONS:
					var rect: Rect2 = Arena.MOUNT_RECTS[weapon]
					rect.position += Arena.EMPLACEMENT_MUZZLES[weapon] - Vector2(REGION.position)
					rect.size.y -= 3.0 # Exclude the gauge.
					_expect(crop.get_region(rect).get_data() != baseline.get_region(rect).get_data(),
						"%s visibly releases independently of the gauge and shot" % weapon)
			elif phase == "impact":
				_expect(crop.get_data() == fired.get_data(), "An impact cannot displace a firing pose")
			else:
				_expect(crop.get_data() == baseline.get_data(), "Ready weapons return exactly to their original pixels")
	view.queue_free()


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	await _expect_fixed_mounts()
	for weapon in Arena.EMPLACEMENT_WEAPONS:
		var release := Arena.EmplacementMotion.pose(weapon, 0.12, true, false)
		var recover := Arena.EmplacementMotion.pose(weapon, 0.58, true, false)
		_expect(release.x > recover.x and recover.x > 0 and release.y == 0.0,
			"%s releases before winding back" % weapon)
		_expect(Arena.EmplacementMotion.pose(weapon, 1.0, true, false) == Vector2.DOWN,
			"%s is loaded when ready" % weapon)
		_expect(Arena.EmplacementMotion.pose(weapon, 1.0, false, false).is_equal_approx(Vector2.RIGHT),
			"%s completes its last release without showing another round" % weapon)
		_expect(Arena.EmplacementMotion.pose(weapon, 0.12, true, true) == Vector2.DOWN,
			"%s stays still with reduced motion" % weapon)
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
	game.battle.weapons["bow"]["level"] = 1
	game.battle.ammo = 1
	game.battle._spawn_index = game.battle._active_schedule.size()
	var enemies: Array[Dictionary] = [{
		"id": 42, "kind": "shield", "lane": 0, "x": 0.40,
		"hp": 500.0, "max_hp": 500.0, "stun": 0.0,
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
	_expect(field._hit_impulse("farmer", true).x < field._hit_impulse("walker", true).x,
		"Heavy enemies react less than regular zombies")
	field.consume_event({"type": "barricade_hit", "enemy_id": 57})
	field._process(0.09)
	_expect(field._foe_reaction_pose(57).z < 0.0,
		"Barrier contact gives the attacker an opposite lean toward the wall")
	field.reduced_motion = true
	_expect(field._foe_reaction_pose(57) == Vector3.ZERO and field._foe_reaction_pose(42) == Vector3.ZERO,
		"Reduced motion skips both body motions")
	field.reduced_motion = false
	var wall_attack := {"type": "breach", "enemy_id": 58, "kind": "dog", "x": 0.0}
	var braced_frame := field.gait_frame_index("dog", 0.0, 58)
	for _swing in 2:
		field.consume_event(wall_attack)
		var contact: Dictionary = field._effects.back()
		_expect(contact.type == "breach" and contact.subject_id == 58
			and contact.at.y < field._foe_feet(0.0, 58).y and field._shake > 0.0,
			"Each repeated strike hits the gate at the attacker's height")
		field._process(0.09)
		_expect(field._foe_reaction_pose(58).z < 0.0 and field.gait_frame_index("dog", 0.0, 58) == braced_frame,
			"The wall attacker strikes while its feet stay planted")
		field._process(field.ENEMY_LUNGE_TIME)
		_expect(field._foe_reaction_pose(58) == Vector3.ZERO, "The attacker settles between strikes")
	field.reduced_motion = true
	field.consume_event(wall_attack)
	_expect(field._foe_reaction_pose(58) == Vector3.ZERO and field._shake == 0.0
		and field._effects.back().type == "breach",
		"Reduced motion keeps the gate hit visible without shaking or lunging")
	var previous_height := field._zombie_height("shield")
	var previous_recoil := field._hit_impulse("walker", true).x
	for kind: String in field.Campaign.BOSSES:
		var height := field._zombie_height(kind)
		_expect(height > previous_height and field._hit_impulse(kind, true).x < previous_recoil,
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
	await process_frame
	print("Word Defense battle presentation: %d/%d checks (%d distinct flight samples)." %
		[_tests - _failures, _tests, times.size()])
	quit(1 if _failures else 0)
