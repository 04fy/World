extends CharacterBody3D
class_name Car

## Signals
signal speed_changed(speed_kmh: float)
signal position_reset()

## Vehicle Configuration
@export_group("Engine")
@export var max_speed: float = 60.0
@export var acceleration: float = 25.0
@export var brake_force: float = 40.0
@export var reverse_speed: float = 15.0
@export var reverse_acceleration: float = 10.0

@export_group("Steering")
@export var max_steer_angle: float = 45.0
@export var steer_speed: float = 3.0
@export var steer_return_speed: float = 5.0
@export var high_speed_steer_limit: float = 0.3

@export_group("Physics")
@export var mass: float = 1500.0
@export var drag_coefficient: float = 0.35
@export var downforce_coefficient: float = 0.1
@export var gravity: float = 9.81

@export_group("Visual")
@export var body_color: Color = Color(0.8, 0.15, 0.15)
@export var wheel_color: Color = Color(0.1, 0.1, 0.1)
@export var rim_color: Color = Color(0.7, 0.7, 0.7)

@export_group("Camera")
@export var camera_distance: float = 8.0
@export var camera_height: float = 3.5
@export var camera_look_ahead: float = 5.0
@export var camera_smoothing: float = 8.0
@export var fov_speed_factor: float = 0.15

## Components
@onready var camera: Camera3D = %Camera3D
@onready var body_mesh: MeshInstance3D = %BodyMesh
@onready var wheel_fl: MeshInstance3D = %WheelFL
@onready var wheel_fr: MeshInstance3D = %WheelFR
@onready var wheel_rl: MeshInstance3D = %WheelRL
@onready var wheel_rr: MeshInstance3D = %WheelRR
@onready var steering_wheel: Node3D = %SteeringWheel

## Internal State
var _current_speed: float = 0.0
var _target_steer: float = 0.0
var _current_steer: float = 0.0
var _wheel_rotation: float = 0.0
var _is_grounded: bool = false
var _last_position: Vector3 = Vector3.ZERO

func _ready() -> void:
	_setup_visuals()
	_last_position = global_position
	_setup_camera()
	
	# Ensure we don't rotate on X/Z axes
	rotation = Vector3.ZERO

func _setup_visuals() -> void:
	# Body material
	var body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = body_color
	body_mat.metallic = 0.3
	body_mat.roughness = 0.4
	body_mesh.material_override = body_mat
	body_mesh.mesh = _create_car_body()
	
	# Wheel material
	var wheel_mat = StandardMaterial3D.new()
	wheel_mat.albedo_color = wheel_color
	wheel_mat.roughness = 0.9
	
	var rim_mat = StandardMaterial3D.new()
	rim_mat.albedo_color = rim_color
	rim_mat.metallic = 0.8
	rim_mat.roughness = 0.2
	
	for wheel in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		wheel.mesh = _create_wheel()
		wheel.material_override = wheel_mat
	
	# Create simple steering wheel indicator
	if steering_wheel:
		var sw_mesh = MeshInstance3D.new()
		sw_mesh.mesh = _create_steering_wheel()
		var sw_mat = StandardMaterial3D.new()
		sw_mat.albedo_color = Color(0.1, 0.1, 0.1)
		sw_mesh.material_override = sw_mat
		steering_wheel.add_child(sw_mesh)

func _create_car_body() -> ArrayMesh:
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	
	# Car body - low poly wedge shape
	var body_color_local = body_color
	
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(body_color_local)
	
	# Dimensions
	var length = 4.2
	var width = 1.9
	var height = 1.3
	var ground_clearance = 0.3
	
	# Bottom
	st.add_vertex(Vector3(-width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	
	# Top (cabin)
	var cabin_height = height * 0.6
	var cabin_width = width * 0.7
	var cabin_length = length * 0.5
	
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	# Front hood
	st.add_vertex(Vector3(-width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	
	# Rear trunk
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	# Sides
	# Left side front
	st.add_vertex(Vector3(-width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	
	# Right side front
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	# Front face
	st.add_vertex(Vector3(-width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, cabin_length/2))
	
	# Rear face
	st.add_vertex(Vector3(-width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	st.add_vertex(Vector3(width/2, ground_clearance, -length/2))
	st.add_vertex(Vector3(cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	st.add_vertex(Vector3(-cabin_width/2, ground_clearance + cabin_height, -cabin_length/2))
	
	st.commit(mesh)
	return mesh

func _create_wheel() -> ArrayMesh:
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	var radius = 0.35
	var width = 0.22
	var segments = 16
	
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	for i in range(segments):
		var a1 = (float(i) / segments) * TAU
		var a2 = (float(i + 1) / segments) * TAU
		
		var c1 = Vector3(cos(a1), sin(a1), 0)
		var c2 = Vector3(cos(a2), sin(a2), 0)
		
		# Tire outer
		st.add_vertex(c1 * radius + Vector3(0, 0, width/2))
		st.add_vertex(c2 * radius + Vector3(0, 0, width/2))
		st.add_vertex(c1 * radius + Vector3(0, 0, -width/2))
		
		st.add_vertex(c2 * radius + Vector3(0, 0, width/2))
		st.add_vertex(c2 * radius + Vector3(0, 0, -width/2))
		st.add_vertex(c1 * radius + Vector3(0, 0, -width/2))
		
		# Tire inner
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, width/2))
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, -width/2))
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, width/2))
		
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, width/2))
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, -width/2))
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, -width/2))
		
		# Side walls
		st.add_vertex(c1 * radius + Vector3(0, 0, width/2))
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, width/2))
		st.add_vertex(c2 * radius + Vector3(0, 0, width/2))
		
		st.add_vertex(c2 * radius + Vector3(0, 0, width/2))
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, width/2))
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, width/2))
		
		st.add_vertex(c2 * radius + Vector3(0, 0, -width/2))
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, -width/2))
		st.add_vertex(c1 * radius + Vector3(0, 0, -width/2))
		
		st.add_vertex(c1 * radius + Vector3(0, 0, -width/2))
		st.add_vertex(c2 * (radius * 0.55) + Vector3(0, 0, -width/2))
		st.add_vertex(c1 * (radius * 0.55) + Vector3(0, 0, -width/2))
	
	st.commit(mesh)
	return mesh

