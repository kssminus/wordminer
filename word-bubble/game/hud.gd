extends Node2D

const Edition = preload("res://game/edition.gd")
const Logo = preload("res://game/logo.gd")
const ShopView = preload("res://game/shop_view.gd")
const LicenseView = preload("res://game/license_view.gd")
const INK := Color("364679")
const SOFT := Color("65769f")
const BLUE := Color("427cec")
const MINT := Color("0db6a0")
const PINK := Color("ff7396")
const GOLD := Color("ffc642")
const WHITE := Color.WHITE
const SCORE := Vector2(623,54)
const TANK := Rect2(32,108,850,652)
const TARGET_WIDTH := 114.0
const TONES := [Color("0aaf9b"), Color("448ce2"), Color("eb9517"), Color("f37967"), Color("9268e0")]
var game
var time := 0.0
var buttons := {}
var logo := Logo.new()
var panel := Node2D.new()
var clips := []
var decor := []
var study_view := preload("res://game/study_view.gd").new()
var drawn_screen := ""
var drawn_page := ""
var boxes := {}
var licenses: LicenseView


func show_licenses(open: bool) -> void:
	if open and licenses == null:
		licenses = LicenseView.new()
		add_child(licenses)
	elif not open and licenses != null:
		licenses.hide()
		licenses.queue_free()
		licenses = null


func _ready() -> void:
	add_child(panel)
	panel.z_index = -1
	game.world.z_index = -2
	panel.draw.connect(_tank)
	add_child(logo)
	logo.scale = Vector2.ONE * 1.32
	for i in 5:
		var clip := Control.new()
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.clip_contents = true
		clip.visible = false
		var ink := Node2D.new()
		ink.draw.connect(_ink.bind(i, ink))
		clip.add_child(ink)
		add_child(clip)
		clips.append(clip)
	for spec in [[117,427,73,0,"みず" if Edition.japanese else ("water" if Edition.english else "水")],[303,552,53,2,"차"],[207,177,29,4,""],
			[1062,160,54,3,"おちゃ" if Edition.japanese else ("tea" if Edition.english else "茶")],[1152,471,80,4,"우유"],[952,609,40,1,""],[91,585,23,3,""]]:
		var b = game.field.Bubble.new()
		b.setup("", spec[4], spec[3], game.font, spec[2])
		b.freeze = true
		b.collision_layer = 0
		b.collision_mask = 0
		b.set_meta("at", Vector2(spec[0],spec[1]))
		add_child(b)
		decor.append(b)
	_process(0)


func _process(dt: float) -> void:
	time += dt
	var home: bool = game.screen == "home"
	logo.visible = home
	logo.position = Vector2(208,259 + sin(time * 2) * 4)
	for i in decor.size():
		var b = decor[i]
		b.visible = home
		if home:
			b.position = b.get_meta("at") + Vector2(sin(time + i * 3) * 8, cos(time * 1.5 + i * 2) * 13)
	panel.visible = game.screen == "play" or game.screen in game.PAUSED
	queue_redraw()


func action_at(at: Vector2) -> String:
	if game.screen == "study" and drawn_page != game.study.page:
		return ""
	if drawn_screen == game.screen:
		for action in buttons:
			if action.begins_with("pick_") and at.distance_to(buttons[action].get_center()) > 115:
				continue
			if buttons[action].has_point(at):
				return action
	return ""


func _box(canvas: CanvasItem, rect: Rect2, col: Color, r: int, border := Color.TRANSPARENT, width := 0) -> void:
	var key := [col, r, border, width]
	if not boxes.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = col
		style.set_corner_radius_all(r)
		style.border_color = border
		style.set_border_width_all(width)
		boxes[key] = style
	canvas.draw_style_box(boxes[key], rect)


func pill(rect: Rect2, col: Color, r := 24, shadow := 0, border := Color.TRANSPARENT, width := 0) -> void:
	if shadow:
		_box(self, Rect2(rect.position + Vector2(0,shadow),rect.size),Color("426793",.19),r)
	_box(self,rect,col,r,border,width)


