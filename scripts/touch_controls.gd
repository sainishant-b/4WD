extends CanvasLayer
## On-screen twin pads for touchscreens (multi-touch, drawn in code). They sit
## still in the bottom corners and work as buttons, exactly like the keyboard
## (the user, 2026-11-25: the same controls on every device, so the leaderboard
## is fair). The car drives itself, so the thumbs only steer and boost:
##
##   LEFT pad  -> front wheels (like A / D)     RIGHT pad -> rear wheels (like <- / ->)
##   the BOOST arm on top of either pad -> one boost (like W / Up)
##
## Fixed buttons, not joysticks (the user: the pads should "stay at a place" and
## be pressed). A touch near a pad holds that pad until it lifts, and what it
## presses is where the finger is from the pad's own centre, never from where it
## landed: on an arm = that arm (full lock, like a key), between the BOOST arm
## and a side arm = both, on the hub or below it = nothing. Sliding the finger
## round the pad changes the arms pressed. Pressed arms sink and light in the
## pad's colour; the BOOST arm is gold while a boost is ready, bright while one
## burns and fills back up while it recharges (`InputState.boost_charge` /
## `boost_active`, from the car).
##
## Everything is written into the InputState autoload, so the car treats touch
## and keyboard identically, and written the moment a finger moves (not on the
## next frame; the user found a lag between a press and the car on a phone).
## The pads are redrawn only when something on them changes.
##
## Size and place (the user, 2026-11-25: "make the buttons bigger", "a bit
## higher up so it is easier to press"): `PAD_RADIUS` / `ARM`, and they sit
## `BOTTOM_MARGIN` above the bottom edge, where a thumb rests.
##
## Godot's own Controls follow a single pointer, which cannot steer two axles
## at once; hence the raw InputEventScreenTouch / ScreenDrag handling here.
## A real mouse works too, as one more finger (one pad at a time), so the pads
## can be tried in a desktop browser's mobile view.
## Shown only while `Layout.touch` is true. game.gd calls `set_enabled(false)`
## while the race is paused or finished.

const PAD_RADIUS := 86.0       # drawn base ring
const ARM := 46.0              # each arm, square
const ARM_OFFSET := 48.0       # from the pad's centre to each arm's centre
const HUB := 14.0              # a finger this close to the centre presses nothing
const REACH := 150.0           # a touch this close to a pad's centre takes that pad
const SPAN_COS := 0.4226       # cos 65 deg: an arm counts within 65 deg of it
const SIDE_MARGIN := 14.0      # from the screen's side to the pad's ring
const BOTTOM_MARGIN := 64.0    # from the bottom edge: up where a thumb rests
const MOUSE_FINGER := 1000     # finger index given to a real mouse (touch indices are small)


class Pad:
	var label: String
	var color: Color
	var finger: int = -1                 # touch index holding this pad, -1 = free
	var center: Vector2 = Vector2.ZERO   # fixed, in its bottom corner
	var press: Vector2 = Vector2.ZERO    # arms pressed: x -1 left / 1 right, y -1 = BOOST, 0 = none


var _pads: Array[Pad] = []
var _surface: Control
var _enabled: bool = true
var _chip_box := HudStyle.chip(Palette.SURFACE)   # behind the FRONT / REAR names
var _arm_boxes: Dictionary = {}                     # "face|lit|held" -> StyleBoxFlat
var _drawn: Array = []                              # what the pads showed when last drawn


func _ready() -> void:
	# Front axle = the car's red-orange, rear axle = hero gold (design tokens).
	_pads = [_make_pad("FRONT", Palette.POP), _make_pad("REAR", Palette.GOLD)]

	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.draw.connect(_draw_pads)
	add_child(_surface)

	Layout.changed.connect(_sync_visibility)
	_sync_visibility()


func _make_pad(label: String, color: Color) -> Pad:
	var pad := Pad.new()
	pad.label = label
	pad.color = color
	return pad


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


