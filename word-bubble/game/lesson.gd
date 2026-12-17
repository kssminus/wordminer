extends RefCounted

const Edition = preload("res://game/edition.gd")

# Only new words are listed here. Each row introduces five distinct words.
const STAGES := [
	["맛있는 간식", [100, 98, 94, 91, 97]],
	["즐거운 식사", [101, 102, 103, 104, 105]],
	["우리 가족", [121, 122, 132, 128, 129]],
	["학교생활", [181, 133, 184, 442, 443]],
	["숫자 놀이", [17, 18, 19, 20, 21]],
	["방향 찾기", [53, 54, 47, 48, 49]],
	["하루하루", [85, 76, 77, 87, 84]],
	["탈것", [62, 64, 66, 67, 73]],
	["우리 집", [136, 139, 142, 138, 137]],
	["맛 표현", [106, 110, 111, 115, 109]],
	["반가운 인사", [1, 2, 10, 11, 12]],
	["숫자 이어 세기", [22, 23, 24, 25, 26]],
	["무지개 색깔", [886, 887, 888, 889, 892]],
	["날씨와 하늘", [236, 237, 231, 232, 649]],
	["사계절", [228, 229, 234, 230, 227]],
	["옷장 속 보물", [172, 173, 168, 169, 176]],
	["아침 준비", [158, 163, 165, 580, 159]],
	["주방과 거실", [141, 147, 143, 144, 145]],
	["시장 채소", [303, 304, 305, 306, 310]],
	["동네 한 바퀴", [281, 421, 245, 324, 320]],
	["숲속 친구들", [661, 663, 665, 673, 674]],
	["신나는 운동", [713, 714, 719, 284, 164]],
	["음악 시간", [727, 721, 731, 732, 733]],
	["마음 날씨", [737, 738, 743, 740, 745]],
	["몸이 아파요", [242, 246, 250, 251, 248]],
	["교실에서", [195, 188, 190, 191, 437]],
	["즐거운 주말", [276, 285, 982, 219, 162]],
	["여행을 떠나요", [256, 258, 267, 70, 257]],
	["자연 속으로", [662, 666, 667, 668, 670]],
	["생일 축하해", [946, 948, 124, 950, 947]],
]
const COUNT := 30
const NEW_COUNT := 5

# Resume a v0.1/v0.2 board with exactly the same order and translations.
const LEGACY := [
	["맛있는 간식", [100, 98, 94, 91, 97]],
	["즐거운 식사", [101, 102, 103, 94, 91, 97]],
	["우리 가족", [121, 122, 132, 100, 98, 101, 102]],
	["학교생활", [181, 133, 184, 121, 122, 132, 103, 94]],
	["숫자 놀이", [17, 18, 19, 181, 133, 184, 100, 98]],
	["방향 찾기", [53, 54, 47, 17, 18, 19, 121, 122, 132]],
	["하루하루", [85, 76, 77, 53, 54, 47, 181, 133, 184]],
	["탈것", [62, 64, 66, 85, 76, 77, 53, 54, 47, 181]],
	["우리 집", [136, 139, 142, 62, 64, 66, 17, 18, 19, 132]],
	["맛 표현", [106, 110, 111, 136, 139, 142, 101, 102, 103, 100]],
]
const SHORT := {
	"zh-104": "만두", "zh-105": "찐빵", "zh-109": "맛있다",
	"zh-128": "형·오빠", "zh-129": "누나·언니", "zh-012": "잘 가요",
	"zh-010": "미안해요", "zh-248": "감기", "zh-188": "수업하다",
	"zh-437": "하교하다", "zh-219": "사진 찍다", "zh-267": "여행 가방",
	"zh-740": "무섭다",
}
const MAX_ACTIVE := 5

static var _entries := {}
static var _sounds := {}
static var _titles := []
static var _order: Array[String] = []

var legacy := false
var stage: int
var title: String
var total: int
var done: int
var active: Array[String] = []
var progress := {}

# Stable slots keep labels still even as the quiz alternates between them.
var _queue: Array[String] = []
var _pending: Array[String] = []