func _tank() -> void:
	_box(panel,Rect2(32,116,850,652),Color("4880a0",.24),38)
	_box(panel,TANK,Color("f3fcff",.61),38,Color("ffffff",.97),7)
	_box(panel,TANK.grow(-8),Color.TRANSPARENT,31,Color("8ad8ec",.8),2)
	panel.draw_dashed_line(Vector2(55,226),Vector2(858,226),Color("ef8698",.68),3,12)
	for x in [50,864]:
		panel.draw_circle(Vector2(x,226),6,Color("ff8594"),true,-1,true)


func _fit_size(text: String, size: int, width: float) -> int:
	# Use the shaped glyphs, including fallback fonts used by phonetic symbols.
	var font: Font = game.font
	var measured := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if measured > width:
		size = maxi(1, floori(size * width / measured))
		# Hinting can round individual advances up at the new size.
		while size > 1 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > width:
			size -= 1
	return size


func _text(canvas: CanvasItem, text: String, pos: Vector2, size: int, color: Color, stroke := 0, line := WHITE, width := 0.0) -> void:
	var font: Font = game.font
	if width > 0:
		size = _fit_size(text, size, width - 2 * stroke)
	var p := pos - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,-1,size) * 0.5
	p.y += font.get_ascent(size)
	if stroke > 0:
		canvas.draw_string_outline(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,stroke,line)
	canvas.draw_string(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)


func label(text: String, pos: Vector2, size: int, color := INK, bold := 1, width := 0.0) -> void:
	_text(self,text,pos,size,color,bold,color,width)


func star(p: Vector2, r: float, col: Color, count := 5) -> void:
	var pts := PackedVector2Array()
	for i in count * 2:
		pts.append(p + Vector2.UP.rotated(i * PI / count) * r * (1 if i % 2 == 0 else .53))
	draw_colored_polygon(pts,col)
	pts.append(pts[0])
	draw_polyline(pts,col, r * .16,true)


func speaker(p: Vector2, scale_factor: float, color: Color, mute := false) -> void:
	draw_set_transform(p, 0, Vector2.ONE * scale_factor)
	draw_colored_polygon(PackedVector2Array([Vector2(-17,-6),Vector2(-10,-6),Vector2(0,-15),
		Vector2(0,15),Vector2(-10,6),Vector2(-17,6)]),color)
	if mute:
		for i in [-1,1]:
			draw_line(Vector2(5,-6*i),Vector2(17,6*i),color,3,true)
	else:
		for r in [9,16]:
			draw_arc(Vector2.ZERO,r,-.83,.83,16,color,3.4,true)
	draw_set_transform(Vector2.ZERO)


func icon(key: String, p: Vector2) -> void:
	var rect := Rect2(p - Vector2(32,32),Vector2(64,64))
	buttons[key] = rect
	pill(rect,WHITE,32,5)
	match key:
		"mute": speaker(p,1,INK,game.record.muted or not (game.record.sfx or game.record.music))
		"help": label("?", p - Vector2(0,2),35,INK,2)
		"pause":
			for side in [-1,1]:
				pill(Rect2(p.x + side*7-4,p.y-13,8,26),INK,4)
		"settings":
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8)
				draw_line(p + d*11,p + d*18,INK,7,true)
			draw_arc(p,11,0,TAU,32,INK,7,true)
		"back":
			draw_polyline([p + Vector2(6,-13),p + Vector2(-8,0),p + Vector2(6,13)],INK,6,true)


func button(action: String, text: String, center: Vector2, width: int, primary := true, h := 74) -> void:
	var rect := Rect2(center - Vector2(width,h) * .5,Vector2(width,h))
	buttons[action] = rect
	pill(Rect2(rect.position + Vector2(0,6),rect.size), Color("3263c6") if primary else Color("b6d4ef"),h/2,3)
	pill(rect, BLUE if primary else WHITE,h/2,0,Color("ffffff",.86),3)
	label(text, center - Vector2(0,2),28 if primary else 25,WHITE if primary else INK,1)


