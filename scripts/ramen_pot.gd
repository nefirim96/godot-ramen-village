class_name RamenPot
extends Node3D

## EZCOOK PRO 스타일 한강라면 조리 기계 + 실제 튜브형 뽀글면(네모/둥근) + 분말스프/다시마 + 접시 없는 3D 토핑 8종

signal state_changed(snapshot: Dictionary)
signal feedback_emitted(message: String, accent: Color)
signal cooking_finished(report: Dictionary)

enum Phase {
	IDLE,
	WATER_READY,
	COOKING,
	DONE,
}

var phase: Phase = Phase.IDLE
var current_ramen: Dictionary = RamenCatalog.RAMEN_MENU[0]
var current_water: Dictionary = RamenCatalog.WATER_MODES[1]
var heat_level: int = 0

var water_level: float = 0.0
var target_water_level: float = 0.0
var temperature: float = 22.0
var cook_elapsed: float = 0.0
var cook_progress: float = 0.0
var broth_darkness: float = 0.0
var oil_sheen: float = 0.0

var added_toppings: Array[Dictionary] = []
var _topping_counts: Dictionary = {}

var _induction_ring_mat: StandardMaterial3D
var _broth_mesh: MeshInstance3D
var _broth_mat: StandardMaterial3D
var _noodle_mesh: MeshInstance3D
var _noodle_mat: StandardMaterial3D
var _powder_group: Node3D
var _powder_mat: StandardMaterial3D
var _kelp_mesh: MeshInstance3D
var _square_noodle_array: ArrayMesh
var _round_noodle_array: ArrayMesh
var _bubbles: Array[Dictionary] = []
var _steam_particles: CPUParticles3D
var _toppings_root: Node3D
var _falling_toppings: Array[Dictionary] = []
var _water_stream: MeshInstance3D
var _sound: SoundFX

var _anim_time: float = 0.0
var _ui_emit_accum: float = 0.0

func _ready() -> void:
	_square_noodle_array = _generate_tube_noodle_mesh(false)
	_round_noodle_array = _generate_tube_noodle_mesh(true)
	_build_ezcook_machine_and_bowl()
	_build_broth()
	_build_noodles_and_powder()
	_build_bubbles_and_steam()
	_build_toppings_container()
	select_ramen(RamenCatalog.RAMEN_MENU[0]["id"])

func bind_sound(sfx: SoundFX) -> void:
	_sound = sfx

## 진짜 라면 사진처럼 둥근 튜브 단면의 촘촘한 꼬불꼬불 면발 3D 메시 (네모 건면 / 둥근 건면)
func _generate_tube_noodle_mesh(is_round: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var layers := 4
	var strands := 13
	var segs := 26
	var r := 0.0085 # 실제 라면 면발 굵기

	for layer in range(layers):
		var ly := float(layer) * 0.0145
		for s in range(strands):
			var ratio := (float(s) / float(strands - 1)) * 2.0 - 1.0
			var prev_ring: Array[Vector3] = []
			for seg in range(segs + 1):
				var u := (float(seg) / float(segs)) * 2.0 - 1.0
				var px := 0.0
				var pz := 0.0
				# 실제 라면의 촘촘한 잔물결(고주파 웨이브)
				var wave := sin(u * 24.0 + float(s) * 1.1 + float(layer) * 0.8) * 0.011
				var y_wave := cos(u * 18.0 + float(s) * 1.7) * 0.004

				if is_round:
					var max_r := 0.235
					var z_base := ratio * max_r * 0.90
					var max_x := sqrt(maxf(0.006, max_r * max_r - z_base * z_base))
					px = u * max_x * 0.95
					pz = z_base + wave * 0.72
				else:
					var half_w := 0.205
					if layer % 2 == 0:
						px = u * half_w
						pz = ratio * half_w + wave * 0.65
					else:
						pz = u * half_w
						px = ratio * half_w + wave * 0.65

				var center := Vector3(px, ly + y_wave, pz)
				# 4각 둥근 튜브 단면 (노멀 부드럽게 생성)
				var ring: Array[Vector3] = [
					center + Vector3(0.0, r, 0.0),
					center + Vector3(r, 0.0, 0.0),
					center + Vector3(0.0, -r * 0.7, 0.0),
					center + Vector3(-r, 0.0, 0.0),
				]
				if not prev_ring.is_empty():
					for k in range(4):
						var kn := (k + 1) % 4
						var a := prev_ring[k]
						var b := prev_ring[kn]
						var c := ring[kn]
						var d := ring[k]
						st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
						st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)
				prev_ring = ring

	st.generate_normals()
	return st.commit()

