extends Node2D
## The physical tank and its entrance share a single coordinate system.
const Bubble = preload("res://game/bubble.gd")
const R := 51.0
const LEFT := 40.0
const RIGHT := 874.0
const TOP := 116.0
const BOTTOM := 752.0
const ENTRY := TOP + R + 2
const LOSS_TIME := 3.0
# A falling ball clears the spawn circle in about 0.47 s from rest.
const BLOCK_TIME := 0.60
const RELEASE_TIME := 0.55
var balls: Array = []
var quiet := {}
var anchors := {}
var height := 0.0
var countdown := 0.0
var full := false
var _blocked := 0.0
var _release := 0.0
var font: Font
signal impact(speed: float)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_wall(Vector2(457, BOTTOM + 60), Vector2(1100, 120))
	_wall(Vector2(457, TOP - 60), Vector2(1100, 120))
	for x in [LEFT - 60, RIGHT + 60]:
		_wall(Vector2(x, 434), Vector2(120, 800))


func _wall(at: Vector2, bounds: Vector2) -> void:
	var wall := StaticBody2D.new()
	var hit := CollisionShape2D.new()
	hit.shape = RectangleShape2D.new()
	hit.shape.size = bounds
	wall.position = at
	wall.add_child(hit)
	add_child(wall)


func clear() -> void:
	for child in get_children():
		if child is RigidBody2D:
			remove_child(child)
			child.queue_free()
	balls.clear()
	quiet.clear()
	anchors.clear()
	height = 0
	countdown = 0
	full = false
	_blocked = 0.0
	_release = 0.0


func put(id: String, caption: String, tint: int, at: Vector2, growth := 0, saved_radius := INF):
	var b = Bubble.new()
	b.setup(id, caption, tint, font, R)
	b.bounds = Rect2(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP)
	b.set_meta("tint", tint)
	b.position = at
	b.bounced.connect(func(speed): impact.emit(speed))
	add_child(b)
	if growth:
		b.set_mistakes(growth, saved_radius)
	balls.append(b)
	return b


func restore_pressure(elapsed: float, popping: bool) -> void:
	# Old checkpoints lack a timer and can contain more inflated area
	# than fits in the tank. Hold those piles before the first physics step.
	var area := 0.0
	for b in balls:
		area += PI * b.radius * b.radius
	if elapsed <= 0 and area <= (RIGHT - LEFT) * (BOTTOM - TOP):
		return
	countdown = clampf(elapsed, 0.0, LOSS_TIME)
	full = true
	_release = RELEASE_TIME if popping else 0.0
	measure(0.0)


func hit(at: Vector2):
	var nearest = null
	var best := INF
	for b in balls:
		var d := at.distance_to(b.position)
		if d <= b.radius and d < best:
			nearest = b
			best = d
	return nearest


func burst(b) -> void:
	balls.erase(b)
	quiet.erase(b)
	anchors.erase(b)
	b.pop()
	# Let a supporting bubble's neighbours collapse into the hole, even
	# when the popped bubble itself wasn't touching the entrance.
	if full:
		_release = RELEASE_TIME
		for other in balls:
			other.set_packed(false)


func find_answer(text: String):
	for b in balls:
		if b.caption == text:
			return b
	return null


# Subtract every occupied circle's horizontal chord from the possible spawn
# centres. Narrow gaps between columns count even when no fixed lane fits.
func gaps(settled_only: bool) -> Array[Vector2]:
	var spaces: Array[Vector2] = [Vector2(LEFT + R + 1, RIGHT - R - 1)]
	for b in balls:
		if settled_only and quiet.get(b, 0.0) < 0.22:
			continue
		var dy: float = absf(b.position.y - ENTRY)
		var span: float = R + b.radius + 1.0
		if dy >= span:
			continue
		var dx := sqrt(span * span - dy * dy)
		var lo: float = b.position.x - dx
		var hi: float = b.position.x + dx
		for i in range(spaces.size() - 1, -1, -1):
			var gap := spaces[i]
			if hi < gap.x or lo > gap.y:
				continue
			spaces.remove_at(i)
			if lo > gap.x:
				spaces.append(Vector2(gap.x, lo))
			if hi < gap.y:
				spaces.append(Vector2(hi, gap.y))
	return spaces


func drop(id: String, caption: String, tint: int) -> bool:
	var spaces := gaps(false)
	if spaces.is_empty():
		return false
	var gap: Vector2 = spaces.pick_random()
	put(id, caption, tint, Vector2(randf_range(gap.x, gap.y), ENTRY))
	return true


func measure(dt: float) -> void:
	height = 0.0
	for b in balls:
		# Observe travel, not solver impulses in a compressed pile. Even at
		# the apex of a bounce gravity moves a free ball >5 px in 220 ms.
		if anchors.has(b) and b.position.distance_squared_to(anchors[b]) < 25:
			quiet[b] = quiet.get(b, 0.0) + dt
		else:
			anchors[b] = b.position
			quiet[b] = 0.0
		if quiet[b] >= 0.22:
			height = maxf(height, (BOTTOM - b.position.y + b.radius) / (BOTTOM - TOP))

	# Motion inside a jam is not evidence of free space. Keep measuring the
	# actual entrance even when no single body is motionless for 220 ms.
	var blocked := gaps(false).is_empty()
	_blocked = _blocked + dt if blocked else 0.0
	_release = maxf(0.0, _release - dt)
	full = blocked and (full or _blocked >= BLOCK_TIME or (height > .66 and gaps(true).is_empty()))
	countdown = countdown + dt if full else 0.0
	if full:
		height = maxf(height, .82)
	for b in balls:
		b.hold_growth = blocked
		b.set_packed(full and _release <= 0.0)
