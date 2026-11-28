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

# 타이쿤 루프
var _tycoon: TycoonState
var _quality: QualityMode
var _prewarming: bool = false
var _fps_watch_t: float = 0.0
var _fps_watch_frames: int = 0
var _fps_watch_done: bool = false
var _last_report: Dictionary = {}
var _focus_order_id: int = -1
var _perf_accum: float = 0.0

func _ready() -> void:
	_chat_safety = ChatSafety.new()

	_sfx = SoundFX.new()
	add_child(_sfx)

	_tycoon = TycoonState.new()
	add_child(_tycoon)

	_quality = QualityMode.new()
	add_child(_quality)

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
	_hud.update_tycoon(_tycoon.snapshot())
	_hud.set_quality_label(_quality.label())
	_hud.append_chat("안내", "보글보글 라면마을! 상단 주문 티켓을 눌러 손님 라면을 끓이고 서빙해 코인을 모아 보세요. (도감: Tab · 시점: V)", "#ffd97d")
	await _prewarm_world()
	if "--perf-probe" in OS.get_cmdline_user_args():
		_run_perf_probe()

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
	_hud.quality_cycle_pressed.connect(_cycle_quality)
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
	_hud.ramen_selected.connect(func(_rid: String):
		_last_report = {}
		_refresh_order_focus()
	)
	_hud.water_mode_selected.connect(_pot.select_water_mode)
	_hud.pour_water_pressed.connect(_pot.pour_water)
	_hud.heat_selected.connect(_pot.set_heat)
	_hud.finish_pressed.connect(_pot.finish_cooking)
	_hud.reset_pressed.connect(func():
		_last_report = {}
		_pot.reset_pot()
		_mode = Mode.COOKING
	)
	_hud.topping_pressed.connect(func(tid: String):
		_pot.add_topping(tid)
		_refresh_order_focus()
	)
	_hud.take_ramen_to_world_pressed.connect(_on_take_ramen_to_world)

	_pot.state_changed.connect(_hud.update_state)
	_pot.feedback_emitted.connect(_hud.show_toast)
	_pot.cooking_finished.connect(func(report: Dictionary):
		_last_finished_ramen = _pot.current_ramen
		_last_report = report
		_mode = Mode.SHOWCASE
		_orbit_angle = 0.0
		if _tycoon.record_cooked(report):
			_hud.append_chat("도감", "새 레시피 등록: %s (%s등급)" % [report["ramen_name"], report["grade"]], "#ffd97d")
		_hud.show_report(report, _tycoon.preview_serve(report))
	)

	# 타이쿤 루프 연결
	_tycoon.changed.connect(func(snap: Dictionary):
		_hud.update_tycoon(snap)
		_refresh_order_focus()
	)
	_tycoon.order_added.connect(_on_order_added)
	_tycoon.order_expired.connect(func(o: Dictionary):
		_hud.append_chat("주문", "%s 님이 기다리다 돌아갔어요. (평점 하락)" % o["customer"], "#ff9a8a")
		_hud.show_toast("주문 #%d %s 님이 떠났습니다..." % [int(o["id"]), o["customer"]], Color(1.0, 0.55, 0.45))
		if int(o["id"]) == _focus_order_id:
			_focus_order_id = -1
	)
	_tycoon.level_up.connect(func(lv: int):
		_hud.show_toast("가게 레벨 업! Lv.%d · 주문 슬롯 %d개" % [lv, _tycoon.max_orders()], Color(1.0, 0.86, 0.40))
		_hud.append_chat("가게", "Lv.%d 달성! 손님이 더 자주 찾아옵니다." % lv, "#ffd97d")
		_sfx.play_complete()
	)
	_hud.unlock_ramen_requested.connect(func(rid: String):
		var res := _tycoon.try_unlock_ramen(rid)
		var rname: String = RamenCatalog.get_ramen(rid)["name"]
		if res["ok"]:
			_hud.show_toast("%s 해금! 이제 주문에도 등장합니다." % rname, Color(0.55, 0.96, 0.65))
			_sfx.play_coin()
		else:
			_hud.show_toast("%s 해금까지 %d코인이 더 필요해요." % [rname, int(res["need"])], Color(1.0, 0.72, 0.42))
			_sfx.play_click()
	)
	_hud.unlock_topping_requested.connect(func(tid: String):
		var res := _tycoon.try_unlock_topping(tid)
		var tname: String = RamenCatalog.get_topping(tid)["name"]
		if res["ok"]:
			_hud.show_toast("토핑 %s 해금!" % tname, Color(0.55, 0.96, 0.65))
			_sfx.play_coin()
		else:
			_hud.show_toast("%s 해금까지 %d코인이 더 필요해요." % [tname, int(res["need"])], Color(1.0, 0.72, 0.42))
			_sfx.play_click()
	)
	_hud.serve_order_pressed.connect(_serve_current)
	_hud.order_ticket_pressed.connect(_focus_order)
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

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		if ke.keycode == KEY_TAB:
			_hud.toggle_codex()
			_sfx.play_click()
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_F3:
			_hud.toggle_perf()
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_P:
			_cycle_quality()
			get_viewport().set_input_as_handled()

