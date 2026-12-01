class_name RatAI
extends Node

enum State { SNEAK_COVER, HIDE, GO_EXIT, CHEW_EXIT, FLEE }

var rat: RatCharacter
var cat: CatCharacter
var cats: Array[CatCharacter] = []
var exit_vent: ExitVent
var exit_vents: Array[ExitVent] = []
var cover_points: Array[Vector3] = []

var _state: State = State.SNEAK_COVER
var _agent: NavigationAgent3D
var _target_pos: Vector3 = Vector3.ZERO
var _hide_timer: float = 0.0
var _repath_timer: float = 0.0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
var _nav_ready: bool = false
var _link_timer: float = 0.0
var _link_exit_pos: Vector3 = Vector3.ZERO
var _link_type: String = ""


func setup(
	p_rat: RatCharacter,
	p_cats: Array,
	p_exits: Array,
	p_cover_points: Array[Vector3],
	p_rat_nav_map: RID
) -> void:
	rat = p_rat
	cats.assign(p_cats)
	cat = cats[0] if not cats.is_empty() else null
	exit_vents.assign(p_exits)
	exit_vent = exit_vents[0] if not exit_vents.is_empty() else null
	cover_points.assign(p_cover_points)

	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.35
	_agent.target_desired_distance = 0.55
	_agent.radius = 0.20
	if p_rat_nav_map.is_valid():
		_agent.set_navigation_map(p_rat_nav_map)
	_agent.link_reached.connect(_on_link_reached)
	rat.add_child(_agent)

	_last_progress_pos = rat.global_position
	_pick_next_cover(true)

	await get_tree().physics_frame
	if not is_inside_tree():
		return
	_nav_ready = true