func _create_steering_wheel() -> ArrayMesh:
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	var radius = 0.18
	var thickness = 0.02
	var segments = 16
	
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.1, 0.1, 0.1))
	
	for i in range(segments):
		var a1 = (float(i) / segments) * TAU
		var a2 = (float(i + 1) / segments) * TAU
		
		var c1 = Vector3(cos(a1), sin(a1), 0)
		var c2 = Vector3(cos(a2), sin(a2), 0)
		
		st.add_vertex(c1 * (radius - thickness) + Vector3(0, 0, -thickness/2))
		st.add_vertex(c2 * (radius - thickness) + Vector3(0, 0, -thickness/2))
		st.add_vertex(c1 * (radius + thickness) + Vector3(0, 0, -thickness/2))
		
		st.add_vertex(c2 * (radius - thickness) + Vector3(0, 0, -thickness/2))
		st.add_vertex(c2 * (radius + thickness) + Vector3(0, 0, -thickness/2))
		st.add_vertex(c1 * (radius + thickness) + Vector3(0, 0, -thickness/2))
		
		st.add_vertex(c1 * (radius + thickness) + Vector3(0, 0, thickness/2))
		st.add_vertex(c2 * (radius + thickness) + Vector3(0, 0, thickness/2))
		st.add_vertex(c1 * (radius - thickness) + Vector3(0, 0, thickness/2))
		
		st.add_vertex(c2 * (radius + thickness) + Vector3(0, 0, thickness/2))
		st.add_vertex(c2 * (radius - thickness) + Vector3(0, 0, thickness/2))
		st.add_vertex(c1 * (radius - thickness) + Vector3(0, 0, thickness/2))
	
	st.commit(mesh)
	return mesh

func _setup_camera() -> void:
	camera.position = Vector3(0, camera_height, camera_distance)
	camera.look_at(Vector3(0, camera_height * 0.5, -camera_look_ahead), Vector3.UP)
	camera.fov = 70.0
	camera.near = 0.1
	camera.far = 5000.0

func _physics_process(delta: float) -> void:
	_handle_input(delta)
	_apply_physics(delta)
	_update_visuals(delta)
	_update_camera(delta)
	_update_speedometer()

func _handle_input(delta: float) -> void:
	var input_accel = 0.0
	var input_steer = 0.0
	
	# Keyboard/Gamepad input
	if Input.is_action_pressed("accelerate"):
		input_accel += 1.0
	if Input.is_action_pressed("brake"):
		input_accel -= 1.0
	if Input.is_action_pressed("steer_left"):
		input_steer -= 1.0
	if Input.is_action_pressed("steer_right"):
		input_steer += 1.0
	
	# Touch input from HUD (via global signals or direct check)
	# The HUD will call set_input_values directly
	
	_target_steer = input_steer
	
	# Acceleration logic
	if input_accel > 0:
		if _current_speed >= 0:
			_current_speed += acceleration * delta
		else:
			_current_speed += brake_force * 2.0 * delta
	elif input_accel < 0:
		if _current_speed <= 0:
			_current_speed -= reverse_acceleration * delta
		else:
			_current_speed -= brake_force * delta
	else:
		# Natural deceleration
		if _current_speed > 0:
			_current_speed = max(0, _current_speed - drag_coefficient * 5.0 * delta)
		elif _current_speed < 0:
			_current_speed = min(0, _current_speed + drag_coefficient * 5.0 * delta)
	
	# Clamp speed
	var max_fwd = max_speed
	var max_rev = -reverse_speed
	if _current_speed > max_fwd:
		_current_speed = max_fwd
	elif _current_speed < max_rev:
		_current_speed = max_rev

