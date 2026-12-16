extends SceneTree
## Runs the actual battle simulation. No retries, XP or stage rewards are injected.
## Append -- balanced verbose batch=3 for three answers per viewing break instead of two.
## Use batch=0 to skip the viewing break whenever a full supply grant fits.
const Battle = preload("res://game/battle_model.gd")
const C = Battle.Campaign
var b := Battle.new()
var bank := DefenseQuizBank.new(601)
var profile := "balanced"
var batch_size := 2
var turns := 0
var correct_answers := 0
var spent := 0
var repairs := 0
var plan := []
var played := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var solving := played.duplicate()
var losses := [0, 0, 0, 0, 0, 0]
var peak := 0
var longest := 0.0
var verbose := false
var low := 0
var dry_attempts := 0
var dry_losses := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		profile = args[0]
	verbose = "verbose" in args
	for option in args:
		if option.begins_with("batch="):
			var size := option.trim_prefix("batch=")
			if not size.is_valid_int() or size.to_int() < 0:
				push_error("Expected a non-negative number of answers per viewing break")
				quit(2)
				return
			batch_size = size.to_int()
	plan = [0, "bow", -1, "crossbow", "multishot", "fire_arrow", "piercing"]
	var offense := ["piercing", "multishot", "piercing", "multishot", "fire_arrow", "piercing", "multishot"]
	var defense := [0, 1, -1, 0, 1, 2, -1, 0, 1, 2, -1, 0, 1, 2, -1, 1, 2, 2]
	if profile in ["attack", "expert"]:
		plan += offense + defense
	elif profile == "defense":
		plan += defense.slice(0, 4) + offense.slice(0, 4) + defense.slice(4, 7) + offense.slice(4) + defense.slice(7)
	else:
		plan += [0, 1, "piercing", -1, "multishot", 0, 1, 2, "piercing", -1, "multishot",
			0, 1, 2, "piercing", -1, "multishot", 0, 1, 2, -1, 1, 2, 2]
	for n in 11 - plan.count("fire_arrow"):
		plan.append("fire_arrow")
	var stage := 1
	var attempts := 0
	while stage <= C.STAGES and attempts < 220:
		attempts += 1
		if stage >= C.PERIOD_START[4] and stage > b.stage_number():
			_check_without_answers(stage)
		b.start_stage(stage)
		low = b.wall_hp
		while true:
			_wave()
			low = mini(low, b.wall_hp)
			if b.phase == "lost" or b.phase == "won":
				break
			_shop()
			if b.phase == "stage_clear":
				break
			b.begin_next_wave()
		if verbose or b.phase == "lost":
			print("%02d #%d %s w%d Lv%d HP%d/%d money%d spent%d repairs%d turns%d correct%d words%d capacity%d" % [
				stage, attempts, b.phase, b.wave, b.study_level, low, b.max_wall_hp, b.coins, spent, repairs,
				turns, correct_answers, bank.unlocked_count, b.capacity_rank])
		if b.phase == "lost":
			losses[C.period_for(stage)] += 1
		else:
			stage += 1
	var ratio := []
	for i in 6:
		ratio.append(snappedf(100.0 * solving[i] / maxf(played[i], 1.0), 0.1))
	print(JSON.stringify({"profile": profile, "attempts": attempts, "batch_size": batch_size,
		"cleared": stage-1, "level": b.study_level,
		"words": bank.unlocked_count, "word_cap": bank.words_for_level(b.study_level),
		"correct": correct_answers, "capacity_rank": b.capacity_rank, "ammo_capacity": b.ammo_capacity(),
		"reload_amount": Battle.reload_amount(b.ammo_capacity()), "no_quiz_attempts": dry_attempts,
		"no_quiz_losses": dry_losses, "kills": b.kills, "repairs": repairs,
		"budget": spent + b.coins, "purchasing_pct": snappedf((spent + b.coins) * 100.0 / Battle.Economy.total_cost(), 0.1), "total": Battle.Economy.total_cost(), "losses": losses, "quiz_pct": ratio,
		"peak": peak, "longest": longest, "turns": turns}))
	quit(0 if stage == C.STAGES + 1 else 1)


