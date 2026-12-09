extends SceneTree
## Run: godot --headless --path word-defense --script res://tests/test_battle.gd

const Battle := preload("res://game/battle_model.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_launch_and_flight()
	_test_ammo_and_study_progress()
	_test_range_damage_rate_and_projectiles()
	_test_base_firing_intervals()
	_test_upgraded_cooldown_progress()
	_test_stat_caps_and_capacity()
	_test_approach_speed_and_first_runner()
	_test_bestiary_movement_mitigation_and_breach()
	_test_roster_combat_traits()
	_test_trap()
	_test_barricade()
	_test_crossbow_armor_and_single_hits()
	_test_no_kill_recovery_and_loss()
	_test_learning_pace_opening()
	_test_horde_density()
	_test_full_clear()
	print("Defense battle: %d/%d assertions passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_launch_and_flight() -> void:
	var battle = Battle.new()
	_check(battle.phase == "ready" and battle.coins == 0, "fresh game starts ready")
	_check(battle.weapons["bow"]["ammo"] == 6 and battle.weapons["sling"]["ammo"] == 4, "starter weapons are loaded")
	_check(not battle.strike("bow", 0), "ranged strike cannot bypass the ammo system")
	_check(battle.begin_next_wave() and battle.wave == 1, "start wave 1")
	_check(not battle.begin_next_wave(), "cannot skip a live wave")
	battle.drain_events()
	_check(not battle.has_target("bow", 1) and not battle.strike("bow", 1), "removed lane cannot be targeted")
	_check(not battle.has_target("bow", 0) and not battle.strike("bow", 0), "first zombie is visible outside starter bow range")
	battle.step(5.90, 0.0)
	_check(not _contains_event(battle.drain_events(), "fire"), "first zombie approaches without being hit for almost six seconds")
	battle.step(0.16, 0.0)
	var launches: Array[Dictionary] = _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0]["lane"] == 0 and launches[0]["salvo_index"] == 0 and launches[0]["salvo_size"] == 1,
		"next step launches a single shot automatically in lane 0")
	_check(battle.weapons["bow"]["ammo"] == 5 and battle.kills == 0, "launch consumes one round but does not award coins early")
	battle.step(0.0, 0.54)
	_check(not _contains_event(battle.drain_events(), "hit"), "hit does not precede projectile travel")
	battle.step(0.0, 0.02)
	var events: Array[Dictionary] = battle.drain_events()
	var hits: Array[Dictionary] = _events_named(events, "hit")
	_check(hits.size() == 1 and hits[0]["shot_id"] == launches[0]["shot_id"] and not hits[0]["lethal"]
		and is_equal_approx(float(hits[0]["damage"]), 1.15) and is_equal_approx(float(battle.enemies[0]["hp"]), 0.85),
		"real-time impact accumulates fractional damage without one-shotting the first 2HP zombie")
	battle.step(0.0, 0.70)
	var attacks := battle.drain_events()
	_check(_contains_event(attacks, "fire") and not _contains_event(attacks, "hit") and battle.kills == 0 and battle.coins == 0,
		"the next shot fires on cadence but remains airborne without awarding loot")
	battle.step(0.0, 0.56)
	_check(battle.kills == 1 and battle.coins == 3 and battle.wall_hp == 16, "a second shot finishes the zombie and awards 3G")
	hits = _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 1 and hits[0]["lethal"] and is_equal_approx(float(hits[0]["damage"]), 0.85),
		"lethal damage feedback reports only health actually removed")
	battle.step(0.5)
	_check(not battle.has_target("bow", 0) and _events_named(battle.drain_events(), "fire").is_empty(), "no target does not consume ammo")

	var reservation = Battle.new()
	reservation.begin_next_wave()
	reservation.enemies[0]["x"] = 0.30
	reservation.enemies[0]["hp"] = 1.0
	reservation.step(0.0, 0.01)
	_check(reservation.weapons["bow"]["ammo"] == 5 and reservation.weapons["sling"]["ammo"] == 4,
		"sling does not waste a round on a target already reserved lethally by the bow")