## A finger down: it takes the nearest pad within `REACH` (if that pad is free)
## and presses whatever arm it is on.
func _press(finger: int, pos: Vector2) -> void:
	_place_pads()
	var pad: Pad = null
	var nearest := REACH
	for p in _pads:
		var dist := pos.distance_to(p.center)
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


## The arms a finger at `offset` from a pad's centre presses: x -1 / 1 = left /
## right, y -1 = BOOST (up), 0 = neither. Between two arms presses both.
static func pressed_at(offset: Vector2) -> Vector2:
	if offset.length() < HUB:
		return Vector2.ZERO
	var dir := offset.normalized()
	var x := 0.0
	if absf(dir.x) >= SPAN_COS:
		x = signf(dir.x)
	var y := -1.0 if -dir.y >= SPAN_COS else 0.0
	return Vector2(x, y)


## The pads rest in the bottom corners, lifted off the edge (recomputed so
## they follow a resize).
func _place_pads() -> void:
	var view := Layout.view_size()
	var x := SIDE_MARGIN + PAD_RADIUS
	var y := view.y - BOTTOM_MARGIN - PAD_RADIUS
	_pads[0].center = Vector2(x, y)
	_pads[1].center = Vector2(view.x - x, y)


func _process(_delta: float) -> void:
	if not visible:
		return
	_place_pads()
	_publish()
	# Redraw only when what the pads show has changed (a phone has little to spare).
	var shown := [
		_pads[0].press, _pads[1].press, _pads[0].finger != -1, _pads[1].finger != -1,
		_pads[0].center, _pads[1].center, snappedf(InputState.boost_charge, 0.02), InputState.boost_active,
	]
	if shown != _drawn:
		_drawn = shown
		_surface.queue_redraw()


## Translates the arms pressed on the two pads into the car's inputs.
func _publish() -> void:
	InputState.touch_front = _pads[0].press.x
	InputState.touch_rear = _pads[1].press.x
	InputState.touch_boost = _pads[0].press.y < 0.0 or _pads[1].press.y < 0.0


