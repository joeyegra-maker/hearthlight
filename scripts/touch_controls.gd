extends Control

## On-screen controls for phones and tablets.
## The virtual stick on the left feeds the four move actions. The buttons on
## the right press the jump and interact actions. Restart sends a signal back
## to the game because it is not a held action.

signal restart_requested

const COL_GOLD := Color(1.0, 0.76, 0.43)
const COL_CREAM := Color(0.98, 0.93, 0.84)
const COL_NAVY := Color(0.043, 0.06, 0.105, 0.62)
const COL_NAVY_DEEP := Color(0.02, 0.03, 0.06, 0.35)

var _font_display: Font
var _font_bold: Font
var _active := false
var _move_vector := Vector2.ZERO
var _stick: TouchStick
var _jump: TouchButton
var _light: TouchButton
var _door: TouchButton
var _restart: TouchButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func setup(display_font: Font, bold_font: Font) -> void:
	_font_display = display_font
	_font_bold = bold_font
	_build()


func _build() -> void:
	_stick = TouchStick.new()
	_stick.name = "MoveStick"
	_stick.font_bold = _font_bold
	_stick.anchor_left = 0.0
	_stick.anchor_right = 0.0
	_stick.anchor_top = 1.0
	_stick.anchor_bottom = 1.0
	_stick.offset_left = 28.0
	_stick.offset_right = 260.0
	_stick.offset_top = -252.0
	_stick.offset_bottom = -20.0
	_stick.vector_changed.connect(_on_stick_changed)
	add_child(_stick)

	_jump = TouchButton.new()
	_jump.name = "JumpButton"
	_jump.label = "JUMP"
	_jump.action = &"jump"
	_jump.font = _font_display
	_jump.font_size = 22
	_jump.round_shape = true
	_jump.fill = Color(0.94, 0.55, 0.24, 0.9)
	_jump.fill_down = Color(0.78, 0.4, 0.14, 0.96)
	_jump.border = Color(1.0, 0.86, 0.62, 0.95)
	_jump.text_color = Color(0.12, 0.085, 0.06)
	_jump.anchor_left = 1.0
	_jump.anchor_right = 1.0
	_jump.anchor_top = 1.0
	_jump.anchor_bottom = 1.0
	_jump.offset_left = -174.0
	_jump.offset_right = -38.0
	_jump.offset_top = -178.0
	_jump.offset_bottom = -42.0
	_jump.pressed_down.connect(_on_jump_down)
	_jump.pressed_up.connect(_on_jump_up)
	add_child(_jump)

	_light = TouchButton.new()
	_light.name = "LightButton"
	_light.label = "LIGHT"
	_light.action = &"interact"
	_light.font = _font_bold
	_light.font_size = 19
	_light.round_shape = true
	_light.fill = Color(0.08, 0.105, 0.175, 0.86)
	_light.fill_down = Color(0.16, 0.2, 0.3, 0.94)
	_light.border = Color(1.0, 0.76, 0.43, 0.9)
	_light.text_color = COL_CREAM
	_light.anchor_left = 1.0
	_light.anchor_right = 1.0
	_light.anchor_top = 1.0
	_light.anchor_bottom = 1.0
	_light.offset_left = -338.0
	_light.offset_right = -204.0
	_light.offset_top = -146.0
	_light.offset_bottom = -12.0
	_light.pressed_down.connect(_on_light_down)
	_light.pressed_up.connect(_on_light_up)
	add_child(_light)

	_door = TouchButton.new()
	_door.name = "DoorButton"
	_door.label = "DOOR"
	_door.action = &"door"
	_door.font = _font_bold
	_door.font_size = 18
	_door.round_shape = true
	_door.fill = Color(0.08, 0.105, 0.175, 0.86)
	_door.fill_down = Color(0.16, 0.2, 0.3, 0.94)
	_door.border = Color(0.42, 0.78, 0.78, 0.92)
	_door.text_color = COL_CREAM
	_door.anchor_left = 1.0
	_door.anchor_right = 1.0
	_door.anchor_top = 1.0
	_door.anchor_bottom = 1.0
	_door.offset_left = -338.0
	_door.offset_right = -204.0
	_door.offset_top = -288.0
	_door.offset_bottom = -154.0
	_door.pressed_down.connect(_on_door_down)
	_door.pressed_up.connect(_on_door_up)
	add_child(_door)

	_restart = TouchButton.new()
	_restart.name = "RestartButton"
	_restart.label = "RESTART"
	_restart.font = _font_bold
	_restart.font_size = 15
	_restart.round_shape = false
	_restart.fill = Color(0.05, 0.065, 0.11, 0.72)
	_restart.fill_down = Color(0.16, 0.2, 0.3, 0.92)
	_restart.border = Color(1.0, 0.76, 0.43, 0.4)
	_restart.text_color = COL_CREAM
	_restart.anchor_left = 1.0
	_restart.anchor_right = 1.0
	_restart.anchor_top = 0.0
	_restart.anchor_bottom = 0.0
	_restart.offset_left = -152.0
	_restart.offset_right = -24.0
	_restart.offset_top = 22.0
	_restart.offset_bottom = 74.0
	_restart.pressed_down.connect(_on_restart_down)
	add_child(_restart)


