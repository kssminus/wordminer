class_name DefenseBattleView
extends Control
## Procedural 2D stage. World coordinates are presentation-only; the model owns hits.

const Campaign = preload("res://game/campaign.gd")
const BossVisuals = preload("res://game/boss_visuals.gd")
const Valley = preload("res://game/valley_sky.gd")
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
# Fixed board-space rectangles keep the art aligned with its ledge at every zoom.
const EmplacementMotion = preload("res://game/emplacement_motion.gd")
const MOUNT_RECTS := {
	"bow": Rect2(-76, -36, 80, 74),
	"sling": Rect2(-53, -23, 68, 52),
	"crossbow": Rect2(-84, -18, 86, 49),
}
const EMPLACEMENT_MUZZLES := {
	"bow": Vector2(158.0, 112.0),
	"sling": Vector2(153.0, 185.0),
	"crossbow": Vector2(187.0, 246.0),
}
const EMPLACEMENT_GAUGES := {
	"bow": Vector2(109.0, 150.0),
	"sling": Vector2(108.0, 218.0),
	"crossbow": Vector2(124.0, 283.0),
}
const FALLBACK_MUZZLE := Vector2(146.0, 256.0)
# Board-space heights leave the tallest antlers beneath the boss HUD even in the back row.
const BARRIER_COLOR := [Color.TRANSPARENT, Color("#9c714d"), Color("#b45e34"), Color("#936247"),
	Color("#808c97"), Color("#8cc2d9")]
const ENEMY_HEIGHTS := {"dog": 45.0, "runner": 83.0, "courier": 83.0, "herbalist": 89.0,
	"smith": 99.0, "ferryman": 99.0, "pilgrim": 88.0, "armor": 99.0, "shield": 100.0}
const HIT_RECOIL_TIME := 0.22
const ENEMY_LUNGE_TIME := 0.25
const STRONG_HIT_DAMAGE := 240.0
const DAMAGE_FLOAT_SECONDS := 1.12
const COIN_FLOAT_SECONDS := 2.16
const DAMAGE_FLOAT_SIZE := 17
const COIN_FLOAT_SIZE := 21
const COMBAT_FLOAT_TYPES := ["damage", "coin"]
const CROWD_DEPTHS := [-7.0, -3.5, 0.0, 3.5, 7.0]
const BATTLEMENT_LAMP := Vector2(67.0, 215.0)
const AMMO_MARK := Vector2(94.0, 217.0)
const ARROW := Color("#f8d483")
const STONE := Color("#b5e7ce")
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
var _barriers: Array = []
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
var _hit_times := [0.0, 0.0, 0.0]
var _repair_times := [0.0, 0.0, 0.0]
var _emplacement_levels := {"bow": 0, "sling": 1, "crossbow": 0}
var _has_ammo := true
var _emplacement_cooldown := {"bow": 0.0, "sling": 1.0, "crossbow": 0.0}
var _walk_frames: Dictionary = {}
var _mobile_walk_frames: Dictionary = {}


# All art uses one camera scale, including the road and its moving actors.
var _world := Rect2(Vector2.ZERO, BOARD)
var _zoom := 1.0
var _backdrop: TwilightBackdrop


