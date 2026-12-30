extends SceneTree

## Headless smoke test for the game flow, pickups, timer and input actions.
## Run:  godot --headless --path . -s res://tests/test_game.gd

var failures: Array[String] = []
var checks := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok   ", message)
	else:
		failures.append(message)
		print("  FAIL ", message)


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var game: Node = scene.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame

	print("-- title --")
	check(game.state == game.State.TITLE, "game starts on the title screen")
	check(game._title_overlay.visible, "title overlay is visible")
	check(not game._hud_root.visible, "HUD is hidden on the title screen")
	check(game.embers.size() == 5, "five embers are created")
	check(game.world.porch_lights.size() >= 2, "porch lights exist")
	check(game.player.controls_enabled == false, "player controls are locked on the title screen")
	var title_time: float = game.time_left
	await wait(0.35)
	check(is_equal_approx(game.time_left, title_time), "timer does not run on the title screen")

	print("-- start --")
	game.focused = true
	game._on_begin_pressed()
	await process_frame
	await process_frame
	check(game.state == game.State.PLAYING, "Begin starts the game")
	check(game._hud_root.visible and not game._title_overlay.visible, "HUD shows and title hides")
	check(game.player.controls_enabled, "player controls unlock after Begin")
	check(game.embers_found == 0, "ember count starts at zero")
	check(absf(game.time_left - game.RUN_TIME) < 0.2, "timer starts at the full run time")

	print("-- timer and movement --")
	var before: float = game.time_left
	await wait(0.4)
	check(game.time_left < before, "timer counts down while playing")
	# Keep the game focused in case the headless window reports a focus change.
	game.focused = true
	game.player.global_position = game.SPAWN_POINT
	game.player.velocity = Vector3.ZERO
	await process_frame
	var z0: float = game.player.global_position.z
	Input.action_press("move_up")
	await wait(0.45)
	Input.action_release("move_up")
	var moved: float = z0 - game.player.global_position.z
	check(moved > 0.7, "holding move_up moves the player toward the house (moved %.2f m)" % moved)
	game.player.velocity = Vector3.ZERO

	print("-- jump --")
	game.player.global_position = Vector3(0.0, 0.08, 13.0)
	await wait(0.25)
	var ground_y: float = game.player.global_position.y
	Input.action_press("jump")
	await wait(0.18)
	Input.action_release("jump")
	var air_y: float = game.player.global_position.y
	check(air_y > ground_y + 0.25, "Space makes the player jump (rose %.2f m)" % (air_y - ground_y))
	await wait(0.8)

	print("-- porch ramp --")
	# The steps have a hidden ramp collider so the character walks up smoothly.
	game.player.global_position = Vector3(0.0, 0.08, 6.9)
	game.player.velocity = Vector3.ZERO
	await process_frame
	Input.action_press("move_up")
	await wait(1.05)
	Input.action_release("move_up")
	await process_frame
	check(game.player.global_position.y > 0.28, "player climbs the porch ramp (height %.2f m)" % game.player.global_position.y)

	print("-- beacon before all embers --")
	game.player.global_position = Vector3(1.2, 0.62, 4.9)
	game.player.velocity = Vector3.ZERO
	await process_frame
	await process_frame
	game.focused = true
	check(game._near_beacon, "player is recognised beside the porch beacon")
	game._update_context(0.016)
	game._handle_interact()
	check(game.state == game.State.PLAYING, "beacon does not light with zero embers")
	check(game._context_override_timer > 0.0, "a hint explains that more embers are needed")

	print("-- collect all embers --")
	for i in game.embers.size():
		var pos: Vector3 = game.EMBER_POSITIONS[i]
		game.player.global_position = pos + Vector3(0.3, 0.1, 0.0)
		game.player.velocity = Vector3.ZERO
		await process_frame
		await process_frame
		await process_frame
		check(game.embers_found == i + 1, "ember %d is collected on contact" % (i + 1))
		check(game.embers[i].collected, "ember %d is marked collected" % (i + 1))
		check(game.embers[i].visible == false, "ember %d disappears after pickup" % (i + 1))
	check(game.world._glow_level > 0.95, "house glow rises as all embers are found")
	check(game._pip_panels[4].get_theme_stylebox("panel") == game._pip_style_found, "HUD pips show all five embers")

	print("-- win --")
	game.player.global_position = Vector3(1.2, 0.62, 4.9)
	game.player.velocity = Vector3.ZERO
	await process_frame
	await process_frame
	game._update_context(0.016)
	check(game._near_beacon, "player stands beside the beacon with all embers")
	game._handle_interact()
	await process_frame
	await wait(0.8)
	check(game.state == game.State.WON, "interacting beside the beacon wins the game")
	check(game._end_overlay.visible, "win overlay is visible")
	check(game._end_title.text == "Home is aglow.", "win headline is correct")
	check(game._end_button.text == "Play again", "win button offers a replay")
	check(game.world._glow_boost > 0.9, "house glow is boosted on the win")
	check(game.player.controls_enabled == false, "controls lock after winning")
	var frozen_time: float = game.time_left
	await wait(0.25)
	check(is_equal_approx(game.time_left, frozen_time), "timer stops after the win")

	print("-- replay and lose --")
	game._on_begin_pressed()
	await process_frame
	await process_frame
	check(game.state == game.State.PLAYING, "Play again restarts the game")
	check(game.embers_found == 0, "replay resets the ember count")
	check(not game._end_overlay.visible and game._hud_root.visible, "replay hides the end overlay and shows the HUD")
	check(game.player.global_position.distance_to(game.SPAWN_POINT) < 0.6, "replay returns the player to the spawn point")
	var all_visible := true
	for ember in game.embers:
		all_visible = all_visible and ember.visible and not ember.collected
	check(all_visible, "replay restores every ember")
	check(game.world._glow_boost == 0.0, "replay resets the house glow")
	game.focused = true
	game.player.global_position = Vector3(0.0, 0.1, 13.0)
	game.player.velocity = Vector3.ZERO
	game.time_left = 0.08
	await wait(0.35)
	check(game.state == game.State.LOST, "timer running out loses the game")
	check(game._end_overlay.visible, "loss overlay is visible")
	check(game._end_title.text == "The dusk slipped away.", "loss headline is correct")
	check(game._end_button.text == "Try again", "loss button offers another try")
	game._on_begin_pressed()
	await process_frame
	check(game.state == game.State.PLAYING, "Try again restarts the game")
	check(game.time_left > game.RUN_TIME - 1.0, "restart refills the timer")

	print("-- touch controls --")
	game.set_touch_mode(true)
	await process_frame
	await process_frame
	check(game.touch_controls.visible, "touch controls show while playing in touch mode")
	check(not game._controls_panel.visible, "keyboard reminder hides in touch mode")
	game.focused = true
	game.player.global_position = game.SPAWN_POINT
	game.player.velocity = Vector3.ZERO
	await process_frame
	var stick = game.touch_controls._stick
	var stick_center: Vector2 = stick.size * 0.5
	var stick_down := InputEventScreenTouch.new()
	stick_down.index = 3
	stick_down.pressed = true
	stick_down.position = stick_center + Vector2(0.0, -stick_center.y * 0.7)
	stick._gui_input(stick_down)
	await process_frame
	check(Input.get_action_strength("move_up") > 0.4, "touch stick presses move_up")
	var touch_z0: float = game.player.global_position.z
	await wait(0.4)
	var touch_moved: float = touch_z0 - game.player.global_position.z
	check(touch_moved > 0.6, "touch stick moves the player toward the house (moved %.2f m)" % touch_moved)
	var stick_up := InputEventScreenTouch.new()
	stick_up.index = 3
	stick_up.pressed = false
	stick._gui_input(stick_up)
	await process_frame
	check(Input.get_action_strength("move_up") < 0.01, "touch stick release stops the move action")
	game.player.velocity = Vector3.ZERO

	game.player.global_position = Vector3(0.0, 0.08, 13.0)
	await wait(0.25)
	var touch_ground_y: float = game.player.global_position.y
	var jump_button = game.touch_controls._jump
	var jump_down := InputEventScreenTouch.new()
	jump_down.index = 4
	jump_down.pressed = true
	jump_down.position = jump_button.size * 0.5
	jump_button._gui_input(jump_down)
	await wait(0.18)
	var jump_up := InputEventScreenTouch.new()
	jump_up.index = 4
	jump_up.pressed = false
	jump_up.position = jump_button.size * 0.5
	jump_button._gui_input(jump_up)
	check(game.player.global_position.y > touch_ground_y + 0.25, "touch JUMP button makes the player jump")
	await wait(0.8)

	game.player.global_position = Vector3(1.2, 0.62, 4.9)
	game.player.velocity = Vector3.ZERO
	await process_frame
	await process_frame
	game._context_override_timer = 0.0
	game._update_context(0.016)
	var light_button = game.touch_controls._light
	var light_down := InputEventScreenTouch.new()
	light_down.index = 5
	light_down.pressed = true
	light_down.position = light_button.size * 0.5
	light_button._gui_input(light_down)
	await process_frame
	await process_frame
	var light_up := InputEventScreenTouch.new()
	light_up.index = 5
	light_up.pressed = false
	light_up.position = light_button.size * 0.5
	light_button._gui_input(light_up)
	check(game._context_override_timer > 0.0, "touch LIGHT button asks the hearth for more embers")

	game.time_left = 12.0
	var restart_button = game.touch_controls._restart
	var restart_down := InputEventScreenTouch.new()
	restart_down.index = 6
	restart_down.pressed = true
	restart_down.position = restart_button.size * 0.5
	restart_button._gui_input(restart_down)
	await process_frame
	await process_frame
	var restart_up := InputEventScreenTouch.new()
	restart_up.index = 6
	restart_up.pressed = false
	restart_up.position = restart_button.size * 0.5
	restart_button._gui_input(restart_up)
	check(game.state == game.State.PLAYING and game.time_left > game.RUN_TIME - 1.0, "touch RESTART button starts a fresh run")
	check(game.touch_controls.visible, "touch controls stay visible after a touch restart")
	game.set_touch_mode(false)
	await process_frame
	check(not game.touch_controls.visible and game._controls_panel.visible, "keyboard HUD returns when touch mode is off")

	game.queue_free()
	await process_frame
	await process_frame

	print("")
	if failures.is_empty():
		print("SMOKE_TEST_OK (%d checks)" % checks)
		quit(0)
	else:
		print("SMOKE_TEST_FAILED (%d of %d checks failed)" % [failures.size(), checks])
		for failure in failures:
			print("  - ", failure)
		quit(1)
