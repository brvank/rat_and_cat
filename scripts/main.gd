class_name Main
extends Node3D

enum GameState { MENU, PLAYING, PAUSED, MATCH_END }

const ROUND_DURATION := 150.0 # 2:30 match length
const EXIT_AUTO_UNLOCK_TIME := 60.0 # Final 60s unlocks exit automatically

var _state: GameState = GameState.MENU
var _player_role: String = "rat"
var _time_left: float = ROUND_DURATION
var _menu_cam_angle: float = 0.0

var _kitchen: KitchenBuilder
var _hud: GameHUD
var _touch_controls: TouchControls
var _touch_mode: String = "auto" # "auto", "on", "off"
var _sfx: SoundFX
var _menu_camera: Camera3D
var _vfx_root: Node3D
var _actors_root: Node3D

var _rat: RatCharacter
var _cat: CatCharacter
var _cat_ai: CatAI
var _rat_ai: RatAI


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_input_actions()

	_sfx = SoundFX.new()
	_sfx.name = "SoundFX"
	add_child(_sfx)

	_kitchen = KitchenBuilder.new()
	_kitchen.name = "Kitchen"
	_kitchen.clutter_sound_ping.connect(_on_clutter_ping)
	_kitchen.platform_sound_ping.connect(_on_platform_sound_ping)
	add_child(_kitchen)

	_actors_root = Node3D.new()
	_actors_root.name = "ActorsRoot"
	add_child(_actors_root)

	_vfx_root = Node3D.new()
	_vfx_root.name = "VFXRoot"
	add_child(_vfx_root)

	_menu_camera = Camera3D.new()
	_menu_camera.name = "MenuCamera"
	_menu_camera.fov = 62.0
	_menu_camera.current = true
	add_child(_menu_camera)

	_hud = GameHUD.new()
	_hud.name = "GameHUD"
	_hud.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.role_selected.connect(_on_role_selected)
	_hud.resume_requested.connect(_on_resume_requested)
	_hud.rematch_requested.connect(_on_rematch_requested)
	_hud.swap_role_requested.connect(_on_swap_role_requested)
	_hud.menu_requested.connect(_on_menu_requested)
	_hud.touch_mode_cycled.connect(_on_touch_mode_cycled)
	add_child(_hud)

	_touch_controls = TouchControls.new()
	_touch_controls.name = "TouchControls"
	_touch_controls.pause_pressed.connect(func() -> void:
		if _state == GameState.PLAYING:
			_set_paused(true)
	)
	add_child(_touch_controls)

	_hud.set_touch_mode_label(_touch_mode)
	_enter_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if _state == GameState.PLAYING:
			_set_paused(true)
		elif _state == GameState.PAUSED:
			_set_paused(false)
	elif _state == GameState.PAUSED and event.is_action_pressed(&"ui_cancel"):
		_set_paused(false)


func _process(delta: float) -> void:
	if _state == GameState.MENU:
		_menu_cam_angle += delta * 0.16
		var cam_pos := Vector3(cos(_menu_cam_angle) * 11.5, 5.4, sin(_menu_cam_angle) * 10.0)
		_menu_camera.global_position = cam_pos
		_menu_camera.look_at(Vector3(0.0, 1.1, 0.0), Vector3.UP)
		return

	if _state != GameState.PLAYING:
		return

	_time_left = maxf(_time_left - delta, 0.0)

	# Auto-unlock the exit in the final 60 seconds
	if _time_left <= EXIT_AUTO_UNLOCK_TIME and not _kitchen.exit_vent.is_open:
		_kitchen.exit_vent.unlock(false)

	_hud.update_timer(_time_left, _kitchen.exit_vent.is_open, _kitchen.exit_vent.get_chew_ratio())
	if _player_role == "rat" and _rat != null:
		_hud.update_rat_hud(_rat, _kitchen.exit_vent)
		var can_chew := not _kitchen.exit_vent.is_open and _kitchen.exit_vent.rat_in_chew_zone
		_touch_controls.update_rat_state(_rat.is_squeezed, can_chew, _rat.is_chewing, _rat.can_climb(), _rat.is_climbing)
	elif _player_role == "cat" and _cat != null:
		_hud.update_cat_hud(_cat)
		_touch_controls.update_cat_state(_cat.pounce_cooldown_left, _cat.is_in_recovery(), _cat.sense_cooldown_left)

	if _time_left <= 0.0:
		_end_match(false, "TIME_EXPIRED")


