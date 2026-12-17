extends SceneTree
# From word-bubble, after the Japanese project import:
# godot --path build/japanese/project --script "$PWD/docs/japanese/onestore/source/feature.gd"
const SIZE := Vector2i(1024,578)
const OUT := "word-bubble-ja-1024x578.png"

class Feature extends Node2D:
	const INK := Color("364679")
	var world = preload("res://game/world.gd").new()
	var lesson = preload("res://game/lesson.gd").new()
	var study = preload("res://game/study_view.gd").new()
	var font := FontVariation.new()
	var pictures := {}

	func _ready() -> void:
		var ko := FontVariation.new()
		var weight := TextServerManager.get_primary_interface().name_to_tag("weight")
		ko.base_font = load("res://content/fonts/ko.ttf")
		ko.variation_opentype = {weight: 820}
		font.base_font = load("res://content/fonts/ja.ttf")
		font.variation_opentype = ko.variation_opentype
		font.fallbacks = [ko]
		world.scale = Vector2.ONE*.8
		world.position.y = -55
		world.z_index = -1
		add_child(world)
		var logo := preload("res://game/logo.gd").new()
		logo.position = Vector2(208,144)
		logo.scale = Vector2.ONE*.92
		add_child(logo)
		lesson.start(1)
		for id in lesson.new_words():
			pictures[id] = load(lesson.image_path(id))
		study.h = self

	func text(caption: String, p: Vector2, size: int, color: Color) -> void:
		var baseline := p - font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size)*.5
		baseline.y += font.get_ascent(size)
		draw_string_outline(font,baseline,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size,1,color)
		draw_string(font,baseline,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

	func word(id: String, p: Vector2, r: float, tint: int) -> void:
		study._bubble(p,r,tint)
		var extent := Vector2.ONE*r*1.02
		draw_texture_rect(pictures[id],Rect2(p-extent*.5-Vector2(0,r*.39),extent),false)
		text(lesson.word(id),p+Vector2(0,r*.25),roundi(r*.331),INK)
		text(lesson.ko(id),p+Vector2(0,r*.605),roundi(r*.218),Color("45558d"))

	func _draw() -> void:
		for spec in [[113,135,47,3],[53,226,16,2],[911,109,53,4],[961,237,23,0],
				[367,496,25,4],[667,496,16,3],[56,516,28,1],[950,510,34,2]]:
			study._bubble(Vector2(spec[0],spec[1]),spec[2],spec[3])
		text("あ",Vector2(113,135),47,INK)
		text("ア",Vector2(911,109),52,INK)
		for pos in [Vector2(361,72),Vector2(644,95),Vector2(82,283),Vector2(923,303),
				Vector2(369,368),Vector2(669,367)]:
			world._star(self,pos,16,Color.WHITE)
		world.draw_bunny(self,Vector2(512,97),153,0,.83)
		var badge := StyleBoxFlat.new()
		badge.bg_color = Color("416edd")
		badge.border_color = Color.WHITE
		badge.set_border_width_all(5)
		badge.set_corner_radius_all(38)
		badge.shadow_size = 2
		badge.shadow_offset = Vector2(0,5)
		badge.shadow_color = Color("4360a1",.25)
		draw_style_box(badge,Rect2(352,238,320,76))
		text("워드버블-일본어",Vector2(512,274),36,Color.WHITE)
		word("ja-099",Vector2(213,377),141,0)
		word("ja-093",Vector2(512,445),117,2)
		word("ja-091",Vector2(811,377),141,1)


func _initialize() -> void:
	render.call_deferred()


func render() -> void:
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	viewport.add_child(Feature.new())
	await process_frame
	await RenderingServer.frame_post_draw
	var folder: String = get_script().resource_path.get_base_dir().get_base_dir()
	var path := folder.path_join(OUT)
	var status := viewport.get_texture().get_image().save_png(path)
	print(path, " ", error_string(status))
	quit(status)