func _test_ammo_and_study_progress() -> void:
	var battle = Battle.new()
	_check(battle.reload_preview("bow") == 4 and battle.weapons["bow"]["ammo"] == 6,
		"reload preview shows the next supply without changing current ammo")
	_check(battle.reload_weapon("bow") == 4 and battle.weapons["bow"]["ammo"] == 10, "bow reload adds four")
	_check(battle.reload_preview("bow") == 2, "partial supply previews only the available space")
	_check(battle.reload_weapon("bow") == 2 and battle.reload_weapon("bow") == 0 and battle.weapons["bow"]["ammo"] == 12,
		"bow clips partially to capacity and full ammo adds nothing")
	_check(battle.reload_preview("bow") == 0 and battle.reload_preview("trap") == 0 and battle.reload_preview("crossbow") == 0,
		"full, non-ranged, and not-yet-acquired magazines preview zero")
	_check(battle.reload_weapon("sling") == 4 and battle.reload_weapon("sling") == 2 and battle.weapons["sling"]["ammo"] == 10,
		"sling reload adds four and caps at ten")
	_check(battle.reload_weapon("trap") == 0 and battle.reload_weapon("crossbow") == 0 and battle.xp == 0,
		"non-ranged or locked weapons cannot reload; reload itself is not XP")
	battle.coins = 40
	_check(battle.get_cost("bow") == -1 and battle.get_cost("crossbow") == 24 and not battle.purchase("bow", "power"),
		"coins quote locked crossbow only, not XP upgrades")
	_check(battle.purchase("crossbow", "unlock") and battle.coins == 16 and battle.weapons["crossbow"]["ammo"] == 1,
		"crossbow unlock charges 24G and grants a starter bolt")
	_check(battle.weapons["crossbow"]["ammo_capacity"] == 6 and battle.reload_weapon("crossbow") == 2
		and battle.reload_weapon("crossbow") == 2 and battle.reload_preview("crossbow") == 1,
		"crossbow reload adds two and previews only one when nearly full")
	_check(battle.reload_weapon("crossbow") == 1 and battle.reload_weapon("crossbow") == 0,
		"crossbow clips supply at the six bolt cap")
	var reloads: Array[Dictionary] = _events_named(battle.drain_events(), "ammo_reloaded")
	_check(reloads.size() == 7 and reloads[0]["weapon"] == "bow" and reloads[0]["added"] == 4 and reloads[0]["ammo"] == 10,
		"only real replenishments emit exact ammo feedback")

	battle.begin_next_wave()
	_check(battle.xp_needed() == 3 and not battle.award_study_xp(2) and battle.xp == 2 and battle.upgrade_points == 0,
		"study level 1 needs 3 XP")
	_check(battle.award_study_xp() and battle.study_level == 2 and battle.xp == 0 and battle.xp_needed() == 5 and battle.upgrade_points == 1,
		"first level grants one upgrade point and next level needs 5 XP")
	var level_ups: Array[Dictionary] = _events_named(battle.drain_events(), "level_up")
	_check(level_ups.size() == 1 and level_ups[0]["study_level"] == 2 and level_ups[0]["upgrade_points"] == 1,
		"level up emits UI feedback")
	_check(not battle.can_upgrade_weapon("trap") and not battle.upgrade_weapon("trap", "power") and battle.upgrade_points == 1,
		"trap cannot spend a weapon point")
	_check(battle.upgrade_weapon("bow", "range") and battle.weapons["bow"]["level"] == 2 and battle.weapons["bow"]["range"] == 1,
		"an acquired weapon can take an XP upgrade in an active wave")
	_check(battle.upgrade_points == 0 and battle.coins == 16 and not battle.upgrade_weapon("bow", "power"),
		"exactly one point is consumed; weapon XP upgrades never charge coins")
	_check(battle.award_study_xp(14) and battle.study_level == 4 and battle.xp == 2 and battle.upgrade_points == 2 and battle.xp_needed() == 9,
		"larger XP awards carry surplus across 5 and 7 XP thresholds")

	var empty = Battle.new()
	_empty_ranged(empty)
	empty.begin_next_wave()
	empty.enemies[0]["x"] = 0.44
	empty.step(0.0, 0.01)
	_check(not _contains_event(empty.drain_events(), "fire"), "no ammo means no auto-fire")
	_check(empty.reload_weapon("bow") == 4 and empty.xp == 0, "refilling an empty magazine does not alter study XP")
	empty.step(0.0, 0.01)
	_check(_contains_event(empty.drain_events(), "fire") and empty.weapons["bow"]["ammo"] == 3,
		"an empty weapon fires on the step immediately after a valid reload")


func _test_range_damage_rate_and_projectiles() -> void:
	var base = _solo_bow(0.535, 3)
	base.step(0.0, 0.01)
	_check(not _contains_event(base.drain_events(), "fire"), "unupgraded bow waits beyond 0.52 range")
	var reach = _solo_bow(0.535, 3, "range")
	reach.step(0.0, 0.01)
	_check(_contains_event(reach.drain_events(), "fire"), "range upgrade shoots beyond the original range")

	var strong = _solo_bow(0.42, 3, "power")
	strong.step(0.0, 0.65)
	var hits: Array[Dictionary] = _events_named(strong.drain_events(), "hit")
	_check(hits.size() == 1 and is_equal_approx(float(hits[0]["damage"]), 1.45) and not hits[0]["lethal"]
		and is_equal_approx(strong.weapon_damage("bow"), 1.45) and is_equal_approx(strong.next_weapon_damage("bow"), 1.75),
		"power preview and actual damage agree on the modest fractional gain")

	var normal = _solo_bow(0.42, 12)
	var quick = _solo_bow(0.42, 12, "rate")
	for attempt: Variant in [normal, quick]:
		attempt.step(0.0, 0.01)
		attempt.drain_events()
		attempt.step(0.0, 1.18)
	_check(not _contains_event(normal.drain_events(), "fire"), "normal cadence has not recovered by 1.18 seconds")
	_check(_contains_event(quick.drain_events(), "fire"), "rate upgrade recovers sooner even while enemy motion is paused")

	var volley = _solo_bow(0.35, 3, "projectiles")
	volley.enemies.append(_enemy(101, 0.41, 3))
	volley.step(0.0, 0.01)
	var launches: Array[Dictionary] = _events_named(volley.drain_events(), "fire")
	_check(launches.size() == 2 and launches[0]["salvo_index"] == 0 and launches[1]["salvo_index"] == 1 and launches[1]["salvo_size"] == 2,
		"projectile upgrade launches a real two-shot salvo")
	_check(volley.weapons["bow"]["ammo"] == 5 and launches[0]["enemy_id"] != launches[1]["enemy_id"],
		"two projectiles use one ammo and prefer distinct targets")
	volley.step(0.0, 0.56)
	hits = _events_named(volley.drain_events(), "hit")
	_check(hits.size() == 1, "a visible split between the primary and follow-up impacts is preserved")
	volley.step(0.0, 0.04)
	hits.append_array(_events_named(volley.drain_events(), "hit"))
	_check(hits.size() == 2 and is_equal_approx(float(volley.enemies[0]["hp"]), 1.85)
		and is_equal_approx(float(volley.enemies[1]["hp"]), 2.31)
		and hits[0]["shot_id"] == launches[0]["shot_id"] and hits[1]["shot_id"] == launches[1]["shot_id"],
		"the weaker extra projectile lands independently without doubling volley damage")

	var heavy = _solo_bow(0.40, 5, "projectiles")
	heavy.step(0.0, 0.65)
	_check(is_equal_approx(float(heavy.enemies[0]["hp"]), 3.16) and heavy.weapons["bow"]["ammo"] == 5,
		"solo high-HP target takes the primary and weaker follow-up hits")
	heavy.award_study_xp(60)
	_check(heavy.upgrade_weapon("bow", "range") and heavy.upgrade_weapon("bow", "power") and heavy.weapons["bow"]["level"] == 4
		and heavy.can_upgrade_weapon("bow", "capacity"), "the old total weapon-level cap no longer blocks another branch")