func _enter_menu() -> void:
	get_tree().paused = false
	_state = GameState.MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _touch_controls:
		_touch_controls.set_active(false)
	_clear_match_entities()
	_menu_camera.current = true
	_hud.show_menu()


func _start_match(role: String) -> void:
	get_tree().paused = false
	_player_role = role
	_time_left = ROUND_DURATION
	_clear_match_entities()
	_kitchen.reset_round_props()

	# Wire exit signals cleanly (disconnect first if already connected)
	var vent := _kitchen.exit_vent
	if not vent.chew_noise_emitted.is_connected(_on_chew_noise):
		vent.chew_noise_emitted.connect(_on_chew_noise)
	if not vent.vent_unlocked.is_connected(_on_vent_unlocked):
		vent.vent_unlocked.connect(_on_vent_unlocked)
	if not vent.rat_escaped.is_connected(_on_rat_escaped):
		vent.rat_escaped.connect(_on_rat_escaped)

	_rat = RatCharacter.new()
	_rat.name = "Rat"
	_actors_root.add_child(_rat)
	_rat.touch_controls = _touch_controls
	_rat.configure(role == "rat", _kitchen.get_random_rat_spawn(), vent)
	_rat.sound_ping_emitted.connect(_on_sound_ping)

	_cat = CatCharacter.new()
	_cat.name = "Cat"
	_actors_root.add_child(_cat)
	_cat.touch_controls = _touch_controls
	_cat.configure(role == "cat", _kitchen.cat_spawn_point, _rat)
	_cat.rat_caught.connect(_on_rat_caught)
	_cat.pounce_started.connect(_on_cat_pounce_started)
	_cat.pounce_missed.connect(_on_cat_pounce_missed)
	_cat.active_sense_requested.connect(_on_cat_active_sense)

	if role == "rat":
		_cat_ai = CatAI.new()
		_cat_ai.name = "CatAI"
		_cat.add_child(_cat_ai)
		_cat_ai.setup(_cat, _rat, _kitchen.cat_patrol_points, _kitchen.cat_nav_map)
	else:
		_rat_ai = RatAI.new()
		_rat_ai.name = "RatAI"
		_rat.add_child(_rat_ai)
		_rat_ai.setup(_rat, _cat, vent, _kitchen.rat_cover_points, _kitchen.rat_nav_map)

	_menu_camera.current = false
	_rat.match_active = true
	_cat.match_active = true
	_state = GameState.PLAYING

	var touch_active := _is_touch_active()
	_hud.show_playing(role, touch_active)
	_sync_active_input_mode()

	if role == "rat":
		_hud.show_toast("REACH THE EAST VENT! Hide under furniture.", Color(0.45, 0.88, 1.0), 3.0)
	else:
		_hud.show_toast("HUNT THE RAT! Use Sound Ping to locate it.", Color(1.0, 0.70, 0.30), 3.0)


func _set_paused(paused: bool) -> void:
	if paused:
		_state = GameState.PAUSED
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _touch_controls:
			_touch_controls.set_active(false)
		_hud.show_pause(true)
	else:
		_state = GameState.PLAYING
		get_tree().paused = false
		_sync_active_input_mode()
		_hud.show_pause(false)


