extends Node3D
class_name HouseInterior

## Builds the warm main room inside the Blender house: floor, walls with real
## window openings, gabled ceiling, fireplace with a flickering fire, rug, bed,
## table and chairs, shelves and hanging lanterns. It shares the storybook
## palette of the outside (cream walls, teal accents, ochre wood, warm glow).

const FLOOR_Y := 0.52
const INNER_X := 3.98
const INNER_Z := 2.97
const EAVE := 4.6
const RIDGE := 7.45
const CEIL_ANGLE := 0.596

var hearth_light: OmniLight3D
var shape_count := 0

var _glow_tex: GradientTexture2D
var _body: StaticBody3D
var _camera_body: StaticBody3D
var _mats: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _flames: Array[MeshInstance3D] = []
var _flame_base_y: Array[float] = []
var _flame_phase: Array[float] = []
var _flame_height: Array[float] = []
var _fire_glow_mat: StandardMaterial3D
var _fire_glow_quad: MeshInstance3D
var _lantern_lights: Array[OmniLight3D] = []
var _lantern_base_energy: Array[float] = []
var _time := 0.0


func build(glow_tex: GradientTexture2D) -> void:
	_glow_tex = glow_tex
	_rng.seed = 1501
	_body = StaticBody3D.new()
	_body.name = "InteriorCollision"
	add_child(_body)
	_prepare_materials()
	_build_floor_and_ceiling()
	_build_walls()
	_build_window_dressings()
	_build_gable_windows()
	_build_fireplace()
	_build_lanterns()
	_build_rug()
	_build_bed()
	_build_table_and_chairs()
	_build_shelf()
	_build_extras()


func update(delta: float, time: float, glow_level: float, glow_boost: float) -> void:
	_time = time
	var flick := 0.9 + 0.08 * sin(time * 11.3) + 0.05 * sin(time * 17.7 + 1.3) + 0.04 * sin(time * 29.1)
	if hearth_light != null:
		hearth_light.light_energy = (2.25 + 0.4 * glow_level + 1.3 * glow_boost) * flick
	if _fire_glow_mat != null:
		_fire_glow_mat.albedo_color = Color(1.0, 0.56, 0.2, clampf(0.3 + 0.07 * sin(time * 12.0) + 0.2 * glow_boost, 0.0, 1.0))
	for i in _flames.size():
		var flame := _flames[i]
		var h := _flame_height[i]
		var wobble := 0.78 + 0.22 * sin(time * 7.5 + _flame_phase[i]) + 0.1 * sin(time * 13.1 + _flame_phase[i] * 2.0)
		flame.scale = Vector3(0.86 + 0.16 * sin(time * 9.0 + _flame_phase[i]), wobble * (1.0 + 0.2 * glow_boost), 0.86 + 0.16 * cos(time * 8.0 + _flame_phase[i]))
		flame.position.y = _flame_base_y[i] + (wobble - 1.0) * h * 0.3
		flame.rotation.y = time * 1.6 + _flame_phase[i]
	for i in _lantern_lights.size():
		_lantern_lights[i].light_energy = _lantern_base_energy[i] * (1.0 + 0.035 * sin(time * 4.3 + float(i) * 1.7))


func set_hearth_lit(lit: bool) -> void:
	# The room gets a little brighter once the porch lantern wakes the hearth.
	if hearth_light != null:
		hearth_light.light_energy = 3.6 if lit else 2.9


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"wall":
			m.albedo_color = Color(0.9, 0.82, 0.69)
			m.roughness = 0.93
		"ceiling":
			m.albedo_color = Color(0.86, 0.8, 0.68)
			m.roughness = 0.94
		"timber":
			m.albedo_color = Color(0.29, 0.18, 0.12)
			m.roughness = 0.84
		"wood":
			m.albedo_color = Color(0.42, 0.26, 0.14)
			m.roughness = 0.86
		"wood_light":
			m.albedo_color = Color(0.6, 0.41, 0.23)
			m.roughness = 0.86
		"wood_dark":
			m.albedo_color = Color(0.24, 0.15, 0.09)
			m.roughness = 0.88
		"floor_a":
			m.albedo_color = Color(0.53, 0.36, 0.21)
			m.roughness = 0.82
		"floor_b":
			m.albedo_color = Color(0.46, 0.3, 0.17)
			m.roughness = 0.84
		"stone":
			m.albedo_color = Color(0.56, 0.52, 0.46)
			m.roughness = 0.95
		"stone_light":
			m.albedo_color = Color(0.7, 0.65, 0.58)
			m.roughness = 0.93
		"stone_dark":
			m.albedo_color = Color(0.4, 0.37, 0.34)
			m.roughness = 0.96
		"teal":
			m.albedo_color = Color(0.1, 0.32, 0.37)
			m.roughness = 0.88
		"teal_light":
			m.albedo_color = Color(0.16, 0.43, 0.47)
			m.roughness = 0.88
		"teal_dark":
			m.albedo_color = Color(0.06, 0.22, 0.26)
			m.roughness = 0.9
		"ochre":
			m.albedo_color = Color(0.8, 0.44, 0.24)
			m.roughness = 0.7
		"coral":
			m.albedo_color = Color(0.78, 0.33, 0.24)
			m.roughness = 0.9
		"cream":
			m.albedo_color = Color(0.96, 0.9, 0.8)
			m.roughness = 0.9
		"soot":
			m.albedo_color = Color(0.055, 0.045, 0.045)
			m.roughness = 1.0
		"brass":
			m.albedo_color = Color(0.94, 0.65, 0.22)
			m.roughness = 0.32
			m.metallic = 0.75
		"leaf":
			m.albedo_color = Color(0.2, 0.42, 0.2)
			m.roughness = 0.9
		"leaf_light":
			m.albedo_color = Color(0.36, 0.56, 0.28)
			m.roughness = 0.9
		"terracotta":
			m.albedo_color = Color(0.72, 0.42, 0.28)
			m.roughness = 0.88
		"glass":
			m.albedo_color = Color(0.72, 0.86, 0.92, 0.14)
			m.roughness = 0.06
			m.metallic = 0.15
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"window_glow":
			m.albedo_color = Color(1.0, 0.84, 0.56)
			m.roughness = 0.4
			m.emission_enabled = true
			m.emission = Color(1.0, 0.68, 0.34)
			m.emission_energy_multiplier = 1.8
		"lantern_glass":
			m.albedo_color = Color(1.0, 0.8, 0.46)
			m.roughness = 0.3
			m.emission_enabled = true
			m.emission = Color(1.0, 0.62, 0.28)
			m.emission_energy_multiplier = 2.8
		"candle":
			m.albedo_color = Color(0.97, 0.9, 0.76)
			m.roughness = 0.7
		"candle_flame":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.82, 0.4)
		"flame_outer":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.42, 0.1)
		"flame_inner":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.84, 0.36)
		"ember_bed":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.5, 0.16)
		"book_teal":
			m.albedo_color = Color(0.12, 0.38, 0.42)
			m.roughness = 0.85
		"book_coral":
			m.albedo_color = Color(0.8, 0.35, 0.26)
			m.roughness = 0.85
		"book_ochre":
			m.albedo_color = Color(0.88, 0.6, 0.26)
			m.roughness = 0.85
		"book_cream":
			m.albedo_color = Color(0.93, 0.86, 0.72)
			m.roughness = 0.85
		"book_navy":
			m.albedo_color = Color(0.1, 0.14, 0.3)
			m.roughness = 0.85
		"book_green":
			m.albedo_color = Color(0.24, 0.44, 0.28)
			m.roughness = 0.85
		"book_pink":
			m.albedo_color = Color(0.8, 0.45, 0.5)
			m.roughness = 0.85
		_:
			m.albedo_color = Color(0.7, 0.7, 0.7)
	_mats[key] = m
	return m


