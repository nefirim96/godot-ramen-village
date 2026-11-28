class_name VillageWorld
extends Node3D

## 대형 한강 라면 뷔페 카페(26m x 16m) + 자연스러운 4단계 원웨이 동선(진열대 -> 토핑바 -> 조리기계 -> 실내/야외 식사)

# 3번 구역(우측 벽 한강라면 조리 라인) 메인 포트 위치 및 방향(홀 중앙 -X 방향을 바라봄)
const COOK_STATION_POS := Vector3(10.2, 0.96, -8.5)
const COOK_STATION_ROT_Y := -PI * 0.5
const COOK_INTERACT_POS := Vector3(8.2, 0.0, -8.5)

# 1번 구역(좌측 벽 라면 진열대) & 2번 구역(북쪽 셀프 토핑 바) 상호작용 위치
const SHELF_INTERACT_POS := Vector3(-9.5, 0.0, -8.5)
const TOPPING_INTERACT_POS := Vector3(0.0, 0.0, -13.0)

var dining_seats: Array[Dictionary] = []
var colliders: Array[Rect2] = []
var zones: VillageZones

var _sun: DirectionalLight3D
var _cafe_lamps: Array[OmniLight3D] = []
var _roof_node: Node3D
var _world_env: WorldEnvironment
var _time_mode: int = 0
var _q_cache: Dictionary = {}
var _font: Font

func _ready() -> void:
	_font = load("res://assets/fonts/NotoSansKR.ttf")
	_build_lighting()
	_build_ground()
	_build_grand_ramen_cafe()
	_build_indoor_dining_hall()
	_build_outdoor_picnic_tables()
	_build_zone_portals()
	_build_trees()
	set_time_mode(0)
	_batch_static_meshes.call_deferred()

## 정적 소품 메쉬를 머티리얼·셀 단위로 병합해 드로우콜을 줄인다 (회전 놀이기구·토글 지붕은 그룹 내부만 병합)
func _batch_static_meshes() -> void:
	var t0 := Time.get_ticks_msec()
	var groups: Array = []
	if _roof_node:
		groups.append(_roof_node)
	var animated: Array = []
	if zones:
		groups.append_array(zones.get_toggle_groups())
		animated = zones.get_animated_nodes()
	var stop: Array = groups + animated
	var protected: Array = zones.get_runtime_materials() if zones else []
	var canon := {}
	var total: Dictionary = StaticBatcher.batch(self, stop, 14.0, protected, canon)
	var roots: Array = groups.duplicate()
	if zones:
		roots.push_front(zones)
	for g in roots:
		var r: Dictionary = StaticBatcher.batch(g, stop, 14.0, protected, canon)
		total["merged"] = int(total["merged"]) + int(r["merged"])
		total["batches"] = int(total["batches"]) + int(r["batches"])
	print("[StaticBatcher] merged %d meshes into %d batches (%d ms)" % [total["merged"], total["batches"], Time.get_ticks_msec() - t0])

func _build_lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-46, 34, 0)
	_sun.shadow_enabled = false
	_sun.light_energy = 1.3
	add_child(_sun)

	for lp in [Vector3(-6.0, 4.4, -8.5), Vector3(0.0, 4.4, -10.5), Vector3(6.0, 4.4, -8.5)]:
		var lamp := OmniLight3D.new()
		lamp.position = lp
		lamp.omni_range = 15.0
		lamp.light_color = Color(1.0, 0.89, 0.72)
		lamp.light_energy = 0.95
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 22.0
		lamp.distance_fade_length = 6.0
		add_child(lamp)
		_cafe_lamps.append(lamp)

	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.72, 0.96)
	sky_mat.sky_horizon_color = Color(0.84, 0.92, 0.98)
	sky_mat.ground_bottom_color = Color(0.28, 0.42, 0.26)
	sky_mat.ground_horizon_color = Color(0.74, 0.84, 0.78)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.95, 0.92, 0.86)
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 48.0
	env.fog_depth_end = 120.0
	env.fog_light_color = Color(0.84, 0.92, 0.98)
	# 필름 톤매핑으로 하이라이트 과노출을 누르고, 대비·채도를 살짝 올려 장난감 같은 색감을 유지
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.tonemap_white = 5.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	# 밤 가로등 번짐용 글로우 (낮에는 끈다: 저사양 GPU 부담)
	env.glow_enabled = false
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_world_env.environment = env
	add_child(_world_env)

func _tex_mat(tex_path: String, uv_scale: Vector3, tint: Color = Color.WHITE, rough: float = 0.82) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	var tex: Texture2D = load(tex_path)
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = uv_scale
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	add_child(mi)
	return mi

func _color_mat(col: Color, rough: float = 0.72, metal: float = 0.0, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission_energy
	return m

func _sign_label(text: String, pos: Vector3, rot_y: float = 0.0, size: int = 44, col: Color = Color(1.0, 0.95, 0.82), px_size: float = 0.0085) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation.y = rot_y
	lbl.font = _font
	lbl.font_size = size
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.10, 0.08, 0.06)
	lbl.modulate = col
	lbl.pixel_size = px_size
	add_child(lbl)

