class_name CharacterAnimator
extends Node

## Unified character animation controller for both procedural placeholder rigs
## and future imported skeletal characters (.glb / .gltf / .fbx / .tscn).
##
## Standard animation states:
##   "idle", "walking", "running", "jumping", "lunge", "climbing"
## Optional extra clip aliases supported if present in imported rigs:
##   "squeeze", "chew", "windup", "recovery"

enum AnimState { IDLE, WALKING, RUNNING, JUMPING, LUNGE, CLIMBING }

const CORE_ALIASES := {
	"idle": ["idle", "Idle", "IDLE", "breathe", "Breathe", "stand", "Stand"],
	"walking": ["walking", "Walking", "walk", "Walk", "WALK", "sneak", "Sneak", "patrol", "Patrol"],
	"running": ["running", "Running", "run", "Run", "RUN", "sprint", "Sprint", "chase", "Chase", "gallop", "Gallop"],
	"jumping": ["jumping", "Jumping", "jump", "Jump", "JUMP", "leap", "Leap", "air", "Air", "fall", "Fall"],
	"lunge": ["lunge", "Lunge", "LUNGE", "pounce", "Pounce", "POUNCE", "attack", "Attack", "bite", "Bite"],
	"climbing": ["climbing", "Climbing", "climb", "Climb", "CLIMB"],
	"squeeze": ["squeeze", "Squeeze", "crouch", "Crouch", "crawl", "Crawl"],
	"chew": ["chew", "Chew", "gnaw", "Gnaw"],
	"windup": ["windup", "Windup", "crouch_pounce", "CrouchPounce"],
	"recovery": ["recovery", "Recovery", "stumble", "Stumble"],
}

@export var animation_map: Dictionary = {
	"idle": "idle",
	"walking": "walking",
	"running": "running",
	"jumping": "jumping",
	"lunge": "lunge",
	"climbing": "climbing",
}
@export var blend_time: float = 0.14
@export var walk_reference_speed: float = 4.6
@export var run_reference_speed: float = 7.4
@export var climb_reference_speed: float = 3.6

var current_state_name: String = "idle"

var _visual_root: Node3D
var _anim_player: AnimationPlayer
var _anim_tree: AnimationTree
var _resolved_clips: Dictionary = {}
var _using_external_clips: bool = false

# Procedural rig references for placeholder primitive characters
var _body_root: Node3D
var _torso: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _is_rat_rig: bool = false
var _cycle_phase: float = 0.0
var _base_body_pos: Vector3 = Vector3.ZERO
var _base_head_pos: Vector3 = Vector3.ZERO
var _base_tail_rot_x: float = 0.0
var _base_leg_positions: Array[Vector3] = []


func configure(
	visual_root: Node3D,
	body_root: Node3D = null,
	is_rat_rig: bool = false,
	overrides: Dictionary = {}
) -> void:
	_visual_root = visual_root
	_body_root = body_root if body_root != null else visual_root
	_is_rat_rig = is_rat_rig
	for k in overrides.keys():
		animation_map[k] = overrides[k]

	_find_animation_nodes()
	_cache_procedural_parts()


func _find_animation_nodes() -> void:
	_anim_player = null
	_anim_tree = null
	_resolved_clips.clear()
	_using_external_clips = false

	if _visual_root == null:
		return

	_anim_player = _find_node_of_class(_visual_root, "AnimationPlayer") as AnimationPlayer
	_anim_tree = _find_node_of_class(_visual_root, "AnimationTree") as AnimationTree

	if _anim_player != null:
		var available: PackedStringArray = _anim_player.get_animation_list()
		for logical_state in CORE_ALIASES.keys():
			var clip := _match_clip_name(logical_state, available)
			if not clip.is_empty():
				_resolved_clips[logical_state] = clip
		_using_external_clips = not _resolved_clips.is_empty()


func _cache_procedural_parts() -> void:
	_legs.clear()
	_base_leg_positions.clear()
	if _body_root == null:
		return
	_base_body_pos = _body_root.position
	_torso = _body_root.get_node_or_null("Torso") as Node3D
	_head = _body_root.get_node_or_null("Head") as Node3D
	_tail = _body_root.get_node_or_null("Tail") as Node3D
	if _head != null:
		_base_head_pos = _head.position
	if _tail != null:
		_base_tail_rot_x = _tail.rotation.x

	for i in 4:
		var leg := _body_root.get_node_or_null("Leg%d" % i) as Node3D
		if leg != null:
			_legs.append(leg)
			_base_leg_positions.append(leg.position)


