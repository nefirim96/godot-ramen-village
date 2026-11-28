class_name QualityMode
extends Node

## 화질 모드: 일반 / 도트
## - 도트: 3D 를 낮은 해상도(세로 약 270px)로 그린 뒤 블록 단위로 끊어 색 수를 줄여 보여 준다.
##   GPU 가 채워야 할 픽셀이 약 1/8 이라 내장 그래픽·웹에서 끊김이 크게 줄고, 화면은 레트로 도트 느낌이 된다.
## - HUD(CanvasLayer 1)는 영향을 받지 않도록 후처리 레이어를 그보다 아래(0)에 둔다.

signal mode_changed(mode: int, label: String)

const MODE_NORMAL := 0
const MODE_PIXEL := 1
const LABELS := ["일반", "도트"]
const NORMAL_SCALE := 0.75
const PIXEL_TARGET_HEIGHT := 270.0
const SAVE_PATH := "user://settings.cfg"

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 grid = vec2(480.0, 270.0);
uniform float levels = 20.0;
uniform float saturation = 1.12;

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[idx] / 16.0 - 0.5;
}

void fragment() {
	vec2 uv = FRAGCOORD.xy * SCREEN_PIXEL_SIZE;
	vec2 cell = floor(uv * grid);
	vec3 c = texture(screen_tex, (cell + 0.5) / grid).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c += bayer4(cell) / levels * 0.35;
	c = floor(c * levels + 0.5) / levels;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
"""

var mode: int = MODE_NORMAL
var _layer: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial

func _ready() -> void:
	_build_post_layer()
	get_viewport().size_changed.connect(_apply)
	mode = _load_mode()
	# 측정용 명령줄 인자 (저장하지 않음): -- --quality=pixel
	for a in OS.get_cmdline_user_args():
		if a == "--quality=pixel":
			mode = MODE_PIXEL
		elif a == "--quality=normal":
			mode = MODE_NORMAL
	_apply()

func cycle() -> String:
	set_mode((mode + 1) % LABELS.size())
	return LABELS[mode]

func set_mode(m: int) -> void:
	mode = clampi(m, 0, LABELS.size() - 1)
	_apply()
	_save_mode()
	mode_changed.emit(mode, LABELS[mode])

func label() -> String:
	return LABELS[mode]

## 도트 후처리 셰이더를 미리 한 번 그려 컴파일해 둔다 (일반 모드에서 켜도 멈칫하지 않게)
func prewarm() -> void:
	if mode == MODE_NORMAL:
		_rect.visible = true
		get_tree().create_timer(0.05).timeout.connect(func(): _rect.visible = (mode == MODE_PIXEL))

func _build_post_layer() -> void:
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_layer.add_child(_rect)

func _apply() -> void:
	var vp := get_viewport()
	if mode == MODE_PIXEL:
		var win := Vector2(get_window().size)
		var s := clampf(PIXEL_TARGET_HEIGHT / maxf(win.y, 1.0), 0.15, 1.0)
		vp.scaling_3d_scale = s
		_mat.set_shader_parameter("grid", Vector2(floorf(win.x * s), floorf(win.y * s)))
		_rect.visible = true
	else:
		vp.scaling_3d_scale = NORMAL_SCALE
		_rect.visible = false

func _load_mode() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		return clampi(int(cfg.get_value("quality", "mode", MODE_NORMAL)), 0, LABELS.size() - 1)
	return MODE_NORMAL

func _save_mode() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("quality", "mode", mode)
	cfg.save(SAVE_PATH)
