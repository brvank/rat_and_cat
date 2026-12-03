class_name TouchControls
extends CanvasLayer

signal pause_pressed

const JOY_MAX_RADIUS := 68.0
const JOY_DEADZONE := 0.14

var move_vec: Vector2 = Vector2.ZERO
var sprint_held: bool = false
var chew_held: bool = false

var _role: String = "rat"
var _squeeze_queued: bool = false
var _jump_queued: bool = false
var _pounce_queued: bool = false
var _ping_queued: bool = false

var _camera_ref: ThirdPersonCamera = null

# Active multi-touch pointer IDs (-1 = none)
var _joy_touch_id: int = -1
var _look_touch_id: int = -1
var _sprint_touch_id: int = -1
var _chew_touch_id: int = -1
var _squeeze_touch_id: int = -1
var _jump_touch_id: int = -1
var _pounce_touch_id: int = -1
var _ping_touch_id: int = -1
var _pause_touch_id: int = -1

var _joy_base_default: Vector2 = Vector2(145.0, 560.0)
var _joy_center: Vector2 = Vector2(145.0, 560.0)
var _joy_knob: Vector2 = Vector2(145.0, 560.0)

var _root: Control
var _joy_canvas: Control

var _btn_sprint: PanelContainer
var _btn_squeeze: PanelContainer
var _btn_chew: PanelContainer
var _btn_jump: PanelContainer
var _btn_pounce: PanelContainer
var _btn_ping: PanelContainer
var _btn_pause: PanelContainer

var _lbl_squeeze: Label
var _lbl_chew: Label
var _lbl_jump: Label
var _lbl_pounce: Label
var _lbl_ping: Label


func _ready() -> void:
	layer = 12
	_build_ui()
	visible = false
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func set_camera(cam: ThirdPersonCamera) -> void:
	_camera_ref = cam


func set_role(role: String) -> void:
	_role = role
	var is_rat := (role == "rat")
	_btn_sprint.visible = is_rat
	_btn_squeeze.visible = is_rat
	_btn_chew.visible = is_rat
	_btn_jump.visible = true
	_btn_pounce.visible = not is_rat
	_btn_ping.visible = not is_rat
	if _lbl_jump:
		_lbl_jump.text = "JUMP"
	reset_state()


func set_active(active: bool) -> void:
	visible = active
	if not active:
		reset_state()


func reset_state() -> void:
	_joy_touch_id = -1
	_look_touch_id = -1
	_sprint_touch_id = -1
	_chew_touch_id = -1
	_squeeze_touch_id = -1
	_jump_touch_id = -1
	_pounce_touch_id = -1
	_ping_touch_id = -1
	_pause_touch_id = -1

	move_vec = Vector2.ZERO
	sprint_held = false
	chew_held = false
	_squeeze_queued = false
	_jump_queued = false
	_pounce_queued = false
	_ping_queued = false

	_joy_center = _joy_base_default
	_joy_knob = _joy_base_default
	if _joy_canvas:
		_joy_canvas.queue_redraw()
	_refresh_button_visuals()


func consume_squeeze() -> bool:
	var val := _squeeze_queued
	_squeeze_queued = false
	return val


func consume_jump() -> bool:
	var val := _jump_queued
	_jump_queued = false
	return val


func consume_pounce() -> bool:
	var val := _pounce_queued
	_pounce_queued = false
	return val


func consume_ping() -> bool:
	var val := _ping_queued
	_ping_queued = false
	return val