class TwilightBackdrop extends Control:
	const GROUND := ["485340", "355340", "492f36", "1b2430", "2d4045", "392836"]
	const LIGHT := ["ffca6024", "f6ebad26", "ff7e4925", "3558941f", "9ad7dd19", "df537e26"]
	var period := 0
	var wall_level := 1
	var damage := 0
	var sky := Valley.new()
	var route_y := 302.0
	var world := Rect2(0, 0, 1000, 420)
	var zoom := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		sky.show_behind_parent = true
		add_child(sky)
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_set_transform(-world.position * zoom, 0.0, Vector2.ONE * zoom)
		var ground := Color(GROUND[period]).blend(Color(LIGHT[period]))
		var clear := Color(ground, 0)
		draw_polygon(PackedVector2Array([Vector2(0, 150), Vector2(world.size.x, 150),
			Vector2(world.size.x, 193), Vector2(0, 193)]), PackedColorArray([clear, clear, ground, ground]))
		_terrain()
		draw_rect(Rect2(0, 193, world.size.x, world.end.y - 193), Color(LIGHT[period]))
		if world.end.y > BOARD.y + 0.5:
			_foreground()
		_rampart()

	func _terrain() -> void:
		draw_rect(Rect2(0, 193, world.size.x, world.end.y - 193), Color(GROUND[period]))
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
		# In portrait the camera also shows a strip of grass in front of the road.
		for row in floori(maxf(0.0, world.end.y - 420.0) / 42.0):
			for tuft in ceili(world.size.x / 85.0):
				var x := fposmod(tuft * 85.0 + row * 53.0 + (tuft * 17) % 29, world.size.x)
				_grass(x, 426.0 + row * 42.0 + (tuft * 13 + row * 5) % 17, row * 11 + tuft)
		draw_rect(Rect2(0, world.end.y - 11, world.size.x, 11), Color("#1b2632"))
		draw_line(Vector2(0, world.end.y - 12), Vector2(world.end.x, world.end.y - 12), Color("#25343e"), 2.0)
		for i in ceili((world.end.x - 211.0) / 72.0):
			var x := float(211 + i * 72)
			draw_line(Vector2(x, 393), Vector2(x + 24, 393), Color(0.46, 0.55, 0.49, 0.17), 1.0)

	func _foreground() -> void:
		# Continue the arena's light falloff and add silhouettes along the near ridge.
		var seam := ArenaAtmosphere._light_sample(0.0, BOARD.y)
		var near := Color("#071622", 0.82)
		draw_polygon(PackedVector2Array([Vector2(0, BOARD.y), Vector2(world.size.x, BOARD.y),
			world.end, Vector2(0, world.end.y)]), PackedColorArray([seam, seam, near, near]))
		var extent := minf(175.0, world.end.y - BOARD.y)
		for i in ceili(world.size.x / 32):
			var x := float(i * 32)
			var rise := extent * (0.29 + 0.09 * cos(i * 0.64) + 0.045 * sin(i * 1.6))
			var foot := Vector2(x, world.end.y)
			var edge := 0.82 + 0.18 * sin(i * 1.9)
			var tint := Color("#0a1722", edge)
			_poly([foot - Vector2(31, 0), foot - Vector2(13, rise * 0.55), foot - Vector2(16, rise),
				foot - Vector2(0, rise * 0.65), foot + Vector2(3, -rise * 1.33),
				foot + Vector2(12, -rise * 0.46), foot + Vector2(27, -rise * 1.12),
				foot + Vector2(18, -rise * 0.39), foot + Vector2(39, 0)], tint)

	func _grass(x: float, y: float, seed: int) -> void:
		var height := float(3 + seed % 8)
		var tint := Color(GROUND[period]).lightened(0.13) if seed % 5 > 1 else Color(GROUND[period]).darkened(0.24)
		draw_polyline(PackedVector2Array([Vector2(x - height * 0.60, y - height * 0.72),
			Vector2(x, y), Vector2(x + 1.0, y - height), Vector2(x + 1.0, y),
			Vector2(x + height * 0.6, y - height * 0.44)]), tint, 1.45, true)

	func _rampart() -> void:
		if damage == 4:
			_rubble()
			return
		if wall_level <= 2:
			_stockade()
		else:
			_stonework()
		if damage:
			_fractures()

	func _stockade() -> void:
		draw_rect(Rect2(0, 154, 150, 230), Color("#332829"))
		for i in 10:
			var x := float(i * 15)
			var y := float(137 + (i % 3) * 3)
			var wood := Color("#785337") if i % 2 else Color("#926743")
			draw_rect(Rect2(x, y, 14, 380 - y), wood)
			_poly([Vector2(x, y), Vector2(x + 7, y - 22), Vector2(x + 14, y)], wood.lightened(0.2))
			draw_line(Vector2(x + 2, y), Vector2(x + 2, 377), Color("#d7a16c"), 1.6)
			draw_line(Vector2(x + 10, y + 7), Vector2(x + 8, 365), Color("#4a3026", 0.58), 1.4)
		if wall_level == 2:
			draw_line(Vector2(6, 359), Vector2(138, 168), Color("#4b3120"), 16, true)
			draw_line(Vector2(8, 362), Vector2(140, 171), Color("#b47840"), 10, true)
		for y in [151, 213, 332, 367]:
			draw_rect(Rect2(0, y, 153, 11), Color("#42312a"))
			draw_rect(Rect2(0, y, 153, 4), Color("#ac8563" if wall_level == 1 else "#8ca2bb"))
			for i in 5:
				draw_circle(Vector2(8 + i * 30, y + 5), 2, Color("#efc384"))
		draw_rect(Rect2(59, 242, 90, 94), Color("#251d1d"))
		for i in 7:
			draw_rect(Rect2(62 + i * 12, 247, 9, 85), Color("#593923"))
		for x in [53, 144]:
			draw_rect(Rect2(x, 236, 11, 110), Color("#af7b4c"))
		for y in [232, 273, 316]:
			draw_rect(Rect2(51, y, 107, 9), Color("#9f6946" if wall_level == 1 else "#678198"))
		draw_rect(Rect2(13, 179, 32, 34), Color("#311f1b"))
		draw_rect(Rect2(18, 183, 22, 25), Color("#ffc36d"))
		draw_rect(Rect2(27, 183, 4, 25), Color("#64432f"))

	func _rubble() -> void:
		draw_rect(Rect2(0, 359, 172, 25), Color("#1d2231"))
		for i in 35:
			var x := float(i * 59 % 153)
			var y := float(362 - (i * 37 % 92) * (1.0 - x / 191.0))
			var rubble := Color("#7a5341") if wall_level < 3 else Color("#505b69")
			_poly([Vector2(x, y), Vector2(x + 14, y - 12), Vector2(x + 31, y - 5),
				Vector2(x + 26, y + 6), Vector2(x + 8, y + 8)], rubble.lightened((i % 5) * 0.044))

	func _fractures() -> void:
		for i in damage * 2:
			var anchor := Vector2(25 + i * 19, 151 + (i * 73) % 154)
			var points := PackedVector2Array([anchor, anchor + Vector2(9, 17), anchor + Vector2(-3, 30),
				anchor + Vector2(7, 39), anchor + Vector2(-8, 66)])
			draw_polyline(points, Color("#d7c7b5", 0.55), 5.5, true)
			draw_polyline(points, Color("#231e27"), 3.6, true)
		if damage >= 2:
			_poly([Vector2(137, 252), Vector2(158, 243), Vector2(162, 274),
				Vector2(134, 295), Vector2(115, 274)], Color("#1f1e2b"))
		if damage >= 3:
			_poly([Vector2(54, 313), Vector2(68, 266), Vector2(90, 281), Vector2(108, 245),
				Vector2(143, 303), Vector2(161, 337), Vector2(79, 347)], Color("#1b1924"))

	func _stonework() -> void:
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
		if wall_level >= 4:
			for x in [10, 116]:
				draw_rect(Rect2(x, 130, 15, 243), Color("#384050"))
				draw_rect(Rect2(x, 130, 5, 243), Color("#8e9aaa"))
				for i in 10:
					draw_circle(Vector2(x + 8, 142 + i * 24), 2.1, Color("#ced1cf"))
		if wall_level >= 5:
			var rich := Color("#b74655") if wall_level == 5 else Color("#158883")
			draw_rect(Rect2(1, 132, 140, 5), Color("#eec274"))
			for x in [9, 87]:
				_poly([Vector2(x, 139), Vector2(x + 25, 139), Vector2(x + 25, 192),
					Vector2(x + 12, 204), Vector2(x, 192)], rich)
				draw_line(Vector2(x + 12, 147), Vector2(x + 12, 189), Color("#efc76a"), 3.0)
				draw_circle(Vector2(x + 12, 169), 6.2, Color("#ffdd8b"))
		if wall_level == 6:
			for x in [2, 96]:
				draw_rect(Rect2(x, 88, 32, 42), Color("#556879"))
				draw_rect(Rect2(x + 11, 96, 8, 18), Color("#ffbc64"))
				_poly([Vector2(x - 8, 88), Vector2(x + 15, 36), Vector2(x + 39, 88)], Color("#185763"))
				_poly([Vector2(x - 8, 88), Vector2(x + 15, 36), Vector2(x + 14, 88)], Color("#357e87"))
				draw_circle(Vector2(x + 15, 36), 3.5, Color("#f5cd78"))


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
	var viewport_size := get_viewport_rect().size
	var sky_share := 0.5 if viewport_size.y > viewport_size.x else 1.0
	_world = Rect2(Vector2(0, (BOARD.y - extent.y) * sky_share), extent)
	_backdrop.zoom = _zoom
	_backdrop.world = _world
	_backdrop.sky.size = Vector2(size.x, (200.0 - _world.position.y) * _zoom)
	_backdrop.sky.setup(_backdrop.period)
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
	var skins: Array[String] = []
	for kind in kinds:
		skins.append(BossVisuals.skin(kind))
		if kind == "twins":
			skins.append("pilgrim")
	for kind in _walk_frames.keys():
		if RosterMotion.supports(kind) and kind not in skins:
			_walk_frames.erase(kind)
	for kind in skins:
		if RosterMotion.supports(kind) and not _walk_frames.has(kind):
			var frames := RosterMotion.load_frames(kind)
			if not frames.is_empty():
				_walk_frames[kind] = frames


