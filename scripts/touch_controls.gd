extends CanvasLayer
## On-screen twin pads for touchscreens (multi-touch, drawn in code). They sit
## still in the bottom corners and work as buttons, exactly like the keyboard
## (the user, 2026-11-25: the same controls on every device, so the leaderboard
## is fair). The car drives itself, so the thumbs only steer and boost:
##
##   LEFT pad  -> front wheels (like A / D)     RIGHT pad -> rear wheels (like <- / ->)
##   the BOOST key on top of either pad -> one boost (like W / Up)
##   (Settings' "Swap front and rear" trades them over, keys and pads alike:
##   the right pad, red and named FRONT, then steers the front wheels.)
##
## Each pad is three big keys that touch (the user, 2026-11-30: "remove the
## circle and make them so big that they touch each other, two buttons left
## right and one on top of them"): steer left and steer right side by side,
## and BOOST across the top of both. No ring, no dead hub.
##
## Fixed buttons, not joysticks (the user: the pads should "stay at a place" and
## be pressed). A touch on or near a pad (`SLOP`) holds that pad until it lifts,
## and what it presses is the key under the finger, read from the pad's own
## place, never from where it landed (`pressed_at()`); a finger off the pad
## presses the nearest key. On the seam under BOOST (`BOTH_BAND`) it presses
## BOOST and the steering key below, as a thumb across two keys would; on the
## seam between the steering keys, neither. Sliding the finger changes the keys
## pressed. Pressed keys sink and light in the pad's colour; idle steering keys
## are washed with it, and the pad's name sits on a chip of it above. The BOOST
## key is gold while a boost is ready; the moment one fires it empties, its gold
## draining as the boost burns, then fills back up while it recharges
## (`InputState.boost_charge` / `boost_active`, from the car).
##
## Everything is written into the InputState autoload, so the car treats touch
## and keyboard identically, and written the moment a finger moves (not on the
## next frame; the user found a lag between a press and the car on a phone).
## The pads are redrawn only when something on them changes, and then as one
## `VectorMesh` (keys, chips and chevrons: one draw call, ~25 before
## 2026-11-30, the user: "the frame is dropping on phone") plus the two names.
##
## Size and place: the keys (`KEY_W` x `KEY_H`, BOOST `BOOST_H` tall, `GAP`
## apart) fill a `PAD_W` x `PAD_H` block that sits `BOTTOM_MARGIN` above the
## bottom edge, where a thumb rests (the user, 2026-11-25: "a bit higher up so
## it is easier to press").
##
## Godot's own Controls follow a single pointer, which cannot steer two axles
## at once; hence the raw InputEventScreenTouch / ScreenDrag handling here.
## A real mouse works too, as one more finger (one pad at a time), once the
## pads are up (a touchscreen laptop; a mouse alone never brings them up,
## Layout.touch).
## Shown only while `Layout.touch` is true. game.gd calls `set_enabled(false)`
## while the race is paused or finished.

const KEY_W := 90.0            # each steering key's width
const KEY_H := 86.0            # each steering key's height
const BOOST_H := 62.0          # the BOOST key, as wide as both steering keys
const GAP := 4.0               # between keys: their INK rims meet
const PAD_W := KEY_W * 2.0 + GAP       # a pad's block: 184 x 152
const PAD_H := BOOST_H + GAP + KEY_H
const BOTH_BAND := 10.0        # this close to the seam under BOOST presses BOOST and a steering key
const SLOP := 36.0             # a touch this far outside a pad still takes it
const SIDE_MARGIN := 10.0      # from the screen's side to a pad
const BOTTOM_MARGIN := 64.0    # from the bottom edge: up where a thumb rests
const MOUSE_FINGER := 1000     # finger index given to a real mouse (touch indices are small)


class Pad:
	var label: String
	var color: Color
	var finger: int = -1                 # touch index holding this pad, -1 = free
	var center: Vector2 = Vector2.ZERO   # the block's centre, fixed in its bottom corner
	var press: Vector2 = Vector2.ZERO    # keys pressed: x -1 left / 1 right, y -1 = BOOST, 0 = none


var _pads: Array[Pad] = []
var _surface: Control
var _enabled: bool = true
var _mesh: ArrayMesh                                # the pads as last drawn
var _drawn: Array = []                              # what the pads showed when last drawn
var _swapped := false                               # the right pad steers the front wheels


func _ready() -> void:
	# Left pad, right pad: named and coloured by `_apply_axles()`.
	_pads = [Pad.new(), Pad.new()]
	_apply_axles()

	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.draw.connect(_draw_pads)
	add_child(_surface)

	Layout.changed.connect(_sync_visibility)
	_sync_visibility()


## Which axle each pad steers: the left pad the front wheels and the right pad
## the rear, or the other way round with Settings' "Swap front and rear"
## (2026-12-01, the user). Front = the car's red-orange, rear = hero gold
## (design tokens), whichever side it is on.
func _apply_axles() -> void:
	_swapped = Game.is_axles_swapped()
	var front := _pads[1] if _swapped else _pads[0]
	var rear := _pads[0] if _swapped else _pads[1]
	front.label = "FRONT"
	front.color = Palette.POP
	rear.label = "REAR"
	rear.color = Palette.GOLD