func _end_match(rat_won: bool, reason: String) -> void:
	if _state == GameState.MATCH_END:
		return
	_state = GameState.MATCH_END
	get_tree().paused = false
	if _rat:
		_rat.match_active = false
	if _cat:
		_cat.match_active = false
	if _touch_controls:
		_touch_controls.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var player_won := (rat_won and _player_role == "rat") or (not rat_won and _player_role == "cat")
	_sfx.play("win" if player_won else "lose")

	var title_text := ""
	var subtitle_text := ""
	match reason:
		"ESCAPED":
			title_text = "YOU ESCAPED!" if player_won else "THE RAT ESCAPED!"
			subtitle_text = "The Rat slipped safely through the Kitchen vent."
		"CAUGHT":
			title_text = "CAUGHT THE RAT!" if player_won else "CAPTURED!"
			subtitle_text = "The Cat caught the Rat in the Kitchen."
		_:
			title_text = "TIME'S UP — CAT WINS!" if player_won else "TIME'S UP!"
			subtitle_text = "The Rat failed to escape before 00:00."

	var elapsed := ROUND_DURATION - _time_left
	var mins_e := int(elapsed) / 60
	var secs_e := int(elapsed) % 60
	var role_str := "Rat" if _player_role == "rat" else "Cat"
	var stats_text := "Played as: %s   •   Match Duration: %02d:%02d" % [role_str, mins_e, secs_e]
	_hud.show_end_screen(player_won, title_text, subtitle_text, stats_text)


func _clear_match_entities() -> void:
	_rat_ai = null
	_cat_ai = null
	_rat = null
	_cat = null
	for child in _actors_root.get_children():
		_actors_root.remove_child(child)
		child.queue_free()
	for child in _vfx_root.get_children():
		_vfx_root.remove_child(child)
		child.queue_free()


func _spawn_ping_vfx(world_pos: Vector3, radius: float, color: Color, duration: float = 1.6) -> void:
	var vfx := SoundPingVFX.new()
	vfx.position = Vector3(world_pos.x, 0.02, world_pos.z)
	vfx.setup(radius, color, duration)
	_vfx_root.add_child(vfx)


func _on_sound_ping(world_pos: Vector3, radius: float, intensity: float, source_tag: String) -> void:
	if _state != GameState.PLAYING:
		return
	var color := Color(1.0, 0.42, 0.16, 0.85) if _player_role == "cat" else Color(0.38, 0.86, 1.0, 0.45)
	_spawn_ping_vfx(world_pos, radius, color, 1.45)
	if source_tag != "sprint":
		_sfx.play("ping", -4.0, 1.05)

	if _cat_ai != null and _cat != null:
		var dist := _cat.global_position.distance_to(world_pos)
		if dist <= radius * 2.6:
			_cat_ai.on_sound_ping(world_pos, radius, intensity)

	if _player_role == "cat" and _cat != null:
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction(_format_ping_direction(_cat.global_position, world_pos, fwd))


func _on_clutter_ping(world_pos: Vector3, radius: float) -> void:
	if _state != GameState.PLAYING:
		return
	_sfx.play("clutter", -2.0, randf_range(0.92, 1.12))
	_on_sound_ping(world_pos, radius, 0.9, "clutter")
	if _player_role == "cat":
		_hud.show_toast("CLUTTER KNOCKED OVER!", Color(1.0, 0.65, 0.25), 1.8)


func _on_platform_sound_ping(world_pos: Vector3, radius: float, kind: String) -> void:
	if _state != GameState.PLAYING:
		return
	if kind == "bounce":
		_sfx.play("bounce", -2.0, randf_range(0.95, 1.12))
		_on_sound_ping(world_pos, radius, 0.85, "bounce")
	else:
		_sfx.play("clutter", -2.0, 0.85)
		_on_sound_ping(world_pos, radius, 0.75, "seesaw")


func _on_chew_noise(world_pos: Vector3, radius: float) -> void:
	if _state != GameState.PLAYING:
		return
	_sfx.play("chew", -3.0, randf_range(0.88, 1.15))
	_spawn_ping_vfx(world_pos, radius, Color(1.0, 0.24, 0.20, 0.90), 1.75)
	if _cat_ai != null:
		_cat_ai.on_sound_ping(world_pos, radius, 1.0)
	if _player_role == "cat" and _cat != null:
		_hud.show_toast("VENT CHEWING HEARD AT EAST WALL!", Color(1.0, 0.35, 0.28), 2.0)
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction(_format_ping_direction(_cat.global_position, world_pos, fwd))


