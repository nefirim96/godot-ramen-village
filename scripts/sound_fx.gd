class_name SoundFX
extends Node

## 상용급 구역별 BGM 크로스페이드 디렉터 + 리얼 폴리(Foley) 효과음 + 브라우저 오디오 잠금 해제 & 볼륨 저장

signal zone_bgm_changed(zone_title: String)

const SETTINGS_PATH := "user://audio_settings.json"

const ZONE_INFO := {
	"cafe": {"title": "♪ 라면뷔페 Lo-Fi", "path": "res://assets/audio/bgm_cafe_lofi.wav", "base_db": -9.5},
	"outlet": {"title": "♪ 아울렛 Bossa Jazz", "path": "res://assets/audio/bgm_outlet_jazz.wav", "base_db": -9.5},
	"park": {"title": "♪ 호수공원 Healing", "path": "res://assets/audio/bgm_park_healing.wav", "base_db": -8.5},
	"arcade": {"title": "♪ 오락실 Retro", "path": "res://assets/audio/bgm_arcade_retro.wav", "base_db": -10.5},
}

var bgm_volume: float = 0.75
var sfx_volume: float = 0.85
var muted: bool = false

var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _using_a: bool = true
var _fade_t: float = 1.0
var _current_zone: String = ""
var _was_indoors: bool = false
var _audio_unlocked: bool = false

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _player_boil: AudioStreamPlayer
var _boil_intensity: float = 0.0
var _step_accum: float = 0.0

var _streams_bgm: Dictionary = {}
var _wav_water: AudioStream
var _wav_click: AudioStream
var _wav_plop: AudioStream
var _wav_complete: AudioStream
var _wav_boil_loop: AudioStream
var _wav_slurp: AudioStream
var _wav_step: AudioStream
var _wav_chime: AudioStream

func _ready() -> void:
	_load_settings()

	_bgm_a = AudioStreamPlayer.new()
	_bgm_b = AudioStreamPlayer.new()
	add_child(_bgm_a)
	add_child(_bgm_b)

	for i in range(5):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

	_player_boil = AudioStreamPlayer.new()
	add_child(_player_boil)

	for zid in ZONE_INFO.keys():
		var st := _try_load_loop(ZONE_INFO[zid]["path"])
		if st:
			_streams_bgm[zid] = st

	_wav_water = _try_load("res://assets/audio/sfx_water_pour.wav")
	_wav_click = _try_load("res://assets/audio/sfx_ui_click.wav")
	_wav_plop = _try_load("res://assets/audio/sfx_topping_plop.wav")
	_wav_complete = _try_load("res://assets/audio/sfx_complete_fanfare.wav")
	_wav_boil_loop = _try_load_loop("res://assets/audio/sfx_boil_loop.wav")
	_wav_slurp = _try_load("res://assets/audio/sfx_slurp.wav")
	_wav_step = _try_load("res://assets/audio/sfx_footstep.wav")
	_wav_chime = _try_load("res://assets/audio/sfx_door_chime.wav")

	if _wav_boil_loop:
		_player_boil.stream = _wav_boil_loop

	_switch_zone("cafe", true)

func _input(event: InputEvent) -> void:
	# 웹 브라우저 Autoplay 정책 대응: 첫 클릭/터치/키 입력 시 즉시 BGM 재생 보장
	if not _audio_unlocked:
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			_audio_unlocked = true
			var active := _bgm_a if _using_a else _bgm_b
			if active.stream and not active.playing and not muted:
				active.play()