func _build_ground() -> void:
	var grass_mat := _tex_mat("res://assets/textures/grass.jpg", Vector3(52, 52, 1), Color(0.90, 0.96, 0.86), 0.9)
	_box(Vector3(170.0, 0.2, 178.0), Vector3(-4.0, -0.12, 12.0), grass_mat)

	var plaza_mat := _tex_mat("res://assets/textures/plaza.jpg", Vector3(14, 14, 1), Color(0.98, 0.96, 0.92), 0.82)
	_box(Vector3(38.0, 0.08, 22.0), Vector3(0, -0.04, 6.5), plaza_mat)

func add_zone_collider(center_x: float, center_z: float, size_x: float, size_z: float) -> void:
	_add_collider(center_x, center_z, size_x, size_z)

func _add_collider(center_x: float, center_z: float, size_x: float, size_z: float) -> void:
	colliders.append(Rect2(center_x - size_x * 0.5, center_z - size_z * 0.5, size_x, size_z))

func resolve_collision(old_pos: Vector3, next_pos: Vector3, radius: float = 0.42) -> Vector3:
	# 이미 콜라이더 내부에 끼여 있는 경우(스폰/착석 해제 직후 등) 가장 가까운 바깥쪽으로 즉시 탈출시킴
	if _collides(old_pos.x, old_pos.z, radius):
		var p_rect := Rect2(old_pos.x - radius, old_pos.z - radius, radius * 2.0, radius * 2.0)
		var escaped := old_pos
		for c in colliders:
			if c.intersects(p_rect):
				var left := (old_pos.x + radius) - c.position.x
				var right := (c.position.x + c.size.x) - (old_pos.x - radius)
				var top := (old_pos.z + radius) - c.position.y
				var bottom := (c.position.y + c.size.y) - (old_pos.z - radius)
				var m := minf(minf(left, right), minf(top, bottom))
				if m == left:
					escaped.x = c.position.x - radius - 0.05
				elif m == right:
					escaped.x = c.position.x + c.size.x + radius + 0.05
				elif m == top:
					escaped.z = c.position.y - radius - 0.05
				else:
					escaped.z = c.position.y + c.size.y + radius + 0.05
				return escaped

	var res := Vector3(next_pos.x, old_pos.y, old_pos.z)
	if _collides(res.x, res.z, radius):
		res.x = old_pos.x
	res.z = next_pos.z
	if _collides(res.x, res.z, radius):
		res.z = old_pos.z
	return res

func _collides(x: float, z: float, r: float) -> bool:
	var p_rect := Rect2(x - r, z - r, r * 2.0, r * 2.0)
	for c in colliders:
		if c.intersects(p_rect):
			return true
	return false

func set_indoor_roof_hidden(hidden: bool) -> void:
	if _roof_node:
		_roof_node.visible = not hidden