func _test_stat_caps_and_capacity() -> void:
	var battle = Battle.new()
	battle.award_study_xp(10000)
	_check(not battle.can_upgrade_weapon("trap", "capacity") and not battle.can_upgrade_weapon("crossbow", "capacity"),
		"trap and undelivered crossbow cannot take capacity")
	_check(not battle.can_upgrade_weapon("bow", "not_a_branch"), "unknown branches are unavailable")
	battle.coins = 24
	_check(battle.purchase("crossbow", "unlock"), "buy crossbow for capacity and reach tests")
	var ids: Array[String] = ["bow", "sling", "crossbow"]
	var bonuses: Array[int] = [4, 4, 2]
	for i in range(ids.size()):
		var id: String = ids[i]
		var weapon: Dictionary = battle.weapons[id]
		var initial_ammo: int = int(weapon["ammo"])
		var initial_capacity: int = int(weapon["ammo_capacity"])
		var before_points: int = battle.upgrade_points
		_check(battle.ammo_capacity_bonus(id) == bonuses[i] and battle.can_upgrade_weapon(id, "capacity"),
			"capacity has the advertised increase for %s" % id)
		_check(battle.upgrade_weapon(id, "capacity") and int(weapon["capacity"]) == 1
			and int(weapon["ammo_capacity"]) == initial_capacity + bonuses[i]
			and int(weapon["ammo"]) == initial_ammo and battle.upgrade_points == before_points - 1,
			"capacity adds slots without granting ammunition, using one point for %s" % id)
		weapon["ammo"] = initial_capacity
		_check(battle.reload_preview(id) == bonuses[i] and battle.reload_weapon(id) == bonuses[i] and battle.reload_preview(id) == 0,
			"reload uses the expanded capacity but keeps the ordinary supply amount for %s" % id)

		var expected_range_ranks: Array[int] = [20, 26, 13]
		for _rank in expected_range_ranks[i]:
			var current_reach: float = battle.weapon_reach(id)
			var preview: float = battle.next_weapon_reach(id)
			_check(preview > current_reach and battle.can_upgrade_weapon(id, "range"),
				"range preview shows a useful gain before reaching the spawn for %s" % id)
			_check(battle.upgrade_weapon(id, "range") and is_equal_approx(battle.weapon_reach(id), preview),
				"range upgrade reaches exactly its preview for %s" % id)
		before_points = battle.upgrade_points
		_check(int(weapon["level"]) > 4 and is_equal_approx(battle.weapon_reach(id), Battle.SPAWN_REACH)
			and is_equal_approx(battle.next_weapon_reach(id), Battle.SPAWN_REACH),
			"range caps exactly at the real spawn point and weapon levels can exceed four for %s" % id)
		_check(not battle.can_upgrade_weapon(id, "range") and not battle.upgrade_weapon(id, "range")
			and battle.upgrade_points == before_points and battle.can_upgrade_weapon(id),
			"capped range does not spend a point or block other stats for %s" % id)

	for _rank in Battle.MAX_RATE_RANK:
		_check(battle.upgrade_weapon("bow", "rate"), "rate can grow to its own cap")
	for _rank in Battle.MAX_EXTRA_PROJECTILES:
		_check(battle.upgrade_weapon("bow", "projectiles"), "projectiles can grow to their own cap")
	_check(not battle.can_upgrade_weapon("bow", "rate") and not battle.can_upgrade_weapon("bow", "projectiles"),
		"rate and projectile count individually stop at reasonable limits")
	_check(battle.can_upgrade_weapon("bow") and battle.upgrade_weapon("bow", "power") and battle.upgrade_weapon("bow", "capacity"),
		"forced choice always has real improvements for an acquired ranged weapon")
	_check(battle.weapons["bow"]["level"] > 4 and battle.weapons["bow"]["power"] == 1 and battle.weapons["bow"]["capacity"] == 2,
		"power and capacity still work past the old global limit")
	battle.begin_next_wave()
	battle.enemies.clear()
	battle.enemies.append(_enemy(105, Battle.SPAWN_REACH, 20))
	_check(battle.has_target("bow", 0), "max range can engage a zombie at its exact spawn")
	battle.enemies[0]["x"] = Battle.SPAWN_REACH + 0.001
	_check(not battle.has_target("bow", 0), "max range doesn't attack beyond the spawn")


func _test_base_firing_intervals() -> void:
	var expected: Dictionary = {"bow": [1.24, 0.55], "sling": [1.11, 0.48], "crossbow": [1.78, 0.66]}
	var unopened = Battle.new()
	_check(unopened.weapon_cooldown_progress("bow") == 1.0 and unopened.weapon_cooldown_progress("sling") == 1.0
		and unopened.weapon_cooldown_progress("crossbow") == 0.0 and unopened.weapon_cooldown_progress("trap") == 0.0
		and unopened.weapon_cooldown_progress("invalid") == 0.0, "only acquired ranged weapons have a countdown")
	for weapon: String in expected.keys():
		var cadence: float = expected[weapon][0]
		var flight: float = expected[weapon][1]
		var battle = Battle.new()
		battle.coins = 24
		battle.purchase("crossbow", "unlock")
		_empty_ranged(battle)
		battle.reload_weapon(weapon)
		battle.begin_next_wave()
		battle.enemies.assign([_enemy(100, 0.30, 100)])
		battle.drain_events()
		var initial: int = int(battle.weapons[weapon]["ammo"])
		battle.step(0.0, 0.01)
		var launches := _events_named(battle.drain_events(), "fire")
		_check(launches.size() == 1 and is_equal_approx(float(launches[0]["flight"]), flight)
			and is_zero_approx(battle.weapon_cooldown_progress(weapon)), "%s starts its visible flight and an empty cooldown gauge" % weapon)
		battle.step(0.0, flight - 0.010)
		_check(not _contains_event(battle.drain_events(), "hit")
			and is_equal_approx(battle.weapon_cooldown_progress(weapon), (flight - 0.010) / cadence),
			"%s has visible travel before impact while its cooldown fills on the same clock" % weapon)
		battle.step(0.0, 0.020)
		var hits := _events_named(battle.drain_events(), "hit")
		_check(hits.size() == 1 and hits[0]["shot_id"] == launches[0]["shot_id"], "%s lands just after its declared flight time" % weapon)
		battle.step(0.0, cadence - flight - 0.025)
		_check(battle.weapons[weapon]["ammo"] == initial - 1 and not _contains_event(battle.drain_events(), "fire"),
			"%s still spends only one round before its unchanged base firing interval ends" % weapon)
		battle.step(0.0, 0.03)
		_check(battle.weapons[weapon]["ammo"] == initial - 2 and _contains_event(battle.drain_events(), "fire"),
			"%s spends its second round as the base firing interval elapses" % weapon)