func _mat(col: Color, rough: float = 0.5, metal: float = 0.0, emission_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emission_e > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission_e
	return m

func _build_ezcook_machine_and_bowl() -> void:
	var matte_black := _mat(Color(0.14, 0.15, 0.18), 0.36, 0.22)
	var steel := _mat(Color(0.84, 0.86, 0.90), 0.22, 0.78)

	# 1. EZCOOK PRO 스타일 한강라면 조리 기계 본체
	var base := MeshInstance3D.new()
	var base_box := BoxMesh.new()
	base_box.size = Vector3(0.92, 0.10, 1.18)
	base.mesh = base_box
	base.position = Vector3(0, 0.05, 0)
	base.material_override = matte_black
	add_child(base)

	# 인덕션 발열 링 (얇게 밀착해 용기 바닥 안쪽으로 절대 삐져나오지 않음)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.29
	torus.outer_radius = 0.37
	torus.rings = 24
	torus.ring_segments = 8
	ring.mesh = torus
	ring.position = Vector3(0, 0.102, 0.04)
	ring.scale = Vector3(1.0, 0.22, 1.0)
	_induction_ring_mat = StandardMaterial3D.new()
	_induction_ring_mat.albedo_color = Color(0.24, 0.10, 0.08)
	_induction_ring_mat.emission_enabled = true
	_induction_ring_mat.emission = Color(1.0, 0.24, 0.06)
	_induction_ring_mat.emission_energy_multiplier = 0.0
	ring.material_override = _induction_ring_mat
	add_child(ring)

	# 뒤쪽 매트 블랙 기둥 + 상단 오버행 헤드
	var pillar := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.88, 0.92, 0.32)
	pillar.mesh = pb
	pillar.position = Vector3(0, 0.52, -0.44)
	pillar.material_override = matte_black
	add_child(pillar)

	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.88, 0.58, 0.68)
	head.mesh = hb
	head.position = Vector3(0, 0.74, -0.22)
	head.material_override = matte_black
	add_child(head)

	# 전면 원형 블랙 글라스 터치 디스플레이 (QuadMesh 1:1 풀 UV -> 절대 짤리지 않음!)
	var disp := MeshInstance3D.new()
	var dqm := QuadMesh.new()
	dqm.size = Vector2(0.56, 0.56)
	disp.mesh = dqm
	disp.position = Vector3(0, 0.74, 0.125)
	var panel_path := "res://assets/props/hangang_machine_panel.png"
	if ResourceLoader.exists(panel_path):
		var pm := StandardMaterial3D.new()
		pm.albedo_texture = load(panel_path)
		pm.roughness = 0.20
		disp.material_override = pm
	else:
		disp.material_override = matte_black
	add_child(disp)

	# 헤드 밑에서 용기 중앙으로 수직 내려오는 짧은 스테인리스 급수 노즐
	var nozzle := MeshInstance3D.new()
	var nc := CylinderMesh.new()
	nc.top_radius = 0.022
	nc.bottom_radius = 0.022
	nc.height = 0.14
	nc.radial_segments = 12
	nozzle.mesh = nc
	nozzle.position = Vector3(0, 0.42, 0.02)
	nozzle.material_override = steel
	add_child(nozzle)

	_water_stream = MeshInstance3D.new()
	var ws_cyl := CylinderMesh.new()
	ws_cyl.top_radius = 0.012
	ws_cyl.bottom_radius = 0.018
	ws_cyl.height = 0.28
	ws_cyl.radial_segments = 10
	_water_stream.mesh = ws_cyl
	_water_stream.position = Vector3(0, 0.26, 0.02)
	var ws_mat := StandardMaterial3D.new()
	ws_mat.albedo_color = Color(0.82, 0.93, 1.0, 0.65)
	ws_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ws_mat.roughness = 0.08
	_water_stream.material_override = ws_mat
	_water_stream.visible = false
	add_child(_water_stream)

	# 2. 실제 한강라면 전용 레드 띠 종이용기
	var paper_mat := StandardMaterial3D.new()
	paper_mat.albedo_color = Color(0.98, 0.97, 0.95)
	paper_mat.roughness = 0.65
	paper_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var bowl_body := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.365
	bcyl.bottom_radius = 0.280
	bcyl.height = 0.27
	bcyl.radial_segments = 32
	bcyl.rings = 1
	bcyl.cap_top = false
	bowl_body.mesh = bcyl
	bowl_body.position = Vector3(0, 0.245, 0.04)
	bowl_body.material_override = paper_mat
	add_child(bowl_body)

	# 레드 한강라면 종이용기 넓은 띠
	var band := MeshInstance3D.new()
	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 0.342
	band_cyl.bottom_radius = 0.305
	band_cyl.height = 0.115
	band_cyl.radial_segments = 32
	band_cyl.cap_top = false
	band_cyl.cap_bottom = false
	band.mesh = band_cyl
	band.position = Vector3(0, 0.235, 0.04)
	band.material_override = _mat(Color(0.86, 0.18, 0.16), 0.52)
	add_child(band)

	# 은박지 바닥 (용기 하단 내벽에 빈틈없이 100% 밀봉!)
	var foil := MeshInstance3D.new()
	var fcyl := CylinderMesh.new()
	fcyl.top_radius = 0.290
	fcyl.bottom_radius = 0.282
	fcyl.height = 0.018
	fcyl.radial_segments = 32
	foil.mesh = fcyl
	foil.position = Vector3(0, 0.125, 0.04)
	foil.material_override = _mat(Color(0.88, 0.90, 0.93), 0.24, 0.78)
	add_child(foil)

	var rim := MeshInstance3D.new()
	var rim_t := TorusMesh.new()
	rim_t.inner_radius = 0.352
	rim_t.outer_radius = 0.376
	rim_t.rings = 32
	rim_t.ring_segments = 8
	rim.mesh = rim_t
	rim.position = Vector3(0, 0.38, 0.04)
	rim.material_override = paper_mat
	add_child(rim)