func _draw() -> void:
	buttons.clear()
	drawn_screen = game.screen
	for clip in clips:
		clip.visible = false
	match game.screen:
		"home": _home()
		"stages": _stages()
		"kana": game.kana.draw(self)
		"licenses": licenses.draw_panel(self)
		"shop", "guardian", "confirm_purchase": ShopView.draw(self)
		"play": _play()
		"study":
			drawn_page = game.study.page
			study_view.draw(self,game.study)
		_:
			if game.screen in game.PAUSED:
				_play()
				buttons.clear()
			_dialog()


func _home() -> void:
	var record = game.record
	var trial: bool = game.access.limited and not game.access.full
	if trial:
		button("shop","보호자 메뉴",Vector2(132,66),194,false,60)
		pill(Rect2(246,42,199,48),Color("e3fcf8"),24,3)
		label("1~%d단계 무료 체험" % game.access.FREE_LAST,Vector2(345,65),20,Color("097e75"))
	icon("settings", Vector2(1209,66))
	icon("help", Vector2(1121,66))
	game.world.draw_bunny(self,Vector2(638,165),193,0,time)
	star(Vector2(398,200),22,GOLD)
	star(Vector2(838,176),18,WHITE,4)
	star(Vector2(875,213),10,WHITE,4)
	pill(Rect2(463,402,354,51),Color("ffffff",.92),28,3)
	label(Edition.label + "  ·  한국어   단어 놀이",Vector2(640,426),22,INK)
	var resume: bool = not record.resume.is_empty()
	var stage: int = record.resume.stage if resume else record.unlocked
	if trial and stage > game.access.FREE_LAST:
		var last: int = game.access.FREE_LAST
		button("stage%d" % last,"%02d    다시 하기   ▶" % last,Vector2(640,539),354,true,85)
		if resume:
			pill(Rect2(380,713,520,51),Color("ffffff",.94),25,3)
			label("%d단계 기록은 전체판에서 이어갈 수 있어요" % stage,Vector2(640,738),21)
	else:
		var action := "이어하기" if resume else "시작하기"
		button("resume" if resume else "start","%02d    %s   ▶" % [stage,action],Vector2(640,539),354,true,85)
	if Edition.japanese:
		if record.introduced:
			button("stages","스테이지 선택",Vector2(361,645),255,false,68)
			button("collection","모아 복습",Vector2(640,645),255,false,68)
		else:
			button("stages","스테이지 선택",Vector2(493,645),269,false,68)
		button("kana","あ ア   가나 연습",Vector2(919 if record.introduced else 787,645),269,false,68)
	elif record.introduced:
		button("stages","스테이지 선택",Vector2(493,647),269,false,68)
		button("collection","모아 복습",Vector2(787,647),269,false,68)
	else:
		button("stages","스테이지 선택",Vector2(640,641),300,false,68)


