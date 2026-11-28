class_name RamenHUD
extends CanvasLayer

## 월드 모드(채팅/이모트/상호작용/꾸미기) + 조리 줌인 모드(12종 라면/8종 토핑/평가) 통합 HUD

signal ramen_selected(ramen_id: String)
signal water_mode_selected(mode_id: String)
signal pour_water_pressed()
signal heat_selected(level: int)
signal finish_pressed()
signal reset_pressed()
signal topping_pressed(topping_id: String)
signal take_ramen_to_world_pressed()
signal exit_cooking_pressed()
signal enter_cooking_pressed()
signal interact_pressed()
signal chat_submitted(text: String)
signal view_toggle_pressed()
signal avatar_cycle_pressed()
signal time_cycle_pressed()
signal quality_cycle_pressed()
signal outlet_modal_requested()
signal my_shop_saved(data: Dictionary)
signal bgm_volume_changed(val: float)
signal sfx_volume_changed(val: float)
signal audio_mute_toggled(is_muted: bool)
signal unlock_ramen_requested(ramen_id: String)
signal unlock_topping_requested(topping_id: String)
signal serve_order_pressed()
signal order_ticket_pressed(order_id: int)

const ACCENT := Color(1.0, 0.80, 0.42)
const PANEL_BG := Color(0.08, 0.09, 0.13, 0.80)

var _root_ctrl: Control
var _world_layer: Control
var _cook_layer: Control

# 상단 바 & 오디오 팝오버
var _btn_time: Button
var _btn_quality: Button
var _btn_view: Button
var _btn_avatar: Button
var _btn_cook_toggle: Button
var _btn_sound: Button
var _lbl_bgm_zone: Label
var _sound_popup: PanelContainer
var _slider_bgm: HSlider
var _slider_sfx: HSlider
var _btn_mute: Button

# 월드 모드 UI
var _interact_btn: Button
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _world_hint: Label

# 조리 모드 UI
var _lbl_status: Label
var _lbl_temp: Label
var _lbl_cook: Label
var _bar_cook: ProgressBar
var _btn_pour: Button
var _btn_finish: Button
var _heat_buttons: Array[Button] = []

# 공용 토스트 & 완성 리포트
var _toast_label: Label
var _toast_timer: float = 0.0
var _report_panel: PanelContainer
var _report_body: Label

# 아울렛 내 가게 입점 미리보기 모달
var _shop_panel: PanelContainer
var _in_shop_name: LineEdit
var _in_shop_cat: LineEdit
var _in_shop_desc: LineEdit
var _in_shop_benefit: LineEdit
var _shop_color_idx: int = 0
var _btn_shop_color: Button

# 2D 고선명 NPC 이름표 & 말풍선 오버레이
var _nameplate_layer: Control
var _nameplate_pool: Array[Dictionary] = []

# 타이쿤 루프 UI (코인·평점·주문 티켓·해금·도감)
var _lbl_stats: Label
var _ramen_buttons: Dictionary = {}
var _topping_buttons: Dictionary = {}
var _orders_flow: HFlowContainer
var _order_widgets: Dictionary = {}
var _lbl_order_focus: Label
var _report_order: Label
var _btn_serve: Button
var _codex_panel: PanelContainer
var _codex_grid: GridContainer
var _codex_summary: Label
var _coin_pop: Label
var _coin_tween: Tween
var _perf_label: Label
var _tycoon_snap: Dictionary = {}

func _ready() -> void:
	_setup_root_theme()
	_build_nameplate_overlay()
	_build_top_bar()
	_build_world_ui()
	_build_cook_ui()
	_build_orders_strip()
	_build_toast()
	_build_report_modal()
	_build_outlet_shop_modal()
	_build_sound_popup()
	_build_codex_modal()
	_build_coin_pop()
	_build_perf_label()
	set_cooking_mode(false)

func _setup_root_theme() -> void:
	var font_res: Font = load("res://assets/fonts/NotoSansKR.ttf")
	var root_theme := Theme.new()
	if font_res:
		root_theme.default_font = font_res
	root_theme.default_font_size = 14
	_apply_glass_theme(root_theme)

	_root_ctrl = Control.new()
	_root_ctrl.name = "RootUI"
	_root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.theme = root_theme
	add_child(_root_ctrl)

	_world_layer = Control.new()
	_world_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(_world_layer)

	_cook_layer = Control.new()
	_cook_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cook_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(_cook_layer)

