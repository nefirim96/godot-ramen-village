class_name NpcManager
extends Node3D

## 살아있는 라면마을 주민·손님 AI 시스템 (4대 구역 12명 자율 동선 · 시식 · 착석 식사 · 상호작용 대화)

var _world: VillageWorld
var _player: PlayerAvatar
var _sfx: SoundFX
var _hud: RamenHUD

var _agents: Array[Dictionary] = []
var _reserved_seats: Dictionary = {} # seat_idx -> agent_id

const RAMEN_SAMPLES := [
	{"name": "불끈 신라면", "col": Color(0.82, 0.16, 0.08)},
	{"name": "진한 돈코츠라멘", "col": Color(0.88, 0.76, 0.54)},
	{"name": "얼큰 해물짬뽕라면", "col": Color(0.78, 0.14, 0.06)},
	{"name": "황금 치즈라면", "col": Color(0.92, 0.64, 0.14)},
]

const NPC_ROSTER := [
	{"name": "단골 민준", "role": "cafe", "avatar": 0, "tint": Color(0.35, 0.65, 0.95), "spawn": Vector3(-0.6, 0, -7.5),
	 "lines": ["한강라면 기계로 끓이니까 면발이 진짜 쫄깃해요!", "계란 반숙 타이밍 맞추는 재미가 쏠쏠하네~", "오늘 국물 컨디션 최고다!"]},
	{"name": "미식가 서연", "role": "cafe", "avatar": 1, "tint": Color(0.95, 0.55, 0.68), "spawn": Vector3(0.4, 0, 2.5),
	 "lines": ["셀프 토핑바에서 파랑 숙주 듬뿍 넣는 게 비법이에요!", "노을 보면서 야외 테이블에서 먹으면 꿀맛~", "12종 라면 도장깨기 중이에요!"]},

	{"name": "쇼핑왕 하은", "role": "outlet", "avatar": 1, "tint": Color(0.85, 0.52, 0.95), "spawn": Vector3(-27.2, 0, 4.0),
	 "lines": ["우와 A-1 연남동 차슈라멘 비주얼 진짜 미쳤다!", "아울렛 매장마다 시식 쟁반을 주니까 너무 좋아요!", "2층 B동에도 새 가게들 빨리 들어왔으면~"]},
	{"name": "푸드블로거 도윤", "role": "outlet", "avatar": 0, "tint": Color(0.95, 0.62, 0.35), "spawn": Vector3(-32.8, 0, -6.0),
	 "lines": ["홍대 로스터리 카페 라떼아트 사진 찍기 딱 좋네요!", "신당동 즉석떡볶이에 삶은 계란 조합은 못 참지~", "황금 붕어빵 겉바속촉 비주얼 대박!"]},

	{"name": "산책객 예린", "role": "park", "avatar": 1, "tint": Color(0.98, 0.68, 0.76), "spawn": Vector3(0.0, 0, 24.5),
	 "lines": ["벚꽃 산책로 걸으면서 호수 보니까 진짜 힐링된다~", "중앙 섬에 있는 대관람차랑 회전목마 너무 예뻐요!", "잔잔한 공원 음악 소리 들으니까 마음이 편해져요."]},
	{"name": "사진작가 현우", "role": "park", "avatar": 0, "tint": Color(0.62, 0.78, 0.52), "spawn": Vector3(-4.5, 0, 36.0),
	 "lines": ["석촌호수 느낌 제대로네! 야경 사진 명소예요.", "나무 다리 위에서 바라보는 호수 뷰가 최고입니다!", "산책하다 출출하면 바로 라면뷔페로 뛰어가야죠~"]},

	{"name": "겜돌이 태민", "role": "arcade", "avatar": 0, "tint": Color(0.96, 0.38, 0.58), "spawn": Vector3(24.5, 0, 2.5),
	 "lines": ["네온 오락실 브금부터 텐션 확 올라가네!", "만두 게임이랑 줄다리기 신기록 깨러 왔습니다!", "오락기 앞에서 E키 누르면 바로 게임 실행된대요!"]},
	{"name": "랭커 소율", "role": "arcade", "avatar": 1, "tint": Color(0.35, 0.92, 0.95), "spawn": Vector3(29.0, 0, 7.5),
	 "lines": ["아케이드 허브 미니게임 7종 다 꿀잼이에요!", "라면 내기 한 판 어때요? 오늘 1등은 내 거!", "오락실 네온 조명 분위기 진짜 힙하다~"]},
]

