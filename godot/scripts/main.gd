extends Node3D

const RallyCarScript = preload("res://scripts/car_controller.gd")

var car
var camera: Camera3D
var speed_label: Label
var help_label: Label
var held := {"gas": false, "brake": false, "left": false, "right": false}
var track_last_positions: Array[Vector3] = []
var track_segments: Array[MeshInstance3D] = []
var normal_track_material: StandardMaterial3D
var drift_track_material: StandardMaterial3D

const CHUNK_SIZE: float = 180.0
const CHUNK_RADIUS: int = 2
const CHUNK_KEEP_RADIUS: int = 3
var terrain_noise: FastNoiseLite
var sand_material: ShaderMaterial
var world_chunks: Dictionary = {}
var last_chunk := Vector2i(999999, 999999)

func _ready() -> void:
	_create_world()
	_create_car()
	_create_camera()
	_create_ui()

func _physics_process(_delta: float) -> void:
	if car:
		car.throttle = 1.0 if held.gas else 0.0
		car.brake = 1.0 if held.brake and car.linear_velocity.length() > 0.6 else 0.0
		car.steering = (1.0 if held.right else 0.0) - (1.0 if held.left else 0.0)
		_update_world_chunks()
		_update_tire_tracks()
		if speed_label:
			speed_label.text = "%03d KM/H" % int(car.linear_velocity.length() * 3.6)

func _process(delta: float) -> void:
	if car and camera:
		var target: Vector3 = car.global_position + Vector3(0, 6.0, 11.5)
		camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-4.0 * delta))
		camera.look_at(car.global_position + Vector3(0, 1.0, -3.0), Vector3.UP)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.keycode == KEY_W or event.keycode == KEY_UP: held.gas = event.pressed
		if event.keycode == KEY_S or event.keycode == KEY_DOWN: held.brake = event.pressed
		if event.keycode == KEY_A or event.keycode == KEY_LEFT: held.left = event.pressed
		if event.keycode == KEY_D or event.keycode == KEY_RIGHT: held.right = event.pressed