func _build_grand_ramen_cafe() -> void:
	var wood_mat := _tex_mat("res://assets/textures/woodfloor.jpg", Vector3(11, 7, 1), Color(0.96, 0.88, 0.78), 0.68)
	var brick_mat := _tex_mat("res://assets/textures/brick.jpg", Vector3(10, 3, 1), Color(0.96, 0.85, 0.77), 0.84)
	var counter_mat := _color_mat(Color(0.84, 0.67, 0.46), 0.65)
	var top_mat := _color_mat(Color(0.96, 0.95, 0.92), 0.28)
	var roof_mat := _color_mat(Color(0.82, 0.26, 0.18), 0.58)
	var pillar_mat := _color_mat(Color(0.42, 0.28, 0.18), 0.72)

	# 초대형 실내 홀 바닥 (26m x 16m, 윗면 y=+0.008로 광장과 높이 일치 -> 발 파묻힘 완벽 해결!)
	_box(Vector3(26.0, 0.16, 16.0), Vector3(0, -0.072, -8.5), wood_mat)

	# 북/서/동 외벽 + 충돌 등록
	_box(Vector3(26.0, 5.2, 0.35), Vector3(0, 2.65, -16.5), brick_mat)
	_box(Vector3(0.35, 5.2, 16.0), Vector3(-13.0, 2.65, -8.5), brick_mat)
	_box(Vector3(0.35, 5.2, 16.0), Vector3(13.0, 2.65, -8.5), brick_mat)
	_add_collider(0.0, -16.5, 26.4, 0.6)
	_add_collider(-13.0, -8.5, 0.6, 16.4)
	_add_collider(13.0, -8.5, 0.6, 16.4)

	# 지붕은 별도 노드(_roof_node)로 묶어 실내 진입 시 자동 숨김 -> 천장 시야 가림 완벽 해결!
	_roof_node = Node3D.new()
	add_child(_roof_node)
	var roof_m := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(27.0, 0.40, 17.0)
	roof_m.mesh = rb
	roof_m.position = Vector3(0, 5.35, -8.5)
	roof_m.material_override = roof_mat
	_roof_node.add_child(roof_m)

	# 앞쪽 개방형 기둥 4개 + 충돌
	for px in [-12.7, -5.8, 5.8, 12.7]:
		_box(Vector3(0.40, 5.2, 0.40), Vector3(px, 2.65, -0.7), pillar_mat)
		_add_collider(px, -0.7, 0.5, 0.5)

	# 대형 전면 간판
	_box(Vector3(11.0, 1.25, 0.28), Vector3(0, 5.95, -0.35), _color_mat(Color(0.16, 0.12, 0.10), 0.4))
	_sign_label("보글보글 라면뷔페", Vector3(0, 5.95, -0.18), 0.0, 64, Color(1.0, 0.86, 0.36), 0.0098)

	# 동선 ① 좌측 벽: 12종 라면 뷔페 대형 진열대 + 충돌
	_box(Vector3(0.65, 3.4, 11.4), Vector3(-12.3, 1.78, -8.5), _color_mat(Color(0.44, 0.30, 0.18)))
	_add_collider(-12.1, -8.5, 1.1, 11.5)
	_sign_label("① 라면 뷔페 (12종)", Vector3(-11.8, 3.85, -8.5), PI * 0.5, 42, Color(1.0, 0.90, 0.52), 0.0085)

	for row in range(3):
		var sy := 1.05 + row * 0.86
		_box(Vector3(0.62, 0.08, 11.0), Vector3(-12.12, sy, -8.5), _color_mat(Color(0.66, 0.48, 0.30)))
		for col in range(4):
			var idx := row * 4 + col
			if idx >= RamenCatalog.RAMEN_MENU.size():
				continue
			var r: Dictionary = RamenCatalog.RAMEN_MENU[idx]
			var pack_tex := PackArtGenerator.get_pack_texture(r)
			var pack_mat := StandardMaterial3D.new()
			pack_mat.albedo_texture = pack_tex
			pack_mat.roughness = 0.32

			var pz := -12.5 + col * 2.65
			var body_mat := _color_mat(r["pack_color"], 0.45)
			for stack in range(3):
				var bz := pz + (stack - 1) * 0.62
				# 봉지 3D 두께 몸체 + 앞면 QuadMesh (1:1 풀 UV로 1픽셀도 짤리지 않음!)
				_box(Vector3(0.12, 0.72, 0.56), Vector3(-11.96, sy + 0.40, bz), body_mat)
				var front := MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(0.56, 0.72)
				front.mesh = qm
				front.position = Vector3(-11.895, sy + 0.40, bz)
				front.rotation.y = PI * 0.5
				front.material_override = pack_mat
				add_child(front)

	# 동선 ② 북쪽 중앙: 셀프 토핑 바 8종 (3D 밧드 + 양념 유리병 + 생계란판!) + 충돌
	_box(Vector3(10.8, 0.88, 1.8), Vector3(0, 0.48, -15.2), counter_mat)
	_box(Vector3(11.0, 0.08, 1.95), Vector3(0, 0.94, -15.2), top_mat)
	_add_collider(0.0, -15.2, 11.2, 2.1)
	_sign_label("② 셀프 토핑 바 (8종) · 한강라면 용기", Vector3(0, 2.55, -16.15), 0.0, 40, Color(0.76, 0.98, 0.72), 0.0085)

	for i in range(RamenCatalog.TOPPINGS.size()):
		var top: Dictionary = RamenCatalog.TOPPINGS[i]
		var tx := -4.2 + i * 1.20
		var tid: String = top["id"]
		_build_topping_bar_station(tid, Vector3(tx, 0.98, -15.2))
		_sign_label(top["name"], Vector3(tx, 1.56, -15.2), 0.0, 22, Color(1.0, 0.96, 0.85), 0.0055)

	# 동선 ③ 우측 벽: EZCOOK PRO 스타일 한강라면 조리 기계 4대 라인 + 충돌
	_box(Vector3(2.2, 0.88, 11.4), Vector3(10.6, 0.48, -8.5), counter_mat)
	_box(Vector3(2.35, 0.08, 11.6), Vector3(10.6, 0.94, -8.5), top_mat)
	_add_collider(10.6, -8.5, 2.5, 11.7)
	_sign_label("③ 한강라면 조리 기계 (EZCOOK PRO)", Vector3(11.9, 3.25, -8.5), -PI * 0.5, 42, Color(1.0, 0.68, 0.36), 0.0085)

	# 메인 조리 기계(z=-8.5) 양옆에 EZCOOK PRO 스타일 보조 기계 4대 배치
	var matte_black := _color_mat(Color(0.14, 0.15, 0.18), 0.36, 0.22)
	var steel := _color_mat(Color(0.82, 0.85, 0.88), 0.22, 0.78)
	var panel_tex: Texture2D = load("res://assets/props/hangang_machine_panel.png") if ResourceLoader.exists("res://assets/props/hangang_machine_panel.png") else null
	var panel_mat := StandardMaterial3D.new()
	if panel_tex:
		panel_mat.albedo_texture = panel_tex
		panel_mat.roughness = 0.22

	for mz in [-12.3, -10.4, -6.6, -4.7]:
		# 하단 인덕션 베이스 + 뒤쪽 기둥 + 상단 오버행 헤드
		_box(Vector3(1.18, 0.10, 0.92), Vector3(10.2, 1.03, mz), matte_black)
		_box(Vector3(0.32, 0.92, 0.88), Vector3(10.68, 1.50, mz), matte_black)
		_box(Vector3(0.68, 0.58, 0.88), Vector3(10.44, 1.72, mz), matte_black)
		# 전면 원형 터치 디스플레이 QuadMesh (1:1 풀 UV로 짤림 없음!)
		var disp := MeshInstance3D.new()
		var dqm := QuadMesh.new()
		dqm.size = Vector2(0.56, 0.56)
		disp.mesh = dqm
		disp.position = Vector3(10.095, 1.72, mz)
		disp.rotation.y = -PI * 0.5
		disp.material_override = panel_mat
		add_child(disp)
		# 수직 급수 노즐
		var noz := MeshInstance3D.new()
		var nc := CylinderMesh.new()
		nc.top_radius = 0.022
		nc.bottom_radius = 0.022
		nc.height = 0.14
		nc.radial_segments = 10
		noz.mesh = nc
		noz.position = Vector3(10.24, 1.38, mz)
		noz.material_override = steel
		add_child(noz)

	# 조리대 바닥 하이라이트 링
	var marker := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.65
	torus.outer_radius = 0.78
	torus.rings = 24
	torus.ring_segments = 6
	marker.mesh = torus
	marker.position = Vector3(COOK_INTERACT_POS.x, 0.025, COOK_INTERACT_POS.z)
	marker.material_override = _color_mat(Color(1.0, 0.78, 0.24), 0.4, 0.0, 0.65)
	add_child(marker)

