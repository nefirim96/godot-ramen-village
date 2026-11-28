class_name VillageZones
extends Node3D

## 2단계 확장 구역:
## - 동쪽: 대형 실내 네온 오락실 (오락기 8대 + 스툴 + 인형뽑기 2대 + 동전교환기)
## - 서쪽: 대형 실내 라면마을 아울렛 (4면 실사 팝업 매장 7곳 + 내 가게 1곳 + 푸드코트 3곳 + 메뉴 시식)
## - 남쪽: 보글보글 공원 (연못·다리·분수·벤치·대형 라면 조형물)

const MY_SHOP_SAVE_PATH := "user://my_shop.json"

var arcade_machines: Array[Dictionary] = []
var outlet_booths: Array[Dictionary] = []
var my_shop_pos: Vector3 = Vector3(-25.0, 0.0, 14.0)
var stair_1f_pos: Vector3 = Vector3(-30.0, 0.0, -17.0)
var stair_2f_pos: Vector3 = Vector3(-30.0, 4.6, -17.0)

var _font: Font
var _arcade_roof: Node3D
var _outlet_roof: Node3D
var _outlet_2f_group: Node3D
var _outlet_north_z: float = -49.0
var _ferris_wheel: Node3D
var _carousel: Node3D
var _drop_ring: MeshInstance3D
var _duck_fleet: Node3D
var _fountain_jet: MeshInstance3D
var _ride_time: float = 0.0
var _q_cache: Dictionary = {}
var _my_shop_sign_label: Label3D
var _my_shop_desc_label: Label3D
var _my_shop_sign_mat: StandardMaterial3D
var _my_shop_room_id: String = "A-8"
var _my_shop_data: Dictionary = {
	"name": "내 가게 입점 자리 (빈 자리)",
	"category": "예시 · 미리보기",
	"desc": "[E] 키를 눌러 내 가게를 꾸며 보세요!",
	"benefit": "브라우저에 미리보기 저장",
	"color_idx": 0,
}

const SIGN_COLORS := [
	Color(0.20, 0.56, 0.44),
	Color(0.86, 0.28, 0.24),
	Color(0.24, 0.48, 0.86),
	Color(0.88, 0.62, 0.18),
	Color(0.46, 0.28, 0.72),
]

func setup(world: VillageWorld) -> void:
	_font = load("res://assets/fonts/NotoSansKR.ttf")
	_build_indoor_arcade(world)
	_build_park_zone(world)
	_build_indoor_outlet_mall(world)
	_load_my_shop()

func _process(delta: float) -> void:
	_ride_time += delta
	if _ferris_wheel:
		_ferris_wheel.rotation.z += delta * 0.28
	if _carousel:
		_carousel.rotation.y += delta * 0.72
	if _duck_fleet:
		_duck_fleet.rotation.y += delta * 0.14
	if _fountain_jet:
		_fountain_jet.scale.y = 0.86 + sin(_ride_time * 3.8) * 0.15
	if _drop_ring:
		# 자이로드롭: 천천히 올라갔다가 부드럽게 하강
		var cyc := fmod(_ride_time * 0.24, 1.0)
		var h := 0.0
		if cyc < 0.65:
			h = (cyc / 0.65)
		elif cyc < 0.78:
			h = 1.0
		else:
			var t := (cyc - 0.78) / 0.22
			h = 1.0 - t * t
		_drop_ring.position.y = 1.6 + h * 7.8

## 정적 병합 시 건드리면 안 되는 노드: 토글되는 그룹(별도로 내부만 병합)과 애니메이션 메쉬
func get_toggle_groups() -> Array:
	var out: Array = []
	for n in [_arcade_roof, _outlet_roof, _outlet_2f_group, _ferris_wheel, _carousel, _duck_fleet]:
		if n:
			out.append(n)
	return out

## 런타임에 색이 바뀌는 머티리얼 (병합 시 다른 머티리얼과 통합 금지)
func get_runtime_materials() -> Array:
	return [_my_shop_sign_mat] if _my_shop_sign_mat else []

func get_animated_nodes() -> Array:
	var out: Array = []
	for n in [_drop_ring, _fountain_jet]:
		if n:
			out.append(n)
	return out

func update_indoor_roofs(player_pos: Vector3, cam_pos: Vector3) -> void:
	if _arcade_roof:
		var in_arc := (player_pos.x > 17.5 and player_pos.z > -7.0 and player_pos.z < 17.0) or cam_pos.x > 17.5
		_arcade_roof.visible = not in_arc
	if _outlet_roof:
		var in_out := (player_pos.x < -18.5 and player_pos.z < 10.8 and player_pos.z > _outlet_north_z - 1.0) or (cam_pos.x < -18.5 and cam_pos.z < 11.5)
		_outlet_roof.visible = not in_out
	if _outlet_2f_group:
		# 1층에 있을 때는 2층 바닥/벽을 숨겨 시야 확보, 2층(y>=2.2)으로 올라오면 2층 전체 표시!
		var on_2f := player_pos.y >= 2.2
		_outlet_2f_group.visible = on_2f or (not (player_pos.x < -18.5 and player_pos.z < 10.8 and player_pos.z > _outlet_north_z - 1.0))

