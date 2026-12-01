class_name GameHUD
extends CanvasLayer

signal role_selected(role: String)
signal resume_requested
signal rematch_requested
signal swap_role_requested
signal menu_requested
signal touch_mode_cycled

var _menu_root: Control
var _hud_root: Control
var _pause_root: Control
var _end_root: Control

# HUD widgets
var _timer_label: Label
var _exit_label: Label
var _role_label: Label
var _objective_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0

var _ab_panel: PanelContainer
var _primary_bar_label: Label
var _primary_bar: ProgressBar
var _secondary_bar_label: Label
var _secondary_bar: ProgressBar
var _status_label: Label
var _chew_panel: PanelContainer
var _chew_label: Label
var _chew_bar: ProgressBar
var _ping_dir_label: Label
var _ping_dir_timer: float = 0.0

# Focus & Touch mode widgets
var _rat_btn: Button
var _resume_btn: Button
var _rematch_btn: Button
var _touch_menu_btn: Button
var _touch_pause_btn: Button

# End screen widgets
var _end_title_label: Label
var _end_subtitle_label: Label
var _end_stats_label: Label


func _ready() -> void:
	layer = 10
	_build_hud()
	_build_menu()
	_build_pause_menu()
	_build_end_screen()
	show_menu()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false
	if _ping_dir_timer > 0.0:
		_ping_dir_timer -= delta
		if _ping_dir_timer <= 0.0:
			_ping_dir_label.visible = false


func show_menu() -> void:
	_menu_root.visible = true
	_hud_root.visible = false
	_pause_root.visible = false
	_end_root.visible = false
	if _rat_btn:
		_rat_btn.grab_focus()


func show_playing(role: String, touch_active: bool = false) -> void:
	_menu_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = false
	_end_root.visible = false
	_toast_label.visible = false
	_ping_dir_label.visible = false
	set_touch_hud_layout(touch_active)

	if role == "rat":
		_role_label.text = "ROLE: RAT"
		_role_label.modulate = Color(0.45, 0.85, 1.0)
		_objective_label.text = "Survive to 01:00 or Chew Vent [E / X], then escape!"
		_primary_bar_label.text = "Adrenaline Stamina [Shift / LB]"
		_secondary_bar_label.text = "Noise Level"
	else:
		_role_label.text = "ROLE: CAT"
		_role_label.modulate = Color(1.0, 0.68, 0.30)
		_objective_label.text = "Jump [Space/A], Ping [Q/Y], Pounce [LMB/F/RB]!"
		_primary_bar_label.text = "Pounce [LMB / F / RB / RT]"
		_secondary_bar_label.text = "Sound Ping Sense [Q / RMB / Y]"
	if _chew_panel:
		_chew_panel.visible = false


func set_touch_hud_layout(touch_active: bool) -> void:
	if _ab_panel == null:
		return
	if touch_active:
		# Move below Top-Left role badge so Bottom-Left stays clear for virtual joystick
		_ab_panel.anchor_top = 0.0
		_ab_panel.anchor_bottom = 0.0
		_ab_panel.offset_left = 16
		_ab_panel.offset_right = 356
		_ab_panel.offset_top = 92
		_ab_panel.offset_bottom = 220
	else:
		_ab_panel.anchor_top = 1.0
		_ab_panel.anchor_bottom = 1.0
		_ab_panel.offset_left = 16
		_ab_panel.offset_right = 356
		_ab_panel.offset_top = -144
		_ab_panel.offset_bottom = -16


func set_touch_mode_label(mode_str: String) -> void:
	var txt := "Touch Controls: %s" % mode_str.capitalize()
	if _touch_menu_btn:
		_touch_menu_btn.text = txt
	if _touch_pause_btn:
		_touch_pause_btn.text = txt


func show_pause(paused: bool) -> void:
	_pause_root.visible = paused
	if paused and _resume_btn:
		_resume_btn.grab_focus()


func show_end_screen(won: bool, title_text: String, subtitle_text: String, stats_text: String) -> void:
	_hud_root.visible = false
	_pause_root.visible = false
	_menu_root.visible = false
	_end_root.visible = true

	_end_title_label.text = title_text
	_end_title_label.modulate = Color(0.32, 0.95, 0.52) if won else Color(1.0, 0.38, 0.34)
	_end_subtitle_label.text = subtitle_text
	_end_stats_label.text = stats_text
	if _rematch_btn:
		_rematch_btn.grab_focus()


func show_toast(msg: String, color: Color = Color(1.0, 0.90, 0.40), duration: float = 2.4) -> void:
	_toast_label.text = msg
	_toast_label.modulate = color
	_toast_label.visible = true
	_toast_timer = duration


func show_ping_direction(text_msg: String, duration: float = 2.4) -> void:
	_ping_dir_label.text = text_msg
	_ping_dir_label.visible = true
	_ping_dir_timer = duration