func _build_broth() -> void:
	_broth_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.315
	cyl.bottom_radius = 0.255
	cyl.height = 0.17
	cyl.radial_segments = 28
	_broth_mesh.mesh = cyl
	_broth_mesh.position = Vector3(0, 0.19, 0.04)
	_broth_mat = StandardMaterial3D.new()
	_broth_mat.albedo_color = Color(0.80, 0.91, 0.98, 0.78)
	_broth_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_broth_mat.roughness = 0.12
	_broth_mesh.material_override = _broth_mat
	_broth_mesh.visible = false
	add_child(_broth_mesh)

func _build_noodles_and_powder() -> void:
	_noodle_mesh = MeshInstance3D.new()
	_noodle_mesh.position = Vector3(0, 0.175, 0.04)
	_noodle_mat = StandardMaterial3D.new()
	# 생면은 항상 먹음직스러운 크림 옐로우!
	_noodle_mat.albedo_color = Color(0.98, 0.91, 0.66)
	_noodle_mat.roughness = 0.42
	_noodle_mesh.material_override = _noodle_mat
	_noodle_mesh.mesh = _square_noodle_array
	add_child(_noodle_mesh)

	# 고운 분말스프 가루 텍스처 + 초미세 가루 입자!
	_powder_group = Node3D.new()
	_powder_group.position = Vector3(0.03, 0.068, 0.02)
	_noodle_mesh.add_child(_powder_group)

	_powder_mat = StandardMaterial3D.new()
	_powder_mat.albedo_color = Color(0.95, 0.42, 0.14)
	_powder_mat.roughness = 0.96
	var pow_path := "res://assets/props/soup_powder.png"
	if ResourceLoader.exists(pow_path):
		_powder_mat.albedo_texture = load(pow_path)
		_powder_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for layer_i in range(2):
			var pl := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			var sz := 0.24 if layer_i == 0 else 0.18
			pm.size = Vector2(sz, sz)
			pl.mesh = pm
			pl.position = Vector3(0, float(layer_i) * 0.005, 0)
			pl.rotation.y = float(layer_i) * 1.1
			pl.material_override = _powder_mat
			_powder_group.add_child(pl)

	# 아주 미세한 가루 입자 24개만 살살 얹어 입체감 보강
	var grain_mat := _mat(Color(0.86, 0.34, 0.09), 0.96)
	for i in range(24):
		var grain := MeshInstance3D.new()
		var sp := SphereMesh.new()
		var gr := randf_range(0.0025, 0.0055)
		sp.radius = gr; sp.height = gr * 1.4; sp.radial_segments = 5; sp.rings = 3
		grain.mesh = sp
		var rad := pow(randf(), 0.75) * 0.085
		var ang := randf_range(0.0, TAU)
		grain.position = Vector3(cos(ang) * rad, (1.0 - rad / 0.09) * 0.012, sin(ang) * rad)
		grain.material_override = grain_mat
		_powder_group.add_child(grain)

	# 얇고 자연스러운 말린 건더기 조각 (대파/당근)
	var flake_g := _mat(Color(0.18, 0.46, 0.16), 0.85)
	var flake_o := _mat(Color(0.88, 0.40, 0.10), 0.85)
	for i in range(10):
		var fl := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(randf_range(0.010, 0.018), 0.003, randf_range(0.008, 0.014))
		fl.mesh = fb
		fl.position = Vector3(randf_range(-0.13, 0.09), 0.006, randf_range(-0.10, 0.09))
		fl.rotation.y = randf_range(0, TAU)
		fl.material_override = flake_g if i % 2 == 0 else flake_o
		_powder_group.add_child(fl)

	# 통통다람쥐 / 짜통구리 전용 사각 다시마 조각!
	_kelp_mesh = MeshInstance3D.new()
	var kb := BoxMesh.new()
	kb.size = Vector3(0.095, 0.008, 0.068)
	_kelp_mesh.mesh = kb
	_kelp_mesh.position = Vector3(-0.08, 0.012, 0.06)
	_kelp_mesh.rotation.y = 0.25
	_kelp_mesh.material_override = _mat(Color(0.11, 0.16, 0.10), 0.35)
	_kelp_mesh.visible = false
	_powder_group.add_child(_kelp_mesh)

