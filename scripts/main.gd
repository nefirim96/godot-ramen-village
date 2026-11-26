extends Node3D

## 보글보글 라면마을 메인 컨트롤러: 3인칭/1인칭 전환 + 부드러운 화면 드래그 회전 + 조리 줌인 루프

enum Mode {
	WORLD,
	COOKING,
	SHOWCASE,
}

var _mode: Mode = Mode.WORLD
var _first_person: bool = false
var _cam: Camera3D
var _world: VillageWorld
var _pot: RamenPot
var _player: PlayerAvatar
var _npc_mgr: NpcManager
var _sfx: SoundFX
var _hud: RamenHUD
var _chat_safety: ChatSafety

# 카메라 회전 & 드래그 상태 (좌클릭 드래그 & 우클릭 드래그 모두 화면 회전 지원!)
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.42
var _cam_dist: float = 7.6
var _rmb_down: bool = false
var _lmb_down: bool = false
var _lmb_dragged: bool = false
var _lmb_press_pos: Vector2 = Vector2.ZERO
var _orbit_angle: float = 0.0

var _nearby_action: String = ""
var _nearby_seat: Dictionary = {}
var _nearby_payload: Dictionary = {}
var _last_finished_ramen: Dictionary = {}

func _ready() -> void:
	_chat_safety = ChatSafety.new()

	_sfx = SoundFX.new()
	add_child(_sfx)

	_world = VillageWorld.new()
	add_child(_world)

	_pot = RamenPot.new()
	_pot.position = VillageWorld.COOK_STATION_POS
	_pot.rotation.y = VillageWorld.COOK_STATION_ROT_Y
	_pot.bind_sound(_sfx)
	add_child(_pot)

	_player = PlayerAvatar.new()
	_player.position = Vector3(0.0, 0.0, -2.5)
	_player.bind_world(_world)
	add_child(_player)

	_cam = Camera3D.new()
	_cam.fov = 52.0
	add_child(_cam)

	_hud = RamenHUD.new()
	add_child(_hud)

	_npc_mgr = NpcManager.new()
	add_child(_npc_mgr)
	_npc_mgr.setup(_world, _player, _sfx, _hud)

	_connect_signals()
	_hud.sync_audio_controls(_sfx.bgm_volume, _sfx.sfx_volume, _sfx.muted)
	_hud.set_zone_bgm_title(_sfx.get_current_zone_title())
	_pot.select_ramen("bulkkeun")
	_hud.append_chat("안내", "보글보글 라면마을! 주민들과 인사([E])하고 구역별 음악을 즐겨 보세요. (V: 시점 전환)", "#ffd97d")

func _connect_signals() -> void:
	_hud.enter_cooking_pressed.connect(_enter_cooking_mode)
	_hud.exit_cooking_pressed.connect(_exit_cooking_mode)
	_hud.interact_pressed.connect(_trigger_nearby_action)
	_hud.chat_submitted.connect(_on_chat_submitted)
	_hud.view_toggle_pressed.connect(_toggle_first_person)
	_hud.avatar_cycle_pressed.connect(func():
		var aname := _player.cycle_avatar()
		_hud.set_avatar_label(aname)
		_sfx.play_click()
	)
	_hud.time_cycle_pressed.connect(func():
		var name_s := _world.cycle_time_mode()
		_hud.set_time_label(name_s)
		_sfx.play_click()
	)
	_hud.outlet_modal_requested.connect(func():
		if _world.zones:
			_hud.open_outlet_shop_modal(_world.zones.get_my_shop_data())
			_sfx.play_click()
	)
	_hud.my_shop_saved.connect(func(data: Dictionary):
		if _world.zones:
			_world.zones.save_my_shop(data)
			_hud.show_toast("서쪽 아울렛 '내 가게' 간판에 미리보기가 반영되었습니다!", Color(0.55, 0.96, 0.65))
			_sfx.play_complete()
	)
	_hud.bgm_volume_changed.connect(_sfx.set_bgm_volume)
	_hud.sfx_volume_changed.connect(_sfx.set_sfx_volume)
	_hud.audio_mute_toggled.connect(_sfx.set_muted)
	_sfx.zone_bgm_changed.connect(func(ztitle: String):
		_hud.set_zone_bgm_title(ztitle)
	)

	_hud.ramen_selected.connect(_pot.select_ramen)
	_hud.water_mode_selected.connect(_pot.select_water_mode)
	_hud.pour_water_pressed.connect(_pot.pour_water)
	_hud.heat_selected.connect(_pot.set_heat)
	_hud.finish_pressed.connect(_pot.finish_cooking)
	_hud.reset_pressed.connect(func():
		_pot.reset_pot()
		_mode = Mode.COOKING
	)
	_hud.topping_pressed.connect(_pot.add_topping)
	_hud.take_ramen_to_world_pressed.connect(_on_take_ramen_to_world)

	_pot.state_changed.connect(_hud.update_state)
	_pot.feedback_emitted.connect(_hud.show_toast)
	_pot.cooking_finished.connect(func(report: Dictionary):
		_last_finished_ramen = _pot.current_ramen
		_mode = Mode.SHOWCASE
		_orbit_angle = 0.0
		_hud.show_report(report)
	)
	_player.eat_finished.connect(func(rname: String):
		_hud.append_chat("안내", "%s 한 그릇을 깔끔하게 비웠습니다!" % rname, "#9ef0a8")
		_sfx.play_complete()
	)