func _test_upgraded_cooldown_progress() -> void:
	var battle = _solo_bow(0.42, 25)
	battle.step(0.0, 0.01)
	battle.drain_events()
	battle.step(0.0, 0.62)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5), "bow gauge fills linearly over its base interval")
	battle.upgrade_points = 1
	_check(battle.upgrade_weapon("bow", "rate") and is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5),
		"upgrading rate mid-cooldown does not move the gauge backwards")
	battle.step(0.0, 0.62)
	_check(_contains_event(battle.drain_events(), "fire") and is_zero_approx(battle.weapon_cooldown_progress("bow")),
		"the previous shot keeps its existing interval and launches on time")
	battle.step(0.50, 0.0)
	_check(is_zero_approx(battle.weapon_cooldown_progress("bow")), "enemy movement alone does not advance the shot gauge")
	battle.step(0.0, 1.24 * 0.91 * 0.5)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5), "the next countdown uses the upgraded firing interval")
	battle.enemies.clear()
	battle.step(0.0, 1.24 * 0.91 * 0.5)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 1.0), "the gauge stays full when ready with no eligible target")


func _test_trap() -> void:
	var battle = Battle.new()
	_empty_ranged(battle)
	battle.begin_next_wave()
	_check(battle.has_target("trap", 0) and battle.strike("trap", 0), "first trap can be placed")
	_check(not battle.strike("trap", 0) and battle.traps.has(0), "only one active trap at once")
	_check(not battle.strike("trap", 1) and not battle.traps.has(1), "there is no second lane for traps")
	battle.step(19.0)
	var events: Array[Dictionary] = battle.drain_events()
	_check(_contains_event(events, "trap_trigger") and _contains_event(events, "kill"), "trap hits when first zombie steps on it")
	_check(battle.traps.is_empty() and battle.trap_uses.get(0, 0) == 1, "first trap is spent")
	_check(battle.has_target("trap", 0) and battle.strike("trap", 0), "the lane can receive its second trap")
	battle.step(12.0)
	_check(battle.traps.is_empty() and battle.trap_uses.get(0, 0) == 2, "two total placements used")
	_check(not battle.has_target("trap", 0) and not battle.strike("trap", 0), "third placement is unavailable in this wave")
	battle.step(60.0)
	_check(battle.begin_next_wave() and battle.trap_uses.is_empty(), "next wave resets placements")
	_check(battle.strike("trap", 0), "the lane can re-arm on the next wave")

	var clustered = Battle.new()
	_empty_ranged(clustered)
	clustered.begin_next_wave()
	clustered.enemies.assign([_enemy(200, 0.352, 5), _enemy(201, 0.365, 5), _enemy(202, 0.65, 5)])
	clustered.strike("trap", 0)
	clustered.step(0.2)
	_check(clustered.enemies[0]["hp"] == 2 and clustered.enemies[1]["hp"] == 2 and clustered.enemies[2]["hp"] == 5,
		"trap still has local area damage after the ranged weapons lose area attacks")
	var victim: Dictionary = clustered.enemies[0]
	var untouched: Dictionary = clustered.enemies[2]
	var before: float = victim["x"]
	var untouched_before: float = untouched["x"]
	_check(float(victim["trap_slow"]) > 3.0 and float(victim["stun"]) == 0.0 and float(untouched["trap_slow"]) == 0.0,
		"a trap applies a separate, movable slow only to enemies in its radius")
	clustered.step(0.4, 0.0)
	var movement: float = before - float(victim["x"])
	var normal: float = untouched_before - float(untouched["x"])
	_check(movement > 0.0 and is_equal_approx(movement / normal, 0.50),
		"a trapped enemy keeps moving at half its normal speed")
	clustered.step(3.7, 0.0)
	before = float(victim["x"])
	clustered.step(0.4, 0.0)
	_check(float(victim["trap_slow"]) == 0.0 and is_equal_approx(before - float(victim["x"]), normal),
		"normal speed resumes after the trap expires")


