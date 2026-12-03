extends Node
## Tiny, offline synthesized effects. No mixer dependency or third-party recordings.

const RATE := 22050
const KEYS := ["ui", "charge", "bow", "sling", "crossbow", "trap", "soft_hit",
	"metal_hit", "blast", "coin", "breach", "wrong", "level_up",
	"bow_hit", "sling_hit", "crossbow_hit", "boss_spawn"]
const LEVELS := [-18.0, -15.0, -13.0, -15.0, -12.5, -16.0, -16.0, -16.0, -9.0, -20.0, -13.0, -9.5, -10.0,
	-13.5, -14.0, -11.5, -13.0]
const VOICE_DUCK_DB := 11.0
const WRONG_VOICE_DUCK_DB := 3.5
const WRONG_SECOND_BEAT := 0.095
const THROTTLE := {"blast": 110, "coin": 70, "soft_hit": 45, "metal_hit": 45, "level_up": 420,
	"bow_hit": 40, "sling_hit": 35, "crossbow_hit": 45, "boss_spawn": 1200}
const LEVEL_CHORD := [523.25, 659.25, 783.99, 1046.50]
# Match the level-up bursts in the battle view, with stronger outer shells.
const FIREWORK_TIMES := [0.10, 0.25, 0.42, 0.59, 0.77, 0.98, 1.17]
const FIREWORK_WEIGHTS := [0.67, 0.58, 0.95, 0.69, 0.83, 0.73, 1.0]
const FIREWORK_PITCHES := [278.0, 398.0, 252.0, 341.0, 307.0, 382.0, 240.0]
const EMBER_STEPS := [0.035, 0.054, 0.080, 0.105, 0.139, 0.178]
const ALTERNATING_MATERIALS := ["bow_hit", "sling_hit", "crossbow_hit"]

var enabled := true
var voice_active := false
var _players: Dictionary = {}
var _alternate_players: Dictionary = {}
var _next_variant: Dictionary = {}
var _last_start: Dictionary = {}
var _headless := false


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	for index in KEYS.size():
		var key: String = KEYS[index]
		_players[key] = _make_player(key, index, 0)
		if key in ALTERNATING_MATERIALS:
			_alternate_players[key] = _make_player(key + "_alt", index, 1)


func _make_player(node_name: String, index: int, variant: int) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.max_polyphony = 3
	player.volume_db = _mix_volume(index)
	player.stream = _synthesize(index, variant)
	add_child(player)
	return player


func _exit_tree() -> void:
	_stop_effects()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		_stop_effects()


func _stop_effects() -> void:
	for player: AudioStreamPlayer in _players.values() + _alternate_players.values():
		player.stop()


func _mix_volume(index: int) -> float:
	var base_db: float = LEVELS[index]
	if not voice_active:
		return base_db
	return base_db - (WRONG_VOICE_DUCK_DB if KEYS[index] == "wrong" else VOICE_DUCK_DB)


func duck_for_voice(active: bool) -> void:
	voice_active = active
	for i in KEYS.size():
		var key: String = KEYS[i]
		var volume_db := _mix_volume(i)
		var player: AudioStreamPlayer = _players.get(key)
		if player:
			player.volume_db = volume_db
		var alternate: AudioStreamPlayer = _alternate_players.get(key)
		if alternate:
			alternate.volume_db = volume_db


func play(key: String) -> void:
	if _headless or not enabled or not _players.has(key):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_start.get(key, -1000)) < int(THROTTLE.get(key, 0)):
		return
	_last_start[key] = now
	var player: AudioStreamPlayer = _players[key]
	if _alternate_players.has(key):
		var variant := int(_next_variant.get(key, 0))
		if variant == 1:
			player = _alternate_players[key]
		_next_variant[key] = 1 - variant
	player.play()