func update_animation(delta: float, state_name: String, params: Dictionary = {}) -> void:
	current_state_name = state_name
	var horiz_speed: float = float(params.get("horiz_speed", 0.0))
	var climb_speed: float = float(params.get("climb_speed", 0.0))
	var is_squeezed: bool = bool(params.get("is_squeezed", false))
	var is_chewing: bool = bool(params.get("is_chewing", false))
	var lunge_phase: String = str(params.get("lunge_phase", "lunge"))

	# 1. Drive AnimationTree parameters if a user-authored AnimationTree is attached
	if _anim_tree != null:
		_anim_tree.active = true
		_try_set_tree_param(&"parameters/state/transition_request", state_name)
		_try_set_tree_param(&"parameters/speed", horiz_speed)
		_try_set_tree_param(&"parameters/is_climbing", state_name == "climbing")
		_try_set_tree_param(&"parameters/is_jumping", state_name == "jumping")
		_try_set_tree_param(&"parameters/is_lunging", state_name == "lunge")

	# 2. Drive imported AnimationPlayer clips if present
	if _using_external_clips and _anim_player != null:
		var requested_key := state_name
		if is_chewing and _resolved_clips.has("chew"):
			requested_key = "chew"
		elif is_squeezed and _resolved_clips.has("squeeze") and (state_name == "idle" or state_name == "walking"):
			requested_key = "squeeze"
		elif state_name == "lunge" and _resolved_clips.has(lunge_phase):
			requested_key = lunge_phase

		var clip_name: String = _resolved_clips.get(requested_key, "")
		if clip_name.is_empty():
			# Fallback chain to always hit one of the 6 core states
			match requested_key:
				"running":
					clip_name = _resolved_clips.get("walking", "")
				"lunge", "windup", "recovery":
					clip_name = _resolved_clips.get("lunge", _resolved_clips.get("running", ""))
				"climbing":
					clip_name = _resolved_clips.get("climbing", _resolved_clips.get("walking", ""))
				"jumping":
					clip_name = _resolved_clips.get("jumping", _resolved_clips.get("running", ""))
				_:
					clip_name = _resolved_clips.get("idle", "")

		var play_speed := 1.0
		if state_name == "walking":
			play_speed = clampf(horiz_speed / maxf(walk_reference_speed, 0.5), 0.55, 1.5)
		elif state_name == "running":
			play_speed = clampf(horiz_speed / maxf(run_reference_speed, 0.5), 0.85, 1.85)
		elif state_name == "climbing":
			play_speed = clampf(absf(climb_speed) / maxf(climb_reference_speed, 0.5), 0.25, 1.5)
			if climb_speed < -0.1:
				play_speed = -play_speed

		if not clip_name.is_empty():
			if _anim_player.current_animation != clip_name or not _anim_player.is_playing():
				_anim_player.play(clip_name, blend_time, play_speed)
			else:
				_anim_player.speed_scale = play_speed
		return

	# 3. Procedural animation fallback for placeholder primitive rigs
	_update_procedural_rig(delta, state_name, horiz_speed, climb_speed, is_squeezed, is_chewing, lunge_phase)