func _mesh_node(mesh: Mesh, mat: Material, parent: Node3D, pos: Vector3, rot: Vector3 = Vector3.ZERO,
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


func _box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO,
		parent: Node3D = null, shadow: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh_node(mesh, mat, self if parent == null else parent, pos, rot, Vector3.ONE, shadow)


func _cyl(top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO, parent: Node3D = null, segments: int = 14, shadow: bool = true) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return _mesh_node(mesh, mat, self if parent == null else parent, pos, rot, Vector3.ONE, shadow)


func _sphere(radius: float, pos: Vector3, mat: Material, scale_v: Vector3 = Vector3.ONE,
		parent: Node3D = null, shadow: bool = true, segments: int = 12) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(4, segments / 2)
	return _mesh_node(mesh, mat, self if parent == null else parent, pos, Vector3.ZERO, scale_v, shadow)


func _collider(center: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	col.rotation = rot
	_body.add_child(col)
	shape_count += 1


func _billboard_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _glow_tex
	mat.albedo_color = color
	mat.disable_receive_shadows = true
	return mat


func _prepare_materials() -> void:
	_fire_glow_mat = _billboard_material(Color(1.0, 0.56, 0.2, 0.3))


# ---------------------------------------------------------------------------
# Floor, ceiling and beams
# ---------------------------------------------------------------------------
func _build_floor_and_ceiling() -> void:
	# Collision floor: top surface at FLOOR_Y (level with the porch deck).
	_collider(Vector3(0.0, 0.26, 0.0), Vector3(8.44, 0.52, 6.44))
	_box(Vector3(8.4, 0.08, 6.4), Vector3(0.0, FLOOR_Y - 0.045, 0.0), _mat("wood_dark"))

	# Plank floor running toward the fireplace.
	var plank_count := 14
	var plank_w := 8.4 / float(plank_count)
	for i in plank_count:
		var x := -4.2 + plank_w * (float(i) + 0.5)
		var mat_key := "floor_a" if i % 2 == 0 else "floor_b"
		_box(Vector3(plank_w - 0.015, 0.02, 6.36), Vector3(x, FLOOR_Y - 0.01, 0.0), _mat(mat_key))

	# Gabled ceiling panels.
	var slope_len := sqrt(4.2 * 4.2 + (RIDGE - EAVE) * (RIDGE - EAVE))
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(Vector3(slope_len + 0.2, 0.14, 6.5), Vector3(s * 2.1, (EAVE + RIDGE) * 0.5, 0.0),
			_mat("ceiling"), Vector3(0.0, 0.0, -s * CEIL_ANGLE), null, false)
		# Dark rafters under the ceiling.
		for rz in [-2.35, -1.18, 0.0, 1.18, 2.35]:
			_box(Vector3(slope_len - 0.15, 0.17, 0.14), Vector3(s * 2.0, 5.88, rz),
				_mat("timber"), Vector3(0.0, 0.0, -s * CEIL_ANGLE), null, false)
	_box(Vector3(0.28, 0.3, 6.46), Vector3(0.0, RIDGE - 0.32, 0.0), _mat("timber"), Vector3.ZERO, null, false)
	# Tie beams across the room.
	for bz in [-1.9, 1.5]:
		_box(Vector3(8.3, 0.26, 0.24), Vector3(0.0, 4.42, bz), _mat("timber"), Vector3.ZERO, null, false)


# ---------------------------------------------------------------------------
# Walls with openings
# ---------------------------------------------------------------------------
func _wall_segment(center: Vector3, size: Vector3) -> void:
	_box(size, center, _mat("wall"))
	_collider(center, size)


func _build_walls() -> void:
	var top := EAVE
	var bottom := FLOOR_Y
	var wall_t := 0.26

	# Front wall (z = +3.10): door x [-0.57, 0.57], windows at x = +/-2.55.
	var front_cols := [
		[-4.18, -3.11, "full"], [-3.11, -1.99, "window"], [-1.99, -0.57, "full"],
		[-0.57, 0.57, "door"], [0.57, 1.99, "full"], [1.99, 3.11, "window"], [3.11, 4.18, "full"],
	]
	for col in front_cols:
		var x0: float = col[0]
		var x1: float = col[1]
		var kind: String = col[2]
		var cx := (x0 + x1) * 0.5
		var w := x1 - x0
		if kind == "full":
			_wall_segment(Vector3(cx, (bottom + top) * 0.5, 3.10), Vector3(w, top - bottom, wall_t))
		elif kind == "window":
			_wall_segment(Vector3(cx, (bottom + 1.84) * 0.5, 3.10), Vector3(w, 1.84 - bottom, wall_t))
			_wall_segment(Vector3(cx, (3.26 + top) * 0.5, 3.10), Vector3(w, top - 3.26, wall_t))
		else:
			_wall_segment(Vector3(cx, (2.96 + top) * 0.5, 3.10), Vector3(w, top - 2.96, wall_t))

	# Back wall (z = -3.10): windows at x = +/-2.55, solid centre behind the hearth.
	for col in front_cols:
		var x0: float = col[0]
		var x1: float = col[1]
		var kind: String = col[2]
		var cx := (x0 + x1) * 0.5
		var w := x1 - x0
		if kind == "full" or kind == "door":
			_wall_segment(Vector3(cx, (bottom + top) * 0.5, -3.10), Vector3(w, top - bottom, wall_t))
		else:
			_wall_segment(Vector3(cx, (bottom + 1.84) * 0.5, -3.10), Vector3(w, 1.84 - bottom, wall_t))
			_wall_segment(Vector3(cx, (3.26 + top) * 0.5, -3.10), Vector3(w, top - 3.26, wall_t))

	# Side walls (x = +/-4.10): windows at z = +/-1.55, y 1.92..3.28.
	var side_cols := [
		[-3.1, -2.01, "full"], [-2.01, -1.09, "window"], [-1.09, 1.09, "full"],
		[1.09, 2.01, "window"], [2.01, 3.1, "full"],
	]
	for side in [-1.0, 1.0]:
		var sx: float = side
		for col in side_cols:
			var z0: float = col[0]
			var z1: float = col[1]
			var kind: String = col[2]
			var cz := (z0 + z1) * 0.5
			var d := z1 - z0
			if kind == "full":
				_wall_segment(Vector3(sx * 4.10, (bottom + top) * 0.5, cz), Vector3(0.24, top - bottom, d))
			else:
				_wall_segment(Vector3(sx * 4.10, (bottom + 1.92) * 0.5, cz), Vector3(0.24, 1.92 - bottom, d))
				_wall_segment(Vector3(sx * 4.10, (3.28 + top) * 0.5, cz), Vector3(0.24, top - 3.28, d))

	# Gable end walls (solid triangles above the eave).
	for gz in [-3.10, 3.10]:
		var prism := PrismMesh.new()
		prism.left_to_right = 0.5
		prism.size = Vector3(8.36, RIDGE - EAVE, 0.26)
		_mesh_node(prism, _mat("wall"), self, Vector3(0.0, (EAVE + RIDGE) * 0.5, gz), Vector3.ZERO, Vector3.ONE, false)

	# Dark baseboards along the walls.
	for side in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.15, 6.1), Vector3(side * 3.975, FLOOR_Y + 0.08, 0.0), _mat("wood_dark"), Vector3.ZERO, null, false)
	_box(Vector3(3.3, 0.15, 0.05), Vector3(-2.35, FLOOR_Y + 0.08, 2.97), _mat("wood_dark"), Vector3.ZERO, null, false)
	_box(Vector3(3.3, 0.15, 0.05), Vector3(2.35, FLOOR_Y + 0.08, 2.97), _mat("wood_dark"), Vector3.ZERO, null, false)
	_box(Vector3(8.0, 0.15, 0.05), Vector3(0.0, FLOOR_Y + 0.08, -2.97), _mat("wood_dark"), Vector3.ZERO, null, false)


