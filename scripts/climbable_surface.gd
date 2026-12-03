class_name ClimbableSurface
extends Area3D

@export var top_y: float = 2.5
@export var ledge_exit_dir: Vector3 = Vector3.ZERO
@export var climb_kind: String = "rope"


func setup(p_size: Vector3, p_top_y: float, p_exit_dir: Vector3, p_kind: String) -> void:
	top_y = p_top_y
	ledge_exit_dir = Vector3(p_exit_dir.x, 0.0, p_exit_dir.z)
	if ledge_exit_dir.length() > 0.01:
		ledge_exit_dir = ledge_exit_dir.normalized()
	climb_kind = p_kind

	collision_layer = 32
	collision_mask = 2 # Rat only

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = p_size
	col.shape = shape
	add_child(col)


func _ready() -> void:
	ledge_exit_dir = Vector3(ledge_exit_dir.x, 0.0, ledge_exit_dir.z)
	if ledge_exit_dir.length() > 0.01:
		ledge_exit_dir = ledge_exit_dir.normalized()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group(&"rat") and body.has_method("register_climbable"):
		body.register_climbable(self, true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group(&"rat") and body.has_method("register_climbable"):
		body.register_climbable(self, false)
