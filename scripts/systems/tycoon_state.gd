class_name TycoonState
extends Node

## 라면가게 타이쿤 코어 루프: 손님 주문 → 조리 → 서빙 → 코인·평점 → 레시피/토핑 해금 → 도감 → 자동 저장

signal changed(snapshot: Dictionary)
signal order_added(order: Dictionary)
signal order_expired(order: Dictionary)
signal level_up(level: int)

const SAVE_PATH := "user://tycoon_save.json"
const SAVE_VERSION := 1

const START_RAMEN := ["bulkkeun", "jjajang", "kimchi_cup"]
const START_TOPPINGS := ["top_leek", "top_egg", "top_pepper"]

## 판매가(코인)
const RAMEN_PRICE := {
	"bulkkeun": 40, "bulkkeun_black": 50, "bulkkeun_red": 55, "tongtong": 45,
	"jjajang": 45, "sigol": 50, "muneo": 65, "gomtang": 55,
	"musong": 60, "kimchi_cup": 35, "bibim": 50, "jjatong": 70,
}
## 해금 비용(코인)
const RAMEN_UNLOCK := {
	"bulkkeun_black": 90, "tongtong": 110, "bulkkeun_red": 130, "sigol": 150,
	"gomtang": 170, "bibim": 190, "musong": 220, "muneo": 250, "jjatong": 300,
}
const TOPPING_UNLOCK := {
	"top_pepper_powder": 50, "top_sprout": 60, "top_garlic": 70,
	"top_soy_sauce": 80, "top_sesame_oil": 100,
}
## 누적 매출 기준 가게 레벨
const LEVEL_EXP := [0, 250, 600, 1200, 2200, 3600, 5500, 8000]
const GRADE_MULT := {"S": 1.6, "A": 1.3, "B": 1.0, "C": 0.7}
const GRADE_STARS := {"S": 5.0, "A": 4.0, "B": 3.0, "C": 2.0}

const CUSTOMERS := [
	"단골 민준", "미식가 서연", "쇼핑왕 하은", "푸드블로거 도윤", "산책객 예린", "사진작가 현우",
	"겜돌이 태민", "랭커 소율", "야근러 지호", "대학생 수아", "택배기사 준혁", "라면 평론가 윤슬",
]
const ORDER_LINES := [
	"%s 하나 부탁해요!", "%s 먹으러 왔어요~", "오늘은 %s 땡기네요!", "%s 맛있게 부탁드려요!",
]

var coins: int = 60
var total_earned: int = 0
var served: int = 0
var rating_sum: float = 0.0
var rating_count: int = 0
var level: int = 1
var unlocked_ramen: Array = START_RAMEN.duplicate()
var unlocked_toppings: Array = START_TOPPINGS.duplicate()
var codex: Dictionary = {}       # ramen_id -> {count, best, grade}
var orders: Array[Dictionary] = []

var _next_order_id: int = 1
var _spawn_timer: float = 6.0
var _save_dirty: bool = false
var _save_timer: float = 0.0
var _emit_accum: float = 0.0

func _ready() -> void:
	_load()
	_emit()

# ─────────────────────────── 상태 조회 ───────────────────────────

func get_rating() -> float:
	return rating_sum / float(rating_count) if rating_count > 0 else 0.0

func max_orders() -> int:
	return mini(4, 2 + int((level - 1) / 2))

func next_level_exp() -> int:
	return LEVEL_EXP[level] if level < LEVEL_EXP.size() else -1

func is_ramen_unlocked(rid: String) -> bool:
	return unlocked_ramen.has(rid)

func is_topping_unlocked(tid: String) -> bool:
	return unlocked_toppings.has(tid)

func ramen_unlock_cost(rid: String) -> int:
	return int(RAMEN_UNLOCK.get(rid, 0))

func topping_unlock_cost(tid: String) -> int:
	return int(TOPPING_UNLOCK.get(tid, 0))

func snapshot() -> Dictionary:
	return {
		"coins": coins,
		"total_earned": total_earned,
		"served": served,
		"rating": get_rating(),
		"rating_count": rating_count,
		"level": level,
		"next_exp": next_level_exp(),
		"unlocked_ramen": unlocked_ramen,
		"unlocked_toppings": unlocked_toppings,
		"codex": codex,
		"orders": orders,
	}

# ─────────────────────────── 주문 루프 ───────────────────────────