func _build_bubbles_and_steam() -> void:
	var bubble_mat := StandardMaterial3D.new()
	bubble_mat.albedo_color = Color(1.0, 0.96, 0.88, 0.68)
	bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in range(8):
		var b := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = randf_range(0.014, 0.026)
		sp.height = sp.radius * 2.0
		sp.radial_segments = 6
		sp.rings = 4
		b.mesh = sp
		b.material_override = bubble_mat
		b.visible = false
		add_child(b)
		_bubbles.append({
			"node": b,
			"life": randf_range(0.0, 1.0),
			"speed": randf_range(0.9, 1.6),
			"angle": randf_range(0.0, TAU),
			"dist": randf_range(0.04, 0.22),
		})

	_steam_particles = CPUParticles3D.new()
	_steam_particles.position = Vector3(0, 0.34, 0.04)
	_steam_particles.amount = 12
	_steam_particles.lifetime = 1.6
	_steam_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam_particles.emission_sphere_radius = 0.17
	_steam_particles.direction = Vector3(0, 1, 0)
	_steam_particles.spread = 15.0
	_steam_particles.gravity = Vector3(0, 0.08, 0)
	_steam_particles.initial_velocity_min = 0.16
	_steam_particles.initial_velocity_max = 0.32
	_steam_particles.scale_amount_min = 0.10
	_steam_particles.scale_amount_max = 0.22
	_steam_particles.emitting = false

	var puff := SphereMesh.new()
	puff.radius = 0.16
	puff.height = 0.32
	puff.radial_segments = 6
	puff.rings = 4
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.18)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = puff_mat
	_steam_particles.mesh = puff
	add_child(_steam_particles)

func _build_toppings_container() -> void:
	_toppings_root = Node3D.new()
	_toppings_root.position = Vector3(0, 0, 0.04)
	add_child(_toppings_root)

func select_ramen(ramen_id: String) -> void:
	current_ramen = RamenCatalog.get_ramen(ramen_id)
	var is_round: bool = bool(current_ramen["noodle_round"])
	_noodle_mesh.mesh = _round_noodle_array if is_round else _square_noodle_array
	_kelp_mesh.visible = (ramen_id in ["tongtong", "jjatong"])
	var bc: Color = current_ramen["broth_color"]
	_powder_mat.albedo_color = Color(bc.r, bc.g, bc.b, 1.0).lightened(0.12)
	reset_pot()

func select_water_mode(mode_id: String) -> void:
	current_water = RamenCatalog.get_water_mode(mode_id)
	if phase == Phase.WATER_READY:
		target_water_level = current_water["fill_ratio"]
	_emit_state()

func reset_pot() -> void:
	phase = Phase.IDLE
	heat_level = 0
	water_level = 0.0
	target_water_level = 0.0
	temperature = 22.0
	cook_elapsed = 0.0
	cook_progress = 0.0
	broth_darkness = 0.0
	oil_sheen = 0.0
	added_toppings.clear()
	_topping_counts.clear()
	_falling_toppings.clear()

	for child in _toppings_root.get_children():
		child.queue_free()

	_broth_mesh.visible = false
	_water_stream.visible = false
	_steam_particles.emitting = false
	_powder_group.visible = true
	_powder_group.scale = Vector3.ONE
	# 생면은 항상 먹음직스러운 크림 옐로우로 시작!
	_noodle_mat.albedo_color = Color(0.98, 0.91, 0.66)
	_noodle_mesh.rotation.y = 0.0
	_update_noodles_visual(0.0)
	if _sound:
		_sound.set_boil_intensity(0.0)
	_emit_state()

func pour_water() -> void:
	if phase != Phase.IDLE:
		return
	target_water_level = current_water["fill_ratio"]
	if current_ramen["dry"]:
		target_water_level *= 0.65
	_broth_mesh.visible = true
	_water_stream.visible = true
	phase = Phase.WATER_READY
	if _sound:
		_sound.play_water()
	feedback_emitted.emit("%s (%dml) 온수 급수 중!" % [current_water["name"], current_water["ml"]], Color(0.45, 0.80, 1.0))
	_emit_state()