func _physics_process(delta: float) -> void:
	_update_nearest_cat()
	if rat == null or cat == null or exit_vent == null or not rat.match_active or rat.is_player:
		return
	if not _nav_ready:
		return

	_repath_timer -= delta
	exit_vent = _choose_best_exit()
	if exit_vent == null:
		return
	var dist_to_cat := Vector2(rat.global_position.x - cat.global_position.x, rat.global_position.z - cat.global_position.z).length()
	var cat_sees_me := dist_to_cat < 10.5 and _has_los_to_cat()
	var exit_pos := exit_vent.get_interior_approach_pos()
	var dist_to_exit := Vector2(rat.global_position.x - exit_pos.x, rat.global_position.z - exit_pos.z).length()

	# Threat detection -> FLEE
	if (cat_sees_me and dist_to_cat < 7.2) or dist_to_cat < 4.5 or (cat.is_pouncing() and dist_to_cat < 7.8):
		if _state != State.FLEE:
			_state = State.FLEE
			_pick_flee_cover()
	elif exit_vent.is_open and dist_to_cat > 5.5:
		if _state != State.GO_EXIT:
			_state = State.GO_EXIT
			_set_nav_target(exit_vent.get_escape_target_pos())

	var move_dir := Vector3.ZERO
	var wants_sprint := false
	var wants_squeeze := false
	var wants_chew := false
	var wants_jump := false
	var climb_dir_y := 0.0

	match _state:
		State.FLEE:
			if _repath_timer <= 0.0:
				_repath_timer = 0.45
				if _is_near_target(0.75):
					_state = State.HIDE
					_hide_timer = randf_range(2.2, 4.0)
			move_dir = _compute_move_dir()
			wants_sprint = rat.stamina > 12.0 and not _is_near_target(1.6) and not rat.has_low_ceiling()
			if _is_near_target(1.5) or rat.has_low_ceiling():
				wants_squeeze = true
				wants_sprint = false
			if dist_to_cat > 9.5 and not cat_sees_me and _is_near_target(1.0):
				_state = State.HIDE
				_hide_timer = 2.0

		State.HIDE:
			wants_squeeze = true
			move_dir = Vector3.ZERO
			_hide_timer -= delta
			if dist_to_cat < 5.0 and cat_sees_me:
				_state = State.FLEE
				_pick_flee_cover()
			elif _hide_timer <= 0.0 and dist_to_cat > 6.5:
				if exit_vent.is_open or (dist_to_cat > 10.0 and dist_to_exit < 14.0):
					_state = State.GO_EXIT
					_set_nav_target(exit_pos)
				else:
					_state = State.SNEAK_COVER
					_pick_next_cover(true)

		State.SNEAK_COVER:
			if dist_to_cat < 6.8 and not rat.has_low_ceiling() and _is_near_target(1.5):
				_state = State.HIDE
				_hide_timer = randf_range(1.8, 3.2)
			elif _is_near_target(0.8) or _agent.is_navigation_finished():
				if exit_vent.is_open or (dist_to_cat > 9.5 and randf() < 0.55):
					_state = State.GO_EXIT
					_set_nav_target(exit_pos)
				else:
					_state = State.HIDE
					_hide_timer = randf_range(1.2, 2.6)
			else:
				move_dir = _compute_move_dir()
				wants_squeeze = rat.has_low_ceiling() or _is_near_target(1.4)

		State.GO_EXIT:
			if _repath_timer <= 0.0:
				_repath_timer = 0.4
				var goal := exit_vent.get_escape_target_pos() if exit_vent.is_open else exit_pos
				_set_nav_target(goal)

			if not exit_vent.is_open and exit_vent.is_rat_in_chew_zone(rat):
				_state = State.CHEW_EXIT
			else:
				move_dir = _compute_move_dir()
				wants_squeeze = rat.has_low_ceiling()
				if exit_vent.is_open and dist_to_exit < 9.5 and not wants_squeeze:
					wants_sprint = rat.stamina > 8.0

		State.CHEW_EXIT:
			if exit_vent.is_open:
				_state = State.GO_EXIT
				_set_nav_target(exit_vent.get_escape_target_pos())
			elif dist_to_cat < 6.8 or (cat_sees_me and dist_to_cat < 9.0):
				_state = State.FLEE
				_pick_flee_cover()
			elif not exit_vent.is_rat_in_chew_zone(rat):
				_state = State.GO_EXIT
				_set_nav_target(exit_pos)
			else:
				wants_chew = true
				move_dir = Vector3.ZERO

	# Always stay squeezed under low furniture
	if rat.has_low_ceiling():
		wants_squeeze = true
		wants_sprint = false

	# Handle Climbable / Jump NavigationLinks
	if _link_timer > 0.0:
		_link_timer -= delta
		var to_exit := _link_exit_pos - rat.global_position
		var horiz_exit := Vector2(to_exit.x, to_exit.z).length()
		if horiz_exit < 0.75 and absf(to_exit.y) < 0.45:
			_link_timer = 0.0
		else:
			var flat_dir := Vector3(to_exit.x, 0.0, to_exit.z)
			if flat_dir.length() > 0.05:
				move_dir = flat_dir.normalized()
			if _link_type == "climb":
				wants_squeeze = false
				wants_sprint = false
				climb_dir_y = 1.0 if to_exit.y >= -0.2 else -1.0
				if not rat.is_climbing and rat.can_climb():
					wants_jump = true
			elif _link_type == "jump":
				wants_squeeze = false
				if rat.is_on_floor() and to_exit.y > 0.25:
					wants_jump = true

	_check_stuck(delta)
	rat.drive_input(move_dir, wants_sprint, wants_squeeze, wants_chew, delta, wants_jump, climb_dir_y)


func _on_link_reached(details: Dictionary) -> void:
	_link_exit_pos = details.get("link_exit_position", rat.global_position)
	var owner: Variant = details.get("owner")
	_link_type = "jump"
	if owner is NavigationLink3D:
		_link_type = str((owner as NavigationLink3D).get_meta(&"link_type", "jump"))
	_link_timer = 2.0 if _link_type == "climb" else 0.95