# Isolate the no-answer check so none of its kills affect the campaign.
func _check_without_answers(stage: int) -> void:
	dry_attempts += 1
	var dry := Battle.new()
	dry.clears = b.clears.duplicate()
	dry.weapons = b.weapons.duplicate(true)
	dry.capacity_rank = b.capacity_rank
	dry.barriers.assign(b.barriers.duplicate(true))
	dry.wall_level = b.wall_level
	dry.max_wall_hp = b.max_wall_hp
	dry.start_stage(stage)
	while dry.phase == "wave" and dry._elapsed < 300.0:
		dry.step(1.0)
	if dry.phase == "lost":
		dry_losses += 1


func _wave() -> void:
	var period := C.period_for(b.stage_number())
	var elapsed := 0.0
	var wait := 0.0
	var answer := 0.0
	var duration := 3.0 if profile == "expert" else 4.0
	var answers_in_batch := 0
	while b.phase == "wave":
		var dt := 0.25
		if wait > 0.0:
			wait -= dt
		elif answer > 0.0 or b.reload_preview() == Battle.reload_amount(b.ammo_capacity()):
			answer += dt
			solving[period] += dt
			if answer >= duration:
				answer = 0.0
				turns += 1
				answers_in_batch += 1
				var correct := profile == "expert" or turns % 5 != 0
				bank.record(bank.make_supply_question(), correct)
				if correct:
					correct_answers += 1
					b.reload_ammo()
					if b.study_level == Battle.max_level():
						bank.unlock_practiced(b.study_level)
				if batch_size > 0 and answers_in_batch == batch_size:
					wait = 6.0 if profile == "expert" else 8.0
					answers_in_batch = 0
		b.step(dt)
		for event in b.drain_events():
			if event.type == "level_up":
				bank.unlock_practiced(int(event.level))
		peak = maxi(peak, b.enemies.size())
		elapsed += dt
		if b.upgrade_points > 0 and b.phase != "lost":
			_upgrade()
		if elapsed > 600:
			push_error("Wave exceeded 10 minutes")
			quit(2)
			return
	longest = maxf(longest, elapsed)
	played[period] += elapsed


func _upgrade() -> void:
	# Weight shared capacity as 20 ranks per equipped weapon during early progression.
	var equipped := 0
	for id in Battle.RANGED_WEAPONS:
		if b.weapons[id].level > 0:
			equipped += 1
	while b.upgrade_points > 0:
		var best := INF
		var choice := ""
		var stat := ""
		for id in Battle.RANGED_WEAPONS:
			if not b.can_upgrade_weapon(id):
				continue
			for key in b.upgrade_branches(id):
				if not b.can_upgrade_weapon(id, key):
					continue
				var value: float = float(b.upgrade_rank(id, key)) / Battle.RANK_CAPS[key]
				if key == "capacity":
					value *= 0.20 * Battle.RANGED_WEAPONS.size() / equipped
				if key in ["power", "pierce"]:
					value *= 0.66 if profile in ["attack", "expert"] else 0.76
				if key == "range" and profile == "defense":
					value *= 0.85
				if value < best:
					best = value
					choice = id
					stat = key
		if choice.is_empty():
			return
		b.upgrade_weapon(choice, stat)


func _shop() -> void:
	for index in range(-1, b.barriers.size()):
		var price := b.defense_cost(index, true)
		if price > 0 and b.improve_defense(index, true):
			repairs += price
	while not plan.is_empty():
		var item: Variant = plan.front()
		var cash := b.coins
		if item is int:
			if not b.improve_defense(item):
				break
		elif b.get_cost(item) > 0:
			if not b.purchase(item):
				break
		elif b.extra_cost(item) > 0 and not b.purchase_extra(item):
			break
		if verbose:
			print("  ", C.time_for(b.stage_number()), " w", b.wave, " ", item, " ", cash - b.coins)
		spent += cash - b.coins
		plan.pop_front()
