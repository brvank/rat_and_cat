class_name RatCharacter
extends CharacterBody3D

signal sound_ping_emitted(world_pos: Vector3, radius: float, intensity: float, source_tag: String)
signal partner_rescued(rescued_rat: RatCharacter)
signal stepped(world_pos: Vector3, is_sprinting: bool)
signal jumped(world_pos: Vector3)
signal landed(world_pos: Vector3)
signal squeeze_changed(squeezed: bool)
signal climb_stepped(world_pos: Vector3)

const WALK_SPEED := 4.6
const SQUEEZE_SPEED := 3.6
const SPRINT_SPEED := 7.6
const CLIMB_SPEED := 3.8
const JUMP_VELOCITY := 5.5
const GRAVITY := 18.0

const MAX_STAMINA := 100.0
const STAMINA_DRAIN := 28.0
const STAMINA_REGEN := 18.0
const STAMINA_REGEN_DELAY := 0.65
const SPRINT_PING_INTERVAL := 0.60
const RESCUE_DURATION := 1.4

var is_player: bool = false
var is_remote_puppet: bool = false
var is_authoritative_server: bool = true
var player_slot: int = 1
var is_coop: bool = false
var match_active: bool = false
var wants_chew_input: bool = false

var stamina: float = MAX_STAMINA
var is_sprinting: bool = false
var is_squeezed: bool = false
var is_chewing: bool = false
var is_climbing: bool = false
var is_trapped: bool = false
var is_rescuing: bool = false
var rescue_progress: float = 0.0

@export_group("Character Model & Animation")
@export var custom_model_scene: PackedScene
@export var custom_model_path: String = ""
@export var animation_overrides: Dictionary = {}

var exit_vent: ExitVent = null
var exit_vents: Array[ExitVent] = []
var partner_rat: RatCharacter = null
var camera_rig: ThirdPersonCamera
var touch_controls: TouchControls = null
var input_reader: PlayerInput = PlayerInput.new()
var animator: CharacterAnimator

var _squeeze_toggled: bool = false
var _stamina_regen_wait: float = 0.0
var _sprint_ping_timer: float = 0.0
var _sprint_locked: bool = false
var _chew_wiggle_time: float = 0.0
var _step_timer: float = 0.0
var _climb_step_timer: float = 0.0
var _was_on_floor: bool = true
var _overlapping_climbables: Array[ClimbableSurface] = []
var _climb_timer: float = 0.0
var _climb_regrab_cooldown: float = 0.0

var _col_shape: CollisionShape3D
var _stand_shape: CapsuleShape3D
var _squeeze_shape: CapsuleShape3D
var _ceiling_check_shape: SphereShape3D

var _visual_root: Node3D
var _body_node: Node3D
var _fur_mat: StandardMaterial3D
var _cage_node: Node3D
var _facing_yaw: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_anim_state: String = "idle"
var _net_anim_params: Dictionary = {}
var _has_net_state: bool = false


func _ready() -> void:
	add_to_group(&"rat")
	collision_layer = 2
	collision_mask = 1 | 4 # World and Cat (clutter scatters via sensor without snagging Rat)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25

	_stand_shape = CapsuleShape3D.new()
	_stand_shape.radius = 0.19
	_stand_shape.height = 0.48

	_squeeze_shape = CapsuleShape3D.new()
	_squeeze_shape.radius = 0.14
	_squeeze_shape.height = 0.28

	_ceiling_check_shape = SphereShape3D.new()
	_ceiling_check_shape.radius = 0.17

	_col_shape = CollisionShape3D.new()
	_col_shape.shape = _stand_shape
	_col_shape.position.y = 0.24
	add_child(_col_shape)

	_build_visual_mesh()

	animator = CharacterAnimator.new()
	animator.name = "CharacterAnimator"
	animator.walk_reference_speed = WALK_SPEED
	animator.run_reference_speed = SPRINT_SPEED
	animator.climb_reference_speed = CLIMB_SPEED
	add_child(animator)
	animator.configure(_visual_root, _body_node, true, animation_overrides)

	camera_rig = ThirdPersonCamera.new()
	camera_rig.name = "CameraRig"
	camera_rig.base_height = 0.46
	camera_rig.spring_length = 2.5
	camera_rig.min_pitch_deg = -45.0
	camera_rig.max_pitch_deg = 25.0
	camera_rig.input_reader = input_reader
	add_child(camera_rig)
	camera_rig.set_active(is_player)


