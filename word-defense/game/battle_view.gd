class_name DefenseBattleView
extends Control
## Procedural 2D stage. World coordinates are presentation-only; the model owns hits.

const UI = preload("res://game/interface_text.gd")
const AudioFeedback = preload("res://game/feedback_audio.gd")
const GroundedGait = preload("res://game/grounded_gait.gd")
const RosterMotion = preload("res://game/roster_motion.gd")
const BipedWalk = preload("res://game/biped_walk.gd")
const ArenaAtmosphere = preload("res://game/arena_atmosphere.gd")
const CombatVisuals = preload("res://game/combat_visuals.gd")
const BOARD := Vector2(1000.0, 420.0)
const WALL_X := 158.0
const SPAWN_X := 978.0
const ROUTE_Y := 302.0
const EMPLACEMENT_WEAPONS := ["bow", "sling", "crossbow"]
const EMPLACEMENT_MUZZLES := {
	"bow": Vector2(158.0, 112.0),
	"sling": Vector2(153.0, 185.0),
	"crossbow": Vector2(187.0, 239.0),
}
const EMPLACEMENT_GAUGES := {
	"bow": Vector2(109.0, 150.0),
	"sling": Vector2(108.0, 218.0),
	"crossbow": Vector2(131.0, 271.0),
}
const FALLBACK_MUZZLE := Vector2(146.0, 256.0)
const EMPLACEMENT_KICK := {"bow": 3.1, "sling": 3.8, "crossbow": 5.1}
# Board-space heights leave the tallest antlers beneath the boss HUD even in the back row.
const BOSS_HEIGHTS := [140.0, 160.0, 180.0, 200.0, 220.0]
const ENEMY_HEIGHTS := {"dog": 45.0, "runner": 83.0, "courier": 83.0, "herbalist": 89.0,
	"smith": 99.0, "ferryman": 99.0, "pilgrim": 88.0, "armor": 99.0, "shield": 100.0}
const RECOIL_TIME := 0.23
const HIT_RECOIL_TIME := 0.22
const ENEMY_LUNGE_TIME := 0.25
const CROWD_DEPTHS := [-7.0, -3.5, 0.0, 3.5, 7.0]
const BATTLEMENT_LAMP := Vector2(67.0, 215.0)
const AMMO_MARK := Vector2(94.0, 217.0)
const BARRICADE_X := 0.18
const BARRICADE_MAX_HP := 8
const ARROW := Color("#f8d483")
const STONE := Color("#b5e7ce")
const SLOW_FROST := Color("#9bdaec")
const FIRE := Color("#ff9a72")
const BOLT := Color("#e9b9fa")
const LEVEL_GOLD := Color("#ffe095")
const LEVEL_MINT := Color("#a9efd7")
const LEVEL_ROSE := Color("#ffb3a7")
const LEVEL_LILAC := Color("#d7befa")
const CELEBRATION_LENGTH := 2.19
# Center, burst time, airtime, size, colors. Leave the upgrade panel's center open.
const LEVEL_BURSTS := [
	[Vector2(86.0, 134.0), 0.10, 0.10, 0.82, LEVEL_GOLD, LEVEL_ROSE],
	[Vector2(913.0, 119.0), 0.25, 0.19, 0.95, LEVEL_MINT, LEVEL_GOLD],
	[Vector2(143.0, 66.0), 0.42, 0.20, 0.74, LEVEL_LILAC, LEVEL_MINT],
	[Vector2(858.0, 72.0), 0.59, 0.21, 0.72, LEVEL_ROSE, LEVEL_GOLD],
	[Vector2(80.0, 227.0), 0.77, 0.19, 0.86, LEVEL_MINT, LEVEL_LILAC],
	[Vector2(934.0, 212.0), 0.98, 0.20, 0.85, LEVEL_LILAC, LEVEL_ROSE],
	[Vector2(153.0, 128.0), 1.17, 0.24, 0.96, LEVEL_GOLD, LEVEL_MINT],
]
const WALK_FRAME_COUNT := 12
const MOBILE_WALK_GRID := 6
const MOBILE_WALK_GUTTER := 3.0
const ENEMY_SPRITES := {
	"walker": preload("res://assets/arena/walker-1.png"),
	"runner": preload("res://assets/arena/runner-1.png"),
	"armor": preload("res://assets/arena/armor-1.png"),
	"dog": preload("res://assets/arena/dog.png"),
	"shield": preload("res://assets/arena/shield.png"),
	"bear": preload("res://assets/arena/bear.png"),
	"boss": preload("res://assets/arena/boss.png"),
}

var reduced_motion := false
var sound_enabled := true:
	set(value):
		sound_enabled = value
		if is_instance_valid(_audio):
			_audio.set_enabled(value)
var _audio: Node
var _enemies: Array[Dictionary] = []
var _traps: Dictionary = {}
var _shots: Array[Dictionary] = []
var _effects: Array[Dictionary] = []
var _hurt: Dictionary = {}
var _hit_force: Dictionary = {}
var _attack_lunge: Dictionary = {}
var _boss_active := false
var _wall_hp := 1
var _max_wall_hp := 1
var _clock := 0.0
var _shake := 0.0
var _celebration_age := -1.0
var _barricade_x := BARRICADE_X
var _barricade_hp := BARRICADE_MAX_HP
var _barricade_max_hp := BARRICADE_MAX_HP
var _barricade_hit_time := 0.0
var _barricade_repair_time := 0.0
var _emplacement_levels := {"bow": 1, "sling": 1, "crossbow": 0}
var _emplacement_ammo := {"bow": 1, "sling": 1, "crossbow": 0}
var _emplacement_cooldown := {"bow": 1.0, "sling": 1.0, "crossbow": 0.0}
var _emplacement_recoil := {"bow": 0.0, "sling": 0.0, "crossbow": 0.0}
var _walk_frames: Dictionary = {}
var _mobile_walk_frames: Dictionary = {}


# All art uses one camera scale. Wider fields reveal more road, taller ones more sky.
var _world := Rect2(Vector2.ZERO, BOARD)
var _zoom := 1.0
var _backdrop: TwilightBackdrop