func get_gait_frame_count(kind: String) -> int:
	kind = BossVisuals.skin(kind)
	if not _walk_frames.has(kind):
		return 0
	return _walk_frames[kind].size()


func gait_frame_index(kind: String, x: float, id: int, count: int = WALK_FRAME_COUNT) -> int:
	if reduced_motion or count <= 1:
		return 0
	return GroundedGait.frame_index(_gait_cycles(kind, x, id), count)


func _gait_cycles(kind: String, x: float, id: int) -> float:
	var skin := BossVisuals.skin(kind)
	var first: Texture2D = _walk_frames[skin][0] if _walk_frames.has(skin) else ENEMY_SPRITES.get(skin, ENEMY_SPRITES["walker"])
	var fraction := RosterMotion.stride_fraction(skin) if RosterMotion.supports(skin) else GroundedGait.stride_fraction(skin)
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
	for i in _barriers.size():
		_hit_times[i] = maxf(0.0, float(_hit_times[i]) - delta)
		_repair_times[i] = maxf(0.0, float(_repair_times[i]) - delta)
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


func set_battle_state(battle: DefenseBattle) -> void:
	_enemies = battle.enemies
	_boss_active = false
	for enemy in _enemies:
		if DefenseBattle.is_boss_kind(enemy["kind"]):
			_boss_active = true
			break
	_wall_hp = battle.wall_hp
	_max_wall_hp = maxi(1, battle.max_wall_hp)
	_barriers = battle.barriers
	var damage := floori(clampf(1.0 - float(_wall_hp) / _max_wall_hp, 0.0, 1.0) * 4.0)
	var period := Campaign.period_for(battle.stage_number())
	if _backdrop.period != period or _backdrop.wall_level != battle.wall_level or _backdrop.damage != damage:
		_backdrop.period = period
		_backdrop.sky.setup(period)
		_backdrop.wall_level = battle.wall_level
		_backdrop.damage = damage
		_backdrop.queue_redraw()
	queue_redraw()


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


func set_emplacements(weapons: Dictionary, ammo: int, cooldowns: Dictionary = {}) -> void:
	_has_ammo = ammo > 0
	for weapon in EMPLACEMENT_WEAPONS:
		var state: Variant = weapons.get(weapon)
		if state is Dictionary:
			_emplacement_levels[weapon] = maxi(0, int(state.get("level", 0)))
		_emplacement_cooldown[weapon] = clampf(float(cooldowns.get(weapon, 1.0)), 0.0, 1.0)


func weapon_gauge_fill(weapon: String) -> float:
	if not is_weapon_mounted(weapon) or not _has_ammo:
		return 0.0
	return float(_emplacement_cooldown.get(weapon, 0.0))


func is_weapon_mounted(weapon: String) -> bool:
	return int(_emplacement_levels.get(weapon, 0)) > 0


func weapon_muzzle(weapon: String) -> Vector2:
	# Public logical-board coordinates, independent of pixel size and camera shake.
	return EMPLACEMENT_MUZZLES.get(weapon, FALLBACK_MUZZLE)


func reset_feedback() -> void:
	_shots.clear()
	_effects.clear()
	_hurt.clear()
	_hit_force.clear()
	_attack_lunge.clear()
	_shake = 0.0
	_celebration_age = -1.0
	_hit_times.fill(0.0)
	_repair_times.fill(0.0)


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


func _add_shot(event: Dictionary) -> void:
	var weapon := str(event.get("weapon", "bow"))
	var at := _at(float(event.get("x", 0.0)))
	var id := int(event.get("enemy_id", -1))
	var flight := maxf(0.06, float(event.get("flight", 0.16)))
	var salvo_size := maxi(1, int(event.get("salvo_size", 1)))
	var salvo_index := clampi(int(event.get("salvo_index", 0)), 0, salvo_size - 1)
	var origin := weapon_muzzle(weapon)
	_shots.append({"age": 0.0, "flight": flight, "origin": origin, "target": _target_at(at, id),
		"weapon": weapon, "enemy_id": id, "shot_id": int(event.get("shot_id", -1)),
		"salvo_size": salvo_size, "salvo_index": salvo_index, "fire_arrow": bool(event.get("fire_arrow", false))})


