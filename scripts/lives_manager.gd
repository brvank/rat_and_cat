class_name LivesManager
extends Node

signal lives_changed(lives: int, max_lives: int, seconds_to_next: float)
signal life_restored_by_timer(new_lives: int)

const MAX_LIVES := 3
const RESTORE_INTERVAL_SEC := 300.0 # 5 minutes per life
const SAVE_PATH := "user://lives_state.cfg"

var lives: int = MAX_LIVES
var _next_restore_unix: float = 0.0
var _last_emitted_sec: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_state()
	_refresh_timer()
	_emit_lives_changed()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_refresh_timer()


func _process(_delta: float) -> void:
	_refresh_timer()
	if lives < MAX_LIVES:
		var sec_left := int(ceilf(get_seconds_until_next_life()))
		if sec_left != _last_emitted_sec:
			_emit_lives_changed()


func has_life() -> bool:
	_refresh_timer()
	return lives > 0


func consume_life() -> bool:
	_refresh_timer()
	if lives <= 0:
		return false
	var was_full := (lives >= MAX_LIVES)
	lives -= 1
	if was_full or _next_restore_unix <= 0.0:
		_next_restore_unix = Time.get_unix_time_from_system() + RESTORE_INTERVAL_SEC
	_save_state()
	_emit_lives_changed()
	return true


func restore_all_lives() -> void:
	lives = MAX_LIVES
	_next_restore_unix = 0.0
	_save_state()
	_emit_lives_changed()


func get_seconds_until_next_life() -> float:
	if lives >= MAX_LIVES or _next_restore_unix <= 0.0:
		return 0.0
	return maxf(0.0, _next_restore_unix - Time.get_unix_time_from_system())


static func format_countdown(seconds: float) -> String:
	var total := int(ceilf(maxf(0.0, seconds)))
	return "%02d:%02d" % [total / 60, total % 60]


func _refresh_timer() -> void:
	if lives >= MAX_LIVES:
		if _next_restore_unix != 0.0:
			_next_restore_unix = 0.0
			_save_state()
		return

	var now := Time.get_unix_time_from_system()
	if _next_restore_unix <= 0.0:
		_next_restore_unix = now + RESTORE_INTERVAL_SEC
		_save_state()
		_emit_lives_changed()
		return

	# Guard against large forward clock jumps
	if _next_restore_unix - now > RESTORE_INTERVAL_SEC:
		_next_restore_unix = now + RESTORE_INTERVAL_SEC
		_save_state()

	var restored := false
	while lives < MAX_LIVES and now >= _next_restore_unix:
		lives += 1
		restored = true
		if lives < MAX_LIVES:
			_next_restore_unix += RESTORE_INTERVAL_SEC
		else:
			_next_restore_unix = 0.0

	if restored:
		_save_state()
		_emit_lives_changed()
		life_restored_by_timer.emit(lives)


func _emit_lives_changed() -> void:
	var rem := get_seconds_until_next_life()
	_last_emitted_sec = int(ceilf(rem)) if lives < MAX_LIVES else -1
	lives_changed.emit(lives, MAX_LIVES, rem)


func _load_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		lives = MAX_LIVES
		_next_restore_unix = 0.0
		_save_state()
		return
	lives = clampi(int(cfg.get_value("lives", "count", MAX_LIVES)), 0, MAX_LIVES)
	_next_restore_unix = float(cfg.get_value("lives", "next_restore_unix", 0.0))


func _save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("lives", "count", lives)
	cfg.set_value("lives", "next_restore_unix", _next_restore_unix)
	cfg.save(SAVE_PATH)
