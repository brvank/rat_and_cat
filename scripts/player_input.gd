class_name PlayerInput
extends RefCounted

const STICK_DEADZONE := 0.18
const TRIGGER_THRESHOLD := 0.35

var player_slot: int = 1
var is_coop: bool = false
var _prev_pressed: Dictionary = {}


func reset() -> void:
	_prev_pressed.clear()


func get_joypad_device() -> int:
	if not is_coop:
		var pads := Input.get_connected_joypads()
		return pads[0] if not pads.is_empty() else -1

	var pads := Input.get_connected_joypads()
	if pads.size() >= 2:
		return pads[0] if player_slot == 1 else pads[1]
	elif pads.size() == 1:
		# 1 controller + 1 keyboard: P1 gets Keyboard/Mouse, P2 gets the controller
		return -1 if player_slot == 1 else pads[0]
	return -1


func uses_mouse_look() -> bool:
	return player_slot == 1


func get_move_vector(touch: TouchControls = null) -> Vector2:
	if not is_coop:
		var v := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward", STICK_DEADZONE)
		if touch != null and touch.visible and touch.move_vec.length() > 0.01:
			return touch.move_vec
		return v

	var kb_vec := Vector2.ZERO
	if player_slot == 1:
		kb_vec = Vector2(
			Input.get_action_strength(&"p1_move_right") - Input.get_action_strength(&"p1_move_left"),
			Input.get_action_strength(&"p1_move_backward") - Input.get_action_strength(&"p1_move_forward")
		)
	else:
		kb_vec = Vector2(
			Input.get_action_strength(&"p2_move_right") - Input.get_action_strength(&"p2_move_left"),
			Input.get_action_strength(&"p2_move_backward") - Input.get_action_strength(&"p2_move_forward")
		)

	var joy_vec := Vector2.ZERO
	var dev := get_joypad_device()
	if dev >= 0:
		var lx := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
		var ly := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
		var raw := Vector2(lx, ly)
		if raw.length() > STICK_DEADZONE:
			var mag := clampf((raw.length() - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
			joy_vec = raw.normalized() * mag
		# D-pad fallback
		if joy_vec.length() < 0.05:
			var dx := (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT) else 0.0) - (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT) else 0.0)
			var dy := (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN) else 0.0) - (1.0 if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP) else 0.0)
			joy_vec = Vector2(dx, dy)

	var combined := kb_vec + joy_vec
	if combined.length() > 1.0:
		combined = combined.normalized()
	if player_slot == 1 and touch != null and touch.visible and touch.move_vec.length() > 0.01:
		return touch.move_vec
	return combined


func get_look_stick() -> Vector2:
	var vec := Vector2.ZERO
	if not is_coop:
		if InputMap.has_action(&"look_left"):
			vec = Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down", STICK_DEADZONE)
		return vec

	if player_slot == 2:
		var yaw_kb := (1.0 if Input.is_key_pressed(KEY_O) else 0.0) - (1.0 if Input.is_key_pressed(KEY_U) else 0.0)
		vec.x += yaw_kb * 0.85

	var dev := get_joypad_device()
	if dev >= 0:
		var rx := Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
		var raw := Vector2(rx, ry)
		if raw.length() > STICK_DEADZONE:
			var mag := clampf((raw.length() - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
			vec += raw.normalized() * mag
	return vec


func is_pressed(action_key: String) -> bool:
	if not is_coop:
		return Input.is_action_pressed(StringName(action_key))

	var kb_down := false
	if player_slot == 1:
		var p1_act := StringName("p1_" + action_key)
		if InputMap.has_action(p1_act):
			kb_down = Input.is_action_pressed(p1_act)
	else:
		var p2_act := StringName("p2_" + action_key)
		if InputMap.has_action(p2_act):
			kb_down = Input.is_action_pressed(p2_act)

	if kb_down:
		return true

	var dev := get_joypad_device()
	if dev < 0:
		return false
	return _is_joy_action_down(dev, action_key)


func is_just_pressed(action_key: String) -> bool:
	var now_down := is_pressed(action_key)
	var was_down := bool(_prev_pressed.get(action_key, false))
	_prev_pressed[action_key] = now_down
	return now_down and not was_down


func _is_joy_action_down(dev: int, action_key: String) -> bool:
	match action_key:
		"jump":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_A)
		"sprint":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER) or Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_THRESHOLD
		"squeeze":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_B) or Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_STICK)
		"interact":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_X)
		"pounce":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_THRESHOLD
		"sound_ping":
			return Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER) or Input.is_joy_button_pressed(dev, JOY_BUTTON_Y) or Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) > TRIGGER_THRESHOLD
	return false