func _mat(col: Color, rough: float = 0.72, metal: float = 0.0, emission_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emission_e > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission_e
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if maxf(size.x, maxf(size.y, size.z)) < 3.5:
		mi.visibility_range_end = 30.0
		mi.visibility_range_end_margin = 2.5
	if parent:
		parent.add_child(mi)
	else:
		add_child(mi)
	return mi

func _quad(size: Vector2, pos: Vector3, rot_y: float, tex: Texture2D, rough: float = 0.42) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.position = pos
	mi.rotation.y = rot_y
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = rough
	mi.material_override = m
	add_child(mi)
	return mi

func _label(text: String, pos: Vector3, rot_y: float = 0.0, size: int = 34, col: Color = Color(1.0, 0.96, 0.88), px: float = 0.008, parent: Node = null) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation.y = rot_y
	lbl.font = _font
	lbl.font_size = size
	lbl.outline_size = 9
	lbl.outline_modulate = Color(0.08, 0.08, 0.12)
	lbl.modulate = col
	lbl.pixel_size = px
	lbl.visibility_range_end = 24.0
	lbl.visibility_range_end_margin = 2.0
	if parent:
		parent.add_child(lbl)
	else:
		add_child(lbl)
	return lbl

# ==============================================================================
# 1. 동쪽: 대형 실내 네온 오락실 (x: +18 ~ +36, z: -6 ~ +16, 18m x 22m)
# ==============================================================================
func _build_indoor_arcade(world: VillageWorld) -> void:
	var floor_m := _mat(Color(0.13, 0.11, 0.21), 0.50)
	var carpet_strip := _mat(Color(0.22, 0.14, 0.36), 0.72)
	var wall_m := _mat(Color(0.16, 0.14, 0.26), 0.65)
	var neon_pink := _mat(Color(0.98, 0.24, 0.68), 0.20, 0.0, 1.1)
	var neon_cyan := _mat(Color(0.18, 0.88, 0.98), 0.20, 0.0, 1.1)
	var neon_gold := _mat(Color(1.0, 0.80, 0.22), 0.25, 0.0, 0.9)

	# 실내 바닥 (y=+0.006, 발 파묻힘 없음!) + 중앙 네온 카펫 러너
	_box(Vector3(18.0, 0.12, 22.0), Vector3(27.0, -0.054, 5.0), floor_m)
	_box(Vector3(14.0, 0.012, 4.2), Vector3(27.0, 0.012, 5.0), carpet_strip)

	# 북/남/동 외벽 + 서쪽 입구 벽 (가운데 8m 넓은 출입구)
	_box(Vector3(18.0, 4.8, 0.35), Vector3(27.0, 2.4, -6.0), wall_m)
	_box(Vector3(18.0, 4.8, 0.35), Vector3(27.0, 2.4, 16.0), wall_m)
	_box(Vector3(0.35, 4.8, 22.0), Vector3(36.0, 2.4, 5.0), wall_m)
	_box(Vector3(0.35, 4.8, 7.0), Vector3(18.0, 2.4, -2.5), wall_m)
	_box(Vector3(0.35, 4.8, 7.0), Vector3(18.0, 2.4, 12.5), wall_m)
	world.add_zone_collider(27.0, -6.0, 18.4, 0.6)
	world.add_zone_collider(27.0, 16.0, 18.4, 0.6)
	world.add_zone_collider(36.0, 5.0, 0.6, 22.4)
	world.add_zone_collider(18.0, -2.5, 0.6, 7.2)
	world.add_zone_collider(18.0, 12.5, 0.6, 7.2)

	# 벽면 네온 스트립 라인
	_box(Vector3(17.2, 0.12, 0.08), Vector3(27.0, 3.8, -5.78), neon_cyan)
	_box(Vector3(17.2, 0.12, 0.08), Vector3(27.0, 3.8, 15.78), neon_pink)
	_box(Vector3(0.08, 0.12, 21.2), Vector3(35.78, 3.8, 5.0), neon_gold)

	# 입구 대형 네온 간판 + 자동 숨김 지붕
	_box(Vector3(0.35, 1.15, 10.5), Vector3(17.9, 4.6, 5.0), _mat(Color(0.12, 0.10, 0.18), 0.4))
	_label("라면마을 아케이드 게임방 · ARCADE", Vector3(17.68, 4.6, 5.0), -PI * 0.5, 48, Color(1.0, 0.90, 0.48), 0.009)
	_arcade_roof = Node3D.new()
	add_child(_arcade_roof)
	_box(Vector3(18.6, 0.36, 22.6), Vector3(27.0, 4.95, 5.0), _mat(Color(0.14, 0.12, 0.24), 0.6), 0.0, _arcade_roof)

	# 실내 네온 조명 2개
	for lp in [Vector3(24.0, 4.0, 5.0), Vector3(31.0, 4.0, 5.0)]:
		var l := OmniLight3D.new()
		l.position = lp; l.omni_range = 14.0; l.light_color = Color(0.84, 0.78, 1.0); l.light_energy = 1.25
		l.distance_fade_enabled = true; l.distance_fade_begin = 22.0; l.distance_fade_length = 6.0
		add_child(l)

	# 북쪽 벽 4대 + 남쪽 벽 3대 = 총 7대 리얼 아케이드 허브 연동 오락기 (16:9 와이드 무짤림 화면!)
	# (미사용 인형뽑기·동전교환기·코드페이 제외)
	var north_games := [
		{"name": "블러드 렐름", "url": "https://arcai.kro.kr/bloodrealm/", "img": "bloodrealm.jpg", "col": Color(0.88, 0.22, 0.26)},
		{"name": "캐치마인드", "url": "https://arcai.kro.kr", "img": "catchmind.jpg", "col": Color(1.0, 0.48, 0.72)},
		{"name": "전설의 만두장인", "url": "https://arcai.kro.kr", "img": "mandu.jpg", "col": Color(0.98, 0.76, 0.20)},
		{"name": "로드뷰 퀴즈 배틀", "url": "https://arcai.kro.kr/roadview/", "img": "roadview.jpg", "col": Color(0.22, 0.68, 0.98)},
	]
	var south_games := [
		{"name": "생존 대피소 TRPG", "url": "https://arcai.kro.kr", "img": "trpg.jpg", "col": Color(0.76, 0.36, 0.96)},
		{"name": "줄다리기 배틀", "url": "https://arcai.kro.kr", "img": "tugwar.jpg", "col": Color(0.96, 0.42, 0.20)},
		{"name": "머지 아케이드", "url": "https://arcai.kro.kr", "img": "merge.jpg", "col": Color(0.28, 0.86, 0.52)},
	]

	for i in range(north_games.size()):
		var gx := 21.2 + i * 3.8
		_build_arcade_cabinet(world, Vector3(gx, 0.0, -4.4), 0.0, north_games[i])
	for i in range(south_games.size()):
		var gx := 22.8 + i * 4.2
		_build_arcade_cabinet(world, Vector3(gx, 0.0, 14.4), PI, south_games[i])

func _build_arcade_cabinet(world: VillageWorld, pos: Vector3, rot_y: float, g: Dictionary) -> void:
	var cab := Node3D.new()
	cab.position = pos
	cab.rotation.y = rot_y
	add_child(cab)

	var body_m := _mat(Color(0.14, 0.15, 0.22), 0.42)
	var trim_m := _mat(g["col"], 0.25, 0.0, 0.85)
	_box(Vector3(1.42, 2.15, 1.15), Vector3(0, 1.08, 0), body_m, 0.0, cab)
	# 상단 마퀴 간판 + 16:9 와이드 CRT 베젤 + 무짤림 실제 게임 화면(QuadMesh 1:1 풀 UV!)
	_box(Vector3(1.28, 0.30, 0.06), Vector3(0, 1.98, 0.58), trim_m, 0.0, cab)
	_box(Vector3(1.22, 0.74, 0.04), Vector3(0, 1.42, 0.57), _mat(Color(0.05, 0.06, 0.09), 0.4), 0.0, cab)
	var scr := MeshInstance3D.new()
	var sqm := QuadMesh.new()
	sqm.size = Vector2(1.14, 0.64)
	scr.mesh = sqm
	scr.position = Vector3(0, 1.42, 0.60)
	var img_path := "res://assets/arcade/%s" % g.get("img", "")
	if ResourceLoader.exists(img_path):
		var tex: Texture2D = load(img_path)
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = tex
		sm.emission_enabled = true
		sm.emission_texture = tex
		sm.emission_energy_multiplier = 0.72
		sm.roughness = 0.18
		scr.material_override = sm
	else:
		scr.material_override = trim_m
	cab.add_child(scr)
	# 컨트롤 데크 + 조이스틱 + 컬러 버튼 3개
	_box(Vector3(1.30, 0.14, 0.48), Vector3(0, 0.92, 0.72), _mat(Color(0.22, 0.22, 0.28), 0.5), 0.0, cab)
	_box(Vector3(0.05, 0.14, 0.05), Vector3(-0.32, 1.05, 0.74), _mat(Color(0.95, 0.2, 0.2), 0.3), 0.0, cab)
	for bi in range(3):
		_box(Vector3(0.07, 0.04, 0.07), Vector3(0.05 + bi * 0.14, 1.01, 0.74), _mat(Color(1.0, 0.85, 0.2), 0.3), 0.0, cab)

	# 앞쪽 빨간 가죽 오락실 스툴(의자)
	var stool := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.26; sc.bottom_radius = 0.26; sc.height = 0.10; sc.radial_segments = 14
	stool.mesh = sc; stool.position = Vector3(0, 0.48, 1.48)
	stool.material_override = _mat(Color(0.84, 0.18, 0.20), 0.45)
	cab.add_child(stool)
	var sleg := MeshInstance3D.new()
	var slc := CylinderMesh.new()
	slc.top_radius = 0.05; slc.bottom_radius = 0.18; slc.height = 0.46; slc.radial_segments = 10
	sleg.mesh = slc; sleg.position = Vector3(0, 0.23, 1.48)
	sleg.material_override = _mat(Color(0.75, 0.78, 0.82), 0.25, 0.75)
	cab.add_child(sleg)

	var front_dir := Vector3(sin(rot_y), 0.0, cos(rot_y))
	_label(g["name"], pos + Vector3(0, 2.42, 0) + front_dir * 0.55, rot_y, 26, Color(1.0, 0.96, 0.82), 0.0068)
	world.add_zone_collider(pos.x, pos.z, 1.45, 1.35)

	arcade_machines.append({
		"pos": pos + front_dir * 1.85,
		"name": g["name"],
		"url": g["url"],
	})

# ==============================================================================
# 2. 서쪽: 대형 실내 라면마을 아울렛 (x: -41 ~ -19, 남쪽 입구 z=+10 → 북쪽 -Z로 길게 확장!)
#    1층 전체 A동 통일 (A-1 ~ A-8 현재 운영, A-9 ~ A-20 북측 자동 확장, 추후 2F B동 예정)
#    아래 입구에서 위로 걸어 올라가며 좌측(홀수 A-1,3,5,7) / 우측(짝수 A-2,4,6,8) 매장 탐방!
# ==============================================================================
const OUTLET_CENTER_X := -30.0
const OUTLET_SOUTH_Z := 10.0
const OUTLET_SLOT_STEP := 5.6
const OUTLET_FLOOR_H := 4.6

const OUTLET_ROOMS := [
	# 좌측(서쪽 라인, 홀수 A-1, A-3, A-5, A-7): 동쪽(+X) 중앙 통로를 바라봄 — 실제 사진과 1:1 매칭!
	{
		"room_id": "A-1", "side": "L", "slot": 0, "theme": "ramen_izakaya",
		"img": "booth_1.jpg", "name": "연남동 차슈라멘 본점", "menu": "파송송 차슈라멘", "desc": "반숙계란 무료 토핑",
		"col": Color(0.82, 0.22, 0.12),
		"wall_col": Color(0.28, 0.20, 0.15), "floor_col": Color(0.42, 0.30, 0.20),
		"sign_col": Color(0.68, 0.16, 0.14), "awning_col": Color(0.76, 0.18, 0.16),
	},
	{
		"room_id": "A-3", "side": "L", "slot": 1, "theme": "pocha_retro",
		"img": "booth_2.jpg", "name": "레트로 감성 포장마차", "menu": "양은냄비 라면·떡볶이", "desc": "어묵국물 무한 리필",
		"col": Color(0.90, 0.26, 0.14),
		"wall_col": Color(0.96, 0.86, 0.72), "floor_col": Color(0.54, 0.48, 0.42),
		"sign_col": Color(0.86, 0.32, 0.14), "awning_col": Color(0.92, 0.38, 0.14),
	},
	{
		"room_id": "A-5", "side": "L", "slot": 2, "theme": "bungeoppang_shop",
		"img": "booth_s3.jpg", "name": "황금 바삭 붕어빵", "menu": "팥·슈크림 붕어빵", "desc": "3마리 2,000원 특가",
		"col": Color(0.86, 0.56, 0.20),
		"wall_col": Color(0.96, 0.90, 0.78), "floor_col": Color(0.78, 0.64, 0.46),
		"sign_col": Color(0.74, 0.42, 0.14), "awning_col": Color(0.86, 0.52, 0.18),
	},
	# (A-7 파스텔 팬시 소품샵은 입점 준비중 슬롯으로 복원!)
	# 우측(동쪽 라인, 짝수 A-2, A-4, A-6 + A-8 내 가게): 서쪽(-X) 중앙 통로를 바라봄 — 실제 사진과 1:1 매칭!
	{
		"room_id": "A-2", "side": "R", "slot": 0, "theme": "roastery_cafe",
		"img": "booth_s5.jpg", "name": "홍대 로스터리 카페", "menu": "스페셜 라떼 & 쿠키", "desc": "아메리카노 500원 할인",
		"col": Color(0.46, 0.28, 0.16),
		"wall_col": Color(0.36, 0.25, 0.19), "floor_col": Color(0.52, 0.38, 0.28),
		"sign_col": Color(0.16, 0.36, 0.28), "awning_col": Color(0.20, 0.42, 0.32),
	},
	{
		"room_id": "A-4", "side": "R", "slot": 1, "theme": "tteokbokki_shop",
		"img": "booth_s4.jpg", "name": "신당동 즉석 떡볶이", "menu": "즉석 철판 떡볶이", "desc": "삶은계란·어묵 듬뿍",
		"col": Color(0.88, 0.18, 0.12),
		"wall_col": Color(0.96, 0.92, 0.84), "floor_col": Color(0.62, 0.58, 0.54),
		"sign_col": Color(0.82, 0.18, 0.16), "awning_col": Color(0.90, 0.26, 0.20),
	},
	{
		"room_id": "A-6", "side": "R", "slot": 2, "theme": "flower_boutique",
		"img": "booth_s6.jpg", "name": "라면마을 플라워 샵", "menu": "튤립·장미 미니 꽃다발", "desc": "생화 원데이 예약 가능",
		"col": Color(0.94, 0.46, 0.62),
		"wall_col": Color(0.94, 0.97, 0.94), "floor_col": Color(0.76, 0.72, 0.64),
		"sign_col": Color(0.26, 0.54, 0.38), "awning_col": Color(0.36, 0.64, 0.46),
	},
]

func _build_indoor_outlet_mall(world: VillageWorld) -> void:
	# 1층 A-1~A-20 (10열 × 양쪽 = 20개 매장) + 중앙 2층 계단 + 2층 B-1~B-20 (20개 입점 준비중)!
	var num_slots := 10
	var mall_len := float(num_slots) * OUTLET_SLOT_STEP + 3.0
	var north_z := OUTLET_SOUTH_Z - mall_len
	_outlet_north_z = north_z
	var mid_z := (OUTLET_SOUTH_Z + north_z) * 0.5
	var cx := OUTLET_CENTER_X

	var floor_m := _mat(Color(0.92, 0.90, 0.86), 0.52)
	var aisle_m := _mat(Color(0.84, 0.80, 0.74), 0.58)
	var wall_m := _mat(Color(0.95, 0.93, 0.89), 0.82)
	var stone_m := _mat(Color(0.76, 0.72, 0.66), 0.70)
	var bronze_m := _mat(Color(0.20, 0.18, 0.16), 0.35, 0.55)
	var accent_m := _mat(Color(0.14, 0.40, 0.34), 0.46)
	var trim_m := _mat(Color(0.86, 0.76, 0.52), 0.38, 0.35)
	var glass_win := StandardMaterial3D.new()
	glass_win.albedo_color = Color(0.68, 0.86, 0.96, 0.38)
	glass_win.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_win.roughness = 0.08

	# 1F 실내 바닥 + 중앙 프로메나드 복도 + 입구 전면 석재 포코트(입구 턱 안쪽까지 겹쳐 잔디 틈새 0%!)
	_box(Vector3(22.0, 0.12, mall_len), Vector3(cx, -0.054, mid_z), floor_m)
	_box(Vector3(8.2, 0.012, mall_len - 0.8), Vector3(cx, 0.012, mid_z), aisle_m)
	_box(Vector3(0.14, 0.015, mall_len - 0.8), Vector3(cx - 4.05, 0.014, mid_z), trim_m)
	_box(Vector3(0.14, 0.015, mall_len - 0.8), Vector3(cx + 4.05, 0.014, mid_z), trim_m)
	_box(Vector3(24.0, 0.04, 6.2), Vector3(cx + 1.0, 0.004, OUTLET_SOUTH_Z + 2.4), aisle_m)
	_box(Vector3(14.0, 0.04, 4.4), Vector3(cx + 14.0, 0.004, OUTLET_SOUTH_Z + 2.4), aisle_m)

	# 1F 서/동/북 외벽 + 남쪽 입구 외벽
	_box(Vector3(0.36, OUTLET_FLOOR_H, mall_len), Vector3(cx - 11.0, OUTLET_FLOOR_H * 0.5, mid_z), wall_m)
	_box(Vector3(0.36, OUTLET_FLOOR_H, mall_len), Vector3(cx + 11.0, OUTLET_FLOOR_H * 0.5, mid_z), wall_m)
	_box(Vector3(22.0, OUTLET_FLOOR_H, 0.36), Vector3(cx, OUTLET_FLOOR_H * 0.5, north_z), wall_m)
	_box(Vector3(6.5, OUTLET_FLOOR_H, 0.36), Vector3(cx - 7.75, OUTLET_FLOOR_H * 0.5, OUTLET_SOUTH_Z), stone_m)
	_box(Vector3(6.5, OUTLET_FLOOR_H, 0.36), Vector3(cx + 7.75, OUTLET_FLOOR_H * 0.5, OUTLET_SOUTH_Z), stone_m)
	world.add_zone_collider(cx - 11.0, mid_z, 0.6, mall_len + 0.4)
	world.add_zone_collider(cx + 11.0, mid_z, 0.6, mall_len + 0.4)
	world.add_zone_collider(cx, north_z, 22.4, 0.6)
	world.add_zone_collider(cx - 7.75, OUTLET_SOUTH_Z, 6.6, 0.6)
	world.add_zone_collider(cx + 7.75, OUTLET_SOUTH_Z, 6.6, 0.6)

	# 고급 쇼핑몰 그랜드 입구 파사드 (외곽 석재 기둥 + 내측 캐노피 기둥 분리로 간판 가림 0%!)
	for px in [-10.8, 10.8]:
		_box(Vector3(0.58, OUTLET_FLOOR_H * 2.0 + 0.2, 0.64), Vector3(cx + px, OUTLET_FLOOR_H + 0.1, OUTLET_SOUTH_Z + 0.18), stone_m)
		_box(Vector3(0.66, 0.22, 0.72), Vector3(cx + px, 0.11, OUTLET_SOUTH_Z + 0.18), bronze_m)
	for px in [-4.6, 4.6]:
		# 내측 입구 기둥은 캐노피(y=4.45)까지만 세워 상단 간판과 절대 겹치지 않게 설계!
		_box(Vector3(0.54, 4.45, 0.56), Vector3(cx + px, 2.225, OUTLET_SOUTH_Z + 0.16), stone_m)
		_box(Vector3(0.62, 0.22, 0.64), Vector3(cx + px, 0.11, OUTLET_SOUTH_Z + 0.16), bronze_m)
	# 좌우 쇼윈도 유리 프레임 + 따뜻한 내부 조명 스트립
	for wx in [-7.7, 7.7]:
		_box(Vector3(5.2, 3.0, 0.16), Vector3(cx + wx, 2.05, OUTLET_SOUTH_Z + 0.22), bronze_m)
		_box(Vector3(4.8, 2.6, 0.10), Vector3(cx + wx, 2.05, OUTLET_SOUTH_Z + 0.28), glass_win)
		_box(Vector3(4.6, 0.12, 0.12), Vector3(cx + wx, 3.25, OUTLET_SOUTH_Z + 0.26), _mat(Color(1.0, 0.90, 0.62), 0.2, 0.0, 1.8))
	# 입구 돌출 캐노피 차양 + 골드 띠 + 전면 돌출 간판 배너(outlet_banner.png)
	_box(Vector3(10.6, 0.26, 2.4), Vector3(cx, 4.45, OUTLET_SOUTH_Z + 1.2), bronze_m)
	_box(Vector3(10.7, 0.08, 2.46), Vector3(cx, 4.32, OUTLET_SOUTH_Z + 1.2), trim_m)
	_box(Vector3(11.6, 2.35, 0.36), Vector3(cx, 5.75, OUTLET_SOUTH_Z + 0.42), accent_m)
	if ResourceLoader.exists("res://assets/outlet/outlet_banner.png"):
		var btex: Texture2D = load("res://assets/outlet/outlet_banner.png")
		var bmat := StandardMaterial3D.new(); bmat.albedo_texture = btex; bmat.roughness = 0.25
		var bq := MeshInstance3D.new()
		var bqm := QuadMesh.new(); bqm.size = Vector2(11.0, 2.15)
		bq.mesh = bqm; bq.position = Vector3(cx, 5.75, OUTLET_SOUTH_Z + 0.63); bq.material_override = bmat
		add_child(bq)
	# 입구 양옆 고급 석재 화분 + 따뜻한 볼라드 조명 2쌍 (충돌 등록으로 관통 방지!)
	var pot_m := _mat(Color(0.58, 0.54, 0.48), 0.70)
	var leaf_m := _mat(Color(0.24, 0.58, 0.32), 0.76)
	var glow_m := _mat(Color(1.0, 0.92, 0.68), 0.2, 0.0, 2.0)
	for ex in [-5.4, 5.4]:
		_box(Vector3(1.1, 0.68, 1.1), Vector3(cx + ex, 0.34, OUTLET_SOUTH_Z + 1.4), pot_m)
		var sh := MeshInstance3D.new()
		var sp := SphereMesh.new(); sp.radius = 0.58; sp.height = 1.0; sp.radial_segments = 10; sp.rings = 6
		sh.mesh = sp; sh.position = Vector3(cx + ex, 1.02, OUTLET_SOUTH_Z + 1.4); sh.material_override = leaf_m
		add_child(sh)
		world.add_zone_collider(cx + ex, OUTLET_SOUTH_Z + 1.4, 1.25, 1.25)
		_box(Vector3(0.18, 0.85, 0.18), Vector3(cx + ex * 0.84, 0.42, OUTLET_SOUTH_Z + 2.4), bronze_m)
		_box(Vector3(0.14, 0.20, 0.14), Vector3(cx + ex * 0.84, 0.92, OUTLET_SOUTH_Z + 2.4), glow_m)
		world.add_zone_collider(cx + ex * 0.84, OUTLET_SOUTH_Z + 2.4, 0.42, 0.42)

	# 2층 전체 지붕 (자동 숨김)
	_outlet_roof = Node3D.new()
	add_child(_outlet_roof)
	_box(Vector3(22.6, 0.38, mall_len + 0.6), Vector3(cx, OUTLET_FLOOR_H * 2.0 + 0.15, mid_z), _mat(Color(0.20, 0.38, 0.34), 0.65), 0.0, _outlet_roof)

	# 1F/2F 전체 안내 지도(outlet_map.png) → 입구 키오스크 + 북쪽 벽면
	var map_path := "res://assets/outlet/outlet_map.png"
	var map_mat: StandardMaterial3D = null
	if ResourceLoader.exists(map_path):
		var mtex: Texture2D = load(map_path)
		map_mat = StandardMaterial3D.new()
		map_mat.albedo_texture = mtex
		map_mat.roughness = 0.25

	var kiosk_pos := Vector3(cx + 3.0, 0.0, OUTLET_SOUTH_Z - 1.1)
	var frame_m := _mat(Color(0.16, 0.20, 0.24), 0.35, 0.4)
	_box(Vector3(2.25, 2.45, 0.18), kiosk_pos + Vector3(0, 1.24, 0), frame_m)
	_box(Vector3(2.45, 0.12, 0.42), kiosk_pos + Vector3(0, 0.06, 0), frame_m)
	if map_mat:
		var kq := MeshInstance3D.new()
		var kqm := QuadMesh.new(); kqm.size = Vector2(2.08, 2.08)
		kq.mesh = kqm; kq.position = kiosk_pos + Vector3(0, 1.32, 0.11)
		kq.material_override = map_mat
		add_child(kq)
	world.add_zone_collider(kiosk_pos.x, kiosk_pos.z, 2.35, 0.55)

	_box(Vector3(4.2, 4.2, 0.18), Vector3(cx, 2.25, north_z + 0.25), frame_m)
	if map_mat:
		var wq := MeshInstance3D.new()
		var wqm := QuadMesh.new(); wqm.size = Vector2(3.85, 3.85)
		wq.mesh = wqm; wq.position = Vector3(cx, 2.25, north_z + 0.38)
		wq.material_override = map_mat
		add_child(wq)

	# 1F 중앙 프로메나드 천장 조명 (부드러운 밝기로 2층 과노출 방지)
	for li in range(5):
		var lz := OUTLET_SOUTH_Z - 6.0 - float(li) * 11.2
		var l := OmniLight3D.new()
		l.position = Vector3(cx, 3.85, lz); l.omni_range = 13.0; l.light_color = Color(1.0, 0.96, 0.90); l.light_energy = 0.62
		l.distance_fade_enabled = true; l.distance_fade_begin = 22.0; l.distance_fade_length = 6.0
		add_child(l)

	# 1F A-1 ~ A-7 기존 실사 컨셉 매장 + A-8 내 가게 + A-9 ~ A-20 입점 준비중 매장!
	var active_map := {}
	for room in OUTLET_ROOMS:
		active_map[String(room["room_id"])] = room

	_my_shop_room_id = "A-8"
	for row in range(num_slots):
		var sz := OUTLET_SOUTH_Z - 4.2 - float(row) * OUTLET_SLOT_STEP
		var left_id := "A-%d" % (row * 2 + 1)
		var right_id := "A-%d" % (row * 2 + 2)
		var left_center := Vector3(cx - 7.8, 0.0, sz)
		var right_center := Vector3(cx + 7.8, 0.0, sz)

		if active_map.has(left_id):
			_build_walkin_store(world, left_center, PI * 0.5, active_map[left_id])
		else:
			_build_coming_soon_store(world, left_center, PI * 0.5, left_id, self, true)

		if right_id == _my_shop_room_id:
			_build_my_shop_room(world, right_center, -PI * 0.5, right_id)
		elif active_map.has(right_id):
			_build_walkin_store(world, right_center, -PI * 0.5, active_map[right_id])
		else:
			_build_coming_soon_store(world, right_center, -PI * 0.5, right_id, self, true)

	# 중앙 2층 올라가는 그랜드 계단 (14단 솔리드 대리석·원목 계단 + 강화유리 난간 + LED 계단 엣지!)
	var stair_z := -19.0
	stair_1f_pos = Vector3(cx, 0.0, stair_z + 3.2)
	stair_2f_pos = Vector3(cx, OUTLET_FLOOR_H, stair_z - 3.0)
	var tread_m := _mat(Color(0.84, 0.72, 0.56), 0.52)
	var riser_m := _mat(Color(0.32, 0.34, 0.38), 0.60)
	var rail_metal := _mat(Color(0.22, 0.24, 0.28), 0.30, 0.72)
	var rail_glass := StandardMaterial3D.new()
	rail_glass.albedo_color = Color(0.74, 0.88, 0.96, 0.36)
	rail_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rail_glass.roughness = 0.08
	var led_m := _mat(Color(1.0, 0.92, 0.68), 0.2, 0.0, 1.4)

	var steps_n := 14
	var step_h := OUTLET_FLOOR_H / float(steps_n)
	var step_d := 0.34
	for st in range(steps_n):
		var top_y := float(st + 1) * step_h
		var sz_s := stair_z + 2.2 - float(st) * step_d
		# 단단한 계단 몸체(0 ~ top_y 정확히 맞춤!) + 원목 발판 + 은은한 LED 엣지
		_box(Vector3(3.1, top_y, step_d), Vector3(cx, top_y * 0.5, sz_s), riser_m)
		_box(Vector3(3.16, 0.05, step_d + 0.04), Vector3(cx, top_y - 0.02, sz_s + 0.02), tread_m)
		_box(Vector3(3.0, 0.022, 0.022), Vector3(cx, top_y, sz_s + step_d * 0.5 + 0.02), led_m)
	# 양쪽 강화유리 발루스트레이드 + 경사 핸드레일 (계단 경사에 정확히 일치)
	var slope_angle := atan2(OUTLET_FLOOR_H, float(steps_n) * step_d)
	var slope_len := sqrt(OUTLET_FLOOR_H * OUTLET_FLOOR_H + pow(float(steps_n) * step_d, 2.0))
	for rx in [-1.60, 1.60]:
		var gpanel := _box(Vector3(0.06, 0.95, slope_len), Vector3(cx + rx, OUTLET_FLOOR_H * 0.5 + 0.42, stair_z - 0.05), rail_glass)
		gpanel.rotation.x = slope_angle
		var hrail := _box(Vector3(0.10, 0.08, slope_len + 0.1), Vector3(cx + rx, OUTLET_FLOOR_H * 0.5 + 0.92, stair_z - 0.05), rail_metal)
		hrail.rotation.x = slope_angle
		_box(Vector3(0.12, 1.05, 0.12), Vector3(cx + rx, 0.52, stair_z + 2.38), rail_metal)
	_box(Vector3(3.3, 0.64, 0.14), Vector3(cx, 3.35, stair_z + 2.42), _mat(Color(0.18, 0.38, 0.62), 0.45))
	_label("↑ 2F B동 (B-1~B-20) 계단 [E]", Vector3(cx, 3.35, stair_z + 2.54), 0.0, 26, Color(1.0, 0.96, 0.80), 0.0068)
	world.add_zone_collider(cx, stair_z - 0.1, 3.35, 5.0)

	# 1F 푸드코트 테이블 (계단 앞 2곳 + 계단 뒤 2곳, 양쪽 벤치 착석 지원!)
	var wood := _mat(Color(0.76, 0.56, 0.36), 0.65)
	var leg := _mat(Color(0.26, 0.22, 0.20), 0.72)
	for fz in [3.0, -7.0, -30.0, -40.0]:
		var fp := Vector3(cx, 0.0, fz)
		_box(Vector3(2.4, 0.08, 1.30), fp + Vector3(0, 0.62, 0), wood)
		for lx in [-0.95, 0.95]:
			for lz in [-0.46, 0.46]:
				_box(Vector3(0.11, 0.60, 0.11), fp + Vector3(lx, 0.30, lz), leg)
		for bz in [-0.98, 0.98]:
			_box(Vector3(2.1, 0.08, 0.42), fp + Vector3(0, 0.40, bz), wood)
			for blx in [-0.80, 0.80]:
				_box(Vector3(0.10, 0.38, 0.32), fp + Vector3(blx, 0.19, bz), leg)
		world.add_zone_collider(fp.x, fp.z, 2.45, 2.45)
		for side_z in [-0.94, 0.94]:
			world.dining_seats.append({
				"seat_pos": fp + Vector3(0, 0.0, side_z),
				"look_pos": fp + Vector3(0, 0.66, 0.0),
				"center": fp,
			})

	# 2F B동 구축 (B-1 ~ B-20, 전 구역 입점 준비중 + 2층 바닥·외벽·난간·하강 계단 안내!)
	_build_outlet_2f(world, cx, mid_z, north_z, mall_len, num_slots, map_mat)

## 2층 B동 (B-1 ~ B-20, 입점 준비중) — 1층에서는 자동 숨김, 2층 올라오면 표시!
func _build_outlet_2f(world: VillageWorld, cx: float, mid_z: float, north_z: float, mall_len: float, num_slots: int, map_mat: StandardMaterial3D) -> void:
	_outlet_2f_group = Node3D.new()
	add_child(_outlet_2f_group)
	var fy := OUTLET_FLOOR_H
	var floor_2f := _mat(Color(0.52, 0.56, 0.62), 0.55)
	var aisle_2f := _mat(Color(0.64, 0.68, 0.74), 0.58)
	var wall_2f := _mat(Color(0.78, 0.82, 0.86), 0.80)
	var banner_2f := _mat(Color(0.20, 0.34, 0.54), 0.45)

	# 2층 바닥 (계단 개구부 z=-16.4 ~ -21.6을 비워 2층에서도 1층으로 내려가는 계단이 실제로 보임!)
	var south_len := OUTLET_SOUTH_Z - (-16.4) # 26.4m
	var north_len := (-21.6) - north_z        # 27.4m
	_box(Vector3(22.0, 0.14, south_len), Vector3(cx, fy - 0.07, -16.4 + south_len * 0.5), floor_2f, 0.0, _outlet_2f_group)
	_box(Vector3(22.0, 0.14, north_len), Vector3(cx, fy - 0.07, north_z + north_len * 0.5), floor_2f, 0.0, _outlet_2f_group)
	# 계단 좌·우측 바닥 연결
	_box(Vector3(9.2, 0.14, 5.2), Vector3(cx - 6.4, fy - 0.07, -19.0), floor_2f, 0.0, _outlet_2f_group)
	_box(Vector3(9.2, 0.14, 5.2), Vector3(cx + 6.4, fy - 0.07, -19.0), floor_2f, 0.0, _outlet_2f_group)
	# 2층 중앙 통로 러너 (남/북 분할)
	_box(Vector3(8.2, 0.014, south_len - 0.6), Vector3(cx, fy + 0.01, -16.4 + south_len * 0.5), aisle_2f, 0.0, _outlet_2f_group)
	_box(Vector3(8.2, 0.014, north_len - 0.6), Vector3(cx, fy + 0.01, north_z + north_len * 0.5), aisle_2f, 0.0, _outlet_2f_group)

	# 2층 계단 개구부 둘레 강화유리 난간 (남쪽·좌측·우측 막고 북쪽 계단 입구 오픈!)
	var rail_m2 := _mat(Color(0.22, 0.24, 0.28), 0.30, 0.72)
	var rail_g2 := StandardMaterial3D.new()
	rail_g2.albedo_color = Color(0.74, 0.88, 0.96, 0.36)
	rail_g2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rail_g2.roughness = 0.08
	_box(Vector3(3.6, 1.05, 0.08), Vector3(cx, fy + 0.54, -16.4), rail_g2, 0.0, _outlet_2f_group)
	_box(Vector3(3.6, 0.10, 0.12), Vector3(cx, fy + 1.08, -16.4), rail_m2, 0.0, _outlet_2f_group)
	for rx in [-1.76, 1.76]:
		_box(Vector3(0.08, 1.05, 5.2), Vector3(cx + rx, fy + 0.54, -19.0), rail_g2, 0.0, _outlet_2f_group)
		_box(Vector3(0.12, 0.10, 5.2), Vector3(cx + rx, fy + 1.08, -19.0), rail_m2, 0.0, _outlet_2f_group)

	# 2층 외벽
	_box(Vector3(0.36, OUTLET_FLOOR_H, mall_len), Vector3(cx - 11.0, fy + OUTLET_FLOOR_H * 0.5, mid_z), wall_2f, 0.0, _outlet_2f_group)
	_box(Vector3(0.36, OUTLET_FLOOR_H, mall_len), Vector3(cx + 11.0, fy + OUTLET_FLOOR_H * 0.5, mid_z), wall_2f, 0.0, _outlet_2f_group)
	_box(Vector3(22.0, OUTLET_FLOOR_H, 0.36), Vector3(cx, fy + OUTLET_FLOOR_H * 0.5, north_z), wall_2f, 0.0, _outlet_2f_group)
	_box(Vector3(22.0, OUTLET_FLOOR_H, 0.36), Vector3(cx, fy + OUTLET_FLOOR_H * 0.5, OUTLET_SOUTH_Z), wall_2f, 0.0, _outlet_2f_group)

	# 2층 중앙 "입점 준비중" 대형 안내 배너 + 내려가는 계단 안내 (계단 상단 입구 z=-21.8!)
	_box(Vector3(7.6, 0.95, 0.18), Vector3(cx, fy + 3.4, -13.5), banner_2f, 0.0, _outlet_2f_group)
	_label("2F B동 (B-1 ~ B-20) · 전 구역 입점 준비중", Vector3(cx, fy + 3.4, -13.36), 0.0, 32, Color(1.0, 0.96, 0.84), 0.0072, _outlet_2f_group)
	_box(Vector3(3.4, 0.64, 0.14), Vector3(cx, fy + 2.45, -21.8), _mat(Color(0.16, 0.46, 0.36), 0.45), 0.0, _outlet_2f_group)
	_label("↓ 1F A동 내려가는 계단 [E]", Vector3(cx, fy + 2.45, -21.66), 0.0, 26, Color(1.0, 0.96, 0.82), 0.0068, _outlet_2f_group)
	_label("↓ 1F A동 내려가는 계단 [E]", Vector3(cx, fy + 2.45, -21.94), PI, 26, Color(1.0, 0.96, 0.82), 0.0068, _outlet_2f_group)

	if map_mat:
		var wq2 := MeshInstance3D.new()
		var wqm2 := QuadMesh.new(); wqm2.size = Vector2(3.6, 3.6)
		wq2.mesh = wqm2; wq2.position = Vector3(cx, fy + 2.25, north_z + 0.38)
		wq2.material_override = map_mat
		_outlet_2f_group.add_child(wq2)

	# 2층 B-1 ~ B-20 (10열 × 양쪽 = 20개 입점 준비중 매장!)
	for row in range(num_slots):
		var sz := OUTLET_SOUTH_Z - 4.2 - float(row) * OUTLET_SLOT_STEP
		var left_id := "B-%d" % (row * 2 + 1)
		var right_id := "B-%d" % (row * 2 + 2)
		_build_coming_soon_store(world, Vector3(cx - 7.8, fy, sz), PI * 0.5, left_id, _outlet_2f_group, false)
		_build_coming_soon_store(world, Vector3(cx + 7.8, fy, sz), -PI * 0.5, right_id, _outlet_2f_group, false)

## 입점 준비중(COMING SOON) 표준 방 모듈 (A-9~A-20, B-1~B-20) — 경량 메시로 20개씩 배치해도 60fps 유지!
func _build_coming_soon_store(world: VillageWorld, center: Vector3, face_rot_y: float, room_id: String, parent_node: Node, add_col: bool) -> void:
	var store := Node3D.new()
	store.position = center
	store.rotation.y = face_rot_y
	parent_node.add_child(store)

	var is_2f := room_id.begins_with("B-")
	var wall_m := _mat(Color(0.86, 0.89, 0.92) if is_2f else Color(0.90, 0.91, 0.89), 0.78)
	var shutter_m := _mat(Color(0.76, 0.80, 0.85) if is_2f else Color(0.82, 0.83, 0.80), 0.62)
	var sign_m := _mat(Color(0.26, 0.40, 0.58) if is_2f else Color(0.32, 0.46, 0.44), 0.52)

	# 외곽 프레임 + 셔터 전면 + 상단 방 번호 간판
	_box(Vector3(5.1, 3.4, 4.8), Vector3(0, 1.7, -0.1), wall_m, 0.0, store)
	_box(Vector3(4.5, 2.6, 0.08), Vector3(0, 1.35, 2.34), shutter_m, 0.0, store)
	_box(Vector3(5.2, 0.72, 0.20), Vector3(0, 3.45, 2.38), sign_m, 0.0, store)

	var lbl_top := Label3D.new()
	lbl_top.text = "[%s] 입점 준비중" % room_id
	lbl_top.position = Vector3(0, 3.45, 2.52)
	lbl_top.font = _font; lbl_top.font_size = 24; lbl_top.outline_size = 6
	lbl_top.modulate = Color(1.0, 0.96, 0.82); lbl_top.pixel_size = 0.0068
	store.add_child(lbl_top)

	var lbl_mid := Label3D.new()
	lbl_mid.text = "COMING SOON\n입점 문의 · 커스텀 예정"
	lbl_mid.position = Vector3(0, 1.55, 2.42)
	lbl_mid.font = _font; lbl_mid.font_size = 20; lbl_mid.outline_size = 5
	lbl_mid.modulate = Color(0.24, 0.30, 0.38); lbl_mid.pixel_size = 0.0062
	store.add_child(lbl_mid)

	if add_col:
		var front_dir := Vector3(sin(face_rot_y), 0.0, cos(face_rot_y))
		var col_c := center - front_dir * 0.1
		world.add_zone_collider(col_c.x, col_c.z, 5.0 if absf(front_dir.x) > 0.5 else 5.2, 5.2 if absf(front_dir.x) > 0.5 else 5.0)

## B-4 방: 내 가게 입점관 (커스텀 간판·설명 미리보기)
func _build_my_shop_room(world: VillageWorld, center: Vector3, face_rot_y: float, room_id: String) -> void:
	var store := Node3D.new()
	store.position = center
	store.rotation.y = face_rot_y
	add_child(store)

	var wall_m := _mat(Color(0.96, 0.95, 0.92), 0.78)
	var floor_m := _mat(Color(0.88, 0.90, 0.92), 0.50)
	_box(Vector3(5.2, 0.02, 5.2), Vector3(0, 0.012, 0), floor_m, 0.0, store)
	_box(Vector3(5.2, 3.6, 0.22), Vector3(0, 1.8, -2.55), wall_m, 0.0, store)
	_box(Vector3(0.22, 3.6, 5.2), Vector3(-2.5, 1.8, 0), wall_m, 0.0, store)
	_box(Vector3(0.22, 3.6, 5.2), Vector3(2.5, 1.8, 0), wall_m, 0.0, store)

	_my_shop_sign_mat = _mat(SIGN_COLORS[0], 0.45)
	_box(Vector3(5.3, 0.78, 0.24), Vector3(0, 3.65, 2.55), _my_shop_sign_mat, 0.0, store)
	# 방 번호 명패 [A-8]
	_box(Vector3(0.86, 0.44, 0.12), Vector3(-2.02, 2.85, 2.62), _mat(Color(0.14, 0.16, 0.20), 0.4), 0.0, store)

	var front_dir := Vector3(sin(face_rot_y), 0.0, cos(face_rot_y))
	var right_dir := Vector3(cos(face_rot_y), 0.0, -sin(face_rot_y))
	_label(room_id, center + Vector3(0, 2.85, 0) + front_dir * 2.72 - right_dir * 2.02, face_rot_y, 26, Color(1.0, 0.88, 0.42), 0.0065)
	_my_shop_sign_label = _label("[%s] [광고] 내 가게 입점 자리" % room_id, center + Vector3(0, 3.68, 0) + front_dir * 2.74, face_rot_y, 26, Color(1.0, 0.96, 0.78), 0.0065)
	_my_shop_desc_label = _label("[E] 눌러서 내 가게 꾸미기 (미리보기)", center + Vector3(0, 1.95, 0) - front_dir * 2.32, face_rot_y, 24, Color(0.22, 0.24, 0.28), 0.0065)

	my_shop_pos = center + front_dir * 0.6
	var back_pos := center - front_dir * 2.55
	world.add_zone_collider(back_pos.x, back_pos.z, 0.7 if absf(front_dir.x) > 0.5 else 5.2, 5.2 if absf(front_dir.x) > 0.5 else 0.7)

## 안으로 직접 걸어 들어갈 수 있는 방 번호(A-1~B-3)별 컨셉 실사 팝업 매장!
func _build_walkin_store(world: VillageWorld, center: Vector3, face_rot_y: float, s: Dictionary) -> void:
	var store := Node3D.new()
	store.position = center
	store.rotation.y = face_rot_y
	add_child(store)

	var wall_m := _mat(s["wall_col"], 0.78)
	var floor_m := _mat(s["floor_col"], 0.58)
	var sign_m := _mat(s["sign_col"], 0.46)
	var awning_m := _mat(s["awning_col"], 0.56)
	var counter_m := _mat(Color(0.84, 0.68, 0.48), 0.62)
	var badge_m := _mat(Color(0.12, 0.14, 0.18), 0.42)

	# 매장 전용 컨셉 바닥 + ㄷ자형 3면 벽 (폭 5.2m, 깊이 5.2m — 10열 20개 매장 완벽 정렬!)
	_box(Vector3(5.2, 0.02, 5.2), Vector3(0, 0.012, 0), floor_m, 0.0, store)
	_box(Vector3(5.2, 3.6, 0.22), Vector3(0, 1.8, -2.55), wall_m, 0.0, store) # 뒷벽
	_box(Vector3(0.22, 3.6, 5.2), Vector3(-2.5, 1.8, 0), wall_m, 0.0, store) # 좌벽
	_box(Vector3(0.22, 3.6, 5.2), Vector3(2.5, 1.8, 0), wall_m, 0.0, store)  # 우벽

	# 전면 상단 컨셉 간판 + 비스듬한 어닝(차양) + 방 번호 명패
	_box(Vector3(5.3, 0.78, 0.24), Vector3(0, 3.65, 2.55), sign_m, 0.0, store)
	var awning := _box(Vector3(5.2, 0.14, 0.88), Vector3(0, 3.12, 2.86), awning_m, 0.0, store)
	awning.rotation.x = 0.28
	_box(Vector3(0.86, 0.44, 0.12), Vector3(-2.02, 2.85, 2.62), badge_m, 0.0, store)

	# 4면 실사 사진 매핑 (뒷벽 대형 + 좌벽 + 우벽 + 입구 메뉴 스탠드, 모두 QuadMesh 1:1 풀 UV!)
	var img_path := "res://assets/outlet/%s" % s["img"]
	if ResourceLoader.exists(img_path):
		var tex: Texture2D = load(img_path)
		var pm := StandardMaterial3D.new()
		pm.albedo_texture = tex
		pm.roughness = 0.40
		# 뒷벽 실사
		var q_back := MeshInstance3D.new()
		var qmb := QuadMesh.new(); qmb.size = Vector2(4.3, 2.45)
		q_back.mesh = qmb; q_back.position = Vector3(0, 1.98, -2.42); q_back.material_override = pm
		store.add_child(q_back)
		# 좌벽 실사
		var q_left := MeshInstance3D.new()
		var qml := QuadMesh.new(); qml.size = Vector2(3.8, 2.3)
		q_left.mesh = qml; q_left.position = Vector3(-2.36, 1.85, 0.0); q_left.rotation.y = PI * 0.5; q_left.material_override = pm
		store.add_child(q_left)
		# 우벽 실사
		var q_right := MeshInstance3D.new()
		var qmr := QuadMesh.new(); qmr.size = Vector2(3.8, 2.3)
		q_right.mesh = qmr; q_right.position = Vector3(2.36, 1.85, 0.0); q_right.rotation.y = -PI * 0.5; q_right.material_override = pm
		store.add_child(q_right)
		# 입구 메뉴 스탠드 실사 (고디테일 원목 A형 입간판 .glb 적용, 미존재 시 박스 폴백)
		var has_menu_stand := _spawn_glb_fixture(store, "prop_menu_stand", Vector3(1.90, 0.0, 2.25), PI, 1.0)
		if not has_menu_stand:
			_box(Vector3(0.88, 1.28, 0.12), Vector3(1.90, 0.64, 2.25), _mat(Color(0.20, 0.20, 0.24), 0.5), 0.0, store)
		var q_menu := MeshInstance3D.new()
		var qmm := QuadMesh.new(); qmm.size = Vector2(0.74, 1.00)
		q_menu.mesh = qmm
		q_menu.position = Vector3(1.90, 0.68, 2.38 if has_menu_stand else 2.33)
		if has_menu_stand:
			q_menu.rotation.x = -0.14
		q_menu.material_override = pm
		store.add_child(q_menu)

	# 매장 내부 카운터 (Poly Haven 원목 다찌 카운터 .glb 적용, 미존재 시 박스 폴백)
	if not _spawn_glb_fixture(store, "prop_wood_counter", Vector3(0, 0.0, -1.05), PI, 1.0):
		_box(Vector3(2.9, 0.62, 0.88), Vector3(0, 0.31, -1.05), counter_m, 0.0, store)
		_box(Vector3(0.95, 0.03, 0.58), Vector3(0, 0.635, -1.02), _mat(Color(0.24, 0.22, 0.20), 0.55), 0.0, store)
	_build_store_food_model(store, String(s["theme"]), Vector3(0, 0.65, -1.02))

	# 원목 바 스툴 3개 (음식점/카페 카운터 앞 배치) + 카운터 젓가락·양념통 세트
	var cur_theme := String(s["theme"])
	if cur_theme != "flower_shop":
		for sx in [-0.82, 0.0, 0.82]:
			_spawn_glb_fixture(store, "prop_bar_stool", Vector3(sx, 0.0, -0.28), 0.0, 1.0)
	if cur_theme in ["ramen_izakaya", "pocha_retro", "tteokbokki_shop"]:
		_spawn_glb_fixture(store, "prop_tableware_set", Vector3(0.68, 0.625, -1.08), PI, 1.35)

	# 매장 컨셉별 전용 분위기 소품 추가!
	_add_store_theme_props(store, String(s["theme"]))

	# 방 번호 명패 + 간판 텍스트 ([광고·예시] 필수 표기!)
	var front_dir := Vector3(sin(face_rot_y), 0.0, cos(face_rot_y))
	var right_dir := Vector3(cos(face_rot_y), 0.0, -sin(face_rot_y))
	_label(s["room_id"], center + Vector3(0, 2.85, 0) + front_dir * 2.72 - right_dir * 2.02, face_rot_y, 26, Color(1.0, 0.88, 0.42), 0.0065)
	_label("[%s] [광고·예시] %s" % [s["room_id"], s["name"]], center + Vector3(0, 3.68, 0) + front_dir * 2.74, face_rot_y, 24, Color(1.0, 0.96, 0.72), 0.0065)
	_label("대표메뉴: %s (%s)" % [s["menu"], s["desc"]], center + Vector3(0, 1.44, 0) - front_dir * 0.95, face_rot_y, 20, Color(1.0, 0.96, 0.84), 0.0060)

	# 뒷벽 + 좌/우 벽 + 내부 카운터 모두 충돌 등록 (벽·카운터 뚫림 완전 차단, 앞면만 자유 입장!)
	var back_pos := center - front_dir * 2.55
	var counter_pos := center - front_dir * 1.05
	var is_x := absf(front_dir.x) > 0.5
	world.add_zone_collider(back_pos.x, back_pos.z, 0.7 if is_x else 5.2, 5.2 if is_x else 0.7)
	world.add_zone_collider(counter_pos.x, counter_pos.z, 1.05 if is_x else 3.05, 3.05 if is_x else 1.05)
	for side_s in [-2.5, 2.5]:
		var sp: Vector3 = center + right_dir * float(side_s)
		world.add_zone_collider(sp.x, sp.z, 5.2 if is_x else 0.45, 0.45 if is_x else 5.2)

	var theme_str := String(s["theme"])
	var glb_lookup := {
		"ramen_izakaya": "food_ramen",
		"roastery_cafe": "food_cafe",
		"pocha_retro": "food_pocha",
		"tteokbokki_shop": "food_tteokbokki",
		"bungeoppang_shop": "food_bungeoppang",
	}
	outlet_booths.append({
		"room_id": s["room_id"],
		"pos": center + front_dir * 0.5,
		"name": s["name"],
		"menu": s["menu"],
		"desc": s["desc"],
		"col": s["col"],
		"theme": theme_str,
		"glb": glb_lookup.get(theme_str, ""),
		"is_drink": theme_str == "roastery_cafe",
		"is_food": glb_lookup.has(theme_str),
	})

## 모바일 WebGL2 프레임 최적화: 24m 밖 원거리 매장 내부 소품·음식 자동 숨김 + 소형 소품 그림자 생략
func _apply_mobile_culling(node: Node, max_dist: float = 24.0, cast_shadows: bool = false) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_end = max_dist
		node.visibility_range_end_margin = 2.0
		if not cast_shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_mobile_culling(child, max_dist, cast_shadows)

## 고디테일 매장 가구·소품 .glb(카운터·스툴·초롱등·입간판·양념통)를 실물 스케일로 배치
func _spawn_glb_fixture(store: Node3D, glb_name: String, pos: Vector3, rot_y: float = 0.0, sc: float = 1.0) -> bool:
	var path := "res://assets/models/%s.glb" % glb_name
	if not ResourceLoader.exists(path):
		return false
	var scene: PackedScene = load(path)
	if scene == null:
		return false
	var inst := scene.instantiate()
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3(sc, sc, sc)
	# 카운터만 그림자 유지, 스툴·양념통·입간판·초롱등은 모바일 성능을 위해 그림자 생략 + 24m 거리 컬링
	var keep_shadow := (glb_name == "prop_wood_counter")
	var cull_dist := 34.0 if keep_shadow else 24.0
	_apply_mobile_culling(inst, cull_dist, keep_shadow)
	store.add_child(inst)
	return true

## ComfyUI TRELLIS.2로 생성한 .glb 3D 모형음식을 자동 정규화(폭 0.64m, 바닥 밀착)해 카운터에 배치!
func _try_load_glb_prop(store: Node3D, glb_name: String, base: Vector3, target_size: float = 0.64) -> bool:
	var path := "res://assets/models/%s.glb" % glb_name
	if not ResourceLoader.exists(path):
		return false
	var scene: PackedScene = load(path)
	if scene == null:
		return false
	var inst := scene.instantiate()
	var holder := Node3D.new()
	holder.position = base + Vector3(0, 0.05, 0.02)
	# 식당 앞 모형음식 쇼케이스처럼 손님(1인칭 시점) 쪽으로 15도 기울여 그릇 안쪽까지 먹음직스럽게 노출!
	holder.rotation.x = 0.26
	holder.add_child(inst)
	store.add_child(holder)

	# 메쉬 바운딩 박스 자동 계산 → target_size 정규화 + 바닥 밀착 + 먹음직스러운 광택/조명 보정 + 모바일 거리 컬링!
	_ensure_double_sided(inst)
	_apply_mobile_culling(inst, 24.0, false)
	var aabb := _compute_merged_aabb(inst)
	if aabb.size.length_squared() > 0.0001:
		var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		var sc := target_size / max_dim
		inst.scale = Vector3(sc, sc, sc)
		var center_xz := aabb.position + aabb.size * 0.5
		inst.position = Vector3(-center_xz.x * sc, -aabb.position.y * sc, -center_xz.z * sc)
	return true

func _ensure_double_sided(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		for si in range(node.mesh.get_surface_count()):
			var mat: Material = node.get_active_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat.duplicate()
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				# 실제 식당 식품 샘플(음식 모형)처럼 PBR 노멀·거칠기·클리어코트를 살리고
				# 과도한 자체 발광(0.26)으로 음영이 죽지 않게 미세 보정(0.05) + 쇼케이스 림 라이트 적용!
				if sm.roughness_texture == null:
					sm.roughness = clampf(sm.roughness, 0.06, 0.65)
				if sm.roughness < 0.45 and sm.metallic < 0.5:
					sm.clearcoat_enabled = true
					sm.clearcoat = maxf(sm.clearcoat, 0.45)
					sm.clearcoat_roughness = minf(sm.clearcoat_roughness, 0.14)
				sm.rim_enabled = true
				sm.rim = 0.20
				sm.rim_tint = 0.45
				if sm.albedo_texture:
					sm.emission_enabled = true
					sm.emission_texture = sm.albedo_texture
					sm.emission_energy_multiplier = 0.05
				node.set_surface_override_material(si, sm)
			elif mat is BaseMaterial3D:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for child in node.get_children():
		_ensure_double_sided(child)

func _compute_merged_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any := false
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh:
			var a: AABB = child.mesh.get_aabb()
			a = child.transform * a
			result = a if not has_any else result.merge(a)
			has_any = true
		var sub := _compute_merged_aabb(child)
		if sub.size.length_squared() > 0.00001:
			result = sub if not has_any else result.merge(sub)
			has_any = true
	return result

## 매장 카운터 위 실제 모형음식/상품처럼 디테일한 3D 모델 생성! (TRELLIS.2 .glb 우선 적용!)
func _build_store_food_model(store: Node3D, theme: String, base: Vector3) -> void:
	var glb_map := {
		"ramen_izakaya": "food_ramen",
		"roastery_cafe": "food_cafe",
		"pocha_retro": "food_pocha",
		"tteokbokki_shop": "food_tteokbokki",
		"bungeoppang_shop": "food_bungeoppang",
		"flower_boutique": "food_flower",
		"fancy_stationery": "food_fancy",
	}
	if glb_map.has(theme) and _try_load_glb_prop(store, glb_map[theme], base, 0.68):
		if theme == "ramen_izakaya":
			# 라멘 그릇 옆쪽에 깔끔한 작은 접시 + 노란 반달 단무지 4조각 배치!
			var dp := base + Vector3(0.42, 0.015, 0.08)
			var dplate := MeshInstance3D.new()
			var dpc := CylinderMesh.new(); dpc.top_radius = 0.11; dpc.bottom_radius = 0.08; dpc.height = 0.024; dpc.radial_segments = 14
			dplate.mesh = dpc; dplate.position = dp; dplate.material_override = _mat(Color(0.96, 0.95, 0.92), 0.28)
			store.add_child(dplate)
			var dan_m := _mat(Color(0.98, 0.84, 0.14), 0.34)
			for di in range(4):
				var dm := MeshInstance3D.new()
				var dmc := CylinderMesh.new(); dmc.top_radius = 0.042; dmc.bottom_radius = 0.042; dmc.height = 0.012; dmc.radial_segments = 10
				dm.mesh = dmc; dm.scale = Vector3(1.0, 1.0, 0.55)
				dm.position = dp + Vector3(-0.03 + di * 0.022, 0.020 + di * 0.006, -0.015 + (di % 2) * 0.025)
				dm.rotation = Vector3(0.12, di * 0.45, 0.15)
				dm.material_override = dan_m
				store.add_child(dm)
		return
	match theme:
		"ramen_izakaya":
			# 검은 도자기 라멘 그릇 + 빨간 국물 + 뽀글면 + 차슈 2점 + 반숙계란 2쪽 + 수북한 대파!
			var bowl := MeshInstance3D.new()
			var bc := CylinderMesh.new(); bc.top_radius = 0.26; bc.bottom_radius = 0.15; bc.height = 0.14; bc.radial_segments = 16
			bowl.mesh = bc; bowl.position = base + Vector3(0, 0.07, 0); bowl.material_override = _mat(Color(0.14, 0.12, 0.12), 0.28)
			store.add_child(bowl)
			var broth := MeshInstance3D.new()
			var brc := CylinderMesh.new(); brc.top_radius = 0.23; brc.bottom_radius = 0.23; brc.height = 0.02; brc.radial_segments = 16
			broth.mesh = brc; broth.position = base + Vector3(0, 0.135, 0); broth.material_override = _mat(Color(0.78, 0.20, 0.08), 0.18)
			store.add_child(broth)
			# 차슈 2점
			var chashu_m := _mat(Color(0.58, 0.30, 0.16), 0.55)
			for cx in [-0.11, -0.05]:
				var ch := MeshInstance3D.new()
				var chc := CylinderMesh.new(); chc.top_radius = 0.065; chc.bottom_radius = 0.065; chc.height = 0.018; chc.radial_segments = 12
				ch.mesh = chc; ch.position = base + Vector3(cx, 0.155, 0.04); ch.rotation.z = 0.18; ch.material_override = chashu_m
				store.add_child(ch)
			# 반숙계란 2쪽 (흰자 + 주황 노른자)
			var ew_m := _mat(Color(0.98, 0.96, 0.92), 0.35)
			var ey_m := _mat(Color(0.96, 0.48, 0.08), 0.25)
			for ex in [0.07, 0.14]:
				var ew := MeshInstance3D.new()
				var ewc := CylinderMesh.new(); ewc.top_radius = 0.048; ewc.bottom_radius = 0.048; ewc.height = 0.022; ewc.radial_segments = 10
				ew.mesh = ewc; ew.position = base + Vector3(ex, 0.152, 0.06); ew.material_override = ew_m
				store.add_child(ew)
				var ey := MeshInstance3D.new()
				var eys := SphereMesh.new(); eys.radius = 0.026; eys.height = 0.024; eys.radial_segments = 8; eys.rings = 4
				ey.mesh = eys; ey.position = base + Vector3(ex, 0.164, 0.06); ey.material_override = ey_m
				store.add_child(ey)
			# 수북하게 쌓인 초록 대파 산!
			var leek_m := _mat(Color(0.32, 0.68, 0.22), 0.52)
			var lm := MeshInstance3D.new()
			var lms := SphereMesh.new(); lms.radius = 0.12; lms.height = 0.14; lms.radial_segments = 10; lms.rings = 6
			lm.mesh = lms; lm.position = base + Vector3(0.0, 0.18, -0.05); lm.material_override = leek_m
			store.add_child(lm)
		"pocha_retro":
			# 황금빛 양은냄비 라면 + 빨간 떡볶이 접시 + 단무지!
			var pot_m := _mat(Color(0.90, 0.72, 0.26), 0.25, 0.75)
			var pot := MeshInstance3D.new()
			var pc := CylinderMesh.new(); pc.top_radius = 0.19; pc.bottom_radius = 0.16; pc.height = 0.13; pc.radial_segments = 16
			pot.mesh = pc; pot.position = base + Vector3(0.18, 0.065, 0); pot.material_override = pot_m
			store.add_child(pot)
			var soup := MeshInstance3D.new()
			var sc := CylinderMesh.new(); sc.top_radius = 0.175; sc.bottom_radius = 0.175; sc.height = 0.02; sc.radial_segments = 14
			soup.mesh = sc; soup.position = base + Vector3(0.18, 0.125, 0); soup.material_override = _mat(Color(0.86, 0.24, 0.10), 0.20)
			store.add_child(soup)
			# 옆 접시 떡볶이 떡 5개
			var plate := MeshInstance3D.new()
			var plc := CylinderMesh.new(); plc.top_radius = 0.18; plc.bottom_radius = 0.14; plc.height = 0.025; plc.radial_segments = 14
			plate.mesh = plc; plate.position = base + Vector3(-0.20, 0.015, 0.02); plate.material_override = _mat(Color(0.96, 0.96, 0.98), 0.35)
			store.add_child(plate)
			var tteok_m := _mat(Color(0.88, 0.16, 0.08), 0.22)
			for ti in range(5):
				var tk := MeshInstance3D.new()
				var tkc := CylinderMesh.new(); tkc.top_radius = 0.020; tkc.bottom_radius = 0.020; tkc.height = 0.12; tkc.radial_segments = 8
				tk.mesh = tkc; tk.position = base + Vector3(-0.26 + ti * 0.032, 0.045, 0.02)
				tk.rotation = Vector3(PI * 0.5, 0.35 * ti, 0.15); tk.material_override = tteok_m
				store.add_child(tk)
		"tteokbokki_shop":
			# 스테인리스 즉석 전골냄비 + 빨간 국물 + 떡볶이 떡 + 삼각 어묵 + 반숙 계란 2쪽!
			var pan := MeshInstance3D.new()
			var pnc := CylinderMesh.new(); pnc.top_radius = 0.26; pnc.bottom_radius = 0.22; pnc.height = 0.09; pnc.radial_segments = 16
			pan.mesh = pnc; pan.position = base + Vector3(0, 0.045, 0); pan.material_override = _mat(Color(0.76, 0.78, 0.82), 0.22, 0.80)
			store.add_child(pan)
			var sauce := MeshInstance3D.new()
			var scc := CylinderMesh.new(); scc.top_radius = 0.24; scc.bottom_radius = 0.24; scc.height = 0.02; scc.radial_segments = 16
			sauce.mesh = scc; sauce.position = base + Vector3(0, 0.088, 0); sauce.material_override = _mat(Color(0.86, 0.14, 0.08), 0.16)
			store.add_child(sauce)
			var tteok_m := _mat(Color(0.94, 0.34, 0.20), 0.28)
			var eomuk_m := _mat(Color(0.88, 0.56, 0.26), 0.42)
			for ti in range(6):
				var tk := MeshInstance3D.new()
				var tkc := CylinderMesh.new(); tkc.top_radius = 0.022; tkc.bottom_radius = 0.022; tkc.height = 0.13; tkc.radial_segments = 8
				tk.mesh = tkc; tk.position = base + Vector3(-0.12 + (ti % 3) * 0.09, 0.105, -0.05 + (ti / 3) * 0.10)
				tk.rotation = Vector3(PI * 0.5, ti * 0.6, 0.1); tk.material_override = tteok_m
				store.add_child(tk)
			_box(Vector3(0.11, 0.02, 0.09), base + Vector3(-0.10, 0.11, 0.06), eomuk_m, 0.4, store)
			var egg := MeshInstance3D.new()
			var egc := CylinderMesh.new(); egc.top_radius = 0.05; egc.bottom_radius = 0.05; egc.height = 0.025; egc.radial_segments = 10
			egg.mesh = egc; egg.position = base + Vector3(0.12, 0.108, 0.05); egg.material_override = _mat(Color(0.98, 0.96, 0.90), 0.35)
			store.add_child(egg)
		"bungeoppang_shop":
			# 스텐 철망 위 노릇노릇한 황금 붕어빵 3마리 (물고기 몸통 + 꼬리지느러미)!
			var grill_m := _mat(Color(0.75, 0.78, 0.82), 0.25, 0.80)
			_box(Vector3(0.72, 0.02, 0.42), base + Vector3(0, 0.015, 0), grill_m, 0.0, store)
			var fish_m := _mat(Color(0.84, 0.52, 0.16), 0.52)
			var tail_m := _mat(Color(0.76, 0.44, 0.12), 0.55)
			for fi in range(3):
				var fx := -0.22 + fi * 0.22
				var body := MeshInstance3D.new()
				var bs := SphereMesh.new(); bs.radius = 0.075; bs.height = 0.20; bs.radial_segments = 10; bs.rings = 6
				body.mesh = bs; body.scale = Vector3(1.15, 0.48, 0.72)
				body.position = base + Vector3(fx, 0.065, 0.02); body.rotation.y = 0.25; body.material_override = fish_m
				store.add_child(body)
				_box(Vector3(0.08, 0.035, 0.09), base + Vector3(fx + 0.09, 0.065, -0.02), tail_m, 0.25, store)
		"roastery_cafe":
			# 도자기 받침접시 + 라떼아트 머그컵 + 원목 접시 위 초코칩 쿠키 2개!
			var cup_m := _mat(Color(0.96, 0.94, 0.90), 0.25)
			var saucer := MeshInstance3D.new()
			var sac := CylinderMesh.new(); sac.top_radius = 0.13; sac.bottom_radius = 0.09; sac.height = 0.02; sac.radial_segments = 14
			saucer.mesh = sac; saucer.position = base + Vector3(-0.16, 0.012, 0.02); saucer.material_override = cup_m
			store.add_child(saucer)
			var mug := MeshInstance3D.new()
			var mc := CylinderMesh.new(); mc.top_radius = 0.085; mc.bottom_radius = 0.065; mc.height = 0.13; mc.radial_segments = 14
			mug.mesh = mc; mug.position = base + Vector3(-0.16, 0.082, 0.02); mug.material_override = cup_m
			store.add_child(mug)
			var foam := MeshInstance3D.new()
			var fc := CylinderMesh.new(); fc.top_radius = 0.078; fc.bottom_radius = 0.078; fc.height = 0.018; fc.radial_segments = 14
			foam.mesh = fc; foam.position = base + Vector3(-0.16, 0.148, 0.02); foam.material_override = _mat(Color(0.76, 0.56, 0.36), 0.40)
			store.add_child(foam)
			# 쿠키 접시 + 초코칩 쿠키 2개
			var cplate := MeshInstance3D.new()
			var cpc := CylinderMesh.new(); cpc.top_radius = 0.15; cpc.bottom_radius = 0.12; cpc.height = 0.02; cpc.radial_segments = 14
			cplate.mesh = cpc; cplate.position = base + Vector3(0.18, 0.012, 0.02); cplate.material_override = _mat(Color(0.68, 0.46, 0.28), 0.65)
			store.add_child(cplate)
			var ck_m := _mat(Color(0.78, 0.54, 0.26), 0.68)
			for cx in [0.13, 0.23]:
				var ck := MeshInstance3D.new()
				var ckc := CylinderMesh.new(); ckc.top_radius = 0.062; ckc.bottom_radius = 0.062; ckc.height = 0.024; ckc.radial_segments = 10
				ck.mesh = ckc; ck.position = base + Vector3(cx, 0.036, 0.02); ck.material_override = ck_m
				store.add_child(ck)
		"flower_boutique":
			# 양철 화병 2개 + 핑크 튤립 & 빨간 장미 미니 꽃다발 3D 모형!
			var tin_m := _mat(Color(0.72, 0.75, 0.78), 0.32, 0.65)
			var stem_m := _mat(Color(0.24, 0.58, 0.26), 0.65)
			var f_cols := [Color(0.96, 0.38, 0.56), Color(0.98, 0.78, 0.20), Color(0.88, 0.14, 0.20), Color(0.98, 0.76, 0.86)]
			for vi in range(2):
				var vx := -0.18 + vi * 0.36
				var vase := MeshInstance3D.new()
				var vc := CylinderMesh.new(); vc.top_radius = 0.10; vc.bottom_radius = 0.075; vc.height = 0.18; vc.radial_segments = 12
				vase.mesh = vc; vase.position = base + Vector3(vx, 0.09, 0); vase.material_override = tin_m
				store.add_child(vase)
				for bi in range(4):
					var ba := float(bi) * TAU / 4.0
					var bx := vx + cos(ba) * 0.048
					var bz := sin(ba) * 0.048
					var st := MeshInstance3D.new()
					var stc := CylinderMesh.new(); stc.top_radius = 0.008; stc.bottom_radius = 0.008; stc.height = 0.14; stc.radial_segments = 6
					st.mesh = stc; st.position = base + Vector3(bx, 0.22, bz); st.material_override = stem_m
					store.add_child(st)
					var fl := MeshInstance3D.new()
					var fls := SphereMesh.new(); fls.radius = 0.042; fls.height = 0.068; fls.radial_segments = 8; fls.rings = 5
					fl.mesh = fls; fl.position = base + Vector3(bx, 0.29, bz); fl.material_override = _mat(f_cols[(vi * 2 + bi) % 4], 0.50)
					store.add_child(fl)
		"fancy_stationery":
			# 파스텔 캐릭터 다이어리 2권 + 마스킹테이프 3롤 + 파스텔 펜꽂이!
			_box(Vector3(0.20, 0.24, 0.04), base + Vector3(-0.22, 0.12, -0.04), _mat(Color(0.98, 0.76, 0.84), 0.55), 0.15, store)
			_box(Vector3(0.20, 0.24, 0.04), base + Vector3(-0.02, 0.12, -0.02), _mat(Color(0.76, 0.88, 0.98), 0.55), -0.10, store)
			var tape_cols := [Color(0.98, 0.68, 0.76), Color(0.98, 0.88, 0.52), Color(0.72, 0.92, 0.78)]
			for ti in range(3):
				var tp := MeshInstance3D.new()
				var tpt := TorusMesh.new(); tpt.inner_radius = 0.022; tpt.outer_radius = 0.044; tpt.rings = 10; tpt.ring_segments = 6
				tp.mesh = tpt; tp.position = base + Vector3(0.14 + ti * 0.08, 0.045, 0.06); tp.rotation.x = PI * 0.5
				tp.material_override = _mat(tape_cols[ti], 0.45)
				store.add_child(tp)
			# 파스텔 필통 + 펜 3자루
			var cup := MeshInstance3D.new()
			var cc := CylinderMesh.new(); cc.top_radius = 0.055; cc.bottom_radius = 0.05; cc.height = 0.12; cc.radial_segments = 10
			cup.mesh = cc; cup.position = base + Vector3(0.26, 0.06, -0.08); cup.material_override = _mat(Color(0.94, 0.92, 0.98), 0.35)
			store.add_child(cup)
			for pi in range(3):
				var pen := MeshInstance3D.new()
				var penc := CylinderMesh.new(); penc.top_radius = 0.008; penc.bottom_radius = 0.008; penc.height = 0.20; penc.radial_segments = 6
				pen.mesh = penc; pen.position = base + Vector3(0.24 + pi * 0.02, 0.14, -0.08); pen.rotation.z = -0.15 + pi * 0.15
				pen.material_override = _mat(tape_cols[pi], 0.40)
				store.add_child(pen)

## 매장 컨셉별 전용 3D 소품·분위기 장식 (가벼운 프리미티브로 프레임 유지!)
func _add_store_theme_props(store: Node3D, theme: String) -> void:
	match theme:
		"ramen_izakaya":
			# 붉은 이자카야 초롱등 2개 (.glb 적용, 미존재 시 구 폴백) + 천장 노렌(포렴) 4장
			var lantern_m := _mat(Color(0.95, 0.24, 0.16), 0.35, 0.0, 1.4)
			var noren_m := _mat(Color(0.62, 0.12, 0.12), 0.75)
			for lx in [-1.8, 1.8]:
				if not _spawn_glb_fixture(store, "prop_lantern", Vector3(lx, 2.55, 2.42), 0.0, 1.0):
					var lt := MeshInstance3D.new()
					var sp := SphereMesh.new(); sp.radius = 0.20; sp.height = 0.50; sp.radial_segments = 10; sp.rings = 6
					lt.mesh = sp; lt.position = Vector3(lx, 2.55, 2.42); lt.material_override = lantern_m
					store.add_child(lt)
			for nx in [-1.35, -0.45, 0.45, 1.35]:
				_box(Vector3(0.76, 0.62, 0.04), Vector3(nx, 2.86, 2.48), noren_m, 0.0, store)
		"pocha_retro":
			# 줄무늬 주황 포차 천막 + 어묵탕 냄비
			var stripe_m := _mat(Color(0.98, 0.94, 0.86), 0.6)
			for sx in [-1.8, -0.6, 0.6, 1.8]:
				_box(Vector3(0.58, 0.16, 0.88), Vector3(sx, 3.13, 2.86), stripe_m, 0.0, store).rotation.x = 0.28
			_box(Vector3(0.75, 0.22, 0.48), Vector3(-0.95, 0.73, -1.05), _mat(Color(0.75, 0.78, 0.82), 0.25, 0.75), 0.0, store)
		"tteokbokki_shop":
			# 레드/화이트 분식 스트라이프 어닝 + 떡볶이 철판
			var stripe_m := _mat(Color(0.98, 0.96, 0.92), 0.6)
			for sx in [-1.8, -0.6, 0.6, 1.8]:
				_box(Vector3(0.58, 0.16, 0.88), Vector3(sx, 3.13, 2.86), stripe_m, 0.0, store).rotation.x = 0.28
		"bungeoppang_shop":
			# 따뜻한 우드 기둥 + 골드 펜던트 조명 2개 + 붕어빵 틀
			var wood_m := _mat(Color(0.82, 0.62, 0.38), 0.62)
			var gold_m := _mat(Color(0.96, 0.78, 0.34), 0.25, 0.6, 0.9)
			for kx in [-2.25, 2.25]:
				_box(Vector3(0.12, 3.1, 0.12), Vector3(kx, 1.55, 2.45), wood_m, 0.0, store)
			for px in [-0.75, 0.75]:
				var lamp := MeshInstance3D.new()
				var lc := CylinderMesh.new(); lc.top_radius = 0.06; lc.bottom_radius = 0.20; lc.height = 0.18; lc.radial_segments = 10
				lamp.mesh = lc; lamp.position = Vector3(px, 2.75, -1.0); lamp.material_override = gold_m
				store.add_child(lamp)
		"roastery_cafe":
			# 에스프레소 머신 + 유리 쿠키 쇼케이스
			var chrome_m := _mat(Color(0.82, 0.85, 0.88), 0.18, 0.85)
			_box(Vector3(0.68, 0.52, 0.46), Vector3(-0.98, 0.88, -1.05), chrome_m, 0.0, store)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.90, 0.96, 1.0, 0.32)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.06
			_box(Vector3(0.75, 0.44, 0.48), Vector3(0.98, 0.84, -1.05), glass, 0.0, store)
		"flower_boutique":
			# 싱그러운 입구 꽃 화분 2개
			var pot_m := _mat(Color(0.72, 0.75, 0.78), 0.35, 0.6)
			for fx in [-1.8, 1.8]:
				var p := MeshInstance3D.new()
				var pc := CylinderMesh.new(); pc.top_radius = 0.26; pc.bottom_radius = 0.20; pc.height = 0.42; pc.radial_segments = 12
				p.mesh = pc; p.position = Vector3(fx, 0.21, 1.8); p.material_override = pot_m
				store.add_child(p)
				var b := MeshInstance3D.new()
				var bs := SphereMesh.new(); bs.radius = 0.34; bs.height = 0.52; bs.radial_segments = 10; bs.rings = 6
				b.mesh = bs; b.position = Vector3(fx, 0.62, 1.8); b.material_override = _mat(Color(0.98, 0.58, 0.72) if fx < 0 else Color(0.98, 0.82, 0.26), 0.6)
				store.add_child(b)
		"fancy_stationery":
			# 파스텔 핑크/민트 장식 아치 라인
			_box(Vector3(4.6, 0.10, 0.08), Vector3(0, 3.16, 2.58), _mat(Color(0.98, 0.72, 0.84), 0.3, 0.0, 0.8), 0.0, store)

# ==============================================================================
# 3. 남쪽: 석촌호수 스타일 초대형 산책 공원 + 중앙 매직 아일랜드 놀이기구!
#    호수 중심 (0, 44), 반경 21m 대형 호수 + 벚꽃 산책로 루프 + 나무 다리 + 중앙 섬 놀이기구 3종
# ==============================================================================
func _spawn_q(res_path: String, pos: Vector3, rot_y: float = 0.0, scl: float = 1.0, cull_dist: float = 48.0) -> Node3D:
	if not _q_cache.has(res_path):
		if not ResourceLoader.exists(res_path):
			return null
		_q_cache[res_path] = load(res_path)
	var packed: PackedScene = _q_cache[res_path]
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * scl
	_apply_q_cull(inst, cull_dist)
	add_child(inst)
	return inst

func _apply_q_cull(n: Node, cull_dist: float) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = cull_dist
		mi.visibility_range_end_margin = 3.5
	for ch in n.get_children():
		_apply_q_cull(ch, cull_dist)

func _build_park_zone(world: VillageWorld) -> void:
	var lake_c := Vector3(0.0, 0.0, 44.0)
	var path_m := _mat(Color(0.86, 0.81, 0.72), 0.86)
	var stone_m := _mat(Color(0.76, 0.78, 0.82), 0.70)
	var wood_m := _mat(Color(0.64, 0.44, 0.26), 0.74)
	var rail_m := _mat(Color(0.46, 0.30, 0.18), 0.76)
	var grass_island_m := _mat(Color(0.38, 0.68, 0.34), 0.86)
	var water_m := StandardMaterial3D.new()
	water_m.albedo_color = Color(0.20, 0.64, 0.86, 0.88)
	water_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_m.roughness = 0.08

	# 광장 → 라면호수 공원 진입 산책로 + 앞·뒤 양면 고급 입구 아치 ('매직 아일랜드' 문구 제거!)
	_box(Vector3(4.8, 0.04, 10.0), Vector3(0.0, 0.01, 20.0), path_m)
	var arch_m := _mat(Color(0.92, 0.50, 0.62), 0.50)
	for ax in [-3.1, 3.1]:
		_box(Vector3(0.36, 4.4, 0.36), Vector3(ax, 2.2, 18.8), arch_m)
	_box(Vector3(7.0, 1.35, 0.34), Vector3(0.0, 4.35, 18.8), arch_m)
	if ResourceLoader.exists("res://assets/props/park_arch_sign.png"):
		var ptex: Texture2D = load("res://assets/props/park_arch_sign.png")
		var pmat := StandardMaterial3D.new(); pmat.albedo_texture = ptex; pmat.roughness = 0.30
		for side in [[0.19, 0.0], [-0.19, PI]]:
			var pq := MeshInstance3D.new()
			var pqm := QuadMesh.new(); pqm.size = Vector2(6.5, 1.25)
			pq.mesh = pqm; pq.position = Vector3(0.0, 4.35, 18.8 + side[0]); pq.rotation.y = side[1]
			pq.material_override = pmat
			add_child(pq)

	# 1) 초대형 호수 수면 (y=+0.004로 잔디(-0.02) 위, 섬(+0.025)·다리(+0.038) 아래에 완벽 정렬!)
	var lake := MeshInstance3D.new()
	var lc := CylinderMesh.new()
	lc.top_radius = 21.8; lc.bottom_radius = 21.8; lc.height = 0.02; lc.radial_segments = 36
	lake.mesh = lc; lake.position = lake_c + Vector3(0, -0.006, 0); lake.material_override = water_m
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)
	# 호수 외곽 석재 호안 테두리 (깔끔한 산책로 경계선)
	var shore_ring := MeshInstance3D.new()
	var srt := TorusMesh.new(); srt.inner_radius = 21.5; srt.outer_radius = 22.3; srt.rings = 36; srt.ring_segments = 8
	shore_ring.mesh = srt; shore_ring.scale = Vector3(1.0, 0.35, 1.0)
	shore_ring.position = lake_c + Vector3(0, 0.02, 0); shore_ring.material_override = stone_m
	shore_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shore_ring)

	# 산책로 원형 링 (24각 세그먼트로 부드러운 석촌호수 산책로 구현!)
	var walk_r := 24.4
	for i in range(24):
		var a := float(i) * TAU / 24.0
		var seg_pos := lake_c + Vector3(sin(a) * walk_r, 0.012, cos(a) * walk_r)
		_box(Vector3(6.8, 0.03, 4.8), seg_pos, path_m, a)

	# 1-1) 실제 공원 느낌: 서쪽 입구 광장 석재 분수대 + 공원 쉼터 파고라 2곳 + 화단 10곳 + 피크닉 돗자리 3곳 + 호수 오리배 3척!
	var f_pos := Vector3(-6.8, 0.0, 21.6)
	var f_basin := MeshInstance3D.new()
	var fbc := CylinderMesh.new(); fbc.top_radius = 2.0; fbc.bottom_radius = 2.2; fbc.height = 0.44; fbc.radial_segments = 18
	f_basin.mesh = fbc; f_basin.position = f_pos + Vector3(0, 0.22, 0); f_basin.material_override = stone_m
	f_basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f_basin)
	var f_water := MeshInstance3D.new()
	var fwc := CylinderMesh.new(); fwc.top_radius = 1.78; fwc.bottom_radius = 1.78; fwc.height = 0.08; fwc.radial_segments = 16
	f_water.mesh = fwc; f_water.position = f_pos + Vector3(0, 0.42, 0); f_water.material_override = water_m
	f_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f_water)
	var f_pillar := MeshInstance3D.new()
	var fpc := CylinderMesh.new(); fpc.top_radius = 0.22; fpc.bottom_radius = 0.34; fpc.height = 1.35; fpc.radial_segments = 10
	f_pillar.mesh = fpc; f_pillar.position = f_pos + Vector3(0, 0.72, 0); f_pillar.material_override = stone_m
	f_pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f_pillar)
	_fountain_jet = MeshInstance3D.new()
	var fjc := CylinderMesh.new(); fjc.top_radius = 0.38; fjc.bottom_radius = 0.08; fjc.height = 0.95; fjc.radial_segments = 10
	_fountain_jet.mesh = fjc; _fountain_jet.position = f_pos + Vector3(0, 1.55, 0); _fountain_jet.material_override = water_m
	_fountain_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fountain_jet)
	world.add_zone_collider(f_pos.x, f_pos.z, 3.8, 3.8)

	# 공원 쉼터 파고라 2곳 (동·서 입구 잔디 옆)
	var pergola_roof_m := _mat(Color(0.56, 0.36, 0.22), 0.78)
	for px_sign in [-1.0, 1.0]:
		var pg := Vector3(px_sign * 16.5, 0.0, 23.8)
		for ox in [-1.35, 1.35]:
			for oz in [-1.05, 1.05]:
				_box(Vector3(0.16, 2.7, 0.16), pg + Vector3(ox, 1.35, oz), rail_m)
		_box(Vector3(3.4, 0.14, 2.8), pg + Vector3(0, 2.72, 0), pergola_roof_m)
		_box(Vector3(2.2, 0.08, 0.52), pg + Vector3(0, 0.42, 0), wood_m)

	# 호수 둘레 Quaternius 자연 화단·꽃덤불·바위·징검다리 배치
	var flower_models := [
		"res://assets/quaternius/Bush_Common_Flowers.glb",
		"res://assets/quaternius/Flower_3_Group.glb",
		"res://assets/quaternius/Flower_4_Group.glb",
		"res://assets/quaternius/Fern_1.glb",
	]
	for fi in range(14):
		var fa := float(fi) * TAU / 14.0 + 0.25
		if absf(sin(fa)) < 0.18:
			continue
		var fp := lake_c + Vector3(sin(fa) * 26.8, 0.0, cos(fa) * 26.8)
		_spawn_q(flower_models[fi % flower_models.size()], fp, fa, 1.05, 38.0)
		_spawn_q("res://assets/quaternius/Grass_Common_Tall.glb", fp + Vector3(0.9, 0, -0.5), fa + 0.7, 0.95, 32.0)

	var rock_models := ["res://assets/quaternius/Rock_Medium_1.glb", "res://assets/quaternius/Rock_Medium_2.glb"]
	for ri in range(10):
		var ra := float(ri) * TAU / 10.0 + 0.42
		if absf(sin(ra)) < 0.16:
			continue
		var rp := lake_c + Vector3(sin(ra) * 21.4, -0.05, cos(ra) * 21.4)
		_spawn_q(rock_models[ri % 2], rp, ra * 1.3, 0.75, 44.0)

	# 입구~분수대~호수 돌 징검다리 길
	for rpi in range(5):
		_spawn_q("res://assets/quaternius/RockPath_Round_Wide.glb", Vector3(-1.8 - float(rpi) * 1.15, 0.015, 20.6 + float(rpi % 2) * 0.35), float(rpi) * 0.6, 0.90, 36.0)

	var mat_picnic := [
		_mat(Color(0.94, 0.44, 0.44), 0.88),
		_mat(Color(0.42, 0.72, 0.92), 0.88),
		_mat(Color(0.96, 0.78, 0.38), 0.88),
	]
	for pi in range(3):
		var pa := 0.75 + float(pi) * 1.45
		var pp := lake_c + Vector3(sin(pa) * 29.2, 0.0, cos(pa) * 29.2)
		_box(Vector3(2.2, 0.03, 1.8), pp + Vector3(0, 0.02, 0), mat_picnic[pi], pa)
		_box(Vector3(0.42, 0.26, 0.32), pp + Vector3(0, 0.16, 0), wood_m, pa)

	# 호수 위를 유람하는 귀여운 오리배 3척
	_duck_fleet = Node3D.new()
	_duck_fleet.position = lake_c
	add_child(_duck_fleet)
	var duck_white := _mat(Color(0.98, 0.98, 0.96), 0.40)
	var duck_beak := _mat(Color(0.98, 0.56, 0.16), 0.45)
	for di in range(3):
		var da := float(di) * TAU / 3.0
		var boat := Node3D.new()
		boat.position = Vector3(cos(da) * 16.0, 0.04, sin(da) * 16.0)
		boat.rotation.y = -da
		_duck_fleet.add_child(boat)
		_box(Vector3(0.85, 0.38, 1.45), Vector3(0, 0.19, 0), duck_white, 0.0, boat)
		_box(Vector3(0.32, 0.46, 0.38), Vector3(0, 0.54, 0.52), duck_white, 0.0, boat)
		_box(Vector3(0.22, 0.12, 0.24), Vector3(0, 0.56, 0.78), duck_beak, 0.0, boat)

	# 2) 호수 둘레 Quaternius 리얼 나무 16그루 + 이중 가로등 8개 + 등받이 공원 벤치 6곳 + 연꽃 수련 6곳!
	var sakura_m1 := _mat(Color(0.98, 0.70, 0.80), 0.78)
	var green_m2 := _mat(Color(0.34, 0.68, 0.36), 0.82)
	var lamp_post_m := _mat(Color(0.20, 0.22, 0.26), 0.45, 0.5)
	var lamp_glow_m := _mat(Color(1.0, 0.92, 0.68), 0.2, 0.0, 2.2)

	var park_tree_models := [
		"res://assets/quaternius/CommonTree_1.glb",
		"res://assets/quaternius/CommonTree_2.glb",
		"res://assets/quaternius/Pine_1.glb",
		"res://assets/quaternius/CommonTree_3.glb",
		"res://assets/quaternius/Pine_2.glb",
		"res://assets/quaternius/TwistedTree_1.glb",
	]
	for i in range(16):
		var a := float(i) * TAU / 16.0 + 0.12
		if absf(sin(a)) < 0.16:
			continue
		var tr_pos := lake_c + Vector3(sin(a) * 28.2, 0.0, cos(a) * 28.2)
		var scl := 0.76 + float(i % 3) * 0.08
		_spawn_q(park_tree_models[i % park_tree_models.size()], tr_pos, a * 1.7, scl, 68.0)

	var pc := CylinderMesh.new(); pc.top_radius = 0.07; pc.bottom_radius = 0.11; pc.height = 3.7; pc.radial_segments = 8
	var bs := SphereMesh.new(); bs.radius = 0.22; bs.height = 0.40; bs.radial_segments = 8; bs.rings = 5
	for i in range(8):
		var a := float(i) * TAU / 8.0 + 0.38
		var lp := lake_c + Vector3(sin(a) * 22.4, 0.0, cos(a) * 22.4)
		var post := MeshInstance3D.new()
		post.mesh = pc; post.position = lp + Vector3(0, 1.85, 0); post.material_override = lamp_post_m
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(post)
		_box(Vector3(0.95, 0.07, 0.07), lp + Vector3(0, 3.65, 0), lamp_post_m, a)
		for bx in [-0.42, 0.42]:
			var bulb := MeshInstance3D.new()
			bulb.mesh = bs
			bulb.position = lp + Vector3(cos(a) * bx, 3.50, -sin(a) * bx)
			bulb.material_override = lamp_glow_m
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(bulb)

	# 등받이·팔걸이가 있는 실제 공원형 벤치 6곳
	var leg_m := _mat(Color(0.24, 0.22, 0.20), 0.75)
	for i in range(6):
		var a := float(i) * TAU / 6.0 + 0.52
		var bp := lake_c + Vector3(sin(a) * 25.6, 0.0, cos(a) * 25.6)
		var b_node := Node3D.new()
		b_node.position = bp; b_node.rotation.y = a
		add_child(b_node)
		_box(Vector3(2.2, 0.08, 0.50), Vector3(0, 0.40, 0), wood_m, 0.0, b_node)
		_box(Vector3(2.2, 0.36, 0.07), Vector3(0, 0.72, 0.23), wood_m, 0.0, b_node)
		for blx in [-0.92, 0.92]:
			_box(Vector3(0.10, 0.42, 0.42), Vector3(blx, 0.21, 0), leg_m, 0.0, b_node)
			_box(Vector3(0.08, 0.22, 0.46), Vector3(blx, 0.54, 0), leg_m, 0.0, b_node)
		var to_lake := (lake_c - bp).normalized()
		world.dining_seats.append({
			"seat_pos": bp,
			"look_pos": lake_c + Vector3(0, 1.2, 0),
			"center": bp + to_lake * 0.5,
		})

	# 호수 수면 연꽃·수련 군락 6곳
	var pad_mesh := CylinderMesh.new(); pad_mesh.top_radius = 0.55; pad_mesh.bottom_radius = 0.55; pad_mesh.height = 0.02; pad_mesh.radial_segments = 10
	var lotus_mesh := SphereMesh.new(); lotus_mesh.radius = 0.16; lotus_mesh.height = 0.22; lotus_mesh.radial_segments = 6; lotus_mesh.rings = 4
	for li in range(6):
		var la := float(li) * TAU / 6.0 + 0.25
		var lpos := lake_c + Vector3(sin(la) * 18.2, 0.015, cos(la) * 18.2)
		for off in [Vector3.ZERO, Vector3(0.9, 0.0, 0.5), Vector3(-0.7, 0.0, 0.8)]:
			var pad := MeshInstance3D.new()
			pad.mesh = pad_mesh; pad.position = lpos + off; pad.material_override = green_m2
			pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pad.visibility_range_end = 36.0
			add_child(pad)
		var fl := MeshInstance3D.new()
		fl.mesh = lotus_mesh; fl.position = lpos + Vector3(0, 0.10, 0); fl.material_override = sakura_m1
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.visibility_range_end = 34.0
		add_child(fl)

	# 수변 나무 전망 데크 (북동쪽 물가 z=22.6, x=+7.2)
	var deck_p := Vector3(7.2, 0.0, 22.8)
	_box(Vector3(4.8, 0.12, 3.6), deck_p + Vector3(0, 0.08, 0), wood_m)
	for dx in [-2.25, 2.25]:
		_box(Vector3(0.12, 0.80, 3.6), deck_p + Vector3(dx, 0.48, 0), rail_m)
	_box(Vector3(4.6, 0.10, 0.12), deck_p + Vector3(0, 0.84, 1.74), rail_m)

	# 3) 호수 중앙 놀이공원 섬 + 남북 개방형 난간·등불 나무 다리 2개!
	var island := MeshInstance3D.new()
	var ic := CylinderMesh.new()
	ic.top_radius = 11.4; ic.bottom_radius = 12.2; ic.height = 0.24; ic.radial_segments = 28
	island.mesh = ic; island.position = lake_c + Vector3(0, -0.095, 0); island.material_override = grass_island_m
	island.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(island)
	var island_ring := MeshInstance3D.new()
	var irt := TorusMesh.new(); irt.inner_radius = 11.1; irt.outer_radius = 11.6; irt.rings = 32; irt.ring_segments = 8
	island_ring.mesh = irt; island_ring.scale = Vector3(1.0, 0.35, 1.0)
	island_ring.position = lake_c + Vector3(0, 0.02, 0); island_ring.material_override = stone_m
	island_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(island_ring)
	var plaza_ring := MeshInstance3D.new()
	var prc := CylinderMesh.new()
	prc.top_radius = 8.8; prc.bottom_radius = 8.8; prc.height = 0.02; prc.radial_segments = 24
	plaza_ring.mesh = prc; plaza_ring.position = lake_c + Vector3(0, 0.022, 0); plaza_ring.material_override = path_m
	plaza_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plaza_ring)

	# 북쪽 다리 (z=22.0 ~ 33.4) & 남쪽 다리 (z=54.6 ~ 66.0) — 개방형 핸드레일 + 기둥 + 등불
	for bz in [27.7, 60.3]:
		_box(Vector3(3.8, 0.06, 12.4), Vector3(0.0, 0.03, bz), wood_m)
		for rx in [-1.84, 1.84]:
			_box(Vector3(0.14, 0.12, 12.4), Vector3(rx, 0.82, bz), rail_m)
			for pz_off in [-5.6, -2.8, 0.0, 2.8, 5.6]:
				_box(Vector3(0.16, 0.88, 0.16), Vector3(rx, 0.44, bz + pz_off), rail_m)
				if absf(pz_off) > 4.0 or pz_off == 0.0:
					var dl := MeshInstance3D.new()
					dl.mesh = bs; dl.position = Vector3(rx, 1.02, bz + pz_off); dl.material_override = lamp_glow_m
					dl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(dl)

	# 4) 중앙 섬 놀이기구 3종 (부드럽게 회전·작동!)
	# ① 대관람차 (Ferris Wheel) — 섬 서쪽 (-5.0, 44.0)
	var fw_base := lake_c + Vector3(-5.0, 0.02, 0.0)
	var steel_w := _mat(Color(0.94, 0.96, 0.98), 0.35, 0.45)
	var gold_m := _mat(Color(0.98, 0.78, 0.24), 0.30, 0.55)
	for fz in [-1.1, 1.1]:
		var leg1 := _box(Vector3(0.28, 7.6, 0.28), fw_base + Vector3(-1.3, 3.5, fz), steel_w)
		leg1.rotation.z = -0.34
		var leg2 := _box(Vector3(0.28, 7.6, 0.28), fw_base + Vector3(1.3, 3.5, fz), steel_w)
		leg2.rotation.z = 0.34
	_ferris_wheel = Node3D.new()
	_ferris_wheel.position = fw_base + Vector3(0, 6.8, 0)
	add_child(_ferris_wheel)
	var rim := MeshInstance3D.new()
	var rt := TorusMesh.new(); rt.inner_radius = 4.25; rt.outer_radius = 4.55; rt.rings = 24; rt.ring_segments = 8
	rim.mesh = rt; rim.rotation.x = PI * 0.5; rim.material_override = gold_m
	_ferris_wheel.add_child(rim)
	var gon_cols := [
		Color(0.98, 0.42, 0.48), Color(0.98, 0.76, 0.26), Color(0.36, 0.84, 0.58), Color(0.32, 0.68, 0.98),
		Color(0.76, 0.46, 0.96), Color(1.0, 0.58, 0.76), Color(0.34, 0.86, 0.86), Color(0.98, 0.54, 0.24),
	]
	for gi in range(8):
		var ga := float(gi) * TAU / 8.0
		var spoke := _box(Vector3(0.12, 8.8, 0.12), Vector3.ZERO, steel_w, 0.0, _ferris_wheel)
		spoke.rotation.z = ga
		var gx := cos(ga) * 4.4
		var gy := sin(ga) * 4.4
		_box(Vector3(0.95, 0.95, 1.15), Vector3(gx, gy, 0.0), _mat(gon_cols[gi], 0.42), 0.0, _ferris_wheel)
	world.add_zone_collider(fw_base.x, fw_base.z, 5.2, 3.2)

	# ② 회전목마 (Carousel) — 섬 동쪽 (+4.8, 43.2)
	var cr_base := lake_c + Vector3(4.8, 0.02, -0.8)
	var roof_c := MeshInstance3D.new()
	var rcone := CylinderMesh.new(); rcone.top_radius = 0.2; rcone.bottom_radius = 3.5; rcone.height = 1.8; rcone.radial_segments = 16
	roof_c.mesh = rcone; roof_c.position = cr_base + Vector3(0, 4.3, 0); roof_c.material_override = _mat(Color(0.94, 0.34, 0.42), 0.45)
	add_child(roof_c)
	var center_col := MeshInstance3D.new()
	var ccc := CylinderMesh.new(); ccc.top_radius = 0.42; ccc.bottom_radius = 0.52; ccc.height = 3.6; ccc.radial_segments = 12
	center_col.mesh = ccc; center_col.position = cr_base + Vector3(0, 1.8, 0); center_col.material_override = gold_m
	add_child(center_col)
	_carousel = Node3D.new()
	_carousel.position = cr_base
	add_child(_carousel)
	var plat := MeshInstance3D.new()
	var plc := CylinderMesh.new(); plc.top_radius = 3.3; plc.bottom_radius = 3.4; plc.height = 0.28; plc.radial_segments = 20
	plat.mesh = plc; plat.position = Vector3(0, 0.14, 0); plat.material_override = _mat(Color(0.98, 0.92, 0.80), 0.55)
	_carousel.add_child(plat)
	for hi in range(6):
		var ha := float(hi) * TAU / 6.0
		var hx := cos(ha) * 2.35
		var hz := sin(ha) * 2.35
		var pole := MeshInstance3D.new()
		var pcc := CylinderMesh.new(); pcc.top_radius = 0.05; pcc.bottom_radius = 0.05; pcc.height = 3.2; pcc.radial_segments = 6
		pole.mesh = pcc; pole.position = Vector3(hx, 1.7, hz); pole.material_override = gold_m
		_carousel.add_child(pole)
		_box(Vector3(0.42, 0.48, 0.88), Vector3(hx, 1.15 + (hi % 2) * 0.25, hz), _mat(gon_cols[hi], 0.45), -ha, _carousel)
	world.add_zone_collider(cr_base.x, cr_base.z, 6.2, 6.2)

	# ③ 자이로드롭 타워 (Mini Gyro-Drop) — 섬 남쪽 (0.0, 50.2)
	var gd_base := lake_c + Vector3(0.0, 0.35, 6.2)
	var tower := MeshInstance3D.new()
	var twc := CylinderMesh.new(); twc.top_radius = 0.55; twc.bottom_radius = 0.72; twc.height = 11.2; twc.radial_segments = 14
	tower.mesh = twc; tower.position = gd_base + Vector3(0, 5.6, 0); tower.material_override = _mat(Color(0.32, 0.66, 0.94), 0.35, 0.3)
	add_child(tower)
	var cap := MeshInstance3D.new()
	var capc := CylinderMesh.new(); capc.top_radius = 0.1; capc.bottom_radius = 1.4; capc.height = 1.0; capc.radial_segments = 12
	cap.mesh = capc; cap.position = gd_base + Vector3(0, 11.6, 0); cap.material_override = gold_m
	add_child(cap)
	_drop_ring = MeshInstance3D.new()
	var drt := TorusMesh.new(); drt.inner_radius = 1.1; drt.outer_radius = 1.85; drt.rings = 18; drt.ring_segments = 8
	_drop_ring.mesh = drt; _drop_ring.position = gd_base + Vector3(0, 2.0, 0)
	_drop_ring.material_override = _mat(Color(1.0, 0.46, 0.54), 0.30, 0.0, 0.85)
	add_child(_drop_ring)
	world.add_zone_collider(gd_base.x, gd_base.z, 2.2, 2.2)

