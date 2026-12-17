extends RefCounted
## Paint with the HUD's controls so touch targets and visuals stay together.
const Phonics = preload("res://game/phonics_view.gd")
const Edition = preload("res://game/edition.gd")
const INK := Color("364679")
const BLUE := Color("427cec")
const TEAL := Color("097e75")
const SOFT := Color("607299")
const WHITE := Color.WHITE
const TINTS := [Color("55dacc"), Color("62c0ff"), Color("ffca51"), Color("ff9282"), Color("b497f8")]
var h
var s
var bubbles: Array[GradientTexture2D] = []


func _init() -> void:
	for tint in TINTS:
		var texture := GradientTexture2D.new()
		texture.width = 480
		texture.height = 480
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(.5,.5)
		texture.fill_to = Vector2(1,.5)
		texture.gradient = Gradient.new()
		texture.gradient.offsets = PackedFloat32Array([0, .67, .86, .915, .94, .985, 1])
		texture.gradient.colors = PackedColorArray([tint.lightened(.93), tint.lightened(.73),
			tint.lightened(.42), tint.lightened(.67), tint, tint.darkened(.13), Color(tint,0)])
		bubbles.append(texture)


func draw(hud, study) -> void:
	h = hud
	s = study
	h.icon("back", Vector2(68,60))
	h.pill(Rect2(121,31,300,58), Color("ffffff", .95), 30, 4)
	h.pill(Rect2(128,38,65,44), BLUE, 22)
	if s.collection:
		h.label("복습",Vector2(160,59),20,WHITE)
		h.label("%d / %d개 완료" % [s.reviewed_count,s.lesson.stage*5],Vector2(305,58),22)
	else:
		h.label("%02d" % s.lesson.stage, Vector2(160,59), 22, WHITE)
		h.label(s.lesson.title, Vector2(305,58), 24, INK, 1, 202)
	match s.page:
		"meet": _meet()
		"phonics":
			_heading("일본어 읽는 법" if Edition.japanese else "파닉스 읽는 법")
			Phonics.draw(h,s)
		"overview": _overview()
		"practice": _practice()
		"choice", "ready": _options()


func _heading(title: String, counter: String = "") -> void:
	h._text(h, title, Vector2(640,58), 36, INK, 9)
	if not counter.is_empty():
		h.pill(Rect2(1031,33,188,54), WHITE, 27, 4)
		h.label(counter, Vector2(1125,58), 22, BLUE)


func _art(id: String, p: Vector2, size: float) -> void:
	h.draw_texture_rect(s.pictures[id], Rect2(p - Vector2.ONE * size/2,Vector2.ONE * size), false)


func _bubble(p: Vector2, r: float, tint: int) -> void:
	h.draw_circle(p + Vector2.DOWN * r * .064, r * .985, Color("4463a1",.15), true,-1,true)
	h.draw_texture_rect(bubbles[tint%5], Rect2(p - Vector2.ONE*r,Vector2.ONE*r*2), false)
	h.draw_arc(p,r*.95,0,TAU,100,Color("ffffff",.91),maxf(2,r*.021),true)
	h.draw_arc(p,r*.79,-2.54,-2.02,28,WHITE,r*.064,true)
	for a in [-2.54,-2.02]:
		h.draw_circle(p+Vector2.from_angle(a)*r*.79, r*.032,WHITE,true,-1,true)
	h.draw_circle(p+Vector2(-.755,-.29)*r,r*.051,WHITE,true,-1,true)
	h.draw_arc(p,r*.83,.57,1.11,18,Color("ffffff",.66),r*.036,true)


