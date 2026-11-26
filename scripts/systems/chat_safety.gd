class_name ChatSafety
extends RefCounted

## 기존 보글보글 라면마을 ChatSafety.js 규칙 이식
## 80자 제한, 1.2초 간격, 10초 5회 도배 차단(15초 쿨다운), 반복 금지, 욕설 ♡ 치환, 링크/전화번호 차단

const MAX_LEN := 80
const MIN_INTERVAL_MS := 1200
const BURST_WINDOW_MS := 10000
const BURST_LIMIT := 5
const COOLDOWN_MS := 15000

const BAD_WORDS := ["시발", "씨발", "병신", "개새", "좆", "미친놈", "지랄", "꺼져", "닥쳐"]

var _last_sent_ms: int = 0
var _recent_times: Array[int] = []
var _cooldown_until_ms: int = 0
var _last_message: String = ""

func sanitize_and_validate(raw_text: String) -> Dictionary:
	var text := raw_text.strip_edges()
	if text.is_empty():
		return {"ok": false, "reason": ""}

	if text.length() > MAX_LEN:
		text = text.substr(0, MAX_LEN)

	var now := Time.get_ticks_msec()
	if now < _cooldown_until_ms:
		var remain := int(ceil(float(_cooldown_until_ms - now) / 1000.0))
		return {"ok": false, "reason": "잠시 쉬었다가 말해 주세요 (%d초)" % remain}

	if _last_sent_ms > 0 and (now - _last_sent_ms) < MIN_INTERVAL_MS:
		return {"ok": false, "reason": "조금만 천천히 입력해 주세요."}

	if text == _last_message and not text.begins_with("/"):
		return {"ok": false, "reason": "같은 말은 연속으로 보낼 수 없어요."}

	# 링크 및 전화번호 차단
	var link_re := RegEx.new()
	link_re.compile("(?i)(https?://|www\\.|\\.[a-z]{2,4}/)")
	if link_re.search(text) != null:
		return {"ok": false, "reason": "링크는 채팅으로 보낼 수 없어요."}

	var phone_re := RegEx.new()
	phone_re.compile("01[0-9][-\\s]?[0-9]{3,4}[-\\s]?[0-9]{4}")
	if phone_re.search(text) != null:
		return {"ok": false, "reason": "전화번호는 채팅으로 보낼 수 없어요."}

	# 도배 체크 (10초 5회 초과 시 15초 휴식)
	var kept: Array[int] = []
	for t in _recent_times:
		if (now - t) <= BURST_WINDOW_MS:
			kept.append(t)
	_recent_times = kept
	if _recent_times.size() >= BURST_LIMIT:
		_cooldown_until_ms = now + COOLDOWN_MS
		return {"ok": false, "reason": "채팅이 너무 빨라요. 15초 쉬었다가 입력해 주세요."}

	# 욕설 ♡ 치환
	var cleaned := text
	for w in BAD_WORDS:
		if cleaned.find(w) != -1:
			cleaned = cleaned.replace(w, "♡")

	_last_sent_ms = now
	_recent_times.append(now)
	_last_message = cleaned
	return {"ok": true, "text": cleaned}
