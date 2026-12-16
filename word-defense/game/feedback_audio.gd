extends Node
## Offline battle sounds and celebration music.

const RATE := 22050
const KEYS := ["ui", "charge", "bow", "sling", "crossbow", "soft_hit",
	"metal_hit", "coin", "barricade_break", "wrong", "level_up",
	"flesh_hit", "sling_hit", "crossbow_hit", "boss_spawn", "wood_hit", "purchase", "upgrade",
	"barricade_hit", "breach", "barricade_repair", "menu_click", "wave_clear", "stage_clear", "game_over", "retro_click",
	"boss_defeat"]
const LEVELS := [-13.0, -15.0, -13.0, -15.0, -12.5, -16.0, -16.0, -20.0, -13.0, -9.5, -10.0,
	-13.5, -14.0, -11.5, -13.0, -14.0, -12.0, -13.5, -15.0, -13.0, -15.0, -18.0, -15.0, -13.0, -13.0, -16.0,
	-8.0]
const CELEBRATIONS := ["level_up", "wave_clear", "stage_clear"]
const VOICE_DUCK_DB := 11.0
const WRONG_VOICE_DUCK_DB := 3.5
const WRONG_SECOND_BEAT := 0.095
const THROTTLE := {"coin": 70, "soft_hit": 45, "metal_hit": 45, "level_up": 420,
	"flesh_hit": 40, "boss_spawn": 1200, "wood_hit": 40, "barricade_hit": 45}
const ALTERNATING_MATERIALS := ["flesh_hit"]
# See assets/sfx/LICENSES.md and the game's Options → Audio Credits.
const CLIPS := {
	"retro_click": preload("res://assets/sfx/retro-click.wav"),
	"coin": preload("res://assets/sfx/coin-pickup.wav"),
	"game_over": preload("res://assets/sfx/game-over.wav"),
	"menu_click": preload("res://assets/sfx/menu-click.wav"),
	"ui": preload("res://assets/sfx/correct-answer.wav"),
	"wave_clear": preload("res://assets/sfx/wave-clear.wav"),
	"stage_clear": preload("res://assets/sfx/stage-victory.wav"),
	"boss_spawn": preload("res://assets/sfx/boss-colossal-growl.wav"),
	"boss_defeat": preload("res://assets/sfx/boss-defeat.wav"),
	"barricade_break": preload("res://assets/sfx/barricade-break.wav"),
	"barricade_repair": preload("res://assets/sfx/barricade-repair.wav"),
	"barricade_hit": preload("res://assets/sfx/barricade-hit.wav"),
	"breach": preload("res://assets/sfx/gate-breach.wav"),
	"bow": preload("res://assets/sfx/bow-release.wav"),
	"sling": preload("res://assets/sfx/sling-release.wav"),
	"level_up": preload("res://assets/sfx/level-up-grand-finale.wav"),
	"crossbow": preload("res://assets/sfx/crossbow-release.wav"),
	"flesh_hit": preload("res://assets/sfx/arrow-impact.wav"),
	"flesh_hit_alt": preload("res://assets/sfx/arrow-impact-alt.wav"),
	"wood_hit": preload("res://assets/sfx/wood-shield-impact.wav"),
	"purchase": preload("res://assets/sfx/purchase-ka-ching.wav"),
	"upgrade": preload("res://assets/sfx/upgrade-metal-plate.wav"),
}

var enabled := true
var voice_active := false
var _players: Dictionary = {}
var _alternate_players: Dictionary = {}
var _next_variant: Dictionary = {}
var _last_start: Dictionary = {}
var _headless := false
var _celebration_duck_db := 0.0
var _celebration_fade: Tween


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
	if node_name in ["menu_click", "retro_click"]:
		player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.max_polyphony = 3
	player.volume_db = _mix_volume(index)
	if CLIPS.has(node_name):
		player.stream = CLIPS[node_name]
	else:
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
	if _celebration_fade and _celebration_fade.is_valid():
		_celebration_fade.kill()
		_set_celebration_duck(0.0)
	for player: AudioStreamPlayer in _players.values() + _alternate_players.values():
		player.stop()


func _mix_volume(index: int) -> float:
	var base_db: float = LEVELS[index]
	if KEYS[index] in CELEBRATIONS:
		base_db -= _celebration_duck_db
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


func _set_celebration_duck(amount: float) -> void:
	_celebration_duck_db = amount
	for key: String in CELEBRATIONS:
		_players[key].volume_db = _mix_volume(KEYS.find(key))


