extends SceneTree
## Check the same Texture2D path and subregions that Android samples, including
## the final frame at the bottom-right corner. Detailed pixel QA runs at bake time.
const Motion = preload("res://game/roster_motion.gd")
const KINDS := ["courier", "herbalist", "smith", "ferryman", "pilgrim", "banshee", "matriarch", "warden", "staglord"]

var checked := 0
var failures := 0


func _initialize() -> void:
	_expect(not Motion.supports("walker"), "legacy walker keeps its own renderer")
	for kind: String in KINDS:
		_expect(Motion.supports(kind), kind + " exposes its gait")
		var stride := Motion.stride_fraction(kind)
		_expect(stride > 0.0 and stride < 1.0, kind + " stride is in sprite widths")
		var frames := Motion.load_frames(kind)
		_expect(frames.size() == 36, kind + " has a complete walk cycle")
		if frames.size() != 36:
			continue
		var atlas := frames.front().atlas as Texture2D
		var size := atlas.get_size() / 6.0
		for i in frames.size():
			var frame := frames[i]
			var expected := Rect2(Vector2(i % 6, floori(float(i) / 6.0)) * size, size)
			_expect(frame.atlas == atlas and frame.region == expected and frame.filter_clip,
				"%s frame %d shares its atlas and clips to the correct cell" % [kind, i])
	print("roster atlases: %d/%d checks passed" % [checked - failures, checked])
	quit(1 if failures else 0)


func _expect(ok: bool, detail: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		push_error(detail)