func _panel_style(bg: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	# 글래스 느낌: 얇은 밝은 테두리 + 부드러운 그림자
	sb.border_color = Color(1.0, 1.0, 1.0, 0.09)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	return sb

func _btn_style(bg: Color, border: Color, radius: int = 9) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

## 전체 UI 공통 테마: 둥근 버튼·호버 강조·진행바·입력창
func _apply_glass_theme(t: Theme) -> void:
	t.set_stylebox("normal", "Button", _btn_style(Color(0.17, 0.18, 0.24, 0.92), Color(1, 1, 1, 0.08)))
	t.set_stylebox("hover", "Button", _btn_style(Color(0.24, 0.23, 0.29, 0.96), Color(1.0, 0.80, 0.42, 0.55)))
	t.set_stylebox("pressed", "Button", _btn_style(Color(0.38, 0.25, 0.13, 0.98), Color(1.0, 0.80, 0.42, 0.85)))
	t.set_stylebox("disabled", "Button", _btn_style(Color(0.12, 0.12, 0.15, 0.70), Color(1, 1, 1, 0.04)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.94, 0.93, 0.89))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.92, 0.70))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.95, 0.82))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.56, 0.60))
	t.set_constant("icon_max_width", "Button", 40)

	var pb_bg := _btn_style(Color(0.05, 0.06, 0.09, 0.85), Color(1, 1, 1, 0.06), 6)
	pb_bg.content_margin_top = 0
	pb_bg.content_margin_bottom = 0
	var pb_fill := _btn_style(Color(1.0, 0.62, 0.28), Color(1.0, 0.85, 0.55, 0.6), 6)
	pb_fill.content_margin_top = 0
	pb_fill.content_margin_bottom = 0
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var le := _btn_style(Color(0.05, 0.06, 0.09, 0.85), Color(1, 1, 1, 0.10), 8)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", _btn_style(Color(0.05, 0.06, 0.09, 0.9), Color(1.0, 0.80, 0.42, 0.6), 8))

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.11, 0.15, 0.82), 12))
	bar.anchor_left = 0.015
	bar.anchor_right = 0.985
	bar.anchor_top = 0.015
	bar.anchor_bottom = 0.015
	bar.offset_bottom = 48
	_root_ctrl.add_child(bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	bar.add_child(hbox)

	var title := Label.new()
	title.text = "보글보글 라면마을"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	hbox.add_child(title)

	# 현재 구역 BGM 제목은 사운드 팝오버 안에서 보여준다 (상단 바는 가게 지표 우선)
	_lbl_bgm_zone = Label.new()
	_lbl_bgm_zone.text = "♪ 라면뷔페 Lo-Fi"
	_lbl_bgm_zone.add_theme_font_size_override("font_size", 13)
	_lbl_bgm_zone.add_theme_color_override("font_color", Color(0.76, 0.92, 0.84))

	_lbl_stats = Label.new()
	_lbl_stats.text = "코인 60 · ★ - · Lv.1"
	_lbl_stats.add_theme_font_size_override("font_size", 14)
	_lbl_stats.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48))
	_lbl_stats.tooltip_text = "가게 지표 (도감에서 자세히 보기)"
	_lbl_stats.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_child(_lbl_stats)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_btn_sound = Button.new()
	_btn_sound.text = "♪ 사운드"
	_btn_sound.pressed.connect(func():
		if _sound_popup:
			_sound_popup.visible = not _sound_popup.visible
	)
	hbox.add_child(_btn_sound)

	_btn_view = Button.new()
	_btn_view.text = "시점: 3인칭 (V)"
	_btn_view.pressed.connect(func(): view_toggle_pressed.emit())
	hbox.add_child(_btn_view)

	_btn_avatar = Button.new()
	_btn_avatar.text = "캐릭터: 아바타 A"
	_btn_avatar.pressed.connect(func(): avatar_cycle_pressed.emit())
	hbox.add_child(_btn_avatar)

	_btn_time = Button.new()
	_btn_time.text = "분위기: 한강 낮"
	_btn_time.pressed.connect(func(): time_cycle_pressed.emit())
	hbox.add_child(_btn_time)

	_btn_quality = Button.new()
	_btn_quality.text = "화질: 일반"
	_btn_quality.tooltip_text = "화면이 끊기면 '도트'로 바꿔 보세요 (P)"
	_btn_quality.pressed.connect(func(): quality_cycle_pressed.emit())
	hbox.add_child(_btn_quality)

	var btn_outlet := Button.new()
	btn_outlet.text = "아울렛 입점"
	btn_outlet.pressed.connect(func(): outlet_modal_requested.emit())
	hbox.add_child(btn_outlet)

	var btn_codex := Button.new()
	btn_codex.text = "도감"
	btn_codex.tooltip_text = "레시피 도감 · 가게 성장 (Tab)"
	btn_codex.pressed.connect(toggle_codex)
	hbox.add_child(btn_codex)

	_btn_cook_toggle = Button.new()
	_btn_cook_toggle.text = "라면 끓이기"
	_btn_cook_toggle.pressed.connect(func():
		if _cook_layer.visible:
			_report_panel.visible = false
			exit_cooking_pressed.emit()
		else:
			enter_cooking_pressed.emit()
	)
	hbox.add_child(_btn_cook_toggle)

func _build_world_ui() -> void:
	# 조작 안내 (우측 상단)
	var hint_panel := PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.09, 0.13, 0.68), 10))
	hint_panel.anchor_left = 1.0
	hint_panel.anchor_right = 1.0
	hint_panel.anchor_top = 0.10
	hint_panel.offset_left = -280
	hint_panel.offset_right = -18
	hint_panel.offset_bottom = 94
	_world_layer.add_child(hint_panel)

	_world_hint = Label.new()
	_world_hint.text = "이동: WASD 또는 바닥 클릭 · 걷기: Shift\n화면 회전: 좌/우 드래그 · 줌: 휠\n시점 전환: V (1인칭/3인칭) · 상호작용: E"
	_world_hint.add_theme_font_size_override("font_size", 12)
	_world_hint.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	hint_panel.add_child(_world_hint)

	# 하단 중앙 상호작용 버튼
	_interact_btn = Button.new()
	_interact_btn.text = "[E] 라면 끓이기"
	_interact_btn.anchor_left = 0.38
	_interact_btn.anchor_right = 0.62
	_interact_btn.anchor_top = 1.0
	_interact_btn.anchor_bottom = 1.0
	_interact_btn.offset_top = -76
	_interact_btn.offset_bottom = -28
	_interact_btn.add_theme_font_size_override("font_size", 16)
	_interact_btn.visible = false
	_interact_btn.pressed.connect(func(): interact_pressed.emit())
	_world_layer.add_child(_interact_btn)

	# 좌측 하단 채팅창 + 이모트 바
	var chat_panel := PanelContainer.new()
	chat_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.09, 0.13, 0.78), 12))
	chat_panel.anchor_left = 0.015
	chat_panel.anchor_top = 1.0
	chat_panel.anchor_bottom = 1.0
	chat_panel.offset_top = -230
	chat_panel.offset_right = 360
	chat_panel.offset_bottom = -14
	_world_layer.add_child(chat_panel)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 6)
	chat_panel.add_child(cvbox)

	# 이모트 빠른 버튼 4종
	var emote_row := HBoxContainer.new()
	emote_row.add_theme_constant_override("separation", 4)
	cvbox.add_child(emote_row)
	for cmd in ["/인사", "/맛있다", "/박수", "/춤"]:
		var eb := Button.new()
		eb.text = cmd
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.add_theme_font_size_override("font_size", 12)
		var c: String = cmd
		eb.pressed.connect(func(): chat_submitted.emit(c))
		emote_row.add_child(eb)

	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	cvbox.add_child(_chat_log)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	cvbox.add_child(input_row)

	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "채팅 또는 /춤 입력 (Enter)"
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(_on_chat_submit)
	input_row.add_child(_chat_input)

	var send_btn := Button.new()
	send_btn.text = "보내기"
	send_btn.pressed.connect(func(): _on_chat_submit(_chat_input.text))
	input_row.add_child(send_btn)

func _on_chat_submit(txt: String) -> void:
	if txt.strip_edges().is_empty():
		_chat_input.release_focus()
		return
	chat_submitted.emit(txt)
	_chat_input.text = ""
	_chat_input.release_focus()