static func _load_course() -> void:
	if _entries.is_empty():
		var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/course.json"))
		assert(course.language == Edition.language, "Course does not match the installed edition")
		_sounds = course.get("sounds", {})
		for entry in course.entries:
			_entries[entry.id] = entry
			if Edition.japanese:
				_order.append(entry.id)
		if Edition.japanese:
			_titles = course.stages


static func stage_title(level: int) -> String:
	_load_course()
	return _titles[level-1] if Edition.japanese else STAGES[level-1][0]


func start(stage_number: int, old_board := false) -> void:
	stage = stage_number
	legacy = old_board and not Edition.japanese and stage <= LEGACY.size()
	title = stage_title(stage)
	var ids := stage_words()
	total = ids.size()
	done = 0
	active.clear()
	progress.clear()
	_queue.clear()
	_pending.clear()
	for id in ids:
		if active.size() < MAX_ACTIVE:
			active.append(id)
			progress[id] = 0
			_queue.append(id)
		else:
			_pending.append(id)


static func _ids(numbers: Array) -> Array[String]:
	var result: Array[String] = []
	for number in numbers:
		result.append(Edition.word_id(number))
	return result


static func introduced_at(level: int) -> Array[String]:
	if Edition.japanese:
		_load_course()
		return _order.slice((level-1)*NEW_COUNT,level*NEW_COUNT)
	return _ids(STAGES[level - 1][1])


func new_words() -> Array[String]:
	if legacy:
		return _ids(LEGACY[stage-1][1].slice(0,5 if stage==1 else 3))
	return introduced_at(stage)


func stage_words() -> Array[String]:
	if legacy:
		return _ids(LEGACY[stage - 1][1])
	var result := new_words()
	if stage == 1:
		return result
	var previous := introduced_at(stage-1)
	if stage == 2:
		result.append_array(previous)
		return result
	# Each cohort returns in slices of 2, 2 and 1 after 1, 2 and 4 stages.
	# In the opening levels, fill unavailable intervals from the first set.
	result.append_array(previous.slice(0,2))
	result.append_array(introduced_at(stage-2).slice(2,4))
	result.append(introduced_at(maxi(1,stage-4))[4])
	return result


func reading(id: String) -> String:
	var text := String(_entries[id].reading)
	return text if Edition.english else text.replace(" ", "")


func spelling(id: String) -> String:
	return _entries[id].get("kanji",word(id))


func image_path(id: String) -> String:
	return _entries[id].get("image", "res://assets/words/%s.svg" % id)


func sound_for(id: String, part: int) -> Dictionary:
	return _sounds[_entries[id].codes[part]]


func reading_tip(id: String) -> String:
	return _entries[id].tip


func slow_path(id: String) -> String:
	return _entries[id].slow


func word(id: String) -> String:
	return _entries[id].word


func ko(id: String) -> String:
	if not legacy and SHORT.has(id):
		return SHORT[id]
	return String(_entries[id].meaning).get_slice(",", 0)


func audio_path(id: String) -> String:
	return _entries[id].audio


func current_id() -> String:
	return "" if finished() else _queue[0]


func _prompt(id: String, step: int) -> String:
	match step:
		1: return word(id)
		3: return ""
		_: return ko(id)


func prompt() -> String:
	if finished():
		return "—"
	return _prompt(current_id(), progress[current_id()])


func answer() -> String:
	if finished():
		return ""
	var id := current_id()
	return ko(id) if progress[id] == 1 else word(id)


func next_prompt() -> String:
	if _queue.size() > 1:
		var id := _queue[1]
		return _prompt(id, progress[id])
	if not finished() and progress[current_id()] < 3:
		return _prompt(current_id(), progress[current_id()] + 1)
	return "—"


func advance() -> void:
	if finished():
		return
	var id: String = _queue.pop_front()
	var slot := active.find(id)
	if progress[id] < 3:
		progress[id] += 1
		# Vary the spacing to mix reverse and listening cards into text rounds.
		_queue.insert(mini(2 + slot, _queue.size()), id)
		return
	done += 1
	progress.erase(id)
	if _pending.is_empty():
		active.remove_at(slot)
	else:
		var replacement: String = _pending.pop_front()
		active[slot] = replacement
		progress[replacement] = 0
		# Keep the already previewed question at the front.
		_queue.insert(1, replacement)


func finished() -> bool:
	return active.is_empty()