func _create_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = ProceduralSkyMaterial.new()
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.82, 0.72, 0.57)
	environment.fog_density = 0.0012
	env.environment = environment
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = 48208
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	terrain_noise.frequency = 0.0045
	terrain_noise.fractal_octaves = 4
	terrain_noise.fractal_lacunarity = 2.0
	terrain_noise.fractal_gain = 0.48

	var sand_shader := Shader.new()
	sand_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += noise2(p) * a;
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz * 0.72;
	float broad = fbm(p * 0.16);
	float grain = fbm(p * 3.8);
	float fine = hash21(floor(p * 95.0));
	float ripples = sin(p.y * 7.0 + fbm(p * 0.7) * 5.0) * 0.5 + 0.5;
	float tone = broad * 0.20 + grain * 0.10 + ripples * 0.035 + fine * 0.035;
	vec3 dark_sand = vec3(0.30, 0.205, 0.115);
	vec3 light_sand = vec3(0.78, 0.60, 0.37);
	vec3 sand_color = mix(dark_sand, light_sand, clamp(0.22 + tone, 0.0, 1.0));
	float pebbles = smoothstep(0.78, 0.96, fine) * 0.12;
	ALBEDO = mix(sand_color, sand_color * 0.48, pebbles);
	ROUGHNESS = 0.98;
	SPECULAR = 0.12;
}
"""
	sand_material = ShaderMaterial.new()
	sand_material.shader = sand_shader
	_update_world_chunks(true)

func _update_world_chunks(force: bool = false) -> void:
	if not is_instance_valid(car) and not force:
		return
	var world_position := Vector3.ZERO if force else car.global_position
	var center := Vector2i(floori(world_position.x / CHUNK_SIZE), floori(world_position.z / CHUNK_SIZE))
	if not force and center == last_chunk:
		return
	last_chunk = center

	for z in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
		for x in range(-CHUNK_RADIUS, CHUNK_RADIUS + 1):
			var key := center + Vector2i(x, z)
			if not world_chunks.has(key):
				_create_world_chunk(key)

	var remove_keys: Array[Vector2i] = []
	for key in world_chunks.keys():
		var chunk_key: Vector2i = key
		if absi(chunk_key.x - center.x) > CHUNK_KEEP_RADIUS or absi(chunk_key.y - center.y) > CHUNK_KEEP_RADIUS:
			remove_keys.append(chunk_key)
	for key in remove_keys:
		var old_chunk: Node = world_chunks[key]
		world_chunks.erase(key)
		old_chunk.queue_free()

func _terrain_height(world_x: float, world_z: float) -> float:
	var broad := terrain_noise.get_noise_2d(world_x, world_z)
	var fine := terrain_noise.get_noise_2d(world_x * 2.7 + 91.0, world_z * 2.7 - 37.0)
	return broad * 5.0 + fine * 0.8

func _create_world_chunk(key: Vector2i) -> void:
	var chunk := Node3D.new()
	chunk.name = "DesertChunk_%d_%d" % [key.x, key.y]
	chunk.position = Vector3(key.x * CHUNK_SIZE, 0.0, key.y * CHUNK_SIZE)
	add_child(chunk)
	world_chunks[key] = chunk

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var divisions := 32
	var step := CHUNK_SIZE / float(divisions)
	var origin_x := float(key.x) * CHUNK_SIZE
	var origin_z := float(key.y) * CHUNK_SIZE
	for z in range(divisions):
		for x in range(divisions):
			var x0 := x * step
			var x1 := (x + 1) * step
			var z0 := z * step
			var z1 := (z + 1) * step
			var a := Vector3(x0, _terrain_height(origin_x + x0, origin_z + z0), z0)
			var b := Vector3(x0, _terrain_height(origin_x + x0, origin_z + z1), z1)
			var c := Vector3(x1, _terrain_height(origin_x + x1, origin_z + z0), z0)
			var d := Vector3(x1, _terrain_height(origin_x + x1, origin_z + z1), z1)
			surface.add_vertex(a)
			surface.add_vertex(b)
			surface.add_vertex(c)
			surface.add_vertex(c)
			surface.add_vertex(b)
			surface.add_vertex(d)
	surface.generate_normals()
	var terrain_mesh := surface.commit()

	var terrain := MeshInstance3D.new()
	terrain.mesh = terrain_mesh
	terrain.material_override = sand_material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(terrain)

	var ground_body := StaticBody3D.new()
	ground_body.name = "TerrainCollision"
	var collision := CollisionShape3D.new()
	collision.shape = terrain_mesh.create_trimesh_shape()
	ground_body.add_child(collision)
	var ground_physics := PhysicsMaterial.new()
	ground_physics.friction = 1.25
	ground_physics.rough = true
	ground_body.physics_material_override = ground_physics
	chunk.add_child(ground_body)

	_add_chunk_props(chunk, key, origin_x, origin_z)

func _add_chunk_props(chunk: Node3D, key: Vector2i, origin_x: float, origin_z: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.8
	rock_mesh.height = 1.0
	var cactus_mesh := CylinderMesh.new()
	cactus_mesh.top_radius = 0.13
	cactus_mesh.bottom_radius = 0.2
	cactus_mesh.height = 2.2

	var rock_material := StandardMaterial3D.new()
	rock_material.albedo_color = Color(0.38, 0.31, 0.25)
	rock_material.roughness = 1.0
	var cactus_material := StandardMaterial3D.new()
	cactus_material.albedo_color = Color(0.16, 0.28, 0.12)
	cactus_material.roughness = 0.9

	var rocks := MultiMesh.new()
	rocks.transform_format = MultiMesh.TRANSFORM_3D
	rocks.mesh = rock_mesh
	var rock_transforms: Array[Transform3D] = []
	for i in range(22):
		var px := rng.randf_range(5.0, CHUNK_SIZE - 5.0)
		var pz := rng.randf_range(5.0, CHUNK_SIZE - 5.0)
		var wx := origin_x + px
		var wz := origin_z + pz
		if absf(wx) < 9.0:
			continue
		var scale := Vector3(rng.randf_range(0.7, 2.1), rng.randf_range(0.45, 1.0), rng.randf_range(0.7, 1.8))
		var pos := Vector3(px, _terrain_height(wx, wz) + 0.35, pz)
		rock_transforms.append(Transform3D(Basis().scaled(scale), pos))
	rocks.instance_count = rock_transforms.size()
	for i in range(rock_transforms.size()):
		rocks.set_instance_transform(i, rock_transforms[i])
	var rock_instances := MultiMeshInstance3D.new()
	rock_instances.multimesh = rocks
	rock_instances.material_override = rock_material
	rock_instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(rock_instances)

	var cacti := MultiMesh.new()
	cacti.transform_format = MultiMesh.TRANSFORM_3D
	cacti.mesh = cactus_mesh
	var cactus_transforms: Array[Transform3D] = []
	for i in range(7):
		var px := rng.randf_range(8.0, CHUNK_SIZE - 8.0)
		var pz := rng.randf_range(8.0, CHUNK_SIZE - 8.0)
		var wx := origin_x + px
		var wz := origin_z + pz
		if absf(wx) < 10.0:
			continue
		var height := rng.randf_range(1.0, 3.1)
		var scale := Vector3(1.0, height / 2.2, 1.0)
		var pos := Vector3(px, _terrain_height(wx, wz) + height * 0.5, pz)
		cactus_transforms.append(Transform3D(Basis().scaled(scale), pos))
	cacti.instance_count = cactus_transforms.size()
	for i in range(cactus_transforms.size()):
		cacti.set_instance_transform(i, cactus_transforms[i])
	var cactus_instances := MultiMeshInstance3D.new()
	cactus_instances.multimesh = cacti
	cactus_instances.material_override = cactus_material
	cactus_instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(cactus_instances)

func _create_car() -> void:
	car = RallyCarScript.new()
	car.name = "PlayerRallyCar"
	car.position = Vector3(0, 7.0, 0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.25, 3.8)
	collision.shape = shape
	car.add_child(collision)
	add_child(car)
	normal_track_material = StandardMaterial3D.new()
	normal_track_material.albedo_color = Color(0.39, 0.27, 0.17)
	normal_track_material.roughness = 1.0
	normal_track_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	drift_track_material = StandardMaterial3D.new()
	drift_track_material.albedo_color = Color(0.20, 0.13, 0.085)
	drift_track_material.roughness = 1.0
	track_last_positions = [_rear_wheel_world(-1.0), _rear_wheel_world(1.0)]

func _rear_wheel_world(side: float) -> Vector3:
	var p: Vector3 = car.global_transform * Vector3(side * 0.72, -0.43, 1.34)
	p.y = 0.018
	return p

func _update_tire_tracks() -> void:
	if not car or track_last_positions.size() != 2:
		return
	var current := [_rear_wheel_world(-1.0), _rear_wheel_world(1.0)]
	for i in range(2):
		var previous: Vector3 = track_last_positions[i]
		var next: Vector3 = current[i]
		var distance := previous.distance_to(next)
		if distance > 0.28 and distance < 3.0 and car.linear_velocity.length() > 1.5:
			var mark := MeshInstance3D.new()
			var tread := BoxMesh.new()
			tread.size = Vector3(0.17, 0.018, distance + 0.06)
			mark.mesh = tread
			mark.material_override = drift_track_material if car.drift_amount > 0.25 else normal_track_material
			mark.position = (previous + next) * 0.5
			mark.position.y = _terrain_height(mark.position.x, mark.position.z) + 0.025
			mark.look_at(mark.position + (next - previous).normalized(), Vector3.UP)
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mark)
			track_segments.append(mark)
			if track_segments.size() > 420:
				var oldest: MeshInstance3D = track_segments.pop_front()
				oldest.queue_free()
			track_last_positions[i] = next
		elif distance >= 3.0:
			track_last_positions[i] = next

func _create_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.current = true
	add_child(camera)
	camera.global_position = Vector3(0, 5.5, 10.5)
	camera.look_at(Vector3(0, 1, -2), Vector3.UP)

func _create_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	speed_label = Label.new()
	speed_label.text = "000 KM/H"
	speed_label.position = Vector2(22, 20)
	speed_label.add_theme_font_size_override("font_size", 25)
	speed_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.62))
	root.add_child(speed_label)

	help_label = Label.new()
	help_label.text = "GAS TO DRIVE  •  BRAKE + TURN TO DRIFT"
	help_label.position = Vector2(22, 54)
	help_label.add_theme_font_size_override("font_size", 12)
	help_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	root.add_child(help_label)

	_add_touch_button(root, "◀", "left", Vector2(24, -112), Vector2(76, 76), HORIZONTAL_ALIGNMENT_CENTER)
	_add_touch_button(root, "▶", "right", Vector2(110, -112), Vector2(76, 76), HORIZONTAL_ALIGNMENT_CENTER)
	_add_touch_button(root, "BRAKE", "brake", Vector2(-196, -112), Vector2(82, 76), HORIZONTAL_ALIGNMENT_CENTER)
	_add_touch_button(root, "GAS", "gas", Vector2(-104, -112), Vector2(82, 76), HORIZONTAL_ALIGNMENT_CENTER)

func _add_touch_button(parent: Control, caption: String, action: String, offset: Vector2, size: Vector2, alignment: HorizontalAlignment) -> void:
	var button := Button.new()
	button.text = caption
	button.size = size
	button.anchor_left = 0.0 if action in ["left", "right"] else 1.0
	button.anchor_right = button.anchor_left
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = offset.x
	button.offset_right = offset.x + size.x
	button.offset_top = offset.y
	button.offset_bottom = offset.y + size.y
	button.focus_mode = Control.FOCUS_NONE
	button.modulate = Color(1, 1, 1, 0.62)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.035, 0.055, 0.07, 0.88)
	normal.border_color = Color(0.82, 0.59, 0.3, 0.9)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(16)
	button.add_theme_stylebox_override("normal", normal)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.68, 0.32, 0.12, 0.95)
	button.add_theme_stylebox_override("pressed", pressed)
	button.button_down.connect(func(): held[action] = true; button.position.y += 4; button.modulate.a = 1.0)
	button.button_up.connect(func(): held[action] = false; button.position.y -= 4; button.modulate.a = 0.62)
	parent.add_child(button)