func setup(world: VillageWorld, player: PlayerAvatar, sfx: SoundFX, hud: RamenHUD) -> void:
	_world = world
	_player = player
	_sfx = sfx
	_hud = hud
	_spawn_all_npcs()

func _spawn_all_npcs() -> void:
	for i in range(NPC_ROSTER.size()):
		var cfg: Dictionary = NPC_ROSTER[i]
		var npc := PlayerAvatar.new()
		npc.is_npc = true
		npc.bind_world(_world)
		add_child(npc)
		npc.global_position = cfg["spawn"]
		npc.rotation.y = randf_range(-PI, PI)
		npc.configure_as_npc(int(cfg["avatar"]), str(cfg["name"]), cfg["tint"])

		var ag := {
			"id": i,
			"npc": npc,
			"role": str(cfg["role"]),
			"name": str(cfg["name"]),
			"lines": cfg["lines"],
			"state": "idle",
			"timer": randf_range(0.6, 3.2),
			"seat_idx": -1,
			"greet_cd": randf_range(4.0, 12.0),
			"stuck_t": 0.0,
			"last_pos": cfg["spawn"],
			"lod_accum": 0.0,
			"waypoints": [],
			"park_ring_idx": 0,
		}
		npc.eat_finished.connect(_on_npc_eat_finished.bind(i))
		_agents.append(ag)

func get_agents() -> Array[Dictionary]:
	return _agents

func is_seat_occupied_by_npc(seat_pos: Vector3) -> bool:
	for idx in _reserved_seats.keys():
		if idx >= 0 and idx < _world.dining_seats.size():
			if _world.dining_seats[idx]["seat_pos"].distance_to(seat_pos) < 0.35:
				return true
	return false

func find_nearby_npc(pos: Vector3, max_dist: float = 2.35) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for ag in _agents:
		var npc: PlayerAvatar = ag["npc"]
		var d := pos.distance_to(npc.global_position)
		if d < best_d:
			best_d = d
			best = ag
	return best

## 주문/서빙 연출: 같은 이름의 주민이 있으면 말풍선과 이모트로 반응
func react_by_name(npc_name: String, emote_id: String, line: String) -> bool:
	for ag in _agents:
		if str(ag["name"]) != npc_name:
			continue
		var npc: PlayerAvatar = ag["npc"]
		if npc.is_sitting:
			npc.show_bubble(line, 4.0)
		else:
			npc.trigger_npc_emote(emote_id, line, 4.0)
		return true
	return false

func interact_with_npc(ag: Dictionary) -> void:
	if ag.is_empty():
		return
	var npc: PlayerAvatar = ag["npc"]
	var lines: Array = ag["lines"]
	var line: String = str(lines[randi() % lines.size()])
	if not npc.is_sitting:
		var dir := _player.global_position - npc.global_position
		dir.y = 0.0
		if dir.length_squared() > 0.01:
			npc.rotation.y = atan2(dir.x, dir.z)
		var emotes := ["wave", "yum", "clap"]
		npc.trigger_npc_emote(emotes[randi() % emotes.size()], line, 4.2)
	else:
		npc.show_bubble(line, 4.2)
	if _hud:
		_hud.append_chat(str(ag["name"]), line, "#b8f2e6")
	if _sfx:
		_sfx.play_click()

