class_name PlayerAvatar
extends Node3D

## 기존 라면마을 Motion.js(VRoid 0.x 원본 본 검증 수치) 100% 이식 — 관절 비틀림 0%, 자연스러운 걷기·뛰기·들기·앉아 먹기

signal eat_finished(ramen_name: String)

const RUN_SPEED := 5.2
const WALK_SPEED := 2.5
const WORLD_LIMIT := 74.0
const WALK_STRIDE := 1.75
const JOG_STRIDE := 2.90
const EAT_PERIOD := 3.4

const AVATAR_PATHS := [
	"res://assets/avatars/avatar_a.glb",
	"res://assets/avatars/avatar_b.glb",
]
const AVATAR_NAMES := ["아바타 A", "아바타 B"]

# Motion.js 검증된 사람 걸음 키프레임 [위상 0~1, 라디안]
const WALK_HIP := [[0.0, 0.40], [0.12, 0.30], [0.30, 0.04], [0.48, -0.30], [0.60, -0.20], [0.75, 0.30], [0.90, 0.48]]
const WALK_KNEE := [[0.0, 0.06], [0.10, 0.30], [0.30, 0.12], [0.46, 0.10], [0.60, 0.68], [0.73, 1.12], [0.90, 0.24]]
const WALK_FOOT := [[0.0, 0.30], [0.10, 0.0], [0.40, 0.0], [0.52, -0.45], [0.62, -0.75], [0.76, -0.25], [0.90, 0.22]]

const JOG_HIP := [[0.0, 0.55], [0.12, 0.38], [0.28, -0.05], [0.40, -0.42], [0.52, -0.30], [0.72, 0.55], [0.90, 0.72]]
const JOG_KNEE := [[0.0, 0.30], [0.10, 0.62], [0.28, 0.42], [0.40, 0.30], [0.55, 1.25], [0.70, 1.75], [0.90, 0.60]]
const JOG_FOOT := [[0.0, 0.10], [0.10, 0.0], [0.30, 0.0], [0.40, -0.55], [0.52, -0.85], [0.72, -0.35], [0.90, 0.05]]

var can_move: bool = true
var holding_ramen: bool = false
var held_ramen_name: String = ""
var is_sitting: bool = false
var is_eating: bool = false
var first_person_hidden: bool = false
var is_npc: bool = false
var npc_walk_only: bool = true
var npc_display_name: String = ""
var current_speed: float = 0.0
var use_2d_overlay: bool = true
var _bubble_text: String = ""
var _name_label: Label3D

var _avatar_idx: int = 0
var _click_target: Vector3 = Vector3.ZERO
var _has_click_target: bool = false
var _time: float = 0.0
var _phase: float = 0.0
var _speed_smooth: float = 0.0
var _emote_name: String = ""
var _emote_timer: float = 0.0
var _eat_timer: float = 0.0
var _bubble_timer: float = 0.0

var _model_holder: Node3D
var _current_model: Node3D
var _skeleton: Skeleton3D
var _bones: Dictionary = {}
var _current_rot: Dictionary = {}

var _held_bowl: Node3D
var _held_broth_mat: StandardMaterial3D
var _held_tray: Node3D
var _tray_food_holder: Node3D
var _chopsticks: Node3D
var _drink_cup: Node3D
var _holding_is_tray: bool = false
var _holding_is_drink: bool = false
var _bubble_label: Label3D
var _world: VillageWorld

func bind_world(w: VillageWorld) -> void:
	_world = w

## 발밑 원형 그림자 (Compatibility 렌더러는 데칼·실시간 그림자가 비싸므로 반투명 원판으로 대신한다)
static var _blob_mesh: PlaneMesh
static var _blob_mat: StandardMaterial3D
var _blob: MeshInstance3D

func _build_blob_shadow() -> void:
	if _blob_mesh == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		grad.add_point(0.55, Color(1, 1, 1, 0.75))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_blob_mat = StandardMaterial3D.new()
		_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob_mat.albedo_color = Color(0.05, 0.04, 0.08, 0.42)
		_blob_mat.albedo_texture = tex
		_blob_mat.disable_fog = true
		_blob_mesh = PlaneMesh.new()
		_blob_mesh.size = Vector2(0.95, 0.95)
		_blob_mesh.material = _blob_mat
	_blob = MeshInstance3D.new()
	_blob.name = "BlobShadow"
	_blob.mesh = _blob_mesh
	_blob.position.y = 0.09
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob.visibility_range_end = 34.0
	add_child(_blob)

func _ready() -> void:
	_model_holder = Node3D.new()
	add_child(_model_holder)
	_build_blob_shadow()
	_build_held_hangang_bowl()
	_build_bubble()
	if not is_npc:
		_load_avatar(0)