# ─────────────────────────── 타이쿤 루프 ───────────────────────────

func _on_order_added(o: Dictionary) -> void:
	_sfx.play_order_bell()
	_hud.append_chat("주문", "#%d %s: %s" % [int(o["id"]), o["customer"], _tycoon.describe_order(o)], "#ffe08a")
	if _npc_mgr:
		_npc_mgr.react_by_name(str(o["customer"]), "wave", str(o["line"]))

func _focus_order(oid: int) -> void:
	var order: Dictionary = {}
	for o in _tycoon.orders:
		if int(o["id"]) == oid:
			order = o
			break
	if order.is_empty():
		return
	if _mode == Mode.WORLD:
		_enter_cooking_mode()
	var same_ramen := str(_pot.current_ramen["id"]) == str(order["ramen_id"])
	if _pot.phase == RamenPot.Phase.IDLE:
		if not same_ramen:
			_pot.select_ramen(str(order["ramen_id"]))
		if str(order["water"]) != "":
			_pot.select_water_mode(str(order["water"]))
		_last_report = {}
		_hud.show_toast("주문 #%d 준비: %s" % [oid, _tycoon.describe_order(order)], Color(0.62, 0.95, 0.70))
	elif not same_ramen:
		_hud.show_toast("지금 끓이는 라면을 먼저 완성하거나 '새 라면 끓이기'를 눌러 주세요.", Color(1.0, 0.72, 0.42))
	_focus_order_id = oid
	_sfx.play_click()
	_refresh_order_focus()

func _refresh_order_focus() -> void:
	var rid := str(_pot.current_ramen["id"])
	var target: Dictionary = {}
	for o in _tycoon.orders:
		if int(o["id"]) == _focus_order_id and str(o["ramen_id"]) == rid:
			target = o
			break
	if target.is_empty():
		for o in _tycoon.orders:
			if str(o["ramen_id"]) == rid:
				target = o
				break
	if target.is_empty():
		_hud.set_order_focus("")
		return
	var have: Array = []
	for t in _pot.added_toppings:
		have.append(t["id"])
	var parts: Array = []
	for tid in target["toppings"]:
		var mark := "●" if have.has(tid) else "○"
		parts.append("%s %s" % [mark, RamenCatalog.get_topping(tid)["name"]])
	var txt := "주문 #%d %s 님" % [int(target["id"]), target["customer"]]
	if not parts.is_empty():
		txt += "\n요청 토핑: " + "  ".join(parts)
	if str(target["water"]) != "":
		var ok := str(_pot.current_water["id"]) == str(target["water"])
		txt += "\n물량: %s %s" % ["●" if ok else "○", RamenCatalog.get_water_mode(target["water"])["name"]]
	_hud.set_order_focus(txt)

func _serve_current() -> void:
	if _last_report.is_empty():
		return
	var res := _tycoon.serve(_last_report)
	var coins := int(res["coins"])
	_sfx.play_coin()
	if bool(res.get("has_order", false)):
		var o: Dictionary = res["order"]
		var stars := float(res["stars"])
		_hud.pop_coins(coins, "★ %.1f · 팁 %d" % [stars, int(res["tip"])])
		var thanks := "잘 먹겠습니다! 최고예요!" if stars >= 4.5 else ("맛있어요, 또 올게요!" if stars >= 3.5 else "음... 다음엔 더 맛있게 부탁해요.")
		_hud.append_chat(str(o["customer"]), thanks, "#b8f2e6")
		if _npc_mgr:
			_npc_mgr.react_by_name(str(o["customer"]), "yum" if stars >= 3.5 else "wave", thanks)
		if int(o["id"]) == _focus_order_id:
			_focus_order_id = -1
	else:
		_hud.pop_coins(coins, "진열대 판매")
		_hud.append_chat("가게", "%s 진열대 판매 완료" % _last_report["ramen_name"], "#ffe08a")
	_last_report = {}
	_pot.reset_pot()
	_mode = Mode.COOKING
	_refresh_order_focus()

