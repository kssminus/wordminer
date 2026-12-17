extends RigidBody2D

signal bounced(speed: float)

const COLORS := [Color("4aded3"), Color("54bcff"), Color("ffcc46"), Color("ff907c"), Color("b69afa")]
const POINTS := 32
const GROW_TIME := 0.35
const SHAKE_TIME := 0.25
const POP_TIME := 0.10

# UVs move with the skin so highlights bend with the contact patches.
const SOAP := """
shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.15;
	float r = length(p);
	vec3 tint = COLOR.rgb;
	float edge = smoothstep(0.52, 0.93, r);
	vec3 c = mix(tint, vec3(1.0), 0.55 - edge * 0.53 - p.y * 0.14);
	// Light from the sky, reflected light below, a thin dark rim.
	float sky = 1.0 - smoothstep(0.70, 0.78, length((p + vec2(0.03, 0.51)) * vec2(0.98, 1.35)));
	c = mix(c, vec3(1.0), 0.19 * sky);
	float glow = 1.0 - smoothstep(0.0, 0.19, abs(r - 0.82));
	c = mix(c, vec3(1.0), glow * smoothstep(0.3, 0.92, p.y) * 0.66);
	c = mix(c, tint * vec3(0.76, 0.79, 0.85), smoothstep(0.92, 0.97, r));
	c = mix(c, vec3(1.0), 0.88 * (1.0 - smoothstep(0.0, 0.04, abs(r - 0.914))));
	// Curved glints along the upper left and lower right.
	float arc = 1.0 - smoothstep(0.042, 0.078, abs(r - 0.747));
	c = mix(c, vec3(1.0), arc * (1.0 - smoothstep(0.15, 0.26, length(p + vec2(0.43, 0.61)))));
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.058, 0.084, length(p + vec2(0.68, 0.285))));
	c = mix(c, vec3(1.0), 0.8 * (1.0 - smoothstep(0.033, 0.058, length(p - vec2(0.595, 0.51)))));
	float body = 1.0 - smoothstep(0.979, 1.013, r);
	float shade = 1.0 - smoothstep(0.96, 1.06, length(p - vec2(0.012, 0.082)));
	c = mix(vec3(0.14, 0.31, 0.5), c, body);
	COLOR = vec4(c, COLOR.a * mix(0.16 * shade, 0.88 + 0.12 * edge, body));
}
"""

static var _material: ShaderMaterial
static var _white: ImageTexture
static var _directions := PackedVector2Array()

var word_id: String
var caption: String
var radius: float
var bounds: Rect2
var hold_growth := false
var mistakes := 0
var hint := false:
	set(value):
		if value != hint:
			hint = value
			queue_redraw()

var _base: float
var _font: Font
var _font_size: int
var _caption_scale := 1.0
var _lines := PackedStringArray()
var _line_positions := PackedVector2Array()
var _circle := CircleShape2D.new()
var _skin := Polygon2D.new()
var _pressure := PackedFloat32Array()
var _stretch := PackedFloat32Array()
var _velocity := PackedFloat32Array()
var _moving := true
var _growth_from: float
var _growth_elapsed := 0.0
var _growth_time := 0.0
var _shake := 0.0
var _burst := 0.0
var _sparkle := 0.0
var _bounce_cooldown := 0.0
var _last_velocity := Vector2.ZERO


func setup(id: String, text: String, color_index: int, font: Font, base_radius: float) -> void:
	word_id = id
	caption = text
	_base = base_radius
	radius = _base
	_font = font
	_font_size = roundi(_base * 0.65)
	_layout_caption()
	lock_rotation = true
	linear_damp = 0.25
	max_contacts_reported = 8
	contact_monitor = true
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.13
	physics_material_override.bounce = 0.28
	var collider := CollisionShape2D.new()
	_circle.radius = radius
	# Distribute penetration correction over several ticks. Correcting an
	# entire overlap at once makes tightly packed neighbours swap offsets.
	_circle.custom_solver_bias = 0.15
	collider.shape = _circle
	add_child(collider)
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = Shader.new()
		_material.shader.code = SOAP
		var pixel := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		pixel.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(pixel)
		for i in POINTS:
			_directions.append(Vector2.from_angle(TAU * i / POINTS))
	var uv := PackedVector2Array()
	for direction in _directions:
		uv.append((direction + Vector2.ONE) * 0.5)
	_skin.texture = _white
	_skin.uv = uv
	_skin.material = _material
	_skin.color = COLORS[posmod(color_index, COLORS.size())]
	_skin.show_behind_parent = true
	add_child(_skin)
	_pressure.resize(POINTS)
	_stretch.resize(POINTS)
	_velocity.resize(POINTS)
	_update_skin()