func _draw_pads() -> void:
	var font := _surface.get_theme_default_font()
	var charge := InputState.boost_charge
	var burning := InputState.boost_active
	for pad in _pads:
		var held := pad.finger != -1
		var c := pad.center

		# Base: a soft shadow, an INK lip, a deep-blue well lit faintly in the
		# pad's colour, and a thick ring in that colour inside an INK rim. The ring
		# brightens (with a halo) while a thumb is on it.
		HudStyle.draw_glow(_surface, c + Vector2(0, 8.0), PAD_RADIUS * 1.35, Color(Palette.BLACK, 0.5))
		_surface.draw_circle(c + Vector2(0, HudStyle.LIP), PAD_RADIUS + 4.0, Palette.INK, true, -1.0, true)
		_surface.draw_circle(c, PAD_RADIUS + 4.0, Palette.INK, true, -1.0, true)
		_surface.draw_circle(c, PAD_RADIUS, Color(Palette.BG_RAISED, 0.92), true, -1.0, true)
		HudStyle.draw_glow(_surface, c, PAD_RADIUS, Color(pad.color, 0.22 if held else 0.1))
		if held:
			_surface.draw_arc(c, PAD_RADIUS - 6.0, 0.0, TAU, 64, Color(pad.color, 0.25), 8.0, true)
		_surface.draw_arc(c, PAD_RADIUS - 2.5, 0.0, TAU, 64, Color(pad.color, 1.0 if held else 0.8), 5.0, true)
		_surface.draw_circle(c, 11.0, Color(Palette.TEXT_LIGHT, 0.08), true, -1.0, true)   # the hub

		# The steering arms, lit in the pad's colour while pressed, and the BOOST
		# arm on top.
		_draw_arm(c + Vector2(-ARM_OFFSET, 0), Vector2.LEFT, pad.press.x < 0.0, pad.color, held)
		_draw_arm(c + Vector2(ARM_OFFSET, 0), Vector2.RIGHT, pad.press.x > 0.0, pad.color, held)
		_draw_boost_arm(c + Vector2(0, -ARM_OFFSET), pad.press.y < 0.0, held, charge, burning)

		# The pad's name on a cream chip just above it.
		var text_w := font.get_string_size(pad.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var chip := Rect2(c.x - text_w * 0.5 - 12.0, c.y - PAD_RADIUS - 34.0, text_w + 24.0, 22.0)
		_surface.draw_style_box(_chip_box, chip)
		_surface.draw_string(
			font, Vector2(chip.position.x, chip.position.y + 16.0), pad.label,
			HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, 14, Palette.TEXT
		)


## The INK-rimmed key face for an arm: `face` when up, `lit` sinks it onto its
## lip. Cached by look.
func _arm_box(face: Color, lit: bool) -> StyleBoxFlat:
	var key := "%s|%s" % [face.to_html(), lit]
	var box: StyleBoxFlat = _arm_boxes.get(key)
	if box == null:
		box = StyleBoxFlat.new()
		box.bg_color = face
		box.border_color = Palette.INK
		box.set_border_width_all(2)
		box.border_width_bottom = 2 if lit else 5
		box.set_corner_radius_all(8)
		box.anti_aliasing = true
		_arm_boxes[key] = box
	return box


func _arm_rect(at: Vector2, lit: bool) -> Rect2:
	return Rect2(at - Vector2(ARM, ARM) * 0.5 + Vector2(0, 2.0 if lit else 0.0), Vector2(ARM, ARM))


## A chevron in the middle of `rect`, pointing `dir`.
func _chevron(rect: Rect2, dir: Vector2, ink: Color, nudge := 0.0) -> void:
	var tip := rect.get_center() + dir * (5.0 + nudge) + Vector2(0, -1.5)
	var across := Vector2(-dir.y, dir.x)
	_surface.draw_polyline(PackedVector2Array([
		tip - dir * 8.5 + across * 9.0, tip, tip - dir * 8.5 - across * 9.0,
	]), ink, 3.4, true)


## A steering arm at `at`: a cream key with a chevron pointing `dir`; pressed
## (`lit`), it sinks onto its lip and takes `color`. Fainter while no thumb is
## on the pad.
func _draw_arm(at: Vector2, dir: Vector2, lit: bool, color: Color, held: bool) -> void:
	var face := color if lit else Color(Palette.SURFACE, 0.92 if held else 0.7)
	var rect := _arm_rect(at, lit)
	_surface.draw_style_box(_arm_box(face, lit), rect)
	var ink := HudStyle.text_on(color) if lit else Color(Palette.INK, 0.9 if held else 0.6)
	_chevron(rect, dir, ink)


## The BOOST arm: gold with a double chevron while a boost is ready, bright
## while one burns (sunk while pressed), and while it recharges a faded key
## that fills with gold from the bottom as `charge` (0..1) comes back.
func _draw_boost_arm(at: Vector2, lit: bool, held: bool, charge: float, burning: bool) -> void:
	var charged := charge >= 1.0 or burning
	var face := Palette.GOLD_BRIGHT if burning or (lit and charged) else (Palette.GOLD if charged else Color(Palette.SURFACE, 0.55))
	var sunk := lit and charged
	var rect := _arm_rect(at, sunk)
	_surface.draw_style_box(_arm_box(face, sunk), rect)
	if not charged and charge > 0.0:
		var inner := rect.grow(-2.0)
		inner.size.y -= 3.0   # above the lip
		var h := inner.size.y * charge
		var fill := Rect2(inner.position.x, inner.end.y - h, inner.size.x, h)
		_surface.draw_rect(fill, Color(Palette.GOLD, 0.45 if held else 0.35))
	var ink := Palette.INK if charged else Color(Palette.INK, 0.5)
	_chevron(rect, Vector2.UP, ink, 4.5)
	_chevron(rect, Vector2.UP, ink, -4.0)