func _compute_move_dir() -> Vector3:
	if _agent == null:
		return Vector3.ZERO
	var next_pt := _agent.get_next_path_position()
	var diff := next_pt - rat.global_position
	diff.y = 0.0
	if diff.length() < 0.06:
		var fallback := _target_pos - rat.global_position
		fallback.y = 0.0
		return fallback.normalized() if fallback.length() > 0.15 else Vector3.ZERO
	return diff.normalized()


func _set_nav_target(pos: Vector3) -> void:
	_target_pos = pos
	if _agent:
		_agent.target_position = pos


func _pick_next_cover(bias_toward_exit: bool) -> void:
	if cover_points.is_empty():
		return
	var best_pt := cover_points[randi() % cover_points.size()]
	var best_score := -INF
	var exit_pos := exit_vent.get_interior_approach_pos() if exit_vent != null else Vector3.ZERO
	for pt in cover_points:
		if pt.distance_to(rat.global_position) < 2.2:
			continue
		var d_cat := pt.distance_to(cat.global_position)
		var d_exit := pt.distance_to(exit_pos)
		var score := d_cat * 0.8 + randf_range(-2.0, 2.0)
		if bias_toward_exit:
			score -= d_exit * 0.75
		if score > best_score:
			best_score = score
			best_pt = pt
	_set_nav_target(best_pt)


func _pick_flee_cover() -> void:
	if cover_points.is_empty():
		return
	var best_pt := cover_points[0]
	var best_score := -INF
	var to_cat_dir := (cat.global_position - rat.global_position)
	to_cat_dir.y = 0.0
	if to_cat_dir.length() > 0.01:
		to_cat_dir = to_cat_dir.normalized()

	for pt in cover_points:
		var d_cat := pt.distance_to(cat.global_position)
		var d_rat := pt.distance_to(rat.global_position)
		if d_rat < 1.8:
			continue
		var to_pt_dir := (pt - rat.global_position)
		to_pt_dir.y = 0.0
		if to_pt_dir.length() > 0.01:
			to_pt_dir = to_pt_dir.normalized()
		# Penalize running straight toward the Cat
		var away_bonus := -to_pt_dir.dot(to_cat_dir) * 5.0
		var score := d_cat * 1.15 - d_rat * 0.25 + away_bonus
		if score > best_score:
			best_score = score
			best_pt = pt
	_set_nav_target(best_pt)


func _is_near_target(thresh: float) -> bool:
	var horiz := Vector2(rat.global_position.x - _target_pos.x, rat.global_position.z - _target_pos.z).length()
	return horiz <= thresh and absf(rat.global_position.y - _target_pos.y) <= 1.05


func _choose_best_exit() -> ExitVent:
	if exit_vents.is_empty():
		return exit_vent
	var best: ExitVent = exit_vents[0]
	var best_score := -INF
	for v in exit_vents:
		if v == null:
			continue
		var app := v.get_interior_approach_pos()
		var d_cat := Vector2(app.x - cat.global_position.x, app.z - cat.global_position.z).length()
		var score := d_cat + (25.0 if v.is_open else v.get_chew_ratio() * 8.0)
		if d_cat < 4.5:
			score -= 12.0
		if score > best_score:
			best_score = score
			best = v
	return best


func _update_nearest_cat() -> void:
	var best_d := INF
	for c in cats:
		if c == null or not is_instance_valid(c):
			continue
		var d := rat.global_position.distance_to(c.global_position)
		if d < best_d:
			best_d = d
			cat = c


func _has_los_to_cat() -> bool:
	var space := rat.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		rat.global_position + Vector3(0.0, 0.22, 0.0),
		cat.global_position + Vector3(0.0, 0.60, 0.0),
		1
	)
	return space.intersect_ray(query).is_empty()


func _check_stuck(delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer < 1.0:
		return
	_stuck_timer = 0.0
	var moved := rat.global_position.distance_to(_last_progress_pos)
	_last_progress_pos = rat.global_position
	if moved < 0.20 and _state != State.HIDE and _state != State.CHEW_EXIT:
		_pick_flee_cover()