func set_heat(level: int) -> void:
	if phase == Phase.IDLE:
		feedback_emitted.emit("먼저 물을 부어 주세요!", Color(1.0, 0.72, 0.35))
		return
	if phase == Phase.DONE:
		return
	heat_level = clampi(level, 0, 3)
	if heat_level > 0 and phase == Phase.WATER_READY:
		phase = Phase.COOKING
	if _sound:
		_sound.play_click()
	_emit_state()

func finish_cooking() -> void:
	if phase != Phase.COOKING:
		return
	heat_level = 0
	phase = Phase.DONE
	if _sound:
		_sound.set_boil_intensity(0.0)
		_sound.play_complete()
	var report := _evaluate_ramen()
	cooking_finished.emit(report)
	_emit_state()

func add_topping(topping_id: String) -> void:
	if phase == Phase.IDLE:
		feedback_emitted.emit("물을 붓고 조리를 시작한 뒤 토핑을 넣어 보세요!", Color(1.0, 0.75, 0.35))
		return
	var top := RamenCatalog.get_topping(topping_id)
	var prev_count: int = _topping_counts.get(topping_id, 0)
	if prev_count >= 3:
		feedback_emitted.emit("%s은(는) 이미 듬뿍 들어갔어요!" % top["name"], Color(1.0, 0.65, 0.35))
		return
	_topping_counts[topping_id] = prev_count + 1

	var timing_t := cook_progress if phase != Phase.DONE else 1.1
	var in_window: bool = timing_t >= float(top["min_t"]) and timing_t <= float(top["max_t"])
	added_toppings.append({
		"id": topping_id,
		"name": top["name"],
		"perfect": in_window,
		"score": top["score"] if in_window else int(top["score"] * 0.6),
	})

	if topping_id == "top_soy_sauce":
		broth_darkness = minf(0.35, broth_darkness + 0.12)
	elif topping_id == "top_sesame_oil":
		oil_sheen = minf(1.0, oil_sheen + 0.45)

	_spawn_realistic_3d_topping(top)
	if _sound:
		_sound.play_plop()

	if in_window:
		feedback_emitted.emit("딱 좋은 타이밍! %s (%s)" % [top["name"], top["synergy"]], Color(0.45, 0.95, 0.55))
	else:
		feedback_emitted.emit("%s 투하! (추천 시점: %s)" % [top["name"], top["hint"]], Color(1.0, 0.88, 0.45))
	_emit_state()

