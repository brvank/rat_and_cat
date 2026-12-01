class_name CatCharacter
extends CharacterBody3D

signal rat_caught
signal rat_caught_target(rat: RatCharacter)
signal pounce_started
signal pounce_missed
signal active_sense_requested(cat_pos: Vector3)
signal stepped(world_pos: Vector3, is_running: bool)
signal jumped(world_pos: Vector3)
signal landed(world_pos: Vector3)

enum PounceState { READY, WINDUP, LUNGING, RECOVERY }

const PATROL_SPEED := 5.4
const CHASE_SPEED := 7.3
const POUNCE_SPEED := 14.5
const RECOVERY_SPEED := 1.4
const JUMP_VELOCITY := 10.6
const JUMP_LONG_BOOST := 1.24
const GRAVITY := 18.0

const POUNCE_WINDUP_TIME := 0.12
const POUNCE_LUNGE_TIME := 0.38
const POUNCE_RECOVERY_TIME := 0.95
const POUNCE_COOLDOWN := 2.6
const SENSE_COOLDOWN := 4.0

var is_player: bool = false
var is_remote_puppet: bool = false
var is_authoritative_server: bool = true
var player_slot: int = 1
var is_coop: bool = false
var match_active: bool = false
var is_chasing_ai: bool = false
var is_camp_exhausted: bool = false

@export_group("Character Model & Animation")
@export var custom_model_scene: PackedScene
@export var custom_model_path: String = ""
@export var animation_overrides: Dictionary = {}

var pounce_state: PounceState = PounceState.READY
var pounce_cooldown_left: float = 0.0
var sense_cooldown_left: float = 0.0
var camera_rig: ThirdPersonCamera
var touch_controls: TouchControls = null
var input_reader: PlayerInput = PlayerInput.new()
var animator: CharacterAnimator

var _state_timer: float = 0.0
var _pounce_dir: Vector3 = Vector3.FORWARD
var _facing_yaw: float = 0.0
var _queued_pounce: bool = false
var _queued_sense: bool = false
var _step_timer: float = 0.0
var _was_on_floor: bool = true
var _rat_refs: Array[RatCharacter] = []
var _visual_root: Node3D
var _body_node: Node3D
var _fur_mat: StandardMaterial3D
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_anim_state: String = "idle"
var _net_anim_params: Dictionary = {}
var _has_net_state: bool = false


func _ready() -> void:
	add_to_group(&"cat")
	collision_layer = 4
	collision_mask = 1 | 2 # World and Rat (clutter scatters via sensor without stopping Cat)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.54
	shape.height = 1.16
	col.shape = shape
	col.position.y = 0.58
	add_child(col)

	_build_visual_mesh()

	animator = CharacterAnimator.new()
	animator.name = "CharacterAnimator"
	animator.walk_reference_speed = PATROL_SPEED
	animator.run_reference_speed = CHASE_SPEED
	add_child(animator)
	animator.configure(_visual_root, _body_node, false, animation_overrides)

	camera_rig = ThirdPersonCamera.new()
	camera_rig.name = "CameraRig"
	camera_rig.base_height = 1.05
	camera_rig.spring_length = 4.2
	camera_rig.min_pitch_deg = -50.0
	camera_rig.max_pitch_deg = 25.0
	camera_rig.input_reader = input_reader
	add_child(camera_rig)
	camera_rig.set_active(is_player)


func configure(player_controlled: bool, spawn_pos: Vector3, rats: Array, p_slot: int = 1, p_coop: bool = false) -> void:
	is_player = player_controlled
	is_remote_puppet = false
	is_authoritative_server = true
	_has_net_state = false
	player_slot = p_slot
	is_coop = p_coop
	input_reader.player_slot = p_slot
	input_reader.is_coop = p_coop
	input_reader.reset()

	_rat_refs.assign(rats)
	global_position = spawn_pos
	velocity = Vector3.ZERO
	pounce_state = PounceState.READY
	pounce_cooldown_left = 0.0
	sense_cooldown_left = 0.0
	_state_timer = 0.0
	is_chasing_ai = false
	is_camp_exhausted = false
	_step_timer = 0.0
	_was_on_floor = true
	if _fur_mat:
		_fur_mat.albedo_color = Color(0.32, 0.36, 0.46) if p_slot == 2 else Color(0.86, 0.45, 0.16)

	_facing_yaw = PI * 0.5
	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if camera_rig:
		camera_rig.set_active(is_player, not is_coop)
		camera_rig.reset_orientation(_facing_yaw, -0.26)


func is_in_recovery() -> bool:
	return pounce_state == PounceState.RECOVERY


func is_pouncing() -> bool:
	return pounce_state == PounceState.WINDUP or pounce_state == PounceState.LUNGING


