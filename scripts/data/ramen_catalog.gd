class_name RamenCatalog
extends RefCounted

## 보글보글 라면가게 12종 라면, 8종 토핑, 물량 3종 단일 데이터 테이블

const WATER_MODES := [
	{
		"id": "firm",
		"name": "꼬들파",
		"ml": 480,
		"fill_ratio": 0.42,
		"desc": "국물 농축 · 면 탄력 +15%",
		"noodle_bonus": 15,
		"broth_bonus": 5,
	},
	{
		"id": "standard",
		"name": "정석파",
		"ml": 550,
		"fill_ratio": 0.54,
		"desc": "표준 황금 밸런스",
		"noodle_bonus": 10,
		"broth_bonus": 10,
	},
	{
		"id": "broth",
		"name": "국물파",
		"ml": 620,
		"fill_ratio": 0.66,
		"desc": "시원한 국물 · 파/숙주 시너지 +15%",
		"noodle_bonus": 5,
		"broth_bonus": 15,
	},
]

const RAMEN_MENU := [
	{
		"id": "bulkkeun",
		"name": "불끈라면",
		"desc": "얼큰한 소고기 국물",
		"cook_time": 22.0,
		"dry": false,
		"pack_color": Color(0.86, 0.16, 0.14),
		"broth_color": Color(0.76, 0.17, 0.08, 0.92),
		"noodle_color": Color(0.96, 0.84, 0.48),
		"noodle_round": false,
		"spicy": 3,
	},
	{
		"id": "bulkkeun_black",
		"name": "불끈라면 흑기사",
		"desc": "진한 사골 매운 국물",
		"cook_time": 24.0,
		"dry": false,
		"pack_color": Color(0.18, 0.15, 0.16),
		"broth_color": Color(0.56, 0.16, 0.09, 0.94),
		"noodle_color": Color(0.95, 0.82, 0.46),
		"noodle_round": false,
		"spicy": 3,
	},
	{
		"id": "bulkkeun_red",
		"name": "불끈라면 더화끈",
		"desc": "화끈하게 매운 국물",
		"cook_time": 22.0,
		"dry": false,
		"pack_color": Color(0.68, 0.06, 0.08),
		"broth_color": Color(0.66, 0.07, 0.05, 0.95),
		"noodle_color": Color(0.96, 0.78, 0.42),
		"noodle_round": false,
		"spicy": 5,
	},
	{
		"id": "tongtong",
		"name": "통통다람쥐",
		"desc": "굵은 면과 다시마 해물 국물",
		"cook_time": 26.0,
		"dry": false,
		"pack_color": Color(0.84, 0.35, 0.12),
		"broth_color": Color(0.72, 0.25, 0.10, 0.92),
		"noodle_color": Color(0.97, 0.86, 0.54),
		"noodle_round": true,
		"spicy": 2,
	},
	{
		"id": "jjajang",
		"name": "짜장대장",
		"desc": "달콤 짭짤 볶음 짜장",
		"cook_time": 25.0,
		"dry": true,
		"pack_color": Color(0.28, 0.18, 0.10),
		"broth_color": Color(0.17, 0.10, 0.06, 0.98),
		"noodle_color": Color(0.45, 0.30, 0.18),
		"noodle_round": true,
		"spicy": 0,
	},
	{
		"id": "sigol",
		"name": "시골장터면",
		"desc": "구수한 된장 국물",
		"cook_time": 20.0,
		"dry": false,
		"pack_color": Color(0.72, 0.48, 0.18),
		"broth_color": Color(0.68, 0.43, 0.16, 0.92),
		"noodle_color": Color(0.95, 0.85, 0.52),
		"noodle_round": false,
		"spicy": 1,
	},
	{
		"id": "muneo",
		"name": "문어짬뽕",
		"desc": "불향 나는 해물 짬뽕 국물",
		"cook_time": 23.0,
		"dry": false,
		"pack_color": Color(0.76, 0.14, 0.22),
		"broth_color": Color(0.74, 0.14, 0.08, 0.94),
		"noodle_color": Color(0.96, 0.84, 0.50),
		"noodle_round": false,
		"spicy": 4,
	},
	{
		"id": "gomtang",
		"name": "뽀얀곰탕면",
		"desc": "뽀얗고 담백한 사골 국물",
		"cook_time": 20.0,
		"dry": false,
		"pack_color": Color(0.84, 0.78, 0.66),
		"broth_color": Color(0.92, 0.88, 0.76, 0.95),
		"noodle_color": Color(0.98, 0.90, 0.64),
		"noodle_round": false,
		"spicy": 0,
	},
	{
		"id": "musong",
		"name": "무송송면",
		"desc": "무와 파로 시원한 국물",
		"cook_time": 22.0,
		"dry": false,
		"pack_color": Color(0.24, 0.62, 0.44),
		"broth_color": Color(0.82, 0.56, 0.24, 0.88),
		"noodle_color": Color(0.96, 0.86, 0.54),
		"noodle_round": false,
		"spicy": 1,
	},
	{
		"id": "kimchi_cup",
		"name": "김치왕사발",
		"desc": "새콤 칼칼한 김치 국물",
		"cook_time": 18.0,
		"dry": false,
		"pack_color": Color(0.90, 0.28, 0.20),
		"broth_color": Color(0.82, 0.24, 0.12, 0.92),
		"noodle_color": Color(0.95, 0.84, 0.50),
		"noodle_round": true,
		"spicy": 3,
	},
	{
		"id": "bibim",
		"name": "배시시비빔면",
		"desc": "매콤달콤 비빔면",
		"cook_time": 20.0,
		"dry": true,
		"pack_color": Color(0.18, 0.46, 0.80),
		"broth_color": Color(0.76, 0.16, 0.10, 0.96),
		"noodle_color": Color(0.86, 0.34, 0.20),
		"noodle_round": false,
		"spicy": 3,
	},
	{
		"id": "jjatong",
		"name": "짜통구리",
		"desc": "짜장대장 + 통통다람쥐 꿀조합",
		"cook_time": 28.0,
		"dry": true,
		"pack_color": Color(0.46, 0.22, 0.12),
		"broth_color": Color(0.28, 0.13, 0.07, 0.97),
		"noodle_color": Color(0.56, 0.34, 0.20),
		"noodle_round": true,
		"spicy": 2,
	},
]