func _make_room_for_groan() -> void:
	# A kill can grant a level and end a wave in the same frame.
	if _celebration_fade:
		_celebration_fade.kill()
	_set_celebration_duck(8.0)
	_celebration_fade = create_tween()
	_celebration_fade.tween_interval(0.55)
	_celebration_fade.tween_method(_set_celebration_duck, 8.0, 0.0, 0.60)


func play(key: String) -> void:
	if _headless or not enabled or not _players.has(key):
		return
	var now := Time.get_ticks_msec()
	if _last_start.has(key) and now - int(_last_start[key]) < int(THROTTLE.get(key, 0)):
		return
	_last_start[key] = now
	if key == "boss_defeat":
		_make_room_for_groan()
	var player: AudioStreamPlayer = _players[key]
	if _alternate_players.has(key):
		var variant := int(_next_variant.get(key, 0))
		if variant == 1:
			player = _alternate_players[key]
		_next_variant[key] = 1 - variant
	player.play()


func _synthesize(index: int, variant: int = 0) -> AudioStreamWAV:
	# Only cues without a recorded clip need synthesis. Keep their durations
	# keyed by name so removing a clip never changes the remaining sounds.
	var lengths := {"charge": 0.145, "soft_hit": 0.13, "metal_hit": 0.23,
		"wrong": 0.245, "sling_hit": 0.119, "crossbow_hit": 0.207}
	var key: String = KEYS[index]
	var duration: float = lengths[key]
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
		match key:
			"charge":
				var step_freq := 340.0 if t < 0.061 else 510.0
				signal_value = (sin(TAU * step_freq * t) * 0.57 + noise * 0.14) * exp(-fmod(t, 0.061) * 45.0)
			"soft_hit":
				signal_value = sin(TAU * (120.0 * t - 250.0 * t * t)) * exp(-t * 24.0) * 0.57 + noise_lp * exp(-t * 24.0)
			"metal_hit":
				signal_value = (sin(TAU * 1277.0 * t) * 0.31 + sin(TAU * 2020.0 * t) * 0.14) * exp(-t * 18.0) + noise * exp(-t * 55.0) * 0.2
			"wrong":
				# An immediate descending double knock, unmistakable next to the
				# bright button sound and brief enough to leave the word audible.
				signal_value = _wrong_knock(t, 293.66, 36.0) + _wrong_knock(t - WRONG_SECOND_BEAT, 220.0, 23.0) * 1.04
				signal_value *= 1.0 - smoothstep(0.21, 0.245, t)
			"sling_hit":
				# A small stone has a harder onset and a much quieter surface bounce.
				var tick := (air_noise * 0.45 + _resonance(t, 1933.0, pitch) * 0.20) * _envelope(t, 0.0008, 195.0)
				var click := (_resonance(t, 887.0, pitch) * 0.42 + _resonance(t, 512.0, pitch) * 0.18 + warm_noise * 0.21) * _envelope(t, 0.0018, 79.0)
				var bounce_time := t - (0.042 if variant == 1 else 0.034)
				var bounce := (air_noise * 0.14 + _resonance(bounce_time, 1190.0, pitch) * 0.21 + _resonance(bounce_time, 725.0, pitch) * 0.08) * _envelope(bounce_time, 0.001, 109.0)
				signal_value = tick + click + bounce
			"crossbow_hit":
				# Heavier bolt: more chest in the first hit and a short material tail.
				var clack := (air_noise * 0.37 + _resonance(t, 1157.0, pitch) * 0.16) * _envelope(t, 0.001, 142.0)
				var heavy := (_resonance(t, 106.0, pitch) * 0.50 + _resonance(t, 199.0, pitch) * 0.24 + _resonance(t, 377.0, pitch) * 0.10 + warm_noise * 0.42) * _envelope(t, 0.005, 23.0)
				var second := t - 0.022
				var tail := (_resonance(second, 441.0, pitch) * 0.13 + warm_noise * 0.31) * _envelope(second, 0.008, 40.0)
				signal_value = clack + heavy + tail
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


func _envelope(t: float, attack: float, decay: float) -> float:
	if t <= 0.0:
		return 0.0
	return minf(1.0, t / attack) * exp(-t * decay)


func _resonance(t: float, frequency: float, pitch: float) -> float:
	return sin(TAU * frequency * pitch * t)