func configure(player_controlled: bool, spawn_pos: Vector3, vents: Array, p_slot: int = 1, p_coop: bool = false) -> void:
	is_player = player_controlled
	is_remote_puppet = false
	is_authoritative_server = true
	wants_chew_input = false
	_has_net_state = false
	player_slot = p_slot
	is_coop = p_coop
	input_reader.player_slot = p_slot
	input_reader.is_coop = p_coop
	input_reader.reset()

	exit_vents.assign(vents)
	exit_vent = exit_vents[0] if not exit_vents.is_empty() else null
	global_position = spawn_pos
	velocity = Vector3.ZERO
	stamina = MAX_STAMINA
	is_sprinting = false
	is_squeezed = false
	_squeeze_toggled = false
	is_chewing = false
	is_climbing = false
	is_trapped = false
	is_rescuing = false
	rescue_progress = 0.0
	if _cage_node:
		_cage_node.visible = false
	if _fur_mat:
		_fur_mat.albedo_color = Color(0.64, 0.45, 0.30) if p_slot == 2 else Color(0.46, 0.48, 0.53)

	_overlapping_climbables.clear()
	_climb_timer = 0.0
	_climb_regrab_cooldown = 0.0
	_sprint_locked = false
	_stamina_regen_wait = 0.0
	_sprint_ping_timer = 0.0
	_step_timer = 0.0
	_climb_step_timer = 0.0
	_was_on_floor = true
	var under_cover := has_low_ceiling()
	_squeeze_toggled = under_cover
	_apply_squeeze_state(under_cover)

	# Face roughly toward the center of the room
	var to_center := Vector3(0.0, 0.0, 0.0) - Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	if to_center.length() > 0.1:
		_facing_yaw = atan2(-to_center.x, -to_center.z)
		if _visual_root:
			_visual_root.rotation.y = _facing_yaw
	if camera_rig:
		camera_rig.set_active(is_player, not is_coop)
		camera_rig.reset_orientation(_facing_yaw, -0.24)


func get_noise_level() -> float:
	if is_chewing:
		return 1.0
	if is_sprinting and velocity.length() > 2.0:
		return 0.85
	if velocity.length() > 1.2 and not is_squeezed:
		return 0.35
	return 0.08


func is_sprint_locked() -> bool:
	return _sprint_locked


func can_climb() -> bool:
	return not _overlapping_climbables.is_empty()


func get_facing_yaw() -> float:
	return _facing_yaw


func get_network_state() -> Dictionary:
	return {
		"stamina": stamina,
		"is_sprinting": is_sprinting,
		"is_squeezed": is_squeezed,
		"is_chewing": is_chewing,
		"is_climbing": is_climbing,
		"wants_chew": wants_chew_input,
		"anim_state": animator.current_state_name if animator != null else "idle",
	}


