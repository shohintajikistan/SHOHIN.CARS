extends RigidBody3D
class_name RallyCar

@export var engine_force: float = 11500.0
@export var reverse_force: float = 5200.0
@export var max_speed: float = 43.0
@export var steering_strength: float = 3.2
@export var lateral_grip: float = 7.5

var throttle := 0.0
var steering := 0.0
var brake := 0.0
var wheel_nodes: Array[Node3D] = []
var wheel_radius := 0.43

func _ready() -> void:
	mass = 1450.0
	gravity_scale = 1.0
	linear_damp = 0.18
	angular_damp = 2.0
	continuous_cd = true
	can_sleep = false
	_build_vehicle()

func _physics_process(delta: float) -> void:
	var forward := -global_transform.basis.z
	var right := global_transform.basis.x
	var forward_speed := linear_velocity.dot(forward)
	var side_speed := linear_velocity.dot(right)
	if throttle > 0.0 and forward_speed < max_speed:
		apply_central_force(forward * throttle * engine_force)
	elif throttle < 0.0 and forward_speed > -12.0:
		apply_central_force(forward * throttle * reverse_force)
	if brake > 0.0:
		apply_central_force(-linear_velocity * brake * 1900.0)
	apply_central_force(-right * side_speed * lateral_grip * mass)
	var speed_factor := clamp(absf(forward_speed) / 5.0, 0.0, 1.0)
	apply_torque(Vector3.UP * -steering * steering_strength * speed_factor * mass * 0.7)
	for wheel in wheel_nodes:
		wheel.rotate_object_local(Vector3.RIGHT, forward_speed * delta / wheel_radius)

func _build_vehicle() -> void:
	var paint := _mat(Color(0.78, 0.16, 0.055), 0.28, 0.22)
	var dark := _mat(Color(0.025, 0.035, 0.045), 0.8, 0.25)
	var glass := _mat(Color(0.055, 0.12, 0.16), 0.08, 0.12)
	var metal := _mat(Color(0.48, 0.52, 0.55), 0.25, 0.35)
	_add_box(Vector3(0, 0.2, 0), Vector3(2.0, 0.55, 4.1), paint)
	_add_box(Vector3(0, 0.72, 0.25), Vector3(1.78, 0.82, 2.05), paint)
	_add_box(Vector3(0, 1.04, 0.29), Vector3(1.62, 0.58, 1.83), glass)
	_add_box(Vector3(0, 0.46, -1.72), Vector3(1.78, 0.32, 0.28), dark)
	_add_box(Vector3(0, 0.5, 2.02), Vector3(1.82, 0.3, 0.22), dark)
	for x in [-0.88, 0.88]:
		_add_box(Vector3(x, 0.36, -1.05), Vector3(0.12, 0.3, 0.8), dark)
		_add_box(Vector3(x, 0.36, 1.15), Vector3(0.12, 0.3, 0.8), dark)
		_add_box(Vector3(x, 0.68, -0.1), Vector3(0.08, 0.08, 1.9), metal)
		for z in [-1.38, 1.38]:
			var wheel := _make_wheel(dark, metal)
			wheel.position = Vector3(x * 1.12, -0.05, z)
			add_child(wheel)
			wheel_nodes.append(wheel)
	_add_box(Vector3(0, 0.42, -2.1), Vector3(1.5, 0.18, 0.12), metal)
	_add_box(Vector3(0, 0.42, 2.1), Vector3(1.5, 0.18, 0.12), metal)

func _make_wheel(rubber: Material, rim: Material) -> Node3D:
	var pivot := Node3D.new()
	var tire := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = wheel_radius
	cylinder.bottom_radius = wheel_radius
	cylinder.height = 0.34
	cylinder.radial_segments = 20
	tire.mesh = cylinder
	tire.material_override = rubber
	tire.rotation.z = PI * 0.5
	pivot.add_child(tire)
	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.2
	hub_mesh.bottom_radius = 0.2
	hub_mesh.height = 0.36
	hub_mesh.radial_segments = 16
	hub.mesh = hub_mesh
	hub.material_override = rim
	hub.rotation.z = PI * 0.5
	pivot.add_child(hub)
	return pivot

func _add_box(pos: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = pos
	add_child(mesh)

func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
