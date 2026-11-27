extends SceneTree
# Headless check of the twin pads (fixed buttons since 2026-11-25: a finger
# presses the arm it is on, read from the pad's own centre; the car drives
# itself, so a pad only steers and boosts): feeds real multi-touch events
# through Godot's input pipeline into the race scene and asserts what
# InputState (and the car, and the stuck RESTART button) receive. Run:
#   godot --headless --fixed-fps 60 --path . -s tests/touch_test.gd
#
# This folder is .gdignore'd, so the test is never imported or exported.

const ARM := 48.0             # touch_controls.gd ARM_OFFSET: centre of a pad -> an arm
const UP := Vector2(0, -ARM)
const LEFT := Vector2(-ARM, 0)
const RIGHT := Vector2(ARM, 0)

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
	var view: Vector2 = _layout.view_size()
	print("view ", view, "  portrait=", _layout.portrait, "  touch=", _layout.touch)
	_check("the moves hint shows at the start for a newcomer only",
		hud._moves_hint.visible == game.is_newcomer(), "newcomer=%s" % game.is_newcomer())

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
	_touch(0, left, true)
	_touch(1, right, true)
	await _frames(2)
	_check("thumbs on the hubs press nothing", _idle(), _state())

	_drag(0, left + RIGHT)
	await _frames(2)
	_check("left pad's right arm -> front wheels full lock, like a key", _near(_input_state.touch_front, 1.0)
		and _near(_input_state.touch_rear, 0) and not _input_state.touch_boost, _state())

	_drag(0, left + RIGHT + Vector2(0, -15))
	await _frames(2)
	_check("the top edge of a side arm presses only that arm", _near(_input_state.touch_front, 1.0)
		and not _input_state.touch_boost, _state())

	_drag(0, left + Vector2(0, ARM))
	await _frames(2)
	_check("below the hub there is no arm: nothing", _idle(), _state())

	_drag(0, left + Vector2(-30, -30))
	await _frames(2)
	_check("between BOOST and the left arm -> boost with full lock left", _near(_input_state.touch_front, -1.0)
		and _input_state.touch_boost, _state())

	_drag(1, right + LEFT * 4.0)
	await _frames(2)
	_check("sliding on past an arm keeps it pressed", _near(_input_state.touch_rear, -1.0), _state())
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
	_check("a fresh press on the BOOST arm boosts at once (no drag)", _input_state.touch_boost, _state())
	_touch(0, left + UP, false)
	_touch(1, right + UP, true)
	await _frames(2)
	_check("the right pad's BOOST arm boosts too", _input_state.touch_boost, _state())
	_touch(1, right + UP, false)
	_touch(0, left + RIGHT, true)
	await _frames(2)
	_check("a fresh press on the right arm steers at once", _near(_input_state.touch_front, 1.0)
		and not _input_state.touch_boost, _state())
	_check("the pad did not move under the thumb", touch_layer._pads[0].center == left,
		"center=%s" % touch_layer._pads[0].center)
	_touch(0, left, false)
	await _frames(2)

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
	race.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)
	_check("switching to another app mid-race pauses it", race._paused and hud._pause_overlay.visible)
	hud.ui_action.emit("resume")
	await _frames(2)
	race.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await _frames(2)
	_check("... and so does the game's window losing focus (a web page's blur)", race._paused)
	hud.ui_action.emit("resume")
	await _frames(2)
	game.auto_pause = false
	race.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)
	_check("with Game.auto_pause off it races on", not race._paused)
	game.auto_pause = true

	print("portrait")
	root.size = Vector2i(390, 760)
	await _frames(4)
	view = _layout.view_size()
	_check("a tall window switches to the portrait base", _layout.portrait
		and root.content_scale_size == Vector2i(430, 760), "scale_size=%s" % root.content_scale_size)
	_check("portrait logical size is at least 430 x 760", view.x >= 429.0 and view.y >= 759.0, "view=%s" % view)

	print("mouse in a phone-shaped window (a desktop browser's mobile view)")
	_key(KEY_X)
	await _frames(2)
	_check("a key press goes back to keyboard mode and hides the pads", not _layout.touch and not touch_layer.visible)
	_mouse(Vector2(view.x * 0.5, 200), true)
	_mouse(Vector2(view.x * 0.5, 200), false)
	await _frames(2)
	_check("a mouse click in a portrait window shows the pads", _layout.touch and touch_layer.visible)
	await _frames(1)
	var pad_at: Vector2 = touch_layer._pads[0].center
	_check("portrait pads still sit in the bottom corners", pad_at.y > view.y * 0.75
		and touch_layer._pads[1].center.x > view.x * 0.6, "pad=%s" % pad_at)
	_mouse(pad_at + LEFT, true)
	await _frames(2)
	_check("the mouse presses an arm like a thumb", _near(_input_state.touch_front, -1.0), _state())
	_mouse_move(pad_at + Vector2(30, -30))
	await _frames(2)
	_check("... and slides to the next arms", _near(_input_state.touch_front, 1.0)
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
