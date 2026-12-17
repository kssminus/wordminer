extends RefCounted
## Free practice independent of word progress. A character keeps its index
## across scripts; homophones share one clip and never compete in a quiz.
const SCRIPTS := ["히라가나", "가타카나"]
const GROUPS := ["기본음", "탁음 · 반탁음", "요음"]
const BOUNDS := [0, 46, 71, 104]
const QUESTIONS := 5
const TEAL := Color("08766f")
const MINT := Color("dbf9ef")
const LIGHT := Color("ebf4ff")
const CORAL := Color("bf4662")

var game
var origin := ""
var letters := []
var script_index := 0
var group := 0
var selected := 0
var questions := []
var choices := []
var wrong := []
var question := 0
var solved := false
var first_try := 0


func open() -> void:
	if letters.is_empty():
		letters = JSON.parse_string(FileAccess.get_file_as_string("res://content/kana.json"))
	origin = game.screen
	questions.clear()
	game.navigate("kana")


func audio_path(i: int) -> String:
	return "res://content/kana/%s.mp3" % letters[i][2]


func _pool() -> Array:
	return range(BOUNDS[group], BOUNDS[group+1])


func _different_sounds(pool: Array, count: int) -> Array:
	var result := []
	var sounds := {}
	for i in pool:
		var sound: String = letters[i][2]
		if not sounds.has(sound):
			sounds[sound] = true
			result.append(i)
			if result.size() == count:
				break
	return result


func _ask() -> void:
	wrong.clear()
	solved = false
	var answer: int = questions[question]
	var pool := _pool()
	pool.shuffle()
	pool.push_front(answer)
	choices = _different_sounds(pool, 3)
	choices.shuffle()
	game.sound.speak(audio_path(answer))


func _quiz_action(key: String) -> void:
	var answer: int = questions[question]
	if key == "repeat":
		game.sound.speak(audio_path(answer))
	elif key == "next" and solved and question+1 < QUESTIONS:
		question += 1
		_ask()
	elif key.begins_with("answer_") and not solved:
		var i := key.trim_prefix("answer_").to_int()
		if not choices.has(i) or wrong.has(i):
			return
		if i == answer:
			solved = true
			if wrong.is_empty():
				first_try += 1
		else:
			wrong.append(i)
		game.sound.speak(audio_path(answer))


func action(key: String) -> void:
	if key == "back" or (key == "chart" and not questions.is_empty()):
		game.sound.stop_voice()
		if questions.is_empty():
			game.navigate(origin)
		else:
			questions.clear()
	elif key == "quiz" and (questions.is_empty() or (solved and question+1 == QUESTIONS)):
		var pool := _pool()
		pool.shuffle()
		questions = _different_sounds(pool, QUESTIONS)
		question = 0
		first_try = 0
		_ask()
	elif not questions.is_empty():
		_quiz_action(key)
	elif key.begins_with("script_"):
		script_index = key.right(1).to_int()
	elif key.begins_with("group_"):
		game.sound.stop_voice()
		group = key.right(1).to_int()
		selected = BOUNDS[group]
	elif key == "repeat" or key.begins_with("letter_"):
		if key != "repeat":
			var i := key.trim_prefix("letter_").to_int()
			if i not in _pool():
				return
			selected = i
		game.sound.speak(audio_path(selected))


func _tip() -> String:
	var hira: String = letters[selected][0]
	match hira:
		"を": return "조사로 쓸 때는 %s와 같은 소리가 나요." % "おオ"[script_index]
		"ん": return "입이나 코로 울리며 한 박자를 채워요."
		"ぢ": return "보통 %s와 같은 소리가 나요." % "じジ"[script_index]
		"づ": return "보통 %s와 같은 소리가 나요." % "ずズ"[script_index]
		"う": return "입술을 앞으로 내밀지 않고 가볍게 모아요."
		"し": return "혀를 입천장 가까이 두고 바람을 내요."
		"ち": return "혀로 공기를 잠깐 막았다가 풀어 주세요."
		"つ": return "혀끝을 윗니 뒤에 댔다가 떼며 소리 내요."
		"ふ": return "두 입술 사이로 살짝 바람을 내보내요."
	if group == 2:
		return "작은 %s까지 붙여서 한 박자로 읽어요." % letters[selected][script_index][1]
	if group == 1:
		if hira in "ぱぴぷぺぽ":
			return "작은 동그라미가 있으면 두 입술을 붙였다 떼요."
		return "오른쪽 위에 두 획이 보이면 목을 울려요."
	if hira in "らりるれろ":
		return "혀끝으로 윗잇몸을 가볍게 한 번 쳐요."
	return "두 글자는 모양이 달라도 소리가 같아요."


# Leave the unused slots of the ya and wa columns blank, so each row
# shares a vowel. Give the final nasal a column of its own.
func _cell(i: int) -> Rect2:
	var slot: int = i - BOUNDS[group]
	if group == 0 and i >= 35:
		slot = [35,37,39,40,41,42,43,44,45,49,50][i-35]
	var rows := 3 if group == 2 else 5
	var columns := 5 if group == 1 else 11
	var stride := Vector2(1144.0/columns,380.0/rows)
	var p := Vector2(68,213) + Vector2(slot/rows,slot%rows)*stride
	return Rect2(p+Vector2(4,4),stride-Vector2(8,8))


