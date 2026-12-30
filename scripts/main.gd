extends Node3D

## Hearthlight — a short cozy 3D game.
## Find five glowing embers around the garden and inside the house, then light
## the porch lantern before the dusk timer runs out. WASD/arrows move, Space
## jumps, E lights the hearth, F opens the front door, R restarts. On phones
## and tablets, on-screen stick and buttons do the same.

const TouchControlsScript := preload("res://scripts/touch_controls.gd")

enum State { TITLE, PLAYING, WON, LOST }

const REQUIRED_EMBERS := 5
const RUN_TIME := 80.0
const SPAWN_POINT := Vector3(0.0, 0.08, 13.0)
const EMBER_POSITIONS := [
	Vector3(-7.2, 0.0, 15.4),
	Vector3(10.5, 0.0, 12.8),
	Vector3(13.2, 0.0, 5.0),
	Vector3(-13.2, 0.0, 5.0),
	Vector3(-1.5, 0.53, -0.45),
]
const BEACON_POS := Vector3(1.72, 0.53, 4.38)
const CAMERA_OFFSET := Vector3(0.0, 11.8, 15.8)
const CAMERA_LOOK_BIAS := Vector3(0.0, 1.5, -4.2)
const PLAY_FOV := 45.0
const CINEMATIC_FOV := 40.0
const TITLE_LOOK := Vector3(-3.9, 3.0, 4.0)

const COL_GOLD := Color(1.0, 0.76, 0.43)
const COL_CREAM := Color(0.98, 0.93, 0.84)
const COL_BODY := Color(0.9, 0.85, 0.77)
const COL_MUTED := Color(0.72, 0.7, 0.68)
const COL_NAVY := Color(0.043, 0.06, 0.105)
const COL_CORAL := Color(1.0, 0.47, 0.37)

var state: int = State.TITLE
var time_left := RUN_TIME
var embers_found := 0
var focused := true

var world: WorldBuilder
var player: HearthPlayer
var camera: Camera3D
var embers: Array[Ember] = []
var sfx: GameSfx

var _ember_spark_mat: StandardMaterial3D
var _dust_mat: StandardMaterial3D
var _beacon_orb_mat: StandardMaterial3D
var _beacon_glow_mat: StandardMaterial3D
var _beacon_light: OmniLight3D
var _camera_look := Vector3.ZERO
var _win_time := 0.0
var _elapsed := 0.0
var _near_beacon := false
var _near_door := false
var _player_indoors := false
var _indoor_blend := 0.0
var _context_override_timer := 0.0
var _context_override_text := ""
var _context_state := ""
var touch_controls: Control
var _controls_panel: PanelContainer
var _touch_mode := false

# UI
var _ui: CanvasLayer
var _hud_root: Control
var _title_overlay: Control
var _end_overlay: Control
var _objective_label: Label
var _count_label: Label
var _timer_label: Label
var _timer_panel: PanelContainer
var _context_panel: PanelContainer
var _context_label: Label
var _toast_label: Label
var _pip_panels: Array[Panel] = []
var _end_eyebrow: Label
var _end_title: Label
var _end_subtitle: Label
var _end_stats: Label
var _end_button: Button
var _pip_style_empty: StyleBoxFlat
var _pip_style_found: StyleBoxFlat
var _toast_tween: Tween
var _end_tween: Tween

var _font_display: Font
var _font_body: Font
var _font_body_bold: Font


func _ready() -> void:
	_setup_input()
	_load_fonts()
	_touch_mode = _detect_touch_ui()

	world = WorldBuilder.new()
	world.name = "World"
	world.reserved_spots = [
		Vector3(-4.9, 0.0, 20.3), Vector3(4.2, 0.0, 19.8), Vector3(3.4, 0.0, 15.0),
		Vector3(-3.6, 0.0, 8.6), Vector3(4.95, 0.0, 4.3), Vector3(2.15, 0.0, 22.35),
	]
	for p in EMBER_POSITIONS:
		world.reserved_spots.append(p)
	add_child(world)
	world.build()

	_make_effect_materials()

	player = HearthPlayer.new()
	player.name = "Player"
	add_child(player)
	player.reset_to(SPAWN_POINT)
	player.jumped.connect(_on_player_jumped)
	player.landed.connect(_on_player_landed)

	camera = Camera3D.new()
	camera.name = "GameCamera"
	camera.fov = CINEMATIC_FOV
	camera.near = 0.1
	camera.far = 150.0
	camera.current = true
	add_child(camera)
	_camera_look = _title_look_point()
	camera.position = _title_camera_point()
	camera.look_at(_camera_look, Vector3.UP)

	for i in EMBER_POSITIONS.size():
		var ember := Ember.new()
		ember.name = "Ember%d" % (i + 1)
		add_child(ember)
		ember.setup(EMBER_POSITIONS[i], i, world.glow_texture)
		embers.append(ember)

	_build_beacon()

	sfx = GameSfx.new()
	sfx.name = "Sfx"
	add_child(sfx)

	_build_ui()
	_build_touch_controls()
	_enter_title()