func _build_cook_ui() -> void:
	# 좌측 12종 라면 뷔페
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.11, 0.15, 0.80), 12))
	left.anchor_left = 0.015
	left.anchor_top = 0.10
	left.anchor_bottom = 0.84
	left.offset_right = 248
	_cook_layer.add_child(left)

	var lvbox := VBoxContainer.new()
	lvbox.add_theme_constant_override("separation", 6)
	left.add_child(lvbox)

	var head := Label.new()
	head.text = "라면 뷔페 (12종)"
	head.add_theme_font_size_override("font_size", 15)
	head.add_theme_color_override("font_color", Color(1.0, 0.86, 0.52))
	lvbox.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	scroll.add_child(list)

	for r in RamenCatalog.RAMEN_MENU:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.icon = PackArtGenerator.get_pack_texture(r)
		btn.expand_icon = true
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 12)
		var rid: String = r["id"]
		btn.pressed.connect(func():
			if not _tycoon_snap.is_empty() and not (_tycoon_snap["unlocked_ramen"] as Array).has(rid):
				unlock_ramen_requested.emit(rid)
				return
			_report_panel.visible = false
			ramen_selected.emit(rid)
		)
		list.add_child(btn)
		_ramen_buttons[rid] = btn
		_refresh_ramen_button(rid)

	# 우측 조리 패널
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.11, 0.15, 0.84), 12))
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_top = 0.10
	right.anchor_bottom = 0.84
	right.offset_left = -280
	right.offset_right = -18
	_cook_layer.add_child(right)

	var rvbox := VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 9)
	right.add_child(rvbox)

	_lbl_status = Label.new()
	_lbl_status.text = "1단계: 물량을 고르고 물을 부어 주세요"
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	rvbox.add_child(_lbl_status)

	_lbl_order_focus = Label.new()
	_lbl_order_focus.autowrap_mode = TextServer.AUTOWRAP_WORD
	_lbl_order_focus.add_theme_font_size_override("font_size", 12)
	_lbl_order_focus.add_theme_color_override("font_color", Color(0.62, 0.95, 0.70))
	_lbl_order_focus.visible = false
	rvbox.add_child(_lbl_order_focus)

	var w_title := Label.new()
	w_title.text = "물량 선택"
	w_title.add_theme_color_override("font_color", Color(0.65, 0.86, 1.0))
	rvbox.add_child(w_title)

	var w_box := HBoxContainer.new()
	w_box.add_theme_constant_override("separation", 5)
	rvbox.add_child(w_box)
	for wm in RamenCatalog.WATER_MODES:
		var wb := Button.new()
		wb.text = "%s\n%dml" % [wm["name"], wm["ml"]]
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.add_theme_font_size_override("font_size", 12)
		var wid: String = wm["id"]
		wb.pressed.connect(func(): water_mode_selected.emit(wid))
		w_box.add_child(wb)

	_btn_pour = Button.new()
	_btn_pour.text = "1. 물 붓기 (한강 라면 기계)"
	_btn_pour.custom_minimum_size = Vector2(0, 36)
	_btn_pour.pressed.connect(func(): pour_water_pressed.emit())
	rvbox.add_child(_btn_pour)

	var h_title := Label.new()
	h_title.text = "2. 인덕션 화력 조절"
	h_title.add_theme_color_override("font_color", Color(1.0, 0.68, 0.45))
	rvbox.add_child(h_title)

	var h_box := HBoxContainer.new()
	h_box.add_theme_constant_override("separation", 5)
	rvbox.add_child(h_box)
	var heat_labels := ["끄기", "약불", "중불", "강불"]
	for i in range(4):
		var hb := Button.new()
		hb.text = heat_labels[i]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lvl := i
		hb.pressed.connect(func(): heat_selected.emit(lvl))
		h_box.add_child(hb)
		_heat_buttons.append(hb)

	_lbl_temp = Label.new()
	_lbl_temp.text = "수온: 22°C"
	rvbox.add_child(_lbl_temp)

	_lbl_cook = Label.new()
	_lbl_cook.text = "면 익힘: 0% (골든타임 85~105%)"
	rvbox.add_child(_lbl_cook)

	_bar_cook = ProgressBar.new()
	_bar_cook.min_value = 0.0
	_bar_cook.max_value = 135.0
	_bar_cook.custom_minimum_size = Vector2(0, 20)
	rvbox.add_child(_bar_cook)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvbox.add_child(sp)

	_btn_finish = Button.new()
	_btn_finish.text = "3. 불 끄고 완성하기!"
	_btn_finish.custom_minimum_size = Vector2(0, 42)
	_btn_finish.disabled = true
	_btn_finish.pressed.connect(func(): finish_pressed.emit())
	rvbox.add_child(_btn_finish)

	# 하단 8종 토핑 바
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.11, 0.15, 0.84), 12))
	bottom.anchor_left = 0.015
	bottom.anchor_right = 0.985
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -82
	bottom.offset_bottom = -12
	_cook_layer.add_child(bottom)

	var thbox := HBoxContainer.new()
	thbox.add_theme_constant_override("separation", 6)
	bottom.add_child(thbox)

	var tag := Label.new()
	tag.text = "토핑 8종\n클릭 투하"
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	thbox.add_child(tag)

	for t in RamenCatalog.TOPPINGS:
		var tb := Button.new()
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 11)
		var tid: String = t["id"]
		tb.pressed.connect(func():
			if not _tycoon_snap.is_empty() and not (_tycoon_snap["unlocked_toppings"] as Array).has(tid):
				unlock_topping_requested.emit(tid)
				return
			topping_pressed.emit(tid)
		)
		thbox.add_child(tb)
		_topping_buttons[tid] = tb
		_refresh_topping_button(tid)

func _build_toast() -> void:
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.22
	_toast_label.anchor_right = 0.78
	_toast_label.anchor_top = 0.27
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_toast_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.9))
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.visible = false
	_root_ctrl.add_child(_toast_label)