func _process(delta: float) -> void:
	var dirty := false
	for i in range(orders.size() - 1, -1, -1):
		var o: Dictionary = orders[i]
		o["left"] = float(o["left"]) - delta
		if float(o["left"]) <= 0.0:
			orders.remove_at(i)
			_add_rating(1.5)
			order_expired.emit(o)
			dirty = true

	if orders.size() < max_orders():
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_order()
			_spawn_timer = maxf(16.0, 32.0 - float(level) * 2.2) + randf_range(-4.0, 6.0)
			dirty = true

	_emit_accum += delta
	if dirty or _emit_accum >= 0.5:
		_emit_accum = 0.0
		_emit()

	if _save_dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_save_dirty = false
			_save()

func _spawn_order() -> void:
	var rid: String = unlocked_ramen[randi() % unlocked_ramen.size()]
	var r := RamenCatalog.get_ramen(rid)
	var wants: Array = []
	if randf() < 0.65 and not unlocked_toppings.is_empty():
		wants.append(unlocked_toppings[randi() % unlocked_toppings.size()])
		if level >= 3 and randf() < 0.35 and unlocked_toppings.size() > 1:
			var t2: String = unlocked_toppings[randi() % unlocked_toppings.size()]
			if not wants.has(t2):
				wants.append(t2)
	var water := ""
	if level >= 2 and randf() < 0.3 and not bool(r.get("dry", false)):
		water = ["firm", "standard", "broth"][randi() % 3]
	var patience := maxf(110.0, 170.0 - float(level) * 7.0)
	var used_names: Array = []
	for o in orders:
		used_names.append(o["customer"])
	var cname: String = CUSTOMERS[randi() % CUSTOMERS.size()]
	for _i in range(6):
		if not used_names.has(cname):
			break
		cname = CUSTOMERS[randi() % CUSTOMERS.size()]
	var order := {
		"id": _next_order_id,
		"customer": cname,
		"ramen_id": rid,
		"ramen_name": r["name"],
		"toppings": wants,
		"water": water,
		"left": patience,
		"patience": patience,
		"line": ORDER_LINES[randi() % ORDER_LINES.size()] % r["name"],
	}
	_next_order_id += 1
	orders.append(order)
	order_added.emit(order)

func describe_order(o: Dictionary) -> String:
	var parts: Array = [str(o["ramen_name"])]
	for tid in o["toppings"]:
		parts.append(str(RamenCatalog.get_topping(tid).get("name", tid)))
	var s := " + ".join(parts)
	if str(o["water"]) != "":
		s += " (%s)" % str(RamenCatalog.get_water_mode(o["water"]).get("name", ""))
	return s

