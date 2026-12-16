extends SceneTree
## godot --headless --path word-defense --script res://tools/simulate_final_stage.gd
## To try a loadout, append e.g. -- sling,bow,crossbow piercing 3
## Arguments: weapons, purchased abilities (or none), common rank (0-10),
## then optional stat overrides, e.g. power=8 pierce=6 capacity=0.
## Rank values are tenths of each stat's cap. points_required reports actual points spent.
## Isolates weapon strength from quiz speed. Run against the course in content/course.json.
const Battle = preload("res://game/battle_model.gd")
const Course = preload("res://game/course.gd")
const TICK := 1.0 / 60.0
const RANK_SCALE := 10


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() < 3 or not args[2].is_valid_int():
			push_error("Expected weapons abilities rank [branch=rank ...]")
			quit(1)
			return
		var loadout := Array(args[0].split(",", false))
		var abilities := [] if args[1] == "none" else Array(args[1].split(",", false))
		var rank := args[2].to_int()
		var overrides := {}
		for option in args.slice(3):
			var pair := option.split("=")
			if pair.size() != 2 or not pair[1].is_valid_int() or int(pair[1]) not in range(RANK_SCALE + 1):
				push_error("Invalid stat override: " + option)
				quit(1)
				return
			overrides[pair[0]] = int(pair[1])
		var result := _simulate(loadout, abilities, rank, overrides)
		print(JSON.stringify(result))
		quit(1 if result.is_empty() else 0)
		return
	var loadouts := [["sling"], ["bow"], ["crossbow"], Battle.RANGED_WEAPONS]
	for loadout: Array in loadouts:
		var abilities := []
		for weapon: String in loadout:
			if weapon in Battle.RANGED_WEAPONS:
				abilities.append(Battle.SPECIAL_ABILITIES[weapon])
		var result := _simulate(loadout, abilities, RANK_SCALE, {})
		if result.is_empty():
			quit(1)
			return
		print(JSON.stringify(result))
	quit()


func _simulate(loadout: Array, abilities: Array, rank: int, overrides: Dictionary) -> Dictionary:
	if rank < 0 or rank > RANK_SCALE or loadout.is_empty():
		push_error("Loadout requires a weapon and a rank from 0 through 10")
		return {}
	var battle := Battle.new()
	battle.phase = "intermission"
	# Disable the starter sling for solo loadouts so it cannot fire from the shared reserve.
	if "sling" not in loadout:
		battle.weapons.sling.level = 0
	var coins_required := 0
	for weapon: String in loadout:
		if not battle.weapons.has(weapon):
			push_error("Unknown weapon: " + weapon)
			return {}
	for item: String in ["crossbow", "bow"]:
		if item not in loadout:
			continue
		battle.coins = battle.get_cost(item)
		coins_required += battle.coins
		if not battle.purchase(item):
			push_error("Could not equip " + item)
			return {}
	for ability: String in abilities:
		if Battle.SPECIAL_ABILITIES.find_key(ability) not in loadout:
			push_error("Ability requires its weapon: " + ability)
			return {}
		battle.coins = battle.get_cost(ability)
		coins_required += battle.coins
		if not battle.purchase(ability):
			push_error("Could not install " + ability)
			return {}
		while battle.extra_cost(ability) > 0:
			battle.coins = battle.extra_cost(ability)
			coins_required += battle.coins
			battle.purchase_extra(ability)
	var points_required := 0
	var applied_overrides := {}
	for weapon: String in Battle.RANGED_WEAPONS:
		if weapon not in loadout:
			continue
		for branch in battle.upgrade_branches(weapon):
			var fraction := int(overrides.get(branch, rank)) / float(RANK_SCALE)
			var target_rank := roundi(fraction * Battle.RANK_CAPS[branch])
			if overrides.has(branch):
				applied_overrides[branch] = true
			# Later weapons inherit any shared capacity already paid for.
			var current_rank := battle.upgrade_rank(weapon, branch)
			points_required += target_rank - current_rank
			battle.upgrade_points += target_rank - current_rank
			for current in range(current_rank, target_rank):
				if not battle.upgrade_weapon(weapon, branch):
					push_error("Could not upgrade %s %s to rank %d" % [weapon, branch, current + 1])
					return {}
	if applied_overrides.size() != overrides.size():
		push_error("Unknown or unavailable stat override")
		return {}
	battle.drain_events()

	var stage := Battle.stage_count()
	var waves := Battle.waves_in_stage(stage)
	battle.wave = Battle.total_waves() - waves
	var elapsed := 0.0
	var clears := 0
	var boss_killed := false
	var minimum_wall := battle.wall_hp
	var shots := {}
	battle.ammo = Battle.starting_ammo(battle.ammo_capacity())
	var grant := Battle.reload_amount(battle.ammo_capacity())
	var resupplies := 0
	while battle.begin_next_wave():
		while battle.phase == "wave":
			# Simulate one full quiz grant whenever the shared reserve has room.
			if grant > 0 and battle.reload_preview() == grant:
				battle.reload_ammo()
				resupplies += 1
			battle.step(TICK, TICK)
			elapsed += TICK
			for event in battle.drain_events():
				if event.type == "fire" and event.salvo_index == 0:
					shots[event.weapon] = 1 + int(shots.get(event.weapon, 0))
				elif event.type == "breach":
					minimum_wall = mini(minimum_wall, int(event.wall_hp))
				elif event.type == "kill" and Battle.is_boss_kind(event.kind):
					boss_killed = true
			if elapsed >= 3600.0:
				push_error("Simulation exceeded one hour")
				return {}
		if battle.phase in ["intermission", "won"]:
			clears += 1
	return {
		"course": Course.data.language, "stage": stage, "loadout": loadout,
		"last_global_wave": battle.wave, "abilities": abilities, "rank": rank, "overrides": overrides,
		"coins_required": coins_required, "points_required": points_required,
		"capacity_rank": battle.capacity_rank, "ammo_capacity": battle.ammo_capacity(),
		"shots": shots, "reload_amount": grant, "full_resupplies": resupplies,
		"waves_cleared": clears, "waves": waves, "outcome": battle.phase,
		"kills": battle.kills, "boss_killed": boss_killed, "wall_hp": battle.wall_hp,
		"minimum_wall_hp": minimum_wall, "seconds": snappedf(elapsed, 0.1),
	}