class TwilightBackdrop extends Control:
	const VALLEY = preload("res://assets/arena/twilight-valley.jpg")
	var route_y := 302.0
	var world := Rect2(0, 0, 1000, 420)
	var zoom := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_set_transform(-world.position * zoom, 0.0, Vector2.ONE * zoom)
		_sky()
		_terrain()
		_rampart()

	func _sky() -> void:
		var sky := Rect2(world.position, Vector2(world.size.x, 200.0 - world.position.y))
		var region := sky_region(sky.size)
		draw_texture_rect_region(VALLEY, sky, region)
		# Fog makes the painting meet the playable foreground without a hard horizon.
		for band in 18:
			var fade := smoothstep(0.0, 1.0, band / 17.0)
			draw_rect(Rect2(0, 163.0 + band * 1.8, world.size.x, 2.0), Color("#222d35", fade))

	# Favor the painted moon in the upper right when a tall viewport crops the sides.
	static func sky_region(destination: Vector2) -> Rect2:
		var original: Vector2 = VALLEY.get_size()
		var crop := destination / maxf(destination.x / original.x, destination.y / original.y)
		return Rect2((original - crop) * Vector2(0.96, 0.025), crop)

	func _terrain() -> void:
		draw_rect(Rect2(0, 193, world.size.x, 227), Color("#222d35"))
		# The road narrows towards the valley. No horizontal divider or selectable lane markers.
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		for i in 23:
			var t := i / 22.0
			var x := lerpf(126.0, world.end.x + 2.0, t)
			var half_width := lerpf(57.0, 43.0, t)
			upper.push_back(Vector2(x, route_y - half_width + sin(i * 1.7) * 2.6))
			lower.push_back(Vector2(x, route_y + half_width + sin(i * 1.1 + 0.8) * 2.9))
		var outline := upper.duplicate()
		for i in range(lower.size() - 1, -1, -1):
			outline.push_back(lower[i])
		draw_colored_polygon(outline, Color("#584d42"))
		draw_polyline(upper, Color("#8a775d"), 2.3, true)
		draw_polyline(lower, Color("#343937"), 4.2, true)
		_poly([Vector2(130, route_y + 13), Vector2(world.end.x, route_y + 9),
			Vector2(world.end.x, route_y + 38), Vector2(130, route_y + 49)], Color("#4f4640"))
		# Individual irregular cobbles instead of a continuous stripe across the stream.
		var cobble_span := maxi(1, int(world.end.x - 141.0))
		for i in ceili(cobble_span * 96.0 / 859.0):
			var x := float(130 + (i * 173 + i * i * 13) % cobble_span)
			var y := route_y - 34.0 + float((i * 57 + i * i * 17) % 70)
			var center := Vector2(x, y)
			var width := 2.0 + float((i * 17) % 15)
			var rise := 1.0 + float(i % 4)
			_poly([center - Vector2(width * 0.5, 0), center - Vector2(width * 0.2, rise),
				center + Vector2(width * 0.36, -rise * 0.75), center + Vector2(width * 0.52, 1.0),
				center + Vector2(width * 0.08, rise)], Color(0.85, 0.73, 0.57, 0.08 + (i % 5) * 0.023))
		var tufts := ceili(world.size.x / 37.5)
		for i in tufts:
			var t := float(i) / (tufts - 1)
			var x := lerpf(154.0, world.end.x - 8.0, t) + (i * 9) % 11
			var half_width := lerpf(57.0, 43.0, t)
			_grass(x, route_y - half_width - 7.0 - (i * 7) % 20, i * 31)
			_grass(x + 4, route_y + half_width + 7.0 + (i * 11) % 30, i * 17)
		for i in 15:
			var x := float(170 + i * 57 + (i * 9) % 11)
			_grass(x, 199 + (i * 17) % 23, i * 11)
		draw_rect(Rect2(0, 409, world.size.x, 11), Color("#1b2632"))
		draw_line(Vector2(0, 408), Vector2(world.end.x, 408), Color("#25343e"), 2.0)
		for i in ceili((world.end.x - 211.0) / 72.0):
			var x := float(211 + i * 72)
			draw_line(Vector2(x, 393), Vector2(x + 24, 393), Color(0.46, 0.55, 0.49, 0.17), 1.0)

	func _grass(x: float, y: float, seed: int) -> void:
		var height := float(3 + seed % 8)
		var tint := Color("#48584e") if seed % 5 > 1 else Color("#334640")
		draw_polyline(PackedVector2Array([Vector2(x - height * 0.60, y - height * 0.72),
			Vector2(x, y), Vector2(x + 1.0, y - height), Vector2(x + 1.0, y),
			Vector2(x + height * 0.6, y - height * 0.44)]), tint, 1.45, true)

	func _rampart() -> void:
		_poly([Vector2(0, 369), Vector2(119, 364), Vector2(175, 397), Vector2(176, 413), Vector2(0, 413)], Color("#192333"))
		_poly([Vector2(0, 168), Vector2(129, 176), Vector2(147, 204), Vector2(147, 369),
			Vector2(122, 387), Vector2(0, 387)], Color("#263244"))
		draw_rect(Rect2(22, 137, 103, 246), Color("#3a485a"))
		draw_rect(Rect2(22, 143, 10, 236), Color("#546374"))
		draw_rect(Rect2(106, 143, 19, 236), Color("#323d50"))
		for j in 10:
			var y := 153.0 + j * 22.15
			draw_line(Vector2(23, y), Vector2(123, y), Color(0.08, 0.12, 0.20, 0.55), 1.2)
			var offset := 9.0 + (j * 21) % 25
			for k in 4:
				var x := 27.0 + offset + k * 27
				if x < 123.0:
					draw_line(Vector2(x, y), Vector2(x, y + 22.0), Color(0.08, 0.12, 0.20, 0.38), 1.05)
		draw_rect(Rect2(14, 131, 122, 14), Color("#687485"))
		draw_rect(Rect2(14, 135, 122, 11), Color("#505e73"))
		for i in 5:
			draw_rect(Rect2(14 + i * 26, 113, 16, 23), Color("#657284"))
			draw_rect(Rect2(14 + i * 26, 113, 17, 4), Color("#798599"))
		draw_rect(Rect2(60, 157, 26, 38), Color("#293247"))
		draw_circle(Vector2(73, 157), 13, Color("#293247"), true, -1.0, true)
		draw_rect(Rect2(67, 161, 12, 29), Color("#db966d"))
		draw_circle(Vector2(73, 161), 6, Color("#db966d"), true, -1.0, true)
		_gate()
		draw_rect(Rect2(57, 48, 3, 71), Color("#7c8191"))
		draw_circle(Vector2(58.5, 46), 3.5, Color("#d1a16e"), true, -1.0, true)
		_poly([Vector2(61, 51), Vector2(115, 57), Vector2(102, 69), Vector2(113, 81), Vector2(61, 74)], Color("#a95b55"))
		_poly([Vector2(64, 55), Vector2(107, 60), Vector2(100, 64), Vector2(64, 60)], Color("#d37a64"))
		_poly([Vector2(75, 58), Vector2(82, 64), Vector2(75, 71), Vector2(68, 64)], Color("#e5bd7b"))
		draw_rect(Rect2(15, 378, 123, 8), Color("#526073"))

	func _gate() -> void:
		var spring := Vector2(105.0, route_y - 30.0)
		var foot := route_y + 35.0
		var radius := 45.0
		var limestone := Color("#697780")
		var interior := Color("#202739")
		var jamb := spring.x - radius
		draw_rect(Rect2(jamb, spring.y, radius * 2.0, foot - spring.y), interior)
		draw_circle(spring, radius, interior, true, -1.0, true)
		draw_arc(spring, radius, PI, TAU, 25, limestone, 8.0, true)
		draw_arc(spring, radius - 7.0, PI, TAU, 24, Color("#464b53"), 3.0, true)
		draw_line(Vector2(jamb, spring.y), Vector2(jamb, foot + 2.0), limestone, 8.0, true)
		draw_line(Vector2(jamb + radius * 2.0, spring.y), Vector2(jamb + radius * 2.0, foot + 2.0),
			Color("#546371"), 8.0, true)
		for stone in 7:
			var angle := PI + (stone + 0.5) * PI / 7.0
			var normal := Vector2(cos(angle), sin(angle))
			draw_line(spring + normal * 40.5, spring + normal * 48.5, Color("#46545f"), 1.4, true)
		# Closed portcullis and grounded stone threshold align with the one road.
		for i in 6:
			var off_x := -30.0 + 12.0 * i
			var x := spring.x + off_x
			var y := spring.y - sqrt(pow(radius - 10.0, 2.0) - off_x * off_x)
			draw_line(Vector2(x, y), Vector2(x, foot - 7.0), Color("#836a54"), 4.0, true)
			draw_line(Vector2(x - 1.3, y + 2.0), Vector2(x - 1.3, foot - 9.0), Color("#b09468"), 1.2, true)
			draw_circle(Vector2(x, spring.y + 19.0), 1.5, Color("#c6ad8a"))
		for y: float in [spring.y + 7.0, spring.y + 29.0, spring.y + 46.0]:
			draw_line(Vector2(spring.x - 36.0, y), Vector2(spring.x + 35.0, y), Color("#645243"), 3.4, true)
		_poly([Vector2(jamb - 5, foot - 5), Vector2(spring.x + radius + 4, foot - 5),
			Vector2(spring.x + radius + 23, foot + 6), Vector2(jamb - 8, foot + 8)], Color("#42474c"))
		draw_line(Vector2(jamb - 6, foot - 5), Vector2(spring.x + radius + 4, foot - 5), Color("#7c766d"), 2.0, true)

	func _poly(points: Array[Vector2], tint: Color) -> void:
		draw_colored_polygon(PackedVector2Array(points), tint)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_load_walk_frames()
	if OS.has_feature("android"):
		_load_mobile_walk_frames()
	_backdrop = TwilightBackdrop.new()
	_backdrop.route_y = ROUTE_Y
	# The backdrop is drawn behind this Control and redrawn only when resized.
	_backdrop.show_behind_parent = true
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio = AudioFeedback.new()
	add_child(_audio)
	_audio.set_enabled(sound_enabled)
	resized.connect(_resize_arena)
	_resize_arena()


func _resize_arena() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	_zoom = minf(size.x / BOARD.x, size.y / BOARD.y)
	var extent := size / _zoom
	_world = Rect2(Vector2(0, BOARD.y - extent.y), extent)
	_backdrop.zoom = _zoom
	_backdrop.world = _world
	_backdrop.queue_redraw()
	queue_redraw()


func _load_walk_frames() -> void:
	for kind in ENEMY_SPRITES:
		var frames := _read_walk_atlas("res://assets/arena/walk_smooth/%s.png" % kind, WALK_FRAME_COUNT)
		if frames.is_empty():
			frames = _read_walk_atlas("res://assets/arena/walk/%s.png" % kind, 6)
		if not frames.is_empty():
			_walk_frames[kind] = frames


func _read_walk_atlas(path: String, count: int) -> Array[AtlasTexture]:
	var frames: Array[AtlasTexture] = []
	if not ResourceLoader.exists(path, "Texture2D"):
		return frames
	var atlas := ResourceLoader.load(path, "Texture2D") as Texture2D
	if atlas == null or atlas.get_width() < count or atlas.get_width() % count != 0:
		return frames
	var cell_size := Vector2(float(atlas.get_width()) / count, atlas.get_height())
	for frame_index in count:
		var frame := AtlasTexture.new()
		frame.atlas = atlas
		frame.region = Rect2(Vector2(cell_size.x * frame_index, 0), cell_size)
		frame.filter_clip = true
		frames.append(frame)
	return frames


func _load_mobile_walk_frames() -> void:
	for kind in ENEMY_SPRITES:
		if not BipedWalk.supports(kind):
			continue
		var path := "res://assets/arena/walk_mobile/%s.png" % kind
		if not ResourceLoader.exists(path, "Texture2D"):
			continue
		var atlas := ResourceLoader.load(path, "Texture2D") as Texture2D
		if atlas == null or atlas.get_width() % MOBILE_WALK_GRID != 0 or atlas.get_height() % MOBILE_WALK_GRID != 0:
			continue
		var cell := atlas.get_size() / float(MOBILE_WALK_GRID)
		if minf(cell.x, cell.y) <= MOBILE_WALK_GUTTER * 2.0:
			continue
		var frames: Array[AtlasTexture] = []
		for i in MOBILE_WALK_GRID * MOBILE_WALK_GRID:
			var frame := AtlasTexture.new()
			frame.atlas = atlas
			frame.region = Rect2(Vector2(i % MOBILE_WALK_GRID, floori(float(i) / MOBILE_WALK_GRID)) * cell, cell)
			frame.filter_clip = true
			frames.append(frame)
		_mobile_walk_frames[kind] = frames


# Keep only the new atlases needed for this wave, especially on 32-bit tablets.
func prepare_wave_art(kinds: Array[String]) -> void:
	for kind in _walk_frames.keys():
		if RosterMotion.supports(kind) and kind not in kinds:
			_walk_frames.erase(kind)
	for kind in kinds:
		if RosterMotion.supports(kind) and not _walk_frames.has(kind):
			var frames := RosterMotion.load_frames(kind)
			if not frames.is_empty():
				_walk_frames[kind] = frames


func get_gait_frame_count(kind: String) -> int:
	if not _walk_frames.has(kind):
		return 0
	return _walk_frames[kind].size()


func gait_frame_index(kind: String, x: float, id: int, count: int = WALK_FRAME_COUNT) -> int:
	if reduced_motion or count <= 1:
		return 0
	return GroundedGait.frame_index(_gait_cycles(kind, x, id), count)