func _mat(col: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _load_avatar(idx: int) -> void:
	_avatar_idx = idx % AVATAR_PATHS.size()
	if _current_model:
		_current_model.queue_free()
		_current_model = null
	_skeleton = null
	_bones.clear()
	_current_rot.clear()

	var packed: PackedScene = load(AVATAR_PATHS[_avatar_idx])
	if packed:
		_current_model = packed.instantiate() as Node3D
		# VRM 0.x 원본은 -Z가 정면이므로 180도 돌려 이동 방향(+Z)과 일치
		_current_model.rotation.y = PI
		_model_holder.add_child(_current_model)
		_skeleton = _find_skeleton(_current_model)
		if _skeleton:
			_map_vroid_bones()
			_apply_pose(_pose_idle(0.0), 1.0)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r := _find_skeleton(c)
		if r:
			return r
	return null

func _map_vroid_bones() -> void:
	var wanted := {
		"hips": "J_Bip_C_Hips",
		"spine": "J_Bip_C_Spine",
		"chest": "J_Bip_C_Chest",
		"neck": "J_Bip_C_Neck",
		"head": "J_Bip_C_Head",
		"leftUpperArm": "J_Bip_L_UpperArm",
		"leftLowerArm": "J_Bip_L_LowerArm",
		"leftHand": "J_Bip_L_Hand",
		"rightUpperArm": "J_Bip_R_UpperArm",
		"rightLowerArm": "J_Bip_R_LowerArm",
		"rightHand": "J_Bip_R_Hand",
		"leftUpperLeg": "J_Bip_L_UpperLeg",
		"leftLowerLeg": "J_Bip_L_LowerLeg",
		"leftFoot": "J_Bip_L_Foot",
		"rightUpperLeg": "J_Bip_R_UpperLeg",
		"rightLowerLeg": "J_Bip_R_LowerLeg",
		"rightFoot": "J_Bip_R_Foot",
	}
	for key in wanted:
		var idx := _skeleton.find_bone(wanted[key])
		if idx != -1:
			_bones[key] = idx
			_current_rot[key] = Vector3.ZERO

func cycle_avatar() -> String:
	_load_avatar(_avatar_idx + 1)
	_model_holder.visible = not first_person_hidden
	return AVATAR_NAMES[_avatar_idx]

func set_first_person_hidden(hidden: bool) -> void:
	first_person_hidden = hidden
	if _model_holder:
		_model_holder.visible = not hidden

func _build_held_hangang_bowl() -> void:
	_held_bowl = Node3D.new()
	_held_bowl.position = Vector3(0.0, 0.94, 0.30)
	_held_bowl.visible = false
	add_child(_held_bowl)

	var cup := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.14
	cyl.bottom_radius = 0.105
	cyl.height = 0.105
	cyl.radial_segments = 16
	cup.mesh = cyl
	cup.material_override = _mat(Color(0.98, 0.97, 0.95), 0.65)
	_held_bowl.add_child(cup)

	var band := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.132
	bc.bottom_radius = 0.118
	bc.height = 0.045
	bc.radial_segments = 16
	band.mesh = bc
	band.position = Vector3(0, 0.0, 0)
	band.material_override = _mat(Color(0.86, 0.18, 0.16), 0.52)
	_held_bowl.add_child(band)

	var broth := MeshInstance3D.new()
	var brc := CylinderMesh.new()
	brc.top_radius = 0.122
	brc.bottom_radius = 0.122
	brc.height = 0.014
	brc.radial_segments = 16
	broth.mesh = brc
	broth.position = Vector3(0, 0.048, 0)
	_held_broth_mat = _mat(Color(0.76, 0.18, 0.08), 0.2)
	broth.material_override = _held_broth_mat
	_held_bowl.add_child(broth)

	# 식사 시 오른손에 들리는 나무 젓가락 2짝
	_chopsticks = Node3D.new()
	_chopsticks.visible = false
	var wood_m := _mat(Color(0.86, 0.72, 0.48), 0.65)
	for off_x in [-0.008, 0.008]:
		var stick := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.003; sc.bottom_radius = 0.0045; sc.height = 0.24; sc.radial_segments = 6
		stick.mesh = sc
		stick.position = Vector3(off_x, 0, 0.10)
		stick.rotation.x = PI * 0.5
		stick.material_override = wood_m
		_chopsticks.add_child(stick)
	add_child(_chopsticks)

	# 아울렛 시식용 나무 쟁반(트레이) + 그 위에 올라가는 실제 3D 메뉴 홀더!
	_held_tray = Node3D.new()
	_held_tray.visible = false
	add_child(_held_tray)
	var tray_m := _mat(Color(0.32, 0.22, 0.15), 0.58)
	var t_base := MeshInstance3D.new()
	var tbm := BoxMesh.new(); tbm.size = Vector3(0.46, 0.022, 0.34)
	t_base.mesh = tbm; t_base.material_override = tray_m
	_held_tray.add_child(t_base)
	for rim_d in [
		[Vector3(0.46, 0.036, 0.018), Vector3(0, 0.014, -0.165)],
		[Vector3(0.46, 0.036, 0.018), Vector3(0, 0.014, 0.165)],
		[Vector3(0.018, 0.036, 0.34), Vector3(-0.225, 0.014, 0)],
		[Vector3(0.018, 0.036, 0.34), Vector3(0.225, 0.014, 0)],
	]:
		var rm := MeshInstance3D.new()
		var rbm := BoxMesh.new(); rbm.size = rim_d[0]
		rm.mesh = rbm; rm.position = rim_d[1]; rm.material_override = tray_m
		_held_tray.add_child(rm)
	_tray_food_holder = Node3D.new()
	_tray_food_holder.position = Vector3(0, 0.015, 0)
	_held_tray.add_child(_tray_food_holder)

	# 카페 음료 시식 시 오른손에 들고 호로록 마시는 3D 머그컵!
	_drink_cup = Node3D.new()
	_drink_cup.visible = false
	var mug_m := _mat(Color(0.97, 0.96, 0.94), 0.25)
	var dmug := MeshInstance3D.new()
	var dmc := CylinderMesh.new(); dmc.top_radius = 0.048; dmc.bottom_radius = 0.040; dmc.height = 0.10; dmc.radial_segments = 14
	dmug.mesh = dmc; dmug.position = Vector3(0, 0.03, 0.04); dmug.material_override = mug_m
	_drink_cup.add_child(dmug)
	var dlatte := MeshInstance3D.new()
	var dlc := CylinderMesh.new(); dlc.top_radius = 0.044; dlc.bottom_radius = 0.044; dlc.height = 0.01; dlc.radial_segments = 14
	dlatte.mesh = dlc; dlatte.position = Vector3(0, 0.078, 0.04); dlatte.material_override = _mat(Color(0.76, 0.54, 0.34), 0.35)
	_drink_cup.add_child(dlatte)
	add_child(_drink_cup)

func _build_bubble() -> void:
	_bubble_label = Label3D.new()
	_bubble_label.position = Vector3(0, 2.02, 0)
	_bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble_label.font = load("res://assets/fonts/NotoSansKR.ttf")
	_bubble_label.font_size = 34
	_bubble_label.outline_size = 10
	_bubble_label.outline_modulate = Color(0.08, 0.09, 0.13, 0.92)
	_bubble_label.modulate = Color(1.0, 0.98, 0.92)
	_bubble_label.pixel_size = 0.0045
	_bubble_label.visible = false
	add_child(_bubble_label)

func hold_ramen(ramen_name: String, broth_color: Color) -> void:
	holding_ramen = true
	held_ramen_name = ramen_name
	_holding_is_tray = false
	_holding_is_drink = false
	_held_tray.visible = false
	_held_broth_mat.albedo_color = Color(broth_color.r, broth_color.g, broth_color.b, 1.0)
	_held_bowl.visible = true
	_held_bowl.position = Vector3(0.0, 0.94, 0.30)
	show_bubble("%s 완성! 자리 찾아 먹자~" % ramen_name, 3.5)

func hold_outlet_menu(menu_name: String, glb_name: String, is_drink: bool, fallback_col: Color) -> void:
	holding_ramen = true
	held_ramen_name = menu_name
	_holding_is_tray = true
	_holding_is_drink = is_drink
	_held_bowl.visible = false
	_held_tray.visible = true
	_held_tray.position = Vector3(0.0, 0.94, 0.32)

	for ch in _tray_food_holder.get_children():
		ch.queue_free()

	var path := "res://assets/models/%s.glb" % glb_name
	if glb_name != "" and ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		if scene:
			var inst := scene.instantiate()
			_tray_food_holder.add_child(inst)
			_apply_tray_material_boost(inst)
			var aabb := _compute_tray_aabb(inst)
			if aabb.size.length_squared() > 0.0001:
				var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
				var sc := 0.34 / max_dim
				inst.scale = Vector3(sc, sc, sc)
				var mid_xz := aabb.position + aabb.size * 0.5
				inst.position = Vector3(-mid_xz.x * sc, -aabb.position.y * sc, -mid_xz.z * sc)
	else:
		var fb := MeshInstance3D.new()
		var fbc := CylinderMesh.new(); fbc.top_radius = 0.12; fbc.bottom_radius = 0.09; fbc.height = 0.09; fbc.radial_segments = 14
		fb.mesh = fbc; fb.position = Vector3(0, 0.045, 0); fb.material_override = _mat(fallback_col, 0.35)
		_tray_food_holder.add_child(fb)

	if is_drink:
		show_bubble("%s 쟁반 픽업! 자리에 앉아 호로록~" % menu_name, 3.5)
	else:
		show_bubble("%s 쟁반 픽업! 푸드코트에서 먹자~" % menu_name, 3.5)

func _apply_tray_material_boost(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		for si in range(node.mesh.get_surface_count()):
			var mat: Material = node.get_active_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat.duplicate()
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				if sm.albedo_texture:
					sm.emission_enabled = true
					sm.emission_texture = sm.albedo_texture
					sm.emission_energy_multiplier = 0.24
				node.set_surface_override_material(si, sm)
	for child in node.get_children():
		_apply_tray_material_boost(child)

func _compute_tray_aabb(node: Node) -> AABB:
	var res := AABB()
	var has_any := false
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh:
			var a: AABB = child.transform * child.mesh.get_aabb()
			res = a if not has_any else res.merge(a)
			has_any = true
		var sub := _compute_tray_aabb(child)
		if sub.size.length_squared() > 0.00001:
			res = sub if not has_any else res.merge(sub)
			has_any = true
	return res

func sit_and_eat(seat_pos: Vector3, look_pos: Vector3) -> void:
	is_sitting = true
	_has_click_target = false
	global_position = Vector3(seat_pos.x, seat_pos.y, seat_pos.z)
	var dir := look_pos - seat_pos
	dir.y = 0
	if dir.length_squared() > 0.001:
		rotation.y = atan2(dir.x, dir.z)
	if holding_ramen:
		is_eating = true
		_eat_timer = 5.0
		if _holding_is_tray:
			_held_tray.position = Vector3(0.0, 0.67, 0.48)
		else:
			_held_bowl.position = Vector3(0.0, 0.70, 0.48)
		if _holding_is_drink:
			show_bubble("호로록~ %s 정말 부드럽고 맛있다!" % held_ramen_name, 4.5)
		else:
			show_bubble("후루룩~ %s 진짜 맛있다!" % held_ramen_name, 4.5)
	else:
		show_bubble("잠시 쉬어 가기~", 2.5)
	if _skeleton:
		_apply_pose(_pose_sit(is_eating, _time), 1.0)

func stand_up() -> void:
	if not is_sitting:
		return
	is_sitting = false
	is_eating = false
	_model_holder.position.y = 0.0
	global_position += -global_transform.basis.z * 0.98
	if _world:
		global_position = _world.resolve_collision(global_position, global_position, 0.42)
	if holding_ramen:
		_held_bowl.position = Vector3(0.0, 0.96, 0.34)

func show_bubble(text: String, duration: float = 4.0) -> void:
	_bubble_text = text
	_bubble_timer = duration
	if not use_2d_overlay and _bubble_label:
		_bubble_label.text = text
		_bubble_label.visible = true

func get_bubble_text() -> String:
	return _bubble_text if _bubble_timer > 0.0 else ""

func play_emote(cmd: String) -> bool:
	match cmd:
		"/춤":
			_emote_name = "dance"
			_emote_timer = 3.5
			show_bubble("♪ 신난다 라면 댄스~ ♪", 3.4)
			return true
		"/맛있다":
			_emote_name = "yum"
			_emote_timer = 2.6
			show_bubble("크으~ 이 국물 맛이 끝내준다!", 2.8)
			return true
		"/박수":
			_emote_name = "clap"
			_emote_timer = 2.6
			show_bubble("짝짝짝! 최고의 라면!", 2.8)
			return true
		"/인사":
			_emote_name = "wave"
			_emote_timer = 2.8
			show_bubble("안녕하세요! 라면 한 그릇 하실래요?", 3.0)
			return true
	return false

func set_click_target(world_pos: Vector3) -> void:
	if not can_move:
		return
	if is_sitting:
		stand_up()
	_click_target = Vector3(
		clampf(world_pos.x, -WORLD_LIMIT, WORLD_LIMIT),
		0.0,
		clampf(world_pos.z, -WORLD_LIMIT, WORLD_LIMIT)
	)
	_has_click_target = true

func update_movement(delta: float, cam_yaw: float, is_first_person: bool) -> void:
	_time += delta
	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			_bubble_text = ""
			if _bubble_label:
				_bubble_label.visible = false

	if is_eating:
		_eat_timer -= delta
		_apply_pose(_pose_sit(true, _time), clampf(delta * 10.0, 0.0, 1.0))
		if _eat_timer <= 0.0:
			is_eating = false
			var finished_name := held_ramen_name
			holding_ramen = false
			held_ramen_name = ""
			_holding_is_tray = false
			_holding_is_drink = false
			_held_bowl.visible = false
			_held_tray.visible = false
			_drink_cup.visible = false
			show_bubble("잘 먹었습니다!", 2.8)
			eat_finished.emit(finished_name)
		return

	if not can_move:
		_apply_pose(_pose_idle(_time), clampf(delta * 8.0, 0.0, 1.0))
		return

	var input_vec := Vector2.ZERO
	if not is_npc and not _is_text_input_focused():
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			input_vec.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			input_vec.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			input_vec.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			input_vec.x += 1.0

	var move_dir := Vector3.ZERO
	if input_vec.length_squared() > 0.01:
		if is_sitting:
			stand_up()
		_has_click_target = false
		input_vec = input_vec.normalized()
		var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
		var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
		move_dir = (right * input_vec.x - forward * input_vec.y).normalized()
	elif _has_click_target:
		var diff := _click_target - global_position
		diff.y = 0.0
		if diff.length() < 0.32:
			_has_click_target = false
		else:
			move_dir = diff.normalized()

	var is_walking := holding_ramen or (npc_walk_only if is_npc else Input.is_key_pressed(KEY_SHIFT))
	var target_speed := 0.0
	if move_dir.length_squared() > 0.01:
		target_speed = WALK_SPEED if is_walking else RUN_SPEED

	_speed_smooth = lerpf(_speed_smooth, target_speed, clampf(delta * 10.0, 0.0, 1.0))
	current_speed = _speed_smooth

	if is_first_person:
		rotation.y = cam_yaw + PI

	if move_dir.length_squared() > 0.01:
		_emote_timer = 0.0
		var next_pos := global_position + move_dir * target_speed * delta
		next_pos.x = clampf(next_pos.x, -WORLD_LIMIT, WORLD_LIMIT)
		next_pos.z = clampf(next_pos.z, -WORLD_LIMIT, WORLD_LIMIT)
		if _world:
			next_pos = _world.resolve_collision(global_position, next_pos, 0.42)
		var moved := (next_pos - global_position).length()
		global_position = next_pos

		if not is_first_person:
			var target_yaw := atan2(move_dir.x, move_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 10.0, 0.0, 1.0))

		var g := _smoothstep(2.9, 3.8, _speed_smooth)
		var stride := lerpf(WALK_STRIDE, JOG_STRIDE, g)
		_phase += (moved / stride) * TAU
		_apply_pose(_pose_locomotion(_phase, g), clampf(delta * 14.0, 0.0, 1.0))
	else:
		if is_sitting:
			_apply_pose(_pose_sit(false, _time), clampf(delta * 10.0, 0.0, 1.0))
		elif _emote_timer > 0.0:
			_emote_timer -= delta
			_apply_pose(_pose_emote(_emote_name, _time), clampf(delta * 10.0, 0.0, 1.0))
		else:
			_apply_pose(_pose_idle(_time), clampf(delta * 8.0, 0.0, 1.0))

# ==============================================================================
# Motion.js 검증된 VRoid 0.x 본 자세 계산 함수들
# ==============================================================================
func _cyc(keys: Array, p: float) -> float:
	p = p - floor(p)
	var n := keys.size()
	var i := n - 1
	for k in range(n):
		if float(keys[k][0]) <= p:
			i = k
	if p < float(keys[0][0]):
		i = n - 1
	var k1: Array = keys[i]
	var k2: Array = keys[(i + 1) % n]
	var k0: Array = keys[(i - 1 + n) % n]
	var k3: Array = keys[(i + 2) % n]
	var span := float(k2[0]) - float(k1[0])
	if span <= 0.0:
		span += 1.0
	var d := p - float(k1[0])
	if d < 0.0:
		d += 1.0
	var t := d / span
	var t2 := t * t
	var t3 := t2 * t
	var m1 := (float(k2[1]) - float(k0[1])) * 0.5
	var m2 := (float(k3[1]) - float(k1[1])) * 0.5
	return (2.0 * t3 - 3.0 * t2 + 1.0) * float(k1[1]) + (t3 - 2.0 * t2 + t) * m1 + (-2.0 * t3 + 3.0 * t2) * float(k2[1]) + (t3 - t2) * m2

func _smoothstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _leg_sample(is_jog: bool, p: float) -> Vector3:
	var h := _cyc(JOG_HIP if is_jog else WALK_HIP, p)
	var k := _cyc(JOG_KNEE if is_jog else WALK_KNEE, p)
	var f := _cyc(JOG_FOOT if is_jog else WALK_FOOT, p)
	return Vector3(h, k, f - (h - k))

func _apply_carry_arms(p: Dictionary) -> void:
	# 양팔을 몸 앞 중앙으로 모아 두 손이 한강라면 용기 양옆을 감싸 쥐는 자세
	p["leftUpperArm"] = Vector3(0.42, -0.32, 1.24)
	p["leftLowerArm"] = Vector3(0.0, -1.28, 0.05)
	p["leftHand"] = Vector3(0.0, 0.0, 0.0)
	p["rightUpperArm"] = Vector3(0.42, 0.32, -1.24)
	p["rightLowerArm"] = Vector3(0.0, 1.28, -0.05)
	p["rightHand"] = Vector3(0.0, 0.0, 0.0)

func _pose_idle(t: float) -> Dictionary:
	var b := sin(t * 1.9)
	var w := sin(t * 0.55)
	var look := sin(t * 0.31) * sin(t * 0.13 + 1.0)
	var p := {
		"hipsDy": -0.006 + b * 0.003,
		"hips": Vector3(0.0, w * 0.02, w * 0.028),
		"spine": Vector3(-0.015 + b * 0.012, 0.0, -w * 0.02),
		"chest": Vector3(b * 0.016, 0.0, -w * 0.012),
		"neck": Vector3(0.01, look * 0.12, 0.0),
		"head": Vector3(-0.02 + b * 0.008, look * 0.16, w * 0.012),
		"leftUpperArm": Vector3(0.05, 0.05, 1.33 - b * 0.012),
		"leftLowerArm": Vector3(0.0, -0.26, 0.04),
		"leftHand": Vector3(0.0, 0.0, 0.08),
		"rightUpperArm": Vector3(0.05, -0.05, -1.33 + b * 0.012),
		"rightLowerArm": Vector3(0.0, 0.26, -0.04),
		"rightHand": Vector3(0.0, 0.0, -0.08),
		"leftUpperLeg": Vector3(0.02 + w * 0.012, 0.0, -0.03 - w * 0.028),
		"rightUpperLeg": Vector3(0.02 - w * 0.012, 0.0, 0.03 - w * 0.028),
		"leftLowerLeg": Vector3(-0.04 - maxf(0.0, w) * 0.05, 0.0, 0.0),
		"rightLowerLeg": Vector3(-0.04 - maxf(0.0, -w) * 0.05, 0.0, 0.0),
		"leftFoot": Vector3(0.02, 0.0, 0.03),
		"rightFoot": Vector3(0.02, 0.0, -0.03),
	}
	if holding_ramen:
		_apply_carry_arms(p)
	return p

func _pose_locomotion(ph: float, g: float) -> Dictionary:
	var p0 := ph / TAU
	var lw := _leg_sample(false, p0)
	var lj := _leg_sample(true, p0)
	var rw := _leg_sample(false, p0 + 0.5)
	var rj := _leg_sample(true, p0 + 0.5)
	var lh := lerpf(lw.x, lj.x, g); var lk := lerpf(lw.y, lj.y, g); var la := lerpf(lw.z, lj.z, g)
	var rh := lerpf(rw.x, rj.x, g); var rk := lerpf(rw.y, rj.y, g); var ra := lerpf(rw.z, rj.z, g)

	var c := cos(ph); var s := sin(ph)
	var bob := -cos(ph * 2.0 - 0.9)
	var yaw := -lerpf(0.09, 0.14, g) * c
	var tilt := -lerpf(0.045, 0.03, g) * s
	var lean := lerpf(0.045, 0.14, g)
	var sh := lerpf(0.17, 0.26, g) * c
	var arm_amp := lerpf(0.4, 0.5, g)
	var arm_mid := lerpf(0.02, -0.2, g)
	var swing_l := arm_mid - arm_amp * cos(ph - 0.25)
	var swing_r := arm_mid + arm_amp * cos(ph - 0.25)
	var elbow_base := lerpf(0.28, 1.35, g)
	var elbow_amp := lerpf(0.38, 0.25, g)

	var p := {
		"hipsDy": lerpf(-0.028, -0.05, g) + bob * lerpf(0.022, 0.04, g),
		"hips": Vector3(-lean * 0.35, yaw, tilt),
		"spine": Vector3(-lean * 0.45, sh * 0.5, -tilt * 0.7),
		"chest": Vector3(-lean * 0.20, sh * 0.5, -tilt * 0.3),
		"neck": Vector3(lean * 0.30, -(yaw + sh) * 0.45, 0.0),
		"head": Vector3(lean * 0.25, -(yaw + sh) * 0.45, tilt * 0.3),
		"leftUpperArm": Vector3(swing_l, 0.0, lerpf(1.34, 1.28, g)),
		"leftLowerArm": Vector3(0.0, -(elbow_base + maxf(0.0, swing_l - arm_mid) * elbow_amp), 0.05),
		"leftHand": Vector3(0.0, 0.0, 0.06),
		"rightUpperArm": Vector3(swing_r, 0.0, -lerpf(1.34, 1.28, g)),
		"rightLowerArm": Vector3(0.0, elbow_base + maxf(0.0, swing_r - arm_mid) * elbow_amp, -0.05),
		"rightHand": Vector3(0.0, 0.0, -0.06),
		"leftUpperLeg": Vector3(lh, yaw * -0.6, -0.02),
		"rightUpperLeg": Vector3(rh, yaw * -0.6, 0.02),
		"leftLowerLeg": Vector3(-lk, 0.0, 0.0),
		"rightLowerLeg": Vector3(-rk, 0.0, 0.0),
		"leftFoot": Vector3(la, 0.0, 0.0),
		"rightFoot": Vector3(ra, 0.0, 0.0),
	}
	if holding_ramen:
		_apply_carry_arms(p)
		p["spine"] = Vector3(p["spine"].x * 0.5, p["spine"].y * 0.3, p["spine"].z)
		p["chest"] = Vector3(p["chest"].x, p["chest"].y * 0.3, p["chest"].z)
		p["head"] = Vector3(-0.10, -yaw * 0.4, 0.0)
	return p

func _pose_sit(eating: bool, t: float) -> Dictionary:
	var u := fmod(t, EAT_PERIOD) / EAT_PERIOD
	var lift := _smoothstep(0.16, 0.40, u) * (1.0 - _smoothstep(0.72, 0.90, u)) if eating else 0.0
	var dip := sin(minf(1.0, u / 0.16) * PI) * (1.0 if (eating and u < 0.16) else 0.0)
	var slurp := _smoothstep(0.40, 0.46, u) * (1.0 - _smoothstep(0.66, 0.72, u)) if eating else 0.0
	var suck := slurp * sin(t * 22.0) * 0.015
	var lean := (0.10 + lift * 0.16 + dip * 0.05) if eating else 0.04
	return {
		"hipsDy": -0.35,
		"hips": Vector3.ZERO,
		"spine": Vector3(-(0.06 + lean * 0.5), 0.0, 0.0),
		"chest": Vector3(-(0.04 + lean * 0.35), 0.0, 0.0),
		"neck": Vector3(-(0.04 + lean * 0.4) + suck, -lift * 0.05, 0.0),
		"head": Vector3(-(0.06 + lean * 0.5) + suck, -lift * 0.06, 0.0),
		"leftUpperArm": Vector3(0.50, 0.0, 1.24),
		"leftLowerArm": Vector3(0.0, -1.10 if eating else -0.60, 0.25),
		"leftHand": Vector3.ZERO,
		"rightUpperArm": Vector3(0.50 + lift * 0.42 - dip * 0.05, 0.0, -1.24 + lift * 0.12),
		"rightLowerArm": Vector3(0.0, (1.10 + lift * 0.88 - dip * 0.12) if eating else 0.60, (-0.25 - lift * 0.30) if eating else -0.25),
		"rightHand": Vector3.ZERO,
		"leftUpperLeg": Vector3(1.38, 0.05, -0.03),
		"rightUpperLeg": Vector3(1.38, -0.05, 0.03),
		"leftLowerLeg": Vector3(-1.42, 0.0, 0.0),
		"rightLowerLeg": Vector3(-1.42, 0.0, 0.0),
		"leftFoot": Vector3(0.05, 0.0, 0.0),
		"rightFoot": Vector3(0.05, 0.0, 0.0),
	}

func _pose_emote(ename: String, t: float) -> Dictionary:
	var p := _pose_idle(t)
	match ename:
		"dance":
			# 전신 리듬 댄스: 좌우 골반 스웨이 + 무릎 바운스 + 양팔 번갈아 펌핑 + 고개 리듬
			var s := sin(t * 7.5)
			var b := absf(sin(t * 7.5))
			p["hipsDy"] = -0.07 + b * 0.08
			p["hips"] = Vector3(0.0, s * 0.24, s * 0.12)
			p["spine"] = Vector3(-0.04, -s * 0.14, -s * 0.10)
			p["chest"] = Vector3(0.02, s * 0.12, s * 0.08)
			p["head"] = Vector3(-0.04 + b * 0.08, -s * 0.10, s * 0.12)
			p["leftUpperArm"] = Vector3(0.35 + s * 0.28, -0.15, 0.55 - s * 0.42)
			p["rightUpperArm"] = Vector3(0.35 - s * 0.28, 0.15, -0.55 - s * 0.42)
			p["leftLowerArm"] = Vector3(0.0, -1.05 - maxf(0.0, s) * 0.35, 0.12)
			p["rightLowerArm"] = Vector3(0.0, 1.05 + maxf(0.0, -s) * 0.35, -0.12)
			p["leftUpperLeg"] = Vector3(0.18 - b * 0.16, 0.0, -0.05)
			p["rightUpperLeg"] = Vector3(0.18 - b * 0.16, 0.0, 0.05)
			p["leftLowerLeg"] = Vector3(-0.34 + b * 0.28, 0.0, 0.0)
			p["rightLowerLeg"] = Vector3(-0.34 + b * 0.28, 0.0, 0.0)
		"wave":
			# 반갑게 손 흔들기 + 살짝 고개 숙여 인사!
			var w := sin(t * 10.0)
			p["spine"] = Vector3(-0.10, 0.06, -0.04)
			p["head"] = Vector3(-0.08, 0.08, 0.08 + w * 0.05)
			p["leftUpperArm"] = Vector3(0.08, 0.0, 1.28)
			p["leftLowerArm"] = Vector3(0.0, -0.35, 0.05)
			p["rightUpperArm"] = Vector3(0.30, 0.10, -0.38)
			p["rightLowerArm"] = Vector3(0.0, 1.15, -0.18 + w * 0.42)
			p["rightHand"] = Vector3(0.0, 0.0, w * 0.25)
		"clap":
			# 양팔을 가슴 앞 중앙으로 모아 진짜 박수 치는 모션! (y 부호 안쪽으로 교정)
			var c := absf(sin(t * 12.0))
			p["hipsDy"] = -0.015 + c * 0.018
			p["chest"] = Vector3(-0.03 + c * 0.04, 0.0, 0.0)
			p["head"] = Vector3(-0.05 + c * 0.06, 0.0, sin(t * 6.0) * 0.06)
			p["leftUpperArm"] = Vector3(0.48, -0.42 + c * 0.10, 1.14)
			p["rightUpperArm"] = Vector3(0.48, 0.42 - c * 0.10, -1.14)
			p["leftLowerArm"] = Vector3(0.0, -1.32 + c * 0.28, 0.10)
			p["rightLowerArm"] = Vector3(0.0, 1.32 - c * 0.28, -0.10)
		"yum":
			# 양손을 볼 가까이 대고 감탄하며 행복하게 까딱거리는 '맛있다!' 포즈
			var s := sin(t * 6.0)
			var b := absf(s)
			p["hipsDy"] = -0.03 + b * 0.03
			p["spine"] = Vector3(-0.05, 0.0, s * 0.06)
			p["head"] = Vector3(-0.10 + b * 0.08, s * 0.08, s * 0.16)
			p["leftUpperArm"] = Vector3(0.58, -0.26, 0.94)
			p["rightUpperArm"] = Vector3(0.58, 0.26, -0.94)
			p["leftLowerArm"] = Vector3(0.0, -1.55, 0.22)
			p["rightLowerArm"] = Vector3(0.0, 1.55, -0.22)
	return p

func _apply_pose(pose: Dictionary, blend: float) -> void:
	if _skeleton == null:
		return
	var target_dy: float = pose.get("hipsDy", 0.0)
	_model_holder.position.y = lerpf(_model_holder.position.y, target_dy, blend)
	for key in _bones:
		var target_v: Vector3 = pose.get(key, Vector3.ZERO)
		var cur_v: Vector3 = _current_rot.get(key, Vector3.ZERO)
		var next_v := cur_v.lerp(target_v, blend)
		_current_rot[key] = next_v
		var q := Basis.from_euler(next_v, EULER_ORDER_XYZ).get_rotation_quaternion()
		_skeleton.set_bone_pose_rotation(_bones[key], q)

	# 들고 있는 그릇/쟁반을 실제 양손 중점에 자동 스냅 + 식사 시 젓가락 또는 음료 머그컵 스냅!
	if _bones.has("leftHand") and _bones.has("rightHand"):
		var lh_local := _skeleton.get_bone_global_pose(_bones["leftHand"]).origin
		var rh_local := _skeleton.get_bone_global_pose(_bones["rightHand"]).origin
		var lh_world := _skeleton.to_global(lh_local)
		var rh_world := _skeleton.to_global(rh_local)
		if holding_ramen and not is_sitting:
			var mid := to_local((lh_world + rh_world) * 0.5)
			if _holding_is_tray:
				_held_tray.position = Vector3(mid.x, mid.y + 0.02, mid.z + 0.05)
			else:
				_held_bowl.position = Vector3(mid.x, mid.y + 0.02, mid.z + 0.04)
		if is_eating:
			if _holding_is_drink:
				_chopsticks.visible = false
				_drink_cup.visible = true
				_drink_cup.position = to_local(rh_world)
			else:
				_drink_cup.visible = false
				_chopsticks.visible = true
				_chopsticks.position = to_local(rh_world)
		else:
			_chopsticks.visible = false
			_drink_cup.visible = false

func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus := vp.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit

func has_active_target() -> bool:
	return _has_click_target

func trigger_npc_emote(emote_id: String, msg: String = "", duration: float = 3.0) -> void:
	_emote_name = emote_id
	_emote_timer = duration
	if not msg.is_empty():
		show_bubble(msg, duration + 0.4)

func configure_as_npc(avatar_idx: int, npc_name: String, outfit_tint: Color) -> void:
	is_npc = true
	npc_walk_only = true
	npc_display_name = npc_name
	_time = randf_range(0.0, 20.0)
	_phase = randf_range(0.0, TAU)
	_load_avatar(avatar_idx)
	if _current_model:
		_apply_npc_tint_and_cull(_current_model, outfit_tint)
	if not use_2d_overlay:
		if _name_label == null:
			_name_label = Label3D.new()
			_name_label.position = Vector3(0, 1.78, 0)
			_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_name_label.font = load("res://assets/fonts/NotoSansKR.ttf")
			_name_label.font_size = 36
			_name_label.outline_size = 10
			_name_label.outline_modulate = Color(0.06, 0.08, 0.12, 0.95)
			_name_label.modulate = Color(0.95, 0.98, 1.0, 1.0)
			_name_label.pixel_size = 0.0028
			_name_label.visibility_range_end = 22.0
			_name_label.visibility_range_end_margin = 2.0
			add_child(_name_label)
		_name_label.text = npc_name
	elif _name_label:
		_name_label.visible = false
	if _bubble_label:
		_bubble_label.visible = false
		_bubble_label.position = Vector3(0, 2.08, 0)

func _apply_npc_tint_and_cull(node: Node, tint: Color) -> void:
	if node is MeshInstance3D and node.mesh:
		var mi := node as MeshInstance3D
		mi.visibility_range_end = 24.0
		mi.visibility_range_end_margin = 2.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(si)
			var mname := mat.resource_name.to_lower() if mat else ""
			# 의상(Tops/Bottoms)과 헤어만 최소 틴트 복제, 투명 알파는 alpha_scissor로 경량화
			var is_outfit := (mname.find("tops") != -1 or mname.find("bottoms") != -1 or mname.find("hair") != -1)
			if mat is StandardMaterial3D and is_outfit:
				var sm: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				sm.albedo_color = sm.albedo_color.lerp(tint, 0.34)
				if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					sm.alpha_scissor_threshold = 0.42
				mi.set_surface_override_material(si, sm)
	for ch in node.get_children():
		_apply_npc_tint_and_cull(ch, tint)