func _apply_physics(delta: float) -> void:
	# Smooth steering
	var steer_limit = 1.0
	if abs(_current_speed) > max_speed * 0.5:
		steer_limit = lerp(1.0, high_speed_steer_limit, (abs(_current_speed) - max_speed * 0.5) / (max_speed * 0.5))
	
	var target_steer_clamped = clamp(_target_steer, -1.0, 1.0) * steer_limit
	
	if abs(_target_steer) < 0.05:
		_current_steer = lerp(_current_steer, 0.0, steer_return_speed * delta)
	else:
		_current_steer = lerp(_current_steer, target_steer_clamped, steer_speed * delta)
	
	# Calculate movement
	var forward = -global_transform.basis.z
	var velocity = forward * _current_speed
	
	# Apply steering rotation
	if abs(_current_steer) > 0.01 and abs(_current_speed) > 0.5:
		var turn_radius = 4.5 / sin(deg_to_rad(max_steer_angle * abs(_current_steer)))
		var angular_velocity = _current_speed / turn_radius * sign(_current_steer)
		rotate_y(angular_velocity * delta)
	
	# Apply gravity and ground check
	velocity.y -= gravity * delta
	
	# Raycast for ground
	var ray_origin = global_position + Vector3(0, 1.0, 0)
	var ray_end = global_position + Vector3(0, -2.0, 0)
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 1
	query.exclude = [self.get_rid()]
	var result = space_state.intersect_ray(query)
	
	_is_grounded = false
	if result:
		var hit_pos = result.position
		var hit_normal = result.normal
		if hit_pos.y > global_position.y - 1.5:
			_is_grounded = true
			# Align to ground normal slightly
			var target_up = hit_normal
			var current_up = global_transform.basis.y
			var new_up = current_up.lerp(target_up, 5.0 * delta)
			var new_forward = -global_transform.basis.z
			new_forward = (new_forward - new_up * new_forward.dot(new_up)).normalized()
			var new_basis = Basis(new_forward, new_up, new_forward.cross(new_up))
			global_transform.basis = new_basis
			global_position.y = hit_pos.y + 0.3
	
	velocity = global_transform.basis * Vector3(0, velocity.y, _current_speed)
	velocity = velocity.slide(global_transform.basis.y)
	
	set_velocity(velocity)
	move_and_slide()

func _update_visuals(delta: float) -> void:
	# Wheel rotation
	var wheel_radius = 0.35
	_wheel_rotation += _current_speed / wheel_radius * delta
	
	var wheel_rot_quat = Quaternion(Vector3(1, 0, 0), _wheel_rotation)
	
	for wheel in [wheel_fl, wheel_fr]:
		wheel.rotation = wheel_rot_quat
		# Steering visual
		var steer_quat = Quaternion(Vector3(0, 1, 0), _current_steer * deg_to_rad(max_steer_angle))
		wheel.rotation = steer_quat * wheel_rot_quat
	
	for wheel in [wheel_rl, wheel_rr]:
		wheel.rotation = wheel_rot_quat
	
	# Steering wheel animation
	if steering_wheel:
		steering_wheel.rotation.y = _current_steer * deg_to_rad(max_steer_angle) * 2.5
	
	# Body lean (visual only)
	var lean_amount = _current_steer * (_current_speed / max_speed) * 0.08
	body_mesh.rotation.z = lerp(body_mesh.rotation.z, lean_amount, 5.0 * delta)

func _update_camera(delta: float) -> void:
	var target_pos = global_position + Vector3(0, camera_height, 0) - global_transform.basis.z * camera_distance
	var current_pos = camera.global_position
	camera.global_position = current_pos.lerp(target_pos, camera_smoothing * delta)
	
	var look_at_pos = global_position + Vector3(0, camera_height * 0.5, 0) - global_transform.basis.z * camera_look_ahead
	var direction = (camera.global_position.direction_to(look_at_pos))
	var target_rot = direction.get_rotation()
	camera.global_rotation = camera.global_rotation.lerp(target_rot, camera_smoothing * delta)
	
	# FOV speed effect
	var speed_ratio = abs(_current_speed) / max_speed
	var target_fov = lerp(70.0, 85.0, speed_ratio * fov_speed_factor)
	camera.fov = lerp(camera.fov, target_fov, 3.0 * delta)

func _update_speedometer() -> void:
	var speed_kmh = abs(_current_speed) * 3.6
	speed_changed.emit(speed_kmh)

func set_input_values(accel: float, steer: float) -> void:
	# Called from HUD for touch input
	# This overrides keyboard input when touch is active
	pass

func reset_position() -> void:
	global_position = Vector3(0, 2, 0)
	rotation = Vector3.ZERO
	_current_speed = 0.0
	_current_steer = 0.0
	_target_steer = 0.0
	set_velocity(Vector3.ZERO)
	position_reset.emit()

func get_speed_kmh() -> float:
	return abs(_current_speed) * 3.6

func get_current_speed() -> float:
	return _current_speed

func get_max_speed() -> float:
	return max_speed