func _build_report_modal() -> void:
	_report_panel = PanelContainer.new()
	_report_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.09, 0.13, 0.92), 16))
	_report_panel.anchor_left = 0.29
	_report_panel.anchor_right = 0.71
	_report_panel.anchor_top = 0.16
	_report_panel.anchor_bottom = 0.80
	_report_panel.visible = false
	_root_ctrl.add_child(_report_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_report_panel.add_child(vbox)

	var h := Label.new()
	h.text = "라면 완성 시식 리포트"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 19)
	h.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	vbox.add_child(h)

	_report_body = Label.new()
	_report_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_report_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_report_body)

	_report_order = Label.new()
	_report_order.autowrap_mode = TextServer.AUTOWRAP_WORD
	_report_order.add_theme_color_override("font_color", Color(0.62, 0.95, 0.70))
	vbox.add_child(_report_order)

	_btn_serve = Button.new()
	_btn_serve.text = "주문 손님께 서빙하기"
	_btn_serve.custom_minimum_size = Vector2(0, 40)
	_btn_serve.add_theme_font_size_override("font_size", 15)
	_btn_serve.add_theme_stylebox_override("normal", _btn_style(Color(0.20, 0.42, 0.26, 0.95), Color(0.62, 0.95, 0.70, 0.6)))
	_btn_serve.add_theme_stylebox_override("hover", _btn_style(Color(0.25, 0.52, 0.32, 0.98), Color(0.75, 1.0, 0.80, 0.8)))
	_btn_serve.pressed.connect(func():
		_report_panel.visible = false
		serve_order_pressed.emit()
	)
	vbox.add_child(_btn_serve)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var btn_take := Button.new()
	btn_take.text = "직접 들고 나가서 먹기"
	btn_take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_take.pressed.connect(func():
		_report_panel.visible = false
		take_ramen_to_world_pressed.emit()
	)
	row.add_child(btn_take)

	var btn_again := Button.new()
	btn_again.text = "새 라면 끓이기"
	btn_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_again.pressed.connect(func():
		_report_panel.visible = false
		reset_pressed.emit()
	)
	row.add_child(btn_again)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

func set_cooking_mode(active: bool) -> void:
	_cook_layer.visible = active
	_world_layer.visible = not active
	_btn_cook_toggle.text = "광장으로 나가기" if active else "라면 끓이기"

func set_interact_prompt(text: String) -> void:
	if text.is_empty():
		_interact_btn.visible = false
	else:
		_interact_btn.text = text
		_interact_btn.visible = true

func append_chat(sender: String, text: String, col_hex: String = "#f5f0dc") -> void:
	_chat_log.append_text("[color=%s][b]%s[/b]: %s[/color]\n" % [col_hex, sender, text])

func show_toast(msg: String, color: Color) -> void:
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", color)
	_toast_label.visible = true
	_toast_timer = 2.6

func set_quality_label(label_text: String) -> void:
	_btn_quality.text = "화질: %s" % label_text

func set_time_label(label_text: String) -> void:
	_btn_time.text = "분위기: %s" % label_text

func set_view_label(label_text: String) -> void:
	_btn_view.text = "시점: %s" % label_text

func set_avatar_label(label_text: String) -> void:
	_btn_avatar.text = "캐릭터: %s" % label_text

func update_state(snap: Dictionary) -> void:
	var ramen: Dictionary = snap["ramen"]
	var phase: int = snap["phase"]
	var heat: int = snap["heat_level"]
	var temp: float = snap["temperature"]
	var prog: float = snap["cook_progress"]
	var pct := int(prog * 100.0)

	_lbl_temp.text = "수온: %d°C" % int(temp)
	var state_tag := "준비"
	if pct >= 110:
		state_tag = "퍼짐 주의!"
	elif pct >= 85:
		state_tag = "골든타임!"
	elif pct >= 40:
		state_tag = "보글보글 익는 중"
	elif temp >= 80.0:
		state_tag = "끓기 시작"
	_lbl_cook.text = "면 익힘: %d%% (%s)" % [pct, state_tag]
	_bar_cook.value = prog * 100.0

	match phase:
		RamenPot.Phase.IDLE:
			_lbl_status.text = "[%s] 물량을 고르고 물을 부어 주세요." % ramen["name"]
			_btn_pour.disabled = false
			_btn_finish.disabled = true
		RamenPot.Phase.WATER_READY:
			_lbl_status.text = "[%s] 물 준비 완료! 인덕션 화력을 켜 주세요." % ramen["name"]
			_btn_pour.disabled = true
			_btn_finish.disabled = true
		RamenPot.Phase.COOKING:
			_lbl_status.text = "[%s] 조리 중! 토핑을 넣고 85~105%%에 불을 끄세요." % ramen["name"]
			_btn_pour.disabled = true
			_btn_finish.disabled = false
		RamenPot.Phase.DONE:
			_lbl_status.text = "[%s] 완성! 들고 나가서 야외 테이블에서 드세요." % ramen["name"]
			_btn_pour.disabled = true
			_btn_finish.disabled = true

	for i in range(_heat_buttons.size()):
		_heat_buttons[i].modulate = Color(1.0, 0.55, 0.35) if i == heat else Color.WHITE

func show_report(report: Dictionary, offer: Dictionary = {}) -> void:
	_set_report_offer(offer)
	_report_body.text = (
		"메뉴: %s (%s)\n"
		+ "종합 등급: %s (%d점)\n\n"
		+ "- 면발: %d점 (%s)\n"
		+ "- 국물: %d점\n"
		+ "- 토핑: %d점 (총 %d개 / 타이밍 적중 %d개)\n\n"
		+ "한 줄 평:\n%s"
	) % [
		report["ramen_name"],
		report["water_name"],
		report["grade"],
		report["total_score"],
		report["noodle_score"],
		report["noodle_label"],
		report["broth_score"],
		report["topping_score"],
		report["topping_count"],
		report["perfect_toppings"],
		report["comment"],
	]
	_report_panel.visible = true

