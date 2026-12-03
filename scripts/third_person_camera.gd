class_name ThirdPersonCamera
extends Node3D

@export var spring_length: float = 3.0
@export var base_height: float = 0.55
@export var min_pitch_deg: float = -48.0
@export var max_pitch_deg: float = 28.0
@export var mouse_sensitivity: float = 0.0026
@export var touch_sensitivity: float = 0.0045
@export var stick_look_speed: float = 2.6

var yaw: float = 0.0
var pitch: float = -0.28
var input_reader: PlayerInput = null
var _target_height: float = 0.55
var _target_length: float = 3.0
var _active: bool = false
var _use_internal_cam: bool = true

var _spring_arm: SpringArm3D
var _camera: Camera3D


func _ready() -> void:
	_target_height = base_height
	_target_length = spring_length
	position.y = base_height

	_spring_arm = SpringArm3D.new()
	_spring_arm.collision_mask = 1
	_spring_arm.spring_length = spring_length
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	_spring_arm.shape = shape
	add_child(_spring_arm)

	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.near = 0.08
	_camera.far = 140.0
	_spring_arm.add_child(_camera)
	_apply_rotation()


func set_active(active: bool, use_internal_cam: bool = true) -> void:
	_active = active
	_use_internal_cam = use_internal_cam
	visible = active
	if _camera:
		_camera.current = active and use_internal_cam


func get_camera_global_transform() -> Transform3D:
	if _camera:
		return _camera.global_transform
	return global_transform


func set_rig_profile(height: float, length: float) -> void:
	_target_height = height
	_target_length = length


func reset_orientation(initial_yaw: float, initial_pitch: float = -0.26) -> void:
	yaw = initial_yaw
	pitch = clampf(initial_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()


func get_planar_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func get_look_direction() -> Vector3:
	return (-get_planar_basis().z).normalized()


func add_look_delta(delta_px: Vector2, custom_sensitivity: float = -1.0) -> void:
	if not _active:
		return
	var sens := touch_sensitivity if custom_sensitivity < 0.0 else custom_sensitivity
	yaw -= delta_px.x * sens
	pitch -= delta_px.y * sens
	pitch = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if input_reader != null and not input_reader.uses_mouse_look():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mm := event as InputEventMouseMotion
		add_look_delta(mm.relative, mouse_sensitivity)


func _process(delta: float) -> void:
	if not _active:
		return
	var look_vec := Vector2.ZERO
	if input_reader != null:
		look_vec = input_reader.get_look_stick()
	elif InputMap.has_action(&"look_left"):
		look_vec = Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down", 0.18)

	if look_vec.length() > 0.01:
		yaw -= look_vec.x * stick_look_speed * delta
		pitch -= look_vec.y * (stick_look_speed * 0.78) * delta
		pitch = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_apply_rotation()

	position.y = lerpf(position.y, _target_height, clampf(delta * 12.0, 0.0, 1.0))
	if _spring_arm:
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, _target_length, clampf(delta * 10.0, 0.0, 1.0))


func _apply_rotation() -> void:
	rotation = Vector3(pitch, yaw, 0.0)