func _setup_input() -> void:
	_bind_action("move_left", [KEY_A, KEY_LEFT])
	_bind_action("move_right", [KEY_D, KEY_RIGHT])
	_bind_action("move_up", [KEY_W, KEY_UP])
	_bind_action("move_down", [KEY_S, KEY_DOWN])
	_bind_action("jump", [KEY_SPACE])
	_bind_action("interact", [KEY_E])
	_bind_action("door", [KEY_F, KEY_ENTER, KEY_KP_ENTER])
	_bind_action("restart", [KEY_R])
	_bind_action("start", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE])


func _detect_touch_ui() -> bool:
	# Android and iOS show the on-screen stick and buttons. Desktop browsers and
	# desktop windows keep the keyboard layout unless a touchscreen is present.
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var js := "(navigator.maxTouchPoints > 0 || ('ontouchstart' in window) || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches))"
		var web_touch = JavaScriptBridge.eval(js, true)
		if typeof(web_touch) == TYPE_BOOL and bool(web_touch):
			return true
	return DisplayServer.is_touchscreen_available()


func set_touch_mode(enabled: bool) -> void:
	# Also used by the test runner, which runs on a desktop without a touchscreen.
	_touch_mode = enabled
	if _controls_panel != null:
		_controls_panel.visible = not enabled and state == State.PLAYING
	if touch_controls != null and state == State.PLAYING:
		touch_controls.set_active(enabled)


func _bind_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key as Key
		InputMap.action_add_event(action, event)


func _load_fonts() -> void:
	var display_base: Font = load("res://assets/fonts/Fraunces.ttf")
	var body_base: Font = load("res://assets/fonts/Nunito.ttf")
	if display_base != null:
		var display := FontVariation.new()
		display.base_font = display_base
		display.variation_embolden = 0.85
		_font_display = display
	else:
		_font_display = ThemeDB.fallback_font
	if body_base != null:
		var regular := FontVariation.new()
		regular.base_font = body_base
		regular.variation_embolden = 0.2
		_font_body = regular
		var bold := FontVariation.new()
		bold.base_font = body_base
		bold.variation_embolden = 0.65
		_font_body_bold = bold
	else:
		_font_body = ThemeDB.fallback_font
		_font_body_bold = ThemeDB.fallback_font


func _make_effect_materials() -> void:
	_ember_spark_mat = StandardMaterial3D.new()
	_ember_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ember_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ember_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ember_spark_mat.billboard_keep_scale = true
	_ember_spark_mat.albedo_texture = world.glow_texture
	_ember_spark_mat.albedo_color = Color(1.0, 0.8, 0.42, 1.0)
	_ember_spark_mat.vertex_color_use_as_albedo = true
	_ember_spark_mat.disable_receive_shadows = true

	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_mat.billboard_keep_scale = true
	_dust_mat.albedo_texture = world.glow_texture
	_dust_mat.albedo_color = Color(0.82, 0.74, 0.6, 0.45)
	_dust_mat.disable_receive_shadows = true


# ---------------------------------------------------------------------------
# Beacon
# ---------------------------------------------------------------------------
func _build_beacon() -> void:
	var root := Node3D.new()
	root.name = "HearthBeacon"
	root.position = BEACON_POS
	add_child(root)

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.46, 0.44, 0.42)
	stone.roughness = 0.92
	var stone_light := StandardMaterial3D.new()
	stone_light.albedo_color = Color(0.62, 0.58, 0.52)
	stone_light.roughness = 0.9
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.93, 0.64, 0.24)
	brass.roughness = 0.32
	brass.metallic = 0.75
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.08, 0.075, 0.08)
	metal.roughness = 0.42
	metal.metallic = 0.55

	_beacon_orb_mat = StandardMaterial3D.new()
	_beacon_orb_mat.albedo_color = Color(1.0, 0.68, 0.28)
	_beacon_orb_mat.roughness = 0.2
	_beacon_orb_mat.emission_enabled = true
	_beacon_orb_mat.emission = Color(1.0, 0.52, 0.18)
	_beacon_orb_mat.emission_energy_multiplier = 0.75

	_beacon_glow_mat = _make_billboard_material(Color(1.0, 0.68, 0.3, 0.22))

	_part(_cyl_mesh(0.24, 0.32, 0.56, 14), stone, root, Vector3(0.0, 0.28, 0.0))
	_part(_cyl_mesh(0.29, 0.29, 0.07, 14), stone_light, root, Vector3(0.0, 0.59, 0.0))
	_part(_cyl_mesh(0.065, 0.085, 0.56, 10), metal, root, Vector3(0.0, 0.89, 0.0))
	_part(_cyl_mesh(0.24, 0.15, 0.1, 14), brass, root, Vector3(0.0, 1.17, 0.0))
	_part(_sphere_mesh(0.25, 18), _beacon_orb_mat, root, Vector3(0.0, 1.41, 0.0), Vector3.ZERO, false)
	for i in 6:
		var angle := TAU * float(i) / 6.0 + 0.26
		_part(_box_mesh(Vector3(0.035, 0.55, 0.035)), metal, root,
			Vector3(cos(angle) * 0.305, 1.41, sin(angle) * 0.305), Vector3.ZERO, false)
	for y in [1.16, 1.66]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.29
		ring.outer_radius = 0.345
		ring.rings = 24
		ring.ring_segments = 8
		_part(ring, metal, root, Vector3(0.0, float(y), 0.0), Vector3.ZERO, false)
	_part(_cyl_mesh(0.03, 0.34, 0.2, 12), metal, root, Vector3(0.0, 1.77, 0.0))
	var handle := TorusMesh.new()
	handle.inner_radius = 0.11
	handle.outer_radius = 0.155
	handle.rings = 20
	handle.ring_segments = 8
	_part(handle, brass, root, Vector3(0.0, 1.96, 0.0), Vector3(PI / 2.0, 0.0, 0.0), false)

	_add_billboard_quad(2.0, _beacon_glow_mat, root, Vector3(0.0, 1.41, 0.0))
	_beacon_light = OmniLight3D.new()
	_beacon_light.name = "BeaconLight"
	_beacon_light.position = Vector3(0.0, 1.42, 0.0)
	_beacon_light.light_color = Color(1.0, 0.6, 0.28)
	_beacon_light.light_energy = 0.7
	_beacon_light.omni_range = 5.5
	_beacon_light.omni_attenuation = 1.35
	_beacon_light.shadow_enabled = false
	root.add_child(_beacon_light)

	# A few lazy sparks circling the hearth lantern.
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.24, 0.24)
	var sparks := CPUParticles3D.new()
	sparks.amount = 10
	sparks.lifetime = 2.8
	sparks.preprocess = 2.8
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.38
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.gravity = Vector3(0.0, 0.3, 0.0)
	sparks.initial_velocity_min = 0.06
	sparks.initial_velocity_max = 0.24
	sparks.scale_amount_min = 0.22
	sparks.scale_amount_max = 0.5
	sparks.color = Color(1.0, 0.86, 0.5, 0.95)
	sparks.mesh = spark_mesh
	sparks.material_override = _ember_spark_mat
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.local_coords = false
	sparks.position = Vector3(0.0, 1.42, 0.0)
	root.add_child(sparks)

	_update_beacon_visuals(0, false)


