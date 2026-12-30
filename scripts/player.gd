extends CharacterBody3D
class_name HearthPlayer

## Third-person lamplighter. The collider is a simple capsule, while the visible
## character is a small set of low-poly parts with procedural walk and jump motion.

signal jumped
signal landed

const SPEED := 5.7
const GROUND_ACCEL := 36.0
const AIR_ACCEL := 18.0
const GROUND_FRICTION := 32.0
const JUMP_VELOCITY := 7.4
const GRAVITY_UP := 21.0
const GRAVITY_DOWN := 27.0
const MAX_FALL_SPEED := 26.0
const TURN_SPEED := 14.0
const COYOTE_TIME := 0.11
const JUMP_BUFFER_TIME := 0.12
const FALL_RESET_Y := -4.0

var controls_enabled := false
var facing := Vector3(0.0, 0.0, -1.0)
var spawn_point := Vector3(0.0, 0.08, 13.0)

var visual: Node3D
var rig: Node3D
var lantern_pivot: Node3D
var lantern_light: OmniLight3D

var _walk_phase := 0.0
var _lantern_sway := 0.0
var _squash := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _was_on_floor := true


func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.3
	safe_margin = 0.02
	_build_collider()
	_build_visuals()
	_apply_facing(true)


func _build_collider() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.36
	shape.height = 1.28
	var collision := CollisionShape3D.new()
	collision.name = "BodyCollision"
	collision.shape = shape
	collision.position = Vector3(0.0, 0.66, 0.0)
	add_child(collision)