func _layout_caption() -> void:
	# Wrap English phrases only for drawing. Answer checks and saves use the full caption.
	var latin := caption.replace(" ", "").is_valid_ascii_identifier()
	_lines = caption.split(" ") if latin else PackedStringArray([caption])
	var width := _base * (1.7 if latin else 1.53)
	if word_id.begins_with("ja-") and caption.length() >= 5:
		# Keep small kana and vowel extensions with the preceding sound.
		# Long captions occupy a shorter vertical band, leaving a wider chord.
		width = _base * 1.72
	var min_size := roundi(_base * .34) if latin else 10
	if _lines.size() > 1:
		width = _base * 1.48
		_font_size = roundi(_base * .45)
	for line in _lines:
		while _font_size > min_size and _font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_size).x > width:
			_font_size -= 1
	for i in _lines.size():
		var measured := _font.get_string_size(_lines[i],HORIZONTAL_ALIGNMENT_LEFT,-1,_font_size)
		_caption_scale = minf(_caption_scale, width / maxf(measured.x, 1.0))
		var pos := -0.5 * measured
		pos.y += _font.get_ascent(_font_size) + (i - (_lines.size()-1)*.5)*_font_size*1.06
		_line_positions.append(pos)


# A restored game starts at its saved size, without replaying the mistake.
func set_mistakes(count: int, saved_radius := INF) -> void:
	mistakes = clampi(count, 0, 5)
	# A blocked board can have partially grown bubbles. Restoring their
	# target size immediately would push their neighbours apart on load.
	var target := _base * (1.0 + mistakes * 0.1)
	radius = clampf(saved_radius, _base, target)
	_growth_from = radius
	_growth_elapsed = 0.0
	_growth_time = GROW_TIME * (target - radius) / (_base * 0.1)
	_circle.radius = radius
	_update_skin()


func set_packed(packed: bool) -> void:
	if freeze == packed:
		return
	# Don't store impact velocity for later. Skin springs, taps and the
	# answer animation still work while the full pile is held in place.
	linear_velocity = Vector2.ZERO
	_last_velocity = Vector2.ZERO
	freeze = packed
	if not packed:
		sleeping = false


func wrong(local_point: Vector2) -> void:
	if _burst > 0:
		return
	_shake = SHAKE_TIME
	var finger := local_point.normalized() if local_point.length() > 1.0 else Vector2.UP
	for i in POINTS:
		var weight := smoothstep(0.72, 1.0, finger.dot(_directions[i]))
		_stretch[i] -= 0.14 * weight
		_velocity[i] -= 1.7 * weight
	_moving = true
	if mistakes < 5 and not freeze:
		mistakes += 1
		_growth_from = radius
		_growth_elapsed = 0.0
		# Multiple quick taps queue the remaining growth at a bounded speed.
		_growth_time = GROW_TIME * (mistakes - (radius / _base - 1.0) * 10.0)
		sleeping = false