func _update_beacon_visuals(count: int, lit: bool) -> void:
	if _beacon_orb_mat == null:
		return
	var extra := 3.5 if lit else 0.0
	_beacon_orb_mat.emission_energy_multiplier = 0.75 + 0.52 * float(count) + extra
	_beacon_glow_mat.albedo_color = Color(1.0, 0.68, 0.3, minf(1.0, 0.22 + 0.07 * float(count) + (0.28 if lit else 0.0)))
	_beacon_light.light_energy = 0.7 + 0.32 * float(count) + (2.6 if lit else 0.0)
	_beacon_light.omni_range = 5.5 + 0.45 * float(count) + (2.0 if lit else 0.0)


func _make_billboard_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = world.glow_texture
	mat.albedo_color = color
	mat.disable_receive_shadows = true
	return mat


func _add_billboard_quad(size: float, mat: Material, parent: Node, pos: Vector3) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _part(mesh: Mesh, mat: Material, parent: Node, pos: Vector3, rot: Vector3 = Vector3.ZERO,
		shadow: bool = true, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_v
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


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


func _sphere_mesh(radius: float, segments: int = 16) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(4, segments / 2)
	return mesh


# ---------------------------------------------------------------------------
# Game flow
# ---------------------------------------------------------------------------
func _enter_title() -> void:
	state = State.TITLE
	time_left = RUN_TIME
	embers_found = 0
	_near_door = false
	_player_indoors = false
	_indoor_blend = 0.0
	if world != null:
		world.set_door_open(false, true)
	player.controls_enabled = false
	if touch_controls != null:
		touch_controls.set_active(false)
	hud_root_set_visible(false)
	_title_overlay.visible = true
	_end_overlay.visible = false
	_title_overlay.modulate.a = 1.0
	_update_hud()


func _start_game() -> void:
	if _toast_tween != null:
		_toast_tween.kill()
	if _end_tween != null:
		_end_tween.kill()
	state = State.PLAYING
	time_left = RUN_TIME
	embers_found = 0
	_win_time = 0.0
	_context_override_timer = 0.0
	_context_override_text = ""
	_near_beacon = false
	_near_door = false
	_player_indoors = false
	_indoor_blend = 0.0
	_context_state = ""
	for ember in embers:
		ember.reset_ember()
	player.reset_to(SPAWN_POINT)
	player.controls_enabled = focused
	world.set_door_open(false, true)
	world.set_glow(0.0, 0.0)
	_update_beacon_visuals(0, false)
	_title_overlay.visible = false
	_end_overlay.visible = false
	hud_root_set_visible(true)
	if touch_controls != null:
		touch_controls.set_active(_touch_mode)
	if _controls_panel != null:
		_controls_panel.visible = not _touch_mode
	_context_panel.visible = false
	_toast_label.modulate.a = 0.0
	_update_hud()
	sfx.play("start")
	_show_toast("Find five embers — one is inside the house", 2.8)


func _end_game(won: bool) -> void:
	if state != State.PLAYING:
		return
	player.stop()
	_near_beacon = false
	_context_panel.visible = false
	if touch_controls != null:
		touch_controls.set_active(false)
	hud_root_set_visible(false)

	if won:
		state = State.WON
		_win_time = 0.0
		world.set_glow(1.0, 1.0)
		_update_beacon_visuals(REQUIRED_EMBERS, true)
		sfx.play("win")
		_spawn_celebration()
	else:
		state = State.LOST
		world.set_glow(0.0, 0.0)
		_update_beacon_visuals(embers_found, false)
		sfx.play("lose")

	_fill_end_screen(won)
	_end_overlay.visible = true
	_end_overlay.modulate.a = 0.0
	if _end_tween != null:
		_end_tween.kill()
	_end_tween = create_tween()
	_end_tween.tween_property(_end_overlay, "modulate:a", 1.0, 0.4)


func _fill_end_screen(won: bool) -> void:
	if won:
		var secs := int(ceil(time_left))
		_end_eyebrow.text = "THE HEARTH IS LIT"
		_end_eyebrow.add_theme_color_override("font_color", COL_GOLD)
		_end_title.text = "Home is aglow."
		_end_subtitle.text = "Every window is warm again. The embers did their work, and the garden settles into a golden evening."
		_end_stats.text = "5 / 5 embers  ·  %d:%02d to spare" % [secs / 60, secs % 60]
		_end_button.text = "Play again"
	else:
		_end_eyebrow.text = "DUSK FELL"
		_end_eyebrow.add_theme_color_override("font_color", Color(0.68, 0.73, 0.86))
		_end_title.text = "The dusk slipped away."
		_end_subtitle.text = "The embers faded before the hearth could be lit. The garden will wait for another evening."
		_end_stats.text = "%d / 5 embers found" % embers_found
		_end_button.text = "Try again"


func _on_begin_pressed() -> void:
	if sfx != null:
		sfx.play("click")
	_start_game()


func _collect_ember(ember: Ember) -> void:
	if state != State.PLAYING or ember.collected:
		return
	ember.collect()
	embers_found += 1
	world.set_glow(float(embers_found) / float(REQUIRED_EMBERS))
	_update_beacon_visuals(embers_found, false)
	_spawn_pickup_burst(ember.position + Vector3(0.0, 1.1, 0.0))
	sfx.play_pickup(embers_found)
	_update_hud()

	if embers_found >= REQUIRED_EMBERS:
		sfx.play("complete")
		_show_toast("All five embers found — return to the porch!", 3.2)
	else:
		_show_toast("Ember found  ·  %d / %d" % [embers_found, REQUIRED_EMBERS], 1.8)


func _handle_interact() -> void:
	if state != State.PLAYING or not _near_beacon:
		return
	if embers_found >= REQUIRED_EMBERS:
		_end_game(true)
	else:
		var remaining := REQUIRED_EMBERS - embers_found
		sfx.play("denied")
		_context_override_timer = 1.9
		_context_override_text = "The hearth lantern needs %d more ember%s." % [remaining, "" if remaining == 1 else "s"]


func _notification(_what: int) -> void:
	# Browsers and embedded previews can report focus loss even while the canvas
	# is visible, which froze the timer and controls. The short run keeps going
	# when focus changes, so the game never stalls on a hidden focus event.
	focused = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		if state != State.TITLE:
			if sfx != null:
				sfx.play("click")
			_start_game()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("start"):
		if state == State.TITLE or state == State.WON or state == State.LOST:
			if sfx != null:
				sfx.play("click")
			_start_game()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_elapsed += delta

	if state == State.PLAYING:
		player.controls_enabled = focused
		if focused:
			time_left = maxf(0.0, time_left - delta)
			_check_ember_pickups()
			_update_context(delta)
			if time_left <= 0.0:
				_end_game(false)
	else:
		_context_panel.visible = false
	_player_indoors = state == State.PLAYING and world.is_inside_house(player.global_position)
	world.set_indoor_view(_indoor_blend >= 0.5)
	_update_timer_label()
	if state == State.WON:
		_win_time += delta
		world.set_glow(1.0, clampf(_win_time / 0.8, 0.0, 1.0))

	_update_camera(delta)


func _check_ember_pickups() -> void:
	for ember in embers:
		if ember.collected:
			continue
		var dx := player.global_position.x - ember.position.x
		var dz := player.global_position.z - ember.position.z
		if dx * dx + dz * dz < 1.18 * 1.18 and absf(player.global_position.y - ember.position.y) < 2.0:
			_collect_ember(ember)


func _update_context(delta: float) -> void:
	_context_override_timer = maxf(0.0, _context_override_timer - delta)
	var dx := player.global_position.x - BEACON_POS.x
	var dz := player.global_position.z - BEACON_POS.z
	_near_beacon = dx * dx + dz * dz < 1.55 * 1.55 and player.global_position.y > 0.12
	_near_door = world.is_near_door(player.global_position)

	if focused and Input.is_action_just_pressed("door") and _near_door:
		if world.toggle_door(player.global_position):
			sfx.play("door")
		else:
			sfx.play("denied")
			_context_override_timer = 1.7
			_context_override_text = "Step clear of the doorway first."
	if focused and Input.is_action_just_pressed("interact"):
		_handle_interact()
		if state != State.PLAYING:
			return

	var mode := "hidden"
	var text := ""
	if _near_door:
		if _context_override_timer > 0.0:
			mode = "warning"
			text = _context_override_text
		else:
			mode = "action"
			if world.door_is_open:
				text = "Tap DOOR to close the door" if _touch_mode else "Press F to close the door"
			else:
				text = "Tap DOOR to open the door" if _touch_mode else "Press F to open the door"
	elif _near_beacon:
		if _context_override_timer > 0.0:
			mode = "warning"
			text = _context_override_text
		elif embers_found >= REQUIRED_EMBERS:
			mode = "action"
			text = "Tap LIGHT to light the hearth" if _touch_mode else "Press E to light the hearth"
		else:
			mode = "info"
			text = "Hearth lantern  ·  %d of %d embers" % [embers_found, REQUIRED_EMBERS]
	_context_panel.visible = mode != "hidden"
	if mode == "hidden":
		_context_state = mode
		return
	_context_label.text = text
	if mode != _context_state:
		_context_state = mode
		var border := Color(1.0, 0.76, 0.43, 0.95) if mode == "action" else (Color(1.0, 0.5, 0.38, 0.8) if mode == "warning" else Color(1.0, 0.76, 0.43, 0.22))
		_context_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.065, 0.11, 0.9), 24, border, 2 if mode != "info" else 1, 24, 12, 6))
		_context_label.add_theme_color_override("font_color", COL_GOLD if mode == "action" else (Color(1.0, 0.82, 0.78) if mode == "warning" else COL_CREAM))


