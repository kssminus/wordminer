extends RefCounted
## All ability timers live on the enemy so pausing/saving freezes every cooldown.
## No real-time timers, node references, or separate RNG are needed on restore.
const Campaign = preload("res://game/campaign.gd")
const WARNING_SECONDS := 2.0
const ACTIVE_SECONDS := 3.0
const CAST_SECONDS := 10.0
const AURA_RADIUS := 0.38
const MAX_SUMMONS := 2
const MAX_HEALS := 2
const MAX_SHIELDS := 2


static func on_spawn(enemy: Dictionary) -> void:
	if enemy.kind not in Campaign.BOSSES:
		return
	enemy.form = 1
	enemy.cast_in = 5.0
	enemy.warning = 0.0
	enemy.active = 0.0
	enemy.hidden = false
	enemy.shield = 0.0
	enemy.shields = 0
	enemy.heals = 0
	enemy.summons = 0


static func tick(battle, dt: float) -> void:
	if dt <= 0.0:
		return
	# Only the actors present at slice start can cast. A summon joins movement
	# immediately but cannot tick an ability until the following slice.
	for index in battle.enemies.size():
		var enemy: Dictionary = battle.enemies[index]
		if enemy.has("haste"):
			enemy.haste = maxf(0.0, float(enemy.haste) - dt)
		if not enemy.has("cast_in"):
			continue
		enemy.active = maxf(0.0, float(enemy.active) - dt)
		enemy.hidden = enemy.active > 0.0 and enemy.kind in ["shadow", "nightmare"]
		if enemy.kind == "burning" and enemy.x <= 0.0:
			_scorch(battle, enemy, dt)
		if enemy.kind == "apocalypse" and enemy.form == 1:
			continue
		enemy.cast_in = float(enemy.cast_in) - dt
		enemy.warning = float(enemy.cast_in) if enemy.cast_in <= WARNING_SECONDS else 0.0
		if enemy.cast_in <= 0.00001:
			enemy.cast_in += CAST_SECONDS
			enemy.warning = 0.0
			_cast(battle, enemy)


static func _cast(battle, enemy: Dictionary) -> void:
	var skills: Array = Campaign.SPECS[enemy.kind].skills
	if enemy.kind == "apocalypse":
		skills = ["summon", "haste"] if enemy.form == 2 else ["shield", "charge"]
	enemy.active = 1.2 if "sprint" in skills else ACTIVE_SECONDS
	enemy.hidden = "stealth" in skills
	if "shield" in skills and enemy.shields < MAX_SHIELDS:
		enemy.shield = float(enemy.max_hp) * 0.10
		enemy.shields += 1
	if "summon" in skills and enemy.summons < MAX_SUMMONS:
		enemy.summons += 1
		_minions(battle, enemy, "runner", 3)
	if "regen" in skills and enemy.heals < MAX_HEALS and enemy.hp < enemy.max_hp:
		enemy.hp = minf(enemy.max_hp, float(enemy.hp) + float(enemy.max_hp) * 0.12)
		enemy.heals += 1
	var heal: bool = "heal" in skills and enemy.heals < MAX_HEALS
	if not heal and "haste" not in skills:
		return
	var restored := false
	for ally: Dictionary in battle.enemies:
		if ally.id == enemy.id or absf(float(ally.x) - float(enemy.x)) > AURA_RADIUS:
			continue
		if "haste" in skills:
			ally.haste = ACTIVE_SECONDS
		if heal and ally.hp < ally.max_hp:
			ally.hp = minf(ally.max_hp, float(ally.hp) + float(ally.max_hp) * 0.25)
			restored = true
	if restored:
		enemy.heals += 1


static func _minions(battle, enemy: Dictionary, kind: String, count: int) -> void:
	for index in count:
		battle._spawn_enemy(kind, minf(1.02, float(enemy.x) + 0.055 * (1 + index)), true)


static func _scorch(battle, enemy: Dictionary, dt: float) -> void:
	enemy.burn_in = float(enemy.get("burn_in", 1.0)) - dt
	if enemy.burn_in <= 0.00001 and battle.wall_hp > 0:
		enemy.burn_in += 1.0
		battle.wall_hp -= 1
		battle._events.append({
			"type": "breach", "enemy_id": enemy.id, "kind": enemy.kind,
			"x": enemy.x, "lane": 0, "damage": 1, "wall_hp": battle.wall_hp,
		})


## Called only for a landed hit, never to estimate in-flight damage.
static func damage(enemy: Dictionary, amount: float) -> float:
	if not enemy.has("cast_in"):
		return amount
	if enemy.active > 0.0:
		if enemy.kind in ["captain", "knight"]:
			amount *= 0.5
		elif enemy.kind in ["jailer", "lord"]:
			amount *= 0.65
	var absorbed := minf(amount, enemy.shield)
	enemy.shield -= absorbed
	amount -= absorbed
	if enemy.kind == "apocalypse" and enemy.form < 3:
		# Even a lethal burst must pass each threshold in order.
		var threshold := float(enemy.max_hp) * (0.70 if enemy.form == 1 else 0.30)
		if float(enemy.hp) - amount <= threshold:
			enemy.form += 1
			enemy.active = 0.0
			enemy.cast_in = WARNING_SECONDS
			enemy.warning = WARNING_SECONDS
			amount = maxf(0.0, float(enemy.hp) - threshold)
	return amount


static func killed(battle, enemy: Dictionary) -> void:
	if enemy.kind == "twins":
		_minions(battle, enemy, "pilgrim", 2)


static func can_target(enemy: Dictionary) -> bool:
	return not bool(enemy.get("hidden", false))


static func speed(enemy: Dictionary) -> float:
	var base: float = Campaign.SPECS[enemy.kind].speed
	if float(enemy.get("active", 0.0)) > 0.0:
		if enemy.kind == "stalker":
			return base * 3.0
		if enemy.kind in ["redsmith", "knight", "antler", "bone"] or (enemy.kind == "apocalypse" and enemy.form == 3):
			return base * 2.0
	return base * 1.5 if float(enemy.get("haste", 0.0)) > 0.0 else base


static func breach(enemy: Dictionary, barrier: bool) -> int:
	var base: int = Campaign.SPECS[enemy.kind].breach
	if barrier and enemy.kind == "thorn":
		return base * 3
	if not barrier and enemy.kind == "butcher":
		return base * 2
	return base
