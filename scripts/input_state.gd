extends Node
## Autoload singleton that merges keyboard input (desktop) and touch input
## (the on-screen thumb pads) into the inputs the car reads. Both give exactly the
## same controls, so the leaderboard is fair whatever the device (the user,
## 2026-11-25). The car drives itself (auto-gas): there is no throttle, brake,
## drift or reverse to press.
##
##   front_steer_input : front wheels -1..1   (A / D, or the left pad's steering keys)
##   rear_steer_input  : rear  wheels -1..1   (Left / Right, or the right pad's steering keys)
##   (Settings' "Swap front and rear", `Game.is_axles_swapped()`, trades the
##   keys over: A / D steer the rear, Left / Right the front; the pads swap too.)
##   boost             : W or Up, or the BOOST key on top of either pad; held or
##                       not, one press fires ONE boost when the meter is full
##
## Keyboard takes priority while a key is held; otherwise the latest touch
## value (set by TouchControls) is used. Merged every frame and again before
## each physics step (this autoload runs ahead of the car), so a press reaches
## the car on the very next step.

var front_steer_input: float = 0.0
var rear_steer_input: float = 0.0
var boost: bool = false
## Written by the car each frame: the boost meter (1 = a boost is ready to
## fire) and whether one is burning. The pads light their BOOST keys from them.
var boost_charge: float = 1.0
var boost_active: bool = false

# Written by TouchControls; read here each frame.
var touch_front: float = 0.0
var touch_rear: float = 0.0
var touch_boost: bool = false


func _process(_delta: float) -> void:
	_merge()


func _physics_process(_delta: float) -> void:
	_merge()


func _merge() -> void:
	var ad := 0.0
	if Input.is_physical_key_pressed(KEY_A):
		ad -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		ad += 1.0

	var arrows := 0.0
	if Input.is_physical_key_pressed(KEY_LEFT):
		arrows -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		arrows += 1.0

	var swapped: bool = Game.is_axles_swapped()
	var kf := arrows if swapped else ad
	var kr := ad if swapped else arrows

	front_steer_input = kf if kf != 0.0 else touch_front
	rear_steer_input = kr if kr != 0.0 else touch_rear
	# The boost key on each side mirrors the BOOST key on each pad.
	boost = Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) or touch_boost