## 접시 없는 진짜 3D 라면 토핑 오브젝트 생성 (국물 위에 자연스럽게 흩어져 뜸!)
func _spawn_realistic_3d_topping(top: Dictionary) -> void:
	var id: String = top["id"]
	var group := Node3D.new()
	var angle := randf_range(0.0, TAU)
	var dist := randf_range(0.02, 0.12)
	if id == "top_egg":
		dist = randf_range(0.0, 0.04)
	var target_y := _get_broth_surface_y() + 0.012 + randf_range(0.002, 0.008)
	group.position = Vector3(cos(angle) * dist, target_y + 0.34, sin(angle) * dist)

	match id:
		"top_egg":
			# 자연스러운 반숙 계란 (부드러운 흰자 3겹 + 윤기나는 주황빛 노른자 돔)
			var w_mat := _mat(Color(0.98, 0.97, 0.93), 0.22)
			for off in [Vector3(0, 0, 0), Vector3(0.028, -0.002, 0.015), Vector3(-0.024, -0.002, -0.018)]:
				var w := MeshInstance3D.new()
				var wc := CylinderMesh.new()
				wc.top_radius = 0.088
				wc.bottom_radius = 0.095
				wc.height = 0.012
				wc.radial_segments = 16
				w.mesh = wc
				w.position = off
				w.material_override = w_mat
				group.add_child(w)
			var yolk := MeshInstance3D.new()
			var ys := SphereMesh.new()
			ys.radius = 0.046
			ys.height = 0.062
			ys.radial_segments = 14
			ys.rings = 8
			yolk.mesh = ys
			yolk.position = Vector3(0, 0.014, 0)
			yolk.material_override = _mat(Color(1.0, 0.62, 0.05), 0.12)
			group.add_child(yolk)
		"top_leek":
			# 얇은 초록·흰색 2톤 대파 슬라이스 8조각
			var g_mat := _mat(Color(0.22, 0.68, 0.22), 0.42)
			var w_mat := _mat(Color(0.90, 0.95, 0.82), 0.45)
			for i in range(8):
				var p := MeshInstance3D.new()
				var t := TorusMesh.new()
				t.inner_radius = 0.009
				t.outer_radius = 0.020
				t.rings = 12
				t.ring_segments = 6
				p.mesh = t
				p.scale = Vector3(1.0, 0.35, 1.0)
				p.position = Vector3(randf_range(-0.11, 0.11), randf_range(0.0, 0.006), randf_range(-0.11, 0.11))
				p.rotation = Vector3(randf_range(-0.15, 0.15), randf_range(0, TAU), randf_range(-0.15, 0.15))
				p.material_override = g_mat if i % 3 != 0 else w_mat
				group.add_child(p)
		"top_sprout":
			# 아삭한 하얀 숙주 줄기 + 연노랑 콩 머리 10가닥
			var stem_mat := _mat(Color(0.96, 0.95, 0.88), 0.38)
			var head_mat := _mat(Color(0.94, 0.84, 0.48), 0.45)
			for _i in range(10):
				var stem := MeshInstance3D.new()
				var cap := CapsuleMesh.new()
				cap.radius = 0.0045
				cap.height = 0.075
				cap.radial_segments = 6
				cap.rings = 2
				stem.mesh = cap
				var px := randf_range(-0.08, 0.08)
				var pz := randf_range(-0.08, 0.08)
				stem.position = Vector3(px, randf_range(0.0, 0.008), pz)
				stem.rotation = Vector3(PI * 0.48, randf_range(0, TAU), randf_range(-0.2, 0.2))
				stem.material_override = stem_mat
				group.add_child(stem)

				var bean := MeshInstance3D.new()
				var bs := SphereMesh.new()
				bs.radius = 0.0085
				bs.height = 0.015
				bs.radial_segments = 6
				bs.rings = 4
				bean.mesh = bs
				bean.position = Vector3(px + 0.025, 0.005, pz)
				bean.material_override = head_mat
				group.add_child(bean)
		"top_pepper":
			# 진초록 청양고추 링 6조각
			var p_mat := _mat(Color(0.12, 0.46, 0.14), 0.35)
			for _i in range(6):
				var p := MeshInstance3D.new()
				var t := TorusMesh.new()
				t.inner_radius = 0.007
				t.outer_radius = 0.016
				t.rings = 10
				t.ring_segments = 5
				p.mesh = t
				p.scale = Vector3(1.0, 0.35, 1.0)
				p.position = Vector3(randf_range(-0.10, 0.10), 0.003, randf_range(-0.10, 0.10))
				p.material_override = p_mat
				group.add_child(p)
		"top_garlic":
			# 미세한 연노랑 다진 마늘 알갱이 12개
			var g_mat := _mat(Color(0.95, 0.90, 0.66), 0.5)
			for _i in range(12):
				var d := MeshInstance3D.new()
				var b := BoxMesh.new()
				b.size = Vector3(0.012, 0.007, 0.010)
				d.mesh = b
				d.position = Vector3(randf_range(-0.07, 0.07), 0.002, randf_range(-0.07, 0.07))
				d.rotation.y = randf_range(0, TAU)
				d.material_override = g_mat
				group.add_child(d)
		"top_pepper_powder":
			# 아주 미세한 검은 후추 가루 20점
			var blk := _mat(Color(0.16, 0.14, 0.13), 0.85)
			for _i in range(20):
				var d := MeshInstance3D.new()
				var sp := SphereMesh.new()
				sp.radius = 0.0045
				sp.height = 0.006
				sp.radial_segments = 5
				sp.rings = 3
				d.mesh = sp
				d.position = Vector3(randf_range(-0.15, 0.15), 0.004, randf_range(-0.15, 0.15))
				d.material_override = blk
				group.add_child(d)
		"top_sesame_oil":
			# 국물 위 반짝이는 얇은 황금빛 투명 기름 방울 8개
			var oil := StandardMaterial3D.new()
			oil.albedo_color = Color(0.96, 0.76, 0.18, 0.62)
			oil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			oil.roughness = 0.05
			oil.metallic = 0.35
			for _i in range(8):
				var d := MeshInstance3D.new()
				var c := CylinderMesh.new()
				var rad := randf_range(0.014, 0.032)
				c.top_radius = rad
				c.bottom_radius = rad
				c.height = 0.002
				c.radial_segments = 12
				d.mesh = c
				d.position = Vector3(randf_range(-0.14, 0.14), 0.003, randf_range(-0.14, 0.14))
				d.material_override = oil
				group.add_child(d)
		_:
			# 간장 진갈색 방울
			var soy := _mat(Color(0.20, 0.09, 0.04), 0.15)
			for _i in range(5):
				var d := MeshInstance3D.new()
				var c := CylinderMesh.new()
				c.top_radius = 0.018
				c.bottom_radius = 0.018
				c.height = 0.002
				d.mesh = c
				d.position = Vector3(randf_range(-0.10, 0.10), 0.002, randf_range(-0.10, 0.10))
				d.material_override = soy
				group.add_child(d)

	_toppings_root.add_child(group)
	_falling_toppings.append({
		"node": group,
		"target_y": target_y,
		"phase": randf_range(0.0, TAU),
		"landed": false,
	})