func _add_window_dressing(center: Vector3, yaw: float, w: float, h: float) -> void:
	var root := Node3D.new()
	root.name = "InteriorWindow"
	root.position = center
	root.rotation.y = yaw
	add_child(root)
	# Clear pane so the garden and sky stay visible from inside.
	_box(Vector3(w - 0.04, h - 0.04, 0.02), Vector3(0.0, 0.0, -0.03), _mat("glass"), Vector3.ZERO, root, false)
	# Cream frame and dark timber mullions.
	_box(Vector3(w + 0.18, 0.1, 0.14), Vector3(0.0, h * 0.5 + 0.03, 0.05), _mat("ceiling"), Vector3.ZERO, root, false)
	_box(Vector3(w + 0.18, 0.1, 0.14), Vector3(0.0, -h * 0.5 - 0.03, 0.05), _mat("ceiling"), Vector3.ZERO, root, false)
	_box(Vector3(0.1, h + 0.16, 0.14), Vector3(-w * 0.5 - 0.03, 0.0, 0.05), _mat("ceiling"), Vector3.ZERO, root, false)
	_box(Vector3(0.1, h + 0.16, 0.14), Vector3(w * 0.5 + 0.03, 0.0, 0.05), _mat("ceiling"), Vector3.ZERO, root, false)
	_box(Vector3(0.055, h, 0.06), Vector3(0.0, 0.0, 0.02), _mat("timber"), Vector3.ZERO, root, false)
	_box(Vector3(w, 0.055, 0.06), Vector3(0.0, 0.05, 0.02), _mat("timber"), Vector3.ZERO, root, false)
	# Deep sill.
	_box(Vector3(w + 0.3, 0.08, 0.26), Vector3(0.0, -h * 0.5 - 0.11, 0.1), _mat("wood_light"), Vector3.ZERO, root, false)
	# Teal curtains either side with a brass rod.
	for side in [-1.0, 1.0]:
		var sx: float = side
		_box(Vector3(0.24, h + 0.3, 0.06), Vector3(sx * (w * 0.5 + 0.06), -0.06, 0.11), _mat("teal"), Vector3.ZERO, root, false)
		_box(Vector3(0.09, h + 0.26, 0.085), Vector3(sx * (w * 0.5 - 0.04), -0.06, 0.12), _mat("teal_light"), Vector3.ZERO, root, false)
		_sphere(0.05, Vector3(sx * (w * 0.5 + 0.34), h * 0.5 + 0.2, 0.11), _mat("brass"), Vector3.ONE, root, false, 10)
	_cyl(0.028, 0.028, w + 0.66, Vector3(0.0, h * 0.5 + 0.2, 0.11), _mat("brass"), Vector3(0.0, 0.0, PI * 0.5), root, 10, false)


