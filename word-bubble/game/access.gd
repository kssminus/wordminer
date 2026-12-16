extends RefCounted
## Product ownership is separate from learning progress. Only the native
## store can persist an entitlement, using the signed ONE store receipt.
const FREE_LAST := 5
const PLUGIN := "WordBubbleStore"
const NOT_READY := "이 버전은 결제 준비 중이에요. 무료 체험은 계속할 수 있어요."
var limited := OS.has_feature("android")
var full := not limited
var busy := false
var message := ""
var configured := true
var _store: Object
var _request := ""
signal resolved


func connect_store() -> void:
	if not limited:
		return
	if Engine.has_singleton(PLUGIN):
		_store = Engine.get_singleton(PLUGIN)
	if not _store or not _store.has_signal("store_result"):
		configured = false
		full = false
		message = "원스토어 연결 기능을 불러오지 못했어요."
		return
	_store.connect("store_result", _result)
	full = _store.cachedFull()
	refresh()


func allows(stage: int) -> bool:
	return full or stage <= FREE_LAST


func refresh() -> void:
	if limited and configured and not busy and _store:
		_begin("queryOwned")


func restore() -> void:
	_begin("restoreFull")


func purchase() -> void:
	if not full:
		_begin("buyFull")


func _begin(method: String) -> void:
	if not limited or busy or not configured or not _store:
		return
	message = ""
	busy = true
	_request = method
	_store.call(method)


func _result(status: String) -> void:
	if not busy:
		return
	busy = false
	var automatic := _request == "queryOwned"
	_request = ""
	match status:
		"owned":
			full = true
			message = "" if automatic else "전체판 구매를 확인했어요."
		"empty":
			var previous := full
			full = false
			message = "이 계정에 구매 내역이 없어요." if previous or not automatic else ""
		"unconfigured":
			configured = false
			full = false
			message = NOT_READY
		"pending": message = "처리 중이에요. 잠시 후 구매 복원을 눌러 주세요."
		"price_mismatch": message = "상품 가격을 확인할 수 없어 결제를 멈췄어요."
		"cancelled": message = "요청을 취소했어요."
		"unavailable": message = "" if automatic else "원스토어 앱과 인터넷 연결을 확인해 주세요."
		_: message = "구매 확인에 실패했어요. 구매 복원으로 다시 확인해 주세요."
	resolved.emit()