func _process(delta: float) -> void:
	if _world == null or _player == null:
		return
	var ppos := _player.global_position

	for ag in _agents:
		var npc: PlayerAvatar = ag["npc"]
		var dist_to_player := ppos.distance_to(npc.global_position)
		var is_vis := dist_to_player <= 24.0
		if npc.visible != is_vis:
			npc.visible = is_vis

		# 원거리 NPC 연산 최적화 (14m 밖 10Hz, 24m 밖 AI만 3Hz 업데이트)
		var step_dt := delta
		if dist_to_player > 14.0:
			var interval := 0.33 if dist_to_player > 24.0 else 0.10
			ag["lod_accum"] = float(ag["lod_accum"]) + delta
			if float(ag["lod_accum"]) < interval:
				continue
			step_dt = float(ag["lod_accum"])
			ag["lod_accum"] = 0.0

		if is_vis or npc.has_active_target():
			npc.update_movement(step_dt, 0.0, false)

		# 플레이어가 가까이 다가오면 가끔 반갑게 손 흔들기 인사
		ag["greet_cd"] = maxf(0.0, float(ag["greet_cd"]) - step_dt)
		if dist_to_player < 2.6 and float(ag["greet_cd"]) <= 0.0 and ag["state"] == "idle" and not npc.is_sitting:
			ag["greet_cd"] = randf_range(18.0, 28.0)
			var dir := ppos - npc.global_position
			if dir.length_squared() > 0.01:
				npc.rotation.y = atan2(dir.x, dir.z)
			var lines: Array = ag["lines"]
			npc.trigger_npc_emote("wave", str(lines[randi() % lines.size()]), 3.5)

		_tick_agent_ai(ag, npc, step_dt)

func _tick_agent_ai(ag: Dictionary, npc: PlayerAvatar, dt: float) -> void:
	var st: String = ag["state"]
	if st == "eating":
		return

	if st == "walking" or st == "to_seat":
		# 길 막힘 감지 (1.6초 이상 제자리면 끼임 방지 탈출 또는 다음 경유지 전환)
		var moved := npc.global_position.distance_to(ag["last_pos"])
		ag["last_pos"] = npc.global_position
		if moved < 0.08 * dt * 10.0:
			ag["stuck_t"] = float(ag["stuck_t"]) + dt
		else:
			ag["stuck_t"] = 0.0

		if float(ag["stuck_t"]) > 1.6:
			ag["stuck_t"] = 0.0
			ag["waypoints"] = []
			if st == "to_seat":
				_release_seat(ag)
			var safe_pt := _get_safe_escape_pos(str(ag["role"]), npc.global_position)
			npc.set_click_target(safe_pt)
			ag["state"] = "walking"
			return

		if not npc.has_active_target():
			var wps: Array = ag["waypoints"]
			if not wps.is_empty():
				var next_wp: Vector3 = wps.pop_front()
				npc.set_click_target(next_wp)
				return
			ag["stuck_t"] = 0.0
			if st == "to_seat":
				var sidx: int = int(ag["seat_idx"])
				if sidx >= 0 and sidx < _world.dining_seats.size():
					var seat: Dictionary = _world.dining_seats[sidx]
					if _player.is_sitting and _player.global_position.distance_to(seat["seat_pos"]) < 0.6:
						_release_seat(ag)
						ag["state"] = "idle"
						ag["timer"] = 1.2
						return
					npc.sit_and_eat(seat["seat_pos"], seat["look_pos"])
					if npc.is_eating:
						ag["state"] = "eating"
					else:
						ag["state"] = "sitting_rest"
						ag["timer"] = randf_range(5.0, 9.0)
				else:
					ag["state"] = "idle"
					ag["timer"] = 1.5
			else:
				ag["state"] = "idle"
				ag["timer"] = randf_range(2.0, 4.5)
				_on_arrive_spot(ag, npc)
		return

	ag["timer"] = float(ag["timer"]) - dt
	if float(ag["timer"]) > 0.0:
		return

	if st == "sitting_rest":
		npc.stand_up()
		_release_seat(ag)
		ag["state"] = "idle"
		ag["timer"] = randf_range(1.2, 2.5)
		return

	# idle -> 역할별 다음 행동 선택!
	_choose_next_goal(ag, npc)