func _update_hud() -> void:
	if _count_label == null:
		return
	_count_label.text = "%d / %d embers" % [embers_found, REQUIRED_EMBERS]
	if embers_found >= REQUIRED_EMBERS:
		_objective_label.text = "RETURN TO THE PORCH"
		_objective_label.add_theme_color_override("font_color", COL_GOLD)
	else:
		_objective_label.text = "FIND THE EMBERS"
		_objective_label.add_theme_color_override("font_color", COL_GOLD)
	for i in _pip_panels.size():
		_pip_panels[i].add_theme_stylebox_override("panel", _pip_style_found if i < embers_found else _pip_style_empty)
	_update_timer_label()


func _update_timer_label() -> void:
	if _timer_label == null:
		return
	var secs := int(ceil(time_left))
	_timer_label.text = "%d:%02d" % [secs / 60, secs % 60]
	if state == State.PLAYING and time_left <= 15.0:
		_timer_label.add_theme_color_override("font_color", COL_CORAL)
	else:
		_timer_label.add_theme_color_override("font_color", COL_CREAM)


func _show_toast(text: String, duration: float = 2.0) -> void:
	if _toast_label == null:
		return
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.55)


func hud_root_set_visible(value: bool) -> void:
	if _hud_root != null:
		_hud_root.visible = value