func _build_topping_bar_station(tid: String, base_pos: Vector3) -> void:
	var steel := _color_mat(Color(0.84, 0.86, 0.90), 0.25, 0.55)
	var tray_inner := _color_mat(Color(0.68, 0.71, 0.76), 0.35, 0.45)

	match tid:
		"top_sesame_oil", "top_soy_sauce":
			# 참고 사진처럼 슬림한 투명 유리 양념병 2병 + 주황/검정 뚜껑!
			var is_oil := (tid == "top_sesame_oil")
			var liquid_col := Color(0.86, 0.62, 0.14) if is_oil else Color(0.18, 0.08, 0.04)
			var cap_col := Color(0.95, 0.52, 0.12) if is_oil else Color(0.12, 0.12, 0.14)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.92, 0.96, 1.0, 0.34)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.06
			# 받침 트레이
			_box(Vector3(0.76, 0.04, 0.62), base_pos + Vector3(0, 0.02, 0), _color_mat(Color(0.32, 0.34, 0.38), 0.7))
			for bx in [-0.16, 0.16]:
				var bp := base_pos + Vector3(bx, 0.04, 0)
				# 내부 액체
				var liq := MeshInstance3D.new()
				var lc := CylinderMesh.new()
				lc.top_radius = 0.072; lc.bottom_radius = 0.074; lc.height = 0.28; lc.radial_segments = 14
				liq.mesh = lc; liq.position = bp + Vector3(0, 0.145, 0)
				liq.material_override = _color_mat(liquid_col, 0.15)
				add_child(liq)
				# 외곽 유리병 + 병목
				var gl := MeshInstance3D.new()
				var gc := CylinderMesh.new()
				gc.top_radius = 0.080; gc.bottom_radius = 0.082; gc.height = 0.31; gc.radial_segments = 14
				gl.mesh = gc; gl.position = bp + Vector3(0, 0.155, 0); gl.material_override = glass
				add_child(gl)
				var neck := MeshInstance3D.new()
				var nc := CylinderMesh.new()
				nc.top_radius = 0.036; nc.bottom_radius = 0.052; nc.height = 0.11; nc.radial_segments = 12
				neck.mesh = nc; neck.position = bp + Vector3(0, 0.36, 0); neck.material_override = glass
				add_child(neck)
				# 뚜껑
				var cap := MeshInstance3D.new()
				var cc := CylinderMesh.new()
				cc.top_radius = 0.042; cc.bottom_radius = 0.042; cc.height = 0.065; cc.radial_segments = 12
				cap.mesh = cc; cap.position = bp + Vector3(0, 0.43, 0); cap.material_override = _color_mat(cap_col, 0.35)
				add_child(cap)
		"top_pepper_powder":
			# 스테인리스 뚜껑 + 투명 후추통 2개
			_box(Vector3(0.76, 0.04, 0.62), base_pos + Vector3(0, 0.02, 0), _color_mat(Color(0.32, 0.34, 0.38), 0.7))
			for bx in [-0.16, 0.16]:
				var bp := base_pos + Vector3(bx, 0.04, 0)
				var body := MeshInstance3D.new()
				var bc := CylinderMesh.new()
				bc.top_radius = 0.078; bc.bottom_radius = 0.082; bc.height = 0.24; bc.radial_segments = 14
				body.mesh = bc; body.position = bp + Vector3(0, 0.12, 0)
				body.material_override = _color_mat(Color(0.20, 0.18, 0.17), 0.75)
				add_child(body)
				var cap := MeshInstance3D.new()
				var cc := CylinderMesh.new()
				cc.top_radius = 0.072; cc.bottom_radius = 0.078; cc.height = 0.06; cc.radial_segments = 14
				cap.mesh = cc; cap.position = bp + Vector3(0, 0.26, 0); cap.material_override = steel
				add_child(cap)
		"top_egg":
			# 생계란 알맹이 6알이 담긴 종이 계란판!
			var carton := _color_mat(Color(0.74, 0.68, 0.56), 0.88)
			var egg_shell := _color_mat(Color(0.84, 0.62, 0.42), 0.42)
			_box(Vector3(0.84, 0.07, 0.62), base_pos + Vector3(0, 0.035, 0), carton)
			for r in range(2):
				for c in range(3):
					var egg := MeshInstance3D.new()
					var sp := SphereMesh.new()
					sp.radius = 0.095; sp.height = 0.24; sp.radial_segments = 12; sp.rings = 8
					egg.mesh = sp
					egg.position = base_pos + Vector3(-0.24 + c * 0.24, 0.13, -0.14 + r * 0.28)
					egg.material_override = egg_shell
					add_child(egg)
		_:
			# 스테인리스 밧드(통) + 3D 실제 재료 가득 채움 (대파 / 숙주 / 청양고추 / 다진마늘)
			_box(Vector3(0.88, 0.14, 0.84), base_pos + Vector3(0, 0.07, 0), steel)
			_box(Vector3(0.78, 0.04, 0.74), base_pos + Vector3(0, 0.13, 0), tray_inner)
			var top_y := base_pos.y + 0.17
			match tid:
				"top_leek":
					var g_m := _color_mat(Color(0.22, 0.68, 0.22), 0.42)
					var w_m := _color_mat(Color(0.90, 0.95, 0.82), 0.45)
					for k in range(18):
						var p := MeshInstance3D.new()
						var t := TorusMesh.new()
						t.inner_radius = 0.024; t.outer_radius = 0.052; t.rings = 10; t.ring_segments = 5
						p.mesh = t; p.scale = Vector3(1.0, 0.4, 1.0)
						p.position = Vector3(base_pos.x + randf_range(-0.28, 0.28), top_y + randf_range(0, 0.04), base_pos.z + randf_range(-0.26, 0.26))
						p.rotation = Vector3(randf_range(-0.3, 0.3), randf_range(0, TAU), randf_range(-0.3, 0.3))
						p.material_override = g_m if k % 3 != 0 else w_m
						add_child(p)
				"top_sprout":
					# 진짜 하얀 아삭 숙주 줄기 + 연노랑 콩 머리 수북이!
					var stem_m := _color_mat(Color(0.97, 0.96, 0.90), 0.38)
					var head_m := _color_mat(Color(0.94, 0.84, 0.46), 0.45)
					for _k in range(24):
						var px := base_pos.x + randf_range(-0.28, 0.28)
						var pz := base_pos.z + randf_range(-0.25, 0.25)
						var py := top_y + randf_range(0, 0.05)
						var st := MeshInstance3D.new()
						var cap := CapsuleMesh.new()
						cap.radius = 0.011; cap.height = 0.18; cap.radial_segments = 6; cap.rings = 2
						st.mesh = cap; st.position = Vector3(px, py, pz)
						st.rotation = Vector3(PI * 0.46 + randf_range(-0.2, 0.2), randf_range(0, TAU), randf_range(-0.25, 0.25))
						st.material_override = stem_m
						add_child(st)
						var hd := MeshInstance3D.new()
						var sp := SphereMesh.new()
						sp.radius = 0.018; sp.height = 0.032; sp.radial_segments = 6; sp.rings = 4
						hd.mesh = sp; hd.position = Vector3(px + 0.05, py + 0.01, pz)
						hd.material_override = head_m
						add_child(hd)
				"top_pepper":
					var p_m := _color_mat(Color(0.12, 0.48, 0.14), 0.35)
					for _k in range(16):
						var p := MeshInstance3D.new()
						var t := TorusMesh.new()
						t.inner_radius = 0.018; t.outer_radius = 0.040; t.rings = 10; t.ring_segments = 5
						p.mesh = t; p.scale = Vector3(1.0, 0.4, 1.0)
						p.position = Vector3(base_pos.x + randf_range(-0.28, 0.28), top_y + randf_range(0, 0.03), base_pos.z + randf_range(-0.26, 0.26))
						p.material_override = p_m
						add_child(p)
				"top_garlic":
					# 수북하게 쌓인 연노랑 다진마늘 알갱이 28개!
					var g_m := _color_mat(Color(0.96, 0.91, 0.68), 0.52)
					for _k in range(28):
						var d := MeshInstance3D.new()
						var b := BoxMesh.new()
						var sz := randf_range(0.032, 0.058)
						b.size = Vector3(sz, sz * 0.7, sz * 0.85)
						d.mesh = b
						var rad := randf_range(0.0, 0.24)
						var ang := randf_range(0.0, TAU)
						var mound_h := (1.0 - rad / 0.26) * 0.09
						d.position = Vector3(base_pos.x + cos(ang) * rad, top_y + mound_h, base_pos.z + sin(ang) * rad)
						d.rotation = Vector3(randf_range(0, 1), randf_range(0, TAU), randf_range(0, 1))
						d.material_override = g_m
						add_child(d)

