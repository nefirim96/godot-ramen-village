class_name ShopEnvironment
extends Node3D

## 따뜻한 로우폴리 감성의 한강 라면가게 3D 공간 + 낮/노을/야간 분위기 전환

var _sun: DirectionalLight3D
var _warm_lamp: OmniLight3D
var _world_env: WorldEnvironment
var _window_sky_mat: StandardMaterial3D
var _time_mode: int = 0 # 0: 낮, 1: 한강 노을, 2: 야간 포차 감성

func _ready() -> void:
	_build_lighting()
	_build_room()
	_build_counter_and_shelf()
	_build_topping_bar_props()
	set_time_mode(0)

func _build_lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, 32, 0)
	_sun.shadow_enabled = false
	_sun.light_energy = 1.15
	add_child(_sun)

	_warm_lamp = OmniLight3D.new()
	_warm_lamp.position = Vector3(0.0, 2.5, 0.2)
	_warm_lamp.omni_range = 7.5
	_warm_lamp.light_color = Color(1.0, 0.86, 0.68)
	_warm_lamp.light_energy = 1.2
	add_child(_warm_lamp)

	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.84, 0.91, 0.96)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.90, 0.84)
	env.ambient_light_energy = 0.65
	_world_env.environment = env
	add_child(_world_env)