# ---------------------------------------------------------------------------
# Camera
# ---------------------------------------------------------------------------
func _title_camera_point() -> Vector3:
	return Vector3(1.2 + sin(_elapsed * 0.22) * 0.4, 7.4 + sin(_elapsed * 0.17) * 0.1, 21.0)


func _title_look_point() -> Vector3:
	return TITLE_LOOK


func _framed_cinematic(point: Vector3, look: Vector3) -> Vector3:
	# Pull the staged camera back a little on narrower screens so the whole house
	# stays in frame beside the title and end panels.
	var view_size := get_viewport().get_visible_rect().size
	var aspect := view_size.x / maxf(1.0, view_size.y)
	var zoom_out := clampf((1.68 - aspect) * 0.45, 0.0, 0.25)
	return look + (point - look) * (1.0 + zoom_out)


func _update_camera(delta: float) -> void:
	var desired_pos := Vector3.ZERO
	var desired_look := Vector3.ZERO
	var desired_fov := PLAY_FOV
	var follow_speed := 4.0
	var indoor_target := 1.0 if state == State.PLAYING and _player_indoors else 0.0
	_indoor_blend = lerpf(_indoor_blend, indoor_target, 1.0 - exp(-6.0 * delta))
	if absf(_indoor_blend - indoor_target) < 0.002:
		_indoor_blend = indoor_target

	match state:
		State.TITLE:
			desired_look = _title_look_point()
			desired_pos = _framed_cinematic(_title_camera_point(), desired_look)
			desired_fov = CINEMATIC_FOV
			follow_speed = 2.0
		State.PLAYING:
			var focus := player.global_position
			var outdoor_pos := focus + CAMERA_OFFSET
			var outdoor_look := focus + Vector3(0.0, 1.5, 0.0) + CAMERA_LOOK_BIAS
			# Indoor camera stays inside the room: above and behind the player,
			# clamped inside the walls and under the ceiling.
			var indoor_pos := Vector3(
				clampf(focus.x, -3.4, 3.4),
				clampf(focus.y + 3.5, 2.6, 4.05),
				clampf(focus.z + 3.3, -1.9, 2.4))
			var indoor_look := Vector3(
				clampf(focus.x, -3.5, 3.5),
				focus.y + 1.25,
				clampf(focus.z - 1.0, -2.9, 2.9))
			desired_pos = outdoor_pos.lerp(indoor_pos, _indoor_blend)
			desired_look = outdoor_look.lerp(indoor_look, _indoor_blend)
			desired_fov = lerpf(PLAY_FOV, 52.0, _indoor_blend)
			follow_speed = lerpf(4.2, 5.2, _indoor_blend)
		State.WON:
			desired_look = Vector3(-3.8, 3.05, 4.0)
			desired_pos = _framed_cinematic(Vector3(1.2 + sin(_win_time * 0.3) * 0.3, 7.4, 21.0), desired_look)
			desired_fov = CINEMATIC_FOV
			follow_speed = 2.4
		State.LOST:
			desired_look = Vector3(-3.1, 3.05, 4.2)
			desired_pos = _framed_cinematic(Vector3(2.6, 7.9, 22.2), desired_look)
			desired_fov = CINEMATIC_FOV
			follow_speed = 1.4

	var pos_weight := 1.0 - exp(-follow_speed * delta)
	var look_weight := 1.0 - exp(-(follow_speed + 0.8) * delta)
	camera.position = camera.position.lerp(desired_pos, pos_weight)
	_camera_look = _camera_look.lerp(desired_look, look_weight)
	camera.look_at(_camera_look, Vector3.UP)
	camera.fov = lerpf(camera.fov, desired_fov, 1.0 - exp(-2.6 * delta))