func restore_flight(shots: Array[Dictionary]) -> void:
	_shots.clear()
	for shot in shots:
		_add_shot(shot)
	sync_projectile_flight(shots)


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
			_add_shot(event)
			var origin := weapon_muzzle(weapon)
			var salvo_size := maxi(1, int(event.get("salvo_size", 1)))
			var salvo_index := int(event.get("salvo_index", 0))
			if salvo_index == 0:
				_add_effect("muzzle", origin, 0.19, weapon, str(salvo_size))
				_play(weapon)
		"hit":
			var damage := float(event.get("damage", 0.0))
			var lethal := bool(event.get("lethal", false))
			var burn := bool(event.get("burn", false))
			var material := _enemy_material(kind)
			var stronger := weapon == "crossbow" or damage >= STRONG_HIT_DAMAGE or lethal
			var feet := _foe_feet(float(event.get("x", 0.0)), id)
			if not burn:
				_hurt[id] = HIT_RECOIL_TIME
				_hit_force[id] = _hit_impulse(kind, stronger)
				var pierce_index := int(event.get("pierce_index", 0))
				if pierce_index == 0:
					_retire_projectile(weapon, event, id)
				_play(_enemy_hit_sound(kind))
				if not reduced_motion:
					_shake = maxf(_shake, 2.20 if stronger else 0.95)
				var point := _body_target(feet, kind)
				var shot_id := int(event.get("shot_id", -1))
				if pierce_index > 0 and shot_id >= 0:
					for i in range(_effects.size() - 1, -1, -1):
						var earlier := _effects[i]
						if earlier["type"] == "impact" and int(earlier.get("shot_id", -1)) == shot_id:
							_add_effect("pierce", point, 0.16, weapon)["from"] = earlier["at"]
							break
				var impact := _add_effect("impact", point,
					CombatVisuals.impact_duration(material, stronger), weapon, material, id, stronger)
				impact["shot_id"] = shot_id
			if roundi(damage * 10.0) > 0:
				_add_effect("damage", feet + Vector2(0, -_zombie_height(kind) * 0.85), DAMAGE_FLOAT_SECONDS,
					weapon, _format_damage(damage), id, stronger)["burn"] = burn
			if lethal:
				var collapse := _add_effect("collapse", feet, _collapse_length(kind), weapon, kind, id)
				if RosterMotion.supports(BossVisuals.skin(kind)) and get_gait_frame_count(kind) > 0:
					collapse["pose"] = _walk_sprite(kind, float(event["x"]), id)
		"spawn":
			if DefenseBattle.is_boss_kind(kind):
				_add_effect("spark", at + Vector2(-22.0, -_zombie_height(kind) * 0.74), 0.55, "crossbow")
				_play("boss_spawn")
		"kill":
			if DefenseBattle.is_boss_kind(kind):
				_play("boss_defeat")
			var coins := int(event.get("coins", 0))
			if coins > 0:
				var feet := _foe_feet(float(event.get("x", 0.0)), id)
				_add_effect("coin", feet + Vector2(0, -_zombie_height(kind) * 0.70), COIN_FLOAT_SECONDS,
					weapon, "+" + str(coins), id)
				_play("coin")
		"ammo_reloaded":
			var added := int(event.get("added", 0))
			if added > 0:
				_show_ammo_gain(weapon, added)
		"level_up":
			_celebration_age = 0.0
			_play("level_up")
		"purchase", "upgrade":
			_play(event["type"])
		"barricade_hit", "barricade_broken", "barricade_repaired":
			var index := int(event.get("index", 0))
			var contact := _at(DefenseBattle.BARRIER_X[index])
			if event.type == "barricade_repaired":
				_repair_times[index] = 0.62
				_add_effect("repair", contact, 0.64, "barrier")
				_play("barricade_repair")
				return
			var broken: bool = event.type == "barricade_broken"
			_hit_times[index] = 0.0 if broken else 0.19
			if id >= 0 and not reduced_motion:
				_attack_lunge[id] = ENEMY_LUNGE_TIME
			var fragments := _add_effect("splinters", contact, 0.62 if broken else 0.30,
				"barrier", "broken" if broken else "", id)
			fragments["level"] = int(_barriers[index].level) if index < _barriers.size() else 1
			if broken or int(event.get("hp", 1)) > 0:
				_play("barricade_break" if broken else "barricade_hit")
		"breach":
			var height := _zombie_height(kind)
			var contact := _foe_feet(0.0, id) - Vector2(16.0, height * 0.56)
			_add_effect("breach", contact, 0.46, "wall", "", id)
			if not reduced_motion:
				if id >= 0:
					_attack_lunge[id] = ENEMY_LUNGE_TIME
				_shake = maxf(_shake, 3.2)
			_play("breach")


func _play(key: String) -> void:
	if is_instance_valid(_audio):
		_audio.play(key)


func _enemy_material(kind: String) -> String:
	match BossVisuals.skin(kind):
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
		give = 0.56 - 0.011 * tier
	return Vector2(11.5, -3.2) * give * (1.0 if strong else 0.55)


func _format_damage(damage: float) -> String:
	var tenths := roundi(damage * 10.0)
	if tenths % 10 == 0:
		return str(roundi(tenths / 10.0))
	return "%.1f" % (tenths / 10.0)


func _add_effect(type_name: String, at: Vector2, life: float, weapon: String, text: String = "",
		subject_id: int = -1, stronger: bool = false) -> Dictionary:
	if _effects.size() >= 64 and type_name not in COMBAT_FLOAT_TYPES:
		for i in _effects.size():
			# The transient sprite budget must never cut a damage or loot label short.
			if _effects[i]["type"] not in COMBAT_FLOAT_TYPES:
				_effects.remove_at(i)
				break
	var effect := {"type": type_name, "at": at, "age": 0.0, "life": life,
		"weapon": weapon, "text": text, "subject_id": subject_id, "stronger": stronger}
	if type_name in COMBAT_FLOAT_TYPES:
		_place_combat_float(effect)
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
	# The wall, its mounts and all three gauges share the stationary background.
	draw_set_transform(origin, 0.0, board_scale)
	ArenaAtmosphere.draw_ambient(self, _clock, reduced_motion, _boss_active, _world.size.x, _backdrop.period)
	if _wall_hp > 0:
		_draw_gate_lights()
		_draw_emplacements()
	draw_set_transform(origin + shake, 0.0, board_scale)
	for index in _barriers.size():
		_draw_barricade(index)
	for effect in _effects:
		if effect["type"] == "collapse":
			_draw_effect(effect)
	for row in CROWD_DEPTHS.size():
		for enemy in _enemies:
			if _depth_slot(int(enemy.get("id", 0))) == row:
				_draw_enemy(enemy)
	# Keep shot origins and muzzle flashes aligned when another enemy is hit.
	draw_set_transform(origin, 0.0, board_scale)
	for shot in _shots:
		_draw_projectile(shot)
	for effect in _effects:
		if effect["type"] == "muzzle":
			_draw_effect(effect)
	draw_set_transform(origin + shake, 0.0, board_scale)
	for effect in _effects:
		if effect["type"] not in ["collapse", "muzzle"] and effect["type"] not in COMBAT_FLOAT_TYPES:
			_draw_effect(effect)
	draw_set_transform(origin, 0.0, board_scale)
	_draw_health()
	_draw_boss_health()
	_draw_level_up()
	# Draw labels in canvas pixels, not board units. A shallow landscape field
	# scales its scenery down without shrinking feedback or shaking the glyphs.
	draw_set_transform(Vector2.ZERO)
	_draw_combat_floats()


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


func _draw_emplacements() -> void:
	for weapon in EMPLACEMENT_WEAPONS:
		var muzzle := weapon_muzzle(weapon)
		var at: Vector2 = EMPLACEMENT_GAUGES[weapon]
		var mounted := is_weapon_mounted(weapon)
		_draw_emplacement_mount(at + Vector2(24, -7), 72.0 if weapon == "crossbow" else 58.0, mounted)
		if mounted:
			_draw_mounted_weapon(weapon, muzzle)
			_draw_cooldown_gauge(weapon, _has_ammo)