# ─────────────────────────── 성능 측정 ───────────────────────────

func _perf_text() -> String:
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var vram := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	return "FPS %d · 드로우콜 %d\n폴리곤 %.1fk · 오브젝트 %d · VRAM %.0fMB" % [Engine.get_frames_per_second(), dc, prims / 1000.0, objs, vram]

## 명령줄 `-- --perf-probe` 로 실행하면 두 지점에서 렌더 통계를 출력하고 종료한다
func _run_perf_probe() -> void:
	var spots := [
		{"name": "spawn_cafe", "pos": Vector3(0.0, 0.0, -2.5), "yaw": 0.0},
		{"name": "plaza_south", "pos": Vector3(0.0, 0.0, 14.0), "yaw": PI},
		{"name": "outlet_west", "pos": Vector3(-24.0, 0.0, 0.0), "yaw": PI * 0.5},
		{"name": "lake_park", "pos": Vector3(0.0, 0.0, 30.0), "yaw": 0.0},
	]
	var shot_dir := ""
	if "--no-npc" in OS.get_cmdline_user_args():
		_npc_mgr.process_mode = Node.PROCESS_MODE_DISABLED
		_npc_mgr.visible = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			shot_dir = a.substr(11)
		elif a.begins_with("--time="):
			_world.set_time_mode(int(a.substr(7)))
	await get_tree().create_timer(5.0).timeout
	for s in spots:
		_player.global_position = s["pos"]
		_cam_yaw = s["yaw"]
		var worst := 0.0
		var hitches := 0
		var tt := Time.get_ticks_usec()
		var settle_end := Time.get_ticks_msec() + 2500
		while Time.get_ticks_msec() < settle_end:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ms := float(now - tt) / 1000.0
			tt = now
			worst = maxf(worst, ms)
			if ms > 16.0:
				hitches += 1
		print("HITCH %s worst_frame_ms=%.1f frames_over_16ms=%d" % [s["name"], worst, hitches])
		var dc_sum := 0
		var pr_sum := 0
		var ob_sum := 0
		var frames := 0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2000:
			await get_tree().process_frame
			dc_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			pr_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			ob_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
			frames += 1
		var secs := float(Time.get_ticks_msec() - t0) / 1000.0
		print("PERF %s fps=%.1f draw_calls=%d primitives=%d objects=%d script_ms=%.2f physics_ms=%.2f" % [s["name"], frames / secs, dc_sum / frames, pr_sum / frames, ob_sum / frames, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		if shot_dir != "":
			get_viewport().get_texture().get_image().save_png(shot_dir.path_join("%s.png" % s["name"]))
	print("PERF vram_mb=%.1f static_mem_mb=%.1f" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, OS.get_static_memory_usage() / 1048576.0])
	if "--perf-dump" in OS.get_cmdline_user_args():
		_dump_mesh_stats()
	get_tree().quit()

func _dump_mesh_stats() -> void:
	var counts := {}
	var surf := {}
	var stack: Array[Node] = [self]
	var total := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			var owner_path := str(mi.get_parent().name) if mi.get_parent() else ""
			var key := "%s|%s" % [mi.mesh.get_class(), mi.mesh.resource_path.get_file() if mi.mesh.resource_path != "" else owner_path.left(24)]
			counts[key] = int(counts.get(key, 0)) + 1
			surf[key] = int(surf.get(key, 0)) + mi.mesh.get_surface_count()
			total += 1
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(surf[a]) > int(surf[b]))
	print("MESH total_instances=%d unique_keys=%d" % [total, keys.size()])
	for i in range(mini(30, keys.size())):
		print("MESH %4d inst %4d surf  %s" % [counts[keys[i]], surf[keys[i]], keys[i]])

func _on_take_ramen_to_world() -> void:
	_last_report = {}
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