func _test_barricade() -> void:
	var pacing = Battle.new()
	_empty_ranged(pacing)
	pacing.begin_next_wave()
	pacing.enemies.assign([_enemy(100, 0.40, 2)])
	pacing.step(12.0)
	var hit_events: Array[Dictionary] = _events_named(pacing.drain_events(), "barricade_hit")
	_check(hit_events.size() == 1 and hit_events[0]["damage"] == 1 and hit_events[0]["hp"] == 7
		and pacing.wall_hp == 16 and is_equal_approx(float(pacing.enemies[0]["x"]), 0.116),
		"large steps cross the barrier exactly once and integrate half-speed movement without wall damage")
	pacing.step(1.0)
	_check(not _contains_event(pacing.drain_events(), "barricade_hit") and pacing.barricade_hp == 7,
		"standing inside the segment does not hit the barricade multiple times")
	pacing.coins = 1
	_check(pacing.barricade_repair_cost() == 2 and not pacing.repair_barricade()
		and pacing.barricade_hp == 7 and pacing.coins == 1,
		"one missing health costs two coins, and partial payment does not change state")
	pacing.coins = 2
	_check(pacing.repair_barricade() and pacing.barricade_hp == 8 and pacing.coins == 0,
		"an active wave allows discounted repair before the barrier breaks")
	var partial: Array[Dictionary] = _events_named(pacing.drain_events(), "barricade_repaired")
	_check(partial.size() == 1 and partial[0]["cost"] == 2, "partial repair reports its actual discounted cost")
	pacing.coins = 20
	_check(pacing.barricade_repair_cost() == 0 and not pacing.repair_barricade() and pacing.coins == 20
		and pacing.drain_events().is_empty(), "repeat presses at full health never spend or emit again")

	var rest = Battle.new()
	rest.phase = "intermission"
	rest.barricade_hp = 4
	rest.coins = 5
	_check(rest.barricade_repair_cost() == 6 and not rest.repair_barricade()
		and rest.barricade_hp == 4 and rest.coins == 5,
		"half-health barricade quotes six coins between waves and rejects an insufficient balance")
	rest.coins = 7
	_check(rest.repair_barricade() and rest.barricade_hp == 8 and rest.coins == 1,
		"between-wave repair restores fully for the exact quote")

	var repair = Battle.new()
	_empty_ranged(repair)
	repair.coins = Battle.BARRICADE_REPAIR_COST
	_check(not repair.repair_barricade(), "no repair before combat or when intact")
	repair.begin_next_wave()
	repair.enemies.assign([_enemy(110, 0.185, 12, "bear"), _enemy(111, 0.182, 32, "boss")])
	repair.step(0.25)
	var events: Array[Dictionary] = repair.drain_events()
	_check(repair.barricade_hp == 0 and _events_named(events, "barricade_hit").size() == 2
		and _events_named(events, "barricade_broken").size() == 1 and repair.wall_hp == 16,
		"heavy foes break the finite barrier before reaching the wall")
	repair.coins -= 1
	_check(repair.barricade_repair_cost() == 12 and not repair.repair_barricade() and repair.barricade_hp == 0 and repair.coins == 11,
		"repair requires the full coin cost")
	repair.coins += 1
	_check(repair.repair_barricade() and repair.barricade_hp == Battle.BARRICADE_MAX_HP and repair.coins == 0,
		"repair deducts exactly twelve coins and restores full HP")
	repair.step(0.10)
	events = repair.drain_events()
	_check(not _contains_event(events, "barricade_hit") and _contains_event(events, "barricade_repaired")
		and repair.barricade_hp == Battle.BARRICADE_MAX_HP, "repair does not add retroactive damage from foes already across")
	repair.enemies.append(_enemy(112, 0.182, 1, "dog"))
	repair.step(0.10)
	_check(repair.barricade_hp == Battle.BARRICADE_MAX_HP - 1, "a new crossing can damage the repaired barricade")


func _test_approach_speed_and_first_runner() -> void:
	var speeds = Battle.new()
	_empty_ranged(speeds)
	speeds.begin_next_wave()
	speeds.enemies.clear()
	speeds.enemies.append(_enemy(100, 0.90, 5))
	speeds.enemies.append(_enemy(101, 0.90, 5, "runner"))
	speeds.enemies.append(_enemy(102, 0.90, 5, "armor"))
	speeds.step(2.0)
	_check(is_equal_approx(float(speeds.enemies[0]["x"]), 0.842), "walker advances at 0.029 field units per second")
	_check(is_equal_approx(float(speeds.enemies[1]["x"]), 0.816), "runner advances at 0.042 field units per second")
	_check(is_equal_approx(float(speeds.enemies[2]["x"]), 0.854), "armor advances at 0.023 field units per second")

	var opening = Battle.new()
	_empty_ranged(opening)
	opening.begin_next_wave()
	_check(opening.remaining_enemies() == 12, "wave 1 has a dozen enemies")
	opening.step(16.95)
	_check(not opening.enemies.any(func(enemy: Dictionary) -> bool: return enemy["kind"] == "runner"),
		"the opening gives the slower villagers a head start before the first runner")
	opening.step(0.10)
	_check(opening.enemies.any(func(enemy: Dictionary) -> bool: return enemy["kind"] == "runner"),
		"the first runner appears after 17 seconds")


func _test_crossbow_armor_and_single_hits() -> void:
	var battle = Battle.new()
	battle.coins = 80
	_check(not battle.purchase("crossbow", "power") and battle.coins == 80, "locked weapon requires unlock")
	_check(battle.purchase("crossbow", "unlock") and battle.coins == 56, "coin shop buys the crossbow rather than upgrade points")
	_empty_ranged(battle)
	battle.reload_weapon("crossbow")
	battle.begin_next_wave()
	_check(not battle.purchase("bow", "power"), "coin shop cannot buy stat upgrades")
	battle.enemies.clear()
	battle.enemies.append(_enemy(100, 0.20, 5))
	battle.enemies.append(_enemy(101, 0.45, 7, "shield"))
	battle.enemies.append(_enemy(102, 0.62, 5))
	battle.enemies.append(_enemy(103, 0.67, 5, "armor"))
	battle.drain_events()
	battle.step(0.0, 0.01)
	var launches: Array[Dictionary] = _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0]["weapon"] == "crossbow" and launches[0]["enemy_id"] == 101 and battle.kills == 0,
		"crossbow picks the nearest armored or shielded target, even if an ordinary zombie is closer")
	battle.step(0.0, 0.67)
	_check(battle.enemies[0]["hp"] == 5 and is_equal_approx(float(battle.enemies[1]["hp"]), 3.95)
		and battle.enemies[2]["hp"] == 5 and battle.enemies[3]["hp"] == 5,
		"a bolt ignores shields but hurts exactly one enemy")
	var hits: Array[Dictionary] = _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 1 and hits[0]["shot_id"] == launches[0]["shot_id"] and is_equal_approx(float(hits[0]["damage"]), 3.05),
		"piercing bolt damage matches its reduced base value and shares the launch shot ID")

	battle.enemies.assign([_enemy(200, 0.35, 3), _enemy(201, 0.65, 4)])
	battle.step(0.0, 1.13)
	launches = _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0]["enemy_id"] == 200, "the next bolt launches on cadence at the front enemy")
	battle.step(0.0, 0.67)
	_check(battle.kills == 1 and battle.enemies[0]["id"] == 201 and battle.enemies[0]["hp"] == 4,
		"if none are armored, a bolt picks the front zombie and ignores its neighbor")


