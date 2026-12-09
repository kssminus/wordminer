extends SceneTree
## Headless verifies trajectory math. Pass -- --render with a display to save a sample board.

const FX = preload("res://game/combat_visuals.gd")
const WEAPONS := ["bow", "sling", "crossbow"]
const MATERIALS := ["flesh", "wood", "metal"]

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var origin := Vector2(127.0, 106.0)
	var finish := Vector2(439.0, 261.0)
	for weapon: String in WEAPONS:
		var travels_forward := true
		var last := origin.x
		for fan: float in [-26.0, 0.0, 29.0]:
			_check(FX.projectile_position(origin, finish, 0.0, weapon, fan) == origin, "%s fan stays attached to muzzle" % weapon)
			_check(FX.projectile_position(origin, finish, 1.0, weapon, fan) == finish, "%s fan lands at exact impact point" % weapon)
			last = origin.x
			for tick in range(1, 101):
				var point: Vector2 = FX.projectile_position(origin, finish, float(tick) / 100.0, weapon, fan)
				travels_forward = travels_forward and is_finite(point.y) and point.x > last
				last = point.x
		_check(travels_forward, "%s travels forward without a final snap" % weapon)
		_check(FX.projectile_position(origin, origin, 0.37, weapon, 100.0) == origin, "%s handles a zero-length shot" % weapon)
		_check(FX.projectile_position(origin, finish, -1.0, weapon, 0.0) == origin
			and FX.projectile_position(origin, finish, 2.0, weapon, 0.0) == finish, "%s clamps out-of-flight drawing" % weapon)
		var upper: Vector2 = FX.projectile_position(origin, finish, 0.50, weapon, -24.0)
		var lower: Vector2 = FX.projectile_position(origin, finish, 0.50, weapon, 24.0)
		_check(is_equal_approx(lower.y - upper.y, 48.0), "%s separates adjacent salvo trails in flight" % weapon)
	var start := Vector2(0.0, 100.0)
	var end := Vector2(400.0, 100.0)
	var bow: Vector2 = FX.projectile_position(start, end, 0.50, "bow", 0.0)
	var sling: Vector2 = FX.projectile_position(start, end, 0.50, "sling", 0.0)
	var bolt: Vector2 = FX.projectile_position(start, end, 0.50, "crossbow", 0.0)
	_check(sling.y < bow.y - 5.0 and bow.y < bolt.y - 20.0, "the stone lobs above the arrow; the bolt remains low")
	_check(bolt.x > bow.x + 10.0 and bolt.x > end.x / 2.0, "the bolt is already further downrange midway through flight")
	_check(FX.projectile_position(end, start, 0.50, "bow", 0.0).x < 200.0, "the trajectory also works when aiming back to the left")
	for material: String in MATERIALS:
		_check(FX.impact_duration(material, true) > FX.impact_duration(material, false), "%s strong impact lasts naturally longer" % material)
	if "--render" in OS.get_cmdline_user_args():
		if DisplayServer.get_name() == "headless":
			_check(false, "render probe requires a working display")
		else:
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
			root.size = Vector2i(1080, 432)
			root.add_child(Preview.new())
			await process_frame
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
			_check(root.get_texture().get_image().save_png("res://build/combat-visuals-probe.png") == OK, "contact and projectile sheet rendered to PNG")
	print("Combat visuals: %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


class Preview extends Node2D:
	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var cream := Color("#f2d9ae")
		var quiet := Color("#bba181")
		draw_rect(Rect2(0.0, 0.0, 1080.0, 432.0), Color("#29232c"))
		draw_string(font, Vector2(30.0, 42.0), "FIELD STUDY   /   MISSILES & CONTACT", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, cream)
		draw_string(font, Vector2(735.0, 41.0), "0.05S      0.14S      0.25S", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, quiet)
		for row in 3:
			var y := 130.0 + row * 113.0
			var weapon: String = WEAPONS[row]
			var material: String = MATERIALS[row]
			draw_rect(Rect2(23.0, y - 60.0, 1034.0, 101.0), Color("#342b34"))
			draw_line(Vector2(166.0, y + 15.0), Vector2(647.0, y + 15.0), Color("#574444"), 1.0, true)
			draw_string(font, Vector2(43.0, y - 23.0), weapon.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, cream)
			draw_string(font, Vector2(43.0, y + 6.0), material, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, quiet)
			var start := Vector2(160.0, y + 15.0)
			var end := Vector2(650.0, y + 12.0)
			for t: float in [0.18, 0.43, 0.70, 0.91]:
				FX.draw_projectile(self, start, end, t, weapon, 0.0, 1.0, false)
			for age_index in 3:
				var age: float = [0.05, 0.14, 0.25][age_index]
				FX.draw_impact(self, Vector2(755.0 + age_index * 113.0, y - 11.0), age, material, weapon, row == 2, false, 917 + row * 71)