func _meet() -> void:
	var i: int = s.index
	var id: String = s.fresh[i]
	var count: int = s.fresh.size()
	_heading("오늘의 단어", "새 단어   %d / %d" % [i+1,count])
	var target := Vector2.ZERO
	for j in count:
		var point := Vector2(640 + (j-(count-1)*.5)*64,133)
		if j == i:
			target = point
		h.draw_circle(point,26,WHITE,true,-1,true)
		if j < i:
			_art(s.fresh[j],point,44)
		else:
			h.draw_circle(point,12 if j == i else 7,BLUE if j == i else Color("c9ddf9"),true,-1,true)
	var entrance := clampf(s.elapsed/.48,0,1)
	var out := smoothstep(0,1,s.leaving/s.LEAVING) if s.leaving > 0 else 1.0
	var bounce := sin(entrance * PI * 2) * (1-entrance)
	var p := Vector2(640,391+sin(h.time*2)*4-24*bounce+45*pow(1-entrance,3)).lerp(target,1-out)
	var zoom := (1.0-.25*pow(1-entrance,3)+bounce*.12) * (.1+.9*out)
	var wobble: float = .048*sin(s.pulse*21)*s.pulse/.45
	h.draw_set_transform(p,0,Vector2(1-wobble,1+wobble)*zoom)
	_bubble(Vector2.ZERO,216,i)
	_art(id,Vector2(0,-92),175)
	h.label(s.lesson.word(id),Vector2(0,30),59,INK,2,366)
	var subtitle: String = s.lesson.reading(id)
	if Edition.japanese and s.lesson.spelling(id) != s.lesson.word(id):
		subtitle = s.lesson.spelling(id)
	h.label(subtitle,Vector2(0,92),32,BLUE,0,320)
	h.label(s.lesson.ko(id),Vector2(0,146),35,INK,1,224)
	h.draw_set_transform(Vector2.ZERO)
	if Edition.has_reading_help:
		Phonics.intro(h,s,id)
	if Edition.japanese:
		h.button("kana","あ ア   가나 연습",Vector2(222,588),261,false,59)
	h.buttons.repeat = Rect2(440,195,400,400)
	h.star(Vector2(863,231),17,WHITE,4)
	h.star(Vector2(885,257),9,WHITE,4)
	h.star(Vector2(426,541),17,h.GOLD,4)
	h.game.world.draw_bunny(h,Vector2(964,438),133,0,h.time)
	h.pill(Rect2(857,498,214,58),WHITE,29,5)
	h.speaker(Vector2(897,527),1+s.pulse*.4,BLUE)
	h.label("다시 듣기",Vector2(991,525),23,BLUE)
	h.buttons.replay = Rect2(850,490,230,75)
	if i:
		h.button("previous","이전",Vector2(211,698),202,false,72)
	h.button("forward","한눈에 보기" if i+1==count else "다음  ▶",Vector2(1064,698),240)
	h.pill(Rect2(452,670,376,56),Color("ffffff",.92),28,3)
	h.label("방울을 눌러 발음을 들어 봐요",Vector2(640,697),22,SOFT)


func _overview() -> void:
	var count: int = s.words.size()
	var cols := ceili(count*.5) if count>5 else count
	var rows := 2 if count>5 else 1
	var title := "배운 단어 복습" if s.origin == "win" and s.reviewing else "오늘 만난 단어"
	if s.collection:
		_heading("모아 복습", "한 번에 5개")
	else:
		_heading(title,"새 단어 %d · 복습 %d" % [s.fresh.size(),count-s.fresh.size()])
	for i in count:
		var id: String = s.words[i]
		var fresh: bool = i < s.fresh.size()
		var row := i / cols
		var n := mini(cols,count - row*cols)
		var width := minf(298,1160.0/cols)
		var p := Vector2(640 + (i%cols-(n-1)*.5)*width,374 if rows==1 else 241+row*265)
		var playing: bool = s.speaking == id and h.game.sound.is_speaking()
		var size := Vector2(width-14,348 if rows==1 else 247)
		var rect := Rect2(p-size*.5,size)
		var reading_y := 93 if rows==1 else 64
		if Edition.has_reading_help:
			# Give the reading its own tap target before the surrounding audio card.
			h.buttons["phonics_"+id] = Rect2(p+Vector2(-size.x*.5,reading_y-17),Vector2(size.x,34))
		h.buttons["hear_"+id] = rect
		h.pill(rect,Color("f2faff") if playing else WHITE,29,6,BLUE if playing else Color("e6f1ff"),4)
		var badge := rect.position + Vector2(56,31)
		h.pill(Rect2(badge-Vector2(41,17),Vector2(82,34)),Color("def9ee") if fresh else Color("f0ebff"),17)
		var again: bool = s.collection and h.game.record.missed.has(id)
		var kind := "다시 도전" if again else ("새 단어" if fresh else "복습")
		h.label(kind,badge-Vector2(0,1),16,TEAL if fresh else Color("7961bf"))
		h.speaker(Vector2(rect.end.x-33,badge.y),.89 if playing else .73,BLUE)
		var lift := sin(s.pulse*14)*6 if playing else 0.0
		_art(id,p+Vector2(0,(-59 if rows==1 else -35)-lift),160 if rows==1 else 98)
		var text_width := size.x - 20
		h.label(s.lesson.word(id),p+Vector2(0,48 if rows==1 else 30),41 if rows==1 else 33,INK,1,text_width)
		if Edition.has_reading_help:
			h.pill(Rect2(p+Vector2(-text_width*.5,reading_y-15),Vector2(text_width,32)),Color("e1f6ff"),16)
		var subtitle: String = s.lesson.reading(id)
		if Edition.japanese and s.lesson.spelling(id) != s.lesson.word(id):
			subtitle = s.lesson.spelling(id)
		h.label(subtitle,p+Vector2(0,reading_y),26 if rows==1 else 22,BLUE,0,text_width-10)
		h.label(s.lesson.ko(id),p+Vector2(0,137 if rows==1 else 96),26 if rows==1 else 22,SOFT,1,text_width)
	if Edition.has_reading_help:
		h.pill(Rect2(830,36,190,48),WHITE,24)
		h.label("파란 글자 → 읽는 법",Vector2(925,59),17,BLUE)
	if s.collection:
		h.pill(Rect2(339,568,602,55),WHITE,28,3)
		h.label("틀린 단어부터 다섯 개씩 다시 연습해요",Vector2(640,594),23,SOFT)
		h.button("train","복습 시작",Vector2(640,706),292)
		return
	var simple: bool = count == s.fresh.size()
	h.button("introduce","새 단어 다시 보기",Vector2(232 if simple else 195,706),280,false,66)
	if count == s.fresh.size():
		h.pill(Rect2(410,566,460,56),WHITE,28,3)
		h.label("카드를 누르면 발음을 들을 수 있어요",Vector2(640,593),21,SOFT)
	else:
		h.buttons.scope = Rect2(370,669,230,74)
		h.pill(Rect2(375,677,220,58),WHITE,27,4)
		h.pill(Rect2(392,691,30,30),BLUE if s.include_review else WHITE,9,0,BLUE,3)
		if s.include_review:
			h.draw_polyline([Vector2(399,705),Vector2(405,713),Vector2(416,699)],WHITE,4,true)
		h.label("복습 단어 포함",Vector2(505,704),19)
	var length: int = count if s.include_review else s.fresh.size()
	h.button("train","%d개 연습하기" % length,Vector2(640 if simple else 754,706),248)
	if s.reviewing:
		h.button("finish_review","복습 마치기",Vector2(1065,706),265,false,66)
	else:
		h.button("begin","바로 게임 시작",Vector2(1065,706),265,false,66)