func get_my_shop_data() -> Dictionary:
	return _my_shop_data.duplicate()

func save_my_shop(data: Dictionary) -> void:
	_my_shop_data = data.duplicate()
	var f := FileAccess.open(MY_SHOP_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_my_shop_data))
		f.close()
	_apply_my_shop_visual()

func _load_my_shop() -> void:
	if FileAccess.file_exists(MY_SHOP_SAVE_PATH):
		var f := FileAccess.open(MY_SHOP_SAVE_PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_my_shop_data = parsed
	_apply_my_shop_visual()

func _apply_my_shop_visual() -> void:
	if _my_shop_sign_label == null:
		return
	var sname: String = _my_shop_data.get("name", "내 가게 입점 자리")
	var cat: String = _my_shop_data.get("category", "")
	var desc: String = _my_shop_data.get("desc", "")
	var benefit: String = _my_shop_data.get("benefit", "")
	var cidx: int = int(_my_shop_data.get("color_idx", 0)) % SIGN_COLORS.size()
	_my_shop_sign_mat.albedo_color = SIGN_COLORS[cidx]
	_my_shop_sign_label.text = "[%s] [광고] %s" % [_my_shop_room_id, sname]
	_my_shop_desc_label.text = "%s\n%s\n혜택: %s" % [cat, desc, benefit]