func _get_broth_surface_y() -> float:
	return 0.145 + water_level * 0.18

func _process(delta: float) -> void:
	_anim_time += delta

	if water_level < target_water_level:
		water_level = minf(target_water_level, water_level + delta * 0.45)
		if water_level >= target_water_level:
			_water_stream.visible = false
		_update_broth_visual()

	var state_dirty := false
	if phase == Phase.COOKING and heat_level > 0:
		var heat_rate := float(heat_level) * 16.0
		temperature = minf(100.0, temperature + heat_rate * delta)
		if temperature >= 85.0:
			var speed_mult := 0.72 + float(heat_level) * 0.22
			cook_elapsed += delta * speed_mult
			cook_progress = minf(1.35, cook_elapsed / float(current_ramen["cook_time"]))
		_update_broth_visual()
		state_dirty = true
	elif phase == Phase.COOKING and heat_level == 0 and temperature > 60.0:
		temperature = maxf(60.0, temperature - 4.0 * delta)
		state_dirty = true
	elif phase == Phase.DONE and temperature > 72.0:
		temperature = maxf(72.0, temperature - 2.0 * delta)

	var target_emission := float(heat_level) * 1.1 if phase == Phase.COOKING else 0.0
	if absf(_induction_ring_mat.emission_energy_multiplier - target_emission) > 0.01:
		_induction_ring_mat.emission_energy_multiplier = lerpf(
			_induction_ring_mat.emission_energy_multiplier,
			target_emission,
			delta * 6.0
		)

	_update_noodles_visual(cook_progress)

	var boil_ratio := clampf((temperature - 78.0) / 22.0, 0.0, 1.0)
	if phase == Phase.DONE:
		boil_ratio *= 0.35
	_update_bubbles_and_steam(delta, boil_ratio)
	if _sound:
		_sound.set_boil_intensity(boil_ratio if phase == Phase.COOKING else 0.0)

	var surface_y := _get_broth_surface_y() + 0.012
	for item in _falling_toppings:
		var node: Node3D = item["node"]
		if not item["landed"]:
			node.position.y = move_toward(node.position.y, float(item["target_y"]), delta * 1.8)
			if absf(node.position.y - float(item["target_y"])) < 0.005:
				item["landed"] = true
		elif boil_ratio > 0.08:
			var bob := sin(_anim_time * 4.0 + float(item["phase"])) * 0.005 * boil_ratio
			node.position.y = surface_y + bob

	if state_dirty:
		_ui_emit_accum += delta
		if _ui_emit_accum >= 0.18:
			_ui_emit_accum = 0.0
			_emit_state()

func _update_broth_visual() -> void:
	if not _broth_mesh.visible:
		return
	var h := maxf(0.02, water_level * 0.18)
	var rad_scale := lerpf(0.86, 1.01, clampf(water_level / 0.7, 0.0, 1.0))
	_broth_mesh.scale = Vector3(rad_scale, h / 0.17, rad_scale)
	_broth_mesh.position.y = 0.140 + h * 0.5

	var color_t := clampf((temperature - 35.0) / 55.0 + cook_progress * 0.4, 0.0, 1.0)
	var water_col := Color(0.78, 0.90, 0.98, 0.76)
	var target_col: Color = current_ramen["broth_color"]
	var mixed := water_col.lerp(target_col, color_t).darkened(broth_darkness)
	_broth_mat.albedo_color = mixed
	_broth_mat.roughness = lerpf(0.12, 0.04, oil_sheen)
	_broth_mat.metallic = lerpf(0.05, 0.35, oil_sheen)

func _update_noodles_visual(progress: float) -> void:
	var loosen := clampf(progress, 0.0, 1.1)
	var surface_y := _get_broth_surface_y()
	var boil_wiggle := clampf((temperature - 82.0) / 18.0, 0.0, 1.0)
	var lift := sin(_anim_time * 5.2) * 0.005 * boil_wiggle
	var base_y := 0.175 if water_level < 0.05 else maxf(0.175, lerpf(0.175, surface_y - 0.032, loosen))
	_noodle_mesh.position.y = base_y + lift
	var xz := lerpf(0.96, 1.15, loosen)
	var sy := lerpf(0.95, 1.22, loosen)
	_noodle_mesh.scale = Vector3(xz, sy, xz)

	# 끓으면서 생면(크림 옐로우)이 짜장/비빔 등 소스 색으로 서서히 물듦
	var raw_col := Color(0.98, 0.91, 0.66)
	var cooked_col: Color = current_ramen["noodle_color"]
	_noodle_mat.albedo_color = raw_col.lerp(cooked_col, clampf(progress * 0.85, 0.0, 1.0))

	# 끓기 시작하면 분말스프 가루가 서서히 녹아 사라짐!
	var dissolve := clampf(1.0 - (temperature - 45.0) / 45.0, 0.0, 1.0)
	_powder_group.visible = dissolve > 0.05
	_powder_group.scale = Vector3.ONE * maxf(0.05, dissolve)

	if boil_wiggle > 0.1:
		_noodle_mesh.rotation.y += 0.0018 * boil_wiggle