func _toggle_first_person() -> void:
	_first_person = not _first_person
	_player.set_first_person_hidden(_first_person)
	if _first_person:
		_cam_pitch = clampf(_cam_pitch, -0.35, 0.45)
		_hud.set_view_label("1인칭 (V)")
		_hud.show_toast("1인칭 시점 · 마우스 드래그로 주변을 둘러보세요", Color(0.65, 0.90, 1.0))
	else:
		_cam_pitch = clampf(_cam_pitch, 0.18, 1.05)
		_hud.set_view_label("3인칭 (V)")
		_hud.show_toast("3인칭 시점 · 마우스 드래그로 회전, 휠로 줌", Color(1.0, 0.92, 0.65))
	_sfx.play_click()

func _unhandled_input(event: InputEvent) -> void:
	if _mode != Mode.WORLD:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_exit_cooking_mode()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_down = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_lmb_down = true
				_lmb_dragged = false
				_lmb_press_pos = mb.position
			else:
				if _lmb_down and not _lmb_dragged and not _first_person:
					_handle_ground_click(mb.position)
				_lmb_down = false
				_lmb_dragged = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and not _first_person:
			_cam_dist = clampf(_cam_dist - 0.8, 3.8, 14.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and not _first_person:
			_cam_dist = clampf(_cam_dist + 0.8, 3.8, 14.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _lmb_down and not _lmb_dragged:
			if mm.position.distance_to(_lmb_press_pos) > 6.0:
				_lmb_dragged = true
		if _rmb_down or _lmb_dragged:
			_cam_yaw -= mm.relative.x * 0.0065
			if _first_person:
				_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.005, -0.55, 0.65)
			else:
				_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.005, 0.16, 1.10)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit:
			return
		if ke.keycode == KEY_E:
			_trigger_nearby_action()
		elif ke.keycode == KEY_V:
			_toggle_first_person()

func _handle_ground_click(screen_pos: Vector2) -> void:
	var origin := _cam.project_ray_origin(screen_pos)
	var dir := _cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return
	var t := -origin.y / dir.y
	if t > 0.0 and t < 90.0:
		var hit := origin + dir * t
		_player.set_click_target(hit)

func _enter_cooking_mode() -> void:
	_player.stand_up()
	_player.can_move = false
	_player.set_first_person_hidden(false)
	_player.position = VillageWorld.COOK_INTERACT_POS
	_player.rotation.y = PI * 0.5
	_mode = Mode.COOKING
	_hud.set_cooking_mode(true)
	_sfx.play_click()

func _exit_cooking_mode() -> void:
	_mode = Mode.WORLD
	_player.can_move = true
	_player.set_first_person_hidden(_first_person)
	_hud.set_cooking_mode(false)
	_sfx.play_click()

func _on_take_ramen_to_world() -> void:
	var rname: String = _last_finished_ramen.get("name", "라면")
	var col: Color = _last_finished_ramen.get("broth_color", Color(0.76, 0.18, 0.08))
	_player.hold_ramen(rname, col)
	_pot.reset_pot()
	_exit_cooking_mode()
	_hud.show_toast("실내 또는 야외 테이블로 걸어가서 [E] 키로 앉아 드세요!", Color(1.0, 0.90, 0.55))

func _on_chat_submitted(raw: String) -> void:
	var res := _chat_safety.sanitize_and_validate(raw)
	if not res["ok"]:
		var reason: String = res.get("reason", "")
		if not reason.is_empty():
			_hud.show_toast(reason, Color(1.0, 0.55, 0.45))
		return
	var clean: String = res["text"]
	if _player.play_emote(clean):
		_hud.append_chat("이모트", clean, "#9be8ff")
	else:
		_player.show_bubble(clean, 4.0)
		_hud.append_chat("나", clean, "#f7f3e3")
	_sfx.play_click()