func update_rat_state(is_squeezed: bool, can_chew: bool, is_chewing: bool, can_climb_now: bool = false, is_climbing: bool = false) -> void:
	if not visible or _role != "rat":
		return
	if _lbl_squeeze:
		_lbl_squeeze.text = "STAND" if is_squeezed else "HIDE"
	_set_btn_highlight(_btn_squeeze, is_squeezed, Color(0.24, 0.78, 0.94, 0.88))
	if _lbl_jump:
		if is_climbing:
			_lbl_jump.text = "HOP"
		elif can_climb_now:
			_lbl_jump.text = "CLIMB"
		else:
			_lbl_jump.text = "JUMP"
	_set_btn_highlight(_btn_jump, can_climb_now or is_climbing, Color(0.32, 0.84, 0.48, 0.88))
	if _btn_chew:
		_btn_chew.modulate.a = 1.0 if can_chew else 0.45
		_lbl_chew.text = "OPENING" if is_chewing else "OPEN"
		_set_btn_highlight(_btn_chew, can_chew, Color(0.98, 0.66, 0.20, 0.90))


func update_cat_state(pounce_cd: float, in_recovery: bool, ping_cd: float) -> void:
	if not visible or _role != "cat":
		return
	if _lbl_pounce:
		if in_recovery:
			_lbl_pounce.text = "TIRED"
		elif pounce_cd > 0.05:
			_lbl_pounce.text = "%.1fs" % pounce_cd
		else:
			_lbl_pounce.text = "DASH"
	_btn_pounce.modulate.a = 1.0 if (pounce_cd <= 0.05 and not in_recovery) else 0.52

	if _lbl_ping:
		_lbl_ping.text = "%.1fs" % ping_cd if ping_cd > 0.05 else "FIND"
	_btn_ping.modulate.a = 1.0 if ping_cd <= 0.05 else 0.52


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_pointer_down(st.index, st.position)
		else:
			_handle_pointer_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_handle_pointer_drag(sd.index, sd.position, sd.relative)
	elif not DisplayServer.is_touchscreen_available() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Desktop mouse preview fallback when user explicitly turns Touch Controls ON
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_handle_pointer_down(99, mb.position)
				else:
					_handle_pointer_up(99)
		elif event is InputEventMouseMotion and (_joy_touch_id == 99 or _look_touch_id == 99):
			var mm := event as InputEventMouseMotion
			_handle_pointer_drag(99, mm.position, mm.relative)


func _handle_pointer_down(idx: int, pos: Vector2) -> void:
	if _btn_pause.get_global_rect().has_point(pos):
		_pause_touch_id = idx
		_set_btn_pressed(_btn_pause, true)
		return

	if _btn_jump.visible and _btn_jump.get_global_rect().has_point(pos):
		_jump_touch_id = idx
		_jump_queued = true
		_set_btn_pressed(_btn_jump, true)
		return

	if _role == "rat":
		if _btn_sprint.visible and _btn_sprint.get_global_rect().has_point(pos):
			_sprint_touch_id = idx
			sprint_held = true
			_set_btn_pressed(_btn_sprint, true)
			return
		if _btn_squeeze.visible and _btn_squeeze.get_global_rect().has_point(pos):
			_squeeze_touch_id = idx
			_squeeze_queued = true
			_set_btn_pressed(_btn_squeeze, true)
			return
		if _btn_chew.visible and _btn_chew.get_global_rect().has_point(pos):
			_chew_touch_id = idx
			chew_held = true
			_set_btn_pressed(_btn_chew, true)
			return
	else:
		if _btn_pounce.visible and _btn_pounce.get_global_rect().has_point(pos):
			_pounce_touch_id = idx
			_pounce_queued = true
			_set_btn_pressed(_btn_pounce, true)
			return
		if _btn_ping.visible and _btn_ping.get_global_rect().has_point(pos):
			_ping_touch_id = idx
			_ping_queued = true
			_set_btn_pressed(_btn_ping, true)
			return

	var vp_size := get_viewport().get_visible_rect().size
	if pos.x < vp_size.x * 0.45 and pos.y > vp_size.y * 0.22 and _joy_touch_id == -1:
		_joy_touch_id = idx
		_joy_center = pos
		_joy_knob = pos
		move_vec = Vector2.ZERO
		_joy_canvas.queue_redraw()
	elif _look_touch_id == -1:
		_look_touch_id = idx


