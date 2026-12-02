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
##
## Only a real key counts (`is_real_key`; 2026-12-02, the user: "the car is
## turning using my volume buttons", "make sure only the assigned key perform
## actions on all platforms"). A volume or media key can arrive carrying a
## steering key's place on the keyboard: a web build names an unknown key's
## place after the first letter of its name ("AudioVolumeUp" = A), and on
## Windows a laptop's own volume and media keys can come with a letter's scan
## code. Such an event's own key is the media key, so it is told apart by that,
## and the key it pretends to be stays up (`_fake`). The page also keeps those
## keys from the engine (reddit/src/client/key-filter.ts); every other key the
## game reads (pause, H, the buttons' keys in UiFeel) checks `is_real_key` too.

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

# Keyboard places a media key is holding down (physical keycode -> true): see the header.
var _fake := {}


## False for a key event that is not the key it claims to be: its own key (the
## layout's) is a volume, media, browser or launch key. Such keys do nothing in
## the game, whatever place on the keyboard they arrive with.
static func is_real_key(event: InputEventKey) -> bool:
	return not (event.keycode >= KEY_BACK and event.keycode <= KEY_LAUNCHF)


func _ready() -> void:
	# The window's own signal sees every event before any node can handle it.
	get_tree().root.window_input.connect(_on_window_input)


func _on_window_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null:
		return
	if not is_real_key(key):
		_fake[key.physical_keycode] = key.pressed
	elif key.pressed:
		_fake.erase(key.physical_keycode)   # a real press of that key always counts


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fake.clear()   # Godot lets go of every key then, and a release may never come


func _process(_delta: float) -> void:
	_merge()


func _physics_process(_delta: float) -> void:
	_merge()


## A real key is held at `physical` (layout-free: A / D sit where they are on any keyboard).
func _down(physical: Key) -> bool:
	return Input.is_physical_key_pressed(physical) and not _fake.get(physical, false)


func _merge() -> void:
	var ad := 0.0
	if _down(KEY_A):
		ad -= 1.0
	if _down(KEY_D):
		ad += 1.0

	var arrows := 0.0
	if _down(KEY_LEFT):
		arrows -= 1.0
	if _down(KEY_RIGHT):
		arrows += 1.0

	var swapped: bool = Game.is_axles_swapped()
	var kf := arrows if swapped else ad
	var kr := ad if swapped else arrows

	front_steer_input = kf if kf != 0.0 else touch_front
	rear_steer_input = kr if kr != 0.0 else touch_rear
	# The boost key on each side mirrors the BOOST key on each pad.
	boost = _down(KEY_W) or _down(KEY_UP) or touch_boost