func _on_cat_active_sense(cat_pos: Vector3) -> void:
	if _state != GameState.PLAYING or _rat == null:
		return
	_sfx.play("ping", 0.0, 0.92)
	var noise := _rat.get_noise_level()
	var err_min := 2.8
	var err_max := 5.5
	var ring_radius := 7.6
	if noise >= 0.75:
		err_min = 0.6
		err_max = 1.8
		ring_radius = 4.2
	elif noise >= 0.30:
		err_min = 1.6
		err_max = 3.6
		ring_radius = 5.8

	var angle := randf() * TAU
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * randf_range(err_min, err_max)
	var est_pos := _rat.global_position + offset
	est_pos.x = clampf(est_pos.x, -13.2, 13.2)
	est_pos.z = clampf(est_pos.z, -11.2, 11.2)

	_spawn_ping_vfx(est_pos, ring_radius, Color(0.45, 0.85, 1.0, 0.88), 2.1)
	if _cat_ai != null:
		_cat_ai.on_sound_ping(est_pos, ring_radius, 0.7)
	if _player_role == "cat":
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction("SENSE " + _format_ping_direction(cat_pos, est_pos, fwd), 2.8)


func _on_vent_unlocked(by_chewing: bool) -> void:
	if _state != GameState.PLAYING:
		return
	_sfx.play("unlock")
	if _cat_ai != null:
		_cat_ai.exit_is_open = true
	if by_chewing:
		_hud.show_toast("VENT CHEWED OPEN! EXIT IS ACTIVE!", Color(0.35, 0.96, 0.48), 3.0)
	else:
		_hud.show_toast("FINAL 60s — EXIT VENT UNLOCKED!", Color(0.35, 0.96, 0.48), 3.0)


func _on_rat_escaped() -> void:
	_end_match(true, "ESCAPED")


func _on_rat_caught() -> void:
	_end_match(false, "CAUGHT")


func _on_cat_pounce_started() -> void:
	_sfx.play("pounce")


func _on_cat_pounce_missed() -> void:
	_sfx.play("miss")
	if _player_role == "cat":
		_hud.show_toast("POUNCE MISSED — RECOVERY LOCK!", Color(1.0, 0.45, 0.30), 1.0)


func _on_role_selected(role: String) -> void:
	_start_match(role)


func _on_resume_requested() -> void:
	_set_paused(false)


func _on_rematch_requested() -> void:
	_start_match(_player_role)


func _on_swap_role_requested() -> void:
	var next_role := "cat" if _player_role == "rat" else "rat"
	_start_match(next_role)


func _on_menu_requested() -> void:
	_enter_menu()


func _on_touch_mode_cycled() -> void:
	match _touch_mode:
		"auto":
			_touch_mode = "on"
		"on":
			_touch_mode = "off"
		_:
			_touch_mode = "auto"
	_hud.set_touch_mode_label(_touch_mode)
	if _state == GameState.PLAYING or _state == GameState.PAUSED:
		_hud.set_touch_hud_layout(_is_touch_active())


func _is_touch_active() -> bool:
	if _touch_mode == "on":
		return true
	if _touch_mode == "off":
		return false
	return OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()


func _sync_active_input_mode() -> void:
	var touch_active := _is_touch_active()
	_hud.set_touch_hud_layout(touch_active)
	if _touch_controls:
		_touch_controls.set_role(_player_role)
		var cam := _rat.camera_rig if _player_role == "rat" and _rat != null else (_cat.camera_rig if _cat != null else null)
		_touch_controls.set_camera(cam)
		_touch_controls.set_active(touch_active)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch_active else Input.MOUSE_MODE_CAPTURED