func update_timer(time_left: float, exit_open: bool, chew_ratio: float) -> void:
	var secs := maxi(int(ceilf(time_left)), 0)
	var mins := secs / 60
	var rem := secs % 60
	_timer_label.text = "%02d:%02d" % [mins, rem]
	if time_left <= 30.0:
		_timer_label.modulate = Color(1.0, 0.35, 0.30)
	elif time_left <= 60.0:
		_timer_label.modulate = Color(1.0, 0.78, 0.25)
	else:
		_timer_label.modulate = Color.WHITE

	if exit_open:
		_exit_label.text = "EXIT VENT: OPEN!"
		_exit_label.modulate = Color(0.35, 0.96, 0.48)
	elif chew_ratio > 0.01:
		_exit_label.text = "EXIT LOCKED — Vent Chewed: %d%%" % int(roundf(chew_ratio * 100.0))
		_exit_label.modulate = Color(1.0, 0.72, 0.28)
	else:
		_exit_label.text = "EXIT LOCKED — Opens at 01:00 (or Chew Vent)"
		_exit_label.modulate = Color(0.86, 0.86, 0.90)


func update_rat_hud(rat: RatCharacter, vent: ExitVent) -> void:
	_primary_bar.max_value = RatCharacter.MAX_STAMINA
	_primary_bar.value = rat.stamina
	_primary_bar.modulate = Color(0.95, 0.35, 0.35) if rat.is_sprint_locked() else Color(0.32, 0.86, 0.98)

	var noise := rat.get_noise_level()
	_secondary_bar.max_value = 1.0
	_secondary_bar.value = noise
	if noise > 0.7:
		_secondary_bar.modulate = Color(1.0, 0.35, 0.25)
	elif noise > 0.25:
		_secondary_bar.modulate = Color(1.0, 0.80, 0.28)
	else:
		_secondary_bar.modulate = Color(0.40, 0.90, 0.55)

	var squeeze_text := "SQUEEZED (Silent / Fits Gaps)" if rat.is_squeezed else "Jump [Space/A] • Squeeze [C/B]"
	if rat.is_climbing:
		squeeze_text = "CLIMBING! (W Up / S Down / Space Hop)"
	elif rat.can_climb():
		squeeze_text = "Near Climbable — Move or [Space/A] to Climb!"
	elif rat.is_sprinting:
		squeeze_text = "SPRINTING! (Making Noise)"
	_status_label.text = squeeze_text

	var show_chew := vent != null and not vent.is_open and vent.rat_in_chew_zone
	_chew_panel.visible = show_chew
	if show_chew:
		var pct := int(roundf(vent.get_chew_ratio() * 100.0))
		_chew_label.text = "CHEWING VENT... %d%%" % pct if rat.is_chewing else "Hold [E] to Chew Vent (%d%%) — Makes Noise!" % pct
		_chew_bar.max_value = 1.0
		_chew_bar.value = vent.get_chew_ratio()


