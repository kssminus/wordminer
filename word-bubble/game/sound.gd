extends Node
## Pronunciation is independent of both optional sound settings.

const MUSIC_DB := -16.0
const VOLUMES := {
	"bounce": -20, "pop": -7, "big": -6, "wrong": -9, "fill": -14, "complete": -10,
	"score": -13, "warning": -11, "click": -14, "win": -8, "lose": -10,
}
const MIN_INTERVAL_MS := {"bounce": 155, "warning": 640, "wrong": 105}

var _sfx_enabled := true
var _music_enabled := true
var _effects: Dictionary[String, AudioStreamPlayer] = {}
var _last_play: Dictionary[String, int] = {}
var _music := AudioStreamPlayer.new()
var _voice := AudioStreamPlayer.new()


func _ready() -> void:
	add_child(_voice)
	_voice.finished.connect(_restore_mix)
	for key in VOLUMES:
		var player := AudioStreamPlayer.new()
		player.stream = load("res://assets/sound/%s.wav" % key)
		player.volume_db = VOLUMES[key]
		add_child(player)
		_effects[key] = player
	var track := load("res://assets/sound/meadow.ogg") as AudioStreamOggVorbis
	track.loop = true
	_music.stream = track
	_music.volume_db = MUSIC_DB
	add_child(_music)
	configure(_sfx_enabled, _music_enabled)


func configure(sfx: bool, music: bool) -> void:
	_sfx_enabled = sfx
	_music_enabled = music
	if not is_node_ready():
		return
	if not sfx:
		for effect in _effects.values():
			effect.stop()
	if music and not _music.playing:
		_music.play()
	elif not music:
		_music.stop()


func play(key: String) -> void:
	if not _sfx_enabled or not _effects.has(key):
		return
	var now := Time.get_ticks_msec()
	if now - _last_play.get(key, -1000) < MIN_INTERVAL_MS.get(key, 45):
		return
	_last_play[key] = now
	var player := _effects[key]
	if key in ["bounce", "pop", "big"]:
		player.pitch_scale = randf_range(.94, 1.07)
	player.volume_db = VOLUMES[key] - (10 if _voice.playing else 0)
	player.play()


func speak(path: String) -> void:
	stop_voice()
	if not ResourceLoader.exists(path, "AudioStream"):
		push_warning("Missing pronunciation: %s" % path)
		return
	_music.volume_db = MUSIC_DB - 12
	for effect in _effects.values():
		effect.stop()
	_voice.stream = load(path)
	_voice.play()


func stop_voice() -> void:
	_voice.stop()
	_restore_mix()


func _restore_mix() -> void:
	_music.volume_db = MUSIC_DB


func is_speaking() -> bool:
	return _voice.playing