func _test_bestiary_movement_mitigation_and_breach() -> void:
	var world = Battle.new()
	_empty_ranged(world)
	world.begin_next_wave()
	world.enemies.assign([
		_enemy(200, 0.9, 1, "dog"),
		_enemy(201, 0.9, 6, "shield"),
		_enemy(202, 0.9, 12, "bear"),
		_enemy(203, 0.9, 32, "boss"),
	])
	world.step(2.0)
	_check(is_equal_approx(float(world.enemies[0]["x"]), 0.790) and is_equal_approx(float(world.enemies[1]["x"]), 0.858)
		and is_equal_approx(float(world.enemies[2]["x"]), 0.834) and is_equal_approx(float(world.enemies[3]["x"]), 0.866),
		"dog rushes, the shield is slow, bear advances mid-speed, and the boss is slower still")
	world.enemies[2]["x"] = 0.0001
	world.enemies[3]["x"] = 0.0001
	world.step(0.02)
	var breaches: Array[Dictionary] = _events_named(world.drain_events(), "breach")
	_check(breaches.size() == 2 and breaches[0]["kind"] == "bear" and breaches[0]["damage"] == 4
		and breaches[1]["kind"] == "boss" and breaches[1]["damage"] == 6 and world.wall_hp == 6,
		"bear and boss breach the wall for 4 and 6, respectively")

	var bow = _solo_bow(0.42, 10, "power")
	bow.enemies[0]["kind"] = "shield"
	bow.step(0.0, 0.65)
	_check(is_equal_approx(float(bow.enemies[0]["hp"]), 9.043), "shield reduces upgraded fractional bow damage")

	var crossbow = Battle.new()
	crossbow.coins = 24
	crossbow.purchase("crossbow", "unlock")
	crossbow.weapons["bow"]["ammo"] = 0
	crossbow.weapons["sling"]["ammo"] = 0
	crossbow.begin_next_wave()
	crossbow.enemies.assign([_enemy(250, 0.60, 7, "armor"), _enemy(251, 0.65, 32, "boss")])
	crossbow.step(0.0, 0.75)
	_check(crossbow.enemies[0]["hp"] == 7 and is_equal_approx(float(crossbow.enemies[1]["hp"]), 28.95),
		"crossbow prioritizes the boss over other armor and still deals full damage")


func _test_roster_combat_traits() -> void:
	var battle = Battle.new()
	_check(Battle.ENEMY_SPECS.size() == 16 and Battle.BOSS_ROTATION.size() == 5,
		"the bestiary contains eleven regular enemies and five bosses")
	_check(battle.wave_enemy_kinds().is_empty(), "no atlas is needed before the first wave")
	battle.begin_next_wave()
	_check(battle.wave_enemy_kinds() == ["walker", "herbalist", "runner", "courier"], "each scheduled kind is preloaded once")
	var names: Array[String] = []
	for kind: String in Battle.ENEMY_SPECS:
		var name_ko: String = Battle.enemy_name(kind)
		_check(not name_ko.is_empty() and name_ko != kind and name_ko not in names, "%s has a unique display name" % kind)
		names.append(name_ko)
	_check(Battle.boss_tier("courier") == 0 and Battle.boss_tier("unknown") == 0,
		"ordinary and unknown enemies have no boss tier")
	var previous_scale := 0.0
	var previous_light_durability := 0.0
	var previous_breach := 0
	for kind: String in Battle.BOSS_ROTATION:
		var stats: Dictionary = Battle.ENEMY_SPECS[kind]
		var scale: float = stats["hp_scale"]
		var light_durability: float = scale / battle._damage_for(kind, "bow", 1.0)
		_check(Battle.boss_tier(kind) == Battle.BOSS_ROTATION.find(kind) + 1 and scale > previous_scale
			and light_durability > previous_light_durability and stats["breach"] > previous_breach,
			"%s tier raises piercing and light-weapon durability and breach damage at equal stage difficulty" % kind)
		previous_scale = scale
		previous_light_durability = light_durability
		previous_breach = stats["breach"]
		battle.enemies.assign([_enemy(1200, 0.25, 10, "smith"), _enemy(1201, 0.5, 30, kind)])
		_check(battle._preferred_target("crossbow")["id"] == 1201, "crossbow recognizes the %s boss over nearby armor" % kind)
		var target: Dictionary = battle.enemies[1]
		battle._apply_hit(target, "sling", 1.0)
		battle._apply_hit(target, "trap", 1.0)
		_check(is_equal_approx(target["stun"], 0.12) and is_equal_approx(target["trap_slow"], 0.85),
			"%s inherits boss flinch and trap resistance" % kind)
	battle.enemies.assign([_enemy(1202, 0.2, 10, "herbalist"), _enemy(1203, 0.3, 10, "smith")])
	_check(battle._preferred_target("crossbow")["id"] == 1203 and battle._damage_for("smith", "bow", 1.0) < 1.0,
		"the smith's apron reduces light hits and attracts crossbow fire")
	_check(battle._damage_for("courier", "sling", 1.0) > battle._damage_for("pilgrim", "sling", 1.0),
		"sling is a counter to the fast courier")
	_check(battle._damage_for("warden", "bow", 1.0) < battle._damage_for("banshee", "bow", 1.0)
		and battle._damage_for("warden", "crossbow", 1.0) == 1.0, "crossbow can penetrate the warden's stronger plating")


