extends Node3D
class_name WorldBuilder

## Builds the garden around the imported Blender house. Everything here is made
## from shared, lightweight primitive meshes so the project stays small and the
## web build starts quickly.

const YARD_HALF_X := 16.25
const YARD_FRONT_Z := 23.2
const YARD_BACK_Z := 0.72
const POND_CENTER := Vector2(8.6, 7.8)
const POND_RADIUS := 3.15
const WELL_POS := Vector2(4.2, 19.8)
const BENCH_POS := Vector2(-4.9, 20.3)
const DOOR_OPEN_ANGLE := 1.92

var glow_texture: GradientTexture2D
var window_glows: Array[MeshInstance3D] = []
var porch_lights: Array[OmniLight3D] = []
var garden_lights: Array[OmniLight3D] = []
var reserved_spots: Array[Vector3] = []
var interior: HouseInterior
var door_leaf: Node3D
var door_body: StaticBody3D
var door_shape: CollisionShape3D
var door_is_open := false
var window_glass_mats: Array[StandardMaterial3D] = []
var _house: Node3D
var _door_angle := 0.0
var _door_target := 0.0
var _indoor_view := false

var _mat_cache: Dictionary = {}
var _window_glow_mat: StandardMaterial3D
var _amber_glow_mat: StandardMaterial3D
var _lamp_glow_mat: StandardMaterial3D
var _firefly_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _tree_spots: Array[Vector2] = []
var _decoration_root: Node3D
var _far_root: Node3D
var _glow_level := 0.0
var _glow_boost := 0.0
var _time := 0.0

var _trunk_mesh: CylinderMesh
var _pine_meshes: Array[CylinderMesh] = []
var _round_trunk_mesh: CylinderMesh
var _round_meshes: Array[SphereMesh] = []
var _flower_stem_mesh: CylinderMesh
var _flower_bloom_mesh: SphereMesh
var _tuft_mesh: CylinderMesh
var _path_mesh: CylinderMesh


func build() -> void:
	_rng.seed = 20261229
	_make_glow_texture()
	_prepare_shared_meshes()
	_build_sky_and_lights()
	_build_ground()
	_build_house()
	_build_interior()
	_build_pond()
	_build_well()
	_build_bench_and_mailbox()
	_build_lantern_posts()
	_build_trees()
	_build_fence_and_walls()
	_build_decor()
	_build_ambient_effects()


func _process(delta: float) -> void:
	_time += delta
	if _window_glow_mat != null:
		var pulse := 0.035 * sin(_time * 2.2) * _glow_boost
		var alpha := clampf(lerpf(0.05, 0.32, _glow_level) + 0.18 * _glow_boost + pulse, 0.0, 1.0)
		_window_glow_mat.albedo_color = Color(1.0, 0.72, 0.38, alpha)
	for light in porch_lights:
		light.light_energy = 0.8 + 1.1 * _glow_level + (2.4 + 0.35 * sin(_time * 3.0)) * _glow_boost
	for light in garden_lights:
		light.light_energy = 0.95 + 0.45 * _glow_level + 0.5 * _glow_boost
	for mat in window_glass_mats:
		mat.emission_energy_multiplier = 0.5 + 0.7 * _glow_level + 1.3 * _glow_boost
	# The additive window halos are made for the outside view. From inside the
	# room they would block the view of the garden, so they hide indoors.
	for halo in window_glows:
		halo.visible = not _indoor_view
	# Swing the front door toward its open or shut angle.
	if absf(_door_angle - _door_target) > 0.0005:
		_door_angle = move_toward(_door_angle, _door_target, delta * 3.4)
		_apply_door()
	if interior != null:
		interior.update(delta, _time, _glow_level, _glow_boost)


func set_indoor_view(value: bool) -> void:
	_indoor_view = value


func set_glow(level: float, boost: float = 0.0) -> void:
	_glow_level = clampf(level, 0.0, 1.0)
	_glow_boost = clampf(boost, 0.0, 1.0)


# ---------------------------------------------------------------------------
# Shared materials and meshes
# ---------------------------------------------------------------------------
func _make_glow_texture() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gradient.add_point(0.32, Color(1.0, 1.0, 1.0, 0.56))
	gradient.add_point(0.66, Color(1.0, 1.0, 1.0, 0.15))
	glow_texture = GradientTexture2D.new()
	glow_texture.gradient = gradient
	glow_texture.width = 128
	glow_texture.height = 128
	glow_texture.fill = GradientTexture2D.FILL_RADIAL
	glow_texture.fill_from = Vector2(0.5, 0.5)
	glow_texture.fill_to = Vector2(1.0, 0.5)


