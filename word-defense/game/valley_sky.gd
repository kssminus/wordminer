extends Control

const VALLEY := preload("res://assets/arena/twilight-valley.jpg")
const SKY_SHADER := preload("res://game/valley_sky.gdshader")
# Dark pines, sunlit clouds, halo, low haze, exposure and fog density.
const PALETTES := [
	["213643", "ffdd99", "ffdf95eb", "ffdbac", 1.40, 0.15],
	["093448", "b5eeff", "ffffd2b8", "bae7e9", 1.53, 0.08],
	["2f1b3b", "f38552", "ffac52c9", "f1a18d", 1.15, 0.14],
	["080f22", "706da6", "cab8fb36", "7e91ae", 0.88, 0.04],
	["0d2637", "8ebcc8", "c4eef368", "c1dee6", 1.04, 0.45],
	["261638", "d66e94", "ff5a558a", "efab95", 1.05, 0.22],
]

var period := -1
var sunrise := false


func setup(next_period: int) -> void:
	if period == next_period:
		return
	period = next_period
	mouse_filter = MOUSE_FILTER_IGNORE
	var palette: Array = PALETTES[period]
	var grade := ShaderMaterial.new()
	grade.shader = SKY_SHADER
	grade.set_shader_parameter("shadow", Color(palette[0]))
	grade.set_shader_parameter("light", Color(palette[1]))
	grade.set_shader_parameter("halo", Color(palette[2]))
	grade.set_shader_parameter("horizon", Color(palette[3]))
	grade.set_shader_parameter("exposure", palette[4])
	grade.set_shader_parameter("mist", palette[5])
	material = grade
	queue_redraw()


# Favor the painted moon in the upper right when a tall viewport crops the sides.
static func sky_region(destination: Vector2) -> Rect2:
	var original := VALLEY.get_size()
	var crop := destination / maxf(destination.x / original.x, destination.y / original.y)
	return Rect2((original - crop) * Vector2(0.96, 0.025), crop)


func _draw() -> void:
	if size.x > 0.0 and size.y > 0.0:
		var region := sky_region(size)
		if sunrise:
			# Leave the animated sun alone on the horizon, outside the original moon.
			region.size *= 0.83
			region.position = (VALLEY.get_size() - region.size) * Vector2(0.0, 0.23)
		draw_texture_rect_region(VALLEY, Rect2(Vector2.ZERO, size), region)