func _trigger_nearby_action() -> void:
	if _player.is_sitting:
		_player.stand_up()
		_sfx.play_click()
		return
	match _nearby_action:
		"cook":
			_enter_cooking_mode()
		"sit":
			if not _nearby_seat.is_empty():
				var had_food := _player.holding_ramen
				_player.sit_and_eat(_nearby_seat["seat_pos"], _nearby_seat["look_pos"])
				if had_food:
					_sfx.play_slurp()
				else:
					_sfx.play_click()
		"talk_npc":
			if _npc_mgr and not _nearby_payload.is_empty():
				_npc_mgr.interact_with_npc(_nearby_payload)
		"arcade":
			var gname: String = _nearby_payload.get("name", "아케이드")
			var url: String = _nearby_payload.get("url", "https://arcai.kro.kr")
			_hud.show_toast("%s 실행! (%s)" % [gname, url], Color(0.48, 0.88, 1.0))
			_sfx.play_complete()
			if OS.has_feature("web"):
				JavaScriptBridge.eval("window.open('%s', '_blank');" % url)
			else:
				OS.shell_open(url)
		"outlet_stairs":
			var to_2f: bool = _nearby_payload.get("to_2f", true)
			var dest: Vector3 = _nearby_payload.get("dest", Vector3.ZERO)
			_player.global_position = dest
			_player.show_bubble("2층 B동(B-1~B-20 입점 준비중)에 올라왔어요!" if to_2f else "1층 A동으로 내려왔어요!", 3.5)
			_sfx.play_click()
		"outlet_info":
			var bname: String = _nearby_payload.get("name", "가게")
			var bmenu: String = _nearby_payload.get("menu", "대표 메뉴")
			var bdesc: String = _nearby_payload.get("desc", "")
			var bcol: Color = _nearby_payload.get("col", Color(0.82, 0.24, 0.12))
			var bglb: String = _nearby_payload.get("glb", "")
			var is_food: bool = _nearby_payload.get("is_food", false)
			var is_drink: bool = _nearby_payload.get("is_drink", false)
			if is_food:
				_player.hold_outlet_menu(bmenu, bglb, is_drink, bcol)
				var action_txt := "자리에 앉아 호로록 드세요!" if is_drink else "푸드코트 테이블에서 드세요!"
				_hud.show_toast("[%s] %s 쟁반 픽업! (%s) · %s" % [bname, bmenu, bdesc, action_txt], Color(1.0, 0.92, 0.60))
			else:
				_player.show_bubble("향긋한 %s! 기분이 좋아져요~" % bmenu, 3.5)
				_hud.show_toast("[%s] %s (%s)" % [bname, bmenu, bdesc], Color(0.88, 0.98, 0.86))
			_sfx.play_complete()
		"my_shop":
			if _world.zones:
				_hud.open_outlet_shop_modal(_world.zones.get_my_shop_data())
				_sfx.play_click()

func _process(delta: float) -> void:
	if _mode == Mode.WORLD:
		_player.update_movement(delta, _cam_yaw, _first_person)
		_sfx.update_zone_by_position(_player.global_position, delta)
		_sfx.update_footsteps(0.0 if _player.is_sitting else _player.current_speed, delta)
		_update_nearby_interact()
		_update_world_camera(delta)
	elif _mode == Mode.COOKING:
		_world.set_indoor_roof_hidden(true)
		# 축소된 한강라면 용기에 맞춘 근접 줌인 카메라
		var target_pos := VillageWorld.COOK_STATION_POS + Vector3(-1.12, 0.98, 0.0)
		var look_pos := VillageWorld.COOK_STATION_POS + Vector3(0.0, 0.28, 0.0)
		if _cam.position.distance_squared_to(target_pos) > 0.0004:
			_cam.position = _cam.position.lerp(target_pos, clampf(delta * 5.5, 0.0, 1.0))
			_cam.look_at(look_pos, Vector3.UP)
	elif _mode == Mode.SHOWCASE:
		_world.set_indoor_roof_hidden(true)
		_orbit_angle += delta * 0.48
		var target_pos := VillageWorld.COOK_STATION_POS + Vector3(-0.92 + sin(_orbit_angle) * 0.35, 0.88, cos(_orbit_angle) * 0.90)
		var look_pos := VillageWorld.COOK_STATION_POS + Vector3(0.0, 0.28, 0.0)
		_cam.position = _cam.position.lerp(target_pos, clampf(delta * 5.0, 0.0, 1.0))
		_cam.look_at(look_pos, Vector3.UP)

