extends RefCounted
## English spelling groups and Japanese beats share the same study cursor.
const Edition = preload("res://game/edition.gd")
const INK := Color("364679")
const BLUE := Color("427cec")
const TEAL := Color("08766f")
const SOFT := Color("65769f")
const WHITE := Color.WHITE


static func _tip(h, text: String) -> void:
	var lines: Array[String] = []
	var line := ""
	for chunk in text.split(" "):
		var candidate := chunk if line.is_empty() else line + " " + chunk
		if h.game.font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x > 278:
			lines.append(line)
			line = chunk
		else:
			line = candidate
	lines.append(line)
	for i in lines.size():
		h.label(lines[i],Vector2(222,381+(i-(lines.size()-1)*.5)*35),23,INK,1,279)


static func intro(h, study, id: String) -> void:
	h.pill(Rect2(56,246,332,293),WHITE,36,7,Color("ddf6f1"),4)
	h.pill(Rect2(143,269,158,46),Color("dcf9ed"),23)
	if Edition.japanese:
		h.label(study.lesson.reading(id),Vector2(222,291),24,TEAL,1,152)
	else:
		h.label("파닉스",Vector2(222,291),23,TEAL)
	_tip(h,study.lesson.reading_tip(id))
	h.button("phonics","읽는 법 보기",Vector2(222,480),244,true,61)
	h.button("slow","천천히 듣기",Vector2(964,605),215,false,56)


static func _sample(h, sample: Dictionary) -> void:
	if sample.example.is_empty():
		h.label("묵음이에요. 이 글자를 쉬고 단어를 들어 보세요.",Vector2(640,511),24,TEAL)
		return
	var caption := "같은 소리 듣기"
	if Edition.japanese:
		caption = "단어로 듣기" if sample.audio.begins_with("res://content/slow/") else "한 박자 듣기"
	h.label(caption,Vector2(491,510),23,SOFT)
	var button := Rect2(610,474,322,77)
	h.buttons.example = button
	h.pill(button,WHITE,32,4,Color("d7e8ff"),3)
	h.speaker(Vector2(652,512),.78,BLUE)
	# Keep the sample intact and mark the spelling that carries this sound.
	var font: Font = h.game.font
	var example: String = sample.example
	var size := 34
	var width := font.get_string_size(example,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var x := 786 - width*.5
	var start := font.get_string_size(example.left(sample.start),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var finish := font.get_string_size(example.left(sample.start+sample.length),HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	h.pill(Rect2(x+start-2,489,finish-start+4,45),Color("b6f2e0"),8)
	h.label(example,Vector2(786,509),size,INK)


static func draw(h, study) -> void:
	var id: String = study.phonics_id
	var lesson = study.lesson
	var reading: String = lesson.reading(id)
	var pieces := reading.replace(" ","·").split("·")
	var boundary := reading.get_slice(" ",0).count("·") + 1
	var gap := 30.0 if reading.contains(" ") else 0.0
	h.pill(Rect2(118,126,1044,488),WHITE,43,8,Color("e3f8ff"),5)
	h.draw_texture_rect(study.pictures[id],Rect2(175,145,116,116),false)
	var center := 575 if Edition.japanese else 640
	h.label(lesson.word(id),Vector2(center,184),49,INK,2,470 if Edition.japanese else 600)
	var caption: String = lesson.ko(id)
	if Edition.japanese:
		h.button("kana","가나 연습",Vector2(1060,60),216,false,57)
		if lesson.spelling(id) != lesson.word(id):
			caption = lesson.spelling(id) + "   ·   " + caption
	h.label(caption,Vector2(center,235),25,SOFT,1,470)
	h.label("왼쪽부터 글자 묶음을 눌러 보세요",Vector2(964,205),19,TEAL,1,295)
	var stride := minf(140,(932.0-gap)/pieces.size())
	for i in pieces.size():
		var p := Vector2(640+(i-(pieces.size()-1)*.5)*stride,312)
		p.x += gap * (-.5 if i < boundary else .5)
		var rect := Rect2(p-Vector2(stride*.5-6,38),Vector2(stride-12,76))
		h.buttons["piece_%d"%i] = rect
		var chosen: bool = i == study.part
		h.pill(rect,BLUE if chosen else Color("eaf3ff"),22,4)
		h.label(pieces[i],p-Vector2(0,3),37,WHITE if chosen else INK,1,stride-26)
	var sample: Dictionary = lesson.sound_for(id,study.part)
	h.pill(Rect2(166,383,948,202),Color("f0fbfa"),32)
	h.label(sample.guide,Vector2(640,432),28,INK,1,875)
	_sample(h,sample)
	h.button("slow","천천히 듣기",Vector2(328,701),255,false,69)
	h.button("replay","이어 듣기",Vector2(637,701),255,false,69)
	h.button("close_phonics","돌아가기",Vector2(946,701),255,true,69)