## Off: lets go of both pads, hides them and ignores touches until on again.
func set_enabled(on: bool) -> void:
	_enabled = on
	_surface.visible = on
	if not on:
		_release_all()


func _sync_visibility() -> void:
	visible = Layout.touch
	if not visible:
		_release_all()


func _release_all() -> void:
	for pad in _pads:
		pad.finger = -1
		pad.press = Vector2.ZERO
	_publish()


func _input(event: InputEvent) -> void:
	if not _enabled or not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	# Mouse events copied from a touch carry DEVICE_ID_EMULATION; only a real
	# mouse counts here, or every touch would press a pad twice.
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			_press(MOUSE_FINGER, event.position)
		else:
			_release(MOUSE_FINGER)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_drag(MOUSE_FINGER, event.position)


## A finger down: it takes the nearest pad within `SLOP` of its keys (if that
## pad is free) and presses whatever key it is on.
func _press(finger: int, pos: Vector2) -> void:
	_place_pads()
	var pad: Pad = null
	var nearest := SLOP
	for p in _pads:
		var dist := outside(pos - p.center)
		if dist <= nearest:
			nearest = dist
			pad = p
	if pad == null or pad.finger != -1:
		return
	pad.finger = finger
	pad.press = pressed_at(pos - pad.center)
	_publish()   # at once: the car reads it on the next physics step


func _drag(finger: int, pos: Vector2) -> void:
	for pad in _pads:
		if pad.finger == finger:
			pad.press = pressed_at(pos - pad.center)
	_publish()


func _release(finger: int) -> void:
	for pad in _pads:
		if pad.finger == finger:
			pad.finger = -1
			pad.press = Vector2.ZERO
	_publish()


## A key of a pad as a rect from the pad's centre: `which` -1 = steer left,
## 1 = steer right, 0 = BOOST (across the top of both).
static func key_rect(which: int) -> Rect2:
	var top := -PAD_H * 0.5
	if which == 0:
		return Rect2(-PAD_W * 0.5, top, PAD_W, BOOST_H)
	var x := -PAD_W * 0.5 if which < 0 else GAP * 0.5
	return Rect2(x, top + BOOST_H + GAP, KEY_W, KEY_H)


## How far `offset` (from a pad's centre) is outside the pad's keys; 0 on them.
static func outside(offset: Vector2) -> float:
	return Vector2(maxf(absf(offset.x) - PAD_W * 0.5, 0.0), maxf(absf(offset.y) - PAD_H * 0.5, 0.0)).length()


## The keys a finger at `offset` from a pad's centre presses: x -1 / 1 = left /
## right, y -1 = BOOST, 0 = neither. Off the pad it counts as the nearest edge;
## on the seam under BOOST it presses both BOOST and the key below.
static func pressed_at(offset: Vector2) -> Vector2:
	var p := Vector2(clampf(offset.x, -PAD_W * 0.5, PAD_W * 0.5), clampf(offset.y, -PAD_H * 0.5, PAD_H * 0.5))
	var seam := -PAD_H * 0.5 + BOOST_H + GAP * 0.5
	var x := 0.0
	if p.y > seam - BOTH_BAND and absf(p.x) > GAP * 0.5:
		x = signf(p.x)
	var y := -1.0 if p.y < seam + BOTH_BAND else 0.0
	return Vector2(x, y)


## The pads rest in the bottom corners, lifted off the edge (recomputed so
## they follow a resize).
func _place_pads() -> void:
	var view := Layout.view_size()
	var x := SIDE_MARGIN + PAD_W * 0.5
	var y := view.y - BOTTOM_MARGIN - PAD_H * 0.5
	_pads[0].center = Vector2(x, y)
	_pads[1].center = Vector2(view.x - x, y)


func _process(_delta: float) -> void:
	if not visible:
		return
	_place_pads()
	if Game.is_axles_swapped() != _swapped:
		_apply_axles()
	_publish()
	# Redraw only when what the pads show has changed (a phone has little to spare).
	var shown := [
		_pads[0].press, _pads[1].press, _pads[0].finger != -1, _pads[1].finger != -1,
		_pads[0].center, _pads[1].center, snappedf(InputState.boost_charge, 0.02), InputState.boost_active,
		_swapped,
	]
	if shown != _drawn:
		_drawn = shown
		_surface.queue_redraw()


## Translates the keys pressed on the two pads into the car's inputs.
func _publish() -> void:
	InputState.touch_front = (_pads[1] if _swapped else _pads[0]).press.x
	InputState.touch_rear = (_pads[0] if _swapped else _pads[1]).press.x
	InputState.touch_boost = _pads[0].press.y < 0.0 or _pads[1].press.y < 0.0


