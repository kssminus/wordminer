extends Node2D
## Hand-lettered strokes, in a 60 x 80 em box.
func _oval(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 37:
		pts.append(center + Vector2.from_angle(TAU * i / 36) * radius)
	return pts


func _stroke(pts: PackedVector2Array, color: Color, weight: float) -> void:
	if pts.size() < 10:
		for j in range(1,pts.size()):
			draw_line(pts[j-1],pts[j],color,weight,true)
			draw_circle(pts[j],weight/2,color,true,-1,true)
	else:
		draw_polyline(pts, color, weight, true)
	for p in [pts[0], pts[-1]]:
		draw_circle(p, weight / 2, color, true, -1, true)


func _letter(ch: String, c: Color, w: float) -> void:
	match ch:
		"W":
			_stroke([Vector2(0,6),Vector2(13,63),Vector2(19,63),Vector2(33,29),Vector2(47,63),Vector2(53,63),Vector2(66,6)], c, w)
		"o", "d", "b":
			_stroke(_oval(Vector2(21,43),Vector2(21,22)), c,w)
			if ch != "o":
				var x := 42 if ch == "d" else 0
				_stroke([Vector2(x,2),Vector2(x,64)],c,w)
		"r":
			_stroke([Vector2(0,22),Vector2(0,64)], c,w)
			_stroke([Vector2(0,44),Vector2(4,34),Vector2(11,26),Vector2(19,22),Vector2(26,21)],c,w)
		"B":
			_stroke([Vector2(0,6),Vector2(0,64)],c,w)
			for part in 2:
				var arc := PackedVector2Array([Vector2(0, 5 + 29 * part)])
				for i in 21:
					arc.append(Vector2(21 + part * 3, 19.5 + 29 * part) + Vector2.from_angle(PI * i / 20 - PI / 2) * Vector2(17 + part * 3,14.5))
				arc.append(Vector2(0,34 + 29 * part))
				_stroke(arc,c,w)
		"u":
			var pts := PackedVector2Array([Vector2(0,22)])
			for i in 21:
				pts.append(Vector2(19,45) + Vector2.from_angle(PI - PI * i / 20) * 19)
			pts.append(Vector2(38,22))
			_stroke(pts,c,w)
			_stroke([Vector2(38,42),Vector2(38,64)],c,w)
		"l":
			_stroke([Vector2(0,1),Vector2(0,63)], c,w)
		"e":
			_stroke([Vector2(0,42),Vector2(43,43)],c,w*.72)
			var pts := PackedVector2Array()
			for i in 30:
				pts.append(Vector2(20,43) + Vector2.from_angle(-TAU * i / 35.0) * Vector2(23,25))
			_stroke(pts, c,w * .72)


func _draw() -> void:
	var colors := ["ff8499","ffb132","26c9b2","659fff","ab87ff","ff809e","ffaf38","2bceb4","56bcff","aa88ff"]
	var xs := [0, 95, 164, 211, 306, 378, 446, 515, 585, 613]
	for layer in 5:
		for i in 10:
			var tint := Color(colors[i])
			var c: Color = [Color("547ca4",0.34),Color.WHITE,Color("51457f"),tint.darkened(.17),tint][layer]
			var offset: float = [9,3,3,4,0][layer]
			draw_set_transform(Vector2(xs[i], offset + cos(i * 2.7) * 3), [-.08,.04,-.04,.03,.04,-.05,.04,-.05,.05,.025][i])
			_letter("WordBubble"[i], c, [38,38,26,18,16][layer])
	draw_set_transform(Vector2.ZERO)