func _material(color: Color, roughness: float = 0.82, emission_color: Color = Color.BLACK,
		emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission_color
		mat.emission_energy_multiplier = emission_energy
	return mat


func _sphere(radius: float, mat: Material, parent: Node3D, pos: Vector3,
		scale_v: Vector3 = Vector3.ONE, shadow: bool = true, segments: int = 16) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = max(4, segments / 2)
	return _mesh(mesh, mat, parent, pos, Vector3.ZERO, scale_v, shadow)


func _cylinder(top: float, bottom: float, height: float, mat: Material, parent: Node3D,
		pos: Vector3, rot: Vector3 = Vector3.ZERO, segments: int = 16, shadow: bool = true) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return _mesh(mesh, mat, parent, pos, rot, Vector3.ONE, shadow)


func _mesh(mesh: Mesh, mat: Material, parent: Node3D, pos: Vector3, rot: Vector3,
		scale_v: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_v
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_visuals() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	rig = Node3D.new()
	rig.name = "Rig"
	visual.add_child(rig)

	var coat := _material(Color(0.82, 0.34, 0.14), 0.86)
	var coat_dark := _material(Color(0.62, 0.23, 0.1), 0.9)
	var boot := _material(Color(0.16, 0.1, 0.08), 0.85)
	var skin := _material(Color(0.95, 0.73, 0.55), 0.82)
	var skin_dark := _material(Color(0.88, 0.62, 0.46), 0.85)
	var cheek := _material(Color(0.94, 0.52, 0.42), 0.9)
	var hair := _material(Color(0.21, 0.11, 0.065), 0.92)
	var hat := _material(Color(0.075, 0.26, 0.3), 0.78)
	var hat_band := _material(Color(0.98, 0.67, 0.22), 0.62)
	var scarf := _material(Color(0.84, 0.24, 0.17), 0.9)
	var brass := _material(Color(0.94, 0.65, 0.22), 0.32)
	brass.metallic = 0.8
	var eye := _material(Color(0.07, 0.055, 0.05), 0.35)
	var white := _material(Color(1.0, 0.97, 0.9), 0.5)
	var metal := _material(Color(0.09, 0.085, 0.095), 0.42)
	metal.metallic = 0.55
	var glow := _material(Color(1.0, 0.7, 0.32), 0.25, Color(1.0, 0.6, 0.24), 3.6)

	# Boots
	_cylinder(0.115, 0.15, 0.21, boot, rig, Vector3(-0.17, 0.105, 0.045), Vector3.ZERO, 14)
	_cylinder(0.115, 0.15, 0.21, boot, rig, Vector3(0.17, 0.105, 0.045), Vector3.ZERO, 14)

	# Coat body and shoulders
	_cylinder(0.275, 0.44, 0.84, coat, rig, Vector3(0.0, 0.63, 0.0), Vector3.ZERO, 20)
	_cylinder(0.455, 0.455, 0.07, coat_dark, rig, Vector3(0.0, 0.245, 0.0), Vector3.ZERO, 20)
	_sphere(0.3, coat, rig, Vector3(0.0, 1.04, 0.0), Vector3(1.0, 0.86, 0.8))
	for i in 2:
		_sphere(0.036, brass, rig, Vector3(0.0, 0.68 + i * 0.17, 0.355 - i * 0.032), Vector3.ONE, false, 10)

	# Scarf
	var scarf_ring := TorusMesh.new()
	scarf_ring.inner_radius = 0.15
	scarf_ring.outer_radius = 0.32
	scarf_ring.rings = 24
	scarf_ring.ring_segments = 10
	_mesh(scarf_ring, scarf, rig, Vector3(0.0, 1.15, 0.0), Vector3(0.12, 0.0, 0.0))
	_mesh(_box_mesh(Vector3(0.13, 0.44, 0.065)), scarf, rig, Vector3(0.18, 1.0, 0.21), Vector3(0.22, 0.0, -0.14))

	# Head, hair, face
	_sphere(0.255, skin, rig, Vector3(0.0, 1.35, 0.0), Vector3.ONE, true, 20)
	_sphere(0.27, hair, rig, Vector3(0.0, 1.41, -0.06), Vector3(1.03, 0.83, 1.0), true, 20)
	_sphere(0.16, hair, rig, Vector3(0.0, 1.53, 0.13), Vector3(1.25, 0.5, 0.72), true, 16)
	_sphere(0.06, skin_dark, rig, Vector3(-0.255, 1.34, 0.0), Vector3(0.75, 1.0, 1.0), false, 10)
	_sphere(0.06, skin_dark, rig, Vector3(0.255, 1.34, 0.0), Vector3(0.75, 1.0, 1.0), false, 10)
	_sphere(0.035, eye, rig, Vector3(-0.085, 1.375, 0.232), Vector3(1.0, 1.25, 0.65), false, 12)
	_sphere(0.035, eye, rig, Vector3(0.085, 1.375, 0.232), Vector3(1.0, 1.25, 0.65), false, 12)
	_sphere(0.012, white, rig, Vector3(-0.075, 1.39, 0.252), Vector3.ONE, false, 8)
	_sphere(0.012, white, rig, Vector3(0.095, 1.39, 0.252), Vector3.ONE, false, 8)
	_sphere(0.05, skin_dark, rig, Vector3(0.0, 1.32, 0.265), Vector3(0.9, 0.85, 0.85), false, 10)
	_sphere(0.055, cheek, rig, Vector3(-0.155, 1.3, 0.195), Vector3(1.0, 0.62, 0.45), false, 10)
	_sphere(0.055, cheek, rig, Vector3(0.155, 1.3, 0.195), Vector3(1.0, 0.62, 0.45), false, 10)

	# Wide-brimmed lamplighter hat
	_cylinder(0.45, 0.45, 0.05, hat, rig, Vector3(0.0, 1.6, 0.0), Vector3.ZERO, 24)
	_cylinder(0.2, 0.31, 0.44, hat, rig, Vector3(0.0, 1.84, 0.0), Vector3.ZERO, 20)
	_cylinder(0.315, 0.32, 0.075, hat_band, rig, Vector3(0.0, 1.66, 0.0), Vector3.ZERO, 20)
	_sphere(0.075, brass, rig, Vector3(0.285, 1.68, 0.1), Vector3(0.55, 0.85, 0.7), false, 12)

	# Arms
	var left_arm := CapsuleMesh.new()
	left_arm.radius = 0.1
	left_arm.height = 0.58
	left_arm.radial_segments = 12
	left_arm.rings = 4
	_mesh(left_arm, coat, rig, Vector3(-0.36, 0.94, 0.02), Vector3(0.0, 0.0, 0.28))
	_sphere(0.095, skin, rig, Vector3(-0.44, 0.68, 0.03), Vector3.ONE, false, 12)
	_mesh(left_arm, coat, rig, Vector3(0.38, 0.94, 0.1), Vector3(0.18, 0.0, -0.58))

	# Lantern arm and hanging lantern
	lantern_pivot = Node3D.new()
	lantern_pivot.name = "LanternPivot"
	lantern_pivot.position = Vector3(0.53, 0.9, 0.21)
	rig.add_child(lantern_pivot)
	_sphere(0.095, skin, lantern_pivot, Vector3(0.0, -0.02, 0.0), Vector3.ONE, false, 12)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.07
	handle.outer_radius = 0.108
	handle.rings = 18
	handle.ring_segments = 8
	_mesh(handle, metal, lantern_pivot, Vector3(0.0, -0.06, 0.0), Vector3(PI / 2.0, 0.0, 0.0))
	_cylinder(0.04, 0.16, 0.13, metal, lantern_pivot, Vector3(0.0, -0.17, 0.0), Vector3.ZERO, 12)
	_cylinder(0.085, 0.105, 0.22, glow, lantern_pivot, Vector3(0.0, -0.335, 0.0), Vector3.ZERO, 14, false)
	for bx in [-1.0, 1.0]:
		for bz in [-1.0, 1.0]:
			_mesh(_box_mesh(Vector3(0.025, 0.26, 0.025)), metal, lantern_pivot,
				Vector3(bx * 0.105, -0.335, bz * 0.105), Vector3.ZERO, Vector3.ONE, false)
	_cylinder(0.12, 0.12, 0.055, metal, lantern_pivot, Vector3(0.0, -0.475, 0.0), Vector3.ZERO, 14)
	_cylinder(0.015, 0.065, 0.075, metal, lantern_pivot, Vector3(0.0, -0.54, 0.0), Vector3.ZERO, 12, false)

	lantern_light = OmniLight3D.new()
	lantern_light.name = "LanternLight"
	lantern_light.light_color = Color(1.0, 0.64, 0.3)
	lantern_light.light_energy = 1.45
	lantern_light.omni_range = 5.6
	lantern_light.omni_attenuation = 1.35
	lantern_light.shadow_enabled = false
	lantern_light.position = Vector3(0.0, -0.33, 0.0)
	lantern_pivot.add_child(lantern_light)


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _apply_facing(snap: bool = false) -> void:
	if visual == null:
		return
	var target_yaw := atan2(facing.x, facing.z)
	if snap:
		visual.rotation.y = target_yaw
	else:
		var weight := 1.0 - exp(-TURN_SPEED * get_process_delta_time())
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, weight)


func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	var input_vec := Vector2.ZERO
	if controls_enabled:
		input_vec = Input.get_vector("move_left", "move_right", "move_up", "move_down", 0.2)

	var move_dir := Vector3.ZERO
	if input_vec.length() > 0.05:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var forward := -cam.global_transform.basis.z
			forward.y = 0.0
			forward = forward.normalized()
			var right := cam.global_transform.basis.x
			right.y = 0.0
			right = right.normalized()
			move_dir = right * input_vec.x + forward * (-input_vec.y)
			if move_dir.length() > 1.0:
				move_dir = move_dir.normalized()

	# Vertical motion. Short coyote time and a jump buffer keep jumps responsive.
	if on_floor:
		if velocity.y < 0.0:
			velocity.y = 0.0
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - delta)
		var gravity := GRAVITY_UP if velocity.y > 0.0 else GRAVITY_DOWN
		velocity.y = maxf(velocity.y - gravity * delta, -MAX_FALL_SPEED)

	if controls_enabled:
		if Input.is_action_just_pressed("jump"):
			_jump_buffer = JUMP_BUFFER_TIME
		if Input.is_action_just_released("jump") and velocity.y > 3.4:
			velocity.y = 3.4
	else:
		_jump_buffer = 0.0
	_jump_buffer = maxf(0.0, _jump_buffer - delta)

	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		_coyote = 0.0
		_jump_buffer = 0.0
		_squash = -0.11
		jumped.emit()

	# Horizontal motion
	if move_dir.length() > 0.05:
		var target := move_dir * SPEED
		var accel := GROUND_ACCEL if on_floor else AIR_ACCEL
		velocity.x = move_toward(velocity.x, target.x, accel * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * delta)
		facing = move_dir.normalized()
	else:
		var friction := GROUND_FRICTION if on_floor else AIR_ACCEL * 0.5
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)

	var fall_speed := -velocity.y
	move_and_slide()

	var now_on_floor := is_on_floor()
	if now_on_floor and not _was_on_floor and fall_speed > 4.0:
		_squash = clampf(fall_speed / 44.0, 0.06, 0.2)
		landed.emit()
	_was_on_floor = now_on_floor

	if global_position.y < FALL_RESET_Y:
		reset_to(spawn_point)