func set_active(value: bool) -> void:
	_active = value
	visible = value
	if not value:
		if _stick != null:
			_stick.reset_stick()
		if _jump != null:
			_jump.cancel()
		if _light != null:
			_light.cancel()
		if _door != null:
			_door.cancel()
		if _restart != null:
			_restart.cancel()
		_release_move_actions()
		Input.action_release(&"jump")
		Input.action_release(&"interact")
		Input.action_release(&"door")


func get_move_vector() -> Vector2:
	return _move_vector


func _on_stick_changed(vector: Vector2) -> void:
	_move_vector = vector
	if not _active:
		_release_move_actions()
		return
	_set_strength(&"move_left", clampf(-vector.x, 0.0, 1.0))
	_set_strength(&"move_right", clampf(vector.x, 0.0, 1.0))
	_set_strength(&"move_up", clampf(-vector.y, 0.0, 1.0))
	_set_strength(&"move_down", clampf(vector.y, 0.0, 1.0))


func _set_strength(action: StringName, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _release_move_actions() -> void:
	for action in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		Input.action_release(action)


func _on_jump_down() -> void:
	if _active:
		Input.action_press(&"jump")


func _on_jump_up() -> void:
	Input.action_release(&"jump")


func _on_light_down() -> void:
	if _active:
		Input.action_press(&"interact")


func _on_light_up() -> void:
	Input.action_release(&"interact")


func _on_door_down() -> void:
	if _active:
		Input.action_press(&"door")


func _on_door_up() -> void:
	Input.action_release(&"door")


func _on_restart_down() -> void:
	if _active:
		restart_requested.emit()


# ---------------------------------------------------------------------------
# Virtual stick
# ---------------------------------------------------------------------------
class TouchStick extends Control:
	signal vector_changed(value: Vector2)

	var font_bold: Font
	var _touch_index := -1
	var _value := Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var touch := event as InputEventScreenTouch
			if touch.pressed:
				if _touch_index == -1:
					_touch_index = touch.index
					_set_from_local(touch.position)
					accept_event()
			elif touch.index == _touch_index:
				reset_stick()
				accept_event()
		elif event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if drag.index == _touch_index:
				_set_from_local(drag.position)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
			reset_stick()

	func reset_stick() -> void:
		var had_touch := _touch_index != -1
		_touch_index = -1
		if had_touch or _value != Vector2.ZERO:
			_value = Vector2.ZERO
			vector_changed.emit(_value)
			queue_redraw()

	func _set_from_local(local_pos: Vector2) -> void:
		var center := size * 0.5
		var travel := minf(size.x, size.y) * 0.5 - 24.0
		var offset := local_pos - center
		if offset.length() > travel:
			offset = offset.normalized() * travel
		var value := offset / travel
		if value.length() < 0.16:
			value = Vector2.ZERO
		_value = value
		vector_changed.emit(_value)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var base_radius := minf(size.x, size.y) * 0.5 - 6.0
		var travel := minf(size.x, size.y) * 0.5 - 24.0
		draw_circle(center + Vector2(0.0, 3.0), base_radius, Color(0.0, 0.0, 0.0, 0.22))
		draw_circle(center, base_radius, Color(0.043, 0.06, 0.105, 0.5))
		draw_arc(center, base_radius, 0.0, TAU, 64, Color(1.0, 0.76, 0.43, 0.4), 2.5, true)
		draw_arc(center, base_radius * 0.62, 0.0, TAU, 48, Color(0.98, 0.93, 0.84, 0.16), 1.5, true)
		# Small direction marks show that the base is a stick.
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var tip: Vector2 = center + dir * (base_radius - 20.0)
			draw_circle(tip, 3.0, Color(0.98, 0.93, 0.84, 0.42))
		var knob := center + _value * travel
		var knob_radius := base_radius * 0.44
		draw_circle(knob + Vector2(0.0, 3.0), knob_radius, Color(0.0, 0.0, 0.0, 0.25))
		draw_circle(knob, knob_radius, Color(0.98, 0.93, 0.84, 0.86 if _value != Vector2.ZERO else 0.62))
		draw_arc(knob, knob_radius, 0.0, TAU, 40, Color(1.0, 0.76, 0.43, 0.95), 2.5, true)
		if font_bold != null:
			var text := "MOVE"
			var text_size := font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			var text_pos := Vector2(center.x - text_size.x * 0.5, center.y + base_radius - 18.0)
			draw_string(font_bold, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.93, 0.84, 0.6))


