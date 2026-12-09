extends RefCounted
## Foot landmarks in the six key poses. The smooth strips preserve them on even cells.
## Each profile stores stride in sprite widths, contact x, sole y, cell height and handoffs.
const PROFILES := {
	"walker": [0.55, [0.202, 0.295, 0.370, 0.254, 0.364, 0.688], [180, 181, 180, 181, 181, 181], 184, [0, 3, 6]],
	"runner": [1.04, [0.158, 0.362, 0.672, 0.175, 0.294, 0.825], [181, 181, 181, 181, 181, 180], 184, [0, 3, 6]],
	"armor": [0.64, [0.226, 0.288, 0.379, 0.203, 0.362, 0.661], [191, 191, 191, 191, 191, 190], 194, [0, 3, 6]],
	"shield": [0.78, [0.203, 0.320, 0.588, 0.209, 0.320, 0.621], [191, 191, 190, 191, 191, 191], 194, [0, 3, 6]],
	"boss": [0.36, [0.169, 0.193, 0.296, 0.177, 0.206, 0.300], [259, 258, 258, 259, 258, 258], 262, [0, 3, 6]],
	"dog": [0.52, [0.055, 0.210, 0.567, 0.059, 0.231, 0.693], [101, 101, 100, 100, 100, 100], 104, [0, 2, 3, 5, 6]],
	"bear": [0.55, [0.093, 0.320, 0.271, 0.430, 0.186, 0.354], [180, 180, 180, 180, 180, 180], 184, [0, 2, 4, 6]],
}


static func stride_fraction(kind: String) -> float:
	return float(PROFILES.get(kind, PROFILES["walker"])[0])


static func frame_index(cycles: float, count: int) -> int:
	return mini(count - 1, floori(fposmod(cycles, 1.0) * count)) if count > 1 else 0


static func sample(kind: String, cycles: float, count: int) -> Vector3:
	var frame := frame_index(cycles, count)
	if count != 12:
		return Vector3(frame, 1.0, 0.0)
	var profile: Array = PROFILES.get(kind, PROFILES["walker"])
	var stride := float(profile[0])
	var contacts: Array = profile[1]
	var soles: Array = profile[2]
	var handoffs: Array = profile[4]
	var key := frame >> 1
	var next_key := (key + 1) % 6
	var between := (frame & 1) * 0.5
	var ground := (lerpf(float(soles[key]), float(soles[next_key]), between) + 0.5) / float(profile[3])
	var begin := 0
	var end := 6
	for boundary in handoffs:
		if int(boundary) > key:
			end = int(boundary)
			break
		begin = int(boundary)
	# Leave the outgoing foot free on the blend into the other stance. Its next
	# landmark belongs to a different limb and cannot be interpolated as one.
	if between > 0.0 and key + 1 == end:
		return Vector3(frame, ground, 0.0)
	var phase := fposmod(cycles, 1.0) * 6.0
	var pin := smoothstep(0.0, 0.55, phase - begin) * smoothstep(0.5, 1.0, end - phase)
	var marker := lerpf(float(contacts[key]), float(contacts[next_key]), between)
	var bias := (float(contacts[end - 1]) - float(contacts[begin]) - stride * (end - begin - 1) / 6.0) * 0.5
	# Lane movement is to the left. Move the planted foot right in the sprite by
	# the same distance, then release it before the next foot touches down.
	var target := float(contacts[begin]) + bias + stride * (phase - begin) / 6.0
	return Vector3(frame, ground, clampf(target - marker, -0.14, 0.14) * pin)