func _build_window_dressings() -> void:
	# Front and back walls (windows in the XY plane).
	_add_window_dressing(Vector3(-2.55, 2.55, 2.955), PI, 1.12, 1.42)
	_add_window_dressing(Vector3(2.55, 2.55, 2.955), PI, 1.12, 1.42)
	_add_window_dressing(Vector3(-2.55, 2.55, -2.955), 0.0, 1.12, 1.42)
	_add_window_dressing(Vector3(2.55, 2.55, -2.955), 0.0, 1.12, 1.42)
	# Side walls (windows rotated to face into the room).
	_add_window_dressing(Vector3(-3.955, 2.6, -1.55), PI * 0.5, 0.92, 1.37)
	_add_window_dressing(Vector3(-3.955, 2.6, 1.55), PI * 0.5, 0.92, 1.37)
	_add_window_dressing(Vector3(3.955, 2.6, -1.55), -PI * 0.5, 0.92, 1.37)
	_add_window_dressing(Vector3(3.955, 2.6, 1.55), -PI * 0.5, 0.92, 1.37)


func _build_gable_windows() -> void:
	# Glowing round attic windows set into the front and back gables.
	for gz in [2.952, -2.952]:
		var z: float = gz
		var face_rot := Vector3(PI * 0.5, 0.0, 0.0)
		_cyl(0.47, 0.47, 0.04, Vector3(0.0, 5.68, z + (0.02 if z > 0.0 else -0.02)), _mat("window_glow"), face_rot, null, 28, false)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.46
		ring.outer_radius = 0.6
		ring.rings = 28
		ring.ring_segments = 8
		_mesh_node(ring, _mat("teal"), self, Vector3(0.0, 5.68, z), face_rot, Vector3.ONE, false)
		_box(Vector3(0.06, 0.92, 0.05), Vector3(0.0, 5.68, z + (0.05 if z > 0.0 else -0.05)), _mat("timber"), Vector3.ZERO, null, false)
		_box(Vector3(0.92, 0.06, 0.05), Vector3(0.0, 5.68, z + (0.05 if z > 0.0 else -0.05)), _mat("timber"), Vector3.ZERO, null, false)