func _build_outlet_shop_modal() -> void:
	_shop_panel = PanelContainer.new()
	_shop_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.10, 0.14, 0.94), 16))
	_shop_panel.anchor_left = 0.28
	_shop_panel.anchor_right = 0.72
	_shop_panel.anchor_top = 0.16
	_shop_panel.anchor_bottom = 0.78
	_shop_panel.visible = false
	_root_ctrl.add_child(_shop_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_shop_panel.add_child(vbox)

	var h := Label.new()
	h.text = "라면마을 아울렛 · 내 가게 입점 (미리보기)"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 18)
	h.add_theme_color_override("font_color", Color(0.76, 0.96, 0.80))
	vbox.add_child(h)

	var note := Label.new()
	note.text = "현재 내 기기(브라우저)에만 저장되는 미리보기입니다. 모든 간판에는 [광고] 표시가 붙습니다."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88))
	vbox.add_child(note)

	_in_shop_name = LineEdit.new()
	_in_shop_name.placeholder_text = "가게 이름 (예: 연남동 맛있는 라면집)"
	vbox.add_child(_in_shop_name)

	_in_shop_cat = LineEdit.new()
	_in_shop_cat.placeholder_text = "업종 (예: 분식 · 라면 · 카페)"
	vbox.add_child(_in_shop_cat)

	_in_shop_desc = LineEdit.new()
	_in_shop_desc.placeholder_text = "가게 한 줄 소개"
	vbox.add_child(_in_shop_desc)

	_in_shop_benefit = LineEdit.new()
	_in_shop_benefit.placeholder_text = "방문 혜택 (예: 계란 토핑 무료)"
	vbox.add_child(_in_shop_benefit)

	_btn_shop_color = Button.new()
	_btn_shop_color.text = "간판 색상: 에메랄드 그린"
	_btn_shop_color.pressed.connect(func():
		var cnames := ["에메랄드 그린", "불끈 레드", "한강 블루", "골드 옐로", "네온 퍼플"]
		_shop_color_idx = (_shop_color_idx + 1) % cnames.size()
		_btn_shop_color.text = "간판 색상: %s" % cnames[_shop_color_idx]
	)
	vbox.add_child(_btn_shop_color)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var btn_cancel := Button.new()
	btn_cancel.text = "닫기"
	btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_cancel.pressed.connect(func(): _shop_panel.visible = false)
	row.add_child(btn_cancel)

	var btn_save := Button.new()
	btn_save.text = "미리보기 저장 및 적용"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(func():
		my_shop_saved.emit({
			"name": _in_shop_name.text.strip_edges() if not _in_shop_name.text.strip_edges().is_empty() else "내 가게",
			"category": _in_shop_cat.text.strip_edges(),
			"desc": _in_shop_desc.text.strip_edges(),
			"benefit": _in_shop_benefit.text.strip_edges(),
			"color_idx": _shop_color_idx,
		})
		_shop_panel.visible = false
	)
	row.add_child(btn_save)

func open_outlet_shop_modal(current: Dictionary) -> void:
	_in_shop_name.text = str(current.get("name", ""))
	_in_shop_cat.text = str(current.get("category", ""))
	_in_shop_desc.text = str(current.get("desc", ""))
	_in_shop_benefit.text = str(current.get("benefit", ""))
	_shop_color_idx = int(current.get("color_idx", 0))
	var cnames := ["에메랄드 그린", "불끈 레드", "한강 블루", "골드 옐로", "네온 퍼플"]
	_btn_shop_color.text = "간판 색상: %s" % cnames[_shop_color_idx % cnames.size()]
	_shop_panel.visible = true

func _build_sound_popup() -> void:
	_sound_popup = PanelContainer.new()
	_sound_popup.visible = false
	_sound_popup.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.10, 0.14, 0.94), 12))
	_sound_popup.anchor_left = 0.52
	_sound_popup.anchor_right = 0.78
	_sound_popup.anchor_top = 0.085
	_sound_popup.anchor_bottom = 0.085
	_sound_popup.offset_bottom = 192
	_root_ctrl.add_child(_sound_popup)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_sound_popup.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	var lbl_t := Label.new()
	lbl_t.text = "사운드 설정"
	lbl_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_t.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	head.add_child(lbl_t)
	var btn_x := Button.new()
	btn_x.text = "닫기"
	btn_x.pressed.connect(func(): _sound_popup.visible = false)
	head.add_child(btn_x)
	if _lbl_bgm_zone:
		vb.add_child(_lbl_bgm_zone)

	var r1 := HBoxContainer.new()
	vb.add_child(r1)
	var l1 := Label.new(); l1.text = "배경음악(BGM)"; l1.custom_minimum_size.x = 105
	r1.add_child(l1)
	_slider_bgm = HSlider.new()
	_slider_bgm.min_value = 0.0; _slider_bgm.max_value = 1.0; _slider_bgm.step = 0.05; _slider_bgm.value = 0.75
	_slider_bgm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_bgm.value_changed.connect(func(v: float): bgm_volume_changed.emit(v))
	r1.add_child(_slider_bgm)

	var r2 := HBoxContainer.new()
	vb.add_child(r2)
	var l2 := Label.new(); l2.text = "효과음(SFX)"; l2.custom_minimum_size.x = 105
	r2.add_child(l2)
	_slider_sfx = HSlider.new()
	_slider_sfx.min_value = 0.0; _slider_sfx.max_value = 1.0; _slider_sfx.step = 0.05; _slider_sfx.value = 0.85
	_slider_sfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_sfx.value_changed.connect(func(v: float): sfx_volume_changed.emit(v))
	r2.add_child(_slider_sfx)

	_btn_mute = Button.new()
	_btn_mute.text = "전체 음소거: 꺼짐"
	_btn_mute.pressed.connect(func():
		var next_m := (_btn_mute.text.find("꺼짐") != -1)
		sync_audio_controls(_slider_bgm.value, _slider_sfx.value, next_m)
		audio_mute_toggled.emit(next_m)
	)
	vb.add_child(_btn_mute)

func set_zone_bgm_title(zone_title: String) -> void:
	if _lbl_bgm_zone:
		_lbl_bgm_zone.text = zone_title

func sync_audio_controls(bgm_v: float, sfx_v: float, is_muted: bool) -> void:
	if _slider_bgm:
		_slider_bgm.set_value_no_signal(bgm_v)
	if _slider_sfx:
		_slider_sfx.set_value_no_signal(sfx_v)
	if _btn_mute:
		_btn_mute.text = "전체 음소거: 켜짐 (음소거됨)" if is_muted else "전체 음소거: 꺼짐"
	if _btn_sound:
		_btn_sound.text = "♪ 음소거" if is_muted else "♪ 사운드"

func _build_nameplate_overlay() -> void:
	_nameplate_layer = Control.new()
	_nameplate_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nameplate_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(_nameplate_layer)
	_root_ctrl.move_child(_nameplate_layer, 0)

	var bubble_style := StyleBoxFlat.new()
	bubble_style.bg_color = Color(0.08, 0.11, 0.17, 0.90)
	bubble_style.border_color = Color(0.96, 0.84, 0.48, 0.82)
	bubble_style.set_border_width_all(1)
	bubble_style.set_corner_radius_all(8)
	bubble_style.set_content_margin_all(6)

	var name_style := StyleBoxFlat.new()
	name_style.bg_color = Color(0.05, 0.07, 0.11, 0.78)
	name_style.set_corner_radius_all(6)
	name_style.content_margin_left = 7
	name_style.content_margin_right = 7
	name_style.content_margin_top = 2
	name_style.content_margin_bottom = 2

	for _i in range(10):
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.alignment = BoxContainer.ALIGNMENT_END
		box.visible = false
		box.add_theme_constant_override("separation", 3)

		var b_panel := PanelContainer.new()
		b_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_panel.add_theme_stylebox_override("panel", bubble_style)
		b_panel.visible = false
		var b_lbl := Label.new()
		b_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b_lbl.add_theme_font_size_override("font_size", 13)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.86))
		b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b_lbl.custom_minimum_size.x = 40
		b_panel.add_child(b_lbl)
		box.add_child(b_panel)

		var n_wrap := CenterContainer.new()
		n_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n_panel := PanelContainer.new()
		n_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n_panel.add_theme_stylebox_override("panel", name_style)
		var n_lbl := Label.new()
		n_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		n_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n_lbl.add_theme_font_size_override("font_size", 13)
		n_lbl.add_theme_color_override("font_color", Color(0.90, 0.97, 1.0))
		n_panel.add_child(n_lbl)
		n_wrap.add_child(n_panel)
		box.add_child(n_wrap)

		_nameplate_layer.add_child(box)
		_nameplate_pool.append({
			"box": box,
			"b_panel": b_panel,
			"b_lbl": b_lbl,
			"n_wrap": n_wrap,
			"n_lbl": n_lbl,
		})