func _update_world_camera(delta: float) -> void:
	# 플레이어나 카메라가 실내 구역(라면가게 · 아케이드 오락실 · 아울렛)에 있으면 지붕 자동 숨김!
	var pp := _player.global_position
	var in_shop := absf(pp.x) < 13.8 and pp.z < 1.5 and pp.z > -17.0
	_world.set_indoor_roof_hidden(in_shop or _cam.position.z < 1.0)
	if _world.zones:
		_world.zones.update_indoor_roofs(pp, _cam.position)
	if _first_person:
		var eye_h := 1.18 if _player.is_sitting else 1.52
		var eye_pos := _player.global_position + Vector3(0.0, eye_h, 0.0)
		_cam.position = _cam.position.lerp(eye_pos, clampf(delta * 14.0, 0.0, 1.0))
		var look_dir := Vector3(
			-sin(_cam_yaw) * cos(_cam_pitch),
			sin(_cam_pitch),
			-cos(_cam_yaw) * cos(_cam_pitch)
		)
		_cam.look_at(eye_pos + look_dir * 4.0, Vector3.UP)
	else:
		var focus := _player.global_position + Vector3(0.0, 1.32, 0.0)
		var offset := Vector3(
			sin(_cam_yaw) * cos(_cam_pitch) * _cam_dist,
			sin(_cam_pitch) * _cam_dist,
			cos(_cam_yaw) * cos(_cam_pitch) * _cam_dist
		)
		var desired := focus + offset
		_cam.position = _cam.position.lerp(desired, clampf(delta * 9.0, 0.0, 1.0))
		_cam.look_at(focus, Vector3.UP)

func _update_nearby_interact() -> void:
	if _player.is_sitting:
		_nearby_action = "stand"
		_hud.set_interact_prompt("[E] 자리에서 일어나기")
		return

	var p := _player.global_position
	if p.distance_to(VillageWorld.COOK_INTERACT_POS) < 3.0 or p.distance_to(VillageWorld.SHELF_INTERACT_POS) < 3.2:
		_nearby_action = "cook"
		if p.distance_to(VillageWorld.SHELF_INTERACT_POS) < 3.2:
			_hud.set_interact_prompt("[E] 라면 뷔페에서 고르고 끓이기")
		else:
			_hud.set_interact_prompt("[E] 한강 라면 끓이기")
		return

	var best_seat: Dictionary = {}
	var best_seat_dist := 2.25
	for seat in _world.dining_seats:
		if _npc_mgr and _npc_mgr.is_seat_occupied_by_npc(seat["seat_pos"]):
			continue
		var sd := p.distance_to(seat["seat_pos"])
		if sd < best_seat_dist:
			best_seat_dist = sd
			best_seat = seat
	if not best_seat.is_empty():
		_nearby_action = "sit"
		_nearby_seat = best_seat
		if _player.holding_ramen:
			_hud.set_interact_prompt("[E] 앉아서 %s 먹기" % _player.held_ramen_name)
		else:
			_hud.set_interact_prompt("[E] 테이블·벤치에 앉기")
		return

	if _world.zones:
		for m in _world.zones.arcade_machines:
			if p.distance_to(m["pos"]) < 2.2:
				_nearby_action = "arcade"
				_nearby_payload = m
				_hud.set_interact_prompt("[E] %s 플레이 (arcai.kro.kr)" % m["name"])
				return
		if p.distance_to(_world.zones.stair_1f_pos) < 2.8 and p.y < 2.2:
			_nearby_action = "outlet_stairs"
			_nearby_payload = {"to_2f": true, "dest": _world.zones.stair_2f_pos + Vector3(0, 0, -0.8)}
			_hud.set_interact_prompt("[E] 아울렛 2층(B동 · B-1~B-20)으로 올라가기")
			return
		if p.distance_to(_world.zones.stair_2f_pos) < 3.0 and p.y >= 2.2:
			_nearby_action = "outlet_stairs"
			_nearby_payload = {"to_2f": false, "dest": _world.zones.stair_1f_pos + Vector3(0, 0, 0.8)}
			_hud.set_interact_prompt("[E] 아울렛 1층(A동 · A-1~A-20)으로 내려가기")
			return
		if p.distance_to(_world.zones.my_shop_pos) < 3.0 and p.y < 2.2:
			_nearby_action = "my_shop"
			_hud.set_interact_prompt("[E] [A-8] 내 가게 꾸미기 (미리보기)")
			return
		for b in _world.zones.outlet_booths:
			if p.distance_to(b["pos"]) < 2.8 and p.y < 2.2:
				_nearby_action = "outlet_info"
				_nearby_payload = b
				var rid: String = b.get("room_id", "")
				var verb := "시식하기 (쟁반 픽업)" if b.get("is_food", false) else "구경하기"
				_hud.set_interact_prompt("[E] [%s] %s — %s %s" % [rid, b["name"], b["menu"], verb])
				return

	if _npc_mgr:
		var near_npc := _npc_mgr.find_nearby_npc(p, 2.35)
		if not near_npc.is_empty():
			_nearby_action = "talk_npc"
			_nearby_payload = near_npc
			_hud.set_interact_prompt("[E] %s에게 인사·대화하기" % str(near_npc["name"]))
			return

	_nearby_action = ""
	_nearby_seat = {}
	_nearby_payload = {}
	_hud.set_interact_prompt("")