func _draw_pads() -> void:
	var font := _surface.get_theme_default_font()
	var charge := InputState.boost_charge
	var burning := InputState.boost_active
	var vm := VectorMesh.new()
	var names := []   # [chip rect, pad] for the text, drawn over the mesh
	for pad in _pads:
		var held := pad.finger != -1
		var c := pad.center

		# The three keys: steer left / right side by side, lit in the pad's
		# colour while pressed, and BOOST across the top of both.
		_steer_key(vm, c + key_rect(-1).position, Vector2.LEFT, pad.press.x < 0.0, pad.color, held)
		_steer_key(vm, c + key_rect(1).position, Vector2.RIGHT, pad.press.x > 0.0, pad.color, held)
		_boost_key(vm, c + key_rect(0).position, pad.press.y < 0.0, held, charge, burning)

		# The pad's name on a chip of its colour just above it (as HudStyle.chip()).
		var text_w := font.get_string_size(pad.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var chip := Rect2(c.x - text_w * 0.5 - 12.0, c.y - PAD_H * 0.5 - 30.0, text_w + 24.0, 22.0)
		vm.raised(Rect2(chip.position, chip.size + Vector2(0, 2.0)), 12.0, pad.color, Palette.INK, 2.0, 4.0)
		names.append([chip, pad])
	_mesh = vm.build()
	_surface.draw_mesh(_mesh, null)
	for n in names:
		var chip: Rect2 = n[0]
		var pad: Pad = n[1]
		_surface.draw_string(
			font, Vector2(chip.position.x, chip.position.y + 16.0), pad.label,
			HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, 14, HudStyle.text_on(pad.color)
		)


## A key's rect from its top-left `at` and `size`, sunk onto its lip while `lit`.
func _key_at(at: Vector2, size: Vector2, lit: bool) -> Rect2:
	var sink := 3.0 if lit else 0.0
	return Rect2(at + Vector2(0, sink), size - Vector2(0, sink))


## The INK-rimmed key face: `face` when up; `lit` sinks it onto its lip.
func _key(vm: VectorMesh, rect: Rect2, face: Color, lit: bool) -> void:
	vm.raised(rect, 12.0, face, Palette.INK, 2.0, 2.0 if lit else 5.0)


## A chevron in the middle of `rect`, pointing `dir`.
func _chevron(vm: VectorMesh, rect: Rect2, dir: Vector2, ink: Color, nudge := 0.0) -> void:
	var tip := rect.get_center() + dir * (7.0 + nudge) + Vector2(0, -2.0)
	var across := Vector2(-dir.y, dir.x)
	vm.stroke(PackedVector2Array([
		tip - dir * 13.0 + across * 14.0, tip, tip - dir * 13.0 - across * 14.0,
	]), ink, 5.0)


## A steering key with its top-left at `at`: washed with the pad's `color`,
## with a chevron pointing `dir`; pressed (`lit`), it sinks onto its lip and
## takes `color`. Fainter while no thumb is on the pad.
func _steer_key(vm: VectorMesh, at: Vector2, dir: Vector2, lit: bool, color: Color, held: bool) -> void:
	var idle := Palette.SURFACE.lerp(color, 0.3)
	var face := color if lit else Color(idle, 0.92 if held else 0.75)
	var rect := _key_at(at, Vector2(KEY_W, KEY_H), lit)
	_key(vm, rect, face, lit)
	var ink := HudStyle.text_on(color) if lit else Color(Palette.INK, 0.9 if held else 0.65)
	_chevron(vm, rect, dir, ink)


## The BOOST key with its top-left at `at`: gold with a double chevron while a
## boost is ready (bright and sunk while pressed). The moment one fires the key
## empties: a faded key whose bright gold drains to the bottom as the boost
## burns (2026-11-30, the user: it stayed gold until the boost was spent, so a
## press looked ignored), then fills back with paler gold as `charge` (0..1)
## comes back.
func _boost_key(vm: VectorMesh, at: Vector2, lit: bool, held: bool, charge: float, burning: bool) -> void:
	var ready := charge >= 1.0 and not burning
	var face := (Palette.GOLD_BRIGHT if lit else Palette.GOLD) if ready else Color(Palette.SURFACE, 0.55)
	var sunk := lit and (ready or burning)
	var rect := _key_at(at, Vector2(PAD_W, BOOST_H), sunk)
	_key(vm, rect, face, sunk)
	if not ready and charge > 0.0:
		var inner := Rect2(rect.position + Vector2(2.0, 2.0), rect.size - Vector2(4.0, 7.0))   # the face
		var h := inner.size.y * charge
		var fill := Rect2(inner.position.x, inner.end.y - h, inner.size.x, h)
		var gold := Color(Palette.GOLD_BRIGHT, 0.9) if burning else Color(Palette.GOLD, 0.45 if held else 0.35)
		vm.round_rect(fill, minf(10.0, h * 0.5), gold, 0.0)
	var ink := Palette.INK if ready or burning else Color(Palette.INK, 0.5)
	_chevron(vm, rect, Vector2.UP, ink, 5.0)
	_chevron(vm, rect, Vector2.UP, ink, -6.0)
