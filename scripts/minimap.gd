extends Control
## Mini map: the whole circuit at a glance on a deep-blue screen set into a
## cream panel. North stays up (the map does not turn with the camera), so the
## shape of the lap is always the same picture; the car is an arrow that turns
## instead.
##
## Shows the track (green with white edges), the start/finish line, every gate
## (the next one in gold, pulsing) and the player's car in red. game.gd feeds
## it through the HUD: `set_track()` once, then `set_next_gate()` and
## `set_car()` as the race runs.
##
## The map itself is drawn only when the track, its size or the next gate
## changes (2026-11-26, the user: a low frame rate on desktop; redrawing the
## whole circuit every frame cost ~4 ms through the browser's WebGL). The car
## arrow and the next gate's marker are child nodes drawn once and moved,
## turned and pulsed by their transforms. The road and the car arrow are each
## one `VectorMesh`, and the gate dots discs that batch (2026-11-30, the user:
## "the frame is dropping on phone"; each antialiased dot was a draw call of
## its own, ~40 a frame for the map).

const PADDING := 15.0      # clear space between the panel edge and the track
const SCREEN_INSET := 6.0  # cream rim round the deep-blue screen
const STRIDE := 2          # draw every Nth centre-line point (plenty at this size)
const GATE_GLOW := 13.0    # the next gate's glow radius at the top of its pulse

var _world_line := PackedVector2Array()
var _world_gates := PackedVector2Array()
var _line := PackedVector2Array()     # the same, in map space
var _gates := PackedVector2Array()
var _start_dir := Vector2.RIGHT       # direction of travel across the start line
var _scale: float = 1.0
var _origin := Vector2.ZERO
var _next: int = -1
var _car := Vector2.ZERO
var _heading: float = 0.0
var _has_car: bool = false
var _panel: StyleBoxFlat
var _screen: StyleBoxFlat
var _gate_mark: Node2D     # the next gate: gold dot ...
var _gate_glow: Node2D     # ... and its pulsing glow (behind it)
var _car_mark: Node2D      # the car's arrow, pointing up when unturned
var _road: ArrayMesh       # the track in map space (white edges, green road)
var _arrow: ArrayMesh      # the car's arrow


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # smooth discs
	_panel = HudStyle.panel(12)
	_screen = HudStyle.pill(Palette.BG_RAISED, 8)

	_gate_mark = Node2D.new()
	_gate_mark.draw.connect(_draw_gate_mark)
	_gate_glow = Node2D.new()
	_gate_glow.show_behind_parent = true
	_gate_glow.draw.connect(func() -> void:
		HudStyle.draw_glow(_gate_glow, Vector2.ZERO, GATE_GLOW, Color(Palette.GOLD, 0.55)))
	_gate_mark.add_child(_gate_glow)
	add_child(_gate_mark)
	_car_mark = Node2D.new()
	_car_mark.draw.connect(_draw_car_mark)
	add_child(_car_mark)
	_place_marks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_refit()


func _process(_delta: float) -> void:
	if _gate_mark.visible and is_visible_in_tree():
		# Keeps the next gate pulsing, even before GO.
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 5.0)
		_gate_glow.scale = Vector2.ONE * (9.0 + pulse * 4.0) / GATE_GLOW


## `centerline` and `gates` are in world space; gate 0 is the start/finish line.
func set_track(centerline: PackedVector2Array, gates: PackedVector2Array) -> void:
	_world_line = centerline
	_world_gates = gates
	_refit()


func set_next_gate(index: int) -> void:
	if index == _next:
		return
	_next = index
	_place_marks()
	queue_redraw()   # the gate dots: the new next one is the gold marker instead


## `heading` is the car's rotation (0 = pointing up, as everywhere else).
func set_car(world_pos: Vector2, heading: float) -> void:
	_car = world_pos
	_heading = heading
	_has_car = true
	_place_marks()


func _to_map(world: Vector2) -> Vector2:
	return _origin + world * _scale