func _update_bubbles_and_steam(delta: float, boil_ratio: float) -> void:
	var should_steam := temperature >= 84.0 and water_level > 0.05
	if _steam_particles.emitting != should_steam:
		_steam_particles.emitting = should_steam

	var surface_y := _get_broth_surface_y()
	var active := boil_ratio > 0.08 and water_level > 0.05
	for b in _bubbles:
		var node: MeshInstance3D = b["node"]
		if not active:
			if node.visible:
				node.visible = false
			continue
		node.visible = true
		b["life"] = float(b["life"]) + delta * float(b["speed"]) * (0.6 + boil_ratio)
		if float(b["life"]) >= 1.0:
			b["life"] = 0.0
			b["angle"] = randf_range(0.0, TAU)
			b["dist"] = randf_range(0.04, 0.22)
		var t: float = b["life"]
		var scale_v := sin(t * PI) * (0.5 + boil_ratio * 0.85)
		node.scale = Vector3.ONE * maxf(0.01, scale_v)
		node.position = Vector3(
			cos(float(b["angle"])) * float(b["dist"]),
			surface_y + t * 0.028,
			0.04 + sin(float(b["angle"])) * float(b["dist"])
		)

func _evaluate_ramen() -> Dictionary:
	var noodle_score := 0
	var noodle_label := ""
	if cook_progress < 0.65:
		noodle_score = 45
		noodle_label = "아직 설익은 생라면 식감"
	elif cook_progress < 0.85:
		noodle_score = 78
		noodle_label = "살짝 단단한 꼬들꼬들 면발"
	elif cook_progress <= 1.08:
		noodle_score = 96
		noodle_label = "완벽한 황금 탄력 면발!"
	else:
		noodle_score = 62
		noodle_label = "조금 퍼진 부드러운 면발"

	noodle_score = mini(100, noodle_score + int(current_water["noodle_bonus"] * 0.4))

	var topping_score := 0
	var perfect_count := 0
	for t in added_toppings:
		topping_score += int(t["score"])
		if t["perfect"]:
			perfect_count += 1
	topping_score = mini(100, 50 + topping_score)

	var broth_score := 75 + int(current_water["broth_bonus"])
	if current_water["id"] == "broth" and (_topping_counts.has("top_leek") or _topping_counts.has("top_sprout")):
		broth_score += 10
	broth_score = mini(100, broth_score)

	var total := int((noodle_score * 0.45) + (broth_score * 0.30) + (topping_score * 0.25))
	var grade := "S" if total >= 90 else ("A" if total >= 80 else ("B" if total >= 68 else "C"))

	var comment := ""
	if total >= 90:
		comment = "한강 라면 장인 등급입니다. 국물과 면발, 토핑 타이밍이 완벽합니다."
	elif total >= 80:
		comment = "든든하고 맛있는 한 그릇! 다음엔 추천 타이밍에 토핑을 맞춰 보세요."
	elif total >= 68:
		comment = "무난하게 즐기기 좋은 라면입니다. 불 조절과 골든타임을 노려 보세요."
	else:
		comment = "조리 시간이 조금 아쉽습니다. 85%~105% 구간에서 불을 꺼 보세요."

	var topping_ids: Array = []
	for t in added_toppings:
		if not topping_ids.has(t["id"]):
			topping_ids.append(t["id"])

	return {
		"ramen_id": current_ramen["id"],
		"water_id": current_water["id"],
		"topping_ids": topping_ids,
		"ramen_name": current_ramen["name"],
		"water_name": current_water["name"],
		"noodle_score": noodle_score,
		"broth_score": broth_score,
		"topping_score": topping_score,
		"total_score": total,
		"grade": grade,
		"noodle_label": noodle_label,
		"topping_count": added_toppings.size(),
		"perfect_toppings": perfect_count,
		"comment": comment,
	}

func _emit_state() -> void:
	state_changed.emit({
		"phase": phase,
		"ramen": current_ramen,
		"water": current_water,
		"heat_level": heat_level,
		"temperature": temperature,
		"cook_progress": cook_progress,
		"topping_count": added_toppings.size(),
	})