func _draw_mounted_weapon(weapon: String, muzzle: Vector2) -> void:
	var bounds: Rect2 = MOUNT_RECTS[weapon]
	bounds.position += muzzle
	EmplacementMotion.draw(self, weapon, bounds, _emplacement_cooldown[weapon], _has_ammo, reduced_motion)


func _draw_cooldown_gauge(weapon: String, loaded: bool) -> void:
	var at: Vector2 = EMPLACEMENT_GAUGES[weapon]
	const TRACK := Vector2(48.0, 7.0)
	var color := ARROW if weapon == "bow" else STONE if weapon == "sling" else BOLT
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


func _draw_emplacement_mount(center: Vector2, width: float, mounted: bool) -> void:
	var corner := center - Vector2(width * 0.5, 0)
	var edge := corner + Vector2(width, 0)
	var timber := Color("#895437") if mounted else Color("#68523f")
	_poly([corner, edge, edge + Vector2(-4, 6), corner + Vector2(6, 6)], Color("#261c18"))
	_poly([corner + Vector2(2, 1), edge - Vector2(2, 0), edge + Vector2(-5, 4),
		corner + Vector2(5, 4)], timber)
	draw_line(corner, edge, Color("#e4b27c") if mounted else Color("#96785a"), 1.6, true)
	for offset in [7.0, width - 8.0]:
		var pin := corner + Vector2(offset, 2)
		draw_rect(Rect2(pin - Vector2(3, 3), Vector2(6, 7)), Color("#262424"))
		draw_rect(Rect2(pin - Vector2(2, 2), Vector2(4, 4)), Color("#726d61"))
		draw_circle(pin, 1.1, Color("#edc189"), true, -1.0, true)


func _draw_barricade(index: int) -> void:
	var center := _lane_point(_at(DefenseBattle.BARRIER_X[index]))
	var hp := int(_barriers[index].hp)
	var level := int(_barriers[index].level)
	var capacity := int(DefenseBattle.BARRIER_HP[level])
	if hp <= 0:
		_draw_barricade_remains(center, level)
		return
	var hit := float(_hit_times[index]) / 0.19
	var twitch := sin(float(_hit_times[index]) * 64.0) * 4.0 * hit if not reduced_motion else 0.0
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
		var chipped := float(hp) / capacity < (i * 3 % 7) * 0.10
		var height := (26.0 + level * 2.5 + (i % 3) * 3.4) * (0.66 if chipped else 1.0)
		_draw_barrier_stake(foot, height, 10.5 + mix * 2.0, hit, level)
	for i in 4:
		draw_circle(strap_start.lerp(strap_finish, (i + 0.5) / 4.0), 1.6, Color("#d0baa0"), true, -1.0, true)
	var repair := float(_repair_times[index]) / 0.62
	var width := 57.0
	var bar := center + Vector2(-31, 78)
	var hp_fraction := float(hp) / capacity
	draw_rect(Rect2(bar - Vector2(2, 2), Vector2(width + 4.0, 9.0)), Color("#152331", 0.96))
	draw_rect(Rect2(bar, Vector2(width, 5.0)), Color("#523c37"))
	var tint := Color("#df805c").lerp(Color("#ecd495"), hp_fraction).lerp(LEVEL_MINT, repair * 0.72)
	draw_rect(Rect2(bar, Vector2(width * hp_fraction, 5.0)), tint)
	var font := get_theme_default_font()
	_draw_float(font, bar + Vector2(0.0, -5.0), "%d · %d/%d" % [index + 1, hp, capacity], tint, 14)


func _draw_barrier_stake(foot: Vector2, height: float, width: float, hit: float, level: int) -> void:
	var tip := foot + Vector2(20.0, -height)
	var outer := Color("#302b2b")
	var wood: Color = BARRIER_COLOR[level].lerp(Color("#df9b74"), hit * 0.55)
	_poly([foot + Vector2(-width, 0), foot + Vector2(width * 0.48, -height * 0.68),
		tip, foot + Vector2(width * 1.9, -height * 0.60), foot + Vector2(width - 2.0, 1.0)], outer)
	_poly([foot + Vector2(-width + 2.0, -2), foot + Vector2(width * 0.55, -height * 0.65),
		tip - Vector2(1.0, -3.0), foot + Vector2(width * 1.78, -height * 0.57),
		foot + Vector2(width - 3.0, -1.0)], wood)
	draw_line(foot + Vector2(-1.0, -height * 0.30), foot + Vector2(12.0, -height * 0.38),
		Color("#c6b09b").lerp(Color("#ffe2ad"), hit * 0.62), 2.3, true)
	draw_line(foot + Vector2(-4.0, -3.0), tip + Vector2(-2.0, 9.0), wood.lightened(0.35), 1.35, true)
	if level >= 2:
		var brace := Color("#69342a" if level == 2 else "#495767")
		var rivet := Color("#e2b268" if level < 5 else "#eeffff")
		draw_line(foot + Vector2(-4, -5), foot + Vector2(10, -7), brace, 5.5, true)
		draw_circle(foot + Vector2(4, -6), 1.8, rivet)
	if level >= 3:
		_poly([tip + Vector2(-11, 15), tip, tip + Vector2(2, 15)], Color("#c2d4de"))
		draw_line(tip, tip + Vector2(-9, 14), Color("#eaf7ff"), 1.6, true)
	if level == 5:
		draw_line(foot + Vector2(1, -14), foot + Vector2(17, -16), Color("#85edff"), 2.3, true)


func _draw_barricade_remains(center: Vector2, level: int) -> void:
	var shadow := center + Vector2(-8, 12)
	draw_line(shadow + Vector2(22, -49), shadow + Vector2(-17, 43), Color("#1c2228", 0.52), 9.0, true)
	for i in 6:
		var point := center + Vector2(16.0 - i * 7.0, -48.0 + i * 16.2)
		var left := 8.0 + (i * 3) % 9
		var right := 9.0 + (i * 7) % 16
		var slope := -5.0 if i % 2 == 0 else 6.0
		_poly([point + Vector2(-left, 1), point + Vector2(-left + 7, -5),
			point + Vector2(right, slope), point + Vector2(right - 5, slope + 5),
			point + Vector2(-left + 3, 5)], BARRIER_COLOR[level].darkened(0.54))
		draw_line(point + Vector2(-left + 3.0, 0), point + Vector2(right - 5.0, slope + 1.0),
			BARRIER_COLOR[level], 2.0, true)
		if i % 3 != 1:
			draw_line(point + Vector2(2.0, -2), point + Vector2(3.0, 4), Color("#8a8d84"), 2.3, true)