func _test_no_kill_recovery_and_loss() -> void:
	var battle = Battle.new()
	_empty_ranged(battle)
	battle.begin_next_wave()
	battle.step(75.0)
	_check(battle.phase == "intermission" and battle.kills == 0 and battle.wall_hp == 6, "wave 1 tolerates first-time mistakes and repairs 2 wall points")
	var events: Array[Dictionary] = battle.drain_events()
	var clears: Array[Dictionary] = _events_named(events, "wave_end")
	_check(clears.size() == 1 and clears[0]["repair"] == 2, "wave clear event includes exact repair")
	_check(events.all(func(event: Dictionary) -> bool: return event.get("lane", 0) == 0),
		"all scheduled combat events use lane 0")
	_check(battle.coins == 26 and battle.purchase("crossbow", "unlock"), "crossbow is buyable after wave 1 even without kills")
	_empty_ranged(battle)
	_check(battle.begin_next_wave(), "next wave after unlocking")
	_check(battle.barricade_hp == 0, "destroyed barricade stays destroyed across waves")
	battle.step(85.0)
	_check(battle.phase == "lost" and battle.wall_hp == 0, "ignoring all threats can lose")
	_check(not battle.begin_next_wave() and battle.reload_weapon("bow") == 0 and not battle.strike("trap", 0),
		"defeated game no longer advances or accepts supplies")


func _test_learning_pace_opening() -> void:
	var battle = Battle.new()
	battle.begin_next_wave()
	var real_time: float = 0.0
	var correct_after: float = 8.0
	while battle.phase == "wave" and real_time < 220.0:
		if real_time >= correct_after:
			var weapon: String = "bow" if battle.weapons["bow"]["ammo"] <= battle.weapons["sling"]["ammo"] + 2 else "sling"
			if battle.reload_weapon(weapon) > 0:
				battle.award_study_xp(1)
			if battle.can_upgrade_weapon("bow", "power"):
				battle.upgrade_weapon("bow", "power")
			correct_after += 8.0
		battle.step(0.04, 0.10)
		battle.drain_events()
		real_time += 0.10
	_check(battle.phase == "intermission" and battle.wall_hp >= 12 and battle.kills >= 10,
		"a first-time player answering every eight real seconds can still clear most of the opening wave")


func _test_horde_density() -> void:
	var opening: Array = [
		[0.0, "walker", 2], [6.5, "walker", 2], [12.0, "herbalist", 2], [17.0, "runner", 2],
		[22.0, "walker", 2], [23.3, "walker", 2], [28.0, "walker", 2], [29.4, "walker", 2],
		[31.0, "courier", 2], [36.0, "walker", 2], [37.4, "walker", 2], [38.8, "walker", 2],
	]
	var original_counts: Array[int] = [12, 18, 24, 24, 24, 24, 24, 26, 26, 27, 28, 28, 28, 30, 30]
	for wave_number in range(1, Battle.total_waves() + 1):
		var battle = Battle.new()
		battle.wave = wave_number - 1
		battle.begin_next_wave()
		var schedule: Array = battle._schedule()
		if wave_number == 1:
			_check(schedule == opening, "first wave preserves the exact number, HP and timing of introductory foes")
			continue
		var rank := Battle._difficulty_rank(wave_number)
		var original_count: int = original_counts[rank - 1]
		var extra_count := 2 if wave_number == 2 else (3 if original_count == 24 else (5 if original_count == 30 else 4))
		_check(battle.remaining_enemies() == original_count + extra_count, "wave %d adds the expected horde size" % wave_number)
		var has_boss := Battle.is_boss_wave(wave_number)
		var original_finish := 44.0 if wave_number == 2 else 51.0
		if wave_number >= 4:
			original_finish = _original_late_spawn_time(rank, original_count - 1)
			if has_boss:
				original_finish = maxf(original_finish, _original_late_spawn_time(rank, original_count - 2) + 4.5)
		_check(is_equal_approx(float(schedule.back()[0]), original_finish), "wave %d finishes spawning on its original beat" % wave_number)
		var shortest := INF
		var clusters := 0
		for index in range(1, schedule.size()):
			var gap := float(schedule[index][0]) - float(schedule[index - 1][0])
			shortest = minf(shortest, gap)
			if gap < 0.45:
				clusters += 1
		_check(shortest >= 0.25 - 0.00001 and clusters >= extra_count,
			"wave %d has denser groups without same-time spawns" % wave_number)
		if has_boss:
			_check(float(schedule[-1][0]) - float(schedule[-2][0]) >= 4.5 - 0.00001,
				"wave %d still gives the boss its own entrance" % wave_number)


func _original_late_spawn_time(rank: int, index: int) -> float:
	return floori(float(index) / 6.0) * (14.5 - (rank - 4) * 0.15) + index % 6 * 0.72