func update_nameplates(cam: Camera3D, player: PlayerAvatar, npc_mgr: NpcManager) -> void:
	if _nameplate_layer == null:
		return
	var show_world := _world_layer.visible and cam != null
	_nameplate_layer.visible = show_world
	if not show_world:
		return

	var entries: Array[Dictionary] = []
	if player and not player.get_bubble_text().is_empty():
		entries.append({
			"pos": player.global_position + Vector3(0, 1.88, 0),
			"name": "",
			"bubble": player.get_bubble_text(),
		})
	if npc_mgr and player:
		var ppos := player.global_position
		for ag in npc_mgr.get_agents():
			var npc: PlayerAvatar = ag["npc"]
			if not npc.visible:
				continue
			if ppos.distance_to(npc.global_position) > 22.0:
				continue
			entries.append({
				"pos": npc.global_position + Vector3(0, 1.84, 0),
				"name": str(ag["name"]),
				"bubble": npc.get_bubble_text(),
			})

	var vp_rect := _nameplate_layer.get_viewport_rect()
	var used := 0
	for item in entries:
		if used >= _nameplate_pool.size():
			break
		var wpos: Vector3 = item["pos"]
		if cam.is_position_behind(wpos):
			continue
		var sp := cam.unproject_position(wpos)
		if sp.x < -80.0 or sp.x > vp_rect.size.x + 80.0 or sp.y < 36.0 or sp.y > vp_rect.size.y + 40.0:
			continue

		var slot: Dictionary = _nameplate_pool[used]
		used += 1
		var box: VBoxContainer = slot["box"]
		var b_panel: PanelContainer = slot["b_panel"]
		var b_lbl: Label = slot["b_lbl"]
		var n_wrap: CenterContainer = slot["n_wrap"]
		var n_lbl: Label = slot["n_lbl"]

		var b_txt: String = item["bubble"]
		if b_txt.is_empty():
			b_panel.visible = false
		else:
			b_lbl.text = b_txt
			b_lbl.custom_minimum_size.x = minf(220.0, maxf(60.0, float(b_txt.length()) * 11.5))
			b_panel.visible = true

		var n_txt: String = item["name"]
		if n_txt.is_empty():
			n_wrap.visible = false
		else:
			n_lbl.text = n_txt
			n_wrap.visible = true

		box.visible = true
		var sz := box.get_combined_minimum_size()
		box.position = Vector2(roundf(sp.x - sz.x * 0.5), roundf(sp.y - sz.y))

	for i in range(used, _nameplate_pool.size()):
		(_nameplate_pool[i]["box"] as Control).visible = false

# ═══════════════════════════ 타이쿤 루프 UI ═══════════════════════════

func _refresh_ramen_button(rid: String) -> void:
	var btn: Button = _ramen_buttons.get(rid)
	if btn == null:
		return
	var r := RamenCatalog.get_ramen(rid)
	var unlocked := _tycoon_snap.is_empty() or (_tycoon_snap["unlocked_ramen"] as Array).has(rid)
	var shape_tag := "둥근면" if bool(r["noodle_round"]) else "네모면"
	if unlocked:
		var price := int(TycoonState.RAMEN_PRICE.get(rid, 40))
		var cx: Dictionary = (_tycoon_snap.get("codex", {}) as Dictionary).get(rid, {})
		var best := ""
		if not cx.is_empty() and str(cx.get("grade", "")) != "":
			best = "  최고 %s" % cx["grade"]
		btn.text = "%s (%s·%d초)\n%s · %d코인%s" % [r["name"], shape_tag, int(r["cook_time"]), r["desc"], price, best]
		btn.modulate = Color.WHITE
	else:
		var cost := int(TycoonState.RAMEN_UNLOCK.get(rid, 0))
		var can := int(_tycoon_snap.get("coins", 0)) >= cost
		btn.text = "[잠김] %s\n%d코인으로 해금%s" % [r["name"], cost, " (클릭)" if can else ""]
		btn.modulate = Color(1, 1, 1, 0.95) if can else Color(0.70, 0.70, 0.74, 0.85)

func _refresh_topping_button(tid: String) -> void:
	var tb: Button = _topping_buttons.get(tid)
	if tb == null:
		return
	var t := RamenCatalog.get_topping(tid)
	var unlocked := _tycoon_snap.is_empty() or (_tycoon_snap["unlocked_toppings"] as Array).has(tid)
	if unlocked:
		tb.text = "%s\n(%s)" % [t["name"], t["hint"]]
		tb.modulate = Color.WHITE
	else:
		var cost := int(TycoonState.TOPPING_UNLOCK.get(tid, 0))
		var can := int(_tycoon_snap.get("coins", 0)) >= cost
		tb.text = "[잠김] %s\n%d코인 해금" % [t["name"], cost]
		tb.modulate = Color(1, 1, 1, 0.95) if can else Color(0.70, 0.70, 0.74, 0.85)

func _unlock_key(snap: Dictionary) -> String:
	return "%s|%s|%d|%d" % [str(snap["unlocked_ramen"]), str(snap["unlocked_toppings"]), int(snap["coins"]), str(snap["codex"]).hash()]