func _build_indoor_dining_hall() -> void:
	# 동선 ④ 가게 중앙 넓은 실내 식사 테이블 4곳! (테이블 다리 4개 + 벤치 다리 각 2개씩)
	var wood := _color_mat(Color(0.76, 0.56, 0.36), 0.68)
	var leg := _color_mat(Color(0.26, 0.20, 0.16), 0.75)
	var indoor_pos := [
		Vector3(-4.0, 0.0, -10.0),
		Vector3(2.8, 0.0, -10.0),
		Vector3(-4.0, 0.0, -5.0),
		Vector3(2.8, 0.0, -5.0),
	]
	for p in indoor_pos:
		# 테이블 상판(y=0.62, 상면 0.66) + 다리 4개 — 의자(상면 0.44)와 22cm 차이로 먹기 편한 높이!
		_box(Vector3(2.4, 0.08, 1.30), p + Vector3(0, 0.62, 0), wood)
		for lx in [-0.95, 0.95]:
			for lz in [-0.46, 0.46]:
				_box(Vector3(0.11, 0.60, 0.11), p + Vector3(lx, 0.30, lz), leg)
		# 앞뒤 벤치 상판(상면 0.44) + 벤치 다리 각 2개씩 (테이블에 자연스럽게 밀착)
		for bz in [-0.98, 0.98]:
			_box(Vector3(2.1, 0.08, 0.42), p + Vector3(0, 0.40, bz), wood)
			for blx in [-0.80, 0.80]:
				_box(Vector3(0.10, 0.38, 0.32), p + Vector3(blx, 0.19, bz), leg)
		_add_collider(p.x, p.z, 2.45, 2.45)
		for side_z in [-0.94, 0.94]:
			dining_seats.append({
				"seat_pos": p + Vector3(0, 0.0, side_z),
				"look_pos": p + Vector3(0, 0.66, 0.0),
				"center": p,
			})