func _process(delta: float) -> void:
	if visual == null:
		return
	_apply_facing(false)

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := is_on_floor() and horizontal_speed > 0.4 and controls_enabled

	if moving:
		_walk_phase += delta * (6.4 + horizontal_speed * 0.86)

	var bob := absf(sin(_walk_phase)) * 0.055 if moving else 0.0
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-9.0 * delta))
	rig.position.y = bob
	rig.scale = Vector3(1.0 + _squash * 0.45, 1.0 - _squash, 1.0 + _squash * 0.45)

	var lean := 0.0
	if not is_on_floor():
		lean = clampf(-velocity.y * 0.018, -0.14, 0.12)
	elif moving:
		lean = 0.085 * (horizontal_speed / SPEED)
	rig.rotation.x = lerpf(rig.rotation.x, lean, 1.0 - exp(-10.0 * delta))
	var roll_target := -sin(_walk_phase) * 0.028 if moving else 0.0
	rig.rotation.z = lerpf(rig.rotation.z, roll_target, 1.0 - exp(-8.0 * delta))

	var sway_target := sin(_walk_phase) * 0.34 if moving else sin(Time.get_ticks_msec() * 0.0021) * 0.035
	_lantern_sway = lerpf(_lantern_sway, sway_target, 1.0 - exp(-8.0 * delta))
	lantern_pivot.rotation.x = _lantern_sway
	lantern_pivot.rotation.z = sin(_walk_phase * 0.5) * 0.05 if moving else 0.0


func reset_to(point: Vector3) -> void:
	spawn_point = point
	global_position = point + Vector3(0.0, 0.08, 0.0)
	velocity = Vector3.ZERO
	facing = Vector3(0.0, 0.0, -1.0)
	_walk_phase = 0.0
	_lantern_sway = 0.0
	_squash = 0.0
	_coyote = 0.0
	_jump_buffer = 0.0
	_was_on_floor = true
	if rig != null:
		rig.position = Vector3.ZERO
		rig.rotation = Vector3.ZERO
		rig.scale = Vector3.ONE
	if lantern_pivot != null:
		lantern_pivot.rotation = Vector3.ZERO
	_apply_facing(true)
	reset_physics_interpolation()


func stop() -> void:
	controls_enabled = false
	velocity.x = 0.0
	velocity.z = 0.0