func update_tycoon(snap: Dictionary) -> void:
	var prev_key := "" if _tycoon_snap.is_empty() else _unlock_key(_tycoon_snap)
	_tycoon_snap = snap.duplicate()
	var rating_txt := "-"
	if int(snap["rating_count"]) > 0:
		rating_txt = "%.1f" % float(snap["rating"])
	_lbl_stats.text = "코인 %s · ★ %s · Lv.%d" % [_fmt_num(int(snap["coins"])), rating_txt, int(snap["level"])]

	if _unlock_key(snap) != prev_key:
		for rid in _ramen_buttons.keys():
			_refresh_ramen_button(rid)
		for tid in _topping_buttons.keys():
			_refresh_topping_button(tid)
		if _codex_panel and _codex_panel.visible:
			_refresh_codex()
	_sync_orders(snap["orders"])

func _fmt_num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

# ─── 주문 티켓 (상단 중앙) ───

func _build_orders_strip() -> void:
	_orders_flow = HFlowContainer.new()
	_orders_flow.anchor_left = 0.27
	_orders_flow.anchor_right = 0.70
	_orders_flow.anchor_top = 0.015
	_orders_flow.anchor_bottom = 0.015
	_orders_flow.offset_top = 58
	_orders_flow.offset_bottom = 190
	_orders_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	_orders_flow.add_theme_constant_override("h_separation", 6)
	_orders_flow.add_theme_constant_override("v_separation", 6)
	_orders_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.add_child(_orders_flow)

func _sync_orders(orders: Array) -> void:
	var alive := {}
	for o in orders:
		var oid := int(o["id"])
		alive[oid] = true
		var w: Dictionary = _order_widgets.get(oid, {})
		if w.is_empty():
			w = _make_ticket(o)
			_order_widgets[oid] = w
		var ratio := clampf(float(o["left"]) / float(o["patience"]), 0.0, 1.0)
		(w["bar"] as ProgressBar).value = ratio * 100.0
		var fill: StyleBoxFlat = w["fill"]
		if ratio < 0.25:
			fill.bg_color = Color(0.95, 0.32, 0.22)
		elif ratio < 0.55:
			fill.bg_color = Color(1.0, 0.74, 0.28)
		else:
			fill.bg_color = Color(0.45, 0.88, 0.55)
	for oid in _order_widgets.keys():
		if not alive.has(oid):
			(_order_widgets[oid]["btn"] as Control).queue_free()
			_order_widgets.erase(oid)

func _make_ticket(o: Dictionary) -> Dictionary:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(196, 54)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.clip_text = true
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_stylebox_override("normal", _btn_style(Color(0.13, 0.12, 0.10, 0.90), Color(1.0, 0.80, 0.42, 0.35), 10))
	btn.add_theme_stylebox_override("hover", _btn_style(Color(0.22, 0.18, 0.12, 0.95), Color(1.0, 0.80, 0.42, 0.85), 10))
	var desc := str(o["ramen_name"])
	var tops: Array = []
	for tid in o["toppings"]:
		tops.append(str(RamenCatalog.get_topping(tid).get("name", tid)))
	if not tops.is_empty():
		desc += " + " + ", ".join(tops)
	if str(o["water"]) != "":
		desc += " · %s" % str(RamenCatalog.get_water_mode(o["water"]).get("name", ""))
	btn.text = "#%d %s\n%s" % [int(o["id"]), str(o["customer"]), desc]
	btn.tooltip_text = "%s: %s\n클릭하면 이 주문 라면을 바로 준비합니다." % [o["customer"], o["line"]]
	var oid := int(o["id"])
	btn.pressed.connect(func(): order_ticket_pressed.emit(oid))

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 8
	bar.offset_right = -8
	bar.offset_top = -7
	bar.offset_bottom = -3
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.88, 0.55)
	fill.set_corner_radius_all(3)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	btn.add_child(bar)
	_orders_flow.add_child(btn)

	# 새 주문 등장 연출: 살짝 커졌다가 원래 크기로
	btn.pivot_offset = btn.custom_minimum_size * 0.5
	btn.scale = Vector2(0.6, 0.6)
	btn.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "modulate:a", 1.0, 0.2)
	return {"btn": btn, "bar": bar, "fill": fill}

func set_order_focus(text: String) -> void:
	if _lbl_order_focus == null:
		return
	_lbl_order_focus.text = text
	_lbl_order_focus.visible = not text.is_empty()

func _set_report_offer(offer: Dictionary) -> void:
	if offer.is_empty():
		_report_order.visible = false
		_btn_serve.visible = false
		return
	_report_order.visible = true
	_btn_serve.visible = true
	if bool(offer.get("has_order", false)):
		var o: Dictionary = offer["order"]
		var m: Dictionary = offer["match"]
		var lines: Array = ["주문 #%d %s 님 — 일치!" % [int(o["id"]), o["customer"]]]
		if int(m["topping_need"]) > 0:
			if (m["missing"] as Array).is_empty():
				lines.append("요청 토핑 모두 넣음 (+팁)")
			else:
				lines.append("빠진 토핑: %s (평점 감점)" % ", ".join(m["missing"]))
		if not bool(m["water_ok"]):
			lines.append("요청한 물량과 다릅니다 (평점 감점)")
		lines.append("예상 보상: %d코인 (기본 %d + 팁 %d) · ★%.1f" % [int(offer["coins"]), int(offer["base"]), int(offer["tip"]), float(offer["stars"])])
		_report_order.text = "\n".join(lines)
		_report_order.add_theme_color_override("font_color", Color(0.62, 0.95, 0.70))
		_btn_serve.text = "%s 님께 서빙하기 (+%d코인)" % [o["customer"], int(offer["coins"])]
	else:
		_report_order.text = "이 라면을 기다리는 주문이 없습니다. 진열대에 내놓으면 반값에 팔립니다."
		_report_order.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55))
		_btn_serve.text = "진열대에 판매하기 (+%d코인)" % int(offer["coins"])

# ─── 레시피 도감 · 가게 성장 ───

func _build_codex_modal() -> void:
	_codex_panel = PanelContainer.new()
	_codex_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.08, 0.12, 0.95), 16))
	_codex_panel.anchor_left = 0.14
	_codex_panel.anchor_right = 0.86
	_codex_panel.anchor_top = 0.11
	_codex_panel.anchor_bottom = 0.92
	_codex_panel.visible = false
	_root_ctrl.add_child(_codex_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_codex_panel.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "레시피 도감 · 가게 성장"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", ACCENT)
	head.add_child(title)
	var close := Button.new()
	close.text = "닫기 (Tab)"
	close.pressed.connect(func(): _codex_panel.visible = false)
	head.add_child(close)

	_codex_summary = Label.new()
	_codex_summary.autowrap_mode = TextServer.AUTOWRAP_WORD
	_codex_summary.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vb.add_child(_codex_summary)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_codex_grid = GridContainer.new()
	_codex_grid.columns = 4
	_codex_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_grid.add_theme_constant_override("h_separation", 8)
	_codex_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_codex_grid)