func _gait_cycles(kind: String, x: float, id: int) -> float:
	var first: Texture2D = _walk_frames[kind][0] if _walk_frames.has(kind) else ENEMY_SPRITES.get(kind, ENEMY_SPRITES["walker"])
	var fraction := RosterMotion.stride_fraction(kind) if RosterMotion.supports(kind) else GroundedGait.stride_fraction(kind)
	var stride := maxf(1.0, fraction * _zombie_width(kind, first))
	var travel := (1.0 - clampf(x, 0.0, 1.0)) * (_lane_point(_at(1.0)).x - WALL_X)
	# Position, not animation time, drives the feet. A stun or a paused quiz
	# leaves x alone, so a planted contact pose never snaps to a different one.
	return travel / stride + posmod(id * 5, WALK_FRAME_COUNT) / float(WALK_FRAME_COUNT)


func _process(delta: float) -> void:
	_clock += minf(delta, 0.05)
	if not is_visible_in_tree():
		return
	_shake = move_toward(_shake, 0.0, delta * 23.0)
	_barricade_hit_time = maxf(0.0, _barricade_hit_time - delta)
	_barricade_repair_time = maxf(0.0, _barricade_repair_time - delta)
	for weapon in EMPLACEMENT_WEAPONS:
		_emplacement_recoil[weapon] = maxf(0.0, float(_emplacement_recoil[weapon]) - delta)
	if _celebration_age >= 0.0:
		_celebration_age += delta
		if _celebration_age >= CELEBRATION_LENGTH:
			_celebration_age = -1.0
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		# Standalone visual probes can emit a shot without a model identifier.
		# Real shots synchronize from the model rather than running a second timer.
		if int(shot["shot_id"]) < 0:
			shot["age"] = float(shot["age"]) + delta
			if float(shot["age"]) > float(shot["flight"]):
				_shots.remove_at(i)
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		effect["age"] = float(effect["age"]) + delta
		if float(effect["age"]) >= float(effect["life"]):
			_effects.remove_at(i)
	for id in _hurt.keys():
		var remaining := float(_hurt[id]) - delta
		if remaining <= 0.0:
			_hurt.erase(id)
			_hit_force.erase(id)
		else:
			_hurt[id] = remaining
	for id in _attack_lunge.keys():
		var remaining := float(_attack_lunge[id]) - delta
		if remaining <= 0.0:
			_attack_lunge.erase(id)
		else:
			_attack_lunge[id] = remaining
	queue_redraw()


func set_state(enemies: Array[Dictionary], _lane: int, traps: Dictionary, wall_hp: int, max_wall_hp: int,
		barricade_hp: int = BARRICADE_MAX_HP, barricade_max_hp: int = BARRICADE_MAX_HP) -> void:
	_enemies = enemies
	_boss_active = false
	for enemy in _enemies:
		if DefenseBattle.is_boss_kind(enemy["kind"]):
			_boss_active = true
			break
	_traps = traps
	_wall_hp = wall_hp
	_max_wall_hp = maxi(1, max_wall_hp)
	_barricade_max_hp = maxi(1, barricade_max_hp)
	_barricade_hp = clampi(barricade_hp, 0, _barricade_max_hp)


func sync_projectile_flight(in_flight: Array[Dictionary]) -> void:
	if _shots.is_empty():
		return
	var time_left := {}
	for shot in in_flight:
		time_left[int(shot["shot_id"])] = float(shot["remaining"])
	var targets := {}
	for enemy in _enemies:
		var id := int(enemy["id"])
		targets[id] = _body_target(_foe_feet(float(enemy["x"]), id), String(enemy["kind"]))
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		var shot_id := int(shot["shot_id"])
		if shot_id < 0:
			continue
		if not time_left.has(shot_id):
			# Its hit event already retired the shot, or it missed after the enemy fell.
			_shots.remove_at(i)
			continue
		shot["age"] = clampf(float(shot["flight"]) - float(time_left[shot_id]), 0.0, float(shot["flight"]))
		shot["target"] = targets.get(int(shot["enemy_id"]), shot["target"])


func set_emplacements(weapons: Dictionary, cooldowns: Dictionary = {}) -> void:
	for weapon in EMPLACEMENT_WEAPONS:
		var state: Variant = weapons.get(weapon)
		if state is Dictionary:
			_emplacement_levels[weapon] = maxi(0, int(state.get("level", 0)))
			_emplacement_ammo[weapon] = maxi(0, int(state.get("ammo", 0)))
		_emplacement_cooldown[weapon] = clampf(float(cooldowns.get(weapon, 1.0)), 0.0, 1.0)


func weapon_gauge_fill(weapon: String) -> float:
	if not is_weapon_mounted(weapon) or int(_emplacement_ammo.get(weapon, 0)) <= 0:
		return 0.0
	return float(_emplacement_cooldown.get(weapon, 0.0))


func is_weapon_mounted(weapon: String) -> bool:
	return int(_emplacement_levels.get(weapon, 0)) > 0


func weapon_muzzle(weapon: String) -> Vector2:
	# Public logical-board coordinates, independent of pixel size and local recoil.
	return EMPLACEMENT_MUZZLES.get(weapon, FALLBACK_MUZZLE)


func reset_feedback() -> void:
	_shots.clear()
	_effects.clear()
	_hurt.clear()
	_hit_force.clear()
	_attack_lunge.clear()
	_shake = 0.0
	_celebration_age = -1.0
	_barricade_x = BARRICADE_X
	_barricade_hp = _barricade_max_hp
	_barricade_hit_time = 0.0
	_barricade_repair_time = 0.0
	for weapon in EMPLACEMENT_WEAPONS:
		_emplacement_recoil[weapon] = 0.0


func set_voice_active(active: bool) -> void:
	if is_instance_valid(_audio):
		_audio.duck_for_voice(active)


func play_interface_feedback(correct: bool = true) -> void:
	if is_instance_valid(_audio):
		_audio.play("ui" if correct else "wrong")


func _at(x: float) -> Vector2:
	return Vector2(lerpf(WALL_X, SPAWN_X, x), ROUTE_Y)


# Keep saved shots and impacts in design coordinates, even across a rotation.
func _lane_point(point: Vector2) -> Vector2:
	var distance := inverse_lerp(WALL_X, SPAWN_X, point.x)
	return point + Vector2(distance * (_world.size.x - BOARD.x), 0)


func _depth_slot(id: int) -> int:
	return posmod(id * 3, CROWD_DEPTHS.size())


func _foe_feet(x: float, id: int) -> Vector2:
	# Stand across the width of the same road, not on different gameplay lanes.
	var depth: float = CROWD_DEPTHS[_depth_slot(id)] if id >= 0 else 0.0
	return _at(x) + Vector2(0.0, depth)


func _target_at(feet: Vector2, enemy_id: int) -> Vector2:
	for enemy in _enemies:
		if int(enemy.get("id", -1)) == enemy_id:
			return _body_target(feet + Vector2(0.0, CROWD_DEPTHS[_depth_slot(enemy_id)]),
				String(enemy.get("kind", "walker")))
	return feet + Vector2(0, -46)


func _body_target(feet: Vector2, kind: String) -> Vector2:
	return feet + Vector2(0, -_zombie_height(kind) * 0.54)


func _retire_projectile(weapon: String, event: Dictionary, enemy_id: int = -1) -> void:
	var shot_id := int(event.get("shot_id", -1))
	var salvo_index := int(event.get("salvo_index", -1))
	for i in _shots.size():
		var shot := _shots[i]
		if String(shot["weapon"]) != weapon:
			continue
		if shot_id >= 0:
			if int(shot["shot_id"]) != shot_id:
				continue
		else:
			if enemy_id >= 0 and int(shot["enemy_id"]) != enemy_id:
				continue
			if salvo_index >= 0 and int(shot["salvo_index"]) != salvo_index:
				continue
		_shots.remove_at(i)
		return


func consume_event(event: Dictionary) -> void:
	var weapon := String(event.get("weapon", "bow"))
	var kind := String(event.get("kind", "walker"))
	var at := _at(float(event.get("x", 0.0)))
	var id := int(event.get("enemy_id", -1))
	match String(event.get("type", "")):
		"lost":
			_play("game_over")
		"wave_end":
			_play("stage_clear" if event.get("stage_clear", false) else "wave_clear")
		"fire":
			var flight := maxf(0.06, float(event.get("flight", 0.16)))
			var salvo_size := maxi(1, int(event.get("salvo_size", 1)))
			var salvo_index := clampi(int(event.get("salvo_index", 0)), 0, salvo_size - 1)
			var origin := weapon_muzzle(weapon)
			_shots.append({"age": 0.0, "flight": flight, "origin": origin, "target": _target_at(at, id),
				"weapon": weapon, "enemy_id": id, "shot_id": int(event.get("shot_id", -1)),
				"salvo_size": salvo_size, "salvo_index": salvo_index})
			if salvo_index == 0:
				if not reduced_motion and _emplacement_recoil.has(weapon):
					_emplacement_recoil[weapon] = RECOIL_TIME
				_add_effect("muzzle", origin, 0.19, weapon, str(salvo_size))
				_play(weapon)
		"hit":
			var damage := float(event.get("damage", 0.0))
			var lethal := bool(event.get("lethal", false))
			var material := _enemy_material(kind)
			var stronger := weapon == "crossbow" or damage >= 2.4 or lethal
			var feet := _foe_feet(float(event.get("x", 0.0)), id)
			_hurt[id] = HIT_RECOIL_TIME
			_hit_force[id] = _hit_impulse(kind, stronger)
			if weapon != "trap":
				_retire_projectile(weapon, event, id)
				_play(_enemy_hit_sound(kind))
				if not reduced_motion:
					_shake = maxf(_shake, 2.20 if stronger else 0.95)
				_add_effect("impact", _body_target(feet, kind),
					CombatVisuals.impact_duration(material, stronger), weapon, material, id, stronger)
			if roundi(damage * 10.0) > 0:
				_add_effect("damage", feet + Vector2(12, -_zombie_height(kind) * 0.85), 0.56, weapon,
					_format_damage(damage), id, stronger)
			if lethal:
				var collapse := _add_effect("collapse", feet, _collapse_length(kind), weapon, kind, id)
				if RosterMotion.supports(kind) and get_gait_frame_count(kind) > 0:
					collapse["pose"] = _walk_sprite(kind, float(event["x"]), id)
		"trap_trigger":
			_add_effect("shock", at + Vector2(0, -6), 0.49, weapon)
			if not reduced_motion:
				_shake = maxf(_shake, 2.5)
			_play("trap_slow")
		"spawn":
			if DefenseBattle.is_boss_kind(kind):
				_add_effect("spark", at + Vector2(-22.0, -_zombie_height(kind) * 0.74), 0.55, "crossbow")
				_play("boss_spawn")
		"kill":
			_add_effect("coin", at + Vector2(0, -20), 0.72, weapon, "+" + str(event.get("coins", 0)))
			_play("coin")
		"trap_set":
			_add_effect("spark", at + Vector2(0, -5), 0.33, "trap")
			_play("trap")
		"ammo_reloaded":
			var added := int(event.get("added", 0))
			if added > 0:
				_show_ammo_gain(weapon, added)
		"level_up":
			_celebration_age = 0.0
			_play("level_up")
		"purchase", "upgrade":
			_play(event["type"])
		"barricade_hit":
			_update_barricade_event(event)
			_barricade_hit_time = 0.19
			if id >= 0 and not reduced_motion:
				_attack_lunge[id] = ENEMY_LUNGE_TIME
			_add_effect("splinters", _at(_barricade_x), 0.30, "trap", "", id)
			if _barricade_hp > 0:
				_play("barricade_hit")
		"barricade_broken":
			_update_barricade_event(event)
			_barricade_hp = 0
			_barricade_hit_time = 0.0
			_add_effect("splinters", _at(_barricade_x), 0.62, "trap", "broken", id)
			_play("barricade_break")
		"barricade_repaired":
			_update_barricade_event(event)
			_barricade_repair_time = 0.62
			_add_effect("repair", _at(_barricade_x), 0.64, "trap")
			_play("barricade_repair")
		"breach":
			_add_effect("breach", _at(0.0), 0.46, "trap")
			if not reduced_motion:
				_shake = maxf(_shake, 3.2)
			_play("breach")


