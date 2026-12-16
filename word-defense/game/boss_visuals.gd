extends RefCounted
## Shared between the battlefield and the animated bestiary. The sprite supplies
## the gait and silhouette. Back ornaments and cast effects identify the champion.

const Campaign = preload("res://game/campaign.gd")
const COLORS := {
	"farmer": Color("#eac372"), "butcher": Color("#e86046"), "captain": Color("#739acf"),
	"giant": Color("#7cbd68"), "bellringer": Color("#efb254"), "redsmith": Color("#ff5630"),
	"jailer": Color("#74c8d1"), "queen": Color("#b0dc37"), "stone": Color("#96a1ca"),
	"twins": Color("#c794e7"), "knight": Color("#f69771"), "thorn": Color("#a1c76a"),
	"burning": Color("#ff8625"), "antler": Color("#54c799"), "stalker": Color("#8bceff"),
	"shadow": Color("#7979ca"), "monk": Color("#ffdb95"), "king": Color("#ad83ff"),
	"bone": Color("#d2edf4"), "lord": Color("#a458ab"), "nightmare": Color("#de5ac4"),
	"emperor": Color("#f1cb62"), "apocalypse": Color("#fb4e49"),
}


static func skin(kind: String) -> String:
	return Campaign.SPECS[kind].skin if Campaign.SPECS.has(kind) else kind


static func color(kind: String, form: int = 1) -> Color:
	if kind == "apocalypse":
		if form == 2:
			return Color("#ce69ff")
		if form == 3:
			return Color("#ffbc40")
	return COLORS.get(kind, Color.WHITE)


static func paint(kind: String, form: int) -> Color:
	return Color.WHITE.lerp(color(kind, form), 0.53)


static func back(canvas: CanvasItem, enemy: Dictionary, feet: Vector2, height: float, clock: float) -> void:
	var kind: String = enemy.kind
	var form := int(enemy.get("form", 1))
	var warning := float(enemy.get("warning", 0))
	var active := float(enemy.get("active", 0)) > 0
	var hidden := bool(enemy.get("hidden", false))
	var accent := color(kind, form)
	var center := feet - Vector2(0, height * 0.62)
	var r := height * 0.405
	var glow := 0.5 + 0.5 * sin(clock * 4.0)
	var pulse := 0.15 + glow * 0.08 if not active else 0.36
	canvas.draw_circle(center, r, Color(accent, pulse * (0.34 if hidden else 1.0)))
	if hidden:
		return
	var line := Color(accent, 0.75)
	var glow_line := Color(accent.lightened(0.48), 0.84)
	var weight := maxf(1.0, r * 0.041)
	match kind:
		"farmer", "thorn", "antler":
			# Dried sheaves, barbs or small antler offshoots.
			for sign_value in [-1.0, 1.0]:
				var stem := center + Vector2(sign_value * r * 0.56, 0)
				var tip := stem + Vector2(sign_value * 0.38, -0.74) * r
				canvas.draw_line(stem, tip, line, weight, true)
				var count := 4 if kind == "farmer" else 3
				for n in count:
					var joint := stem.lerp(tip, n / float(count))
					var leaf := Vector2(sign_value * (0.14 if kind == "farmer" else 0.25), -0.16)
					if kind == "thorn":
						leaf.y = 0
					if kind == "antler":
						leaf.x *= -1
						leaf.y *= 2
					canvas.draw_line(joint, joint + leaf * r, glow_line, weight * 1.6, true)
		"bellringer", "monk", "stalker", "shadow", "nightmare":
			var halo := center - Vector2(0, r * 0.29)
			var rings := 2 if kind in ["bellringer", "monk"] else 1
			for i in rings:
				canvas.draw_arc(halo, r * (0.77 + i * 0.13), -PI, 0.15, 32, line, weight, true)
			if kind == "stalker":
				canvas.draw_arc(halo + Vector2(0, r * 0.18), r * 0.93, -PI, 0.0, 32, glow_line, weight, true)
			if kind == "shadow" or kind == "nightmare":
				for i in 5:
					var mote := halo + Vector2.from_angle(-PI + (i + 0.5) * PI / 5) * r
					canvas.draw_circle(mote, r * (0.07 + glow * 0.025), line)
		"queen", "king", "emperor", "lord", "apocalypse":
			# Floating crystal crowns. The last lord adds a tier at each change of form.
			var spikes: int = {"queen": 5, "king": 7, "emperor": 9, "lord": 3}.get(kind, 3 + form * 2)
			for i in spikes:
				var angle := -PI + (i + 0.5) * PI / spikes
				var ray := Vector2.from_angle(angle) * r
				var normal := ray.orthogonal() * 0.105
				var tip := center + ray * ((1.1 if i % 2 == 0 else 0.93) + 0.065 * glow)
				canvas.draw_colored_polygon(PackedVector2Array([center + ray * 0.54,
					center + ray * 0.79 + normal, tip, center + ray * 0.79 - normal]), line)
				canvas.draw_line(center + ray * 0.77, tip, glow_line, weight, true)
			if form >= 2 or kind == "emperor":
				canvas.draw_arc(center, r * 0.94, -PI, 0.0, 32, line, weight, true)
			if form >= 3:
				canvas.draw_arc(center, r * 1.18, -PI, 0.0, 32, glow_line, weight * 1.3, true)
		"burning", "redsmith", "giant", "twins":
			for i in 8:
				var t := fposmod(clock * 0.46 + i * 0.37, 1)
				var d := -1.0 if i % 2 == 0 else 1.0
				var p := center + Vector2(d * (0.72 + 0.1 * cos(i * 1.7 + clock)), 0.48 - t * 1.28) * r
				if kind in ["giant", "twins"]:
					canvas.draw_circle(p, r * (0.15 - 0.10 * t), Color(line, 0.81 - 0.53 * t), false, weight, true)
				else:
					canvas.draw_line(p, p - Vector2(d * 0.1, -0.25) * r, Color(line, 0.78 - 0.63 * t), weight * 2.2, true)
		_:
			# Heavy champions carry angular plates with individual rivets.
			for d in [-1.0, 1.0]:
				var top := center + Vector2(d * 0.90, -0.75) * r
				var joint := center + Vector2(d * 0.77, 0.03) * r
				canvas.draw_colored_polygon(PackedVector2Array([center, top, joint, center + Vector2(0, r * 0.64)]),
					line.darkened(0.46))
				canvas.draw_line(top, joint, glow_line, weight * 1.4, true)
				for i in 3:
					canvas.draw_circle(top.lerp(joint, i * 0.31 + 0.27), weight * 1.2, line)
	if warning > 0:
		var ring := r * (0.90 + clampf(warning * 0.2, 0, 0.42))
		canvas.draw_arc(center, ring, 0.0, TAU, 48, Color("#ffbf74", 0.52 + 0.4 * glow), weight, true)