# ---------------------------------------------------------------------------
# Fireplace and fire
# ---------------------------------------------------------------------------
func _build_fireplace() -> void:
	var face_z := -2.61
	# Stone chimney breast built from two pillars and a top section so the
	# firebox is a real recess.
	_box(Vector3(0.52, 6.4, 0.5), Vector3(-1.04, 3.72, -2.86), _mat("stone"))
	_box(Vector3(0.52, 6.4, 0.5), Vector3(1.04, 3.72, -2.86), _mat("stone"))
	_box(Vector3(1.56, 4.97, 0.5), Vector3(0.0, 4.435, -2.86), _mat("stone"))
	_box(Vector3(1.56, 1.43, 0.1), Vector3(0.0, 1.235, -3.06), _mat("soot"))
	_box(Vector3(1.56, 0.1, 0.5), Vector3(0.0, FLOOR_Y + 0.03, -2.86), _mat("stone_dark"))

	# Chunky lighter stones on the breast face.
	var stone_spots := [
		[-1.08, 1.25, 0.44, 0.34], [-0.96, 1.85, 0.5, 0.28], [-1.1, 2.6, 0.4, 0.36],
		[-0.92, 3.25, 0.52, 0.34], [-1.08, 4.0, 0.42, 0.38], [-0.9, 4.75, 0.5, 0.32],
		[1.06, 1.35, 0.46, 0.32], [0.98, 2.0, 0.5, 0.36], [1.08, 2.75, 0.42, 0.3],
		[0.94, 3.45, 0.48, 0.34], [1.06, 4.2, 0.44, 0.36], [0.95, 4.95, 0.5, 0.3],
		[-0.42, 2.55, 0.52, 0.32], [0.3, 2.72, 0.56, 0.3], [-0.2, 3.3, 0.46, 0.34],
		[0.45, 3.55, 0.5, 0.3], [-0.35, 4.1, 0.54, 0.32], [0.25, 4.45, 0.48, 0.34],
	]
	for i in stone_spots.size():
		var s = stone_spots[i]
		var key := "stone_light" if i % 3 == 0 else ("stone" if i % 3 == 1 else "stone_dark")
		_box(Vector3(float(s[2]), float(s[3]), 0.07), Vector3(float(s[0]), float(s[1]), face_z + 0.02), _mat(key), Vector3.ZERO, null, false)

	# Stone hearth slab in front, thin so the player can walk over it.
	_box(Vector3(2.3, 0.024, 0.95), Vector3(0.0, FLOOR_Y + 0.012, -2.14), _mat("stone_light"), Vector3.ZERO, null, false)
	_box(Vector3(2.44, 0.03, 0.08), Vector3(0.0, FLOOR_Y + 0.015, -1.66), _mat("stone_dark"), Vector3.ZERO, null, false)
	# Mantel shelf and corbels.
	_box(Vector3(2.36, 0.14, 0.48), Vector3(0.0, 2.06, -2.47), _mat("wood_dark"))
	_box(Vector3(0.16, 0.22, 0.3), Vector3(-0.92, 1.9, -2.52), _mat("wood_dark"))
	_box(Vector3(0.16, 0.22, 0.3), Vector3(0.92, 1.9, -2.52), _mat("wood_dark"))

	# Fireplace blocks movement, including the firebox.
	_collider(Vector3(0.0, 1.7, -2.72), Vector3(2.6, 3.4, 1.0))
	_camera_body_add(Vector3(0.0, 3.5, -2.86), Vector3(2.7, 7.0, 0.6))

	# Logs on the firebox floor.
	var log_mat := _mat("wood_dark")
	_cyl(0.085, 0.085, 1.0, Vector3(0.0, 0.7, -2.86), log_mat, Vector3(0.0, 0.0, PI * 0.5), null, 10)
	_cyl(0.075, 0.075, 0.92, Vector3(0.06, 0.84, -2.8), log_mat, Vector3(0.0, 0.1, PI * 0.5), null, 10)
	_cyl(0.07, 0.07, 0.82, Vector3(-0.02, 0.8, -2.64), log_mat, Vector3(0.0, -0.16, PI * 0.5), null, 10)
	for ex in [-0.42, -0.2, 0.04, 0.26, 0.44]:
		_sphere(0.055, Vector3(ex, 0.66, -2.74), _mat("ember_bed"), Vector3(1.2, 0.7, 1.0), null, false, 8)

	# Flames: layered cones that dance in update().
	var flame_specs := [
		[-0.38, 0.16, 0.62, 0.3, "flame_outer"], [-0.18, 0.2, 0.86, 1.1, "flame_outer"],
		[0.02, 0.24, 1.0, 2.0, "flame_outer"], [0.22, 0.2, 0.82, 2.8, "flame_outer"],
		[0.4, 0.15, 0.58, 3.5, "flame_outer"], [-0.1, 0.13, 0.62, 0.7, "flame_inner"],
		[0.1, 0.15, 0.68, 1.8, "flame_inner"],
	]
	for spec in flame_specs:
		var fx: float = spec[0]
		var fr: float = spec[1]
		var fh: float = spec[2]
		var fphase: float = spec[3]
		var fkey: String = spec[4]
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = fr
		cone.height = fh
		cone.radial_segments = 7
		cone.rings = 1
		var base_y := 0.8 + fh * 0.5
		var flame := _mesh_node(cone, _mat(fkey), self, Vector3(fx, base_y, -2.72), Vector3.ZERO, Vector3.ONE, false)
		_flames.append(flame)
		_flame_base_y.append(base_y)
		_flame_phase.append(fphase)
		_flame_height.append(fh)

	# Soft additive glow around the fire.
	var glow_mesh := QuadMesh.new()
	glow_mesh.size = Vector2(1.9, 1.7)
	_fire_glow_quad = _mesh_node(glow_mesh, _fire_glow_mat, self, Vector3(0.0, 1.15, -2.55), Vector3.ZERO, Vector3.ONE, false)

	# Rising sparks.
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_mat.billboard_keep_scale = true
	spark_mat.albedo_texture = _glow_tex
	spark_mat.albedo_color = Color(1.0, 0.76, 0.36, 1.0)
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.disable_receive_shadows = true
	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.13, 0.13)
	var sparks := CPUParticles3D.new()
	sparks.name = "HearthSparks"
	sparks.position = Vector3(0.0, 1.0, -2.72)
	sparks.amount = 16
	sparks.lifetime = 1.7
	sparks.preprocess = 1.7
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.26
	sparks.direction = Vector3.UP
	sparks.spread = 22.0
	sparks.gravity = Vector3(0.0, 0.5, 0.0)
	sparks.initial_velocity_min = 0.35
	sparks.initial_velocity_max = 1.0
	sparks.scale_amount_min = 0.3
	sparks.scale_amount_max = 0.85
	sparks.color = Color(1.0, 0.74, 0.34, 1.0)
	sparks.mesh = spark_quad
	sparks.material_override = spark_mat
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.local_coords = false
	add_child(sparks)

	# Real light: flickers in update().
	hearth_light = OmniLight3D.new()
	hearth_light.name = "HearthLight"
	hearth_light.position = Vector3(0.0, 1.5, -2.3)
	hearth_light.light_color = Color(1.0, 0.56, 0.24)
	hearth_light.light_energy = 3.2
	hearth_light.omni_range = 10.5
	hearth_light.omni_attenuation = 1.1
	hearth_light.shadow_enabled = false
	add_child(hearth_light)

	# Mantel candles and a tiny framed picture.
	for cx in [-0.78, -0.55, 0.1, 0.78]:
		var ch := 0.2 + 0.05 * absf(cx * 3.0)
		_cyl(0.045, 0.05, ch, Vector3(cx, 2.13 + ch * 0.5, -2.5), _mat("candle"), Vector3.ZERO, null, 10)
		_sphere(0.036, Vector3(cx, 2.13 + ch + 0.05, -2.5), _mat("candle_flame"), Vector3(0.8, 1.3, 0.8), null, false, 8)
	_box(Vector3(0.4, 0.34, 0.05), Vector3(0.42, 2.36, -2.52), _mat("teal"), Vector3.ZERO, null, false)
	_box(Vector3(0.3, 0.24, 0.06), Vector3(0.42, 2.36, -2.51), _mat("ochre"), Vector3.ZERO, null, false)
	_sphere(0.07, Vector3(0.36, 2.4, -2.47), _mat("cream"), Vector3(1.0, 1.0, 0.3), null, false, 8)


func _camera_body_add(center: Vector3, size: Vector3) -> void:
	# Extra camera-only blocker for tall pieces.
	if _camera_body == null:
		_camera_body = StaticBody3D.new()
		_camera_body.name = "CameraBlockers"
		_camera_body.collision_layer = 2
		add_child(_camera_body)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = center
	_camera_body.add_child(col)