func _play(key: String) -> void:
	if is_instance_valid(_audio):
		_audio.play(key)


func _enemy_material(kind: String) -> String:
	match kind:
		"armor", "boss", "warden", "smith":
			return "metal"
		"shield":
			return "wood"
		_:
			return "flesh"


func _enemy_hit_sound(kind: String) -> String:
	return _enemy_material(kind) + "_hit"


func _hit_impulse(kind: String, strong: bool) -> Vector2:
	var tier := DefenseBattle.boss_tier(kind)
	var give: float = {"smith": 0.72, "armor": 0.67, "shield": 0.78, "bear": 0.56, "dog": 0.88}.get(kind, 1.0)
	if tier > 0:
		give = 0.56 - 0.04 * tier
	return Vector2(11.5, -3.2) * give * (1.0 if strong else 0.55)


func _format_damage(damage: float) -> String:
	var tenths := roundi(damage * 10.0)
	if tenths % 10 == 0:
		return str(roundi(tenths / 10.0))
	return "%.1f" % (tenths / 10.0)


func _update_barricade_event(event: Dictionary) -> void:
	_barricade_x = clampf(float(event.get("x", _barricade_x)), 0.0, 1.0)
	_barricade_max_hp = maxi(1, int(event.get("max_hp", _barricade_max_hp)))
	_barricade_hp = clampi(int(event.get("hp", _barricade_hp)), 0, _barricade_max_hp)


func _add_effect(type_name: String, at: Vector2, life: float, weapon: String, text: String = "",
		subject_id: int = -1, stronger: bool = false) -> Dictionary:
	if _effects.size() >= 64:
		_effects.pop_front()
	var effect := {"type": type_name, "at": at, "age": 0.0, "life": life,
		"weapon": weapon, "text": text, "subject_id": subject_id, "stronger": stronger}
	_effects.append(effect)
	return effect


func _show_ammo_gain(weapon: String, added: int) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		if effect["type"] == "ammo" and effect["weapon"] == weapon and float(effect["age"]) < 0.20:
			effect["text"] = str(int(effect["text"]) + added)
			return
	_add_effect("ammo", AMMO_MARK, 0.55, weapon, str(added))


func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var board_scale := Vector2.ONE * _zoom
	var origin := -_world.position * _zoom
	var shake := Vector2.ZERO
	if not reduced_motion and _shake > 0.0:
		shake = Vector2(sin(_clock * 136.0), sin(_clock * 113.0 + 1.2)) * _shake * board_scale
	draw_set_transform(origin + shake, 0.0, board_scale)
	ArenaAtmosphere.draw_ambient(self, _clock, reduced_motion, _boss_active, _world.size.x)
	var trap: Variant = _traps.get(0)
	if trap is Dictionary:
		_draw_trap(_lane_point(_at(float(trap.get("x", 0.26)))))
	_draw_gate_lights()
	_draw_emplacements()
	_draw_barricade()
	for effect in _effects:
		if effect["type"] == "collapse":
			_draw_effect(effect)
	for row in CROWD_DEPTHS.size():
		for enemy in _enemies:
			if _depth_slot(int(enemy.get("id", 0))) == row:
				_draw_enemy(enemy)
	for shot in _shots:
		_draw_projectile(shot)
	for effect in _effects:
		if effect["type"] != "collapse":
			_draw_effect(effect)
	draw_set_transform(origin, 0.0, board_scale)
	_draw_health()
	_draw_boss_health()
	_draw_level_up()


func _draw_level_up() -> void:
	if _celebration_age < 0.0:
		return
	# The center stays clear for the decision modal. The fireworks are not in the camera-shake transform.
	var left := Vector2(83.0, 132.0)
	var right := Vector2(_world.end.x - 83.0, 125.0)
	if reduced_motion:
		_draw_quiet_celebration(left, LEVEL_GOLD)
		_draw_quiet_celebration(right, LEVEL_MINT)
		return
	for index in LEVEL_BURSTS.size():
		var burst: Array = LEVEL_BURSTS[index]
		var airtime := float(burst[2])
		var position_value: Vector2 = burst[0]
		if position_value.x > BOARD.x * 0.5:
			position_value.x += _world.size.x - BOARD.x
		_draw_party_burst(position_value, burst[4], burst[5], _celebration_age - float(burst[1]) + airtime,
			float(burst[3]), 0.3 + index * 0.74, airtime)


func _draw_quiet_celebration(center: Vector2, color: Color) -> void:
	var fade := smoothstep(0.0, 0.15, _celebration_age) * (1.0 - smoothstep(0.71, 1.48, _celebration_age))
	draw_circle(center, 36.0, Color(color, 0.065 * fade), true, -1.0, true)
	draw_arc(center, 26.0, 0.0, TAU, 32, Color(color, 0.27 * fade), 1.2, true)
	_draw_glint(center, 10.0, Color(color, 0.75 * fade))
	_draw_glint(center + Vector2(-26, 15), 4.0, Color(color, 0.55 * fade))
	_draw_glint(center + Vector2(21, -25), 5.4, Color(color, 0.55 * fade))


func _draw_party_burst(center: Vector2, primary: Color, secondary: Color, age: float, strength: float,
		seed: float, airtime: float) -> void:
	if age < 0.0:
		return
	if age < airtime:
		var lift := clampf(age / airtime, 0.0, 1.0)
		var p := center + Vector2(sin(lift * PI) * 11.0, (1.0 - lift * lift) * 84.0 * strength)
		var tail := p + Vector2(0, 10.0 + lift * 18.0)
		draw_line(tail, p, Color(primary, 0.66 * lift), 1.65, true)
		draw_circle(p, 6.0 * strength, Color(primary, 0.19 * lift), true, -1.0, true)
		_draw_glint(p, 3.8 * strength, Color(primary, 0.83 * lift))
		return
	var t := age - airtime
	if t >= 1.0:
		return
	var fade := 1.0 - smoothstep(0.26, 1.0, t)
	var drift := 1.0 - pow(1.0 - t, 2.4)
	draw_circle(center, (22.0 + drift * 35.0) * strength, Color(primary, fade * 0.06), true, -1.0, true)
	if t < 0.45:
		var ring := 1.0 - t / 0.45
		draw_arc(center, (4.0 + drift * 62.0) * strength, 0.0, TAU, 32, Color(primary, 0.46 * ring), 1.0 + ring, true)
		_draw_glint(center, (13.0 + 17.0 * t) * strength, Color(primary, 0.72 * ring * ring))
	for i in (25 if strength > 0.8 else 13):
		var angle := i * 2.399963 + seed
		var radius := 27.0 + 37.0 * (0.5 + 0.5 * sin(i * 12.39 + seed * 7.11))
		var direction := Vector2(cos(angle), sin(angle))
		var point := center + direction * (radius * drift * strength) + Vector2(0, t * t * 31.0 * strength)
		var hue := secondary if i % 4 == 1 else primary
		var glimmer := 0.72 + 0.28 * sin(i * 2.29 + t * 13.0 + seed)
		var fleck := Color(hue, fade * glimmer)
		if i % 5 == 0:
			_draw_glint(point, (3.0 + strength * 2.3) * (1.0 - t * 0.5), fleck)
		elif i % 3 == 0:
			draw_circle(point, (2.0 + strength * 0.9) * (1.0 - t * 0.6), fleck, true, -1.0, true)
		else:
			var trail := point - direction * (4.0 + (1.0 - t) * 7.0) * strength
			draw_line(trail, point, fleck, 1.0 + (1.0 - t) * strength, true)


func _draw_glint(point: Vector2, radius: float, color: Color) -> void:
	var inner := radius * 0.28
	_poly([point + Vector2(0, -radius), point + Vector2(inner, -inner),
		point + Vector2(radius * 0.72, 0), point + Vector2(inner, inner),
		point + Vector2(0, radius), point + Vector2(-inner, inner),
		point + Vector2(-radius * 0.72, 0), point + Vector2(-inner, -inner)], color)