## Puts the gate marker and the car arrow where they belong (no redrawing).
func _place_marks() -> void:
	if _gate_mark == null:
		return
	var mapped := _line.size() >= 3
	_gate_mark.visible = mapped and _next >= 0 and _next < _gates.size()
	if _gate_mark.visible:
		_gate_mark.position = _gates[_next]
	_car_mark.visible = mapped and _has_car
	if _car_mark.visible:
		_car_mark.position = _to_map(_car)
		_car_mark.rotation = _heading


## Scales the circuit to fill the panel (keeping its proportions) and centres it.
func _refit() -> void:
	_road = null   # made again on the next draw
	_line = PackedVector2Array()
	_gates = PackedVector2Array()
	if _world_line.size() < 3 or size.x <= PADDING * 2.0 or size.y <= PADDING * 2.0:
		_place_marks()
		queue_redraw()
		return
	var bounds := Rect2(_world_line[0], Vector2.ZERO)
	for p in _world_line:
		bounds = bounds.expand(p)
	var room := size - Vector2(PADDING, PADDING) * 2.0
	_scale = minf(room.x / maxf(bounds.size.x, 1.0), room.y / maxf(bounds.size.y, 1.0))
	_origin = size * 0.5 - bounds.get_center() * _scale
	for i in range(0, _world_line.size(), STRIDE):
		_line.append(_to_map(_world_line[i]))
	_line.append(_line[0])   # close the loop
	for g in _world_gates:
		_gates.append(_to_map(g))
	if _world_gates.size() > 0:
		var n := _world_line.size()
		var at := 0
		var best := INF
		for i in n:
			var d := _world_line[i].distance_squared_to(_world_gates[0])
			if d < best:
				best = d
				at = i
		_start_dir = (_world_line[(at + 1) % n] - _world_line[(at - 1 + n) % n]).normalized()
	_place_marks()
	queue_redraw()


func _draw() -> void:
	draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	draw_style_box(_screen, Rect2(Vector2.ZERO, size).grow(-SCREEN_INSET))
	if _line.size() < 3:
		return

	# The track: green road with white edges, like the real one, and the
	# start/finish, a short dark bar across it (one mesh, made on a refit).
	if _road == null:
		var road := VectorMesh.new()
		road.stroke(_line, Palette.TEXT_LIGHT, 5.5, true)
		road.stroke(_line, Palette.TRACK, 3.0, true)
		if _gates.size() > 0:
			var across := Vector2(-_start_dir.y, _start_dir.x) * 5.0
			road.stroke(PackedVector2Array([_gates[0] - across, _gates[0] + across]), Palette.BLACK, 2.5)
		_road = road.build()
	draw_mesh(_road, null)

	# Gates still to come this lap are small dots; the next one is `_gate_mark`.
	for i in _gates.size():
		if i == 0 or i == _next:
			continue
		HudStyle.draw_disc(self, _gates[i], 2.0, Palette.TEXT_LIGHT)


## The next gate: a gold dot ringed in INK (its glow is `_gate_glow`).
func _draw_gate_mark() -> void:
	HudStyle.draw_disc(_gate_mark, Vector2.ZERO, 3.6, Palette.INK)
	HudStyle.draw_disc(_gate_mark, Vector2.ZERO, 2.6, Palette.GOLD)


## The car: a red arrow with a white rim, pointing up (the node turns it).
func _draw_car_mark() -> void:
	var c := _car_mark
	var fwd := Vector2.UP
	var side := Vector2.RIGHT
	HudStyle.draw_glow(c, Vector2.ZERO, 11.0, Color(Palette.POP, 0.5))
	if _arrow == null:
		var arrow := VectorMesh.new()
		arrow.fill(PackedVector2Array([fwd * 7.5, -fwd * 5.0 + side * 5.5, -fwd * 2.0, -fwd * 5.0 - side * 5.5]),
			Palette.TEXT_LIGHT, 0.8)
		arrow.fill(PackedVector2Array([fwd * 5.5, -fwd * 3.6 + side * 3.8, -fwd * 1.6, -fwd * 3.6 - side * 3.8]),
			Palette.POP, 0.0)
		_arrow = arrow.build()
	c.draw_mesh(_arrow, null)
