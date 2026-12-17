extends RefCounted
## Only the last screen has a control that can open the store's payment sheet.
const PRICE := "1,900원"
const TEAL := Color("08766f")


static func draw(h) -> void:
	var game = h.game
	var access = game.access
	h.draw_rect(Rect2(0,0,1280,800),Color("263b69",.37))
	h.pill(Rect2(296,125,688,592),Color("f6fbff"),42,9,h.WHITE,6)
	game.world.draw_bunny(h,Vector2(640,94),120,3 if access.full else 0,h.time)
	var confirm: bool = game.screen == "confirm_purchase" and not access.full
	if not confirm or access.busy:
		h.icon("back",Vector2(356,186))
	if game.screen == "guardian" and not access.full:
		_guardian(h)
		return

	var product := "워드버블 %s 전체판" % game.Lesson.Edition.label if game.Lesson.Edition.has_reading_help else "워드버블 전체판"
	var title := "구매 전 확인" if confirm else product
	h.label(title,Vector2(640,202),39,h.INK,2)
	h.pill(Rect2(358,253,564,123),Color("e3f0ff"),30)
	var stages := "%d~%d단계" % [access.FREE_LAST+1, game.Lesson.COUNT]
	var words: int = (game.Lesson.COUNT - access.FREE_LAST) * game.Lesson.NEW_COUNT
	h.label("%s  ·  새 단어 %d개와 복습" % [stages,words],Vector2(640,284),24)
	var price := "전체판 이용 중" if access.full else PRICE + "  ·  한 번 결제"
	h.label(price,Vector2(640,337),32,TEAL if access.full else h.BLUE)
	var details := "1~%d단계는 계속 무료로 즐길 수 있어요." % access.FREE_LAST
	if confirm:
		details = "원스토어 결제 화면에서 구매를 마칠 수 있어요."
	elif access.full:
		details = "광고와 추가 결제 없이 모든 단어를 배워요."
	h.label(details,Vector2(640,409),22,h.SOFT)
	h.label("앞 단계를 마칠 때마다 다음 단계가 열려요.",Vector2(640,444),22,h.SOFT)
	if not access.message.is_empty():
		var size := 21
		while size > 15 and game.font.get_string_size(access.message,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > 610:
			size -= 1
		h.label(access.message,Vector2(640,493),size,TEAL if access.full else h.INK)
	if access.busy:
		h.label("원스토어 확인 중…",Vector2(640,582),26,h.BLUE)
	elif not access.configured:
		h.button("shop_close","돌아가기",Vector2(640,583),312,false,61)
	elif confirm:
		# Leave the keypad's confirmation target clear of the payment button.
		h.button("buy","원스토어에서 " + PRICE + " 결제하기",Vector2(640,552),472,true,67)
		h.button("back","취소",Vector2(640,641),312,false,59)
	else:
		if access.full:
			h.button("home","처음 화면",Vector2(640,552),372,true,67)
		else:
			h.button("guardian","보호자 확인",Vector2(640,552),372,true,67)
		h.button("restore","구매 복원",Vector2(640,641),312,false,59)


static func _guardian(h) -> void:
	var game = h.game
	h.label("보호자 확인",Vector2(640,193),36,h.INK,2)
	h.label("보호자께서 계산한 답을 입력해 주세요.",Vector2(640,243),22,h.SOFT)
	h.pill(Rect2(409,273,462,75),Color("e3f0ff"),25)
	h.label(game.guard_question,Vector2(564,309),34)
	h.pill(Rect2(683,281,139,59),h.WHITE,18)
	h.label(game.guard_input if game.guard_input != "" else "?",Vector2(752,309),34,h.BLUE)
	h.label(game.guard_message,Vector2(640,371),20,Color("ad405d"))
	for i in 9:
		var point := Vector2(492 + (i%3)*148,425 + (i/3)*75)
		h.button("digit%d" % (i+1),str(i+1),point,128,false,57)
	h.button("erase","지우기",Vector2(492,650),128,false,57)
	h.button("digit0","0",Vector2(640,650),128,false,57)
	h.button("check","확인",Vector2(788,650),128,true,57)
