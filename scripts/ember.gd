extends Node3D
class_name Ember

## A glowing hearth ember waiting to be found. It bobs, spins and pulses softly.

var collected := false
var base_position := Vector3.ZERO
var phase := 0.0

var _model: Node3D
var _ring: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _light: OmniLight3D


func setup(point: Vector3, index: int, glow_tex: Texture2D) -> void:
	base_position = point
	position = point
	phase = index * 1.37
	_build(glow_tex)


func _build(glow_tex: Texture2D) -> void:
	_model = Node3D.new()
	_model.name = "EmberModel"
	_model.position = Vector3(0.0, 1.05, 0.0)
	add_child(_model)

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 0.72, 0.3)
	_core_mat.roughness = 0.2
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.55, 0.18)
	_core_mat.emission_energy_multiplier = 3.2

	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.21
	core_mesh.height = 0.42
	core_mesh.radial_segments = 18
	core_mesh.rings = 10
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.material_override = _core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(core)

	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.billboard_keep_scale = true
	_halo_mat.albedo_texture = glow_tex
	_halo_mat.albedo_color = Color(1.0, 0.67, 0.28, 0.9)
	_halo_mat.disable_receive_shadows = true
	_halo_mat.render_priority = 2

	var halo_mesh := QuadMesh.new()
	halo_mesh.size = Vector2(1.75, 1.75)
	var halo := MeshInstance3D.new()
	halo.mesh = halo_mesh
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(halo)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.31
	ring_mesh.outer_radius = 0.365
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.8, 0.4)
	ring_mat.roughness = 0.3
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.55, 0.2)
	ring_mat.emission_energy_multiplier = 1.6
	_ring = MeshInstance3D.new()
	_ring.mesh = ring_mesh
	_ring.material_override = ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	_model.add_child(_ring)

	# A faint pillar of light makes each ember readable from across the yard.
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.34
	beam_mesh.bottom_radius = 0.06
	beam_mesh.height = 2.8
	beam_mesh.radial_segments = 12
	beam_mesh.rings = 1
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(1.0, 0.68, 0.3, 0.115)
	beam_mat.disable_receive_shadows = true
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, 2.2, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.light_energy = 1.15
	_light.omni_range = 4.2
	_light.omni_attenuation = 1.5
	_light.shadow_enabled = false
	_model.add_child(_light)

	# Small sparks drifting around the core.
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.24, 0.24)
	var sparks := CPUParticles3D.new()
	sparks.amount = 10
	sparks.lifetime = 2.2
	sparks.preprocess = 2.2
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.5
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.gravity = Vector3(0.0, 0.35, 0.0)
	sparks.initial_velocity_min = 0.08
	sparks.initial_velocity_max = 0.32
	sparks.scale_amount_min = 0.25
	sparks.scale_amount_max = 0.55
	sparks.color = Color(1.0, 0.86, 0.5, 0.95)
	sparks.mesh = spark_mesh
	sparks.material_override = _halo_mat
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.local_coords = false
	_model.add_child(sparks)


func _process(delta: float) -> void:
	if collected:
		return
	phase += delta
	_model.position.y = 1.05 + sin(phase * 2.1) * 0.14
	_model.rotation.y += delta * 1.5
	_ring.rotation.x = PI / 2.0 + sin(phase * 0.9) * 0.38
	_ring.rotation.z += delta * 0.8
	_halo_mat.albedo_color.a = 0.8 + 0.12 * sin(phase * 3.0)
	_light.light_energy = 1.05 + 0.2 * sin(phase * 3.0)


func collect() -> void:
	collected = true
	visible = false
	set_process(false)


func reset_ember() -> void:
	collected = false
	visible = true
	phase = 0.0
	_model.position.y = 1.05
	_model.rotation = Vector3.ZERO
	_ring.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	set_process(true)