func _practice() -> void:
	_heading("가볍게 연습해요", "연습   %d / %d" % [s.index+1,s.questions.size()])
	var answer: String = s.questions[s.index]
	h.pill(Rect2(411,124,458,207),WHITE,46,7)
	_art(answer,Vector2(538,226),186)
	h.label(s.lesson.ko(answer),Vector2(747,219),45,INK,2,214)
	var hit: bool = s.correct()
	for i in 3:
		var id: String = s.choices[i]
		var p := Vector2(320+i*320,499 + 5*sin(h.time*2 + i))
		var t: float = s.response_time
		var chosen: bool = id == s.selected
		if chosen and hit and t > .1:
			var u := clampf((t-.1)/.46,0,1)
			if u < .95:
				for j in 14:
					var at := p + Vector2.from_angle(TAU*j/14)*(43+111*sqrt(u))
					h.star(at,13*(1-u),TINTS[j%5],4)
			h._text(h,s.lesson.word(id),p+Vector2.UP*40*u,52,TEAL,8,WHITE,228)
			continue
		if chosen and not hit:
			p.x += sin(t*69)*12*maxf(0,1-t/.32)
		_bubble(p,115 + (t*105 if chosen and hit else 0),i+s.index)
		h.label(s.lesson.word(id),p,50,INK,2,188)
		if not hit:
			h.buttons["pick_"+id] = Rect2(p-Vector2.ONE*115,Vector2.ONE*230)
	var text := "그림과 뜻에 맞는 방울을 찾아요!"
	if hit:
		text = "맞았어요!  " + s.lesson.reading(answer)
	elif s.selected != "":
		text = "%s · %s   다시 찾아봐요!" % [s.lesson.word(s.selected),s.lesson.ko(s.selected)]
	h.game.world.draw_bunny(h,Vector2(273,687),112,3 if hit else 0,h.time)
	h.pill(Rect2(343,659,550,74),WHITE,37,5)
	h.label(text,Vector2(618,694),25,TEAL if hit else INK,1,510)
	if not hit:
		h.button("finish_review" if s.reviewing else "begin","복습 마치기" if s.reviewing else "연습 건너뛰기",Vector2(1070,696),240,false,65)


func _options() -> void:
	var ready: bool = s.page == "ready"
	h.pill(Rect2(339,206,602,493),Color("f7fbff"),44,8,WHITE,6)
	h.game.world.draw_bunny(h,Vector2(640,163),174,3 if ready else 0,h.time)
	h.label("연습을 마쳤어요!" if ready else s.lesson.title,Vector2(640,301),40,INK,2)
	if s.collection:
		var done: bool = s.reviewed_count == s.lesson.stage*5
		var message := "배운 단어를 모두 복습했어요!" if done else "이번 다섯 단어를 다 맞혔어요"
		h.label(message,Vector2(640,371),24,SOFT)
		h.button("another","한 바퀴 더" if done else "다음 5개 복습",Vector2(640,470),350)
		h.button("finish_review","처음 화면",Vector2(640,567),350,false,64)
		return
	var text := "단어 %d개를 모두 맞혔어요" % s.questions.size() if ready else "단어를 다시 살펴볼까요?"
	h.label(text,Vector2(640,367),24,SOFT)
	h.button("finish_review" if s.reviewing else "begin","복습 마치기" if s.reviewing else "게임 시작",Vector2(640,461),350)
	h.button("review","단어 한눈에 보기",Vector2(640,551),350,false,64)
	h.button("train" if ready else "introduce","다시 연습하기" if ready else "새 단어 다시 보기",Vector2(640,631),350,false,64)