func _listen(h, p: Vector2) -> void:
	var rect := Rect2(p-Vector2(105,34),Vector2(210,68))
	h.buttons.repeat = rect
	h.pill(rect,h.BLUE,34,5)
	h.speaker(p-Vector2(66,0),1.1 if game.sound.is_speaking() else .9,h.WHITE)
	h.label("다시 듣기",p+Vector2(21,-2),25,h.WHITE)


func _chart(h) -> void:
	h._text(h,"가나 연습",Vector2(218,59),37,h.INK,9)
	for i in 2:
		h.button("script_%d"%i,SCRIPTS[i],Vector2(537+i*206,60),192,i==script_index,58)
	h.button("quiz","듣기 퀴즈  ▶",Vector2(1100,60),248,true,62)
	h.pill(Rect2(45,122,1190,638),h.WHITE,40,7)
	for i in 3:
		var rect := Rect2(72+201*i,145,190,56)
		h.buttons["group_%d"%i] = rect
		h.pill(rect,TEAL if i==group else MINT,26)
		h.label(GROUPS[i],rect.get_center()-Vector2(0,1),23,h.WHITE if i==group else TEAL)
	h.label("글자를 누르고 소리를 따라 해 보세요",Vector2(949,172),22,h.SOFT)
	for i in _pool():
		var rect := _cell(i)
		var p := rect.get_center()
		var active: bool = i == selected
		h.buttons["letter_%d"%i] = rect
		h.pill(rect,h.BLUE if active else LIGHT,18)
		var large := group == 2
		var dy := 0 if group == 1 else (15 if large else 12)
		var dx := 39 if group == 1 else 0
		h.label(letters[i][script_index],p-Vector2(dx,dy),36 if large else 31,h.WHITE if active else h.INK)
		var roman := p + Vector2(dx,dy+7 if dy else 0)
		h.label(letters[i][2],roman,17 if group==0 else 21,h.WHITE if active else h.SOFT,0)
	h.pill(Rect2(72,608,1136,128),MINT,28)
	var pair: Array = letters[selected]
	h.label(pair[script_index],Vector2(155,668),55,TEAL,1,128)
	h.label(pair[1-script_index],Vector2(281,668),48,h.INK,1,116)
	h.label(pair[2],Vector2(389,668),31,TEAL)
	h.label(_tip(),Vector2(702,669),22,h.INK,1,493)
	_listen(h,Vector2(1074,672))


func _quiz(h) -> void:
	var answer: int = questions[question]
	var last := question+1 == QUESTIONS
	h._text(h,"듣기 퀴즈",Vector2(640,59),37,h.INK,9)
	h.pill(Rect2(125,33,303,56),h.WHITE,28,4)
	h.label("%s  ·  %s" % [SCRIPTS[script_index],GROUPS[group]],Vector2(276,60),22,TEAL)
	h.pill(Rect2(987,33,196,56),h.WHITE,28,4)
	h.label("문제   %d / %d" % [question+1,QUESTIONS],Vector2(1085,60),23,h.BLUE)
	h.pill(Rect2(130,129,1020,488),h.WHITE,44,7)
	h.label("들은 소리에 맞는 글자를 찾아요",Vector2(640,183),32)
	_listen(h,Vector2(640,266))
	for slot in choices.size():
		var i: int = choices[slot]
		var p := Vector2(348+slot*292,432)
		var rect := Rect2(p-Vector2(124,93),Vector2(248,186))
		var hit := solved and i==answer
		var miss := wrong.has(i)
		var color: Color = TEAL if hit else (CORAL if miss else h.INK)
		if not solved and not miss:
			h.buttons["answer_%d"%i] = rect
		h.pill(rect,MINT if hit else (Color("ffecf0") if miss else LIGHT),32,6)
		h.label(letters[i][script_index],p-Vector2(0,5),80,color,2)
		if hit or miss:
			h.label("○" if hit else "×",p+Vector2(90,-63),31,color)
	if solved:
		var result := "맞았어요!   %s   %s" % [letters[answer][script_index],letters[answer][2]]
		if last:
			result += "      처음에 맞힌 문제   %d / %d" % [first_try,QUESTIONS]
		h.label(result,Vector2(640,571),27,TEAL)
		h.button("quiz" if last else "next","한 번 더" if last else "다음 문제  ▶",Vector2(792,698),278)
	elif not wrong.is_empty():
		h.label("소리를 다시 듣고 한 번 더 골라 보세요",Vector2(640,571),25,CORAL)
	h.button("chart","가나 표로",Vector2(488 if solved else 640,698),278,false,72)


func draw(h) -> void:
	h.icon("back",Vector2(68,60))
	if questions.is_empty():
		_chart(h)
	else:
		_quiz(h)