func _format_ping_direction(from_pos: Vector3, to_pos: Vector3, forward_dir: Vector3) -> String:
	var to_target := Vector3(to_pos.x - from_pos.x, 0.0, to_pos.z - from_pos.z)
	var dist := int(roundf(to_target.length()))
	if dist <= 1:
		return "PING: Right Nearby!"
	var dir := to_target.normalized()
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var f_dot := fwd.dot(dir)
	var r_dot := right.dot(dir)

	var label := ""
	if f_dot > 0.5:
		label = "Ahead"
	elif f_dot < -0.5:
		label = "Behind"

	if r_dot > 0.45:
		label = (label + "-Right") if not label.is_empty() else "Right"
	elif r_dot < -0.45:
		label = (label + "-Left") if not label.is_empty() else "Left"

	if label.is_empty():
		label = "Ahead"
	return "PING: %s (~%dm)" % [label, dist]


func _ensure_input_actions() -> void:
	# Movement (Keyboard + Xbox Left Stick + D-Pad)
	_add_key_action(&"move_forward", [KEY_W, KEY_UP])
	_add_joy_button_action(&"move_forward", [JOY_BUTTON_DPAD_UP])
	_add_joy_axis_action(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)

	_add_key_action(&"move_backward", [KEY_S, KEY_DOWN])
	_add_joy_button_action(&"move_backward", [JOY_BUTTON_DPAD_DOWN])
	_add_joy_axis_action(&"move_backward", JOY_AXIS_LEFT_Y, 1.0)

	_add_key_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_joy_button_action(&"move_left", [JOY_BUTTON_DPAD_LEFT])
	_add_joy_axis_action(&"move_left", JOY_AXIS_LEFT_X, -1.0)

	_add_key_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_joy_button_action(&"move_right", [JOY_BUTTON_DPAD_RIGHT])
	_add_joy_axis_action(&"move_right", JOY_AXIS_LEFT_X, 1.0)

	# Camera Look (Xbox Right Stick)
	_add_joy_axis_action(&"look_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_joy_axis_action(&"look_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_joy_axis_action(&"look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_joy_axis_action(&"look_down", JOY_AXIS_RIGHT_Y, 1.0)

	# Jump (Both roles: Space / Xbox A)
	_add_key_action(&"jump", [KEY_SPACE])
	_add_joy_button_action(&"jump", [JOY_BUTTON_A])

	# Rat Abilities (Keyboard + Xbox LB / LT / B / RS / X)
	_add_key_action(&"sprint", [KEY_SHIFT])
	_add_joy_button_action(&"sprint", [JOY_BUTTON_LEFT_SHOULDER])
	_add_joy_axis_action(&"sprint", JOY_AXIS_TRIGGER_LEFT, 1.0)

	_add_key_action(&"squeeze", [KEY_C, KEY_CTRL])
	_add_joy_button_action(&"squeeze", [JOY_BUTTON_B, JOY_BUTTON_RIGHT_STICK])

	_add_key_action(&"interact", [KEY_E])
	_add_joy_button_action(&"interact", [JOY_BUTTON_X])

	# Cat Abilities (Keyboard F + Xbox RB / RT / LB / LT / Y; Mouse handled in CatCharacter)
	_add_key_action(&"pounce", [KEY_F])
	_add_joy_button_action(&"pounce", [JOY_BUTTON_RIGHT_SHOULDER])
	_add_joy_axis_action(&"pounce", JOY_AXIS_TRIGGER_RIGHT, 1.0)

	_add_key_action(&"sound_ping", [KEY_Q])
	_add_joy_button_action(&"sound_ping", [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_Y])
	_add_joy_axis_action(&"sound_ping", JOY_AXIS_TRIGGER_LEFT, 1.0)

	# System (Esc + Xbox Start)
	_add_key_action(&"pause", [KEY_ESCAPE])
	_add_joy_button_action(&"pause", [JOY_BUTTON_START])


func _add_key_action(action_name: StringName, keys: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.keycode = k as Key
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)


func _add_joy_button_action(action_name: StringName, buttons: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for b in buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b as JoyButton
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)


func _add_joy_axis_action(action_name: StringName, axis: JoyAxis, axis_val: float) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = axis_val
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)
