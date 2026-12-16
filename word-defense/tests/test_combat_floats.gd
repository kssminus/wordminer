extends SceneTree
## Pass -- --render to also capture desktop samples at tablet aspect ratios.

const Arena = preload("res://game/battle_view.gd")
const TABLET_FIELDS := [Vector2i(1216, 405), Vector2i(744, 760)]

var _count := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		push_error(message)


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var field := Arena.new()
	field.sound_enabled = false
	viewport.add_child(field)
	field.set_process(false)
	for dimensions: Vector2i in TABLET_FIELDS:
		viewport.size = dimensions
		field.size = Vector2(dimensions)
		_run_layout(field, dimensions)
		if "--render" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
			var output := "res://build/combat-floats-%s.png" % ("landscape" if dimensions.x > dimensions.y else "portrait")
			_check(viewport.get_texture().get_image().save_png(output) == OK, "Capture %s" % output)
		_run_lifetimes(field)
	viewport.queue_free()
	await process_frame
	print("Combat floats: %d/%d checks passed" % [_count - _failed, _count])
	quit(1 if _failed else 0)


func _run_layout(field: Arena, dimensions: Vector2i) -> void:
	field.reset_feedback()
	var battle := DefenseBattle.new()
	battle.enemies.assign([
		{"id": 42, "kind": "walker", "hp": 200, "max_hp": 200, "x": 0.55},
		{"id": 43, "kind": "runner", "hp": 260, "max_hp": 380, "x": 0.67, "burn_left": 2.7},
	])
	field.set_battle_state(battle)
	field.consume_event({"type": "fire", "weapon": "bow", "x": 0.55, "enemy_id": 42, "fire_arrow": true})
	field.consume_event({"type": "hit", "weapon": "bow", "x": 0.55, "enemy_id": 42, "damage": 14.375, "burn": true})
	_check(field._shots.size() == 1 and field._shots[0]["fire_arrow"] and not field._hurt.has(42),
		"A periodic burn does not retire a new fire arrow or replay physical recoil")
	field.reset_feedback()
	field.consume_event({"type": "hit", "weapon": "sling", "x": 0.55, "enemy_id": 42, "damage": 68})
	var sling_impact: Dictionary = field._effects[0]
	_check(sling_impact["type"] == "impact" and not sling_impact["stronger"], "Basic sling hit is not a strong hit")
	field.reset_feedback()
	field.consume_event({"type": "hit", "weapon": "crossbow", "x": 0.43, "enemy_id": 44, "damage": 105, "lethal": true})
	field.consume_event({"type": "kill", "weapon": "crossbow", "x": 0.43, "enemy_id": 44, "coins": 5})
	field._process(0.10)
	var damage := _one_effect(field, "damage")
	var coin := _one_effect(field, "coin")
	var font := field.get_theme_default_font()
	var damage_layout := field._combat_float_layout(damage, font)
	var coin_layout := field._combat_float_layout(coin, font)
	_check(damage_layout["label"] == "−105" and damage_layout["font_size"] == 17
		and coin_layout["label"] == "+5" and coin_layout["font_size"] == 21,
		"Damage and coin fonts are independent of the arena scale at %s" % dimensions)
	var damage_box: Rect2 = damage_layout["rect"]
	var coin_box: Rect2 = coin_layout["rect"]
	var bounds := Rect2(Vector2.ZERO, field.size)
	_check(bounds.encloses(damage_box) and bounds.encloses(coin_box) and coin_box.end.x < damage_box.position.x,
		"A kill keeps both labels within the field and on opposite sides at %s" % dimensions)
	field._process(0.35)
	var moved_damage: Rect2 = field._combat_float_layout(damage, font)["rect"]
	var moved_coin: Rect2 = field._combat_float_layout(coin, font)["rect"]
	_check(moved_damage.position.x > damage_box.position.x and moved_damage.position.y < damage_box.position.y
		and moved_coin.position.x < coin_box.position.x and moved_coin.position.y < coin_box.position.y,
		"The two labels drift up in opposite directions at %s" % dimensions)
	# Rewind the presentation clocks for optional visual captures with both labels at full opacity.
	damage["age"] = 0.12
	coin["age"] = 0.12
	field.queue_redraw()


func _run_lifetimes(field: Arena) -> void:
	field.reset_feedback()
	field.consume_event({"type": "fire", "weapon": "crossbow", "x": 0.55, "enemy_id": 42, "shot_id": 19})
	field.consume_event({"type": "hit", "weapon": "crossbow", "x": 0.55, "enemy_id": 42,
		"damage": 305, "shot_id": 19, "pierce_index": 0})
	field.consume_event({"type": "hit", "weapon": "crossbow", "x": 0.68, "enemy_id": 43,
		"damage": 183, "shot_id": 19, "pierce_index": 1})
	var trail := _one_effect(field, "pierce")
	_check(field._shots.is_empty() and not trail.is_empty() and trail["at"].x > trail["from"].x,
		"A single crossbow bolt retires at its primary impact and leaves a continuation through the next target")
	field.reset_feedback()
	field.consume_event({"type": "hit", "weapon": "sling", "x": 0.55, "enemy_id": 42, "damage": 68})
	var first := _one_effect(field, "damage")
	var font := field.get_theme_default_font()
	var initial: Rect2 = field._combat_float_layout(first, font)["rect"]
	field.consume_event({"type": "hit", "weapon": "bow", "x": 0.55, "enemy_id": 42, "damage": 115})
	var second: Rect2 = field._combat_float_layout(field._effects.back(), font)["rect"]
	_check(field._combat_float_layout(first, font)["rect"] == initial and not initial.intersects(second),
		"Concurrent damage numbers reserve separate rows without jumping older labels")
	field.reset_feedback()
	field.consume_event({"type": "hit", "weapon": "bow", "x": 0.55, "enemy_id": 42, "damage": 14.375, "burn": true, "lethal": true})
	field.consume_event({"type": "kill", "weapon": "bow", "x": 0.55, "enemy_id": 42, "coins": 5, "burn": true})
	_check(not _one_effect(field, "damage").is_empty() and not _one_effect(field, "coin").is_empty()
		and not _one_effect(field, "collapse").is_empty() and _one_effect(field, "impact").is_empty(),
		"A lethal burn still has a damage number, a coin label and a collapse but no weapon impact")
	for _i in 70:
		field._add_effect("spark", Vector2.ZERO, 0.05, "sling")
	field._process(1.119)
	_check(not _one_effect(field, "damage").is_empty() and not _one_effect(field, "coin").is_empty(),
		"The particle budget does not evict either active label")
	field._process(0.002)
	_check(_one_effect(field, "damage").is_empty() and not _one_effect(field, "coin").is_empty(),
		"The damage label expires after 1.12 seconds while the coin label stays")
	field._process(1.038)
	_check(not _one_effect(field, "coin").is_empty(), "The coin label survives through 2.159 seconds")
	field._process(0.002)
	_check(_one_effect(field, "coin").is_empty(), "The coin label expires at 2.16 seconds")


func _one_effect(field: Arena, type_name: String) -> Dictionary:
	for effect in field._effects:
		if effect["type"] == type_name:
			return effect
	return {}