func _stages() -> void:
	icon("back", Vector2(75,67))
	_text(self,"스테이지 선택",Vector2(640,102),48,INK,10,WHITE)
	for page in 3:
		var low := page*10+1
		button("page%d" % page,"%02d ~ %02d" % [low,low+9],Vector2(640+(page-1)*232,700),209,game.stage_page==page,67)
	for slot in 10:
		var i: int = game.stage_page * 10 + slot
		var p := Vector2(188 + slot % 5 * 226,267 + slot / 5 * 222)
		var paid: bool = game.access.limited and not game.access.full and i >= game.access.FREE_LAST
		var open: bool = not paid and i < game.record.unlocked
		var done: bool = i < game.record.cleared
		var rect := Rect2(p - Vector2(102,95), Vector2(204,190))
		pill(rect,WHITE if open else Color("ebf4fc",.95),31,7,WHITE,4)
		var c: Color = TONES[i%5] if open else Color("8596b5")
		label("%02d" % (i+1),p - Vector2(0,47),42,c,2)
		label(game.Lesson.stage_title(i+1),p,24,INK if open else SOFT,1,188)
		if paid:
			buttons["stage%d" % (i+1)] = rect
			pill(Rect2(p.x-60,p.y+30,120,40),Color("ede8fc"),20)
			label("전체판",p + Vector2(0,49),20,Color("68569d"))
		elif open:
			buttons["stage%d" % (i+1)] = rect
			if done:
				for j in [-1,0,1]:
					star(p + Vector2(j*33,49),14,GOLD)
			else:
				label("이어하기" if game.record.resume.get("stage") == i+1 else "도전하기",p + Vector2(0,49),19,BLUE)
		else:
			draw_arc(p + Vector2(0,46),9,PI,TAU,20,c,4,true)
			pill(Rect2(p.x-14,p.y+46,28,21),c,5)
			draw_circle(p + Vector2(0,55),3,WHITE)


func _dialog() -> void:
	draw_rect(Rect2(0,0,1280,800),Color("263b69",.37))
	pill(Rect2(355,154,570,530),Color("f6fbff"),42,9,WHITE,6)
	var s: String = game.screen
	game.world.draw_bunny(self,Vector2(640,126),130,3 if s == "win" else (1 if s == "lose" else 0),time)
	if s not in ["win","lose"]:
		icon("back",Vector2(411,211))
	match s:
		"pause":
			label("잠깐 쉬어요",Vector2(640,235),40)
			button("continue","계속하기",Vector2(640,307),370,true,65)
			button("review","단어 다시 보기",Vector2(640,387),370,false,60)
			button("retry_confirm","처음부터 다시",Vector2(640,464),370,false,60)
			button("paused_settings","소리 설정",Vector2(640,541),370,false,60)
			button("home","저장하고 나가기",Vector2(640,618),370,false,60)
		"help":
			label("이렇게 놀아요",Vector2(640,233),38)
			for i in 4:
				var y := 314 + i*72
				draw_circle(Vector2(429,y),21,TONES[i],true,-1,true)
				label(str(i+1),Vector2(429,y-1),21,WHITE)
				var copy := ["뜻이 같은 방울을 찾아요.  물 → みず" if Edition.japanese else "뜻이 같은 방울을 찾아요.  사과 → " + ("apple" if Edition.english else "苹果"), "틀리면 방울이 커져요. 두 번 틀리면 반짝!", "세 번 맞힌 단어는 발음을 듣고 찾아요.", "단어를 다 채우고 남은 방울도 터뜨려요."]
				label(copy[i],Vector2(668,y-2),21,INK)
			label("가득 차면 3초 안에 자리를 만들어요!",Vector2(640,611),23,BLUE)
		"settings","paused_settings":
			var store_menu: bool = s == "settings" and game.access.limited
			label("설정" if s == "settings" else "소리 설정",Vector2(640,234),39)
			var top := 320 if store_menu else 354
			for i in 2:
				var enabled: bool = not game.record.muted and (game.record.music if i else game.record.sfx)
				var name_text := "배경 음악" if i else "효과음"
				button("music" if i else "sfx", name_text + ("     켜짐" if enabled else "     꺼짐"),Vector2(640,top+i*86),370,enabled,65)
			label("듣기 문제의 발음은 항상 들을 수 있어요",Vector2(640,top+153),21,SOFT)
			if store_menu:
				button("shop","전체판 · 구매 복원",Vector2(640,539),370,false,60)
			if s == "settings":
				button("licenses","오픈소스 라이선스",Vector2(640,617 if store_menu else 595),370,false,60)
		"replace","retry_confirm":
			label("새로 시작할까요?",Vector2(640,253),38)
			label("진행 중인 판의 기록이 사라져요",Vector2(640,339),24,SOFT)
			button("confirm" if s=="replace" else "retry","새로 시작",Vector2(640,459),354)
			button("back","취소",Vector2(640,564),354,false)
		"win","lose":
			var win := s == "win"
			var final_stage: bool = game.lesson.stage == game.Lesson.COUNT
			label(("모든 스테이지 완성!" if final_stage else "스테이지 클리어!") if win else "방울이 가득 찼어요",Vector2(640,240),39)
			label("%02d    %s" % [game.lesson.stage,game.lesson.title],Vector2(640,309),25,SOFT)
			star(Vector2(540,382),27,GOLD)
			label("%d점" % game.score,Vector2(671,380),41,INK,2)
			if win:
				button("review","배운 단어 복습",Vector2(640,466),345,true,65)
				if game.access.limited and not game.access.full and game.lesson.stage == game.access.FREE_LAST:
					button("shop","전체판 안내",Vector2(640,548),345,false,62)
				else:
					button("retry" if final_stage else "next","다시 하기" if final_stage else "다음 스테이지",Vector2(640,548),345,false,62)
			else:
				button("retry","다시 하기",Vector2(640,466),345,true,65)
				button("review","단어 다시 보기",Vector2(640,548),345,false,62)
			button("home","처음 화면",Vector2(640,626),345,false,60)