func _test_full_clear() -> void:
	var battle = Battle.new()
	var stage_ends: Array[int] = [5, 10, 15, 22, 29, 36, 46, 56, 66, 76]
	var expected_bosses: Array[int] = [5, 10, 15, 20, 27, 34, 41, 46, 51, 56, 61, 66, 71, 76]
	for wave_end in range(81, Battle.total_waves() + 1, 5):
		stage_ends.append(wave_end)
		expected_bosses.append(wave_end)
	var cleared_stages: Array[int] = []
	var boss_waves: Array[int] = []
	var defeated_bosses: Array[int] = []
	var boss_kinds: Array[String] = []
	var debut_hp: Array[int] = []
	var first_spawns: Dictionary = {}
	for expected_wave in range(1, Battle.total_waves() + 1):
		if expected_wave == 2:
			_check(battle.purchase("crossbow", "unlock"), "unlock crossbow after wave 1")
		if battle.phase == "stage_clear":
			_check(not battle.begin_next_wave() and battle.begin_next_stage() and battle.wave == expected_wave,
				"starting the next stage is explicit")
		else:
			_check(battle.begin_next_wave() and battle.wave == expected_wave, "can start wave %d" % expected_wave)
		var remaining: int = battle.remaining_enemies()
		var spawned := 0
		var time: float = 0.0
		var lesson_after: float = 0.0
		var last_spawn: String = ""
		while battle.phase == "wave" and time < 220.0:
			if time >= lesson_after:
				var weapon: String = "bow"
				if expected_wave > 1 and int(battle.weapons["crossbow"]["ammo"]) <= 1:
					weapon = "crossbow"
				elif int(battle.weapons["bow"]["ammo"]) > 4 and int(battle.weapons["sling"]["ammo"]) < 6:
					weapon = "sling"
				if battle.reload_weapon(weapon) > 0:
					battle.award_study_xp()
				if battle.barricade_hp == 0:
					battle.repair_barricade()
				if battle.can_upgrade_weapon("bow", "power") and battle.weapons["bow"]["power"] < 2:
					battle.upgrade_weapon("bow", "power")
				elif battle.can_upgrade_weapon("crossbow", "power") and battle.weapons["crossbow"]["power"] < 3:
					battle.upgrade_weapon("crossbow", "power")
				elif battle.can_upgrade_weapon("bow", "projectiles"):
					battle.upgrade_weapon("bow", "projectiles")
				elif battle.can_upgrade_weapon("crossbow", "projectiles"):
					battle.upgrade_weapon("crossbow", "projectiles")
				elif battle.can_upgrade_weapon("crossbow", "power"):
					battle.upgrade_weapon("crossbow", "power")
				lesson_after = time + (3.75 if weapon == "crossbow" else 3.0)
			battle.step(0.06, 0.12)
			for event: Dictionary in battle.drain_events():
				if event["type"] == "spawn":
					spawned += 1
					last_spawn = str(event["kind"])
					if not first_spawns.has(last_spawn):
						first_spawns[last_spawn] = expected_wave
					if Battle.is_boss_kind(last_spawn):
						boss_kinds.append(last_spawn)
						boss_waves.append(int(event["wave"]))
						if first_spawns[last_spawn] == expected_wave:
							debut_hp.append(int(event["max_hp"]))
						var stage: int = event["stage"]
						var local: int = event["stage_wave"]
						var base_hp := 32 + (mini(stage, 15) - 1) * 5 + (10 if local == 10 else 0)
						var boss_hp := roundi(base_hp * float(Battle.ENEMY_SPECS[last_spawn]["hp_scale"]))
						_check(expected_wave in expected_bosses and event["hp"] == boss_hp
							and event["max_hp"] == event["hp"], "boss HP and stage metadata match wave %d" % expected_wave)
				elif event["type"] == "kill" and Battle.is_boss_kind(event["kind"]):
					defeated_bosses.append(expected_wave)
					_check(event["coins"] == 30 and event["lethal"], "defeating the wave %d boss awards 30 coins" % expected_wave)
			time += 0.12
		var finish := "won" if expected_wave == Battle.total_waves() else ("stage_clear" if expected_wave in stage_ends else "intermission")
		_check(battle.phase == finish,
			"automatic fire, realistic replenishment and upgrades can finish wave %d" % expected_wave)
		_check(spawned == remaining, "wave %d actually spawns its entire scheduled horde" % expected_wave)
		_check(Battle.is_boss_kind(last_spawn) == (expected_wave in expected_bosses), "boss is the last spawn on the local fifth and tenth waves")
		if battle.phase in ["stage_clear", "won"]:
			cleared_stages.append(battle.stage_number())
		if battle.phase == "lost" or battle.phase == "wave":
			break
	_check(first_spawns.get("dog") == 2 and first_spawns.get("shield") == 3 and first_spawns.get("bear") == 4,
		"dog, shield, bear enter gradually in waves 2, 3 and 4")
	_check(first_spawns.get("courier") == 1 and first_spawns.get("herbalist") == 1
		and first_spawns.get("smith") == 2 and first_spawns.get("pilgrim") == 2 and first_spawns.get("ferryman") == 3,
		"all five new villagers appear in the opening three waves")
	_check(boss_kinds.slice(0, 14) == ["boss", "banshee", "matriarch", "warden", "staglord", "boss", "banshee",
		"matriarch", "warden", "staglord", "boss", "banshee", "matriarch", "warden"],
		"the five bosses cycle across stage boundaries, including the fifth and tenth wave of one stage")
	_check(boss_waves == expected_bosses and defeated_bosses == expected_bosses,
		"campaign defeats every scheduled boss")
	_check(debut_hp == [32, 40, 50, 59, 74], "boss debut health rises from the familiar 32 HP to the staglord's 74 HP")
	_check(cleared_stages == range(1, Battle.stage_count() + 1) and battle.phase == "won" and battle.wave == Battle.total_waves()
		and battle.wall_hp > 0 and battle.kills >= 1700 and battle.study_level >= 5,
		"all course stages are winnable with ammo and XP-based progression")
	_check(not battle.begin_next_wave() and not battle.begin_next_stage(), "the campaign ends at the final stage")


func _solo_bow(x: float, hp: int, upgrade: String = ""):
	var battle = Battle.new()
	battle.weapons["sling"]["ammo"] = 0
	battle.begin_next_wave()
	battle.enemies.clear()
	battle.enemies.append(_enemy(100, x, hp))
	if not upgrade.is_empty():
		battle.award_study_xp(3)
		_check(battle.upgrade_weapon("bow", upgrade), "upgrade bow fixture: %s" % upgrade)
	battle.drain_events()
	return battle


func _empty_ranged(battle: Variant) -> void:
	for weapon: String in ["bow", "sling", "crossbow"]:
		battle.weapons[weapon]["ammo"] = 0


func _enemy(id: int, x: float, hp: int, kind: String = "walker") -> Dictionary:
	return {"id": id, "kind": kind, "lane": 0, "x": x, "hp": hp, "max_hp": hp, "stun": 0.0}


func _events_named(events: Array[Dictionary], kind: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event: Dictionary in events:
		if event["type"] == kind:
			found.append(event)
	return found


func _contains_event(events: Array[Dictionary], kind: String) -> bool:
	return not _events_named(events, kind).is_empty()


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