func _handle_pointer_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if idx == _joy_touch_id:
		var delta := pos - _joy_center
		if delta.length() > JOY_MAX_RADIUS:
			delta = delta.normalized() * JOY_MAX_RADIUS
		_joy_knob = _joy_center + delta
		var norm := delta / JOY_MAX_RADIUS
		if norm.length() < JOY_DEADZONE:
			move_vec = Vector2.ZERO
		else:
			var mag := (norm.length() - JOY_DEADZONE) / (1.0 - JOY_DEADZONE)
			move_vec = norm.normalized() * clampf(mag, 0.0, 1.0)
		_joy_canvas.queue_redraw()
	elif idx == _look_touch_id:
		if _camera_ref != null:
			_camera_ref.add_look_delta(rel)


func _handle_pointer_up(idx: int) -> void:
	if idx == _joy_touch_id:
		_joy_touch_id = -1
		move_vec = Vector2.ZERO
		_joy_center = _joy_base_default
		_joy_knob = _joy_base_default
		_joy_canvas.queue_redraw()
	elif idx == _look_touch_id:
		_look_touch_id = -1
	elif idx == _sprint_touch_id:
		_sprint_touch_id = -1
		sprint_held = false
		_set_btn_pressed(_btn_sprint, false)
	elif idx == _chew_touch_id:
		_chew_touch_id = -1
		chew_held = false
		_set_btn_pressed(_btn_chew, false)
	elif idx == _squeeze_touch_id:
		_squeeze_touch_id = -1
		_set_btn_pressed(_btn_squeeze, false)
	elif idx == _jump_touch_id:
		_jump_touch_id = -1
		_set_btn_pressed(_btn_jump, false)
	elif idx == _pounce_touch_id:
		_pounce_touch_id = -1
		_set_btn_pressed(_btn_pounce, false)
	elif idx == _ping_touch_id:
		_ping_touch_id = -1
		_set_btn_pressed(_btn_ping, false)
	elif idx == _pause_touch_id:
		_pause_touch_id = -1
		_set_btn_pressed(_btn_pause, false)
		pause_pressed.emit()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_joy_canvas = Control.new()
	_joy_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_canvas.draw.connect(_on_joy_draw)
	_root.add_child(_joy_canvas)

	# Pause button (top-right corner)
	var pause_pair := _make_touch_button("II", Vector2(68, 52), Color(0.18, 0.24, 0.42, 0.84), 22)
	_btn_pause = pause_pair[0]
	_btn_pause.anchor_left = 1.0
	_btn_pause.anchor_right = 1.0
	_btn_pause.offset_left = -86
	_btn_pause.offset_right = -18
	_btn_pause.offset_top = 56
	_btn_pause.offset_bottom = 108
	_root.add_child(_btn_pause)

	# Rat buttons (bottom-right cluster)
	var sprint_pair := _make_touch_button("RUN!", Vector2(118, 118), Color(0.20, 0.64, 0.88, 0.86), 20)
	_btn_sprint = sprint_pair[0]
	_place_bottom_right(_btn_sprint, 26, 26, 118, 118)
	_root.add_child(_btn_sprint)

	var squeeze_pair := _make_touch_button("HIDE", Vector2(102, 102), Color(0.32, 0.42, 0.72, 0.86), 18)
	_btn_squeeze = squeeze_pair[0]
	_lbl_squeeze = squeeze_pair[1]
	_place_bottom_right(_btn_squeeze, 164, 28, 102, 102)
	_root.add_child(_btn_squeeze)

	var chew_pair := _make_touch_button("OPEN", Vector2(102, 102), Color(0.88, 0.52, 0.16, 0.86), 18)
	_btn_chew = chew_pair[0]
	_lbl_chew = chew_pair[1]
	_place_bottom_right(_btn_chew, 32, 164, 102, 102)
	_root.add_child(_btn_chew)

	# Cat buttons (bottom-right cluster)
	var pounce_pair := _make_touch_button("DASH", Vector2(122, 122), Color(0.92, 0.38, 0.18, 0.88), 21)
	_btn_pounce = pounce_pair[0]
	_lbl_pounce = pounce_pair[1]
	_place_bottom_right(_btn_pounce, 26, 26, 122, 122)
	_root.add_child(_btn_pounce)

	var ping_pair := _make_touch_button("FIND", Vector2(102, 102), Color(0.22, 0.58, 0.88, 0.86), 19)
	_btn_ping = ping_pair[0]
	_lbl_ping = ping_pair[1]
	_place_bottom_right(_btn_ping, 166, 32, 102, 102)
	_root.add_child(_btn_ping)

	# Shared Jump / Climb button (consistent diagonal slot)
	var jump_pair := _make_touch_button("JUMP", Vector2(100, 100), Color(0.26, 0.72, 0.40, 0.88), 19)
	_btn_jump = jump_pair[0]
	_lbl_jump = jump_pair[1]
	_place_bottom_right(_btn_jump, 162, 156, 100, 100)
	_root.add_child(_btn_jump)