func _play() -> void:
	var lesson = game.lesson
	var field = game.field
	var clean: bool = lesson.finished()
	pill(Rect2(32,23,393,63),Color("ffffff",.95),32,5)
	pill(Rect2(39,30,148,49),BLUE,25)
	label("STAGE %02d" % lesson.stage,Vector2(113,53),22,WHITE)
	label(lesson.title,Vector2(302,52),25,INK,1,211)
	pill(Rect2(511,23,224,63),WHITE,32,5)
	star(Vector2(548,54),20 + game.flash * 14,Color("f09828"))
	star(Vector2(548,52),18 + game.flash * 14,GOLD)
	label("%d점" % game.score,Vector2(649,51),30,INK,2)
	icon("mute",Vector2(1125,54))
	icon("pause",Vector2(1215,54))
	pill(Rect2(906,108,342,166),Color("fff6df"),33,6,WHITE,6)
	var danger: bool = field.height > .81 and not clean
	var mood := 3 if clean or game.flash > 0 else (2 if danger else (1 if field.height > .7 else 0))
	game.world.draw_bunny(self,Vector2(967,90),83,mood,time)
	label("마무리" if clean else "지금 찾아요",Vector2(1077,149),23,Color("a76336"))
	if clean:
		label("모두 터뜨려요!",Vector2(1077,212),33)
	elif lesson.prompt() == "":
		buttons.listen = Rect2(906,108,342,166)
		var p := Vector2(1077,213 + 3 * sin(time * 5))
		pill(Rect2(p-Vector2(102,32),Vector2(204,64)),BLUE,32,5)
		speaker(p-Vector2(58,0),1.06 + game.voice_time*.4,WHITE)
		label("듣기",p+Vector2(26,-2),28,WHITE)
	else:
		label(lesson.prompt(), Vector2(1077,208),50 if lesson.prompt().length() <= 5 else 38,INK,2,300)
	pill(Rect2(906,292,342,73),Color("edf4ff"),26,5,WHITE,4)
	label("남은 방울" if clean else "다음",Vector2(991,327),22,SOFT)
	if clean:
		label("%d개" % field.balls.size(),Vector2(1152,326),27)
	elif lesson.next_prompt().is_empty():
		speaker(Vector2(1139,328),1,BLUE)
	else:
		label(lesson.next_prompt(),Vector2(1139,326),26,INK,1,184)
	pill(Rect2(906,385,342,375),Color("ffffff",.97),31,5)
	star(Vector2(942,425),14,GOLD)
	label("목표 단어",Vector2(1022,423),24)
	pill(Rect2(1133,405,90,42),Color("e7f1ff"),21)
	label("%d / %d" % [lesson.done,lesson.total],Vector2(1178,424),20,BLUE)
	if clean:
		game.world.draw_bunny(self,Vector2(1077,557),154,3,time)
		label("전부 완성했어요!",Vector2(1077,681),26)
	for i in lesson.active.size():
		_target(i)
	if danger:
		_box(self,TANK,Color.TRANSPARENT,38,Color("ff8639",.75 + .2*sin(time*8)),7)
	if field.full and not clean:
		pill(Rect2(363,121,188,50),Color("ff8658"),25,4)
		label("가득 찼어요  %d" % maxi(1, ceili(field.LOSS_TIME - field.countdown)),Vector2(457,145),20,WHITE)
	_effects()


