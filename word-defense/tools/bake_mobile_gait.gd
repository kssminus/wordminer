extends SceneTree
## Offline atlas baker. Run in a window-capable Godot Compatibility renderer:
## godot --path word-defense --script res://tools/bake_mobile_gait.gd
## Pass an optional output directory after -- to inspect a bake without replacing files.

const BipedWalk = preload("res://game/biped_walk.gd")
const KINDS := ["walker", "runner", "armor", "shield", "boss"]
const GRID := 6
const FRAMES := GRID * GRID
const SOURCE_FRAMES := 12
const SCALE := 0.70
const GUTTER := 3
const DEFAULT_OUTPUT := "res://assets/arena/walk_mobile"


class AtlasPainter extends Node2D:
	var kind: String
	var source: Texture2D
	var source_cell: Vector2
	var target_inner: Vector2i
	var cell_size: Vector2i

	func _draw() -> void:
		for i in range(FRAMES):
			# A mid-cell sample minimizes visible foot slip when runtime floors phase.
			var phase := (i + 0.5) / FRAMES
			var index := floori(phase * SOURCE_FRAMES)
			var frame := AtlasTexture.new()
			frame.atlas = source
			frame.region = Rect2(Vector2(index * source_cell.x, 0.0), source_cell)
			frame.filter_clip = true
			var row := floori(float(i) / GRID)
			var start := Vector2i(i % GRID, row) * cell_size + Vector2i(GUTTER, GUTTER)
			var rect := Rect2(Vector2(start), Vector2(target_inner))
			BipedWalk.draw_legs(self, kind, rect, phase, Color.WHITE)
			BipedWalk.draw_torso(self, kind, rect, frame, Color.WHITE, phase)
		# A disposable test pixel outside each sheet identifies straight vs
		# premultiplied output without assuming graphics-driver conventions.
		draw_rect(Rect2(0.0, float(cell_size.y * GRID), 2.0, 2.0), Color(1.0, 0.5, 0.25, 0.5))


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A window-capable renderer is required to bake transparent SubViewports.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var output := DEFAULT_OUTPUT if args.is_empty() else args[0]
	var dir := ProjectSettings.globalize_path(output)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_error("Cannot create atlas directory: " + dir)
		quit(1)
		return
	for kind: String in KINDS:
		var result: bool = await _bake(kind, output.path_join(kind + ".png"))
		if not result:
			quit(1)
			return
	quit(0)


func _bake(kind: String, destination: String) -> bool:
	var source := load("res://assets/arena/walk_smooth/%s.png" % kind) as Texture2D
	if source == null or source.get_width() % SOURCE_FRAMES != 0:
		push_error("Invalid 12-cell source sheet for " + kind)
		return false
	var painter := AtlasPainter.new()
	painter.kind = kind
	painter.source = source
	painter.source_cell = Vector2(source.get_width() / float(SOURCE_FRAMES), source.get_height())
	painter.target_inner = Vector2i((painter.source_cell * SCALE).round())
	painter.cell_size = painter.target_inner + Vector2i.ONE * (GUTTER * 2)
	painter.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var extent := painter.cell_size * GRID
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.size = extent + Vector2i(0, 2)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(painter)
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := viewport.get_texture().get_image()
	viewport.queue_free()
	if rendered == null or rendered.is_empty():
		push_error("No rendered image for " + kind)
		return false
	var check := rendered.get_pixel(0, extent.y)
	if not is_equal_approx(check.a, 128.0 / 255.0) and absf(check.a - 0.5) > 0.02:
		push_error("SubViewport didn't preserve transparent blending: " + str(check))
		return false
	var image := rendered.get_region(Rect2i(Vector2i.ZERO, extent))
	image.convert(Image.FORMAT_RGBA8)
	if check.r < 0.75:
		image = _straight_alpha(image)
	for i in range(FRAMES):
		var row := floori(float(i) / GRID)
		var cell := image.get_region(Rect2i(Vector2i(i % GRID, row) * painter.cell_size, painter.cell_size))
		if not cell.get_used_rect().has_area():
			push_error("Atlas cell %d is empty for %s" % [i, kind])
			return false
	if image.save_png(destination) != OK:
		push_error("Could not save: " + destination)
		return false
	print("%s: %s, cell %s, inner %s (%d poses, %s source alpha)" % [
		kind, extent, painter.cell_size, painter.target_inner, FRAMES,
		"premultiplied" if check.r < 0.75 else "straight"])
	return true


func _straight_alpha(image: Image) -> Image:
	var pixels := image.get_data()
	for i in range(0, pixels.size(), 4):
		var alpha := int(pixels[i + 3])
		if alpha <= 0 or alpha >= 255:
			continue
		for channel in range(3):
			pixels[i + channel] = mini(255, roundi(float(pixels[i + channel]) * 255.0 / float(alpha)))
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, pixels)