func _draw_enemy(enemy: Dictionary) -> void:
	var id := int(enemy.get("id", 0))
	var x := float(enemy.get("x", 0.0))
	var position_value := _lane_point(_foe_feet(x, id))
	var kind := String(enemy.get("kind", "walker"))
	var hurt := float(_hurt.get(id, 0.0)) / HIT_RECOIL_TIME
	var stunned := float(enemy.get("stun", 0.0)) > 0.0
	var is_boss := DefenseBattle.is_boss_kind(kind)
	var pose := _foe_reaction_pose(id)
	var clock := 0.0 if reduced_motion else _clock
	var height := _zombie_height(kind)
	if is_boss:
		BossVisuals.back(self, enemy, position_value, height, clock)
	var alpha := 0.22 if enemy.get("hidden", false) else 1.0
	_draw_zombie(position_value, Vector2(pose.x, pose.y), kind, x, id, hurt, alpha, pose.z, int(enemy.get("form", 1)))
	if is_boss:
		BossVisuals.front(self, enemy, position_value, height, clock)
	if float(enemy.get("haste", 0)) > 0.0:
		for i in 2:
			var p := position_value + Vector2(height * 0.17, -height * 0.33 + i * 8)
			draw_line(p, p + Vector2(24, 0), Color("#ffe69d", 0.79), 1.8, true)
	var burn_left := float(enemy.get("burn_left", 0.0))
	if burn_left > 0.0:
		_draw_burn_status(_body_target(position_value, kind), id, burn_left)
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


func _draw_burn_status(body: Vector2, id: int, remaining: float) -> void:
	var alpha := clampf(remaining * 2.0, 0.35, 1.0)
	draw_circle(body, 22.0, Color(FIRE, 0.15 * alpha), true, -1.0, true)
	for i in 3:
		var age := fposmod(_clock * 1.3 + i / 3.0 + id * 0.17, 1.0) if not reduced_motion else i / 3.0
		var ember := body + Vector2((i - 1) * 15.0, 10.0 - age * 34.0)
		draw_circle(ember, 3.0 - age, Color(FIRE.lerp(ARROW, age), alpha * (0.9 - age * 0.6)), true, -1.0, true)


func _zombie_height(kind: String) -> float:
	var tier := DefenseBattle.boss_tier(kind)
	if tier > 0:
		return 136.0 + tier * 3.0
	return float(ENEMY_HEIGHTS.get(kind, 90.0))


func _collapse_length(kind: String) -> float:
	return float({"dog": 0.56, "bear": 0.75}.get(kind, 0.84 if DefenseBattle.is_boss_kind(kind) else 0.65))


func _draw_collapse(p: Vector2, kind: String, t: float, subject_id: int, frame: AtlasTexture = null) -> void:
	var sprite: Texture2D = ENEMY_SPRITES.get(BossVisuals.skin(kind), ENEMY_SPRITES["walker"])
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
	var is_quadruped := BossVisuals.skin(kind) in ["dog", "bear"]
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
		var tint := Color(1.11, 1.07, 1.03, fade) * BossVisuals.paint(kind, 1)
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
	var skin := BossVisuals.skin(kind)
	if not _walk_frames.has(skin):
		return ENEMY_SPRITES.get(skin, ENEMY_SPRITES["walker"])
	var frames: Array[AtlasTexture] = _walk_frames[skin]
	return frames[gait_frame_index(kind, x, id, frames.size())]


func _zombie_width(kind: String, sprite: Texture2D) -> float:
	return _zombie_height(kind) * sprite.get_width() / maxf(sprite.get_height(), 1.0)


func _draw_zombie(p: Vector2, recoil: Vector2, kind: String, x: float, id: int, hit: float, alpha: float,
		reaction_lean: float = 0.0, form: int = 1) -> void:
	var skin := BossVisuals.skin(kind)
	var count := get_gait_frame_count(kind)
	var sprite: Texture2D
	var cycles := 0.0
	var shape := Vector3(0.0, 1.0, 0.0)
	var roster_frame := RosterMotion.supports(skin) and count > 0
	if roster_frame:
		sprite = _walk_sprite(kind, x, id)
		shape.y = RosterMotion.SOLE_Y
	elif count == WALK_FRAME_COUNT or count == 6:
		cycles = 0.0 if reduced_motion else _gait_cycles(kind, x, id)
		shape = GroundedGait.sample(skin, cycles, count)
		sprite = _walk_frames[skin][int(shape.x)]
	else:
		sprite = ENEMY_SPRITES.get(skin, ENEMY_SPRITES["walker"])
	var height := _zombie_height(kind)
	var width := _zombie_width(kind, sprite)
	var feet := p + recoil
	var shadow_width := width * 0.37
	var shadow := Color(0.03, 0.05, 0.10, alpha * 0.42)
	draw_line(p + Vector2(-shadow_width, 1.0), p + Vector2(shadow_width, 1.0), shadow, 2.3, true)
	draw_line(p + Vector2(-shadow_width * 0.73, 1.0), p + Vector2(shadow_width * 0.73, 1.0),
		Color(shadow, alpha * 0.28), 5.1, true)
	var flash := clampf(hit, 0.0, 1.0)
	var tint := Color(1.16 + flash * 0.42, 1.12 + flash * 0.27, 1.10 + flash * 0.14, alpha)
	tint *= BossVisuals.paint(kind, form)
	var rect := Rect2(feet + Vector2(-width * 0.5, -height * shape.y + 1.5), Vector2(width, height))
	if roster_frame:
		if kind == "twins":
			var second := _walk_sprite(kind, x, id + 1)
			var echo := Rect2(rect.position + Vector2(width * 0.38, -5), rect.size)
			_draw_biped_frame(second as AtlasTexture, echo, Color(tint, 0.56), reaction_lean)
			rect.position.x -= width * 0.21
		_draw_biped_frame(sprite as AtlasTexture, rect, tint, reaction_lean)
	elif not reduced_motion and count == WALK_FRAME_COUNT and BipedWalk.supports(skin):
		rect.position.y = feet.y - height * BipedWalk.SOLE_Y + 1.5
		if _mobile_walk_frames.has(skin):
			var frames: Array[AtlasTexture] = _mobile_walk_frames[skin]
			var frame := frames[GroundedGait.frame_index(cycles, frames.size())]
			_draw_mobile_biped(frame, rect, tint, reaction_lean)
		else:
			var frame := sprite as AtlasTexture
			BipedWalk.draw_legs(self, skin, rect, cycles, tint)
			BipedWalk.draw_torso(self, skin, rect, frame, tint, cycles, reaction_lean)
	elif sprite is AtlasTexture and (absf(shape.z) > 0.001 or absf(reaction_lean) > 0.002):
		var split := 0.64 if skin in ["dog", "bear"] else 0.62
		var shift := clampf(shape.z * width, -11.0, 11.0) * (1.0 - split) / (shape.y - split)
		_draw_planted_sprite(sprite as AtlasTexture, rect, split, shift, tint, reaction_lean)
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