func _draw_gate_lights() -> void:
	var brightness := 0.88 + (0.12 * sin(_clock * 8.0) if not reduced_motion else 0.0)
	draw_circle(BATTLEMENT_LAMP, 24.0, Color(ARROW, 0.08 * brightness), true, -1.0, true)
	draw_circle(BATTLEMENT_LAMP, 12.0, Color(ARROW, 0.17 * brightness), true, -1.0, true)
	draw_rect(Rect2(BATTLEMENT_LAMP + Vector2(-4, -5), Vector2(8, 10)), Color("#263043"))
	draw_rect(Rect2(BATTLEMENT_LAMP + Vector2(-2, -3), Vector2(4, 6)), Color(ARROW, brightness))


func _local_recoil(weapon: String) -> Vector2:
	if reduced_motion:
		return Vector2.ZERO
	var elapsed := 1.0 - float(_emplacement_recoil.get(weapon, 0.0)) / RECOIL_TIME
	# The sprite is at the muzzle when the shot starts; only the mount kicks back afterwards.
	var kick := sin(PI * elapsed) * (1.0 - elapsed) * float(EMPLACEMENT_KICK.get(weapon, 0.0))
	return Vector2(-kick * 1.65, kick * 0.30)


func _draw_emplacements() -> void:
	for weapon in EMPLACEMENT_WEAPONS:
		var muzzle := weapon_muzzle(weapon)
		var stain := Color("#82694d") if is_weapon_mounted(weapon) else Color("#645e57")
		match weapon:
			"bow":
				_draw_emplacement_mount(muzzle + Vector2(-27, 24), 40.0, stain)
			"sling":
				_draw_emplacement_mount(muzzle + Vector2(-22, 18), 43.0, stain)
			"crossbow":
				_draw_emplacement_mount(muzzle + Vector2(-32, 15), 62.0, stain)
		if not is_weapon_mounted(weapon):
			continue
		var loaded := int(_emplacement_ammo.get(weapon, 0)) > 0
		var position_value := muzzle + _local_recoil(weapon)
		match weapon:
			"bow":
				_draw_mounted_bow(position_value, loaded)
			"sling":
				_draw_mounted_sling(position_value, loaded)
			"crossbow":
				_draw_mounted_crossbow(position_value, loaded)
		_draw_cooldown_gauge(weapon, loaded)


func _draw_cooldown_gauge(weapon: String, loaded: bool) -> void:
	var at: Vector2 = EMPLACEMENT_GAUGES[weapon]
	const TRACK := Vector2(48.0, 7.0)
	var color := ARROW if weapon == "bow" else STONE if weapon == "sling" else BOLT
	# Keep the indicator fixed to the platform during weapon recoil.
	draw_rect(Rect2(at - Vector2(2, 2), TRACK + Vector2(4, 4)), Color("#121723"))
	draw_rect(Rect2(at - Vector2.ONE, TRACK + Vector2(2, 2)), Color("#83735e"), false, 1.0)
	draw_rect(Rect2(at, TRACK), Color("#363c45"))
	var fill := weapon_gauge_fill(weapon)
	if loaded and fill > 0.0:
		var length := TRACK.x * fill
		draw_rect(Rect2(at, Vector2(length, TRACK.y)), color.darkened(0.21 if fill < 1.0 else 0.0))
		draw_line(at + Vector2(0, 1), at + Vector2(length, 1), color.lightened(0.32), 1.0)
	elif not loaded:
		# A stationary dash distinguishes no ammunition from freshly fired.
		draw_rect(Rect2(at + Vector2(20, 3), Vector2(8, 1.5)), Color("#e39186"))


func _draw_emplacement_mount(center: Vector2, width: float, stain: Color) -> void:
	var left := center + Vector2(-width * 0.5, 0.0)
	var right := center + Vector2(width * 0.5, 0.0)
	# Stone-backed timber ledge. It remains after a locked weapon is omitted.
	_poly([left + Vector2(3, 2), left + Vector2(10, 13), left + Vector2(17, 10),
		right + Vector2(-3, 2)], Color("#29313b"))
	_poly([left + Vector2(-1, -2), right + Vector2(0, -2), right + Vector2(4, 3),
		left + Vector2(4, 4)], stain)
	draw_line(left + Vector2(3, 4), right + Vector2(4, 3), Color("#34353b"), 3.0, true)
	draw_line(left + Vector2(0, -2), right + Vector2(-2, -2), stain.lightened(0.23), 1.15, true)
	draw_circle(left + Vector2(7, 0), 1.5, Color("#b59a78"), true, -1.0, true)
	draw_circle(right + Vector2(-6, 0), 1.5, Color("#b59a78"), true, -1.0, true)


func _draw_mounted_bow(p: Vector2, loaded: bool) -> void:
	var amber := ARROW if loaded else ARROW.darkened(0.22)
	var wood := Color("#ad754c") if loaded else Color("#806b55")
	var limb := PackedVector2Array([
		p + Vector2(-18, -24), p + Vector2(-10, -20), p + Vector2(-6, -12), p + Vector2(-5, 0),
		p + Vector2(-8, 12), p + Vector2(-15, 21), p + Vector2(-23, 23),
	])
	draw_line(p + Vector2(-29, 24), p + Vector2(-12, 6), Color("#45382d"), 6.0, true)
	draw_line(p + Vector2(-28, 24), p + Vector2(-12, 7), Color("#8c7054"), 2.2, true)
	draw_polyline(limb, Color("#373034"), 7.7, true)
	draw_polyline(limb, wood, 4.5, true)
	draw_polyline(PackedVector2Array([limb[1] + Vector2(-1, -1), limb[2] + Vector2(-1, 0),
		limb[3] + Vector2(-1, 1), limb[4], limb[5] + Vector2(-1, 0)]), amber, 1.7, true)
	var draw_point := p + Vector2(-35 if loaded else -22, -2)
	draw_polyline(PackedVector2Array([limb[0], draw_point, limb[6]]), Color("#ded4b7", 0.90 if loaded else 0.62), 1.35, true)
	draw_line(p + Vector2(-8, -4), p + Vector2(-8, 6), Color("#725446"), 3.4, true)
	draw_circle(p + Vector2(-8, 1), 2.3, Color("#c4a26f"), true, -1.0, true)
	if loaded:
		_draw_nocked_bolt(draw_point, p, amber, 2.15)


func _draw_mounted_sling(p: Vector2, loaded: bool) -> void:
	var mint := STONE if loaded else STONE.darkened(0.23)
	var wood := Color("#847b56") if loaded else Color("#6b6557")
	var foot := p + Vector2(-22, 17)
	var pivot := p + Vector2(-11, 2)
	var fork_left := p + Vector2(-23, -20)
	var fork_right := p + Vector2(7, -16)
	var forks := PackedVector2Array([fork_left, p + Vector2(-20, -10), pivot, p + Vector2(2, -7), fork_right])
	draw_line(foot, pivot, Color("#303435"), 8.0, true)
	draw_line(foot, pivot, wood, 5.0, true)
	draw_polyline(forks, Color("#343535"), 7.2, true)
	draw_polyline(forks, wood, 4.4, true)
	draw_line(fork_left + Vector2(-0.6, -1), fork_left + Vector2(3.2, 6.3), mint, 2.35, true)
	draw_line(fork_right + Vector2(0.8, -1), fork_right + Vector2(-3.0, 5.8), mint, 2.35, true)
	draw_line(foot + Vector2(-1, -1), pivot + Vector2(-1, 1), Color("#be9e67"), 1.5, true)
	draw_circle(pivot, 2.45, Color("#58615a"), true, -1.0, true)
	var pouch := p + Vector2(-19.0 if loaded else -7.0, -1.6)
	draw_polyline(PackedVector2Array([fork_left + Vector2(0, 2), pouch, fork_right + Vector2(-1, 2)]),
		Color(mint, 0.91 if loaded else 0.59), 1.55, true)
	draw_line(pouch - Vector2(3, 1), pouch + Vector2(4, 0.5), Color("#383f42"), 2.6, true)
	if loaded:
		draw_circle(p + Vector2(-2.0, -1.0), 4.1, Color("#697d71"), true, -1.0, true)
		draw_circle(p + Vector2(-2.9, -2.1), 1.8, Color("#d2e4ba"), true, -1.0, true)


func _draw_mounted_crossbow(p: Vector2, loaded: bool) -> void:
	var violet := BOLT if loaded else BOLT.darkened(0.23)
	var wood := Color("#a97867") if loaded else Color("#836761")
	var stock := PackedVector2Array([p + Vector2(-65, 3), p + Vector2(-34, 6), p + Vector2(-31, 2),
		p + Vector2(-6, 2), p + Vector2(-2, 0)])
	draw_polyline(stock, Color("#302b32"), 9.4, true)
	draw_polyline(stock, wood, 6.2, true)
	draw_line(p + Vector2(-51, 1), p + Vector2(-3, -2), Color("#bba79a"), 2.45, true)
	draw_line(p + Vector2(-57, 10), p + Vector2(-35, 10), Color("#645656"), 2.4, true)
	var left_tip := p + Vector2(-25.0, -17.0)
	var right_tip := p + Vector2(-25.0, 17.0)
	var prod := PackedVector2Array([left_tip, p + Vector2(-15, -14), p + Vector2(-9, -8),
		p + Vector2(-8, 0), p + Vector2(-11, 9), p + Vector2(-16, 15), right_tip])
	draw_polyline(prod, Color("#37313d"), 6.2, true)
	draw_polyline(prod, Color("#9d7c9c") if loaded else Color("#837687"), 3.55, true)
	draw_line(prod[2], prod[3], violet, 1.6, true)
	draw_line(prod[3], prod[4], violet, 1.6, true)
	var notch := p + Vector2(-49.0 if loaded else -29.0, 0.0)
	draw_polyline(PackedVector2Array([left_tip, notch, right_tip]), Color(violet, 0.77 if loaded else 0.50), 1.2, true)
	draw_circle(p + Vector2(-35, 6), 2.15, Color("#a7988b"), true, -1.0, true)
	if loaded:
		_draw_nocked_bolt(notch, p, violet, 2.45)