# ---------------------------------------------------------------------------
# Round and rounded-rectangle touch buttons
# ---------------------------------------------------------------------------
class TouchButton extends Control:
	signal pressed_down
	signal pressed_up

	var label := ""
	var action: StringName = &""
	var font: Font
	var font_size := 19
	var round_shape := true
	var fill := Color(0.94, 0.55, 0.24, 0.9)
	var fill_down := Color(0.78, 0.4, 0.14, 0.96)
	var border := Color(1.0, 0.86, 0.62, 0.95)
	var text_color := Color(0.12, 0.085, 0.06)
	var _touch_index := -1
	var _down := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var touch := event as InputEventScreenTouch
			if touch.pressed:
				if _touch_index == -1:
					_touch_index = touch.index
					_set_down(true)
					accept_event()
			elif touch.index == _touch_index:
				_set_down(false)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
			cancel()

	func _set_down(value: bool) -> void:
		if _down == value:
			return
		_down = value
		if _down:
			pressed_down.emit()
		else:
			_touch_index = -1
			pressed_up.emit()
		queue_redraw()

	func cancel() -> void:
		if _touch_index != -1 or _down:
			var was_down := _down
			_touch_index = -1
			_down = false
			if was_down:
				pressed_up.emit()
			queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var box_rect := Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0))
		if round_shape:
			var radius := minf(size.x, size.y) * 0.5 - 5.0
			draw_circle(center + Vector2(0.0, 4.0), radius, Color(0.0, 0.0, 0.0, 0.25))
			draw_circle(center, radius, fill_down if _down else fill)
			draw_arc(center, radius - 1.5, 0.0, TAU, 48, border, 2.5, true)
			if _down:
				draw_circle(center, radius - 5.0, Color(0.0, 0.0, 0.0, 0.1))
		else:
			var sb := StyleBoxFlat.new()
			sb.bg_color = fill_down if _down else fill
			sb.set_corner_radius_all(16)
			sb.set_border_width_all(1)
			sb.border_color = border
			draw_style_box(sb, box_rect)
		if font != null:
			var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var ascent := font.get_ascent(font_size)
			var descent := font.get_descent(font_size)
			var text_pos := Vector2(
				(center.x - text_size.x * 0.5),
				(center.y + (ascent - descent) * 0.5)
			)
			draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