func _build_outdoor_picnic_tables() -> void:
	var table_wood := _color_mat(Color(0.76, 0.56, 0.36), 0.72)
	var leg_mat := _color_mat(Color(0.32, 0.26, 0.22), 0.75)
	var umbrella_colors := [
		Color(0.92, 0.36, 0.28),
		Color(0.24, 0.58, 0.88),
		Color(0.95, 0.74, 0.22),
		Color(0.28, 0.72, 0.48),
	]

	var positions := [
		Vector3(-7.0, 0.0, 4.5),
		Vector3(7.0, 0.0, 4.5),
		Vector3(-7.0, 0.0, 10.5),
		Vector3(7.0, 0.0, 10.5),
	]

	for i in range(positions.size()):
		var p: Vector3 = positions[i]
		_box(Vector3(2.4, 0.08, 1.30), p + Vector3(0, 0.62, 0), table_wood)
		for lx in [-0.95, 0.95]:
			for lz in [-0.46, 0.46]:
				_box(Vector3(0.11, 0.60, 0.11), p + Vector3(lx, 0.30, lz), leg_mat)
		for bz in [-0.98, 0.98]:
			_box(Vector3(2.2, 0.08, 0.42), p + Vector3(0, 0.40, bz), table_wood)
			for blx in [-0.82, 0.82]:
				_box(Vector3(0.10, 0.38, 0.32), p + Vector3(blx, 0.19, bz), leg_mat)
		_add_collider(p.x, p.z, 2.5, 2.45)

		var pole := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.04
		pc.bottom_radius = 0.045
		pc.height = 2.85
		pc.radial_segments = 8
		pole.mesh = pc
		pole.position = p + Vector3(0, 1.42, 0)
		pole.material_override = leg_mat
		add_child(pole)

		var umb := MeshInstance3D.new()
		var uc := CylinderMesh.new()
		uc.top_radius = 0.08
		uc.bottom_radius = 1.75
		uc.height = 0.46
		uc.radial_segments = 10
		umb.mesh = uc
		umb.position = p + Vector3(0, 2.95, 0)
		umb.material_override = _color_mat(umbrella_colors[i], 0.65)
		add_child(umb)

		for side_z in [-0.94, 0.94]:
			dining_seats.append({
				"seat_pos": p + Vector3(0, 0.0, side_z),
				"look_pos": p + Vector3(0, 0.66, 0.0),
				"center": p,
			})