func _draw_nocked_bolt(tail: Vector2, tip: Vector2, tint: Color, weight: float) -> void:
	var direction := (tip - tail).normalized()
	var right_edge := direction.orthogonal()
	var head_base := tip - direction * 5.7
	draw_line(tail, head_base, Color("#e9d5b7"), weight, true)
	_poly([tip, head_base + right_edge * 2.85, head_base - right_edge * 2.85], tint)
	draw_line(tail + right_edge * 2.0, tail + direction * 5.0, tint, 1.5, true)
	draw_line(tail - right_edge * 2.0, tail + direction * 5.0, tint, 1.5, true)


func _draw_trap(at: Vector2) -> void:
	var trap_center := at + Vector2(0, 2)
	draw_circle(trap_center, 17, Color(0.41, 0.86, 0.66, 0.13), true, -1.0, true)
	draw_arc(trap_center, 15.0, 0.0, TAU, 24, Color("#76d5ac"), 1.3, true)
	_poly([trap_center + Vector2(-11, 3), trap_center + Vector2(-6, -4), trap_center + Vector2(7, -4),
		trap_center + Vector2(11, 3)], Color("#5e8b75"))
	draw_rect(Rect2(trap_center + Vector2(-8, -1), Vector2(16, 3)), Color("#bcf3b0"))
	draw_circle(trap_center + Vector2(0, -2), 2.8, Color("#edf6b8"), true, -1.0, true)


func _draw_barricade() -> void:
	var center := _lane_point(_at(_barricade_x))
	if _barricade_hp <= 0:
		_draw_barricade_remains(center)
		return
	var hit := _barricade_hit_time / 0.19
	var twitch := sin(_barricade_hit_time * 64.0) * 4.0 * hit if not reduced_motion else 0.0
	var brace_start := center + Vector2(23.0 + twitch, -58)
	var brace_finish := center + Vector2(-16.0 + twitch, 32)
	draw_line(brace_start + Vector2(-9, 19), brace_finish + Vector2(-9, 19), Color("#191e26", 0.76), 14.0, true)
	var strap_start := brace_start + Vector2(-7, 3)
	var strap_finish := brace_finish + Vector2(-7, 5)
	draw_line(strap_start, strap_finish, Color("#292e2d"), 8.0, true)
	draw_line(strap_start, strap_finish, Color("#8b8578").lerp(Color("#f4d2a0"), hit * 0.62), 2.0, true)
	# Stakes are placed far-to-near across the route, with point and binding visible on each.
	for i in 6:
		var mix := i / 5.0
		var foot := brace_start.lerp(brace_finish, mix) + Vector2(0, 14)
		_draw_barrier_stake(foot, 27.0 + (i % 3) * 3.4, 10.5 + mix * 2.0, hit)
	for i in 4:
		draw_circle(strap_start.lerp(strap_finish, (i + 0.5) / 4.0), 1.6, Color("#d0baa0"), true, -1.0, true)
	var repair := _barricade_repair_time / 0.62
	var width := 57.0
	var bar := center + Vector2(-12, -110)
	var hp_fraction := float(_barricade_hp) / _barricade_max_hp
	draw_rect(Rect2(bar - Vector2(2, 2), Vector2(width + 4.0, 9.0)), Color("#152331", 0.96))
	draw_rect(Rect2(bar, Vector2(width, 5.0)), Color("#523c37"))
	var tint := Color("#df805c").lerp(Color("#ecd495"), hp_fraction).lerp(LEVEL_MINT, repair * 0.72)
	draw_rect(Rect2(bar, Vector2(width * hp_fraction, 5.0)), tint)
	var font := get_theme_default_font()
	_draw_float(font, bar + Vector2(0.0, -5.0), UI.text("바리케이드 %d/%d") % [_barricade_hp, _barricade_max_hp], tint, 13)


func _draw_barrier_stake(foot: Vector2, height: float, width: float, hit: float) -> void:
	var tip := foot + Vector2(20.0, -height)
	var outer := Color("#302b2b")
	var wood := Color("#916c4d").lerp(Color("#df9b74"), hit * 0.55)
	_poly([foot + Vector2(-width, 0), foot + Vector2(width * 0.48, -height * 0.68),
		tip, foot + Vector2(width * 1.9, -height * 0.60), foot + Vector2(width - 2.0, 1.0)], outer)
	_poly([foot + Vector2(-width + 2.0, -2), foot + Vector2(width * 0.55, -height * 0.65),
		tip - Vector2(1.0, -3.0), foot + Vector2(width * 1.78, -height * 0.57),
		foot + Vector2(width - 3.0, -1.0)], wood)
	draw_line(foot + Vector2(-1.0, -height * 0.30), foot + Vector2(12.0, -height * 0.38),
		Color("#c6b09b").lerp(Color("#ffe2ad"), hit * 0.62), 2.3, true)
	draw_line(foot + Vector2(-4.0, -3.0), tip + Vector2(-2.0, 9.0), Color("#d69960", 0.64), 1.35, true)


func _draw_barricade_remains(center: Vector2) -> void:
	var shadow := center + Vector2(-8, 12)
	draw_line(shadow + Vector2(22, -49), shadow + Vector2(-17, 43), Color("#1c2228", 0.52), 9.0, true)
	for i in 6:
		var point := center + Vector2(16.0 - i * 7.0, -48.0 + i * 16.2)
		var left := 8.0 + (i * 3) % 9
		var right := 9.0 + (i * 7) % 16
		var slope := -5.0 if i % 2 == 0 else 6.0
		_poly([point + Vector2(-left, 1), point + Vector2(-left + 7, -5),
			point + Vector2(right, slope), point + Vector2(right - 5, slope + 5),
			point + Vector2(-left + 3, 5)], Color("#46372e"))
		draw_line(point + Vector2(-left + 3.0, 0), point + Vector2(right - 5.0, slope + 1.0),
			Color("#9b7859"), 2.0, true)
		if i % 3 != 1:
			draw_line(point + Vector2(2.0, -2), point + Vector2(3.0, 4), Color("#8a8d84"), 2.3, true)


func _draw_enemy(enemy: Dictionary) -> void:
	var id := int(enemy.get("id", 0))
	var x := float(enemy.get("x", 0.0))
	var position_value := _lane_point(_foe_feet(x, id))
	var kind := String(enemy.get("kind", "walker"))
	var hurt := float(_hurt.get(id, 0.0)) / HIT_RECOIL_TIME
	var stunned := float(enemy.get("stun", 0.0)) > 0.0
	var slow_left := float(enemy.get("trap_slow", 0.0))
	if slow_left > 0.0:
		_draw_slow_status(position_value, kind, slow_left)
	var pose := _foe_reaction_pose(id)
	_draw_zombie(position_value, Vector2(pose.x, pose.y), kind, x, id, hurt, 1.0, pose.z)
	var hp := float(enemy.get("hp", 1))
	var max_hp := maxf(1.0, float(enemy.get("max_hp", 1)))
	var bar_width: float = {"dog": 36.0, "shield": 55.0, "bear": 64.0, "armor": 54.0}.get(kind, 40.0)
	if DefenseBattle.is_boss_kind(kind):
		bar_width = _zombie_height(kind) * 0.48
	var above := position_value + Vector2(-bar_width * 0.5, -_zombie_height(kind) - 6.0)
	draw_rect(Rect2(above - Vector2.ONE, Vector2(bar_width + 2.0, 6.0)), Color("#19242d"))
	draw_rect(Rect2(above, Vector2(bar_width, 4.0)), Color("#39514c"))
	var health := Color("#aad591").lerp(Color("#e48760"), 1.0 - hp / max_hp)
	draw_rect(Rect2(above, Vector2(bar_width * clampf(hp / max_hp, 0.0, 1.0), 4.0)), health)
	if stunned:
		for i in 2:
			var glint := position_value + Vector2(-13.0 + i * 24.0, -_zombie_height(kind) + (i * 11) % 7)
			draw_line(glint + Vector2(-3, 0), glint + Vector2(3, 0), STONE, 1.3, true)
			draw_line(glint + Vector2(0, -3), glint + Vector2(0, 3), STONE, 1.3, true)


func _foe_reaction_pose(id: int) -> Vector3:
	if reduced_motion:
		return Vector3.ZERO
	var hurt := clampf(float(_hurt.get(id, 0.0)) / HIT_RECOIL_TIME, 0.0, 1.0)
	var force: Vector2 = _hit_force.get(id, Vector2.ZERO)
	var progress := 1.0 - hurt
	var spring := minf(1.0, progress / 0.18) * pow(hurt, 1.8)
	var attack := clampf(float(_attack_lunge.get(id, 0.0)) / ENEMY_LUNGE_TIME, 0.0, 1.0)
	var commit := sin(PI * pow(1.0 - attack, 0.67)) if attack > 0.0 else 0.0
	return Vector3(force.x * spring, force.y * spring, force.x * spring * 0.010 - commit * 0.125)


func _draw_slow_status(feet: Vector2, kind: String, remaining: float) -> void:
	# Frost sits by the boots rather than using the overhead stun stars.
	# It never changes the enemy's visible stride or recenters a footfall.
	var span := clampf(_zombie_height(kind) * 0.32, 19.0, 49.0)
	var fade := clampf(remaining * 2.75, 0.24, 1.0)
	var edge := Color(SLOW_FROST, 0.72 * fade)
	var haze := Color(SLOW_FROST, 0.16 * fade)
	for side in [-1.0, 1.0]:
		var center := feet + Vector2(span * side, 3.0)
		draw_line(center + Vector2(-10.0, 0.0), center + Vector2(11.0, 0.0), haze, 5.0, true)
		draw_line(center + Vector2(-10.0, 0.0), center + Vector2(9.0, 0.0), edge, 1.5, true)
		draw_line(center + Vector2(4.0, 0.0), center + Vector2(8.0, -5.0), edge, 1.4, true)