func apply_network_state(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if not _has_net_state or global_position.distance_to(pos) > 4.0:
		global_position = pos
	_net_target_pos = pos
	_net_target_vel = vel
	_net_target_yaw = yaw
	_has_net_state = true

	stamina = float(state.get("stamina", stamina))
	is_sprinting = bool(state.get("is_sprinting", false))
	is_chewing = bool(state.get("is_chewing", false))
	is_climbing = bool(state.get("is_climbing", false))
	wants_chew_input = bool(state.get("wants_chew", false))
	var next_sq := bool(state.get("is_squeezed", false))
	if next_sq != is_squeezed:
		_apply_squeeze_state(next_sq)
	_net_anim_state = str(state.get("anim_state", "idle"))
	_net_anim_params = {
		"horiz_speed": Vector2(vel.x, vel.z).length(),
		"climb_speed": vel.y,
		"is_squeezed": is_squeezed,
		"is_chewing": is_chewing,
	}


func get_active_chew_vent() -> ExitVent:
	for v in exit_vents:
		if v != null and is_instance_valid(v) and not v.is_open and v.is_rat_in_chew_zone(self):
			return v
	return null


func can_chew_vent() -> bool:
	return get_active_chew_vent() != null


func is_near_trapped_partner() -> bool:
	return partner_rat != null and is_instance_valid(partner_rat) and partner_rat.is_trapped and global_position.distance_to(partner_rat.global_position) <= 1.85


func set_trapped(trapped: bool) -> void:
	is_trapped = trapped
	rescue_progress = 0.0
	if trapped:
		is_sprinting = false
		is_chewing = false
		is_climbing = false
		velocity = Vector3.ZERO
	if _cage_node:
		_cage_node.visible = trapped


func add_rescue_progress(delta: float) -> void:
	if not is_trapped:
		return
	rescue_progress = minf(rescue_progress + delta, RESCUE_DURATION)
	if rescue_progress >= RESCUE_DURATION:
		set_trapped(false)
		sound_ping_emitted.emit(global_position, 5.5, 0.65, "rescue")
		partner_rescued.emit(self)


func register_climbable(climbable: ClimbableSurface, entered: bool) -> void:
	if entered:
		if not _overlapping_climbables.has(climbable):
			_overlapping_climbables.append(climbable)
	else:
		_overlapping_climbables.erase(climbable)
		if _overlapping_climbables.is_empty():
			is_climbing = false


func force_exit_climb() -> void:
	is_climbing = false
	_climb_regrab_cooldown = 0.35


func has_low_ceiling() -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ceiling_check_shape
	query.collision_mask = 1 # World
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.36, 0.0))
	return not space.intersect_shape(query, 1).is_empty()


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
		return
	if not is_player:
		return

	var touch_ref := touch_controls if player_slot == 1 else null
	if input_reader.is_just_pressed("squeeze") or (touch_ref != null and touch_ref.visible and touch_ref.consume_squeeze()):
		_squeeze_toggled = not _squeeze_toggled

	var input_vec := input_reader.get_move_vector(touch_ref)
	var basis := camera_rig.get_planar_basis()
	var move_dir := (basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0
	var mag := clampf(input_vec.length(), 0.0, 1.0)
	if move_dir.length() > 0.001:
		move_dir = move_dir.normalized() * mag

	var wants_sprint := input_reader.is_pressed("sprint") or (touch_ref != null and touch_ref.visible and touch_ref.sprint_held)
	var wants_chew := input_reader.is_pressed("interact") or (touch_ref != null and touch_ref.visible and touch_ref.chew_held)
	var wants_jump := input_reader.is_just_pressed("jump") or (touch_ref != null and touch_ref.visible and touch_ref.consume_jump())
	var climb_dir_y := clampf(-input_vec.y, -1.0, 1.0)

	var ceiling_clear := not has_low_ceiling()
	var will_chew := wants_chew and (is_near_trapped_partner() or get_active_chew_vent() != null)
	var sprinting_now := wants_sprint and move_dir.length() > 0.05 and not _sprint_locked and stamina > 0.5 and not will_chew

	# Auto-stand when jumping from squeeze (outside of sprint) if ceiling is clear
	if wants_jump and not sprinting_now and _squeeze_toggled and ceiling_clear:
		_squeeze_toggled = false

	# Temporarily stand up while sprinting, climbing, or airborne mid-sprint-jump, preserving _squeeze_toggled
	var effective_squeeze := _squeeze_toggled
	if effective_squeeze and ceiling_clear:
		if is_climbing or sprinting_now or (not is_on_floor() and not is_squeezed):
			effective_squeeze = false

	drive_input(move_dir, wants_sprint, effective_squeeze, wants_chew, delta, wants_jump, climb_dir_y)


func drive_input(
	move_dir: Vector3,
	wants_sprint: bool,
	wants_squeeze: bool,
	wants_chew: bool,
	delta: float,
	wants_jump: bool = false,
	climb_dir_y: float = 0.0
) -> void:
	if is_trapped:
		is_sprinting = false
		is_chewing = false
		is_climbing = false
		is_rescuing = false
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		return

	if _climb_regrab_cooldown > 0.0:
		_climb_regrab_cooldown = maxf(_climb_regrab_cooldown - delta, 0.0)

	# 1. Handle Squeeze & ceiling clearance check
	var next_squeeze := wants_squeeze
	if not next_squeeze and is_squeezed and has_low_ceiling():
		next_squeeze = true
	if next_squeeze != is_squeezed:
		_apply_squeeze_state(next_squeeze)
		squeeze_changed.emit(next_squeeze)

	# 2. Handle Partner Rescue & Vent Chewing
	is_chewing = false
	is_rescuing = false
	wants_chew_input = wants_chew
	var active_chew_vent := get_active_chew_vent()
	if wants_chew and is_near_trapped_partner():
		is_rescuing = true
		is_climbing = false
		if is_authoritative_server:
			partner_rat.add_rescue_progress(delta)
		_chew_wiggle_time += delta * 24.0
		move_dir = Vector3.ZERO
	elif wants_chew and active_chew_vent != null:
		exit_vent = active_chew_vent
		is_chewing = true
		is_climbing = false
		if is_authoritative_server:
			active_chew_vent.add_chew_progress(delta)
		_chew_wiggle_time += delta * 24.0
		move_dir = Vector3.ZERO

	# 3. Handle Climbable engagement / traversal
	var active_climb: ClimbableSurface = _overlapping_climbables[0] if not _overlapping_climbables.is_empty() else null
	if active_climb == null or is_chewing or is_squeezed:
		is_climbing = false
	elif not is_climbing and _climb_regrab_cooldown <= 0.0:
		if wants_jump or climb_dir_y > 0.25 or (not is_on_floor() and move_dir.length() > 0.15):
			is_climbing = true
			_climb_timer = 0.0
			wants_jump = false # Consumed by grabbing the climbable

	# 4. Handle Stamina & Sprint
	var is_moving := move_dir.length() > 0.05
	if stamina <= 0.5:
		_sprint_locked = true
	elif stamina >= 15.0:
		_sprint_locked = false

	var can_sprint := wants_sprint and is_moving and not is_squeezed and not is_chewing and not is_climbing and not _sprint_locked
	is_sprinting = can_sprint

	if is_sprinting:
		stamina = maxf(stamina - STAMINA_DRAIN * delta, 0.0)
		_stamina_regen_wait = STAMINA_REGEN_DELAY
		_sprint_ping_timer += delta
		if _sprint_ping_timer >= SPRINT_PING_INTERVAL:
			_sprint_ping_timer = 0.0
			sound_ping_emitted.emit(global_position, 6.8, 0.72, "sprint")
	else:
		_sprint_ping_timer = 0.25
		if _stamina_regen_wait > 0.0:
			_stamina_regen_wait -= delta
		else:
			stamina = minf(stamina + STAMINA_REGEN * delta, MAX_STAMINA)

	# 5. Velocity & Vertical Platforming
	var was_on_floor_pre := is_on_floor()
	var did_jump := false
	if is_climbing and active_climb != null:
		_climb_timer += delta
		floor_snap_length = 0.0
		velocity.x = lerpf(velocity.x, move_dir.x * 2.2, clampf(delta * 12.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * 2.2, clampf(delta * 12.0, 0.0, 1.0))
		velocity.y = climb_dir_y * CLIMB_SPEED
		if absf(climb_dir_y) > 0.15:
			_climb_step_timer += delta
			if _climb_step_timer >= 0.24:
				_climb_step_timer = 0.0
				climb_stepped.emit(global_position)

		if wants_jump and _climb_timer > 0.20:
			is_climbing = false
			_climb_regrab_cooldown = 0.35
			velocity.y = JUMP_VELOCITY * 0.90
			did_jump = true
		elif global_position.y >= active_climb.top_y - 0.14 and climb_dir_y > 0.05:
			var exit_dir := active_climb.ledge_exit_dir
			if exit_dir.length() < 0.05:
				exit_dir = Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()
			is_climbing = false
			_climb_regrab_cooldown = 0.35
			global_position = Vector3(global_position.x, active_climb.top_y + 0.10, global_position.z) + exit_dir * 0.65
			velocity = Vector3.ZERO
		elif climb_dir_y < -0.15 and is_on_floor():
			is_climbing = false
			_climb_regrab_cooldown = 0.25
	else:
		var target_speed := WALK_SPEED
		if is_sprinting:
			target_speed = SPRINT_SPEED
		elif is_squeezed:
			target_speed = SQUEEZE_SPEED

		var horiz := move_dir * target_speed
		velocity.x = lerpf(velocity.x, horiz.x, clampf(delta * 16.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, horiz.z, clampf(delta * 16.0, 0.0, 1.0))

		if was_on_floor_pre:
			if velocity.y < 0.0:
				velocity.y = 0.0
			if wants_jump and not is_squeezed and not is_chewing and not has_low_ceiling():
				velocity.y = JUMP_VELOCITY
				did_jump = true
		else:
			velocity.y -= GRAVITY * delta

		floor_snap_length = 0.25 if velocity.y <= 0.05 else 0.0

	move_and_slide()

	if did_jump:
		jumped.emit(global_position)
	elif not _was_on_floor and is_on_floor() and not is_climbing:
		landed.emit(global_position)
	_was_on_floor = is_on_floor()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and not is_climbing and not is_chewing and horiz_speed > 0.6:
		var step_interval := 0.17 if is_sprinting else (0.36 if is_squeezed else 0.26)
		_step_timer += delta
		if _step_timer >= step_interval:
			_step_timer = 0.0
			stepped.emit(global_position, is_sprinting)
	else:
		_step_timer = 0.12

	# Push light clutter bodies gently
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is RigidBody3D:
			var rb := collider as RigidBody3D
			var push_dir := -col.get_normal()
			push_dir.y = 0.15
			rb.apply_central_impulse(push_dir.normalized() * 0.45)

	# 6. Visual orientation & character animation
	if is_moving:
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		_facing_yaw = lerp_angle(_facing_yaw, target_yaw, clampf(delta * 14.0, 0.0, 1.0))
	elif is_chewing and exit_vent != null:
		var to_vent := exit_vent.global_position - global_position
		_facing_yaw = lerp_angle(_facing_yaw, atan2(-to_vent.x, -to_vent.z), clampf(delta * 12.0, 0.0, 1.0))

	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if animator:
		var anim_state := "idle"
		if is_climbing:
			anim_state = "climbing"
		elif not is_on_floor():
			anim_state = "jumping"
		elif is_sprinting and horiz_speed > 0.6:
			anim_state = "running"
		elif horiz_speed > 0.35:
			anim_state = "walking"
		animator.update_animation(delta, anim_state, {
			"horiz_speed": horiz_speed,
			"climb_speed": velocity.y,
			"is_squeezed": is_squeezed,
			"is_chewing": is_chewing or is_rescuing,
		})


func _apply_squeeze_state(squeezed: bool) -> void:
	is_squeezed = squeezed
	if _col_shape:
		if squeezed:
			_col_shape.shape = _squeeze_shape
			_col_shape.position.y = 0.14
		else:
			_col_shape.shape = _stand_shape
			_col_shape.position.y = 0.24
	if camera_rig:
		if squeezed:
			camera_rig.set_rig_profile(0.24, 1.85)
		else:
			camera_rig.set_rig_profile(0.46, 2.5)


func _build_visual_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom_rig := AssetLibrary.instantiate_character_model("rat", custom_model_scene, custom_model_path)
	if custom_rig != null:
		custom_rig.name = "CustomRatModel"
		_visual_root.add_child(custom_rig)
		_body_node = custom_rig
	else:
		_body_node = Node3D.new()
		_body_node.name = "BodyPose"
		_visual_root.add_child(_body_node)

		_fur_mat = StandardMaterial3D.new()
		_fur_mat.albedo_color = Color(0.46, 0.48, 0.53)
		_fur_mat.roughness = 0.78

		var pink_mat := StandardMaterial3D.new()
		pink_mat.albedo_color = Color(0.90, 0.62, 0.66)
		pink_mat.roughness = 0.65

		var eye_mat := StandardMaterial3D.new()
		eye_mat.albedo_color = Color(0.06, 0.06, 0.08)
		eye_mat.roughness = 0.2

		# Torso (ellipsoid sphere)
		var body := MeshInstance3D.new()
		body.name = "Torso"
		var body_sph := SphereMesh.new()
		body_sph.radius = 0.18
		body_sph.height = 0.36
		body.mesh = body_sph
		body.scale = Vector3(1.0, 0.85, 1.45)
		body.position = Vector3(0.0, 0.16, 0.04)
		body.material_override = _fur_mat
		_body_node.add_child(body)

		# 4 tiny articulated paws
		var leg_offsets := [
			Vector3(-0.09, 0.06, -0.10),
			Vector3(0.09, 0.06, -0.10),
			Vector3(-0.09, 0.06, 0.14),
			Vector3(0.09, 0.06, 0.14),
		]
		for i in leg_offsets.size():
			var leg := MeshInstance3D.new()
			leg.name = "Leg%d" % i
			var leg_cyl := CylinderMesh.new()
			leg_cyl.top_radius = 0.032
			leg_cyl.bottom_radius = 0.025
			leg_cyl.height = 0.12
			leg.mesh = leg_cyl
			leg.position = leg_offsets[i]
			leg.material_override = pink_mat
			_body_node.add_child(leg)

		# Head group (Head + Snout + Nose + Ears + Eyes)
		var head_grp := Node3D.new()
		head_grp.name = "Head"
		head_grp.position = Vector3(0.0, 0.19, -0.20)
		_body_node.add_child(head_grp)

		var head := MeshInstance3D.new()
		var head_sph := SphereMesh.new()
		head_sph.radius = 0.12
		head_sph.height = 0.24
		head.mesh = head_sph
		head.material_override = _fur_mat
		head_grp.add_child(head)

		# Cone Snout (points forward along -Z)
		var snout := MeshInstance3D.new()
		var snout_cone := CylinderMesh.new()
		snout_cone.top_radius = 0.015
		snout_cone.bottom_radius = 0.075
		snout_cone.height = 0.14
		snout.mesh = snout_cone
		snout.rotation.x = -PI * 0.5
		snout.position = Vector3(0.0, -0.01, -0.12)
		snout.material_override = _fur_mat
		head_grp.add_child(snout)

		# Pink Nose
		var nose := MeshInstance3D.new()
		var nose_sph := SphereMesh.new()
		nose_sph.radius = 0.025
		nose_sph.height = 0.05
		nose.mesh = nose_sph
		nose.position = Vector3(0.0, -0.01, -0.19)
		nose.material_override = pink_mat
		head_grp.add_child(nose)

		# Ears & Eyes
		for side in [-1.0, 1.0]:
			var ear := MeshInstance3D.new()
			var ear_sph := SphereMesh.new()
			ear_sph.radius = 0.075
			ear_sph.height = 0.15
			ear.mesh = ear_sph
			ear.scale = Vector3(0.9, 1.0, 0.32)
			ear.position = Vector3(side * 0.09, 0.10, 0.04)
			ear.material_override = pink_mat
			head_grp.add_child(ear)

			var eye := MeshInstance3D.new()
			var eye_sph := SphereMesh.new()
			eye_sph.radius = 0.022
			eye_sph.height = 0.044
			eye.mesh = eye_sph
			eye.position = Vector3(side * 0.06, 0.03, -0.08)
			eye.material_override = eye_mat
			head_grp.add_child(eye)

		# Tail
		var tail := MeshInstance3D.new()
		tail.name = "Tail"
		var tail_cyl := CylinderMesh.new()
		tail_cyl.top_radius = 0.014
		tail_cyl.bottom_radius = 0.032
		tail_cyl.height = 0.44
		tail.mesh = tail_cyl
		tail.rotation.x = deg_to_rad(-72.0)
		tail.position = Vector3(0.0, 0.15, 0.42)
		tail.material_override = pink_mat
		_body_node.add_child(tail)

	# Translucent rescue cage shown when trapped in Co-op
	_cage_node = Node3D.new()
	_cage_node.name = "TrappedCage"
	_cage_node.visible = false
	add_child(_cage_node)

	var cage_mat := StandardMaterial3D.new()
	cage_mat.albedo_color = Color(1.0, 0.30, 0.22, 0.42)
	cage_mat.emission_enabled = true
	cage_mat.emission = Color(1.0, 0.28, 0.18)
	cage_mat.emission_energy_multiplier = 1.4
	cage_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var cage_shell := MeshInstance3D.new()
	var cage_box := BoxMesh.new()
	cage_box.size = Vector3(0.68, 0.62, 0.84)
	cage_shell.mesh = cage_box
	cage_shell.position.y = 0.31
	cage_shell.material_override = cage_mat
	_cage_node.add_child(cage_shell)