func _draw_planted_sprite(frame: AtlasTexture, rect: Rect2, split: float, shift: float, tint: Color, lean: float) -> void:
	# Keep each paw planted while the shoulders lean into the gate.
	var source := frame.region
	var divided := floorf(source.size.y * split)
	var upper := rect.size.y * divided / source.size.y
	var left := rect.position.x
	var right := rect.end.x
	var seam := rect.position.y + upper
	var atlas_size := frame.atlas.get_size()
	var x0 := (source.position.x + 0.5) / atlas_size.x
	var x1 := (source.end.x - 0.5) / atlas_size.x
	var y_top := (source.position.y + 0.5) / atlas_size.y
	var y0 := (source.position.y + divided) / atlas_size.y
	var y1 := (source.end.y - 0.5) / atlas_size.y
	var shoulder_shift := lean * rect.size.x
	draw_polygon(PackedVector2Array([Vector2(left + shoulder_shift, rect.position.y),
		Vector2(right + shoulder_shift, rect.position.y), Vector2(right, seam), Vector2(left, seam)]),
		PackedColorArray([tint]), PackedVector2Array([Vector2(x0, y_top), Vector2(x1, y_top),
		Vector2(x1, y0), Vector2(x0, y0)]), frame.atlas)
	draw_polygon(PackedVector2Array([Vector2(left, seam), Vector2(right, seam),
		Vector2(right + shift, rect.end.y), Vector2(left + shift, rect.end.y)]),
		PackedColorArray([tint]), PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0),
		Vector2(x1, y1), Vector2(x0, y1)]), frame.atlas)


func _draw_boss_health() -> void:
	for enemy in _enemies:
		if not DefenseBattle.is_boss_kind(enemy["kind"]):
			continue
		var width := 360.0
		# Reserve the right-hand navigation strip even at narrow aspect ratios.
		var right_limit := _world.end.x - 530.0 / _zoom
		var left := minf((_world.size.x - width) / 2.0, right_limit - width - 12.0)
		var base := Vector2(left, _world.position.y + 19.0)
		if left * _zoom < 340.0:
			base = Vector2((_world.size.x - width) / 2.0, _world.position.y + 78.0 / _zoom)
		draw_rect(Rect2(base - Vector2(12, 4), Vector2(width + 24, 47)), Color("#231d26", 0.91))
		draw_rect(Rect2(base - Vector2(12, 4), Vector2(width + 24, 47)), Color("#b77555"), false, 1.0)
		var hp := maxf(0.0, float(enemy["hp"]))
		var max_hp := maxf(1.0, float(enemy["max_hp"]))
		var title := "%s  ·  %d / %d" % [DefenseBattle.enemy_name(enemy["kind"]), ceili(hp), ceili(max_hp)]
		if enemy.kind == "apocalypse":
			title += "  " + ["I", "II", "III"][int(enemy.get("form", 1)) - 1]
		var warning := float(enemy.get("warning", 0.0))
		if warning > 0.0:
			title = "!  " + title
			draw_rect(Rect2(base + Vector2(0, 38), Vector2(width * (1 - warning * 0.5), 3)), Color("#ffbc5c"))
		var font := get_theme_default_font()
		var font_size := 23
		var heading_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		while heading_width > width and font_size > 12:
			font_size -= 1
			heading_width = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_draw_float(font, base + Vector2((width - heading_width) / 2.0, 21.0), title,
			Color("#ffbf68" if warning > 0.0 else "#ffd7a3"), font_size)
		draw_rect(Rect2(base + Vector2(0, 29), Vector2(width, 5)), Color("#492a2c"))
		draw_rect(Rect2(base + Vector2(0, 29), Vector2(width * clampf(hp / max_hp, 0.0, 1.0), 5)), Color("#f1835e"))
		return


func _draw_projectile(shot: Dictionary) -> void:
	var t := clampf(float(shot["age"]) / float(shot["flight"]), 0.0, 1.0)
	var count := int(shot["salvo_size"])
	var centered := float(shot["salvo_index"]) - (count - 1.0) * 0.5
	var fan := centered * minf(22.0, 58.0 / maxf(1.0, count - 1.0))
	var origin: Vector2 = shot["origin"]
	var target := _lane_point(shot["target"])
	var weapon := String(shot["weapon"])
	if bool(shot.get("fire_arrow", false)):
		var tip := CombatVisuals.projectile_position(origin, target, t, weapon, fan)
		draw_circle(tip, 13.0, Color(FIRE, 0.26), true, -1.0, true)
		if not reduced_motion:
			var prior := CombatVisuals.projectile_position(origin, target, t - 0.045, weapon, fan)
			draw_line(prior, tip, Color(FIRE, 0.64), 5.0, true)
	CombatVisuals.draw_projectile(self, origin, target, t, weapon, fan, 1.0, reduced_motion)