static func front(canvas: CanvasItem, enemy: Dictionary, feet: Vector2, height: float, clock: float) -> void:
	var kind: String = enemy.kind
	var accent := color(kind, int(enemy.get("form", 1))).lightened(0.35)
	var center := feet - Vector2(0, height * 0.5)
	var r := height * 0.5
	var weight := maxf(1.0, r * 0.04)
	if float(enemy.get("shield", 0)) > 0:
		canvas.draw_circle(center, r, Color("#85daff", 0.13))
		canvas.draw_arc(center, r, PI * 0.43, PI * 1.57, 32, Color("#b3eeff", 0.89), weight * 1.6, true)
	if float(enemy.get("active", 0)) <= 0:
		return
	var skills: Array = Campaign.SPECS[kind].skills
	if kind == "apocalypse" and int(enemy.get("form", 1)) > 1:
		skills = ["summon", "haste"] if enemy.form == 2 else ["shield", "charge"]
	for skill in skills:
		match skill:
			"heal", "regen", "health":
				for i in 4:
					var t := fposmod(0.25 * i + clock * 0.61, 1.0)
					var p := center + Vector2((i % 2 * 2 - 1) * 0.55, 0.66 - t * 1.31) * r
					for axis in [Vector2.RIGHT, Vector2.DOWN]:
						canvas.draw_line(p - axis * r * 0.115, p + axis * r * 0.115, Color("#99ffb2"), weight * 1.4)
			"charge", "sprint", "haste", "smash":
				for i in 3:
					var t := fposmod(clock * 1.2 + i * 0.333, 1)
					var p := center + Vector2(0.38 + 0.48 * t, (i - 1) * 0.27) * r
					canvas.draw_line(p, p + Vector2(r * 0.65, -2), Color(accent, 1 - t), weight * 1.3)
			"stealth":
				canvas.draw_arc(center, r * 0.93, PI * 0.81, PI * 1.74, 24, Color(accent, 0.36), weight)
			"guard", "armor", "shield", "thorn":
				canvas.draw_arc(center, r * 0.83, PI * 0.73, PI * 1.27, 8, accent, weight * 1.8, true)
			_:
				# Summoning circles and the transforming lord's expanding shockwave.
				var count := 2 if skill in ["summon", "split"] else 1
				for i in count:
					var t := fposmod(clock * 0.75 + i * 0.48, 1)
					var offset := Vector2(r * (i * 2 - 1) * 0.40, r * 0.42) if count == 2 else Vector2.ZERO
					canvas.draw_arc(center + offset, r * (0.2 + t * 0.68), 0.0, TAU, 32,
						Color(accent, 1 - t), weight, true)