# ---------------------------------------------------------------------------
# Lanterns
# ---------------------------------------------------------------------------
func _add_lantern(pos: Vector3, beam_y: float, energy: float, with_light: bool = true) -> void:
	var chain_top := beam_y - 0.12
	var chain_bottom := pos.y + 0.2
	_cyl(0.018, 0.018, chain_top - chain_bottom, Vector3(pos.x, (chain_top + chain_bottom) * 0.5, pos.z), _mat("brass"), Vector3.ZERO, null, 8, false)
	_cyl(0.03, 0.24, 0.16, Vector3(pos.x, pos.y + 0.16, pos.z), _mat("brass"), Vector3.ZERO, null, 12, false)
	_box(Vector3(0.28, 0.36, 0.28), Vector3(pos.x, pos.y - 0.1, pos.z), _mat("lantern_glass"), Vector3.ZERO, null, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.032, 0.4, 0.032), Vector3(pos.x + sx * 0.145, pos.y - 0.1, pos.z + sz * 0.145), _mat("timber"), Vector3.ZERO, null, false)
	_cyl(0.17, 0.13, 0.07, Vector3(pos.x, pos.y - 0.31, pos.z), _mat("brass"), Vector3.ZERO, null, 12, false)
	if with_light:
		var light := OmniLight3D.new()
		light.position = Vector3(pos.x, pos.y - 0.12, pos.z + 0.1)
		light.light_color = Color(1.0, 0.72, 0.42)
		light.light_energy = energy
		light.omni_range = 9.0
		light.omni_attenuation = 1.25
		light.shadow_enabled = false
		add_child(light)
		_lantern_lights.append(light)
		_lantern_base_energy.append(energy)


func _build_lanterns() -> void:
	# Lanterns hang off-centre so the view from the door to the hearth stays clear.
	_add_lantern(Vector3(-1.5, 3.45, -1.9), 4.29, 1.5)
	_add_lantern(Vector3(2.85, 3.45, 1.5), 4.29, 1.15)
	# A soft low fill so corners never go black in the Compatibility renderer.
	var fill := OmniLight3D.new()
	fill.name = "RoomFill"
	fill.position = Vector3(0.0, 2.6, 0.3)
	fill.light_color = Color(1.0, 0.82, 0.64)
	fill.light_energy = 0.34
	fill.omni_range = 12.0
	fill.omni_attenuation = 1.5
	fill.shadow_enabled = false
	add_child(fill)


# ---------------------------------------------------------------------------
# Rug
# ---------------------------------------------------------------------------
func _build_rug() -> void:
	var cx := 0.0
	var cz := -0.85
	_box(Vector3(3.6, 0.014, 2.8), Vector3(cx, FLOOR_Y + 0.007, cz), _mat("coral"), Vector3.ZERO, null, false)
	_box(Vector3(3.26, 0.014, 2.46), Vector3(cx, FLOOR_Y + 0.015, cz), _mat("teal"), Vector3.ZERO, null, false)
	_box(Vector3(2.86, 0.014, 2.06), Vector3(cx, FLOOR_Y + 0.023, cz), _mat("cream"), Vector3.ZERO, null, false)
	_cyl(0.66, 0.66, 0.014, Vector3(cx, FLOOR_Y + 0.033, cz), _mat("ochre"), Vector3.ZERO, null, 24, false)
	_cyl(0.42, 0.42, 0.014, Vector3(cx, FLOOR_Y + 0.041, cz), _mat("teal_dark"), Vector3.ZERO, null, 24, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.2, 0.012, 0.2), Vector3(cx + sx * 1.42, FLOOR_Y + 0.033, cz + sz * 1.04), _mat("ochre"), Vector3(0.0, PI * 0.25, 0.0), null, false)


# ---------------------------------------------------------------------------
# Bed in the back-left corner
# ---------------------------------------------------------------------------
func _build_bed() -> void:
	var bx := -3.15
	var bz := -1.93
	var frame := _mat("wood")
	var frame_dark := _mat("wood_dark")
	# Frame and legs.
	_box(Vector3(1.7, 0.34, 2.2), Vector3(bx, FLOOR_Y + 0.26, bz), frame)
	for lx in [-0.76, 0.76]:
		for lz in [-0.98, 0.98]:
			_box(Vector3(0.14, 0.14, 0.14), Vector3(bx + lx, FLOOR_Y + 0.07, bz + lz), frame_dark)
	# Headboard with teal panel, footboard.
	_box(Vector3(1.78, 1.25, 0.12), Vector3(bx, FLOOR_Y + 0.78, -3.02), frame)
	_box(Vector3(1.36, 0.66, 0.05), Vector3(bx, FLOOR_Y + 1.02, -2.95), _mat("teal"))
	_box(Vector3(1.78, 0.72, 0.1), Vector3(bx, FLOOR_Y + 0.52, -0.86), frame)
	_box(Vector3(1.4, 0.3, 0.05), Vector3(bx, FLOOR_Y + 0.58, -0.81), _mat("teal_light"))
	# Mattress, blanket, folded throw, pillows.
	_box(Vector3(1.56, 0.24, 2.0), Vector3(bx, FLOOR_Y + 0.55, bz), _mat("cream"))
	_box(Vector3(1.62, 0.14, 1.3), Vector3(bx, FLOOR_Y + 0.66, -1.56), _mat("teal"))
	_box(Vector3(1.63, 0.16, 0.16), Vector3(bx, FLOOR_Y + 0.68, -0.94), _mat("teal_light"))
	_box(Vector3(1.63, 0.05, 0.14), Vector3(bx, FLOOR_Y + 0.77, -1.2), _mat("ochre"))
	_sphere(0.34, Vector3(bx - 0.34, FLOOR_Y + 0.74, -2.7), _mat("cream"), Vector3(1.0, 0.5, 0.65), null, true, 14)
	_sphere(0.34, Vector3(bx + 0.34, FLOOR_Y + 0.74, -2.7), _mat("cream"), Vector3(1.0, 0.5, 0.65), null, true, 14)
	_collider(Vector3(bx, FLOOR_Y + 0.75, bz), Vector3(1.76, 1.55, 2.3))