func _zombie_height(kind: String) -> float:
	var tier := DefenseBattle.boss_tier(kind)
	if tier > 0:
		return BOSS_HEIGHTS[tier - 1]
	return float(ENEMY_HEIGHTS.get(kind, 90.0))


func _collapse_length(kind: String) -> float:
	return float({"dog": 0.56, "bear": 0.75}.get(kind, 0.84 if DefenseBattle.is_boss_kind(kind) else 0.65))


func _draw_collapse(p: Vector2, kind: String, t: float, subject_id: int, frame: AtlasTexture = null) -> void:
	var sprite: Texture2D = ENEMY_SPRITES.get(kind, ENEMY_SPRITES["walker"])
	var uv := Rect2(0.0, 0.0, 1.0, 1.0)
	var sole := 1.0
	if frame != null:
		sprite = frame
		uv = Rect2((frame.region.position + Vector2.ONE * 0.5) / frame.atlas.get_size(),
			(frame.region.size - Vector2.ONE) / frame.atlas.get_size())
		sole = RosterMotion.SOLE_Y
	var image_size := sprite.get_size()
	var height := _zombie_height(kind)
	var width := height * image_size.x / maxf(image_size.y, 1.0)
	var is_quadruped := kind in ["dog", "bear"]
	var heavy := kind == "bear" or DefenseBattle.is_boss_kind(kind)
	var collapse := smoothstep(0.07 if heavy else 0.0, 0.58 if heavy else 0.45, t)
	var contact := 0.40 if heavy else 0.32
	var fade := 1.0 - smoothstep(0.51 if heavy else 0.45, 0.95, t)
	var feet := p + Vector2(0, 1.5)
	var paint_texture := (sprite as AtlasTexture).atlas if sprite is AtlasTexture else sprite
	# Keep the feet on the collision point. The legs give in first, then the
	# torso folds at the cropped waist or animal shoulder rather than sliding.
	var split := float({"dog": 0.57, "bear": 0.62, "boss": 0.65, "shield": 0.66}.get(kind, 0.64))
	var shadow_width := width * lerpf(0.37, 0.48, collapse)
	draw_line(feet + Vector2(-shadow_width, 1), feet + Vector2(shadow_width, 1.0), Color("#151c25", fade * 0.52), 5.0, true)
	if fade > 0.0:
		var tint := Color(1.11, 1.07, 1.03, fade)
		var top_fold := collapse * (0.16 if is_quadruped else 0.79) if not reduced_motion else 0.0
		var lower_scale := lerpf(1.0, 0.25 if not reduced_motion else 0.82, collapse)
		var upper_scale := lerpf(1.0, 0.48 if is_quadruped else 0.23, collapse) if not reduced_motion else 1.0
		var rows := [0.0, split * 0.42, split * 0.75, split, split + (1.0 - split) * 0.51, 1.0]
		# Texture-region strips share both transformed edges, so the bend is
		# continuous rather than looking like the sprite was cut in two.
		for i in rows.size() - 1:
			var a: float = rows[i]
			var b: float = rows[i + 1]
			var from := _collapse_row(feet, a / sole, split, height * sole, lower_scale, upper_scale, top_fold)
			var to := _collapse_row(feet, b / sole, split, height * sole, lower_scale, upper_scale, top_fold)
			var half_width := Vector2(width * 0.5, 0.0)
			draw_polygon(PackedVector2Array([from - half_width, from + half_width, to + half_width, to - half_width]),
				PackedColorArray([tint]), PackedVector2Array([uv.position + Vector2(0, a * uv.size.y),
					uv.position + Vector2(uv.size.x, a * uv.size.y), uv.position + Vector2(uv.size.x, b * uv.size.y),
					uv.position + Vector2(0, b * uv.size.y)]), paint_texture)
	if t >= contact:
		var dust_time := (t - contact) / (1.0 - contact)
		_draw_dust(feet + Vector2(-height * 0.16, 1.0), dust_time, width,
			DefenseBattle.is_boss_kind(kind), subject_id)


func _collapse_row(feet: Vector2, fraction: float, split: float, height: float,
		lower_scale: float, upper_scale: float, top_fold: float) -> Vector2:
	if fraction >= split:
		var leg := 1.0 - fraction
		return feet - Vector2(height * top_fold * leg * 0.17, height * leg * lower_scale)
	var upper := split - fraction
	var bend := 0.17 * (1.0 - split) + upper * (0.85 + upper * 0.20)
	return feet - Vector2(height * top_fold * bend,
		height * ((1.0 - split) * lower_scale + upper * upper_scale))


func _draw_dust(center: Vector2, t: float, width: float, boss: bool, subject_id: int) -> void:
	var alpha := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.44, 1.0, t))
	var sweep := 1.0 - pow(1.0 - t, 2.45)
	var pool := width * (0.29 + sweep * 0.55) * (0.68 if reduced_motion else 1.0)
	var sand := Color("#a89c8e")
	draw_line(center - Vector2(pool, 0), center + Vector2(pool, 0),
		Color(sand, alpha * 0.14), 3.0 + sweep * (5.0 if boss else 3.0), true)
	var count := 4 if reduced_motion else 15 if boss else 9
	var seed := float(absi(subject_id) % 17) * 0.79
	for i in count:
		var phase := i * 1.31 + seed
		var drift := sin(phase) * pool * (0.48 + (i % 3) * 0.20)
		var height := (2.8 + (i * 7) % 15) * (1.3 if boss else 1.0)
		var p := center + Vector2(drift, -sin(PI * t) * height)
		var grain := Color(sand.lerp(Color("#6f7374"), float(i % 6) * 0.12), alpha * (0.25 + (i % 3) * 0.08))
		if i % 3 == 0:
			draw_circle(p, (1.9 + (i % 5) * 0.6) * (1.0 + t * 1.3), grain, true, -1.0, true)
		else:
			draw_line(p, p + Vector2(2.0 + t * 3.0, 0.6), grain, 1.2, true)


func _walk_sprite(kind: String, x: float, id: int) -> Texture2D:
	if not _walk_frames.has(kind):
		return ENEMY_SPRITES.get(kind, ENEMY_SPRITES["walker"])
	var frames: Array[AtlasTexture] = _walk_frames[kind]
	return frames[gait_frame_index(kind, x, id, frames.size())]


func _zombie_width(kind: String, sprite: Texture2D) -> float:
	return _zombie_height(kind) * sprite.get_width() / maxf(sprite.get_height(), 1.0)


func _draw_zombie(p: Vector2, recoil: Vector2, kind: String, x: float, id: int, hit: float, alpha: float,
		reaction_lean: float = 0.0) -> void:
	var count := get_gait_frame_count(kind)
	var sprite: Texture2D
	var cycles := 0.0
	var shape := Vector3(0.0, 1.0, 0.0)
	var roster_frame := RosterMotion.supports(kind) and count > 0
	if roster_frame:
		sprite = _walk_sprite(kind, x, id)
		shape.y = RosterMotion.SOLE_Y
	elif count == WALK_FRAME_COUNT or count == 6:
		cycles = 0.0 if reduced_motion else _gait_cycles(kind, x, id)
		shape = GroundedGait.sample(kind, cycles, count)
		sprite = _walk_frames[kind][int(shape.x)]
	else:
		sprite = ENEMY_SPRITES.get(kind, ENEMY_SPRITES["walker"])
	var height := _zombie_height(kind)
	var width := _zombie_width(kind, sprite)
	var feet := p + recoil
	var shadow_width := width * 0.37
	draw_line(p + Vector2(-shadow_width, 1.0), p + Vector2(shadow_width, 1.0),
		Color(0.03, 0.05, 0.10, alpha * 0.62), 5.0, true)
	var flash := clampf(hit, 0.0, 1.0)
	var tint := Color(1.16 + flash * 0.42, 1.12 + flash * 0.27, 1.10 + flash * 0.14, alpha)
	var rect := Rect2(feet + Vector2(-width * 0.5, -height * shape.y + 1.5), Vector2(width, height))
	if roster_frame:
		_draw_biped_frame(sprite as AtlasTexture, rect, tint, reaction_lean)
	elif not reduced_motion and count == WALK_FRAME_COUNT and BipedWalk.supports(kind):
		rect.position.y = feet.y - height * BipedWalk.SOLE_Y + 1.5
		if _mobile_walk_frames.has(kind):
			var frames: Array[AtlasTexture] = _mobile_walk_frames[kind]
			var frame := frames[GroundedGait.frame_index(cycles, frames.size())]
			_draw_mobile_biped(frame, rect, tint, reaction_lean)
		else:
			var frame := sprite as AtlasTexture
			BipedWalk.draw_legs(self, kind, rect, cycles, tint)
			BipedWalk.draw_torso(self, kind, rect, frame, tint, cycles, reaction_lean)
	elif absf(shape.z) > 0.001:
		var split := 0.64 if kind == "dog" or kind == "bear" else 0.62
		var shift := clampf(shape.z * width, -11.0, 11.0) * (1.0 - split) / (shape.y - split)
		_draw_planted_sprite(sprite as AtlasTexture, rect, split, shift, tint)
	else:
		draw_texture_rect(sprite, rect, false, tint)


func _draw_mobile_biped(frame: AtlasTexture, rect: Rect2, tint: Color, lean: float) -> void:
	var nominal := frame.region.size - Vector2.ONE * (MOBILE_WALK_GUTTER * 2.0)
	var pad := rect.size / nominal * MOBILE_WALK_GUTTER
	var box := Rect2(rect.position - pad, rect.size + pad * 2.0)
	_draw_biped_frame(frame, box, tint, lean)