func _update_procedural_rig(
	delta: float,
	state_name: String,
	horiz_speed: float,
	climb_speed: float,
	is_squeezed: bool,
	is_chewing: bool,
	lunge_phase: String
) -> void:
	if _body_root == null:
		return

	var target_scale := Vector3.ONE
	var target_rot_x := 0.0
	var target_rot_z := 0.0
	var target_pos_y := _base_body_pos.y
	var leg_amp := 0.0
	var tail_wag_amp := 0.14
	var tail_lift := 0.0

	match state_name:
		"idle":
			_cycle_phase += delta * (4.2 if is_chewing else 2.4)
			var breathe := sin(_cycle_phase) * 0.015
			target_pos_y += breathe
			target_scale = Vector3(1.0 + breathe * 0.6, 1.0 - breathe * 0.6, 1.0)
			if is_chewing:
				target_scale += Vector3(0.0, sin(_cycle_phase * 5.0) * 0.06, 0.0)
				target_rot_x = 0.08 * sin(_cycle_phase * 5.0)
		"walking":
			_cycle_phase += delta * maxf(horiz_speed * 2.4, 5.0)
			var stride := absf(sin(_cycle_phase))
			target_pos_y += stride * 0.035
			target_rot_z = cos(_cycle_phase) * 0.045
			target_rot_x = -0.03
			leg_amp = 0.34
			tail_wag_amp = 0.20
		"running":
			_cycle_phase += delta * maxf(horiz_speed * 2.6, 10.5)
			var gallop := sin(_cycle_phase)
			target_pos_y += absf(gallop) * 0.075
			target_rot_x = gallop * 0.10 - 0.06
			target_scale = Vector3(0.95, 0.96, 1.08)
			leg_amp = 0.56
			tail_wag_amp = 0.30
			tail_lift = -0.18
		"jumping":
			_cycle_phase += delta * 6.0
			var vy := float(0.0)
			var parent_body := get_parent() as CharacterBody3D
			if parent_body != null:
				vy = parent_body.velocity.y
			if vy > 0.5:
				target_scale = Vector3(0.90, 1.12, 1.08)
				target_rot_x = 0.22
			else:
				target_scale = Vector3(0.96, 1.04, 1.05)
				target_rot_x = -0.18
			leg_amp = 0.15
			tail_lift = -0.25
		"lunge":
			_cycle_phase += delta * 12.0
			if lunge_phase == "windup":
				target_scale = Vector3(1.12, 0.72, 0.90)
				target_rot_x = 0.16
				tail_wag_amp = 0.35
			elif lunge_phase == "recovery":
				target_scale = Vector3(1.06, 0.82, 1.0)
				target_rot_x = 0.20
			else:
				target_scale = Vector3(0.88, 0.92, 1.28)
				target_rot_x = -0.20
				tail_lift = -0.32
		"climbing":
			_cycle_phase += delta * maxf(absf(climb_speed) * 3.4, 4.5)
			target_rot_x = 0.62 if _is_rat_rig else 0.45
			target_rot_z = sin(_cycle_phase) * 0.12
			target_pos_y += sin(_cycle_phase * 2.0) * 0.025
			leg_amp = 0.48

	if is_squeezed and _is_rat_rig:
		target_scale = Vector3(target_scale.x * 1.14, target_scale.y * 0.56, target_scale.z * 1.06)

	var blend := clampf(delta * 15.0, 0.0, 1.0)
	_body_root.scale = _body_root.scale.lerp(target_scale, blend)
	_body_root.rotation.x = lerpf(_body_root.rotation.x, target_rot_x, blend)
	_body_root.rotation.z = lerpf(_body_root.rotation.z, target_rot_z, blend)
	_body_root.position.y = lerpf(_body_root.position.y, target_pos_y, blend)

	if _head != null:
		var head_bob := Vector3.ZERO
		if is_chewing:
			head_bob = Vector3(0.0, sin(_cycle_phase * 4.5) * 0.025, -0.03)
		elif state_name == "idle":
			head_bob = Vector3(sin(_cycle_phase * 0.7) * 0.012, sin(_cycle_phase) * 0.01, 0.0)
		_head.position = _head.position.lerp(_base_head_pos + head_bob, blend)

	if _tail != null:
		_tail.rotation.x = lerpf(_tail.rotation.x, _base_tail_rot_x + tail_lift, blend)
		_tail.rotation.y = lerpf(_tail.rotation.y, sin(_cycle_phase * 1.4) * tail_wag_amp, blend)

	for i in mini(_legs.size(), _base_leg_positions.size()):
		var leg := _legs[i]
		var base_p := _base_leg_positions[i]
		var phase_offset := 0.0 if (i == 0 or i == 3) else PI
		if leg_amp > 0.01:
			var swing := sin(_cycle_phase + phase_offset) * leg_amp
			leg.rotation.x = lerpf(leg.rotation.x, swing, blend)
			leg.position.y = lerpf(leg.position.y, base_p.y + maxf(0.0, cos(_cycle_phase + phase_offset)) * 0.04, blend)
		else:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, blend)
			leg.position.y = lerpf(leg.position.y, base_p.y, blend)


func _match_clip_name(logical_state: String, available: PackedStringArray) -> String:
	var mapped: String = str(animation_map.get(logical_state, ""))
	if not mapped.is_empty():
		for a in available:
			if a == mapped or a.to_lower() == mapped.to_lower():
				return a

	var aliases: Array = CORE_ALIASES.get(logical_state, [])
	for alias in aliases:
		var alias_low := str(alias).to_lower()
		for a in available:
			if a.to_lower() == alias_low or a.to_lower().ends_with("/" + alias_low):
				return a
	return ""


func _try_set_tree_param(param_path: StringName, val: Variant) -> void:
	if _anim_tree == null:
		return
	for prop in _anim_tree.get_property_list():
		if prop.get("name", "") == String(param_path):
			_anim_tree.set(param_path, val)
			return


func _find_node_of_class(root: Node, target_class: String) -> Node:
	if root.is_class(target_class):
		return root
	for child in root.get_children():
		var found := _find_node_of_class(child, target_class)
		if found != null:
			return found
	return null