# ---------------------------------------------------------------------------
# Table and chairs on the right
# ---------------------------------------------------------------------------
func _add_chair(center: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(center.x, FLOOR_Y, center.z)
	root.rotation.y = yaw
	add_child(root)
	var wood := _mat("wood")
	var dark := _mat("wood_dark")
	_box(Vector3(0.52, 0.09, 0.52), Vector3(0.0, 0.46, 0.0), wood, Vector3.ZERO, root)
	_box(Vector3(0.46, 0.07, 0.46), Vector3(0.0, 0.53, 0.0), _mat("teal"), Vector3.ZERO, root)
	for lx in [-0.21, 0.21]:
		for lz in [-0.21, 0.21]:
			_box(Vector3(0.07, 0.45, 0.07), Vector3(lx, 0.225, lz), dark, Vector3.ZERO, root)
		_box(Vector3(0.07, 0.72, 0.07), Vector3(lx, 0.82, -0.23), dark, Vector3.ZERO, root)
	_box(Vector3(0.52, 0.24, 0.08), Vector3(0.0, 1.06, -0.23), _mat("teal_light"), Vector3.ZERO, root)
	_box(Vector3(0.56, 0.07, 0.1), Vector3(0.0, 1.2, -0.23), wood, Vector3.ZERO, root)
	_box(Vector3(0.42, 0.34, 0.05), Vector3(0.0, 0.84, -0.22), _mat("ochre"), Vector3.ZERO, root)


func _build_table_and_chairs() -> void:
	var tx := 2.6
	var tz := -0.55
	var top_y := FLOOR_Y + 0.82
	var wood := _mat("wood")
	var light := _mat("wood_light")
	var dark := _mat("wood_dark")
	# Table top, apron, legs.
	_box(Vector3(1.72, 0.1, 1.12), Vector3(tx, top_y, tz), light)
	_box(Vector3(1.5, 0.14, 0.9), Vector3(tx, top_y - 0.12, tz), wood)
	for lx in [-0.7, 0.7]:
		for lz in [-0.42, 0.42]:
			_cyl(0.06, 0.075, 0.74, Vector3(tx + lx, FLOOR_Y + 0.37, tz + lz), dark, Vector3.ZERO, null, 10)
	# Runner and table things.
	_box(Vector3(0.5, 0.025, 1.16), Vector3(tx, top_y + 0.06, tz), _mat("teal"), Vector3.ZERO, null, false)
	_cyl(0.2, 0.2, 0.025, Vector3(tx - 0.46, top_y + 0.065, tz - 0.2), _mat("cream"), Vector3.ZERO, null, 18, false)
	_cyl(0.18, 0.18, 0.025, Vector3(tx + 0.42, top_y + 0.065, tz + 0.2), _mat("cream"), Vector3.ZERO, null, 18, false)
	_cyl(0.065, 0.055, 0.13, Vector3(tx - 0.3, top_y + 0.12, tz + 0.24), _mat("ochre"), Vector3.ZERO, null, 12)
	_cyl(0.065, 0.055, 0.13, Vector3(tx + 0.52, top_y + 0.12, tz - 0.3), _mat("coral"), Vector3.ZERO, null, 12)
	_cyl(0.045, 0.05, 0.2, Vector3(tx, top_y + 0.16, tz), _mat("candle"), Vector3.ZERO, null, 10)
	_sphere(0.04, Vector3(tx, top_y + 0.3, tz), _mat("candle_flame"), Vector3(0.8, 1.3, 0.8), null, false, 8)
	_sphere(0.22, Vector3(tx + 0.1, top_y + 0.12, tz - 0.02), _mat("teal_light"), Vector3(1.2, 0.55, 1.2), null, false, 14)
	_collider(Vector3(tx, FLOOR_Y + 0.55, tz), Vector3(1.84, 1.1, 1.24))

	# Three chairs: back, front and left side.
	_add_chair(Vector3(tx, 0.0, tz - 0.86), 0.0)
	_collider(Vector3(tx, FLOOR_Y + 0.5, tz - 0.86), Vector3(0.62, 1.0, 0.62))
	_add_chair(Vector3(tx, 0.0, tz + 0.86), PI)
	_collider(Vector3(tx, FLOOR_Y + 0.5, tz + 0.86), Vector3(0.62, 1.0, 0.62))
	_add_chair(Vector3(tx - 1.12, 0.0, tz), PI * 0.5)
	_collider(Vector3(tx - 1.12, FLOOR_Y + 0.5, tz), Vector3(0.62, 1.0, 0.62))


# ---------------------------------------------------------------------------
# Bookshelf on the right wall
# ---------------------------------------------------------------------------
func _build_shelf() -> void:
	var sx := 3.82
	var board_y := [0.58, 1.1, 1.62, 2.14, 2.66, 3.08]
	var wood := _mat("wood_light")
	var dark := _mat("wood_dark")
	# Back, sides and boards.
	_box(Vector3(0.06, 2.62, 1.94), Vector3(4.0, FLOOR_Y + 1.31, 0.0), dark)
	for sz in [-0.94, 0.94]:
		_box(Vector3(0.42, 2.62, 0.07), Vector3(sx, FLOOR_Y + 1.31, sz), wood)
	for by in board_y:
		_box(Vector3(0.42, 0.06, 1.9), Vector3(sx, float(by), 0.0), wood)
	# Books in the colours of the house and garden.
	var book_keys := ["book_teal", "book_coral", "book_ochre", "book_cream", "book_navy", "book_green", "book_pink"]
	for level in 5:
		var shelf_top: float = float(board_y[level]) + 0.03
		var z := -0.86
		while z < 0.8:
			var gap_roll := _rng.randf()
			var bw := _rng.randf_range(0.05, 0.105)
			var bh := _rng.randf_range(0.26, 0.42)
			if gap_roll > 0.1 and z + bw < 0.86:
				var key: String = book_keys[_rng.randi_range(0, book_keys.size() - 1)]
				_box(Vector3(0.24, bh, bw), Vector3(3.77, shelf_top + bh * 0.5, z + bw * 0.5), _mat(key), Vector3.ZERO, null, false)
			z += bw + 0.01
	# Top shelf decor: plant, jug and a little stack.
	_cyl(0.15, 0.12, 0.24, Vector3(3.8, FLOOR_Y + 2.74, 0.55), _mat("terracotta"), Vector3.ZERO, null, 12)
	for i in 5:
		var a := TAU * float(i) / 5.0
		_sphere(0.16, Vector3(3.8 + cos(a) * 0.1, FLOOR_Y + 2.98 + 0.05 * (i % 2), 0.55 + sin(a) * 0.1), _mat("leaf" if i % 2 == 0 else "leaf_light"), Vector3.ONE, null, false, 10)
	_cyl(0.09, 0.12, 0.34, Vector3(3.8, FLOOR_Y + 2.79, -0.5), _mat("teal_light"), Vector3.ZERO, null, 12)
	_sphere(0.1, Vector3(3.8, FLOOR_Y + 2.98, -0.5), _mat("teal"), Vector3.ONE, null, false, 10)
	_box(Vector3(0.26, 0.07, 0.34), Vector3(3.78, FLOOR_Y + 2.675, 0.02), _mat("book_coral"), Vector3(0.0, 0.2, 0.0), null, false)
	_box(Vector3(0.25, 0.07, 0.32), Vector3(3.78, FLOOR_Y + 2.745, 0.0), _mat("book_ochre"), Vector3(0.0, -0.15, 0.0), null, false)
	_collider(Vector3(sx, FLOOR_Y + 1.3, 0.0), Vector3(0.46, 2.62, 1.98))


# ---------------------------------------------------------------------------
# Bench, coat rack, plant, pictures, log basket
# ---------------------------------------------------------------------------
func _build_extras() -> void:
	# Window bench under the front-left window.
	var bx := -2.55
	var bz := 2.7
	_box(Vector3(1.5, 0.1, 0.44), Vector3(bx, FLOOR_Y + 0.44, bz), _mat("wood_light"))
	_box(Vector3(1.38, 0.09, 0.38), Vector3(bx, FLOOR_Y + 0.53, bz), _mat("teal"))
	for lx in [-0.66, 0.66]:
		_box(Vector3(0.1, 0.42, 0.4), Vector3(bx + lx, FLOOR_Y + 0.21, bz), _mat("wood"))
	_box(Vector3(1.5, 0.32, 0.08), Vector3(bx, FLOOR_Y + 0.68, bz + 0.2), _mat("wood_light"))
	_collider(Vector3(bx, FLOOR_Y + 0.45, bz), Vector3(1.6, 0.9, 0.52))

	# Coat rack beside the door.
	var cx := -1.35
	var cz := 2.72
	_cyl(0.22, 0.26, 0.06, Vector3(cx, FLOOR_Y + 0.03, cz), _mat("wood_dark"), Vector3.ZERO, null, 14)
	_cyl(0.045, 0.055, 1.9, Vector3(cx, FLOOR_Y + 0.95, cz), _mat("wood_dark"), Vector3.ZERO, null, 10)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		_box(Vector3(0.22, 0.045, 0.045), Vector3(cx + cos(a) * 0.13, FLOOR_Y + 1.82, cz + sin(a) * 0.13), _mat("brass"), Vector3(0.0, -a, 0.0), null, false)
	# A teal coat and a coral scarf hanging on the rack.
	_sphere(0.2, Vector3(cx + 0.14, FLOOR_Y + 1.35, cz + 0.06), _mat("teal"), Vector3(0.75, 1.6, 0.55))
	_box(Vector3(0.1, 0.62, 0.08), Vector3(cx - 0.16, FLOOR_Y + 1.38, cz + 0.02), _mat("coral"), Vector3(0.0, 0.3, 0.06))
	_collider(Vector3(cx, FLOOR_Y + 0.6, cz), Vector3(0.32, 1.2, 0.32))

	# Potted plant in the front-right corner.
	var px := 3.42
	var pz := 2.55
	_cyl(0.27, 0.2, 0.42, Vector3(px, FLOOR_Y + 0.21, pz), _mat("terracotta"), Vector3.ZERO, null, 14)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.2
		var tilt := 0.55 if i % 2 == 0 else 0.32
		_sphere(0.27, Vector3(px + cos(a) * 0.2 * tilt * 2.0, FLOOR_Y + 0.72 + 0.12 * (i % 3), pz + sin(a) * 0.2 * tilt * 2.0), _mat("leaf" if i % 2 == 0 else "leaf_light"), Vector3(0.7, 1.3, 0.7), null, true, 10)
	_sphere(0.16, Vector3(px, FLOOR_Y + 1.12, pz), _mat("leaf_light"), Vector3(1.0, 1.3, 1.0), null, false, 10)
	_collider(Vector3(px, FLOOR_Y + 0.5, pz), Vector3(0.55, 1.0, 0.55))

	# Log basket beside the fireplace (no collider, tucked against the stone).
	_cyl(0.3, 0.25, 0.42, Vector3(1.72, FLOOR_Y + 0.21, -2.68), _mat("wood_light"), Vector3.ZERO, null, 12)
	for i in 3:
		_cyl(0.07, 0.07, 0.62, Vector3(1.64 + i * 0.09, FLOOR_Y + 0.5, -2.68), _mat("wood_dark"), Vector3(0.0, 0.4 * i, PI * 0.5), null, 8)

	# Framed pictures on the walls.
	_box(Vector3(0.05, 0.66, 0.84), Vector3(-3.96, 2.5, 0.0), _mat("wood_dark"), Vector3.ZERO, null, false)
	_box(Vector3(0.06, 0.52, 0.7), Vector3(-3.945, 2.5, 0.0), _mat("teal_light"), Vector3.ZERO, null, false)
	_sphere(0.13, Vector3(-3.9, 2.64, -0.12), _mat("ochre"), Vector3(0.3, 1.0, 1.0), null, false, 10)
	_box(Vector3(0.06, 0.2, 0.7), Vector3(-3.905, 2.36, 0.02), _mat("leaf"), Vector3.ZERO, null, false)
	_box(Vector3(0.05, 0.56, 0.76), Vector3(3.96, 3.6, 0.0), _mat("wood_dark"), Vector3.ZERO, null, false)
	_box(Vector3(0.06, 0.42, 0.62), Vector3(3.94, 3.6, 0.0), _mat("cream"), Vector3.ZERO, null, false)
	_sphere(0.1, Vector3(3.9, 3.7, 0.16), _mat("coral"), Vector3(0.3, 1.0, 1.0), null, false, 10)
	_box(Vector3(0.06, 0.16, 0.62), Vector3(3.905, 3.48, 0.0), _mat("teal"), Vector3.ZERO, null, false)