func _draw_effect(effect: Dictionary) -> void:
	var p: Vector2 = effect["at"]
	if effect["type"] not in ["ammo", "muzzle"]:
		p = _lane_point(p)
	var t := clampf(float(effect["age"]) / float(effect["life"]), 0.0, 1.0)
	var weapon := String(effect["weapon"])
	var tint := BOLT if weapon == "crossbow" else STONE if weapon == "sling" or weapon == "barrier" else ARROW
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
		"pierce":
			var from := _lane_point(effect["from"])
			draw_line(from, p, Color(BOLT, amount * 0.44), 4.0, true)
			draw_line(from, p, Color("#fff3fb", amount * 0.61), 1.3, true)
		"spark":
			var limit := 4 if reduced_motion else 8
			for i in limit:
				var angle := PI * (0.07 + i * 0.282)
				var along := Vector2(cos(angle), sin(angle))
				var spark := p + along * (5.0 + (22.0 + i * 2.0) * t) + Vector2(2 + t * 7.0, t * t * 10.0)
				draw_line(spark, spark + along * (2.0 + amount * 5.0),
					Color(tint.lerp(Color.WHITE, amount * 0.4), amount), line_weight, true)
		"ammo":
			var point := p - Vector2(0, 10.0 * t if not reduced_motion else 0.0)
			var gold := Color("#f2c26c", amount * 0.86)
			_poly([point + Vector2(-5, -2), point + Vector2(1, -2), point + Vector2(4, 0),
				point + Vector2(1, 2), point + Vector2(-5, 2)], gold)
			_draw_float(font, point + Vector2(8, 4), "+" + String(effect["text"]), gold, 12)
		"collapse":
			_draw_collapse(p, String(effect["text"]), t, int(effect["subject_id"]), effect.get("pose"))
		"splinters":
			_draw_barrier_splinters(p, t, effect["text"] == "broken", int(effect["level"]))
		"repair":
			var center := p + Vector2(6, -22)
			var radius := 13.0 + t * (18.0 if reduced_motion else 30.0)
			draw_arc(center, radius, PI + 0.15, TAU - 0.1, 24, Color(LEVEL_MINT, amount * 0.57), 1.7, true)
			if not reduced_motion:
				_draw_glint(center + Vector2(13.0, -17.0 - t * 12.0), 5.2, Color(LEVEL_MINT, amount))
		"breach":
			draw_circle(p, 10.0 + 27.0 * t, Color(FIRE, amount * 0.27), true, -1.0, true)
			draw_arc(p, 12.0 + 22.0 * t, 0.0, TAU, 24, Color(FIRE, amount), 2.1, true)


func _combat_float_layout(effect: Dictionary, font: Font) -> Dictionary:
	var is_coin: bool = effect["type"] == "coin"
	var font_size := COIN_FLOAT_SIZE if is_coin else DAMAGE_FLOAT_SIZE
	var label := ("" if is_coin else "−") + String(effect["text"])
	var label_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var crest := font.get_ascent(font_size)
	var extent := Vector2(label_width + (17.0 if is_coin else 0.0), font.get_height(font_size))
	var t := clampf(float(effect["age"]) / float(effect["life"]), 0.0, 1.0)
	var p := (_lane_point(effect["at"]) - _world.position) * _zoom
	var travel := Vector2(-9.0, -25.0) if is_coin else Vector2(14.0, -15.0)
	if not reduced_motion:
		p += travel * _zoom * t
	var row_offset := float(effect.get("float_row", 0)) * (extent.y + 3.0)
	# Align the whole coin group to the left and the whole damage label to
	# the right of the enemy. Even a long damage value cannot cover its loot.
	p.x += -14.0 - extent.x if is_coin else 18.0
	p.x = clampf(p.x, 4.0, maxf(4.0, size.x - extent.x - 4.0))
	p.y = clampf(p.y - crest + row_offset, 4.0, maxf(4.0, size.y - extent.y - 4.0))
	var alpha := 1.0 - smoothstep(0.38, 1.0, t)
	var ink := Color("#ffdc82") if is_coin else (FIRE if bool(effect.get("burn", false)) else Color("#fff0cc"))
	return {"rect": Rect2(p, extent), "label": label, "font_size": font_size, "crest": crest,
		"tint": Color(ink, alpha), "is_coin": is_coin}


func _place_combat_float(effect: Dictionary) -> void:
	var font := get_theme_default_font()
	var nearby: Array[Rect2] = []
	var anchor: Rect2 = _combat_float_layout(effect, font)["rect"]
	for other in _effects:
		if other["type"] in COMBAT_FLOAT_TYPES:
			var rect: Rect2 = _combat_float_layout(other, font)["rect"]
			if rect.end.x + 14.0 * _zoom >= anchor.position.x and rect.position.x - 14.0 * _zoom <= anchor.end.x:
				nearby.append(rect)
	if nearby.is_empty():
		return
	# Reserve a row once so the arrival or expiry of other labels never
	# snaps a label off its slow, continuous trajectory.
	for row in [0, -1, 1, -2, 2, -3, 3]:
		effect["float_row"] = row
		var rect: Rect2 = _combat_float_layout(effect, font)["rect"]
		var blocked := false
		for other in nearby:
			if rect.grow(3.0).intersects(other):
				blocked = true
				break
		if not blocked:
			return
	effect["float_row"] = 0


func _draw_combat_floats() -> void:
	var font := get_theme_default_font()
	for effect in _effects:
		if effect["type"] not in COMBAT_FLOAT_TYPES:
			continue
		var entry := _combat_float_layout(effect, font)
		var rect: Rect2 = entry["rect"]
		var p := rect.position + Vector2(0.0, float(entry["crest"]))
		var tint: Color = entry["tint"]
		if bool(entry["is_coin"]):
			var icon := rect.position + Vector2(6.0, rect.size.y * 0.5)
			draw_circle(icon, 6.0, Color("#312422", tint.a), true, -1.0, true)
			draw_circle(icon, 4.5, Color("#e9b85b", tint.a), true, -1.0, true)
			draw_line(icon + Vector2(0, -2), icon + Vector2(0, 2), Color("#fff0ad", tint.a), 1.5, true)
			p.x += 17.0
		_draw_float(font, p, String(entry["label"]), tint, int(entry["font_size"]))


func _draw_barrier_splinters(p: Vector2, t: float, broken: bool, level: int) -> void:
	var amount := 1.0 - smoothstep(0.12, 1.0, t)
	var spread := 1.0 - pow(1.0 - t, 2.2)
	var tint := Color(BARRIER_COLOR[level].lightened(0.35), amount * 0.92)
	for i in (3 if reduced_motion else 11 if broken else 6):
		var angle := i * 2.4 + 0.2
		var length := (11.0 + (i * 7) % 25) * spread * (1.0 if broken else 0.60)
		var center := p + Vector2(9.0, -20.0 + (i * 11) % 44)
		var grain := center + Vector2(cos(angle) * length, sin(angle) * length * 0.66 + t * t * 13.0)
		if level >= 4:
			_draw_glint(grain, 4.1 * amount, tint)
		else:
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