func _row(i: int) -> Vector2:
	return Vector2(987,490 + 56*i)


func _target(i: int) -> void:
	var lesson = game.lesson
	var id: String = lesson.active[i]
	var pos := _row(i)
	var progress: float = lesson.progress[id]
	if not game.reward.is_empty() and game.reward.slot == i:
		progress += clampf((game.reward.t-.39)/.17,0,1)
	var color: Color = TONES[i]
	pill(Rect2(924,pos.y-24,306,49),color.lightened(.92),17)
	var empty := Color("a0acc0")
	var word: String = lesson.word(id)
	var size := _fit_size(word,30,TARGET_WIDTH-2)
	label(word,pos,size,empty,1)
	if game.screen == "play" and progress > 0:
		var clip: Control = clips[i]
		# Keep the coloured fill aligned with shorter glyphs on long words.
		var ratio := size / 30.0
		var h := progress * 8 * ratio
		clip.size = Vector2(TARGET_WIDTH,h)
		clip.position = pos + Vector2(-TARGET_WIDTH*.5,18*ratio-h)
		clip.get_child(0).position = pos - clip.position
		clip.visible = true
		clip.get_child(0).queue_redraw()
	for k in 4:
		var p := Vector2(1062 + k*40,pos.y-11)
		pill(Rect2(p, Vector2(32,22)),Color("dce5f1"),10)
		if progress > k:
			var h := 22.0 * minf(progress-k,1)
			pill(Rect2(p + Vector2(0,22-h), Vector2(32,h)),color,10)


func _ink(i: int, canvas: CanvasItem) -> void:
	if i < game.lesson.active.size():
		_text(canvas,game.lesson.word(game.lesson.active[i]),Vector2.ZERO,30,TONES[i],1,TONES[i],TARGET_WIDTH)


func _flight(a: Vector2, b: Vector2, text: String, t: float) -> void:
	var p := a.lerp(b,t) - Vector2(0,sin(t*PI)*92)
	for i in 5:
		var trail := maxf(0,t-.027 * (i+1))
		star(a.lerp(b,trail) - Vector2(0,sin(trail*PI)*92),9-i,GOLD,4)
	_text(self,text,p,30+roundi(sin(t*PI)*10),INK,6,WHITE,TARGET_WIDTH+10+60*sin(t*PI))


func _effects() -> void:
	for burst in game.bursts:
		var t := clampf((burst.t-.09)/.45,0,1)
		if t <= 0 or t >= .96:
			continue
		var count := roundi(burst.r*.27)
		for i in count:
			var angle := TAU * i/count
			var p: Vector2 = burst.pos + Vector2.from_angle(angle) * burst.r * (0.55 + (1.5 + .33*sin(i*20)) * sqrt(t))
			p.y += 52*t*t
			if i%3 == 0:
				star(p,11*(1-t), GOLD,4)
			else:
				draw_circle(p, 8*(1-t),burst.color,true,-1,true)
				draw_circle(p-Vector2(1,1), 4*(1-t),WHITE,true,-1,true)
	var r: Dictionary = game.reward
	if r.is_empty():
		return
	var dest := _row(r.slot)
	if r.t >= .09 and r.t < .39:
		_flight(r.pos,dest,r.text,(r.t-.09)/.30)
	elif r.t >= .56 and r.last:
		_flight(dest,SCORE,r.target,(r.t-.56)/.44)
