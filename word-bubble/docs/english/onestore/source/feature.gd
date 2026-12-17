extends SceneTree
# Native feature layout for the ONE store slot. Both screenshots stay separate.
const DIR = "res://docs/english/onestore/"
func _initialize():
	render.call_deferred()

func picture(parent,filename,at,extent):
	var img=Image.load_from_file(ProjectSettings.globalize_path(DIR+filename))
	img.generate_mipmaps()
	var panel=TextureRect.new()
	panel.texture=ImageTexture.create_from_image(img)
	panel.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	panel.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.position=at
	panel.size=extent
	parent.add_child(panel)

func screen_card(parent,filename,center_x):
	var backing = Panel.new()
	var style=StyleBoxFlat.new()
	style.bg_color=Color.WHITE
	style.set_corner_radius_all(22)
	backing.add_theme_stylebox_override("panel",style)
	backing.position=Vector2(center_x-211,257)
	backing.size=Vector2(422,264)
	parent.add_child(backing)
	var mask=Panel.new()
	var rounded=StyleBoxFlat.new()
	rounded.bg_color=Color.WHITE
	rounded.set_corner_radius_all(14)
	mask.add_theme_stylebox_override("panel",rounded)
	mask.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
	mask.position=Vector2(center_x-196,266)
	mask.size=Vector2(392,245)
	parent.add_child(mask)
	picture(mask,filename,Vector2.ZERO,mask.size)

func render():
	var scene=SubViewport.new()
	scene.size=Vector2i(1024,578)
	scene.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(scene)
	picture(scene,"source/feature-art.png",Vector2.ZERO,Vector2(1024,578))
	screen_card(scene,"screenshots/02-bubbles.png",293)
	screen_card(scene,"screenshots/03-today.png",731)
	await process_frame
	await RenderingServer.frame_post_draw
	var out=scene.get_texture().get_image()
	var status=out.save_png(ProjectSettings.globalize_path(DIR+"word-bubble-en-1024x578.png"))
	quit(status)
