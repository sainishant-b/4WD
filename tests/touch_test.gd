extends SceneTree
# Headless check of the twin pads (fixed buttons since 2026-11-25: a finger
# presses the key it is on, read from the pad's own place; three touching keys
# since 2026-11-30; the car drives itself, so a pad only steers and boosts): feeds real multi-touch events
# through Godot's input pipeline into the race scene and asserts what
# InputState (and the car, and the stuck RESTART button) receive. Run:
#   godot --headless --fixed-fps 60 --path . -s tests/touch_test.gd
#
# This folder is .gdignore'd, so the test is never imported or exported.

# A pad's keys from its centre, read from touch_controls.gd once the race is up:
# the middle of BOOST, steer left and steer right, and the seam under BOOST.
var UP: Vector2
var LEFT: Vector2
var RIGHT: Vector2
var SEAM: float

# Untyped on purpose: these are autoload scripts, looked up at run time.
var _input_state
var _layout
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label, "  ", detail)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.02


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# Positions below are logical (what the game sees). Parsed events are taken as
# window pixels and scaled by the stretch transform, so convert on the way in.
func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * pos
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)


## A real mouse (device 0), not one copied from a touch.
func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = root.get_final_transform() * pos
	e.global_position = e.position
	e.pressed = pressed
	Input.parse_input_event(e)


func _mouse_move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * pos
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)


func _state() -> String:
	return "front=%.2f rear=%.2f boost=%s" % [
		_input_state.touch_front, _input_state.touch_rear, _input_state.touch_boost,
	]


func _idle() -> bool:
	return _near(_input_state.touch_front, 0) and _near(_input_state.touch_rear, 0) and not _input_state.touch_boost