## recommended_min / recommended_max 는 cook_progress (0.0 ~ 1.0) 기준
## 1.0 이상은 조리 완료 후(마무리) 권장
const TOPPINGS := [
	{
		"id": "top_leek",
		"name": "대파",
		"hint": "끓기 직전 ~ 마무리",
		"min_t": 0.15,
		"max_t": 1.15,
		"color": Color(0.24, 0.72, 0.28),
		"synergy": "시원함 + 감칠맛 UP",
		"score": 10,
	},
	{
		"id": "top_sprout",
		"name": "숙주",
		"hint": "면 익기 5초 전",
		"min_t": 0.60,
		"max_t": 1.05,
		"color": Color(0.95, 0.93, 0.80),
		"synergy": "아삭한 식감 & 해장 UP",
		"score": 10,
	},
	{
		"id": "top_pepper",
		"name": "청양고추",
		"hint": "끓는 중반",
		"min_t": 0.30,
		"max_t": 0.85,
		"color": Color(0.16, 0.56, 0.18),
		"synergy": "칼칼한 매운맛 부스트",
		"score": 10,
	},
	{
		"id": "top_garlic",
		"name": "다진마늘",
		"hint": "끓기 시작할 때",
		"min_t": 0.05,
		"max_t": 0.55,
		"color": Color(0.94, 0.88, 0.62),
		"synergy": "깊은 감칠맛 +20%",
		"score": 12,
	},
	{
		"id": "top_pepper_powder",
		"name": "후추",
		"hint": "불 끄기 직전",
		"min_t": 0.78,
		"max_t": 1.25,
		"color": Color(0.22, 0.20, 0.19),
		"synergy": "알싸한 풍미 마무리",
		"score": 8,
	},
	{
		"id": "top_sesame_oil",
		"name": "참기름",
		"hint": "조리 완료 후 마무리",
		"min_t": 0.88,
		"max_t": 1.35,
		"color": Color(0.88, 0.66, 0.14),
		"synergy": "고소함 극대화",
		"score": 10,
	},
	{
		"id": "top_soy_sauce",
		"name": "간장",
		"hint": "끓이는 중반",
		"min_t": 0.20,
		"max_t": 0.75,
		"color": Color(0.24, 0.12, 0.06),
		"synergy": "감칠맛 간 조절",
		"score": 8,
	},
	{
		"id": "top_egg",
		"name": "계란",
		"hint": "남은 시간 8초 ~ 마무리",
		"min_t": 0.58,
		"max_t": 1.08,
		"color": Color(1.0, 0.74, 0.12),
		"synergy": "부드러운 반숙 고소함",
		"score": 14,
	},
]

static func get_ramen(ramen_id: String) -> Dictionary:
	for item in RAMEN_MENU:
		if item["id"] == ramen_id:
			return item
	return RAMEN_MENU[0]

static func get_water_mode(mode_id: String) -> Dictionary:
	for item in WATER_MODES:
		if item["id"] == mode_id:
			return item
	return WATER_MODES[1]

static func get_topping(topping_id: String) -> Dictionary:
	for item in TOPPINGS:
		if item["id"] == topping_id:
			return item
	return TOPPINGS[0]