func get_facing_direction() -> Vector3:
	return Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()


func get_facing_yaw() -> float:
	return _facing_yaw


func get_network_state() -> Dictionary:
	var lunge_phase := "lunge"
	if pounce_state == PounceState.WINDUP:
		lunge_phase = "windup"
	elif pounce_state == PounceState.RECOVERY:
		lunge_phase = "recovery"
	return {
		"pounce_state": int(pounce_state),
		"pounce_cd": pounce_cooldown_left,
		"sense_cd": sense_cooldown_left,
		"anim_state": animator.current_state_name if animator != null else "idle",
		"lunge_phase": lunge_phase,
	}


func apply_network_state(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if not _has_net_state or global_position.distance_to(pos) > 4.0:
		global_position = pos
	_net_target_pos = pos
	_net_target_vel = vel
	_net_target_yaw = yaw
	_has_net_state = true

	pounce_state = int(state.get("pounce_state", int(PounceState.READY))) as PounceState
	pounce_cooldown_left = float(state.get("pounce_cd", pounce_cooldown_left))
	sense_cooldown_left = float(state.get("sense_cd", sense_cooldown_left))
	_net_anim_state = str(state.get("anim_state", "idle"))
	_net_anim_params = {
		"horiz_speed": Vector2(vel.x, vel.z).length(),
		"lunge_phase": str(state.get("lunge_phase", "lunge")),
	}


func _unhandled_input(event: InputEvent) -> void:
	if not is_player or not match_active:
		return
	if not input_reader.uses_mouse_look():
		return
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_queued_pounce = true
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_queued_sense = true


func _physics_process(delta: float) -> void:
	if not match_active:
		return
	if is_remote_puppet:
		if _has_net_state:
			global_position = global_position.lerp(_net_target_pos, clampf(delta * 20.0, 0.0, 1.0))
			velocity = _net_target_vel
			_facing_yaw = lerp_angle(_facing_yaw, _net_target_yaw, clampf(delta * 20.0, 0.0, 1.0))
			if _visual_root:
				_visual_root.rotation.y = _facing_yaw
		if animator:
			animator.update_animation(delta, _net_anim_state, _net_anim_params)
		if is_authoritative_server:
			_check_rat_catch()
		return
	if not is_player:
		return

	var touch_ref := touch_controls if player_slot == 1 else null
	var input_vec := input_reader.get_move_vector(touch_ref)
	var basis := camera_rig.get_planar_basis()
	var move_dir := basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0
	var mag := clampf(input_vec.length(), 0.0, 1.0)
	if move_dir.length() > 0.001:
		move_dir = move_dir.normalized() * mag

	var wants_pounce := _queued_pounce or input_reader.is_just_pressed("pounce") or (touch_ref != null and touch_ref.visible and touch_ref.consume_pounce())
	var wants_sense := _queued_sense or input_reader.is_just_pressed("sound_ping") or (touch_ref != null and touch_ref.visible and touch_ref.consume_ping())
	var wants_jump := input_reader.is_just_pressed("jump") or (touch_ref != null and touch_ref.visible and touch_ref.consume_jump())
	_queued_pounce = false
	_queued_sense = false
	var pounce_aim := camera_rig.get_look_direction()

	drive_input(move_dir, wants_pounce, pounce_aim, wants_sense, delta, wants_jump)


func drive_input(
	move_dir: Vector3,
	wants_pounce: bool,
	pounce_aim: Vector3,
	wants_sense: bool,
	delta: float,
	wants_jump: bool = false
) -> void:
	if pounce_cooldown_left > 0.0:
		pounce_cooldown_left = maxf(pounce_cooldown_left - delta, 0.0)
	if sense_cooldown_left > 0.0:
		sense_cooldown_left = maxf(sense_cooldown_left - delta, 0.0)

	# Active Sound Ping Sense
	if wants_sense and sense_cooldown_left <= 0.0:
		sense_cooldown_left = SENSE_COOLDOWN
		active_sense_requested.emit(global_position)

	# Trigger Pounce
	if wants_pounce and pounce_state == PounceState.READY and pounce_cooldown_left <= 0.0:
		pounce_state = PounceState.WINDUP
		_state_timer = POUNCE_WINDUP_TIME
		pounce_cooldown_left = POUNCE_COOLDOWN
		var aim := Vector3(pounce_aim.x, 0.0, pounce_aim.z)
		if aim.length() > 0.05:
			_pounce_dir = aim.normalized()
		else:
			_pounce_dir = Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()
		_facing_yaw = atan2(-_pounce_dir.x, -_pounce_dir.z)
		pounce_started.emit()

	# State machine for movement & pounce
	var horiz_vel := Vector3.ZERO
	match pounce_state:
		PounceState.READY:
			var speed := CHASE_SPEED if (is_player or is_chasing_ai) else PATROL_SPEED
			if is_camp_exhausted:
				speed *= 0.68
			horiz_vel = move_dir * speed
		PounceState.WINDUP:
			_state_timer -= delta
			horiz_vel = Vector3.ZERO
			if _state_timer <= 0.0:
				pounce_state = PounceState.LUNGING
				_state_timer = POUNCE_LUNGE_TIME
		PounceState.LUNGING:
			_state_timer -= delta
			horiz_vel = _pounce_dir * POUNCE_SPEED
			if _state_timer <= 0.0:
				pounce_state = PounceState.RECOVERY
				_state_timer = POUNCE_RECOVERY_TIME
				pounce_missed.emit()
		PounceState.RECOVERY:
			_state_timer -= delta
			horiz_vel = move_dir * RECOVERY_SPEED
			if _state_timer <= 0.0:
				pounce_state = PounceState.READY

	var speed_mult := 1.0 if is_on_floor() else JUMP_LONG_BOOST
	var accel := 22.0 if pounce_state == PounceState.LUNGING else (14.0 if is_on_floor() else 6.5)
	velocity.x = lerpf(velocity.x, horiz_vel.x * speed_mult, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, horiz_vel.z * speed_mult, clampf(delta * accel, 0.0, 1.0))

	var was_on_floor_pre := is_on_floor()
	var did_jump := false
	if was_on_floor_pre:
		if velocity.y < 0.0:
			velocity.y = 0.0
		if wants_jump and pounce_state == PounceState.READY:
			velocity.y = JUMP_VELOCITY
			did_jump = true
	else:
		velocity.y -= GRAVITY * delta

	floor_snap_length = 0.25 if velocity.y <= 0.05 else 0.0
	move_and_slide()

	if did_jump:
		jumped.emit(global_position)
	elif not _was_on_floor and is_on_floor():
		landed.emit(global_position)
	_was_on_floor = is_on_floor()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var is_running := (is_player or is_chasing_ai) and horiz_speed > 5.0
	if is_on_floor() and pounce_state == PounceState.READY and horiz_speed > 0.65:
		var step_interval := 0.22 if is_running else 0.34
		_step_timer += delta
		if _step_timer >= step_interval:
			_step_timer = 0.0
			stepped.emit(global_position, is_running)
	else:
		_step_timer = 0.14

	# Visual orientation & character animation
	if pounce_state == PounceState.READY or pounce_state == PounceState.RECOVERY:
		if move_dir.length() > 0.05:
			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			_facing_yaw = lerp_angle(_facing_yaw, target_yaw, clampf(delta * 11.0, 0.0, 1.0))

	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if animator:
		var anim_state := "idle"
		var lunge_phase := "lunge"
		if pounce_state != PounceState.READY:
			anim_state = "lunge"
			match pounce_state:
				PounceState.WINDUP:
					lunge_phase = "windup"
				PounceState.RECOVERY:
					lunge_phase = "recovery"
				_:
					lunge_phase = "lunge"
		elif not is_on_floor():
			anim_state = "jumping"
		elif is_running:
			anim_state = "running"
		elif horiz_speed > 0.4:
			anim_state = "walking"
		animator.update_animation(delta, anim_state, {
			"horiz_speed": horiz_speed,
			"lunge_phase": lunge_phase,
		})

	if is_authoritative_server:
		_check_rat_catch()


func _check_rat_catch() -> void:
	var catch_radius := 1.18 if pounce_state == PounceState.LUNGING else 0.84
	var space := get_world_3d().direct_space_state
	var from_pt := global_position + Vector3(0.0, 0.30, 0.0)

	for r in _rat_refs:
		if r == null or not is_instance_valid(r) or r.is_trapped:
			continue
		var rat_pos := r.global_position
		var flat_dist := Vector2(global_position.x - rat_pos.x, global_position.z - rat_pos.z).length()
		if flat_dist > catch_radius or absf(global_position.y - rat_pos.y) > 1.2:
			continue
		var to_pt := rat_pos + Vector3(0.0, 0.20, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
		if space.intersect_ray(query).is_empty():
			rat_caught_target.emit(r)
			rat_caught.emit()
			return


func _build_visual_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom_rig := AssetLibrary.instantiate_character_model("cat", custom_model_scene, custom_model_path)
	if custom_rig != null:
		custom_rig.name = "CustomCatModel"
		_visual_root.add_child(custom_rig)
		_body_node = custom_rig
		return

	_body_node = Node3D.new()
	_body_node.name = "BodyPose"
	_visual_root.add_child(_body_node)

	_fur_mat = StandardMaterial3D.new()
	_fur_mat.albedo_color = Color(0.86, 0.45, 0.16)
	_fur_mat.roughness = 0.65

	var belly_mat := StandardMaterial3D.new()
	belly_mat.albedo_color = Color(0.95, 0.82, 0.65)
	belly_mat.roughness = 0.72

	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = Color(0.85, 0.16, 0.22)
	collar_mat.roughness = 0.4

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.75, 0.98, 0.25)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(0.65, 0.95, 0.15)
	eye_mat.emission_energy_multiplier = 1.6

	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.22, 0.12, 0.12)

	# Torso (cuboid)
	var torso := MeshInstance3D.new()
	torso.name = "Torso"
	var torso_box := BoxMesh.new()
	torso_box.size = Vector3(0.58, 0.46, 0.94)
	torso.mesh = torso_box
	torso.position = Vector3(0.0, 0.52, 0.08)
	torso.material_override = _fur_mat
	_body_node.add_child(torso)

	# Chest patch
	var chest := MeshInstance3D.new()
	var chest_sph := SphereMesh.new()
	chest_sph.radius = 0.23
	chest_sph.height = 0.46
	chest.mesh = chest_sph
	chest.position = Vector3(0.0, 0.48, -0.32)
	chest.material_override = belly_mat
	_body_node.add_child(chest)

	# 4 Legs (cylinders)
	var leg_offsets := [
		Vector3(-0.20, 0.20, -0.26),
		Vector3(0.20, 0.20, -0.26),
		Vector3(-0.20, 0.20, 0.40),
		Vector3(0.20, 0.20, 0.40),
	]
	for i in leg_offsets.size():
		var leg := MeshInstance3D.new()
		leg.name = "Leg%d" % i
		var leg_cyl := CylinderMesh.new()
		leg_cyl.top_radius = 0.085
		leg_cyl.bottom_radius = 0.075
		leg_cyl.height = 0.40
		leg.mesh = leg_cyl
		leg.position = leg_offsets[i]
		leg.material_override = _fur_mat
		_body_node.add_child(leg)

	# Collar
	var collar := MeshInstance3D.new()
	var collar_cyl := CylinderMesh.new()
	collar_cyl.top_radius = 0.22
	collar_cyl.bottom_radius = 0.24
	collar_cyl.height = 0.10
	collar.mesh = collar_cyl
	collar.position = Vector3(0.0, 0.66, -0.36)
	collar.rotation.x = deg_to_rad(30.0)
	collar.material_override = collar_mat
	_body_node.add_child(collar)

	# Head group (Head + Nose + Ears + Eyes)
	var head_grp := Node3D.new()
	head_grp.name = "Head"
	head_grp.position = Vector3(0.0, 0.80, -0.48)
	_body_node.add_child(head_grp)

	var head := MeshInstance3D.new()
	var head_sph := SphereMesh.new()
	head_sph.radius = 0.27
	head_sph.height = 0.52
	head.mesh = head_sph
	head.material_override = _fur_mat
	head_grp.add_child(head)

	# Nose
	var nose := MeshInstance3D.new()
	var nose_sph := SphereMesh.new()
	nose_sph.radius = 0.045
	nose_sph.height = 0.09
	nose.mesh = nose_sph
	nose.position = Vector3(0.0, -0.03, -0.26)
	nose.material_override = nose_mat
	head_grp.add_child(nose)

	# Pointed Cone Ears & Glowing Eyes
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var ear_cone := CylinderMesh.new()
		ear_cone.top_radius = 0.012
		ear_cone.bottom_radius = 0.11
		ear_cone.height = 0.24
		ear.mesh = ear_cone
		ear.position = Vector3(side * 0.16, 0.28, 0.02)
		ear.rotation.z = -side * 0.16
		ear.material_override = _fur_mat
		head_grp.add_child(ear)

		var eye := MeshInstance3D.new()
		var eye_sph := SphereMesh.new()
		eye_sph.radius = 0.045
		eye_sph.height = 0.09
		eye.mesh = eye_sph
		eye.position = Vector3(side * 0.11, 0.04, -0.22)
		eye.material_override = eye_mat
		head_grp.add_child(eye)

	# Upright Tail
	var tail := MeshInstance3D.new()
	tail.name = "Tail"
	var tail_cyl := CylinderMesh.new()
	tail_cyl.top_radius = 0.045
	tail_cyl.bottom_radius = 0.075
	tail_cyl.height = 0.75
	tail.mesh = tail_cyl
	tail.rotation.x = deg_to_rad(-38.0)
	tail.position = Vector3(0.0, 0.84, 0.72)
	tail.material_override = _fur_mat
	_body_node.add_child(tail)
