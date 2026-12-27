extends RigidBody3D
class_name RallyCar

@export var engine_force: float = 12500.0
@export var reverse_force: float = 5600.0
@export var max_speed: float = 48.0
@export var steering_strength: float = 3.4
@export var lateral_grip: float = 7.0

const MODEL_PATH := "res://models/rally-car.glb"
var throttle: float = 0.0
var steering: float = 0.0
var brake: float = 0.0
var wheel_nodes: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var wheel_radius: float = 0.48
var model_loaded: bool = false
var drift_amount: float = 0.0

func _ready() -> void:
	mass = 1480.0
	gravity_scale = 1.0
	linear_damp = 0.16
	angular_damp = 2.1
	continuous_cd = true
	can_sleep = false
	_load_real_vehicle()

func _physics_process(delta: float) -> void:
	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var forward_speed: float = linear_velocity.dot(forward)
	var side_speed: float = linear_velocity.dot(right)
	var speed_factor: float = clampf(absf(forward_speed) / 5.0, 0.0, 1.0)
	if throttle > 0.0 and forward_speed < max_speed:
		apply_central_force(forward * throttle * engine_force)
	elif throttle < 0.0 and forward_speed > -12.0:
		apply_central_force(forward * throttle * reverse_force)
	if brake > 0.0:
		apply_central_force(-linear_velocity * brake * 2100.0)

	# Brake + steering acts like a light handbrake: rear grip falls and the car can slide.
	var wants_drift: bool = brake > 0.15 and absf(steering) > 0.12 and speed_factor > 0.25
	var target_drift: float = 1.0 if wants_drift else 0.0
	drift_amount = move_toward(drift_amount, target_drift, delta * 2.8)
	var grip_now: float = lerpf(lateral_grip, 2.0, drift_amount)
	apply_central_force(-right * side_speed * grip_now * mass)
	apply_torque(Vector3.UP * -steering * steering_strength * speed_factor * mass * lerpf(0.72, 1.15, drift_amount))
	for wheel in wheel_nodes:
		wheel.rotate_object_local(Vector3.RIGHT, forward_speed * delta / wheel_radius)
	for wheel in front_wheels:
		var base_rotation: Vector3 = wheel.get_meta("base_rotation", wheel.rotation)
		wheel.rotation = Vector3(base_rotation.x, base_rotation.y + steering * 0.38, base_rotation.z)

func _load_real_vehicle() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		push_error("Missing rally model: " + MODEL_PATH)
		return
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Could not import rally GLB as a PackedScene")
		return
	var vehicle := packed.instantiate() as Node3D
	if vehicle == null:
		push_error("Rally GLB root is not Node3D")
		return
	vehicle.name = "ImportedRealRallyCar"
	add_child(vehicle)
	model_loaded = true
	_collect_wheels(vehicle)
	if wheel_nodes.is_empty():
		push_warning("Imported rally car has no separately named wheel nodes; visual wheels will not spin.")

func _collect_wheels(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D:
			var n: String = String(child.name).to_lower()
			if n.begins_with("wheel_") or n.begins_with("wheel"):
				wheel_nodes.append(child)
				if n.contains("_fl") or n.contains("_fr") or n.ends_with("fl") or n.ends_with("fr"):
					front_wheels.append(child)
					child.set_meta("base_rotation", child.rotation)
		_collect_wheels(child)

func _add_collision() -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.15, 3.85)
	collision.shape = shape
	add_child(collision)