func _place_bottom_right(ctrl: Control, right_margin: float, bottom_margin: float, w: float, h: float) -> void:
	ctrl.anchor_left = 1.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_top = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_right = -right_margin
	ctrl.offset_left = -(right_margin + w)
	ctrl.offset_bottom = -bottom_margin
	ctrl.offset_top = -(bottom_margin + h)


func _make_touch_button(text_str: String, size: Vector2, bg_color: Color, font_sz: int) -> Array:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = size
	panel.pivot_offset = size * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_meta("base_color", bg_color)

	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = Color(1.0, 0.96, 0.68, 0.88)
	style.set_border_width_all(3)
	style.set_corner_radius_all(int(minf(size.x, size.y) * 0.5))
	panel.add_theme_stylebox_override("panel", style)

	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Comic Sans MS", "Fredoka", "Arial Rounded MT Bold", "Trebuchet MS", "Segoe UI", "sans-serif"])
	font.font_weight = 700
	font.oversampling = 2.0

	var lbl := Label.new()
	lbl.text = text_str
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.10, 0.22, 0.96))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)

	return [panel, lbl]


func _set_btn_pressed(panel: PanelContainer, is_down: bool) -> void:
	if panel == null:
		return
	var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	var base: Color = panel.get_meta("base_color", Color(0.3, 0.3, 0.3, 0.75))
	if style:
		style.bg_color = base.lightened(0.28) if is_down else base
	panel.scale = Vector2(0.93, 0.93) if is_down else Vector2.ONE


func _set_btn_highlight(panel: PanelContainer, highlighted: bool, hi_color: Color) -> void:
	if panel == null:
		return
	var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	var base: Color = panel.get_meta("base_color", Color(0.3, 0.3, 0.3, 0.75))
	if style:
		style.bg_color = hi_color if highlighted else base


func _refresh_button_visuals() -> void:
	for btn in [_btn_sprint, _btn_squeeze, _btn_chew, _btn_jump, _btn_pounce, _btn_ping, _btn_pause]:
		_set_btn_pressed(btn, false)


func _on_viewport_resized() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	_joy_base_default = Vector2(145.0, maxf(vp_size.y - 145.0, 220.0))
	if _joy_touch_id == -1:
		_joy_center = _joy_base_default
		_joy_knob = _joy_base_default
		if _joy_canvas:
			_joy_canvas.queue_redraw()


func _on_joy_draw() -> void:
	if not visible:
		return
	# Outer ring
	_joy_canvas.draw_circle(_joy_center, JOY_MAX_RADIUS, Color(0.10, 0.14, 0.20, 0.36))
	_joy_canvas.draw_arc(_joy_center, JOY_MAX_RADIUS, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.45), 2.5)
	# Inner thumb knob
	var knob_color := Color(0.42, 0.86, 1.0, 0.78) if _role == "rat" else Color(1.0, 0.65, 0.28, 0.78)
	_joy_canvas.draw_circle(_joy_knob, 28.0, knob_color)
	_joy_canvas.draw_arc(_joy_knob, 28.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.85), 2.0)
