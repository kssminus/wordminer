extends RefCounted
## The baked row-major sheets are shared by desktop and Android. Cycles are driven
## by world-space distance so a trapped enemy slows its feet with its movement.
const GRID := 6
const FRAME_COUNT := GRID * GRID
const SOLE_Y := 278.0 / 288.0
const GAITS_PATH := "res://content/roster_gaits.json"

static var _profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GAITS_PATH))


static func supports(kind: String) -> bool:
	return _profiles.has(kind)


static func stride_fraction(kind: String) -> float:
	return float(_profiles[kind]["stride"])


static func load_frames(kind: String) -> Array[AtlasTexture]:
	var frames: Array[AtlasTexture] = []
	if not supports(kind):
		return frames
	var path := "res://assets/arena/roster_walk/%s.png" % kind
	var sheet := ResourceLoader.load(path, "Texture2D") as Texture2D
	if sheet == null or sheet.get_width() % GRID != 0 or sheet.get_height() % GRID != 0:
		push_error("Invalid roster walk sheet for %s" % kind)
		return frames
	var cell_size := sheet.get_size() / float(GRID)
	for index in FRAME_COUNT:
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		var cell := Vector2(index % GRID, floori(float(index) / GRID))
		frame.region = Rect2(cell * cell_size, cell_size)
		frame.filter_clip = true
		frames.append(frame)
	return frames