func update_cat_hud(cat: CatCharacter) -> void:
	_chew_panel.visible = false
	_primary_bar.max_value = CatCharacter.POUNCE_COOLDOWN
	_primary_bar.value = CatCharacter.POUNCE_COOLDOWN - cat.pounce_cooldown_left
	if cat.is_in_recovery():
		_primary_bar.modulate = Color(0.95, 0.32, 0.28)
		_status_label.text = "POUNCE MISSED — RECOVERING..."
	elif cat.is_pouncing():
		_primary_bar.modulate = Color(1.0, 0.85, 0.25)
		_status_label.text = "POUNCING!"
	elif cat.pounce_cooldown_left <= 0.0:
		_primary_bar.modulate = Color(0.35, 0.96, 0.50)
		_status_label.text = "Pounce READY [LMB / F / RB] • Jump [Space/A]"
	else:
		_primary_bar.modulate = Color(0.95, 0.65, 0.25)
		_status_label.text = "Pounce Cooldown: %.1fs" % cat.pounce_cooldown_left

	_secondary_bar.max_value = CatCharacter.SENSE_COOLDOWN
	_secondary_bar.value = CatCharacter.SENSE_COOLDOWN - cat.sense_cooldown_left
	_secondary_bar.modulate = Color(0.45, 0.82, 1.0) if cat.sense_cooldown_left <= 0.0 else Color(0.55, 0.62, 0.72)


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# Top-Center Timer Panel
	var top_panel := _make_panel(Vector2(380, 74))
	top_panel.anchor_left = 0.5
	top_panel.anchor_right = 0.5
	top_panel.offset_left = -190
	top_panel.offset_right = 190
	top_panel.offset_top = 14
	top_panel.offset_bottom = 88
	_hud_root.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_panel.add_child(top_vb)

	_timer_label = Label.new()
	_timer_label.text = "02:30"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 30)
	top_vb.add_child(_timer_label)

	_exit_label = Label.new()
	_exit_label.text = "EXIT LOCKED"
	_exit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_label.add_theme_font_size_override("font_size", 13)
	top_vb.add_child(_exit_label)

	# Top-Left Role Badge
	var role_panel := _make_panel(Vector2(340, 68))
	role_panel.offset_left = 16
	role_panel.offset_top = 14
	role_panel.offset_right = 356
	role_panel.offset_bottom = 82
	_hud_root.add_child(role_panel)

	var role_vb := VBoxContainer.new()
	role_panel.add_child(role_vb)

	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 18)
	role_vb.add_child(_role_label)

	_objective_label = Label.new()
	_objective_label.add_theme_font_size_override("font_size", 13)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_vb.add_child(_objective_label)

	# Toast Notification (Upper Center)
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.offset_left = -260
	_toast_label.offset_right = 260
	_toast_label.offset_top = 98
	_toast_label.offset_bottom = 134
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.visible = false
	_hud_root.add_child(_toast_label)

	# Ping Directional Indicator (Top-Right)
	_ping_dir_label = Label.new()
	_ping_dir_label.anchor_left = 1.0
	_ping_dir_label.anchor_right = 1.0
	_ping_dir_label.offset_left = -330
	_ping_dir_label.offset_right = -18
	_ping_dir_label.offset_top = 20
	_ping_dir_label.offset_bottom = 56
	_ping_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ping_dir_label.add_theme_font_size_override("font_size", 17)
	_ping_dir_label.modulate = Color(1.0, 0.58, 0.22)
	_ping_dir_label.visible = false
	_hud_root.add_child(_ping_dir_label)

	# Bottom-Left Abilities & Bars
	_ab_panel = _make_panel(Vector2(340, 128))
	_ab_panel.anchor_top = 1.0
	_ab_panel.anchor_bottom = 1.0
	_ab_panel.offset_left = 16
	_ab_panel.offset_right = 356
	_ab_panel.offset_top = -144
	_ab_panel.offset_bottom = -16
	_hud_root.add_child(_ab_panel)

	var ab_vb := VBoxContainer.new()
	ab_vb.add_theme_constant_override("separation", 5)
	_ab_panel.add_child(ab_vb)

	_primary_bar_label = Label.new()
	_primary_bar_label.add_theme_font_size_override("font_size", 13)
	ab_vb.add_child(_primary_bar_label)

	_primary_bar = ProgressBar.new()
	_primary_bar.show_percentage = false
	_primary_bar.custom_minimum_size = Vector2(0, 16)
	ab_vb.add_child(_primary_bar)

	_secondary_bar_label = Label.new()
	_secondary_bar_label.add_theme_font_size_override("font_size", 13)
	ab_vb.add_child(_secondary_bar_label)

	_secondary_bar = ProgressBar.new()
	_secondary_bar.show_percentage = false
	_secondary_bar.custom_minimum_size = Vector2(0, 14)
	ab_vb.add_child(_secondary_bar)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	ab_vb.add_child(_status_label)

	# Bottom-Center Chew Prompt Box
	_chew_panel = _make_panel(Vector2(420, 62))
	_chew_panel.anchor_left = 0.5
	_chew_panel.anchor_right = 0.5
	_chew_panel.anchor_top = 1.0
	_chew_panel.anchor_bottom = 1.0
	_chew_panel.offset_left = -210
	_chew_panel.offset_right = 210
	_chew_panel.offset_top = -90
	_chew_panel.offset_bottom = -28
	_chew_panel.visible = false
	_hud_root.add_child(_chew_panel)

	var chew_box := VBoxContainer.new()
	chew_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_chew_panel.add_child(chew_box)

	_chew_label = Label.new()
	_chew_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chew_label.add_theme_font_size_override("font_size", 15)
	chew_box.add_child(_chew_label)

	_chew_bar = ProgressBar.new()
	_chew_bar.show_percentage = false
	_chew_bar.custom_minimum_size = Vector2(0, 16)
	chew_box.add_child(_chew_bar)