func _run() -> void:
	_input_state = root.get_node("/root/InputState")
	_layout = root.get_node("/root/Layout")
	var game = root.get_node("/root/Game")
	var builder = load("res://scripts/track_builder.gd")
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(3)

	var touch_layer = current_scene.get_node("TouchControls")
	var hud = current_scene.get_node("HUD")
	UP = touch_layer.key_rect(0).get_center()
	LEFT = touch_layer.key_rect(-1).get_center()
	RIGHT = touch_layer.key_rect(1).get_center()
	SEAM = (touch_layer.key_rect(0).end.y + touch_layer.key_rect(1).position.y) * 0.5
	var view: Vector2 = _layout.view_size()
	print("view ", view, "  portrait=", _layout.portrait, "  touch=", _layout.touch)
	# Unseen, not fully clear: hud.gd draws them at UNSEEN alpha so they are ready by GO.
	var bare: bool = hud._readouts.all(func(n: CanvasItem) -> bool: return n.modulate.a < 0.05)
	_check("the countdown shows only the timer, the mini map and the lights",
		bare and hud._minimap.visible and hud._p_time.visible and hud._start_box.visible)

	print("device switching")
	_check("starts in keyboard mode on desktop", not _layout.touch and not touch_layer.visible)
	_touch(0, Vector2(100, 600), true)
	await _frames(2)
	_touch(0, Vector2(100, 600), false)
	await _frames(2)
	_check("first touch switches to touch mode and shows the pads", _layout.touch and touch_layer.visible)

	await _frames(1)
	# The pads sit still in the bottom corners; every press is aimed from there.
	var left: Vector2 = touch_layer._pads[0].center
	var right: Vector2 = touch_layer._pads[1].center
	_check("the pads rest in the bottom corners", left.x < view.x * 0.2 and right.x > view.x * 0.8
		and left.y > view.y * 0.75 and right.y > view.y * 0.75, "left=%s right=%s" % [left, right])

	print("steering")
	_touch(0, left + Vector2(0, LEFT.y), true)
	_touch(1, right + Vector2(0, RIGHT.y), true)
	await _frames(2)
	_check("thumbs on the seam between the steering keys press nothing", _idle(), _state())

	_drag(0, left + RIGHT)
	await _frames(2)
	_check("left pad's right key -> front wheels full lock, like a key", _near(_input_state.touch_front, 1.0)
		and _near(_input_state.touch_rear, 0) and not _input_state.touch_boost, _state())

	_drag(0, Vector2(left.x + RIGHT.x, left.y + SEAM + 16.0))
	await _frames(2)
	_check("near the top of a steering key presses only that key", _near(_input_state.touch_front, 1.0)
		and not _input_state.touch_boost, _state())

	_drag(0, left + Vector2(0, UP.y))
	await _frames(2)
	_check("the middle of BOOST presses only BOOST", _near(_input_state.touch_front, 0)
		and _input_state.touch_boost, _state())

	_drag(0, left + RIGHT + Vector2(0, 80))
	await _frames(2)
	_check("sliding below the pad keeps the key above pressed", _near(_input_state.touch_front, 1.0)
		and not _input_state.touch_boost, _state())

	_drag(0, Vector2(left.x + LEFT.x, left.y + SEAM))
	await _frames(2)
	_check("on the seam under BOOST -> boost with full lock left", _near(_input_state.touch_front, -1.0)
		and _input_state.touch_boost, _state())

	_drag(1, right + LEFT * 4.0)
	await _frames(2)
	_check("sliding on past a key keeps it pressed", _near(_input_state.touch_rear, -1.0), _state())
	_touch(0, left, false)
	_touch(1, right, false)
	await _frames(2)

	print("response")
	_touch(0, left + LEFT, true)
	await process_frame
	_check("a press reaches the car's input on the very next frame (no lag)",
		_near(_input_state.front_steer_input, -1.0), "front_steer_input=%.2f" % _input_state.front_steer_input)
	_touch(0, left + LEFT, false)
	await process_frame
	_check("and so does letting go", _near(_input_state.front_steer_input, 0.0),
		"front_steer_input=%.2f" % _input_state.front_steer_input)
	await _frames(2)

	print("buttons, not joysticks")
	_touch(0, left + UP, true)
	await _frames(2)
	_check("a fresh press on the BOOST key boosts at once (no drag)", _input_state.touch_boost, _state())
	_touch(0, left + UP, false)
	_touch(1, right + UP, true)
	await _frames(2)
	_check("the right pad's BOOST key boosts too", _input_state.touch_boost, _state())
	_touch(1, right + UP, false)
	_touch(0, left + RIGHT, true)
	await _frames(2)
	_check("a fresh press on the right key steers at once", _near(_input_state.touch_front, 1.0)
		and not _input_state.touch_boost, _state())
	_check("the pad did not move under the thumb", touch_layer._pads[0].center == left,
		"center=%s" % touch_layer._pads[0].center)
	_touch(0, left, false)
	await _frames(2)

	print("swap front and rear (Settings)")
	var swap_before: bool = bool(game.progress["settings"].get("swap_axles", false))
	var front_colour: Color = touch_layer._pads[0].color
	game.progress["settings"]["swap_axles"] = true   # in memory only: the save is left alone
	await _frames(2)
	_check("swapped: the left pad is REAR, the right one FRONT (front keeps its colour)",
		touch_layer._pads[0].label == "REAR" and touch_layer._pads[1].label == "FRONT"
		and touch_layer._pads[1].color == front_colour)
	_touch(0, left + RIGHT, true)
	await _frames(2)
	_check("swapped: the left pad steers the rear wheels", _near(_input_state.touch_rear, 1.0)
		and _near(_input_state.touch_front, 0), _state())
	_touch(0, left, false)
	_touch(1, right + LEFT, true)
	await _frames(2)
	_check("... and the right pad the front wheels", _near(_input_state.touch_front, -1.0)
		and _near(_input_state.touch_rear, 0), _state())
	_touch(1, right, false)
	game.progress["settings"]["swap_axles"] = swap_before
	await _frames(2)
	_check("back as it was: the left pad is FRONT again", touch_layer._pads[0].label == "FRONT")

	print("finger bookkeeping")
	_touch(0, left + LEFT, true)
	_touch(1, right + RIGHT, true)
	_touch(2, left + Vector2(30, 30), true)        # third finger on a held pad
	_drag(2, left + UP)
	await _frames(2)
	_check("extra finger on a held pad is ignored", not _input_state.touch_boost
		and _near(_input_state.touch_front, -1.0), _state())
	_touch(2, Vector2.ZERO, false)

	_touch(0, Vector2.ZERO, false)
	await _frames(2)
	_check("lifting one thumb leaves the other pad working", _near(_input_state.touch_front, 0)
		and _near(_input_state.touch_rear, 1.0), _state())
	_touch(1, Vector2.ZERO, false)
	await _frames(2)
	_check("lifting both returns everything to zero", _idle(), _state())

	_touch(3, view * 0.5, true)                    # the middle of the screen: no pad there
	_drag(3, left + UP)
	await _frames(2)
	_check("touches away from the pads are ignored", _idle(), _state())
	_touch(3, Vector2.ZERO, false)

	print("driving (the car drives itself)")
	var race = current_scene
	for i in 400:                                   # 3-2-1 countdown, then GO
		if race._state != race.State.COUNTDOWN:
			break
		await _frames(1)
	var car = get_first_node_in_group("car")
	_check("car exists and is stopped at GO", car != null and car.velocity.length() < 5.0,
		"speed=%.0f" % car.velocity.length())
	# Kept short: the road bends soon after the start line and nobody is steering.
	await _frames(24)
	_check("on GO the wall hits, speedometer and boost meter fade in",
		hud._readouts.all(func(n: CanvasItem) -> bool: return n.modulate.a > 0.99))
	var cruising: float = car.velocity.length()
	_check("with no thumb on the pads the car drives off", cruising > 40.0, "speed=%.0f" % cruising)
	_check("the boost starts ready", is_equal_approx(car.boost_meter, 1.0), "meter=%.2f" % car.boost_meter)
	_touch(0, left + UP, true)
	await _frames(12)
	var fast: float = car.velocity.length()
	_check("a press on BOOST fires a boost: the meter burns and the car speeds up",
		car.boost_meter < 0.9 and fast > cruising + 40.0,
		"meter %.2f, speed %.0f -> %.0f" % [car.boost_meter, cruising, fast])
	await _frames(60)                               # held on past the boost's end
	_check("holding BOOST fires only one: the meter is refilling, not burning",
		not car._boosting and car.boost_meter < 0.2, "meter=%.2f boosting=%s" % [car.boost_meter, car._boosting])
	_touch(0, Vector2.ZERO, false)
	await _frames(2)
	_touch(0, left + UP, true)
	await _frames(4)
	_check("a new press before it refills does nothing", not car._boosting, "meter=%.2f" % car.boost_meter)
	_touch(0, Vector2.ZERO, false)

	print("stuck -> restart")
	var line: PackedVector2Array = builder.centerline(game.get_level(game.current_level)["track"])
	var idx := int(line.size() * 0.3)
	var along: Vector2 = builder.tangent(line, idx)
	var wall_side := Vector2(-along.y, along.x)
	car.position = line[idx]
	car.rotation = wall_side.angle() + PI / 2.0   # nose square to the wall
	car.velocity = Vector2.ZERO
	car.ang_vel = 0.0
	await _frames(60)
	_check("nose-in against a wall, no RESTART yet", not hud._stuck_box.visible,
		"speed=%.0f" % car.velocity.length())
	await _frames(170)
	_check("stuck for 3 s -> RESTART comes up under the car", hud._stuck_box.visible,
		"speed=%.0f" % car.velocity.length())
	car.position = line[idx]
	car.rotation = along.angle() + PI / 2.0
	car.velocity = along * 200.0
	await _frames(6)
	_check("moving again -> it goes away", not hud._stuck_box.visible, "speed=%.0f" % car.velocity.length())

	print("pause")
	_touch(0, left + LEFT, true)
	await _frames(2)
	hud.ui_action.emit("pause")
	await _frames(3)
	_check("pausing releases the pads", _idle(), _state())
	_drag(0, left + RIGHT)
	await _frames(2)
	_check("pads stay inert while paused", _idle(), _state())
	hud.ui_action.emit("resume")
	await _frames(2)
	_touch(0, Vector2.ZERO, false)

	print("leaving mid-race")
	var grace := int(ceil(race.FOCUS_GRACE * 60.0)) + 3   # frames at --fixed-fps 60
	race.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	_check("the app going to the background pauses it at once", race._paused and hud._pause_overlay.visible)
	hud.ui_action.emit("resume")
	await _frames(2)
	race.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(grace)
	_check("switching to another app mid-race pauses it", race._paused and hud._pause_overlay.visible)
	hud.ui_action.emit("resume")
	await _frames(2)
	race.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await _frames(grace)
	_check("... and so does the game's window losing focus (a web page's blur)", race._paused)
	hud.ui_action.emit("resume")
	await _frames(2)
	race.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)   # an iPad's haptic tick, say
	await _frames(2)
	race.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	await _frames(grace)
	_check("a focus blip that comes straight back does not pause it", not race._paused)
	game.auto_pause = false
	race.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(grace)
	_check("with Game.auto_pause off it races on", not race._paused)
	game.auto_pause = true

	print("portrait")
	root.size = Vector2i(390, 760)
	await _frames(4)
	view = _layout.view_size()
	_check("a tall window switches to the portrait base", _layout.portrait
		and root.content_scale_size == Vector2i(430, 760), "scale_size=%s" % root.content_scale_size)
	_check("portrait logical size is at least 430 x 760", view.x >= 429.0 and view.y >= 759.0, "view=%s" % view)

	print("mouse in a phone-shaped window (Reddit's Mobile frame on a computer)")
	_key(KEY_X)
	await _frames(2)
	_check("a key press goes back to keyboard mode and hides the pads", not _layout.touch and not touch_layer.visible)
	_mouse(Vector2(view.x * 0.5, 200), true)
	_mouse(Vector2(view.x * 0.5, 200), false)
	await _frames(2)
	_check("a mouse click in a portrait window stays in keyboard mode", not _layout.touch and not touch_layer.visible)
	_touch(6, Vector2(view.x * 0.5, 200), true)   # a touch brings the pads up (a touchscreen laptop)
	_touch(6, Vector2(view.x * 0.5, 200), false)
	await _frames(2)
	_check("a touch shows the pads", _layout.touch and touch_layer.visible)
	await _frames(1)
	var pad_at: Vector2 = touch_layer._pads[0].center
	_check("portrait pads still sit in the bottom corners", pad_at.y > view.y * 0.75
		and touch_layer._pads[1].center.x > view.x * 0.6, "pad=%s" % pad_at)
	_mouse(pad_at + LEFT, true)
	await _frames(2)
	_check("the mouse presses a key like a thumb", _near(_input_state.touch_front, -1.0), _state())
	_mouse_move(Vector2(pad_at.x + RIGHT.x, pad_at.y + SEAM))
	await _frames(2)
	_check("... and slides to the next keys", _near(_input_state.touch_front, 1.0)
		and _input_state.touch_boost, _state())
	_mouse(pad_at, false)
	await _frames(2)
	_check("letting go of the mouse releases the pad", _idle(), _state())
	_touch(5, pad_at, true)
	await _frames(2)
	_check("a touch is not counted twice (its copied mouse event is ignored)",
		touch_layer._pads[0].finger == 5, "finger=%d" % touch_layer._pads[0].finger)
	_touch(5, pad_at, false)

	root.size = Vector2i(1280, 720)
	await _frames(4)
	_check("a wide window switches back", not _layout.portrait and root.content_scale_size == Vector2i(1280, 720))
	_key(KEY_X)
	await _frames(2)
	_mouse(Vector2(640, 600), true)
	_mouse(Vector2(640, 600), false)
	await _frames(2)
	_check("a mouse click in a wide window stays in keyboard mode", not _layout.touch)

	print("swap front and rear on the keyboard")
	var held := func(code: Key, down: bool) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	var hud_style = load("res://ui/hud_style.gd")
	game.progress["settings"]["swap_axles"] = true
	hud_style.axles_swapped = true
	held.call(KEY_A, true)
	await process_frame
	_check("swapped: A steers the rear wheels", _near(_input_state.rear_steer_input, -1.0)
		and _near(_input_state.front_steer_input, 0.0))
	held.call(KEY_A, false)
	held.call(KEY_RIGHT, true)
	await process_frame
	_check("... and Right the front", _near(_input_state.front_steer_input, 1.0)
		and _near(_input_state.rear_steer_input, 0.0))
	held.call(KEY_RIGHT, false)
	_check("the legends and How to Play show the swapped keys",
		hud_style.axle_key("A") == "<" and hud_style.axle_key(">") == "D" and hud_style.axle_key("W") == "W")
	game.progress["settings"]["swap_axles"] = swap_before
	hud_style.axles_swapped = swap_before
	held.call(KEY_D, true)
	await process_frame
	_check("unswapped: D steers the front wheels again", _near(_input_state.front_steer_input, 1.0))
	held.call(KEY_D, false)
	await process_frame

	print("menus rebuild in both layouts")
	for scene in ["MainMenu", "Instructions", "LevelSelect", "Leaderboard"]:
		change_scene_to_file("res://scenes/%s.tscn" % scene)
		await _frames(3)
		root.size = Vector2i(390, 760)
		await _frames(3)
		var portrait_children := current_scene.get_child_count()
		root.size = Vector2i(1280, 720)
		await _frames(3)
		_check("%s rebuilt for portrait and back" % scene,
			portrait_children > 0 and current_scene.get_child_count() == portrait_children,
			"children %d vs %d" % [portrait_children, current_scene.get_child_count()])

	print("RESULT: ", "ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures > 0 else 0)