func pop() -> void:
	if _burst <= 0:
		hint = false
		_burst = POP_TIME


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	# A fully packed tank can have more inflated area than the solver can
	# separate. Keep the centre inside even then, retaining a contact margin.
	if bounds.has_area():
		var inset := Vector2.ONE * (radius - 0.5)
		var pose := state.transform
		var centre := pose.origin.clamp(bounds.position + inset, bounds.end - inset)
		if centre != pose.origin:
			pose.origin = centre
			state.transform = pose
	var fall := clampf(state.linear_velocity.y / 950.0, 0.0, 1.0) * 0.085
	for i in POINTS:
		var y := _directions[i].y
		_pressure[i] = fall * (2.0 * y * y - 1.0)
	var strongest := 0.0
	for index in state.get_contact_count():
		var outward := -state.get_contact_local_normal(index)
		# First contact may report zero solver impulse even after a rebound.
		var speed := (_last_velocity - state.linear_velocity).dot(outward)
		var load_speed := state.get_contact_impulse(index).length() * state.inverse_mass
		strongest = maxf(strongest, speed)
		# Resting load keeps a flat patch. Impacts also launch a brief wave.
		var load_factor := clampf(load_speed / 95.0, 0.0, 1.0)
		var impact := clampf((speed - 80.0) / 650.0, 0.0, 1.0)
		for i in POINTS:
			var dot := _directions[i].dot(outward)
			var push := smoothstep(0.76, 1.0, dot)
			var spread := 1.0 - smoothstep(0.0, 0.75, absf(dot))
			var shape := 0.52 * spread - push
			_pressure[i] += shape * (0.026 + 0.054 * load_factor)
			_velocity[i] += shape * 7.0 * impact
	if strongest > 145.0 and _bounce_cooldown <= 0.0:
		_bounce_cooldown = 0.13
		bounced.emit(strongest)
	_last_velocity = state.linear_velocity
	_moving = true


func _physics_process(delta: float) -> void:
	_bounce_cooldown -= delta
	if _burst > 0:
		_burst -= delta
		if _burst <= 0:
			# Removing a sleeping body doesn't always wake its supported pile.
			for other in get_colliding_bodies():
				if other is RigidBody2D:
					other.sleeping = false
					other.apply_central_impulse(position.direction_to(other.position) * 26.0)
			queue_free()
			return
		_skin.scale = Vector2.ONE * (1.0 + 0.12 * (1.0 - _burst / POP_TIME))
	if _growth_time > 0 and not hold_growth:
		_growth_elapsed += delta
		var t := smoothstep(0.0, _growth_time, _growth_elapsed)
		radius = lerpf(_growth_from, _base * (1.0 + 0.1 * mistakes), t)
		_circle.radius = radius
		_moving = true
		if _growth_elapsed >= _growth_time:
			_growth_time = 0.0
	if _shake > 0:
		_shake = maxf(0.0, _shake - delta)
		var a := _shake / SHAKE_TIME
		_skin.position.x = sin(3.0 * TAU * a) * a * 7.0
		queue_redraw()
	if hint:
		_sparkle += delta
		queue_redraw()
	if _moving:
		var active := false
		for i in POINTS:
			var error := _pressure[i] - _stretch[i]
			_velocity[i] += (error * 530.0 - _velocity[i] * 22.0) * delta
			_stretch[i] = clampf(_stretch[i] + _velocity[i] * delta, -0.24, 0.19)
			if absf(error) > 0.001 or absf(_velocity[i]) > 0.01:
				active = true
		_update_skin()
		_moving = active


func _update_skin() -> void:
	var outline := PackedVector2Array()
	outline.resize(POINTS)
	for i in POINTS:
		outline[i] = _directions[i] * radius * (1.027 + _stretch[i]) * 1.15
	_skin.polygon = outline


func _draw() -> void:
	if hint:
		var pulse := sin(_sparkle * 5.0)
		draw_arc(Vector2.ZERO, radius + 5.0 + pulse * 2, 0, TAU, 48, Color(1, 0.86, 0.3, 0.65), 3, true)
		for i in 3:
			var star := PackedVector2Array()
			var p := Vector2.from_angle(i * TAU / 3.0 - 0.88 + 0.1 * pulse) * (radius + 4.0)
			var size := 9.0 + 3.5 * sin(_sparkle * 5.0 + i)
			for k in 8:
				star.append(p + Vector2.from_angle(TAU * k / 8.0) * (size if k % 2 == 0 else 0.34 * size))
			draw_colored_polygon(star, Color.WHITE)
	draw_set_transform(_skin.position, 0, Vector2(_caption_scale, 1.0))
	for i in _lines.size():
		draw_string_outline(_font, _line_positions[i], _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, 2, Color(1, 1, 1, 0.78))
		draw_string(_font, _line_positions[i], _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, Color("213e62"))