func _on_arrive_spot(ag: Dictionary, npc: PlayerAvatar) -> void:
	var role: String = ag["role"]
	var lines: Array = ag["lines"]
	if randf() < 0.48:
		npc.show_bubble(str(lines[randi() % lines.size()]), 3.6)
	if role == "arcade" and randf() < 0.55:
		npc.trigger_npc_emote("clap" if randf() < 0.6 else "dance", "", 2.6)
	elif role == "cafe" and not npc.holding_ramen and npc.global_position.distance_to(VillageWorld.COOK_INTERACT_POS) < 3.6:
		var pick: Dictionary = RAMEN_SAMPLES[randi() % RAMEN_SAMPLES.size()]
		npc.hold_ramen(str(pick["name"]), pick["col"])
	elif role == "outlet" and not npc.holding_ramen and _world.zones and not _world.zones.outlet_booths.is_empty():
		for b in _world.zones.outlet_booths:
			if npc.global_position.distance_to(b["pos"]) < 3.4 and b.get("is_food", false):
				npc.hold_outlet_menu(str(b["menu"]), str(b.get("glb", "")), bool(b.get("is_drink", false)), b.get("col", Color.ORANGE))
				break

func _get_safe_escape_pos(role: String, cur: Vector3) -> Vector3:
	match role:
		"outlet":
			var lane_x := -27.2 if cur.x >= -30.0 else -32.8
			return Vector3(lane_x, 0.0, clampf(cur.z, -16.0, 6.0))
		"park":
			if cur.z > 33.5:
				return Vector3(0.0, 0.0, 34.5)
			return Vector3(0.0, 0.0, 22.8)
		"arcade":
			return Vector3(26.5, 0.0, 5.0)
	return Vector3(0.0, 0.0, 2.5)

func _seat_approach_pos(seat: Dictionary) -> Vector3:
	var sp: Vector3 = seat["seat_pos"]
	var ctr: Vector3 = seat.get("center", sp)
	var out_dir := sp - ctr
	out_dir.y = 0.0
	if out_dir.length_squared() < 0.01:
		out_dir = Vector3(0.0, 0.0, 1.0)
	else:
		out_dir = out_dir.normalized()
	return sp + out_dir * 0.62