## 시작 직후 마을 곳곳을 한 번씩 비춰 셰이더 컴파일·텍스처 업로드를 로딩 화면 뒤에서 끝낸다.
## (처음 가 보는 구역에 들어설 때 화면이 뚝 멈추는 현상을 막는다. 웹에서는 셰이더 컴파일이 특히 느리다.)
func _prewarm_world() -> void:
	if "--no-prewarm" in OS.get_cmdline_user_args():
		return
	_prewarming = true
	_player.can_move = false
	var cover_layer := CanvasLayer.new()
	cover_layer.layer = 100
	add_child(cover_layer)
	var cover := ColorRect.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.color = Color(0.10, 0.09, 0.12, 1.0)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover_layer.add_child(cover)
	var msg := Label.new()
	msg.text = "보글보글 라면마을을 준비하는 중…"
	msg.set_anchors_preset(Control.PRESET_FULL_RECT)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.add_theme_font_override("font", load("res://assets/fonts/NotoSansKR.ttf"))
	msg.add_theme_font_size_override("font_size", 22)
	msg.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	cover.add_child(msg)
	await get_tree().process_frame
	await get_tree().process_frame

	var views := [
		[Vector3(0.0, 0.0, -2.5), 0.0], [Vector3(0.0, 0.0, -2.5), PI],
		[Vector3(0.0, 0.0, 14.0), PI], [Vector3(0.0, 0.0, 14.0), 0.0],
		[Vector3(-24.0, 0.0, 0.0), PI * 0.5], [Vector3(-24.0, 0.0, 0.0), -PI * 0.5],
		[Vector3(-27.0, 0.0, 5.0), 0.0],
		[Vector3(24.0, 0.0, 5.0), PI * 0.5], [Vector3(24.0, 0.0, 5.0), -PI * 0.5],
		[Vector3(0.0, 0.0, 30.0), 0.0], [Vector3(0.0, 0.0, 30.0), PI],
		[Vector3(0.0, 0.0, 38.0), 0.0],
	]
	for v in views:
		_player.global_position = v[0]
		_cam_yaw = v[1]
		_snap_world_camera()
		for i in 3:
			await get_tree().process_frame

	# 밤 모드(글로우)·화질 후처리 셰이더도 한 번씩 컴파일해 둔다
	var prev_time := _world.get_time_mode()
	_world.set_time_mode(2)
	for i in 2:
		await get_tree().process_frame
	_world.set_time_mode(prev_time)
	_quality.prewarm()
	for i in 2:
		await get_tree().process_frame

	_player.global_position = Vector3(0.0, 0.0, -2.5)
	_cam_yaw = 0.0
	_snap_world_camera()
	await get_tree().process_frame
	_player.can_move = true
	_prewarming = false
	cover_layer.queue_free()

func _snap_world_camera() -> void:
	var focus := _player.global_position + Vector3(0.0, 1.32, 0.0)
	var offset := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch) * _cam_dist,
		sin(_cam_pitch) * _cam_dist,
		cos(_cam_yaw) * cos(_cam_pitch) * _cam_dist
	)
	_cam.position = focus + offset
	_cam.look_at(focus, Vector3.UP)

func _cycle_quality() -> void:
	var lbl := _quality.cycle()
	_hud.set_quality_label(lbl)
	_hud.show_toast("화질: %s" % lbl, Color(0.75, 0.9, 1.0))
	_sfx.play_click()

## 시작 후 몇 초간 평균 프레임을 재서 낮으면 도트 모드를 안내한다 (자동 전환은 하지 않는다)
func _watch_fps(delta: float) -> void:
	if _fps_watch_done or _quality.mode == QualityMode.MODE_PIXEL:
		return
	_fps_watch_t += delta
	if _fps_watch_t < 4.0:
		return  # 로딩 직후 구간은 건너뜀
	_fps_watch_frames += 1
	if _fps_watch_t >= 10.0:
		_fps_watch_done = true
		var avg := float(_fps_watch_frames) / (_fps_watch_t - 4.0)
		if avg < 40.0:
			_hud.show_toast("화면이 끊기나요? 상단 '화질' 버튼(P 키)으로 도트 모드를 켜면 훨씬 가벼워집니다.", Color(1.0, 0.85, 0.5))

func _process(delta: float) -> void:
	if _prewarming:
		return
	_watch_fps(delta)
	if _hud.is_perf_visible():
		_perf_accum += delta
		if _perf_accum >= 0.5:
			_perf_accum = 0.0
			_hud.set_perf_text(_perf_text())
	if _mode == Mode.WORLD:
		_player.update_movement(delta, _cam_yaw, _first_person)
		_sfx.update_zone_by_position(_player.global_position, delta)
		_sfx.update_footsteps(0.0 if _player.is_sitting else _player.current_speed, delta)
		_update_nearby_interact()
		_update_world_camera(delta)
		_hud.update_nameplates(_cam, _player, _npc_mgr)
	elif _mode == Mode.COOKING:
		_hud.update_nameplates(_cam, _player, _npc_mgr)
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