func _build_zone_portals() -> void:
	# 2단계 3대 구역(아케이드 게임방 · 보글보글 공원 · 라면마을 아울렛) 실제 구축!
	zones = VillageZones.new()
	add_child(zones)
	zones.setup(self)

func _spawn_q(res_path: String, pos: Vector3, rot_y: float = 0.0, scl: float = 1.0, cull_dist: float = 55.0) -> Node3D:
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
		mi.visibility_range_end_margin = 4.0
	for ch in n.get_children():
		_apply_q_cull(ch, cull_dist)

func _build_trees() -> void:
	# Quaternius 스타일라이즈드 리얼 나무 8그루 (광장 외곽)
	var tree_models := [
		"res://assets/quaternius/CommonTree_1.glb",
		"res://assets/quaternius/CommonTree_2.glb",
		"res://assets/quaternius/CommonTree_3.glb",
		"res://assets/quaternius/Pine_1.glb",
	]
	var tree_pos := [
		Vector3(-16.2, 0, -14.0), Vector3(16.2, 0, -14.0),
		Vector3(-16.2, 0, 13.8), Vector3(16.2, 0, 13.8),
		Vector3(-11.5, 0, 17.5), Vector3(11.5, 0, 17.5),
		Vector3(-16.2, 0, 1.5), Vector3(16.2, 0, 1.5),
	]
	for i in range(tree_pos.size()):
		var p: Vector3 = tree_pos[i]
		_spawn_q(tree_models[i % tree_models.size()], p, float(i) * 1.1, 0.72, 62.0)

	# 광장 거리 화분, 안전 볼라드, 꽃덤불
	for pp in [
		Vector3(-11.8, 0, 0.2), Vector3(11.8, 0, 0.2),
		Vector3(-12.2, 0, 12.6), Vector3(12.2, 0, 12.6),
		Vector3(-4.2, 0, 14.8), Vector3(4.2, 0, 14.8),
	]:
		_spawn_q("res://assets/quaternius/Prop_Planter_Single.glb", pp, 0.0, 0.90, 40.0)
	for bp in [
		Vector3(-3.2, 0, 17.5), Vector3(3.2, 0, 17.5),
		Vector3(-15.5, 0, -2.5), Vector3(15.5, 0, -2.5),
	]:
		_spawn_q("res://assets/quaternius/Prop_Bollard.glb", bp, 0.0, 0.95, 36.0)
	for fp in [Vector3(-14.6, 0, 8.0), Vector3(14.6, 0, 8.0), Vector3(-14.6, 0, -8.5), Vector3(14.6, 0, -8.5)]:
		_spawn_q("res://assets/quaternius/Bush_Common_Flowers.glb", fp, 0.4, 0.85, 40.0)

	# 마을 외곽 도심 스카이라인 빌딩 6채 (배경 깊이감)
	var bld_specs := [
		{"m": "res://assets/quaternius/Building_Small_1.glb", "p": Vector3(-22.0, 0, -34.0), "r": 0.0, "s": 0.88},
		{"m": "res://assets/quaternius/Building_Medium_2_001.glb", "p": Vector3(0.0, 0, -36.0), "r": 0.0, "s": 0.86},
		{"m": "res://assets/quaternius/Building_Small_1.glb", "p": Vector3(22.0, 0, -34.0), "r": PI * 0.5, "s": 0.88},
		{"m": "res://assets/quaternius/Building_Medium_2_001.glb", "p": Vector3(46.0, 0, -14.0), "r": -PI * 0.5, "s": 0.85},
		{"m": "res://assets/quaternius/Building_Small_1.glb", "p": Vector3(46.0, 0, 22.0), "r": -PI * 0.5, "s": 0.85},
		{"m": "res://assets/quaternius/Building_Medium_2_001.glb", "p": Vector3(-48.0, 0, 20.0), "r": PI * 0.5, "s": 0.85},
	]
	for b in bld_specs:
		_spawn_q(b["m"], b["p"], b["r"], b["s"], 110.0)

	# 마을 광장 감성 가로등 4개 + 중앙 이정표!
	var post_m := _color_mat(Color(0.20, 0.22, 0.26), 0.45, 0.45)
	var glow_m := _color_mat(Color(1.0, 0.92, 0.68), 0.2, 0.0, 2.0)
	for lp in [Vector3(-12.5, 0, 1.8), Vector3(12.5, 0, 1.8), Vector3(-12.5, 0, 14.5), Vector3(12.5, 0, 14.5)]:
		var po := MeshInstance3D.new()
		var pc := CylinderMesh.new(); pc.top_radius = 0.07; pc.bottom_radius = 0.10; pc.height = 3.5; pc.radial_segments = 8
		po.mesh = pc; po.position = lp + Vector3(0, 1.75, 0); po.material_override = post_m
		add_child(po)
		var bl := MeshInstance3D.new()
		var bs := SphereMesh.new(); bs.radius = 0.22; bs.height = 0.42; bs.radial_segments = 8; bs.rings = 5
		bl.mesh = bs; bl.position = lp + Vector3(0, 3.62, 0); bl.material_override = glow_m
		add_child(bl)

	# 중앙 광장 양면 고급 나무 이정표 (양쪽 기둥 프레임으로 글자 가림 0%, 앞·뒤 모두 선명한 안내!)
	var sp_pos := Vector3(0.0, 0.0, 14.8)
	var frame_wood := _color_mat(Color(0.32, 0.22, 0.14), 0.72)
	var roof_cap := _color_mat(Color(0.22, 0.16, 0.12), 0.62)
	for sx in [-1.82, 1.82]:
		_box(Vector3(0.18, 3.05, 0.18), sp_pos + Vector3(sx, 1.52, 0), frame_wood)
	_box(Vector3(4.1, 0.18, 0.56), sp_pos + Vector3(0, 3.08, 0), roof_cap)
	_box(Vector3(3.52, 1.76, 0.14), sp_pos + Vector3(0, 2.02, 0), frame_wood)
	if ResourceLoader.exists("res://assets/props/signpost_front.png"):
		var ftex: Texture2D = load("res://assets/props/signpost_front.png")
		var fm := StandardMaterial3D.new(); fm.albedo_texture = ftex; fm.roughness = 0.35
		var fq := MeshInstance3D.new()
		var fqm := QuadMesh.new(); fqm.size = Vector2(3.38, 1.66)
		fq.mesh = fqm; fq.position = sp_pos + Vector3(0, 2.02, 0.085); fq.material_override = fm
		add_child(fq)
	if ResourceLoader.exists("res://assets/props/signpost_back.png"):
		var btex: Texture2D = load("res://assets/props/signpost_back.png")
		var bm := StandardMaterial3D.new(); bm.albedo_texture = btex; bm.roughness = 0.35
		var bq := MeshInstance3D.new()
		var bqm := QuadMesh.new(); bqm.size = Vector2(3.38, 1.66)
		bq.mesh = bqm; bq.position = sp_pos + Vector3(0, 2.02, -0.085); bq.rotation.y = PI; bq.material_override = bm
		add_child(bq)
	_add_collider(sp_pos.x, sp_pos.z, 3.8, 0.45)

