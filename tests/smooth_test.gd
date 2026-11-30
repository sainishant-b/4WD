extends SceneTree
# Headless check that the race's motion is smooth on a screen faster than the
# physics (2026-11-30, the user: players saw frame drops). Physics runs 60
# times a second; at 144 frames a second (a 144 Hz monitor) most frames have
# no physics step, so without physics interpolation the camera, which turns
# with the car, stood still on those frames and jumped on the others. Drives
# the real race and checks the camera moves on every frame by an even amount,
# and that only the car and its camera are smoothed (the menus, the HUD and
# the car's own animated parts move in _process and must not be).
# Run (the fixed fps is the point: 144 frames to 60 physics steps a second):
#   godot --headless --fixed-fps 144 --path . -s tests/smooth_test.gd
#
# It never finishes a race, so the player's save file is not touched.
# This folder is .gdignore'd: never imported or exported.

var _failures := 0
var _ticks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label, "  ", detail)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _count_tick() -> void:
	_ticks += 1


## Notes the world point at the middle of the screen once a frame, after
## everything else has processed (so after the camera's frame update): what
## gets drawn.
class ViewWatch extends Node:
	var centre := Vector2.ZERO

	func _ready() -> void:
		process_priority = 100000

	func _process(_delta: float) -> void:
		var vp := get_viewport()
		centre = vp.canvas_transform.affine_inverse() * (vp.get_visible_rect().size * 0.5)


func _run() -> void:
	var game = root.get_node("/root/Game")
	game.auto_pause = false
	game.casual = true
	game.current_level = 0
	change_scene_to_file("res://scenes/Main.tscn")
	await _frames(3)
	var race = current_scene
	for i in 2000:
		if race._state != race.State.COUNTDOWN:
			break
		await _frames(1)
	await _frames(144)   # a second of driving: well under way, still on the opening straight

	var car = get_first_node_in_group("car")
	var cam: Camera2D = car.get_node("Camera2D")
	print("smoothing")
	_check("physics interpolation is on", physics_interpolation)
	_check("the car is smoothed", car.is_physics_interpolated())
	_check("its camera is smoothed", cam.is_physics_interpolated())
	_check("the car's look is not (it animates in _process)", not car.get_node("Look").is_physics_interpolated())
	_check("the car's effects are not", not car.get_node("Fx").is_physics_interpolated())
	_check("the HUD is not", not race.get_node("HUD").is_physics_interpolated())
	_check("the menus' tree is not", not root.is_physics_interpolated())

	# Where the drawn view is centred, frame by frame, over half a second: the
	# viewport's canvas transform as the camera leaves it at the end of each
	# frame's processing (ViewWatch). Read any earlier it can be a value from
	# mid-frame: the camera recomputes it when the car changes its zoom in a
	# physics step, and get_screen_center_position() holds the step's
	# unsmoothed value until the camera's frame update.
	var watch := ViewWatch.new()
	race.add_child(watch)
	await process_frame
	await process_frame
	var steps: Array[float] = []
	var last := watch.centre
	_ticks = 0
	physics_frame.connect(_count_tick)
	for i in 72:
		await process_frame
		var now := watch.centre   # the frame before this one, as drawn
		steps.append(now.distance_to(last))
		last = now
	physics_frame.disconnect(_count_tick)
	var ticks := _ticks
	var mean := 0.0
	for s in steps:
		mean += s
	mean /= steps.size()
	var still := steps.filter(func(s: float) -> bool: return s < mean * 0.25).size()
	var uneven := 0
	for i in range(1, steps.size() - 1):
		var around := (steps[i - 1] + steps[i + 1]) * 0.5
		if absf(steps[i] - around) > around * 0.35:
			uneven += 1
	print("camera: %d frames, %d physics steps, mean %.2f px a frame, still %d, uneven %d" % [steps.size(), ticks, mean, still, uneven])
	_check("more frames than physics steps (the case being tested)", ticks < steps.size() * 0.6, "%d steps" % ticks)
	_check("the car is moving", mean > 0.4, "%.2f px" % mean)
	_check("the camera moves on every frame", still == 0, "%d still frames" % still)
	_check("by an even amount", uneven <= 2, "%d uneven frames" % uneven)

	print("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures else 0)