func _choose_next_goal(ag: Dictionary, npc: PlayerAvatar) -> void:
	var role: String = ag["role"]
	ag["waypoints"] = []

	# 음식을 들고 있으면 빈 좌석의 테이블 바깥쪽 접근점으로 이동 후 착석!
	if npc.holding_ramen:
		var sidx := _claim_nearest_free_seat(npc.global_position, int(ag["id"]), 26.0)
		if sidx != -1:
			ag["seat_idx"] = sidx
			ag["state"] = "to_seat"
			var app := _seat_approach_pos(_world.dining_seats[sidx])
			if role == "outlet":
				var lane_x := -27.2 if app.x >= -30.0 else -32.8
				ag["waypoints"] = [app]
				npc.set_click_target(Vector3(lane_x, 0.0, app.z))
			else:
				npc.set_click_target(app)
			return

	match role:
		"cafe":
			var pts := [
				VillageWorld.SHELF_INTERACT_POS + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-1.5, 1.5)),
				VillageWorld.TOPPING_INTERACT_POS + Vector3(randf_range(-2.0, 2.0), 0, randf_range(0.6, 1.6)),
				VillageWorld.COOK_INTERACT_POS + Vector3(randf_range(-0.8, 0.4), 0, randf_range(-1.5, 1.5)),
				Vector3(randf_range(-4.5, 4.5), 0, randf_range(2.2, 8.5)),
			]
			npc.set_click_target(pts[randi() % pts.size()])
			ag["state"] = "walking"
		"outlet":
			# 중앙 푸드코트 테이블(x=-30)을 피해 좌/우 보행 레인(-27.2 / -32.8)으로 안전 경유!
			if _world.zones and not _world.zones.outlet_booths.is_empty() and randf() < 0.72:
				var b: Dictionary = _world.zones.outlet_booths[randi() % _world.zones.outlet_booths.size()]
				var dest: Vector3 = b["pos"] + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
				var lane_x := -27.2 if dest.x >= -30.0 else -32.8
				ag["waypoints"] = [dest]
				npc.set_click_target(Vector3(lane_x, 0.0, clampf(dest.z, -24.0, 6.5)))
			else:
				var lane_x := -27.2 if randf() < 0.5 else -32.8
				npc.set_click_target(Vector3(lane_x, 0.0, randf_range(-14.0, 6.5)))
			ag["state"] = "walking"
		"park":
			# 공원 원형 산책로(r=24.4) 또는 북쪽 다리를 경유해 중앙 섬으로 안전하게 이동!
			var cur := npc.global_position
			var on_island := cur.z > 33.0 and absf(cur.x) < 12.0
			if randf() < 0.35 and not on_island:
				# 중앙 섬 방문 (북쪽 다리 입구 -> 다리 북단 -> 섬 광장)
				var island_spot := Vector3(randf_range(-3.2, 3.2), 0.0, randf_range(38.5, 45.0))
				ag["waypoints"] = [Vector3(0.0, 0.0, 34.2), island_spot]
				npc.set_click_target(Vector3(0.0, 0.0, 22.8))
			elif on_island:
				# 섬에서 다리를 건너 공원 산책로로 복귀
				ag["waypoints"] = [Vector3(0.0, 0.0, 22.8)]
				npc.set_click_target(Vector3(0.0, 0.0, 34.2))
			else:
				# 호수 둘레 원형 산책로 인접 웨이포인트 순회
				var lake_c := Vector3(0.0, 0.0, 44.0)
				var step: int = 1 if randf() < 0.7 else -1
				var r_idx: int = (int(ag["park_ring_idx"]) + step + 8) % 8
				ag["park_ring_idx"] = r_idx
				# 북쪽 반원(입구~동/서 산책로) 위주로 쾌적하게 산책
				var angles := [PI, PI - 0.55, PI - 1.1, PI - 1.55, PI + 0.55, PI + 1.1, PI + 1.55, PI]
				var ang: float = angles[r_idx]
				var pt := lake_c + Vector3(sin(ang) * 24.4, 0.0, cos(ang) * 24.4)
				npc.set_click_target(pt)
			ag["state"] = "walking"
		"arcade":
			if _world.zones and not _world.zones.arcade_machines.is_empty():
				var m: Dictionary = _world.zones.arcade_machines[randi() % _world.zones.arcade_machines.size()]
				npc.set_click_target(m["pos"] + Vector3(randf_range(-0.7, 0.7), 0, randf_range(-0.7, 0.7)))
			else:
				npc.set_click_target(Vector3(26.5 + randf_range(-2.5, 2.5), 0, 5.0 + randf_range(-3.5, 3.5)))
			ag["state"] = "walking"

func _claim_nearest_free_seat(from_pos: Vector3, agent_id: int, max_range: float) -> int:
	var candidates: Array[int] = []
	for i in range(_world.dining_seats.size()):
		if _reserved_seats.has(i):
			continue
		var sp: Vector3 = _world.dining_seats[i]["seat_pos"]
		if from_pos.distance_to(sp) > max_range:
			continue
		if _player.global_position.distance_to(sp) < 1.2:
			continue
		candidates.append(i)
	if candidates.is_empty():
		return -1
	var chosen := candidates[randi() % candidates.size()]
	_reserved_seats[chosen] = agent_id
	return chosen

func _release_seat(ag: Dictionary) -> void:
	var sidx: int = int(ag["seat_idx"])
	if sidx != -1 and _reserved_seats.get(sidx, -1) == int(ag["id"]):
		_reserved_seats.erase(sidx)
	ag["seat_idx"] = -1

func _on_npc_eat_finished(_rname: String, agent_id: int) -> void:
	if agent_id < 0 or agent_id >= _agents.size():
		return
	var ag := _agents[agent_id]
	var npc: PlayerAvatar = ag["npc"]
	npc.stand_up()
	_release_seat(ag)
	npc.trigger_npc_emote("yum", "크으~ 잘 먹었습니다!", 2.8)
	ag["state"] = "idle"
	ag["timer"] = randf_range(2.5, 4.0)