func _try_load(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null

func _try_load_loop(path: String) -> AudioStream:
	var st := _try_load(path)
	if st is AudioStreamWAV:
		var w := st as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		if w.loop_end <= 0 and w.data.size() > 0:
			# QOA/PCM 무관하게 전체 길이 루프 보장
			w.loop_begin = 0
	return st

func _lin_to_db(v: float, base_db: float = 0.0) -> float:
	if muted or v <= 0.01:
		return -80.0
	return linear_to_db(clampf(v, 0.01, 1.5)) + base_db

func _process(delta: float) -> void:
	if _fade_t < 1.0:
		_fade_t = minf(1.0, _fade_t + delta / 1.6)
	_apply_bgm_volumes()

	# 루프 안전장치 (QOA 포맷 등에서 트랙 종료 시 무음 없이 즉시 재시작)
	if not muted and bgm_volume > 0.01:
		var active := _bgm_a if _using_a else _bgm_b
		if active.stream and not active.playing and _audio_unlocked:
			active.play()

func _apply_bgm_volumes() -> void:
	var active := _bgm_a if _using_a else _bgm_b
	var inactive := _bgm_b if _using_a else _bgm_a
	var z_base: float = ZONE_INFO.get(_current_zone, {"base_db": -9.5})["base_db"]
	active.volume_db = _lin_to_db(bgm_volume * _fade_t, z_base)
	inactive.volume_db = _lin_to_db(bgm_volume * (1.0 - _fade_t), z_base)
	if _fade_t >= 1.0 and inactive.playing:
		inactive.stop()

func update_zone_by_position(pos: Vector3, _delta: float) -> void:
	var next_zone := "cafe"
	if pos.x < -15.5:
		next_zone = "outlet"
	elif pos.x > 17.2 and pos.z > -6.5 and pos.z < 16.5:
		next_zone = "arcade"
	elif pos.z > 18.2:
		next_zone = "park"

	# 실내 진입 도어 차임벨 연출
	var in_cafe := (absf(pos.x) < 12.6 and pos.z < -0.5 and pos.z > -16.5)
	var in_outlet := (pos.x < -19.0 and pos.z < 10.2)
	var in_arcade := (pos.x > 18.2 and pos.z > -6.0 and pos.z < 16.0)
	var now_indoors := in_cafe or in_outlet or in_arcade
	if now_indoors and not _was_indoors:
		play_door_chime()
	_was_indoors = now_indoors

	if next_zone != _current_zone:
		_switch_zone(next_zone, false)

func _switch_zone(zid: String, instant: bool) -> void:
	_current_zone = zid
	var st: AudioStream = _streams_bgm.get(zid, null)
	if instant:
		_using_a = true
		_fade_t = 1.0
		_bgm_a.stream = st
		_apply_bgm_volumes()
		if st and not muted:
			_bgm_a.play()
	else:
		_using_a = not _using_a
		_fade_t = 0.0
		var next_p := _bgm_a if _using_a else _bgm_b
		next_p.stream = st
		_apply_bgm_volumes()
		if st and not muted:
			next_p.play()
	if ZONE_INFO.has(zid):
		zone_bgm_changed.emit(ZONE_INFO[zid]["title"])

func get_current_zone_title() -> String:
	return ZONE_INFO.get(_current_zone, {"title": "♪ 라면뷔페 Lo-Fi"})["title"]

func update_footsteps(move_speed: float, delta: float) -> void:
	if move_speed < 0.6:
		_step_accum = 0.0
		return
	var step_dist := 1.45 if move_speed < 3.4 else 1.95
	_step_accum += move_speed * delta
	if _step_accum >= step_dist:
		_step_accum = fmod(_step_accum, step_dist)
		_play_one_shot(_wav_step, -15.5, randf_range(0.90, 1.14))

func set_boil_intensity(value: float) -> void:
	_boil_intensity = clampf(value, 0.0, 1.0)
	if _boil_intensity > 0.08 and not muted and sfx_volume > 0.01:
		var base := lerpf(-24.0, -9.5, _boil_intensity)
		_player_boil.volume_db = _lin_to_db(sfx_volume, base)
		_player_boil.pitch_scale = lerpf(0.88, 1.15, _boil_intensity)
		if _player_boil.stream and not _player_boil.playing:
			_player_boil.play()
	else:
		if _player_boil.playing:
			_player_boil.stop()

func _play_one_shot(st: AudioStream, base_db: float = -6.0, pitch: float = 1.0) -> void:
	if st == null or muted or sfx_volume <= 0.01:
		return
	var p := _sfx_pool[_sfx_idx % _sfx_pool.size()]
	_sfx_idx += 1
	p.stream = st
	p.volume_db = _lin_to_db(sfx_volume, base_db)
	p.pitch_scale = pitch
	p.play()

func play_water() -> void:
	_play_one_shot(_wav_water, -5.5, randf_range(0.96, 1.05))

func play_click() -> void:
	_play_one_shot(_wav_click, -8.0, randf_range(0.96, 1.06))

func play_plop() -> void:
	_play_one_shot(_wav_plop, -5.0, randf_range(0.92, 1.10))

func play_complete() -> void:
	_play_one_shot(_wav_complete, -4.5, 1.0)

func play_slurp() -> void:
	_play_one_shot(_wav_slurp, -5.5, randf_range(0.95, 1.08))

func play_door_chime() -> void:
	_play_one_shot(_wav_chime, -9.0, 1.0)

## 주문 도착 벨 (도어 차임을 높은 음으로 재사용)
func play_order_bell() -> void:
	_play_one_shot(_wav_chime, -7.5, 1.35)

## 코인 획득 (클릭음 2연타를 높은 음으로 재사용)
func play_coin() -> void:
	_play_one_shot(_wav_click, -5.0, 1.75)
	get_tree().create_timer(0.08).timeout.connect(func(): _play_one_shot(_wav_click, -5.0, 2.2))

func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	_apply_bgm_volumes()
	_save_settings()

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	set_boil_intensity(_boil_intensity)
	_save_settings()

func set_muted(m: bool) -> void:
	muted = m
	_apply_bgm_volumes()
	set_boil_intensity(_boil_intensity)
	if not muted:
		var active := _bgm_a if _using_a else _bgm_b
		if active.stream and not active.playing:
			active.play()
	_save_settings()

func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"bgm": bgm_volume,
			"sfx": sfx_volume,
			"muted": muted,
		}))

func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if not f:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		bgm_volume = clampf(float(parsed.get("bgm", 0.75)), 0.0, 1.0)
		sfx_volume = clampf(float(parsed.get("sfx", 0.85)), 0.0, 1.0)
		muted = bool(parsed.get("muted", false))