func _make_billboard_material(color: Color, additive: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = glow_texture
	mat.albedo_color = color
	mat.disable_receive_shadows = true
	return mat


func _mat(key: String) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	match key:
		"grass":
			m.albedo_color = Color(0.23, 0.4, 0.17)
			m.roughness = 0.97
		"far_grass":
			m.albedo_color = Color(0.11, 0.22, 0.14)
			m.roughness = 1.0
		"path":
			m.albedo_color = Color(0.63, 0.56, 0.43)
			m.roughness = 0.95
		"stone":
			m.albedo_color = Color(0.42, 0.41, 0.4)
			m.roughness = 0.95
		"stone_light":
			m.albedo_color = Color(0.56, 0.54, 0.5)
			m.roughness = 0.94
		"water":
			m.albedo_color = Color(0.09, 0.36, 0.43, 0.92)
			m.roughness = 0.1
			m.metallic = 0.18
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"water_light":
			m.albedo_color = Color(0.3, 0.62, 0.64, 0.3)
			m.roughness = 0.15
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"ripple":
			m.albedo_color = Color(0.68, 0.88, 0.84, 0.32)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"lily":
			m.albedo_color = Color(0.16, 0.42, 0.22)
			m.roughness = 0.8
		"trunk":
			m.albedo_color = Color(0.27, 0.16, 0.1)
			m.roughness = 0.95
		"pine_dark":
			m.albedo_color = Color(0.055, 0.19, 0.13)
			m.roughness = 0.94
		"pine_mid":
			m.albedo_color = Color(0.075, 0.25, 0.15)
			m.roughness = 0.94
		"pine_light":
			m.albedo_color = Color(0.11, 0.32, 0.18)
			m.roughness = 0.94
		"round_dark":
			m.albedo_color = Color(0.09, 0.3, 0.13)
			m.roughness = 0.94
		"round_mid":
			m.albedo_color = Color(0.15, 0.4, 0.16)
			m.roughness = 0.94
		"round_light":
			m.albedo_color = Color(0.29, 0.5, 0.19)
			m.roughness = 0.94
		"fence":
			m.albedo_color = Color(0.82, 0.74, 0.59)
			m.roughness = 0.88
		"fence_dark":
			m.albedo_color = Color(0.56, 0.42, 0.27)
			m.roughness = 0.9
		"wood":
			m.albedo_color = Color(0.38, 0.23, 0.12)
			m.roughness = 0.86
		"wood_light":
			m.albedo_color = Color(0.56, 0.37, 0.2)
			m.roughness = 0.86
		"metal":
			m.albedo_color = Color(0.08, 0.08, 0.09)
			m.roughness = 0.45
			m.metallic = 0.6
		"lamp_glass":
			m.albedo_color = Color(1.0, 0.76, 0.42)
			m.roughness = 0.3
			m.emission_enabled = true
			m.emission = Color(1.0, 0.6, 0.26)
			m.emission_energy_multiplier = 2.8
		"flower_stem":
			m.albedo_color = Color(0.2, 0.42, 0.15)
			m.roughness = 0.95
		"flower_red":
			m.albedo_color = Color(0.9, 0.24, 0.2)
			m.roughness = 0.8
		"flower_yellow":
			m.albedo_color = Color(1.0, 0.77, 0.22)
			m.roughness = 0.8
		"flower_pink":
			m.albedo_color = Color(0.94, 0.48, 0.62)
			m.roughness = 0.8
		"flower_cream":
			m.albedo_color = Color(0.98, 0.92, 0.8)
			m.roughness = 0.8
		"flower_blue":
			m.albedo_color = Color(0.48, 0.6, 0.95)
			m.roughness = 0.8
		"tuft":
			m.albedo_color = Color(0.32, 0.5, 0.2)
			m.roughness = 0.96
		"mailbox":
			m.albedo_color = Color(0.68, 0.2, 0.15)
			m.roughness = 0.65
		"rope":
			m.albedo_color = Color(0.67, 0.54, 0.36)
			m.roughness = 0.95
		_:
			m.albedo_color = Color(0.7, 0.7, 0.7)
	_mat_cache[key] = m
	return m


func _prepare_shared_meshes() -> void:
	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.24
	_trunk_mesh.bottom_radius = 0.38
	_trunk_mesh.height = 2.5
	_trunk_mesh.radial_segments = 8
	_trunk_mesh.rings = 1

	var tier_specs := [
		[1.75, 2.05, 2.75],
		[1.36, 1.74, 3.85],
		[0.96, 1.46, 4.9],
	]
	for spec in tier_specs:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = float(spec[0])
		cone.height = float(spec[1])
		cone.radial_segments = 9
		cone.rings = 1
		_pine_meshes.append(cone)

	_round_trunk_mesh = CylinderMesh.new()
	_round_trunk_mesh.top_radius = 0.24
	_round_trunk_mesh.bottom_radius = 0.4
	_round_trunk_mesh.height = 3.0
	_round_trunk_mesh.radial_segments = 9
	_round_trunk_mesh.rings = 1

	for spec in [[1.55, 10, 6], [1.15, 10, 6], [1.05, 10, 6], [0.92, 10, 6]]:
		var blob := SphereMesh.new()
		blob.radius = float(spec[0])
		blob.height = float(spec[0]) * 2.0
		blob.radial_segments = int(spec[1])
		blob.rings = int(spec[2])
		_round_meshes.append(blob)

	_flower_stem_mesh = CylinderMesh.new()
	_flower_stem_mesh.top_radius = 0.018
	_flower_stem_mesh.bottom_radius = 0.025
	_flower_stem_mesh.height = 0.34
	_flower_stem_mesh.radial_segments = 6
	_flower_stem_mesh.rings = 1

	_flower_bloom_mesh = SphereMesh.new()
	_flower_bloom_mesh.radius = 0.095
	_flower_bloom_mesh.height = 0.19
	_flower_bloom_mesh.radial_segments = 8
	_flower_bloom_mesh.rings = 4

	_tuft_mesh = CylinderMesh.new()
	_tuft_mesh.top_radius = 0.0
	_tuft_mesh.bottom_radius = 0.12
	_tuft_mesh.height = 0.3
	_tuft_mesh.radial_segments = 5
	_tuft_mesh.rings = 1

	_path_mesh = CylinderMesh.new()
	_path_mesh.top_radius = 0.52
	_path_mesh.bottom_radius = 0.55
	_path_mesh.height = 0.055
	_path_mesh.radial_segments = 10
	_path_mesh.rings = 1


# ---------------------------------------------------------------------------
# Small mesh helpers
# ---------------------------------------------------------------------------
func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _cyl_mesh(top: float, bottom: float, height: float, segments: int = 12) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh


func _add_mesh(mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material, parent: Node = null,
		shadow: bool = true, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	if parent == null:
		parent = self
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_v
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null,
		rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	return _add_mesh(_box_mesh(size), pos, rot, mat, parent, shadow)


func _add_cyl(top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		parent: Node = null, rot: Vector3 = Vector3.ZERO, shadow: bool = true,
		segments: int = 12, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	return _add_mesh(_cyl_mesh(top, bottom, height, segments), pos, rot, mat, parent, shadow, scale_v)


func _add_sphere(radius: float, pos: Vector3, mat: Material, parent: Node = null,
		scale_v: Vector3 = Vector3.ONE, shadow: bool = true, segments: int = 12) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(4, segments / 2)
	return _add_mesh(mesh, pos, Vector3.ZERO, mat, parent, shadow, scale_v)


func _add_glow(pos: Vector3, size: float, mat: Material, parent: Node = null) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	return _add_mesh(quad, pos, Vector3.ZERO, mat, parent, false)


func _collider_box(center: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = center
	collision.rotation = rot
	body.add_child(collision)
	add_child(body)


func _collider_cylinder(center: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	collision.position = center
	body.add_child(collision)
	add_child(body)


static func path_x(z: float) -> float:
	return 0.55 * sin((z - 6.5) * 0.62)


# ---------------------------------------------------------------------------
# Sky, lights and ground
# ---------------------------------------------------------------------------
func _build_sky_and_lights() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.085, 0.145, 0.31)
	sky_mat.sky_horizon_color = Color(0.93, 0.55, 0.35)
	sky_mat.sky_curve = 0.11
	sky_mat.ground_bottom_color = Color(0.07, 0.09, 0.15)
	sky_mat.ground_horizon_color = Color(0.6, 0.35, 0.28)
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 24.0
	sky_mat.sun_curve = 0.08

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.52, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.98
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.37, 0.33)
	env.fog_light_energy = 0.42
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.08
	# The game fakes bloom with additive billboards; full-screen glow washed out
	# the scene in the Compatibility renderer, so it stays off.
	env.glow_enabled = false

	var world_env := WorldEnvironment.new()
	world_env.name = "DuskEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "SunsetKey"
	sun.rotation_degrees = Vector3(-36.0, -42.0, 0.0)
	sun.light_color = Color(1.0, 0.8, 0.62)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 52.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.07
	sun.shadow_normal_bias = 1.8
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "CoolFill"
	fill.rotation_degrees = Vector3(-52.0, 138.0, 0.0)
	fill.light_color = Color(0.46, 0.58, 0.95)
	fill.light_energy = 0.2
	fill.shadow_enabled = false
	add_child(fill)

	_amber_glow_mat = _make_billboard_material(Color(1.0, 0.68, 0.3, 0.38))
	_lamp_glow_mat = _make_billboard_material(Color(1.0, 0.76, 0.42, 0.42))
	_firefly_mat = _make_billboard_material(Color(1.0, 0.86, 0.44, 0.95))
	_window_glow_mat = _make_billboard_material(Color(1.0, 0.72, 0.38, 0.05))


func _build_ground() -> void:
	# Soft green island and a darker far lawn that runs into the fog.
	_add_box(Vector3(35.0, 0.4, 24.6), Vector3(0.0, -0.2, 11.8), _mat("grass"))
	_add_cyl(62.0, 62.0, 0.6, Vector3(0.0, -0.36, 6.0), _mat("far_grass"), null, Vector3.ZERO, false, 40)

	# Stepping stones from the porch steps toward the lower garden.
	for i in 11:
		var z := 6.95 + float(i) * 1.52
		if z > 22.7:
			break
		var x := path_x(z) + 0.2 * sin(float(i) * 1.7)
		var rot := Vector3(0.0, float(i) * 0.7, 0.0)
		_add_mesh(_path_mesh, Vector3(x, 0.027, z), rot, _mat("path"), null, false,
			Vector3(1.0, 1.0, 0.72))
		_add_mesh(_path_mesh, Vector3(x + 0.66, 0.026, z + 0.58 + 0.2 * sin(float(i))), rot + Vector3(0.0, 0.9, 0.0),
			_mat("path"), null, false, Vector3(0.62, 1.0, 0.5))

	# Invisible ramp that lets the player walk smoothly up the visual porch steps.
	var ramp_center := Vector3(0.0, 0.2, 5.8)
	var ramp_angle := atan2(0.535, 1.6)
	_collider_box(ramp_center, Vector3(1.9, 0.12, 1.69), Vector3(ramp_angle, 0.0, 0.0))

	# Ground and yard boundaries.
	_collider_box(Vector3(0.0, -0.2, 11.8), Vector3(35.0, 0.4, 24.6))
	_collider_box(Vector3(-16.55, 1.5, 12.0), Vector3(0.5, 3.0, 24.0))
	_collider_box(Vector3(16.55, 1.5, 12.0), Vector3(0.5, 3.0, 24.0))
	_collider_box(Vector3(0.0, 1.5, 23.42), Vector3(34.0, 3.0, 0.5))
	_collider_box(Vector3(-10.3, 1.5, 0.62), Vector3(12.6, 3.0, 0.5))
	_collider_box(Vector3(10.3, 1.5, 0.62), Vector3(12.6, 3.0, 0.5))


# ---------------------------------------------------------------------------
# Imported Blender house
# ---------------------------------------------------------------------------
func _build_house() -> void:
	var packed: PackedScene = load("res://assets/models/house.glb")
	if packed == null:
		push_error("House model is missing: res://assets/models/house.glb")
		return
	_house = packed.instantiate()
	_house.name = "StorybookHouse"
	add_child(_house)
	_setup_house_materials(_house)
	_setup_front_door()
	_build_house_colliders()

	# Small warm halos sit inside the window frames, so they glow without washing
	# out the walls. Their alpha rises with each ember found.
	_add_window_halo(Vector3(-2.55, 2.55, 3.35), 1.55)
	_add_window_halo(Vector3(2.55, 2.55, 3.35), 1.55)
	_add_window_halo(Vector3(4.36, 2.6, -1.55), 1.3)
	_add_window_halo(Vector3(4.36, 2.6, 1.55), 1.3)
	_add_window_halo(Vector3(-4.36, 2.6, -1.55), 1.3)
	_add_window_halo(Vector3(-4.36, 2.6, 1.55), 1.3)
	_add_window_halo(Vector3(0.0, 5.68, 3.37), 1.05)

	# Two hanging porch lanterns plus a soft doorway light.
	for lx in [-1.95, 1.95]:
		var lamp := OmniLight3D.new()
		lamp.name = "PorchLanternLight"
		lamp.position = Vector3(lx, 2.52, 4.58)
		lamp.light_color = Color(1.0, 0.61, 0.3)
		lamp.light_energy = 1.2
		lamp.omni_range = 7.5
		lamp.omni_attenuation = 1.35
		lamp.shadow_enabled = false
		add_child(lamp)
		porch_lights.append(lamp)
		_add_glow(lamp.position, 1.15, _amber_glow_mat)

	var door_light := OmniLight3D.new()
	door_light.name = "DoorwayLight"
	door_light.position = Vector3(0.0, 2.35, 4.25)
	door_light.light_color = Color(1.0, 0.66, 0.36)
	door_light.light_energy = 1.0
	door_light.omni_range = 5.5
	door_light.omni_attenuation = 1.4
	door_light.shadow_enabled = false
	add_child(door_light)
	porch_lights.append(door_light)

	set_glow(0.0, 0.0)


func _add_window_halo(pos: Vector3, size: float) -> void:
	var halo := _add_glow(pos, size, _window_glow_mat)
	window_glows.append(halo)


func _setup_house_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			# The merged house mesh is dense with overlapping trim. Letting it
			# receive the directional shadow map caused blocky self-shadow bands,
			# so the house gets clean material copies that ignore received shadows.
			for i in mi.mesh.get_surface_count():
				var source := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if source == null:
					continue
				var mat := source.duplicate() as StandardMaterial3D
				mat.disable_receive_shadows = true
				if mat.resource_name.begins_with("WindowGlass"):
					# Clear, warm glass: the room inside and the garden outside
					# both show through, and the glow grows with each ember.
					mat.albedo_color = Color(1.0, 0.82, 0.55, 0.2)
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					mat.roughness = 0.12
					mat.metallic = 0.0
					mat.emission_enabled = true
					mat.emission = Color(1.0, 0.56, 0.2)
					mat.emission_energy_multiplier = 1.1
					window_glass_mats.append(mat)
				mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		_setup_house_materials(child)


func _setup_front_door() -> void:
	door_leaf = _house.find_child("FrontDoor", true, false) as Node3D
	if door_leaf == null:
		push_error("FrontDoor node is missing from house.glb")
		return
	door_leaf.rotation.y = 0.0
	# The leaf origin sits on the left hinge, so the collider is offset to the
	# middle of the door slab and swings with it.
	door_body = StaticBody3D.new()
	door_body.name = "FrontDoorCollision"
	door_shape = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.06, 2.46, 0.2)
	door_shape.shape = shape
	door_shape.position = Vector3(0.54, 1.76, 0.055)
	door_body.add_child(door_shape)
	door_leaf.add_child(door_body)
	_door_angle = 0.0
	_door_target = 0.0
	door_is_open = false
	_apply_door()


func _apply_door() -> void:
	if door_leaf != null:
		door_leaf.rotation.y = _door_angle
	if door_shape != null:
		# Only block the doorway while the leaf is nearly shut. The open leaf
		# never traps the player in the swing arc.
		door_shape.set_deferred("disabled", _door_angle >= 0.3)


func set_door_open(open: bool, instant: bool = false) -> void:
	door_is_open = open
	_door_target = DOOR_OPEN_ANGLE if open else 0.0
	if instant:
		_door_angle = _door_target
		_apply_door()


func toggle_door(player_pos: Vector3) -> bool:
	if door_is_open:
		# Do not shut the leaf on the player while they stand in the doorway.
		if absf(player_pos.x) < 0.8 and player_pos.z > 1.9 and player_pos.z < 3.45:
			return false
		set_door_open(false)
		return true
	set_door_open(true)
	return true


func is_near_door(pos: Vector3) -> bool:
	return absf(pos.x) <= 0.95 and pos.z >= 2.25 and pos.z <= 4.0 and pos.y < 2.0


func is_inside_house(pos: Vector3) -> bool:
	return absf(pos.x) < 3.96 and pos.z > -2.95 and pos.z < 3.02 and pos.y > 0.2


func _build_house_colliders() -> void:
	# Foundation slab and the porch deck. The walls and every interior piece get
	# their own box colliders from the interior builder, which leaves a real gap
	# at the front doorway.
	_collider_box(Vector3(0.0, 0.25, 0.0), Vector3(9.02, 0.5, 7.02))
	_collider_box(Vector3(0.0, 0.265, 4.13), Vector3(5.1, 0.53, 1.95))
	for px in [-2.33, 2.33]:
		for pz in [3.36, 4.98]:
			_collider_cylinder(Vector3(px, 1.9, pz), 0.14, 2.9)


func _build_interior() -> void:
	interior = HouseInterior.new()
	interior.name = "HouseInterior"
	add_child(interior)
	interior.build(glow_texture)


# ---------------------------------------------------------------------------
# Pond, well, bench and mailbox
# ---------------------------------------------------------------------------
func _build_pond() -> void:
	var cx := POND_CENTER.x
	var cz := POND_CENTER.y
	_add_cyl(POND_RADIUS - 0.05, POND_RADIUS - 0.05, 0.055, Vector3(cx, 0.035, cz), _mat("water"), null, Vector3.ZERO, false, 36)
	_add_cyl(2.0, 2.0, 0.025, Vector3(cx - 0.25, 0.07, cz + 0.2), _mat("water_light"), null, Vector3.ZERO, false, 28)
	for r in [0.95, 1.8, 2.55]:
		var ring := TorusMesh.new()
		ring.inner_radius = float(r) - 0.035
		ring.outer_radius = float(r) + 0.035
		ring.rings = 32
		ring.ring_segments = 6
		_add_mesh(ring, Vector3(cx - 0.2, 0.075, cz + 0.15), Vector3.ZERO, _mat("ripple"), null, false, Vector3(1.0, 0.3, 0.82))

	# Stones around the bank
	for i in 14:
		var a := TAU * float(i) / 14.0 + _rng.randf_range(-0.09, 0.09)
		var radius := POND_RADIUS + 0.18 + _rng.randf_range(-0.08, 0.16)
		var px := cx + cos(a) * radius
		var pz := cz + sin(a) * radius
		var sx := _rng.randf_range(0.75, 1.3)
		var sz := _rng.randf_range(0.7, 1.15)
		_add_sphere(0.42, Vector3(px, 0.1, pz), _mat("stone") if i % 2 == 0 else _mat("stone_light"), null,
			Vector3(sx, _rng.randf_range(0.5, 0.8), sz), true, 7)

	# Lily pads and two small blossoms
	var pads := [Vector2(-1.35, 0.65), Vector2(0.75, -1.2), Vector2(1.45, 1.05), Vector2(-0.35, -1.55), Vector2(-1.9, -0.45)]
	for i in pads.size():
		var p: Vector2 = pads[i]
		_add_cyl(0.34, 0.34, 0.03, Vector3(cx + p.x, 0.085, cz + p.y), _mat("lily"), null,
			Vector3(0.0, float(i) * 1.1, 0.0), false, 12, Vector3(1.0, 1.0, 0.82))
		if i < 2:
			_add_sphere(0.09, Vector3(cx + p.x + 0.05, 0.16, cz + p.y), _mat("flower_pink"), null, Vector3(1.0, 0.7, 1.0), false, 10)
			_add_sphere(0.045, Vector3(cx + p.x + 0.05, 0.21, cz + p.y), _mat("flower_yellow"), null, Vector3.ONE, false, 8)

	_collider_cylinder(Vector3(cx, 1.0, cz), POND_RADIUS + 0.1, 2.0)


func _build_well() -> void:
	var cx := WELL_POS.x
	var cz := WELL_POS.y
	_add_cyl(0.92, 1.05, 0.95, Vector3(cx, 0.475, cz), _mat("stone"), null, Vector3.ZERO, true, 16)
	_add_cyl(1.1, 1.12, 0.16, Vector3(cx, 0.1, cz), _mat("stone_light"), null, Vector3.ZERO, true, 16)
	_add_cyl(0.8, 0.8, 0.07, Vector3(cx, 0.97, cz), _mat("water"), null, Vector3.ZERO, false, 16)
	for sx in [-1.0, 1.0]:
		_add_box(Vector3(0.14, 1.65, 0.14), Vector3(cx + sx * 0.82, 1.75, cz), _mat("wood"))
	# Winding beam and handle
	_add_cyl(0.075, 0.075, 2.0, Vector3(cx, 2.15, cz), _mat("wood_light"), null, Vector3(0.0, 0.0, PI / 2.0), true, 10)
	_add_cyl(0.04, 0.04, 0.5, Vector3(cx + 1.06, 2.15, cz), _mat("metal"), null, Vector3(0.0, 0.0, PI / 2.0), true, 8)
	_add_box(Vector3(0.06, 0.32, 0.06), Vector3(cx + 1.3, 2.0, cz), _mat("metal"))
	# Rope and bucket
	_add_cyl(0.022, 0.022, 0.52, Vector3(cx, 1.88, cz), _mat("rope"), null, Vector3.ZERO, false, 6)
	_add_cyl(0.22, 0.17, 0.34, Vector3(cx, 1.47, cz), _mat("wood_light"), null, Vector3.ZERO, true, 12)
	_add_cyl(0.19, 0.19, 0.03, Vector3(cx, 1.63, cz), _mat("wood"), null, Vector3.ZERO, false, 12)
	# Little teal roof
	for sx in [-1.0, 1.0]:
		_add_box(Vector3(1.1, 0.1, 1.65), Vector3(cx + sx * 0.43, 2.98, cz), _mat("pine_light"), null, Vector3(0.0, 0.0, -sx * 0.72))
	_add_box(Vector3(0.12, 0.18, 1.78), Vector3(cx, 3.38, cz), _mat("wood"))
	_collider_cylinder(Vector3(cx, 1.2, cz), 1.16, 2.4)


func _build_bench_and_mailbox() -> void:
	var bx := BENCH_POS.x
	var bz := BENCH_POS.y
	var bench := Node3D.new()
	bench.name = "GardenBench"
	bench.position = Vector3(bx, 0.0, bz)
	add_child(bench)
	for i in 3:
		_add_box(Vector3(2.0, 0.07, 0.16), Vector3(0.0, 0.55, -0.2 + float(i) * 0.2), _mat("wood_light"), bench)
	for i in 2:
		_add_box(Vector3(2.0, 0.16, 0.07), Vector3(0.0, 0.82 + float(i) * 0.2, -0.27), _mat("wood"), bench)
	for sx in [-0.85, 0.85]:
		_add_box(Vector3(0.1, 0.58, 0.5), Vector3(sx, 0.3, 0.0), _mat("wood"), bench)
		_add_box(Vector3(0.09, 0.62, 0.09), Vector3(sx, 0.86, -0.27), _mat("wood"), bench)
	_collider_box(Vector3(bx, 0.5, bz - 0.05), Vector3(2.1, 1.0, 0.72))

	# Mailbox near the front fence
	var mx := 2.15
	var mz := 22.35
	_add_box(Vector3(0.12, 1.15, 0.12), Vector3(mx, 0.575, mz), _mat("wood"))
	_add_box(Vector3(0.44, 0.32, 0.62), Vector3(mx, 1.28, mz), _mat("mailbox"))
	_add_cyl(0.22, 0.22, 0.62, Vector3(mx, 1.44, mz), _mat("mailbox"), null, Vector3(PI / 2.0, 0.0, 0.0), true, 12)
	_add_box(Vector3(0.04, 0.24, 0.06), Vector3(mx + 0.26, 1.55, mz + 0.16), _mat("flower_yellow"))
	_add_cyl(0.03, 0.03, 0.18, Vector3(mx + 0.26, 1.67, mz + 0.16), _mat("flower_yellow"), null, Vector3.ZERO, false, 8)


# ---------------------------------------------------------------------------
# Garden lantern posts
# ---------------------------------------------------------------------------
func _build_lantern_posts() -> void:
	for spot in [Vector3(-3.6, 0.0, 8.6), Vector3(3.4, 0.0, 15.0), Vector3(4.95, 0.0, 4.3)]:
		var post := Node3D.new()
		post.name = "GardenLantern"
		post.position = spot
		add_child(post)
		_add_cyl(0.2, 0.26, 0.22, Vector3(0.0, 0.11, 0.0), _mat("metal"), post, Vector3.ZERO, true, 12)
		_add_cyl(0.055, 0.075, 2.3, Vector3(0.0, 1.37, 0.0), _mat("metal"), post, Vector3.ZERO, true, 10)
		_add_cyl(0.16, 0.13, 0.07, Vector3(0.0, 2.48, 0.0), _mat("metal"), post, Vector3.ZERO, true, 10)
		_add_box(Vector3(0.26, 0.34, 0.26), Vector3(0.0, 2.69, 0.0), _mat("lamp_glass"), post, Vector3.ZERO, false)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_add_box(Vector3(0.035, 0.38, 0.035), Vector3(sx * 0.14, 2.69, sz * 0.14), _mat("metal"), post, Vector3.ZERO, false)
		_add_cyl(0.0, 0.24, 0.22, Vector3(0.0, 2.98, 0.0), _mat("metal"), post, Vector3.ZERO, true, 4)
		_add_sphere(0.055, Vector3(0.0, 3.13, 0.0), _mat("metal"), post, Vector3.ONE, false, 8)
		_add_glow(Vector3(0.0, 2.7, 0.0), 1.3, _lamp_glow_mat, post)
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 2.72, 0.0)
		light.light_color = Color(1.0, 0.72, 0.4)
		light.light_energy = 0.95
		light.omni_range = 5.6
		light.omni_attenuation = 1.5
		light.shadow_enabled = false
		post.add_child(light)
		garden_lights.append(light)
		_collider_cylinder(spot + Vector3(0.0, 1.3, 0.0), 0.18, 2.6)


# ---------------------------------------------------------------------------
# Trees and far tree line
# ---------------------------------------------------------------------------
func _pine_tree(pos: Vector3, tree_scale: float, with_collider: bool, shadow: bool, parent: Node = null) -> void:
	if parent == null:
		parent = self
	var tree := Node3D.new()
	tree.name = "PineTree"
	tree.position = pos
	tree.scale = Vector3.ONE * tree_scale
	tree.rotation.y = _rng.randf_range(0.0, TAU)
	parent.add_child(tree)
	_add_mesh(_trunk_mesh, Vector3(0.0, 1.25, 0.0), Vector3.ZERO, _mat("trunk"), tree, shadow)
	var tiers := [[2.75, "pine_dark"], [3.85, "pine_mid"], [4.9, "pine_light"]]
	for i in 3:
		_add_mesh(_pine_meshes[i], Vector3(0.0, float(tiers[i][0]), 0.0), Vector3(0.0, float(i) * 0.55, 0.0),
			_mat(str(tiers[i][1])), tree, shadow)
	if with_collider:
		_collider_cylinder(pos + Vector3(0.0, 1.5, 0.0), 0.46 * tree_scale, 3.0)


func _round_tree(pos: Vector3, tree_scale: float, shadow: bool = true) -> void:
	var tree := Node3D.new()
	tree.name = "RoundTree"
	tree.position = pos
	tree.scale = Vector3.ONE * tree_scale
	tree.rotation.y = _rng.randf_range(0.0, TAU)
	add_child(tree)
	_add_mesh(_round_trunk_mesh, Vector3(0.0, 1.5, 0.0), Vector3.ZERO, _mat("trunk"), tree, shadow)
	_add_mesh(_round_meshes[0], Vector3(0.0, 4.15, 0.0), Vector3.ZERO, _mat("round_dark"), tree, shadow, Vector3(1.08, 0.95, 1.0))
	_add_mesh(_round_meshes[1], Vector3(-0.9, 3.7, 0.35), Vector3.ZERO, _mat("round_mid"), tree, shadow, Vector3(1.0, 0.95, 0.95))
	_add_mesh(_round_meshes[2], Vector3(0.85, 3.85, -0.25), Vector3.ZERO, _mat("round_mid"), tree, shadow, Vector3(1.05, 0.98, 0.95))
	_add_mesh(_round_meshes[3], Vector3(0.1, 4.95, 0.1), Vector3.ZERO, _mat("round_light"), tree, shadow, Vector3(1.05, 0.95, 0.95))
	_collider_cylinder(pos + Vector3(0.0, 1.6, 0.0), 0.5 * tree_scale, 3.2)


func _build_trees() -> void:
	# Tall trees sit near the edges and toward the camera side of the lawn. That
	# keeps the main routes clear, so a canopy never hides the player from the
	# fixed follow camera.
	var in_yard := [
		["round", Vector3(-10.2, 0.0, 18.8), 1.18],
		["round", Vector3(14.3, 0.0, 21.2), 0.88],
		["pine", Vector3(-15.0, 0.0, 2.2), 0.9],
		["pine", Vector3(15.0, 0.0, 2.1), 0.9],
		["pine", Vector3(-13.7, 0.0, 21.8), 0.9],
	]
	for entry in in_yard:
		var kind: String = str(entry[0])
		var spot: Vector3 = entry[1]
		var s: float = float(entry[2])
		_tree_spots.append(Vector2(spot.x, spot.z))
		if kind == "round":
			_round_tree(spot, s)
		else:
			_pine_tree(spot, s, true, true)

	_far_root = Node3D.new()
	_far_root.name = "FarTreeLine"
	add_child(_far_root)

	# A loose ring of big pines beyond the fence. Skip the area behind the camera.
	var placed := 0
	var attempts := 0
	while placed < 34 and attempts < 300:
		attempts += 1
		var angle := _rng.randf_range(0.0, TAU)
		var rx := _rng.randf_range(24.0, 39.0)
		var rz := _rng.randf_range(19.0, 31.0)
		var fx := cos(angle) * rx
		var fz := 9.0 + sin(angle) * rz
		if fz > 26.5 and absf(fx) < 25.0:
			continue
		if absf(fx) < 19.0 and fz > -2.5 and fz < 26.0:
			continue
		_pine_tree(Vector3(fx, 0.0, fz), _rng.randf_range(1.25, 1.9), false, false, _far_root)
		placed += 1

	# Extra pines behind the house to fill the horizon.
	for i in 14:
		var fx := -24.0 + float(i) * 3.7 + _rng.randf_range(-1.2, 1.2)
		var fz := _rng.randf_range(-24.0, -8.5)
		_pine_tree(Vector3(fx, 0.0, fz), _rng.randf_range(1.3, 1.95), false, false, _far_root)


# ---------------------------------------------------------------------------
# Fence and walls
# ---------------------------------------------------------------------------
func _fence_line(a: Vector2, b: Vector2) -> void:
	var delta := b - a
	var length := delta.length()
	var direction := delta / length
	var spans := maxi(1, int(ceil(length / 2.2)))
	var post_mesh := _box_mesh(Vector3(0.17, 1.04, 0.17))
	var cap_mesh := _cyl_mesh(0.0, 0.13, 0.15, 4)
	for i in spans + 1:
		var p := a + direction * (length * float(i) / float(spans))
		_add_mesh(post_mesh, Vector3(p.x, 0.52, p.y), Vector3.ZERO, _mat("fence"))
		_add_mesh(cap_mesh, Vector3(p.x, 1.115, p.y), Vector3.ZERO, _mat("fence_dark"), null, false)
	var rail_angle := atan2(-direction.y, direction.x)
	for i in spans:
		var mid := a + direction * (length * (float(i) + 0.5) / float(spans))
		for rail_y in [0.43, 0.83]:
			_add_mesh(_box_mesh(Vector3(length / float(spans), 0.105, 0.075)),
				Vector3(mid.x, float(rail_y), mid.y), Vector3(0.0, rail_angle, 0.0), _mat("fence"))


func _build_fence_and_walls() -> void:
	_fence_line(Vector2(-16.45, 0.7), Vector2(-16.45, 23.25))
	_fence_line(Vector2(16.45, 0.7), Vector2(16.45, 23.25))
	_fence_line(Vector2(-16.45, 23.25), Vector2(16.45, 23.25))
	_fence_line(Vector2(-16.45, 0.7), Vector2(-4.45, 0.7))
	_fence_line(Vector2(4.45, 0.7), Vector2(16.45, 0.7))


# ---------------------------------------------------------------------------
# Flowers, grass, rocks
# ---------------------------------------------------------------------------
func _is_open_lawn(x: float, z: float, margin: float = 0.0) -> bool:
	if absf(x) > 15.65 or z < 1.6 or z > 22.4:
		return false
	if absf(x) < 5.6 + margin and z < 7.2 + margin:
		return false
	if Vector2(x, z).distance_to(POND_CENTER) < POND_RADIUS + 0.95 + margin:
		return false
	if Vector2(x, z).distance_to(WELL_POS) < 1.9 + margin:
		return false
	if Vector2(x, z).distance_to(BENCH_POS) < 1.8 + margin:
		return false
	if absf(x - path_x(z)) < 1.25 + margin:
		return false
	for spot in _tree_spots:
		if spot.distance_to(Vector2(x, z)) < 1.15 + margin:
			return false
	for spot in reserved_spots:
		if Vector2(x - spot.x, z - spot.z).length() < 1.25 + margin:
			return false
	return true


func _build_decor() -> void:
	_decoration_root = Node3D.new()
	_decoration_root.name = "GardenDetails"
	add_child(_decoration_root)

	var flower_colors := ["flower_red", "flower_yellow", "flower_pink", "flower_cream", "flower_blue"]
	var placed_flowers := 0
	var guard := 0
	while placed_flowers < 64 and guard < 1200:
		guard += 1
		var gx := _rng.randf_range(-15.2, 15.2)
		var gz := _rng.randf_range(1.9, 22.1)
		if not _is_open_lawn(gx, gz, 0.3):
			continue
		# Plant small clusters of two or three flowers.
		var cluster := _rng.randi_range(2, 3)
		for j in cluster:
			var fx := gx + _rng.randf_range(-0.32, 0.32)
			var fz := gz + _rng.randf_range(-0.28, 0.28)
			var s := _rng.randf_range(0.8, 1.25)
			_add_mesh(_flower_stem_mesh, Vector3(fx, 0.17 * s, fz), Vector3.ZERO, _mat("flower_stem"), _decoration_root, false, Vector3(s, s, s))
			var bloom := _add_mesh(_flower_bloom_mesh, Vector3(fx, 0.36 * s, fz), Vector3.ZERO,
				_mat(str(flower_colors[_rng.randi_range(0, flower_colors.size() - 1)])), _decoration_root, false,
				Vector3(s, s * 0.8, s))
			bloom.rotation.y = _rng.randf_range(0.0, TAU)
		placed_flowers += 1

	# Grass tufts
	for i in 70:
		var gx := _rng.randf_range(-15.4, 15.4)
		var gz := _rng.randf_range(1.8, 22.4)
		if not _is_open_lawn(gx, gz, 0.0):
			continue
		var s := _rng.randf_range(0.75, 1.35)
		_add_mesh(_tuft_mesh, Vector3(gx, 0.15 * s, gz), Vector3(0.0, _rng.randf_range(0.0, TAU), _rng.randf_range(-0.12, 0.12)),
			_mat("tuft"), _decoration_root, false, Vector3(s, s, s))

	# A few chunky rocks near the edges
	var rock_specs := [
		Vector3(-11.8, 0.1, 21.9), Vector3(12.4, 0.12, 21.3), Vector3(15.2, 0.12, 12.4),
		Vector3(-15.1, 0.1, 12.6), Vector3(-11.6, 0.1, 9.0), Vector3(11.0, 0.1, 3.5),
		Vector3(-6.2, 0.08, 3.5), Vector3(6.4, 0.08, 3.8),
	]
	for i in rock_specs.size():
		var p: Vector3 = rock_specs[i]
		_add_sphere(0.42, p, _mat("stone") if i % 2 == 0 else _mat("stone_light"), _decoration_root,
			Vector3(_rng.randf_range(0.8, 1.35), _rng.randf_range(0.45, 0.75), _rng.randf_range(0.75, 1.15)), true, 7)


# ---------------------------------------------------------------------------
# Fireflies and chimney smoke
# ---------------------------------------------------------------------------
func _build_ambient_effects() -> void:
	var firefly_mesh := QuadMesh.new()
	firefly_mesh.size = Vector2(0.24, 0.24)
	var clusters := [Vector3(-6.5, 1.7, 10.5), Vector3(8.5, 1.5, 14.5), Vector3(1.5, 1.6, 19.5), Vector3(-11.5, 1.4, 17.5)]
	for center in clusters:
		var flies := CPUParticles3D.new()
		flies.name = "Fireflies"
		flies.position = center
		flies.amount = 16
		flies.lifetime = 5.0
		flies.preprocess = 5.0
		flies.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flies.emission_sphere_radius = 4.0
		flies.direction = Vector3.UP
		flies.spread = 180.0
		flies.gravity = Vector3(0.0, 0.12, 0.0)
		flies.initial_velocity_min = 0.12
		flies.initial_velocity_max = 0.45
		flies.scale_amount_min = 0.35
		flies.scale_amount_max = 0.95
		flies.color = Color(1.0, 1.0, 0.9, 1.0)
		flies.mesh = firefly_mesh
		flies.material_override = _firefly_mat
		flies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flies.local_coords = false
		add_child(flies)

	# Chimney smoke rising from the Blender chimney at (2.35, 8.75, -0.95).
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_smoke_mat.vertex_color_use_as_albedo = true
	_smoke_mat.disable_receive_shadows = true

	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 0.95
	puff.radial_segments = 8
	puff.rings = 5
	var smoke := CPUParticles3D.new()
	smoke.name = "ChimneySmoke"
	smoke.position = Vector3(2.35, 8.82, -0.95)
	smoke.amount = 14
	smoke.lifetime = 6.0
	smoke.preprocess = 6.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.12
	smoke.direction = Vector3(0.15, 1.0, 0.0)
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.22, 0.3, 0.0)
	smoke.initial_velocity_min = 0.45
	smoke.initial_velocity_max = 0.85
	smoke.scale_amount_min = 0.32
	smoke.scale_amount_max = 0.7
	smoke.color = Color(0.86, 0.82, 0.8, 0.34)
	smoke.mesh = puff
	smoke.material_override = _smoke_mat
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.local_coords = false
	add_child(smoke)
