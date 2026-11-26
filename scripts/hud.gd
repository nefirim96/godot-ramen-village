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
signal outlet_modal_requested()
signal my_shop_saved(data: Dictionary)
signal bgm_volume_changed(val: float)
signal sfx_volume_changed(val: float)
signal audio_mute_toggled(is_muted: bool)

var _root_ctrl: Control
var _world_layer: Control
var _cook_layer: Control

# 상단 바 & 오디오 팝오버
var _btn_time: Button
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

func _ready() -> void:
	_setup_root_theme()
	_build_top_bar()
	_build_world_ui()
	_build_cook_ui()
	_build_toast()
	_build_report_modal()
	_build_outlet_shop_modal()
	_build_sound_popup()
	set_cooking_mode(false)

func _setup_root_theme() -> void:
	var font_res: Font = load("res://assets/fonts/NotoSansKR.ttf")
	var root_theme := Theme.new()
	if font_res:
		root_theme.default_font = font_res
	root_theme.default_font_size = 14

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
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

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

	_lbl_bgm_zone = Label.new()
	_lbl_bgm_zone.text = "♪ 라면뷔페 Lo-Fi"
	_lbl_bgm_zone.add_theme_font_size_override("font_size", 13)
	_lbl_bgm_zone.add_theme_color_override("font_color", Color(0.76, 0.92, 0.84))
	hbox.add_child(_lbl_bgm_zone)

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

	var btn_outlet := Button.new()
	btn_outlet.text = "아울렛 입점"
	btn_outlet.pressed.connect(func(): outlet_modal_requested.emit())
	hbox.add_child(btn_outlet)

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
		var shape_tag := "둥근면" if bool(r["noodle_round"]) else "네모면"
		btn.text = "%s (%s·%d초)\n%s" % [r["name"], shape_tag, int(r["cook_time"]), r["desc"]]
		btn.add_theme_font_size_override("font_size", 12)
		var rid: String = r["id"]
		btn.pressed.connect(func():
			_report_panel.visible = false
			ramen_selected.emit(rid)
		)
		list.add_child(btn)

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
		tb.text = "%s\n(%s)" % [t["name"], t["hint"]]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 11)
		var tid: String = t["id"]
		tb.pressed.connect(func(): topping_pressed.emit(tid))
		thbox.add_child(tb)

func _build_toast() -> void:
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.22
	_toast_label.anchor_right = 0.78
	_toast_label.anchor_top = 0.095
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.visible = false
	_root_ctrl.add_child(_toast_label)

func _build_report_modal() -> void:
	_report_panel = PanelContainer.new()
	_report_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.09, 0.13, 0.92), 16))
	_report_panel.anchor_left = 0.30
	_report_panel.anchor_right = 0.70
	_report_panel.anchor_top = 0.20
	_report_panel.anchor_bottom = 0.74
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

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var btn_take := Button.new()
	btn_take.text = "라면 들고 광장으로 나가기"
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

func show_report(report: Dictionary) -> void:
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
	_sound_popup.offset_bottom = 162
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