# ---------------------------------------------------------------------------
# Particles
# ---------------------------------------------------------------------------
func _spawn_system(pos: Vector3, amount: int, lifetime: float, speed_min: float, speed_max: float,
		gravity: Vector3, spread: float, size_min: float, size_max: float,
		color: Color, mat: StandardMaterial3D, scale_x: float = 1.0) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = true
	particles.amount = amount
	particles.lifetime = lifetime
	particles.explosiveness = 0.96
	particles.randomness = 0.35
	particles.position = pos
	particles.direction = Vector3.UP
	particles.spread = spread
	particles.gravity = gravity
	particles.initial_velocity_min = speed_min
	particles.initial_velocity_max = speed_max
	particles.scale_amount_min = size_min
	particles.scale_amount_max = size_max
	particles.color = color
	particles.mesh = quad
	particles.material_override = mat
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.local_coords = false
	particles.scale = Vector3(scale_x, 1.0, 1.0)
	add_child(particles)

	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = lifetime + 2.0
	timer.autostart = true
	particles.add_child(timer)
	timer.timeout.connect(particles.queue_free)
	return particles


func _spawn_pickup_burst(pos: Vector3) -> void:
	_spawn_system(pos, 26, 0.75, 2.2, 5.0, Vector3(0.0, -4.0, 0.0), 180.0, 0.25, 0.75,
		Color(1.0, 0.85, 0.5, 1.0), _ember_spark_mat)


func _spawn_celebration() -> void:
	var spots := [
		Vector3(1.72, 2.5, 4.5),
		Vector3(1.72, 5.4, 4.5),
		Vector3(-2.2, 4.4, 4.6),
		Vector3(2.4, 4.8, 4.6),
		Vector3(0.0, 6.2, 3.8),
	]
	for i in spots.size():
		_spawn_system(spots[i], 42, 1.9, 5.0, 9.0, Vector3(0.0, -5.2, 0.0), 62.0, 0.35, 0.95,
			Color(1.0, 0.84, 0.48, 1.0), _ember_spark_mat)


func _on_player_jumped() -> void:
	if sfx != null:
		sfx.play("jump")


func _on_player_landed() -> void:
	if sfx != null:
		sfx.play("land", randf_range(0.9, 1.1))
	if state == State.PLAYING:
		_spawn_system(player.global_position + Vector3(0.0, 0.12, 0.0), 9, 0.45, 0.7, 1.7,
			Vector3(0.0, -1.2, 0.0), 82.0, 0.25, 0.55, Color(0.8, 0.72, 0.58, 0.7), _dust_mat)


# ---------------------------------------------------------------------------
# User interface
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "UI"
	_ui.layer = 10
	add_child(_ui)

	_build_hud()
	_build_title_overlay()
	_build_end_overlay()


func _panel_style(bg: Color, radius: int, border: Color = Color.TRANSPARENT, border_width: int = 0,
		pad_x: int = 16, pad_y: int = 12, shadow: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_width)
	sb.border_color = border
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	if shadow > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.3)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0.0, 4.0)
	return sb


func _button_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 15.0
	sb.content_margin_bottom = 15.0
	return sb