## 완성된 라면에 가장 잘 맞는 주문과 예상 보상을 계산 (모달 표시용, 상태 변경 없음)
func preview_serve(report: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1.0
	for o in orders:
		if str(o["ramen_id"]) != str(report["ramen_id"]):
			continue
		var m := _match_info(o, report)
		var s := float(m["topping_hit"]) * 2.0 + (1.0 if m["water_ok"] else 0.0) - float(o["left"]) / 1000.0
		if s > best_score:
			best_score = s
			best = {"order": o, "match": m}
	if best.is_empty():
		return {"has_order": false, "coins": _walkin_coins(report)}
	var reward := _order_reward(best["order"], report, best["match"])
	reward["has_order"] = true
	reward["order"] = best["order"]
	reward["match"] = best["match"]
	return reward

func _match_info(o: Dictionary, report: Dictionary) -> Dictionary:
	var got: Array = report.get("topping_ids", [])
	var hit := 0
	var missing: Array = []
	for tid in o["toppings"]:
		if got.has(tid):
			hit += 1
		else:
			missing.append(str(RamenCatalog.get_topping(tid).get("name", tid)))
	var water_ok := str(o["water"]) == "" or str(o["water"]) == str(report.get("water_id", ""))
	return {"topping_hit": hit, "topping_need": o["toppings"].size(), "missing": missing, "water_ok": water_ok}

func _order_reward(o: Dictionary, report: Dictionary, m: Dictionary) -> Dictionary:
	var grade: String = report["grade"]
	var price := int(RAMEN_PRICE.get(str(o["ramen_id"]), 40))
	var base := int(round(price * float(GRADE_MULT.get(grade, 1.0))))
	var tip := 0
	tip += int(m["topping_hit"]) * 8
	if str(o["water"]) != "" and m["water_ok"]:
		tip += 6
	var speed_ratio := clampf(float(o["left"]) / float(o["patience"]), 0.0, 1.0)
	tip += int(round(speed_ratio * 14.0))
	var stars := float(GRADE_STARS.get(grade, 3.0))
	stars -= float(int(m["topping_need"]) - int(m["topping_hit"])) * 0.8
	if not m["water_ok"]:
		stars -= 0.5
	stars = clampf(stars, 1.0, 5.0)
	return {"coins": base + tip, "base": base, "tip": tip, "stars": stars}

func _walkin_coins(report: Dictionary) -> int:
	var price := int(RAMEN_PRICE.get(str(report["ramen_id"]), 40))
	return int(round(price * 0.5 * float(GRADE_MULT.get(str(report["grade"]), 1.0))))

## 주문 손님에게 서빙 (상태 변경). 반환: 실제 보상 정보
func serve(report: Dictionary) -> Dictionary:
	var pv := preview_serve(report)
	if not pv["has_order"]:
		return sell_walkin(report)
	var o: Dictionary = pv["order"]
	orders.erase(o)
	served += 1
	_add_coins(int(pv["coins"]))
	_add_rating(float(pv["stars"]))
	_mark_dirty()
	_emit()
	return pv

## 주문이 없을 때 진열대 판매 (반값)
func sell_walkin(report: Dictionary) -> Dictionary:
	var c := _walkin_coins(report)
	_add_coins(c)
	_mark_dirty()
	_emit()
	return {"has_order": false, "coins": c}

func record_cooked(report: Dictionary) -> bool:
	var rid := str(report["ramen_id"])
	var entry: Dictionary = codex.get(rid, {"count": 0, "best": 0, "grade": ""})
	var first := int(entry["count"]) == 0
	entry["count"] = int(entry["count"]) + 1
	if int(report["total_score"]) > int(entry["best"]):
		entry["best"] = int(report["total_score"])
		entry["grade"] = str(report["grade"])
	codex[rid] = entry
	_mark_dirty()
	_emit()
	return first

func try_unlock_ramen(rid: String) -> Dictionary:
	if unlocked_ramen.has(rid):
		return {"ok": true, "already": true}
	var cost := ramen_unlock_cost(rid)
	if coins < cost:
		return {"ok": false, "need": cost - coins}
	coins -= cost
	unlocked_ramen.append(rid)
	_mark_dirty()
	_emit()
	return {"ok": true, "cost": cost}

func try_unlock_topping(tid: String) -> Dictionary:
	if unlocked_toppings.has(tid):
		return {"ok": true, "already": true}
	var cost := topping_unlock_cost(tid)
	if coins < cost:
		return {"ok": false, "need": cost - coins}
	coins -= cost
	unlocked_toppings.append(tid)
	_mark_dirty()
	_emit()
	return {"ok": true, "cost": cost}

func _add_coins(n: int) -> void:
	coins += n
	total_earned += n
	while level < LEVEL_EXP.size() and total_earned >= int(LEVEL_EXP[level]):
		level += 1
		level_up.emit(level)

func _add_rating(stars: float) -> void:
	rating_sum += stars
	rating_count += 1
	_mark_dirty()

func _emit() -> void:
	changed.emit(snapshot())

# ─────────────────────────── 저장/불러오기 ───────────────────────────

func _mark_dirty() -> void:
	_save_dirty = true
	_save_timer = 0.6

func _save() -> void:
	var data := {
		"v": SAVE_VERSION,
		"coins": coins,
		"total_earned": total_earned,
		"served": served,
		"rating_sum": rating_sum,
		"rating_count": rating_count,
		"unlocked_ramen": unlocked_ramen,
		"unlocked_toppings": unlocked_toppings,
		"codex": codex,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	coins = int(d.get("coins", coins))
	total_earned = int(d.get("total_earned", 0))
	served = int(d.get("served", 0))
	rating_sum = float(d.get("rating_sum", 0.0))
	rating_count = int(d.get("rating_count", 0))
	var ur = d.get("unlocked_ramen", [])
	if typeof(ur) == TYPE_ARRAY and not ur.is_empty():
		unlocked_ramen = []
		for x in ur:
			if str(RamenCatalog.get_ramen(str(x))["id"]) == str(x):
				unlocked_ramen.append(str(x))
	var ut = d.get("unlocked_toppings", [])
	if typeof(ut) == TYPE_ARRAY and not ut.is_empty():
		unlocked_toppings = []
		for x in ut:
			if str(RamenCatalog.get_topping(str(x))["id"]) == str(x):
				unlocked_toppings.append(str(x))
	var cx = d.get("codex", {})
	if typeof(cx) == TYPE_DICTIONARY:
		codex = cx
	level = 1
	while level < LEVEL_EXP.size() and total_earned >= int(LEVEL_EXP[level]):
		level += 1

func reset_progress() -> void:
	coins = 60
	total_earned = 0
	served = 0
	rating_sum = 0.0
	rating_count = 0
	level = 1
	unlocked_ramen = START_RAMEN.duplicate()
	unlocked_toppings = START_TOPPINGS.duplicate()
	codex = {}
	orders.clear()
	_spawn_timer = 5.0
	_save()
	_emit()