func _make_box(size: Vector3, pos: Vector3, color: Color, roughness: float = 0.72, metallic: float = 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	m.material_override = mat
	add_child(m)
	return m

func _build_room() -> void:
	# 따뜻한 우드 바닥
	_make_box(Vector3(10.0, 0.2, 8.0), Vector3(0, -0.1, 0), Color(0.68, 0.50, 0.34), 0.78)
	# 크림 톤 뒷벽
	_make_box(Vector3(10.0, 4.2, 0.2), Vector3(0, 2.0, -3.2), Color(0.96, 0.92, 0.84), 0.85)
	# 왼쪽 벽 (큰 한강 창문 프레임)
	_make_box(Vector3(0.2, 4.2, 8.0), Vector3(-4.6, 2.0, 0), Color(0.93, 0.88, 0.79), 0.85)

	# 창문 바깥 한강 뷰 패널
	var win := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(0.08, 2.2, 4.2)
	win.mesh = wb
	win.position = Vector3(-4.46, 2.1, -0.3)
	_window_sky_mat = StandardMaterial3D.new()
	_window_sky_mat.albedo_color = Color(0.54, 0.78, 0.96)
	_window_sky_mat.emission_enabled = true
	_window_sky_mat.emission = Color(0.42, 0.70, 0.94)
	_window_sky_mat.emission_energy_multiplier = 0.6
	win.material_override = _window_sky_mat
	add_child(win)

	# 창문 나무 테두리
	_make_box(Vector3(0.14, 0.12, 4.35), Vector3(-4.44, 3.22, -0.3), Color(0.48, 0.32, 0.18))
	_make_box(Vector3(0.14, 0.12, 4.35), Vector3(-4.44, 0.98, -0.3), Color(0.48, 0.32, 0.18))

	# 천장 펜던트 조명 갓
	var shade := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.10
	cyl.bottom_radius = 0.36
	cyl.height = 0.28
	shade.mesh = cyl
	shade.position = Vector3(0, 2.75, 0.15)
	var shade_mat := StandardMaterial3D.new()
	shade_mat.albedo_color = Color(0.95, 0.68, 0.22)
	shade_mat.roughness = 0.35
	shade.material_override = shade_mat
	add_child(shade)

func _build_counter_and_shelf() -> void:
	# 메인 라면 조리 카운터 (y=0.90 상판 위에 RamenPot이 올라감)
	_make_box(Vector3(4.8, 0.86, 1.9), Vector3(0, 0.43, 0.0), Color(0.84, 0.67, 0.46), 0.65)
	# 상판 대리석/밝은 우드
	_make_box(Vector3(5.0, 0.08, 2.05), Vector3(0, 0.88, 0.0), Color(0.96, 0.94, 0.90), 0.32)

	# 뒤쪽 라면 뷔페 진열대 (3단 선반 + 12종 라면 봉지 소품)
	_make_box(Vector3(4.2, 2.3, 0.45), Vector3(0, 1.15, -2.75), Color(0.46, 0.32, 0.20), 0.72)
	for row in range(3):
		var shelf_y := 0.85 + row * 0.52
		_make_box(Vector3(4.0, 0.06, 0.42), Vector3(0, shelf_y, -2.62), Color(0.62, 0.44, 0.28), 0.65)
		for col in range(4):
			var idx := row * 4 + col
			if idx >= RamenCatalog.RAMEN_MENU.size():
				continue
			var ramen: Dictionary = RamenCatalog.RAMEN_MENU[idx]
			var px := -1.45 + col * 0.96
			# 라면 봉지 2개씩 진열
			for stack in range(2):
				_make_box(
					Vector3(0.32, 0.36, 0.09),
					Vector3(px + stack * 0.24, shelf_y + 0.21, -2.55),
					ramen["pack_color"],
					0.42
				)

	# 앞쪽 나무 바 스툴 2개
	for sx in [-1.1, 1.1]:
		_make_box(Vector3(0.48, 0.08, 0.48), Vector3(sx, 0.62, 1.65), Color(0.76, 0.56, 0.36), 0.6)
		_make_box(Vector3(0.10, 0.60, 0.10), Vector3(sx, 0.30, 1.65), Color(0.34, 0.26, 0.20), 0.7)

func _build_topping_bar_props() -> void:
	# 카운터 우측 토핑 트레이 (8종 토핑 통)
	_make_box(Vector3(1.15, 0.08, 1.35), Vector3(1.65, 0.96, -0.05), Color(0.82, 0.84, 0.87), 0.28, 0.45)
	for i in range(RamenCatalog.TOPPINGS.size()):
		var top: Dictionary = RamenCatalog.TOPPINGS[i]
		var r := i / 2
		var c := i % 2
		var tx := 1.40 + c * 0.48
		var tz := -0.48 + r * 0.30
		_make_box(Vector3(0.36, 0.10, 0.22), Vector3(tx, 1.03, tz), Color(0.92, 0.93, 0.95), 0.25, 0.3)
		_make_box(Vector3(0.30, 0.04, 0.16), Vector3(tx, 1.08, tz), top["color"], 0.5)

func cycle_time_mode() -> String:
	_time_mode = (_time_mode + 1) % 3
	return set_time_mode(_time_mode)

func set_time_mode(mode: int) -> String:
	_time_mode = mode % 3
	var env := _world_env.environment
	match _time_mode:
		0: # 낮
			_sun.light_color = Color(1.0, 0.97, 0.90)
			_sun.light_energy = 1.15
			_warm_lamp.light_energy = 0.85
			env.background_color = Color(0.84, 0.91, 0.96)
			env.ambient_light_color = Color(0.95, 0.92, 0.86)
			env.ambient_light_energy = 0.68
			_window_sky_mat.albedo_color = Color(0.54, 0.78, 0.96)
			_window_sky_mat.emission = Color(0.42, 0.70, 0.94)
			return "한강 낮"
		1: # 노을
			_sun.light_color = Color(1.0, 0.68, 0.42)
			_sun.light_energy = 1.05
			_warm_lamp.light_energy = 1.35
			env.background_color = Color(0.94, 0.64, 0.46)
			env.ambient_light_color = Color(0.98, 0.76, 0.58)
			env.ambient_light_energy = 0.55
			_window_sky_mat.albedo_color = Color(0.96, 0.52, 0.30)
			_window_sky_mat.emission = Color(0.96, 0.45, 0.22)
			return "한강 노을"
		_: # 야간 포차 감성
			_sun.light_color = Color(0.45, 0.55, 0.85)
			_sun.light_energy = 0.35
			_warm_lamp.light_energy = 2.05
			env.background_color = Color(0.11, 0.14, 0.24)
			env.ambient_light_color = Color(0.42, 0.38, 0.52)
			env.ambient_light_energy = 0.38
			_window_sky_mat.albedo_color = Color(0.10, 0.15, 0.30)
			_window_sky_mat.emission = Color(0.16, 0.24, 0.48)
			return "한강 야경"