func _label(text: String, size: int, color: Color, font: Font, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _spacer(height: float, width: float = 0.0) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(width, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font_body_bold)
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_stylebox_override("normal", _button_style(Color(0.94, 0.55, 0.24)))
	button.add_theme_stylebox_override("hover", _button_style(Color(1.0, 0.67, 0.35)))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.84, 0.45, 0.17)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Color(0.12, 0.085, 0.06))
	button.add_theme_color_override("font_hover_color", Color(0.12, 0.085, 0.06))
	button.add_theme_color_override("font_pressed_color", Color(0.12, 0.085, 0.06))
	return button


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "HUD"
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_hud_root)
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Top-left objective pill with five ember pips.
	var objective_pill := PanelContainer.new()
	objective_pill.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.065, 0.11, 0.8), 22, Color(1.0, 0.76, 0.43, 0.25), 1, 20, 13, 10))
	_hud_root.add_child(objective_pill)
	objective_pill.anchor_left = 0.0
	objective_pill.anchor_right = 0.0
	objective_pill.anchor_top = 0.0
	objective_pill.anchor_bottom = 0.0
	objective_pill.offset_left = 24.0
	objective_pill.offset_top = 20.0
	objective_pill.offset_right = 424.0
	objective_pill.offset_bottom = 102.0
	objective_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var objective_box := VBoxContainer.new()
	objective_box.add_theme_constant_override("separation", 7)
	objective_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_pill.add_child(objective_box)

	_objective_label = _label("FIND THE EMBERS", 13, COL_GOLD, _font_body_bold)
	objective_box.add_child(_objective_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_box.add_child(row)

	_pip_style_empty = StyleBoxFlat.new()
	_pip_style_empty.bg_color = Color(0.98, 0.93, 0.84, 0.17)
	_pip_style_empty.set_corner_radius_all(8)
	_pip_style_found = StyleBoxFlat.new()
	_pip_style_found.bg_color = Color(1.0, 0.66, 0.3)
	_pip_style_found.set_corner_radius_all(8)
	_pip_style_found.shadow_color = Color(1.0, 0.55, 0.2, 0.5)
	_pip_style_found.shadow_size = 5

	for i in REQUIRED_EMBERS:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(17.0, 17.0)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.add_theme_stylebox_override("panel", _pip_style_empty)
		row.add_child(pip)
		_pip_panels.append(pip)

	row.add_child(_spacer(0.0, 8.0))
	_count_label = _label("0 / 5 embers", 21, COL_CREAM, _font_body_bold)
	row.add_child(_count_label)

	# Top-centre dusk timer.
	_timer_panel = PanelContainer.new()
	_timer_panel.name = "TimerPanel"
	_timer_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.065, 0.11, 0.82), 22, Color(1.0, 0.76, 0.43, 0.3), 1, 24, 9, 10))
	_hud_root.add_child(_timer_panel)
	_timer_panel.anchor_left = 0.5
	_timer_panel.anchor_right = 0.5
	_timer_panel.anchor_top = 0.0
	_timer_panel.anchor_bottom = 0.0
	_timer_panel.offset_left = -84.0
	_timer_panel.offset_right = 84.0
	_timer_panel.offset_top = 18.0
	_timer_panel.offset_bottom = 100.0
	_timer_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var timer_box := VBoxContainer.new()
	timer_box.add_theme_constant_override("separation", -2)
	timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_panel.add_child(timer_box)
	var timer_caption := _label("DUSK IN", 12, COL_GOLD, _font_body_bold, HORIZONTAL_ALIGNMENT_CENTER)
	timer_box.add_child(timer_caption)
	_timer_label = _label("1:20", 36, COL_CREAM, _font_display, HORIZONTAL_ALIGNMENT_CENTER)
	_timer_label.add_theme_constant_override("line_spacing", -4)
	timer_box.add_child(_timer_label)

	# Top-right control reminder. Touch devices use the on-screen stick instead.
	_controls_panel = PanelContainer.new()
	_controls_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.065, 0.11, 0.5), 18, Color.TRANSPARENT, 0, 18, 10, 6))
	_hud_root.add_child(_controls_panel)
	_controls_panel.anchor_left = 1.0
	_controls_panel.anchor_right = 1.0
	_controls_panel.anchor_top = 0.0
	_controls_panel.anchor_bottom = 0.0
	_controls_panel.offset_left = -420.0
	_controls_panel.offset_right = -24.0
	_controls_panel.offset_top = 20.0
	_controls_panel.offset_bottom = 94.0
	_controls_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_panel.visible = not _touch_mode

	var controls_box := VBoxContainer.new()
	controls_box.add_theme_constant_override("separation", 2)
	controls_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_panel.add_child(controls_box)
	controls_box.add_child(_label("WASD / Arrows  move   ·   Space  jump", 15, Color(0.93, 0.88, 0.8, 0.86), _font_body, HORIZONTAL_ALIGNMENT_RIGHT))
	controls_box.add_child(_label("E  light hearth   ·   F  door   ·   R  restart", 15, Color(0.93, 0.88, 0.8, 0.86), _font_body, HORIZONTAL_ALIGNMENT_RIGHT))

	# Context prompt near the bottom of the screen.
	_context_panel = PanelContainer.new()
	_context_panel.name = "ContextPrompt"
	_context_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.065, 0.11, 0.9), 24, Color(1.0, 0.76, 0.43, 0.95), 2, 24, 12, 6))
	_hud_root.add_child(_context_panel)
	_context_panel.anchor_left = 0.5
	_context_panel.anchor_right = 0.5
	_context_panel.anchor_top = 1.0
	_context_panel.anchor_bottom = 1.0
	_context_panel.offset_left = -270.0
	_context_panel.offset_right = 270.0
	_context_panel.offset_top = -88.0
	_context_panel.offset_bottom = -30.0
	_context_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_label = _label("", 22, COL_CREAM, _font_body_bold, HORIZONTAL_ALIGNMENT_CENTER)
	_context_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_context_panel.add_child(_context_label)
	_context_panel.visible = false

	# Toast sits under the timer.
	_toast_label = _label("", 23, COL_CREAM, _font_body_bold, HORIZONTAL_ALIGNMENT_CENTER)
	_toast_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.9))
	_toast_label.add_theme_constant_override("outline_size", 8)
	_toast_label.modulate.a = 0.0
	_hud_root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = -430.0
	_toast_label.offset_right = 430.0
	_toast_label.offset_top = 112.0
	_toast_label.offset_bottom = 154.0
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _add_key_row(parent: VBoxContainer, keys: String, description: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var key_label := _label(keys, 16, COL_GOLD, _font_body_bold)
	key_label.custom_minimum_size = Vector2(132.0, 0.0)
	row.add_child(key_label)
	var desc_label := _label(description, 17, COL_BODY, _font_body)
	row.add_child(desc_label)


func _build_title_overlay() -> void:
	_title_overlay = Control.new()
	_title_overlay.name = "TitleOverlay"
	_title_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_title_overlay)
	_title_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tint := ColorRect.new()
	tint.color = Color(0.02, 0.03, 0.07, 0.16)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_overlay.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "TitlePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := _panel_style(Color(0.043, 0.06, 0.105, 0.92), 28, Color(1.0, 0.76, 0.43, 0.28), 1, 36, 34, 24)
	panel.add_theme_stylebox_override("panel", panel_style)
	_title_overlay.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 54.0
	panel.offset_right = 574.0
	panel.offset_top = -312.0
	panel.offset_bottom = 312.0

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)

	var eyebrow := _label("A COZY ERRAND AT DUSK", 14, COL_GOLD, _font_body_bold)
	box.add_child(eyebrow)
	box.add_child(_spacer(8.0))

	var title := _label("Hearthlight", 82, COL_CREAM, _font_display)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.35))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 2)
	box.add_child(title)
	box.add_child(_spacer(4.0))

	var subtitle := _label("The house has gone dark. Find five embers in the garden and inside the house, then wake its hearth before the last light fades.",
		19, Color(0.92, 0.87, 0.79, 0.92), _font_body)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.custom_minimum_size = Vector2(440.0, 0.0)
	subtitle.add_theme_constant_override("line_spacing", 4)
	box.add_child(subtitle)
	box.add_child(_spacer(20.0))

	var instructions := PanelContainer.new()
	instructions.add_theme_stylebox_override("panel", _panel_style(Color(0.98, 0.93, 0.84, 0.055), 16, Color.TRANSPARENT, 0, 18, 13, 0))
	box.add_child(instructions)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 5)
	instructions.add_child(rows)
	if _touch_mode:
		_add_key_row(rows, "Left stick", "Move around")
		_add_key_row(rows, "JUMP", "Jump")
		_add_key_row(rows, "LIGHT", "Light the hearth")
		_add_key_row(rows, "DOOR", "Open and close the front door")
		_add_key_row(rows, "RESTART", "Start over")
	else:
		_add_key_row(rows, "WASD / Arrows", "Move around")
		_add_key_row(rows, "Space", "Jump")
		_add_key_row(rows, "E  /  F", "Light the hearth  /  Open the door")
		_add_key_row(rows, "R", "Start over")
	box.add_child(_spacer(22.0))

	var begin_button := _make_button("Begin")
	begin_button.name = "BeginButton"
	begin_button.custom_minimum_size = Vector2(0.0, 62.0)
	begin_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	begin_button.pressed.connect(_on_begin_pressed)
	box.add_child(begin_button)
	box.add_child(_spacer(12.0))

	var footer := _label("A short, cozy game  ·  about two minutes", 14, Color(0.86, 0.82, 0.75, 0.58), _font_body, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(footer)


func _build_touch_controls() -> void:
	touch_controls = TouchControlsScript.new()
	touch_controls.name = "TouchControls"
	_hud_root.add_child(touch_controls)
	touch_controls.setup(_font_display, _font_body_bold)
	touch_controls.restart_requested.connect(_on_touch_restart)
	touch_controls.visible = false


func _on_touch_restart() -> void:
	if state == State.PLAYING:
		if sfx != null:
			sfx.play("click")
		_start_game()


func _build_end_overlay() -> void:
	_end_overlay = Control.new()
	_end_overlay.name = "EndOverlay"
	_end_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_overlay.visible = false
	_ui.add_child(_end_overlay)
	_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tint := ColorRect.new()
	tint.color = Color(0.02, 0.03, 0.07, 0.32)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_overlay.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "EndPanel"
	var panel_style := _panel_style(Color(0.043, 0.06, 0.105, 0.93), 28, Color(1.0, 0.76, 0.43, 0.3), 1, 36, 34, 24)
	panel.add_theme_stylebox_override("panel", panel_style)
	_end_overlay.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 54.0
	panel.offset_right = 574.0
	panel.offset_top = -228.0
	panel.offset_bottom = 228.0

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	_end_eyebrow = _label("THE HEARTH IS LIT", 14, COL_GOLD, _font_body_bold, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_end_eyebrow)
	box.add_child(_spacer(2.0))

	_end_title = _label("Home is aglow.", 56, COL_CREAM, _font_display, HORIZONTAL_ALIGNMENT_CENTER)
	_end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_end_title)
	box.add_child(_spacer(2.0))

	var divider := ColorRect.new()
	divider.color = Color(1.0, 0.72, 0.38, 0.9)
	divider.custom_minimum_size = Vector2(58.0, 3.0)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(divider)
	box.add_child(_spacer(8.0))

	_end_subtitle = _label("", 19, Color(0.92, 0.87, 0.79, 0.92), _font_body, HORIZONTAL_ALIGNMENT_CENTER)
	_end_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_subtitle.custom_minimum_size = Vector2(430.0, 0.0)
	_end_subtitle.add_theme_constant_override("line_spacing", 4)
	box.add_child(_end_subtitle)
	box.add_child(_spacer(6.0))

	_end_stats = _label("", 18, COL_GOLD, _font_body_bold, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_end_stats)
	box.add_child(_spacer(14.0))

	_end_button = _make_button("Play again")
	_end_button.name = "PlayAgainButton"
	_end_button.custom_minimum_size = Vector2(270.0, 60.0)
	_end_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_end_button.pressed.connect(_on_begin_pressed)
	box.add_child(_end_button)