func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.06, 0.09, 0.55)
	_menu_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(center)

	var card := _make_panel(Vector2(690, 480))
	card.custom_minimum_size = Vector2(690, 480)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "RAT & CAT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	vb.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Asymmetric 3D Stealth & Chase  •  Map 1: The Kitchen (2:30)"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(0.82, 0.86, 0.94)
	subtitle.add_theme_font_size_override("font_size", 16)
	vb.add_child(subtitle)

	var cards_hb := HBoxContainer.new()
	cards_hb.add_theme_constant_override("separation", 18)
	cards_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cards_hb)

	# Rat Role Card
	_rat_btn = _make_role_card(
		"PLAY AS RAT",
		"Small, nimble prey.\n• Sprint: Shift / LB • Jump/Climb: Space / A\n• Squeeze: C / B • Chew Vent: E / X\n• Can climb ropes, curtains & stands!",
		Color(0.24, 0.58, 0.78)
	)
	_rat_btn.pressed.connect(func() -> void: role_selected.emit("rat"))
	cards_hb.add_child(_rat_btn)

	# Cat Role Card
	var cat_btn := _make_role_card(
		"PLAY AS CAT",
		"Fast, high-leaping hunter.\n• High Jump: Space / A (reaches shelves!)\n• Pounce: LMB / F / RB / RT\n• Sound Ping: Q / RMB / LB / Y",
		Color(0.82, 0.44, 0.18)
	)
	cat_btn.pressed.connect(func() -> void: role_selected.emit("cat"))
	cards_hb.add_child(cat_btn)

	var footer_hb := HBoxContainer.new()
	footer_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	footer_hb.add_theme_constant_override("separation", 16)
	vb.add_child(footer_hb)

	var controls := Label.new()
	controls.text = "PC: WASD+Mouse  •  Xbox: Sticks+Triggers  •  Android: Touch"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.modulate = Color(0.75, 0.78, 0.85)
	controls.add_theme_font_size_override("font_size", 13)
	footer_hb.add_child(controls)

	_touch_menu_btn = Button.new()
	_touch_menu_btn.text = "Touch Controls: Auto"
	_touch_menu_btn.custom_minimum_size = Vector2(200, 32)
	_touch_menu_btn.pressed.connect(func() -> void: touch_mode_cycled.emit())
	footer_hb.add_child(_touch_menu_btn)


func _build_pause_menu() -> void:
	_pause_root = Control.new()
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	add_child(_pause_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.04, 0.05, 0.08, 0.65)
	_pause_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(center)

	var card := _make_panel(Vector2(340, 300))
	card.custom_minimum_size = Vector2(340, 300)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)

	_resume_btn = Button.new()
	_resume_btn.text = "Resume"
	_resume_btn.custom_minimum_size = Vector2(220, 40)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vb.add_child(_resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Restart Round"
	restart_btn.custom_minimum_size = Vector2(220, 40)
	restart_btn.pressed.connect(func() -> void: rematch_requested.emit())
	vb.add_child(restart_btn)

	_touch_pause_btn = Button.new()
	_touch_pause_btn.text = "Touch Controls: Auto"
	_touch_pause_btn.custom_minimum_size = Vector2(220, 38)
	_touch_pause_btn.pressed.connect(func() -> void: touch_mode_cycled.emit())
	vb.add_child(_touch_pause_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.custom_minimum_size = Vector2(220, 40)
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	vb.add_child(menu_btn)


func _build_end_screen() -> void:
	_end_root = Control.new()
	_end_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_root.visible = false
	add_child(_end_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.04, 0.05, 0.08, 0.72)
	_end_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_root.add_child(center)

	var card := _make_panel(Vector2(480, 320))
	card.custom_minimum_size = Vector2(480, 320)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	_end_title_label = Label.new()
	_end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title_label.add_theme_font_size_override("font_size", 36)
	vb.add_child(_end_title_label)

	_end_subtitle_label = Label.new()
	_end_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_subtitle_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(_end_subtitle_label)

	_end_stats_label = Label.new()
	_end_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats_label.modulate = Color(0.82, 0.85, 0.90)
	_end_stats_label.add_theme_font_size_override("font_size", 15)
	vb.add_child(_end_stats_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vb.add_child(btn_row)

	_rematch_btn = Button.new()
	_rematch_btn.text = "Rematch"
	_rematch_btn.custom_minimum_size = Vector2(130, 42)
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(_rematch_btn)

	var swap_btn := Button.new()
	swap_btn.text = "Swap Role"
	swap_btn.custom_minimum_size = Vector2(130, 42)
	swap_btn.pressed.connect(func() -> void: swap_role_requested.emit())
	btn_row.add_child(swap_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Main Menu"
	menu_btn.custom_minimum_size = Vector2(130, 42)
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	btn_row.add_child(menu_btn)


func _make_panel(min_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.84)
	style.border_color = Color(0.32, 0.38, 0.48, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_role_card(title_text: String, body_text: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(260, 210)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.92)
	normal.border_color = accent
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate()
	hover.bg_color = Color(accent.r * 0.44, accent.g * 0.44, accent.b * 0.44, 0.98)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var focus_sb := hover.duplicate()
	focus_sb.border_color = Color(1.0, 0.95, 0.55)
	focus_sb.set_border_width_all(4)
	btn.add_theme_stylebox_override("focus", focus_sb)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var t := Label.new()
	t.text = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	t.modulate = accent.lightened(0.35)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)

	var b := Label.new()
	b.text = body_text
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 14)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(b)

	return btn