func get_time_mode() -> int:
	return _time_mode

func cycle_time_mode() -> String:
	_time_mode = (_time_mode + 1) % 3
	return set_time_mode(_time_mode)

func set_time_mode(mode: int) -> String:
	_time_mode = mode % 3
	var env := _world_env.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky else null
	match _time_mode:
		0:
			_sun.light_color = Color(1.0, 0.97, 0.90)
			_sun.light_energy = 1.3
			for l in _cafe_lamps: l.light_energy = 0.85
			env.ambient_light_color = Color(0.95, 0.92, 0.86)
			env.ambient_light_energy = 0.62
			env.glow_enabled = false
			env.tonemap_exposure = 1.08
			env.fog_light_color = Color(0.82, 0.90, 0.96)
			env.fog_depth_begin = 48.0
			env.fog_depth_end = 120.0
			if sky_mat:
				sky_mat.sky_top_color = Color(0.42, 0.72, 0.96)
				sky_mat.sky_horizon_color = Color(0.84, 0.92, 0.98)
			return "한강 낮"
		1:
			_sun.light_color = Color(1.0, 0.68, 0.42)
			_sun.light_energy = 1.15
			for l in _cafe_lamps: l.light_energy = 1.35
			env.ambient_light_color = Color(0.98, 0.76, 0.58)
			env.ambient_light_energy = 0.5
			env.glow_enabled = false
			env.tonemap_exposure = 1.1
			env.fog_light_color = Color(0.96, 0.70, 0.52)
			env.fog_depth_begin = 44.0
			env.fog_depth_end = 115.0
			if sky_mat:
				sky_mat.sky_top_color = Color(0.44, 0.34, 0.58)
				sky_mat.sky_horizon_color = Color(0.98, 0.64, 0.42)
			return "한강 노을"
		_:
			_sun.light_color = Color(0.45, 0.56, 0.86)
			_sun.light_energy = 0.35
			for l in _cafe_lamps: l.light_energy = 1.95
			env.ambient_light_color = Color(0.40, 0.38, 0.52)
			env.ambient_light_energy = 0.42
			env.glow_enabled = true
			env.tonemap_exposure = 1.2
			env.fog_light_color = Color(0.10, 0.14, 0.24)
			env.fog_depth_begin = 40.0
			env.fog_depth_end = 105.0
			if sky_mat:
				sky_mat.sky_top_color = Color(0.06, 0.09, 0.18)
				sky_mat.sky_horizon_color = Color(0.14, 0.20, 0.34)
			return "한강 야경"