func _draw_biped_frame(frame: AtlasTexture, box: Rect2, tint: Color, lean: float) -> void:
	if absf(lean) <= 0.002:
		draw_texture_rect(frame, box, false, tint)
		return
	# Single textured quad even during a stagger. Keep the base at the boots.
	var shift := Vector2(box.size.x * lean * 0.88, 0.0)
	var region := frame.region
	var atlas_size := frame.atlas.get_size()
	var a := (region.position + Vector2.ONE * 0.5) / atlas_size
	var b := (region.end - Vector2.ONE * 0.5) / atlas_size
	draw_polygon(PackedVector2Array([box.position + shift, Vector2(box.end.x, box.position.y) + shift,
		box.end, Vector2(box.position.x, box.end.y)]), PackedColorArray([tint]),
		PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), frame.atlas)


func _draw_planted_sprite(frame: AtlasTexture, rect: Rect2, split: float, shift: float, tint: Color) -> void:
	# Shear only the legs so correcting a foot doesn't also jerk the torso.
	var source := frame.region
	var divided := floorf(source.size.y * split)
	var upper := rect.size.y * divided / source.size.y
	var left := rect.position.x
	var right := rect.end.x
	var seam := rect.position.y + upper
	var atlas_size := frame.atlas.get_size()
	var x0 := (source.position.x + 0.5) / atlas_size.x
	var x1 := (source.end.x - 0.5) / atlas_size.x
	var y0 := (source.position.y + divided) / atlas_size.y
	var y1 := (source.end.y - 0.5) / atlas_size.y
	draw_texture_rect_region(frame.atlas, Rect2(rect.position, Vector2(rect.size.x, upper)),
		Rect2(source.position, Vector2(source.size.x, divided)), tint)
	draw_polygon(PackedVector2Array([Vector2(left, seam), Vector2(right, seam),
		Vector2(right + shift, rect.end.y), Vector2(left + shift, rect.end.y)]),
		PackedColorArray([tint]), PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0),
		Vector2(x1, y1), Vector2(x0, y1)]), frame.atlas)


func _draw_boss_health() -> void:
	for enemy in _enemies:
		if not DefenseBattle.is_boss_kind(enemy["kind"]):
			continue
		var width := 360.0
		var base := Vector2((_world.size.x - width) / 2.0, _world.position.y + 19.0)
		draw_rect(Rect2(base - Vector2(12, 4), Vector2(width + 24, 47)), Color("#231d26", 0.91))
		draw_rect(Rect2(base - Vector2(12, 4), Vector2(width + 24, 47)), Color("#b77555"), false, 1.0)
		var hp := maxf(0.0, float(enemy["hp"]))
		var max_hp := maxf(1.0, float(enemy["max_hp"]))
		var title := "%s  ·  %d / %d" % [UI.text(DefenseBattle.enemy_name(enemy["kind"])), ceili(hp), ceili(max_hp)]
		var font := get_theme_default_font()
		var heading_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		_draw_float(font, base + Vector2((width - heading_width) / 2.0, 21.0), title, Color("#ffd7a3"), 23)
		draw_rect(Rect2(base + Vector2(0, 29), Vector2(width, 5)), Color("#492a2c"))
		draw_rect(Rect2(base + Vector2(0, 29), Vector2(width * clampf(hp / max_hp, 0.0, 1.0), 5)), Color("#f1835e"))
		return


func _draw_projectile(shot: Dictionary) -> void:
	var t := clampf(float(shot["age"]) / float(shot["flight"]), 0.0, 1.0)
	var count := int(shot["salvo_size"])
	var centered := float(shot["salvo_index"]) - (count - 1.0) * 0.5
	var fan := centered * minf(22.0, 58.0 / maxf(1.0, count - 1.0))
	CombatVisuals.draw_projectile(self, shot["origin"], _lane_point(shot["target"]), t,
		String(shot["weapon"]), fan, 1.0, reduced_motion)


func _draw_effect(effect: Dictionary) -> void:
	var p: Vector2 = effect["at"]
	if effect["type"] not in ["ammo", "muzzle"]:
		p = _lane_point(p)
	var t := clampf(float(effect["age"]) / float(effect["life"]), 0.0, 1.0)
	var weapon := String(effect["weapon"])
	var tint := BOLT if weapon == "crossbow" else STONE if weapon == "sling" or weapon == "trap" else ARROW
	var amount := 1.0 - t
	var line_weight := 1.0 + amount
	var font := get_theme_default_font()
	match String(effect["type"]):
		"muzzle":
			var salvo_size := maxi(1, int(effect["text"]))
			var plume := 1.0 + minf(0.24, (salvo_size - 1.0) * 0.08) if not reduced_motion else 1.0
			var radius := (14.0 if weapon == "crossbow" else 10.0) * (0.38 + t * 0.60) * plume
			draw_circle(p, radius, Color(tint, amount * 0.26), true, -1.0, true)
			_poly([p + Vector2(-2, -radius), p + Vector2(radius * 1.55, 0), p + Vector2(-2, radius)],
				Color(tint.lerp(Color.WHITE, 0.60), amount * 0.67))
		"impact":
			CombatVisuals.draw_impact(self, p, float(effect["age"]), String(effect["text"]), weapon,
				bool(effect["stronger"]), reduced_motion, int(effect["subject_id"]))
		"spark":
			var limit := 4 if reduced_motion else 8
			for i in limit:
				var angle := PI * (0.07 + i * 0.282)
				var along := Vector2(cos(angle), sin(angle))
				var spark := p + along * (5.0 + (22.0 + i * 2.0) * t) + Vector2(2 + t * 7.0, t * t * 10.0)
				draw_line(spark, spark + along * (2.0 + amount * 5.0),
					Color(tint.lerp(Color.WHITE, amount * 0.4), amount), line_weight, true)
		"shock":
			var max_radius := 51.0
			var radius := 10.0 + max_radius * (1.0 - pow(amount, 2.4))
			var haze := amount * (0.14 if reduced_motion else 0.22)
			draw_circle(p, 26.0 + radius * 0.68, Color(tint, haze), true, -1.0, true)
			draw_arc(p, radius, 0.0, TAU, 48, Color(tint, amount * 0.9), 1.0 + amount * 4.0, true)
			draw_arc(p, radius * 0.74, 0.0, TAU, 32, Color("#fff2bd", amount * 0.56), 1.8, true)
			for i in (4 if reduced_motion else 11):
				var theta := i * 5.73
				var ash := p + Vector2(cos(theta), sin(theta)) * radius * (0.40 + (i % 4) * 0.077)
				draw_circle(ash, (3.5 + i % 3) * amount, Color(tint, amount * 0.51), true, -1.0, true)
		"damage":
			_draw_float(font, p + Vector2(7 + 14 * t, -15 * t), "−" + String(effect["text"]),
				Color("#fff0cc", amount), 14)
		"coin":
			var point := p + Vector2(-9 - t * 9, -25 * t)
			draw_circle(point, 4.0, Color("#e9b85b", amount), true, -1.0, true)
			draw_line(point + Vector2(0, -2), point + Vector2(0, 2), Color("#f7e3a1", amount), 1.5, true)
			_draw_float(font, point + Vector2(7, 5), String(effect["text"]), Color("#ffdc82", amount), 14)
		"ammo":
			var point := p - Vector2(0, 10.0 * t if not reduced_motion else 0.0)
			var gold := Color("#f2c26c", amount * 0.86)
			_poly([point + Vector2(-5, -2), point + Vector2(1, -2), point + Vector2(4, 0),
				point + Vector2(1, 2), point + Vector2(-5, 2)], gold)
			_draw_float(font, point + Vector2(8, 4), "+" + String(effect["text"]), gold, 12)
		"collapse":
			_draw_collapse(p, String(effect["text"]), t, int(effect["subject_id"]), effect.get("pose"))
		"splinters":
			_draw_barrier_splinters(p, t, effect["text"] == "broken")
		"repair":
			var center := p + Vector2(6, -22)
			var radius := 13.0 + t * (18.0 if reduced_motion else 30.0)
			draw_arc(center, radius, PI + 0.15, TAU - 0.1, 24, Color(LEVEL_MINT, amount * 0.57), 1.7, true)
			if not reduced_motion:
				_draw_glint(center + Vector2(13.0, -17.0 - t * 12.0), 5.2, Color(LEVEL_MINT, amount))
		"breach":
			var center := p + Vector2(-4, -24)
			draw_circle(center, 10.0 + 27.0 * t, Color(FIRE, amount * 0.27), true, -1.0, true)
			draw_arc(center, 12.0 + 22.0 * t, 0.0, TAU, 24, Color(FIRE, amount), 2.1, true)


func _draw_barrier_splinters(p: Vector2, t: float, broken: bool) -> void:
	var amount := 1.0 - smoothstep(0.12, 1.0, t)
	var spread := 1.0 - pow(1.0 - t, 2.2)
	var tint := Color("#d3a77a", amount * 0.76)
	for i in (3 if reduced_motion else 11 if broken else 6):
		var angle := i * 2.4 + 0.2
		var length := (11.0 + (i * 7) % 25) * spread * (1.0 if broken else 0.60)
		var center := p + Vector2(9.0, -20.0 + (i * 11) % 44)
		var grain := center + Vector2(cos(angle) * length, sin(angle) * length * 0.66 + t * t * 13.0)
		draw_line(grain, grain + Vector2(4.1, -2.4 + i % 3), tint, 1.4, true)
	if broken:
		_draw_dust(p + Vector2(-7, 12), t, 49.0, false, 7)


func _draw_float(font: Font, at: Vector2, value: String, tint: Color, font_size: int) -> void:
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 3, Color("#202837", tint.a * 0.84))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, tint)


func _draw_health() -> void:
	var p := Vector2(40, 374)
	var health_fraction := clampf(float(_wall_hp) / _max_wall_hp, 0.0, 1.0)
	draw_rect(Rect2(p - Vector2.ONE * 2, Vector2(100, 9)), Color("#16212e"))
	draw_rect(Rect2(p, Vector2(96, 5)), Color("#374858"))
	draw_rect(Rect2(p, Vector2(96 * health_fraction, 5)),
		Color("#ed866c").lerp(Color("#b4d795"), health_fraction))


func _poly(points: Array[Vector2], tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), tint)