func toggle_codex() -> void:
	if _codex_panel == null:
		return
	_codex_panel.visible = not _codex_panel.visible
	if _codex_panel.visible:
		_refresh_codex()

func is_codex_open() -> bool:
	return _codex_panel != null and _codex_panel.visible

func _refresh_codex() -> void:
	for c in _codex_grid.get_children():
		c.queue_free()
	var snap := _tycoon_snap
	if snap.is_empty():
		return
	var codex: Dictionary = snap["codex"]
	var unlocked: Array = snap["unlocked_ramen"]
	var cooked := 0
	for rid in codex.keys():
		if int((codex[rid] as Dictionary).get("count", 0)) > 0:
			cooked += 1
	var next_exp := int(snap["next_exp"])
	var lvl_txt := "최고 레벨 달성"
	if next_exp > 0:
		lvl_txt = "다음 레벨까지 %s코인" % _fmt_num(next_exp - int(snap["total_earned"]))
	var rating_txt := "-"
	if int(snap["rating_count"]) > 0:
		rating_txt = "%.1f" % float(snap["rating"])
	_codex_summary.text = "가게 Lv.%d (%s) · 누적 매출 %s코인 · 서빙 %d회 · 평점 ★%s (%d건)\n도감 %d/12 완성 · 해금 라면 %d/12 · 토핑 %d/8 — 레벨이 오를수록 주문 슬롯과 손님이 늘어납니다." % [
		int(snap["level"]), lvl_txt, _fmt_num(int(snap["total_earned"])), int(snap["served"]), rating_txt, int(snap["rating_count"]),
		cooked, unlocked.size(), (snap["unlocked_toppings"] as Array).size(),
	]

	for r in RamenCatalog.RAMEN_MENU:
		var rid: String = r["id"]
		var card := PanelContainer.new()
		var is_unlocked := unlocked.has(rid)
		var entry: Dictionary = codex.get(rid, {})
		var done := int(entry.get("count", 0)) > 0
		var border := Color(1, 1, 1, 0.05)
		if done:
			border = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.6)
		elif is_unlocked:
			border = Color(1, 1, 1, 0.12)
		var bgc := Color(0.12, 0.13, 0.18, 0.92) if is_unlocked else Color(0.08, 0.08, 0.10, 0.9)
		var sb := _btn_style(bgc, border, 12)
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", sb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)
		var icon := TextureRect.new()
		icon.texture = PackArtGenerator.get_pack_texture(r)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(0, 64)
		if not is_unlocked:
			icon.modulate = Color(0.25, 0.25, 0.28)
		cv.add_child(icon)
		var nm := Label.new()
		nm.text = str(r["name"])
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 13)
		nm.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85) if is_unlocked else Color(0.6, 0.6, 0.64))
		cv.add_child(nm)
		var info := Label.new()
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_theme_font_size_override("font_size", 11)
		if done:
			info.text = "최고 %s (%d점) · %d그릇" % [entry.get("grade", "-"), int(entry.get("best", 0)), int(entry.get("count", 0))]
			info.add_theme_color_override("font_color", ACCENT)
		elif is_unlocked:
			info.text = "아직 안 끓여봄 · %d코인" % int(TycoonState.RAMEN_PRICE.get(rid, 40))
			info.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
		else:
			info.text = "잠김 · 해금 %d코인" % int(TycoonState.RAMEN_UNLOCK.get(rid, 0))
			info.add_theme_color_override("font_color", Color(0.62, 0.62, 0.66))
		cv.add_child(info)
		_codex_grid.add_child(card)

# ─── 코인 획득 연출 ───

func _build_coin_pop() -> void:
	_coin_pop = Label.new()
	_coin_pop.anchor_left = 0.3
	_coin_pop.anchor_right = 0.7
	_coin_pop.anchor_top = 0.44
	_coin_pop.anchor_bottom = 0.44
	_coin_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coin_pop.add_theme_font_size_override("font_size", 30)
	_coin_pop.add_theme_color_override("font_color", Color(1.0, 0.84, 0.30))
	_coin_pop.add_theme_color_override("font_outline_color", Color(0.25, 0.12, 0.02, 0.95))
	_coin_pop.add_theme_constant_override("outline_size", 8)
	_coin_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_pop.visible = false
	_root_ctrl.add_child(_coin_pop)

func pop_coins(amount: int, sub: String = "") -> void:
	if _coin_tween and _coin_tween.is_valid():
		_coin_tween.kill()
	_coin_pop.text = "+%d 코인" % amount
	if sub != "":
		_coin_pop.text += "\n" + sub
	_coin_pop.visible = true
	_coin_pop.modulate.a = 1.0
	_coin_pop.offset_top = 0.0
	_coin_tween = create_tween()
	_coin_tween.tween_property(_coin_pop, "offset_top", -60.0, 1.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_coin_tween.parallel().tween_property(_coin_pop, "modulate:a", 0.0, 0.5).set_delay(0.9)
	_coin_tween.tween_callback(func(): _coin_pop.visible = false)
	# 상단 코인 표시도 살짝 튀게
	_lbl_stats.pivot_offset = _lbl_stats.size * 0.5
	var tw2 := create_tween()
	tw2.tween_property(_lbl_stats, "scale", Vector2(1.18, 1.18), 0.1)
	tw2.tween_property(_lbl_stats, "scale", Vector2.ONE, 0.2)

# ─── 성능 오버레이 (F3) ───

func _build_perf_label() -> void:
	_perf_label = Label.new()
	_perf_label.anchor_left = 1.0
	_perf_label.anchor_right = 1.0
	_perf_label.anchor_top = 1.0
	_perf_label.anchor_bottom = 1.0
	_perf_label.offset_left = -260
	_perf_label.offset_right = -14
	_perf_label.offset_top = -100
	_perf_label.offset_bottom = -12
	_perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_perf_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_perf_label.add_theme_font_size_override("font_size", 12)
	_perf_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.80))
	_perf_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_perf_label.add_theme_constant_override("outline_size", 4)
	_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_label.visible = false
	_root_ctrl.add_child(_perf_label)

func is_perf_visible() -> bool:
	return _perf_label != null and _perf_label.visible

func toggle_perf() -> void:
	_perf_label.visible = not _perf_label.visible

func set_perf_text(t: String) -> void:
	_perf_label.text = t