func _synthesize(index: int, variant: int = 0) -> AudioStreamWAV:
	var lengths := [0.060, 0.145, 0.125, 0.10, 0.148, 0.13, 0.13, 0.23, 0.42, 0.13, 0.31, 0.245, 1.43,
		0.155, 0.119, 0.207, 0.76]
	var duration: float = lengths[index]
	var count := roundi(duration * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71639 + index * 239 + variant * 349
	var noise_lp := 0.0
	var noise_slow := 0.0
	var pitch := 0.965 if variant == 1 else 1.0
	for i in count:
		var t := float(i) / RATE
		var ramp := minf(1.0, t * 400.0)
		var noise := rng.randf_range(-1.0, 1.0)
		noise_lp = lerpf(noise_lp, noise, 0.15)
		noise_slow = lerpf(noise_slow, noise, 0.038)
		var warm_noise := noise_lp - noise_slow
		var air_noise := noise - noise_lp
		var signal_value := 0.0
		match index:
			0:
				signal_value = sin(TAU * 480.0 * t) * exp(-t * 60.0) * 0.45
			1:
				var step_freq := 340.0 if t < 0.061 else 510.0
				signal_value = (sin(TAU * step_freq * t) * 0.57 + noise * 0.14) * exp(-fmod(t, 0.061) * 45.0)
			2:
				signal_value = (sin(TAU * (160.0 * t - 280.0 * t * t)) * 0.52 + noise * 0.44) * exp(-t * 26.0)
			3:
				signal_value = (sin(TAU * (510.0 * t - 1600.0 * t * t)) * 0.55 + noise_lp * 0.4) * exp(-t * 29.0)
			4:
				# Crossbow latch, wooden flex, then the bolt's air pulse.
				var latch := (air_noise * 0.51 + sin(TAU * 1270.0 * t) * 0.18) * _envelope(t, 0.001, 130.0)
				var flex := (sin(TAU * 156.0 * t) * 0.33 + sin(TAU * 328.0 * t) * 0.15) * _envelope(t, 0.003, 29.0)
				var release := (warm_noise * 0.67 + air_noise * 0.14) * _envelope(t - 0.010, 0.006, 40.0)
				signal_value = latch + flex + release
			5:
				signal_value = (sin(TAU * 160.0 * t) * 0.27 + sin(TAU * 1000.0 * t) * 0.25 + noise * 0.36) * exp(-t * 26.0)
			6:
				signal_value = sin(TAU * (120.0 * t - 250.0 * t * t)) * exp(-t * 24.0) * 0.57 + noise_lp * exp(-t * 24.0)
			7:
				signal_value = (sin(TAU * 1277.0 * t) * 0.31 + sin(TAU * 2020.0 * t) * 0.14) * exp(-t * 18.0) + noise * exp(-t * 55.0) * 0.2
			8:
				signal_value = sin(TAU * (93.0 * t - 69.0 * t * t)) * exp(-t * 9.0) * 0.85 + noise_lp * exp(-t * 21.0) * 0.8 + noise * exp(-t * 85.0) * 0.43
			9:
				signal_value = (sin(TAU * 1100.0 * t) * 0.27 + sin(TAU * 1660.0 * t) * 0.15) * exp(-t * 23.0)
			10:
				signal_value = sin(TAU * (89.0 * t - 71.0 * t * t)) * exp(-t * 10.0) * 0.77 + noise_lp * exp(-t * 10.0) * 0.71
			11:
				# An immediate descending double knock, unmistakable next to the
				# bright button sound and brief enough to leave the word audible.
				signal_value = _wrong_knock(t, 293.66, 36.0) + _wrong_knock(t - WRONG_SECOND_BEAT, 220.0, 23.0) * 1.04
				signal_value *= 1.0 - smoothstep(0.21, 0.245, t)
			12:
				signal_value = _level_fireworks(t, warm_noise, air_noise)
			13:
				# Arrow: brief air shove and shaft snap followed by a soft, dry knock.
				var snap := (air_noise * 0.47 + _resonance(t, 1379.0, pitch) * 0.16) * _envelope(t, 0.001, 155.0)
				var knock := (_resonance(t, 167.0, pitch) * 0.44 + _resonance(t, 286.0, pitch) * 0.15 + warm_noise * 0.65) * _envelope(t, 0.004, 34.0)
				var air := warm_noise * _envelope(t - 0.005, 0.004, 76.0) * 0.42
				var shaft := _resonance(t - 0.013, 668.0, pitch) * _envelope(t - 0.013, 0.002, 113.0) * 0.17
				signal_value = snap + knock + air + shaft
			14:
				# A small stone has a harder onset and a much quieter surface bounce.
				var tick := (air_noise * 0.45 + _resonance(t, 1933.0, pitch) * 0.20) * _envelope(t, 0.0008, 195.0)
				var click := (_resonance(t, 887.0, pitch) * 0.42 + _resonance(t, 512.0, pitch) * 0.18 + warm_noise * 0.21) * _envelope(t, 0.0018, 79.0)
				var bounce_time := t - (0.042 if variant == 1 else 0.034)
				var bounce := (air_noise * 0.14 + _resonance(bounce_time, 1190.0, pitch) * 0.21 + _resonance(bounce_time, 725.0, pitch) * 0.08) * _envelope(bounce_time, 0.001, 109.0)
				signal_value = tick + click + bounce
			15:
				# Heavier bolt: more chest in the first hit and a short material tail.
				var clack := (air_noise * 0.37 + _resonance(t, 1157.0, pitch) * 0.16) * _envelope(t, 0.001, 142.0)
				var heavy := (_resonance(t, 106.0, pitch) * 0.50 + _resonance(t, 199.0, pitch) * 0.24 + _resonance(t, 377.0, pitch) * 0.10 + warm_noise * 0.42) * _envelope(t, 0.005, 23.0)
				var second := t - 0.022
				var tail := (_resonance(second, 441.0, pitch) * 0.13 + warm_noise * 0.31) * _envelope(second, 0.008, 40.0)
				signal_value = clack + heavy + tail
			16:
				# Two muted low pulses signal the last wave's heavy arrival, without a shrill alarm.
				var roll := (sin(TAU * (53.0 * t - 7.0 * t * t)) * 0.32 + sin(TAU * (109.0 * t - 13.0 * t * t)) * 0.24 + sin(TAU * 169.0 * t) * 0.14) * _envelope(t, 0.045, 3.9)
				var boot_time := t - 0.24
				var boot := (sin(TAU * 76.0 * boot_time) * 0.32 + sin(TAU * 156.0 * boot_time) * 0.15 + warm_noise * 0.35) * _envelope(boot_time, 0.018, 9.2)
				signal_value = roll + boot
		var fade_out := minf(1.0, (duration - t) * 200.0)
		data.encode_s16(i * 2, roundi(clampf(signal_value * ramp * fade_out, -0.94, 0.94) * 32767.0))
	var effect := AudioStreamWAV.new()
	effect.format = AudioStreamWAV.FORMAT_16_BITS
	effect.mix_rate = RATE
	effect.data = data
	return effect


func _wrong_knock(t: float, frequency: float, decay: float) -> float:
	if t <= 0.0:
		return 0.0
	var phase := TAU * (frequency * t - 115.0 * t * t)
	# Two short upper harmonics carry the low tone on small tablet speakers.
	var tap := (sin(phase * 2.0) * 0.18 + sin(phase * 3.0) * 0.09) * exp(-t * 22.0)
	return (sin(phase) * 0.73 + tap) * _envelope(t, 0.005, decay)


func _level_fireworks(t: float, warm_noise: float, air_noise: float) -> float:
	var mix := 0.0
	# Keep the original rising chime underneath the first small shells.
	for note in LEVEL_CHORD.size():
		var since := t - 0.077 * note
		if since < 0.0:
			break
		if since > 0.55:
			continue
		var envelope := _envelope(since, 0.009, 7.5 if note == 3 else 10.0) * (1.0 - smoothstep(0.51, 0.55, since))
		var radian := TAU * float(LEVEL_CHORD[note]) * since
		mix += (sin(radian) * 0.24 + sin(radian * 2.0) * exp(-since * 16.0) * 0.065) * envelope
	for shell in FIREWORK_TIMES.size():
		var burst := t - float(FIREWORK_TIMES[shell])
		if burst < -0.11:
			break
		if burst >= 0.23:
			continue
		var weight: float = FIREWORK_WEIGHTS[shell]
		var pitch: float = FIREWORK_PITCHES[shell]
		if burst < 0.0:
			# A few larger shells whistle into their pop. Let the quieter shells
			# pass without one so the effect doesn't sound like a siren.
			if shell % 2 == 0:
				var fuse := burst + 0.10
				var sweep := 570.0 * fuse + (3100.0 + 240.0 * shell) * fuse * fuse
				var edge := smoothstep(0.0, 0.025, fuse) * (1.0 - smoothstep(0.085, 0.10, fuse))
				mix += (sin(TAU * sweep) * 0.12 + air_noise * 0.060) * edge * weight
			continue
		# Round, low-mid pressure pop and a separate short noise puff. Avoid
		# the long bass ringing and hard leading crack of game combat sounds.
		var thump := sin(TAU * (pitch * burst - 420.0 * burst * burst)) * 0.55
		thump += sin(TAU * pitch * 1.72 * burst) * 0.15
		var puff := warm_noise * 0.65 + air_noise * 0.27
		mix += (thump * _envelope(burst, 0.003, 44.0) + puff * _envelope(burst, 0.0015, 41.0)) * weight
		for spark in EMBER_STEPS.size():
			var delay := float(EMBER_STEPS[spark]) + float((spark * 11 + shell * 7) % 8) * 0.0012
			var age := burst - delay
			if age < 0.0 or age > 0.023:
				continue
			var grain := warm_noise * 0.28 + air_noise * 0.66
			var fizz := sin(TAU * (1370.0 + shell * 71.0 + spark * 94.0) * age) * 0.14
			mix += (grain + fizz) * _envelope(age, 0.0012, 182.0) * weight * (0.25 - spark * 0.021)
	# Preserve headroom even when a chime, shell attack and sparks overlap.
	return 0.89 * tanh(mix * 1.24)


func _envelope(t: float, attack: float, decay: float) -> float:
	if t <= 0.0:
		return 0.0
	return minf(1.0, t / attack) * exp(-t * decay)


func _resonance(t: float, frequency: float, pitch: float) -> float:
	return sin(TAU * frequency * pitch * t)
