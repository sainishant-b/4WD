extends Control
## How to Play: one cream card per control, stepped through with NEXT (or a tap
## on the card itself): FRONT, REAR, SPIN TURN, SIDEWAYS, BOOST, then TIPS
## (front + rear opposite ways = a tighter turn; turning slows you down) and
## RULES (the car drives itself, 5 wall hits = out, pause). Each card has a
## little car doing the move on a night road, the pads (touch,
## `HudStyle.pad_icon()`) or keys that do it, its name and two or three words:
## pictures and key caps, no sentences (the user asked for it short). Dots under
## the card show where you are; BACK steps back (on the first card it leaves).
## SKIP ALL (every card but the last; 2026-12-01, the user) does what the last
## card's button does, at once.
##
## The very first race waits behind it (the user, 2026-11-29: "compulsory
## before starting the race for the first time", on every device, Reddit too):
## `Game.start_level()` comes here while `Game.has_seen_instructions()` is
## false and the player has never finished a map (`Game.has_completed_a_map()`,
## 2026-12-01), and the last card's LET'S DRIVE (or SKIP ALL) carries on to
## that race; leaving instead goes back to the level screen without racing.
## Opened from the menu or Today's Circuit's How to Play button it is the same
## cards, and the last one's GOT IT goes back (Reddit: Today's Circuit;
## elsewhere the menu).
##
## The car's moves are poses worked out every frame from a clock (`_process`):
## only node positions and rotations change, nothing is redrawn. `_build()` runs
## again when `Layout` flips and stays on the same card.
## Keys: Enter (or Right / Space) = NEXT, Left = BACK, S = SKIP ALL, each shown
## as a cap on its button (UiFeel.bind_key); Esc = leave.


# One card each: [name, words, demo, pads (touch), keys]. A pad is [arm, side]
# (side 0 = the FRONT pad, red; 1 = the REAR pad, gold: left and right unless
# Settings swaps them, and the keys follow, `HudStyle.axle_key()`); "+"
# between two means both at once, "/" either one. TIPS and RULES fill their own
# rows (`_show`).
const CARDS := [
	["FRONT", "NOSE TURNS", "front", [["<>", 0]], ["A", "D"]],
	["REAR", "TAIL SWINGS", "rear", [["<>", 1]], ["<", ">"]],
	["SPIN TURN", "OPPOSITE WAYS", "pivot", [[">", 0], "+", ["<", 1]], ["D", "+", "<"]],
	["SIDEWAYS", "SAME WAY", "side", [[">", 0], "+", [">", 1]], ["D", "+", ">"]],
	["BOOST", "ONE BURST A PRESS", "boost", [["^", 0], "/", ["^", 1]], ["W", "/", "^"]],
	["TIPS", "", "tight", [], []],
	["RULES", "", "auto", [], []],
]

const ROAD_SPEED := 150.0   # px/s the road's dashes run past a cruising car
const DASH := 40.0          # px from one centre dash to the next
const WHEEL_LIT := Palette.GOLD
const WHEEL_DIM := Palette.TEXT_LIGHT_MUTED

var _step := 0
var _forced := false          # standing in front of the first race
var _card: Button
var _slide: MarginContainer   # the card's contents; slides in on a new card
var _content: VBoxContainer
var _dots: Control
var _back: Button
var _skip: Button
var _next: Button

# The current card's moving parts.
var _demo := ""
var _stage_size := Vector2.ZERO
var _zoom := 1.0
var _car: Node2D
var _front_wheels: Array[Node2D] = []
var _rear_wheels: Array[Node2D] = []
var _flame: Node2D            # BOOST: the burst behind the car
var _dashes: Control          # the road's centre dashes, slid along to drive
var _clock := 0.0
var _road_shift := 0.0
var _turn_r := 50.0           # TIPS: the hairpin's radius ...
var _path_s := 0.0            # ... how far round it the car is ...
var _path_v := 170.0          # ... its speed (it slows in the turn) ...
var _path_steer := 0.0        # ... and how far its wheels are turned (0..1)


func _ready() -> void:
	_forced = Game.race_after_instructions
	Layout.changed.connect(_rebuild)
	_build()


func _rebuild() -> void:
	Layout.clear(self)
	_build()


func _build() -> void:
	var narrow := Layout.portrait

	HudStyle.add_backdrop(self)

	var title := _label("HOW TO PLAY", 34 if narrow else 44)
	HudStyle.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 28.0 if narrow else 20.0
	title.offset_bottom = title.offset_top + 60.0
	add_child(title)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = title.offset_bottom
	center.offset_bottom = -10.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(col)

	# The card is one big button: a tap anywhere on it goes to the next card.
	_card = Button.new()
	_card.focus_mode = Control.FOCUS_NONE
	_card.custom_minimum_size = Vector2(372, 486) if narrow else Vector2(600, 490)
	for state in ["normal", "hover", "focus", "disabled"]:
		_card.add_theme_stylebox_override(state, HudStyle.panel(18))
	_card.add_theme_stylebox_override("pressed", HudStyle.panel(18, true))
	_card.add_theme_stylebox_override("hover_pressed", HudStyle.panel(18, true))
	_card.pressed.connect(_on_card)
	col.add_child(_card)

	_slide = MarginContainer.new()
	_slide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		_slide.add_theme_constant_override("margin_" + side, 14)
	_slide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_slide)
	# Name and stage keep their place from card to card; the rows centre in
	# the room under the stage.
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slide.add_child(_content)

	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(0, 16)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	col.add_child(_dots)

	# BACK | SKIP ALL | NEXT, sharing the card's width; the gold primary stays
	# on the right, and takes SKIP ALL's room on the last card.
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10 if narrow else 12)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(buttons)
	_back = Button.new()
	_back.text = "BACK"
	_back.theme_type_variation = "ButtonGhost"
	_back.icon = HudStyle.icon(HudStyle.ICON_BACK, Palette.TEXT, 20, 3.2)
	_back.pressed.connect(_go_back)
	_skip = Button.new()
	_skip.text = "SKIP ALL"
	_skip.theme_type_variation = "ButtonGhost"
	_skip.pressed.connect(_finish)
	_next = Button.new()   # gold primary (theme default)
	_next.pressed.connect(_go_next)
	for b: Button in [_back, _skip, _next]:
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16 if narrow else 20)
		buttons.add_child(b)
	_next.size_flags_stretch_ratio = 1.4
	_next.add_theme_font_size_override("font_size", 22)
	UiFeel.bind_key(_back, [KEY_LEFT])
	UiFeel.bind_key(_skip, [KEY_S])
	UiFeel.bind_key(_next, [KEY_ENTER], [KEY_RIGHT, KEY_SPACE])

	_show()


## Fills the card for `_step`; `dir` (+1 forward, -1 back) slides it in.
func _show(dir := 0) -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_car = null
	_dashes = null
	_flame = null
	_clock = 0.0
	_road_shift = 0.0
	_path_s = 0.0
	_path_v = 170.0
	_path_steer = 0.0

	var narrow := Layout.portrait
	var touch := Layout.touch
	var card: Array = CARDS[_step]
	var fs := 18 if narrow else 20

	var heading := _label(card[0], 28 if narrow else 32)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyle.style_sticker(heading, Palette.GOLD, 8)
	_content.add_child(heading)

	_content.add_child(_make_stage(Vector2(340, 220) if narrow else Vector2(540, 230), card[2]))

	var rows := VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(rows)
	match String(card[0]):
		"TIPS":
			# Front and rear turned opposite ways turn the car tightest; and any
			# turn scrubs speed (car.gd), as the car on the stage shows.
			var both: Array = [[">", 0], "+", ["<", 1]] if touch else ["D", "+", "<"]
			rows.add_child(_row(_caps(both, touch, fs - 2), "TIGHTER TURN", fs))
			rows.add_child(_row(_make_gauge(fs * 2.6), "TURNING SLOWS YOU", fs))
		"RULES":
			rows.add_child(_row(null, "AUTO GAS - JUST STEER", fs))
			rows.add_child(_row(_make_strikes(), "%d WALL HITS = OUT" % Game.MAX_WALL_TOUCHES, fs))
			var pause: Control = _make_pause_chip(fs * 2.0) if touch else HudStyle.cap("ESC", fs - 2)
			rows.add_child(_row(pause, "PAUSE", fs))
		_:
			rows.add_child(_row(_caps(card[3] if touch else card[4], touch, fs - 2), card[1], fs))

	_dots.queue_redraw()
	var last := _step == CARDS.size() - 1
	_next.text = ("LET'S DRIVE" if _forced else "GOT IT") if last else "NEXT"
	_skip.visible = not last   # the last card's own button does the same
	if dir != 0:
		_slide.modulate.a = 0.0
		_slide.position.x = 28.0 * dir
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(_slide, "position:x", 0.0, 0.28)
		tw.tween_property(_slide, "modulate:a", 1.0, 0.2)


func _on_card() -> void:
	if _step < CARDS.size() - 1:   # the last card waits for its button
		_go_next()


func _go_next() -> void:
	if _step >= CARDS.size() - 1:
		_finish()
		return
	_step += 1
	_show(1)


func _go_back() -> void:
	if _step == 0:
		_leave()
		return
	_step -= 1
	_show(-1)


## The last card's button, and SKIP ALL from any card: seen now, so no race
## waits behind it again.
func _finish() -> void:
	Game.mark_instructions_seen()
	if _forced:
		Game.race_after_instructions = false
		Game.start_level(Game.current_level)
	else:
		_leave()


func _leave() -> void:
	if _forced:
		# Back to the level screen it was about to race from, in the same mode.
		Game.race_after_instructions = false
		Transition.change_scene(Game.SCENE_LEVEL_SELECT)
	elif Reddit.is_available():
		Game.goto_level_select()   # Today's Circuit, one tap from the race
	else:
		Game.goto_menu()


func _unhandled_input(event: InputEvent) -> void:
	# (Keyboard keys reach NEXT / BACK first, through UiFeel.bind_key; this is
	# Esc, and the same moves on a gamepad.)
	var act: Callable
	if event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept"):
		act = _go_next
	elif event.is_action_pressed("ui_left"):
		act = _go_back
	elif event.is_action_pressed("ui_cancel"):
		act = _leave
	else:
		return
	get_viewport().set_input_as_handled()   # first: leaving can take this screen out of the tree
	act.call()


# --- The stage: a car doing the card's move ---------------------------------

## A dark well holding the move: a night road whose dashes run past (TIPS: a
## hairpin instead) and the car on it. Every piece is placed once here; only
## `_process` moves them.
func _make_stage(size: Vector2, demo: String) -> Control:
	_demo = demo
	_stage_size = size
	var narrow := Layout.portrait
	var stage := Panel.new()
	stage.custom_minimum_size = size
	stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var well := StyleBoxFlat.new()
	well.bg_color = Palette.FIELD
	well.set_corner_radius_all(12)
	well.anti_aliasing = true
	stage.add_theme_stylebox_override("panel", well)
	var c := size * 0.5

	var lit_front := demo in ["front", "pivot", "side", "tight"]
	var lit_rear := demo in ["rear", "pivot", "side", "tight"]
	if demo == "tight":
		_zoom = 1.15 if narrow else 1.3
		_turn_r = 52.0 if narrow else 60.0
		# The hairpin: white limit lines under a road ribbon, round the car's path.
		var pts := PackedVector2Array()
		var y0 := c.y + 40.0 * _zoom
		var yc := -c.y + _turn_r + 40.0 * _zoom
		var total := (y0 - yc) * 2.0 + PI * _turn_r
		var s := 0.0
		while s <= total:
			pts.append(c + _path_point(minf(s, total), y0, yc)[0])
			s += 6.0
		pts.append(c + _path_point(total, y0, yc)[0])
		var road_w := 58.0 * _zoom
		for layer: Array in [[road_w + 6.0, Palette.TEXT_LIGHT], [road_w, Palette.ROAD]]:
			var ribbon := Line2D.new()
			ribbon.points = pts
			ribbon.width = layer[0]
			ribbon.default_color = layer[1]
			ribbon.joint_mode = Line2D.LINE_JOINT_ROUND
			ribbon.antialiased = true
			stage.add_child(ribbon)
	else:
		_zoom = 1.5 if narrow else 1.7
		var rw := roundf(size.x * 0.54)
		_rect(stage, Vector2(c.x - rw * 0.5, 0), Vector2(rw, size.y), Palette.ROAD)
		_rect(stage, Vector2(c.x - rw * 0.5, 0), Vector2(3, size.y), Palette.TEXT_LIGHT)
		_rect(stage, Vector2(c.x + rw * 0.5 - 3.0, 0), Vector2(3, size.y), Palette.TEXT_LIGHT)
		_dashes = Control.new()
		_dashes.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dashes.position = Vector2(0, -DASH)
		stage.add_child(_dashes)
		for i in int(size.y / DASH) + 2:
			_rect(_dashes, Vector2(c.x - 2.0, i * DASH), Vector2(4, 18), Color(Palette.TEXT_LIGHT, 0.28))

	_car = _make_car(lit_front, lit_rear, demo == "boost")
	_car.position = c
	stage.add_child(_car)

	# The rim on top, so the road meets a clean rounded edge.
	var rim := Panel.new()
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = Palette.INK
	line.set_border_width_all(3)
	line.set_corner_radius_all(12)
	line.anti_aliasing = true
	rim.add_theme_stylebox_override("panel", line)
	stage.add_child(rim)
	return stage


## The top-down car of the old How to Play tiles, at `_zoom`: the wheels this
## card steers are gold, the others dim. `flame` adds BOOST's burst behind it.
func _make_car(lit_front: bool, lit_rear: bool, flame: bool) -> Node2D:
	var car := Node2D.new()
	car.scale = Vector2(_zoom, _zoom)
	if flame:
		_flame = Node2D.new()
		_flame.position = Vector2(0, 21)
		_flame.modulate.a = 0.0
		var fire := Polygon2D.new()
		fire.color = Palette.GOLD
		fire.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(0, 26)])
		_flame.add_child(fire)
		car.add_child(_flame)
	_poly(car, [Vector2(-13, -22), Vector2(13, -22), Vector2(13, 22), Vector2(-13, 22)], Palette.POP)
	_poly(car, [Vector2(0, -27), Vector2(7, -20), Vector2(-7, -20)], Palette.GOLD)
	_front_wheels.clear()
	_rear_wheels.clear()
	for side in [-1.0, 1.0]:
		_front_wheels.append(_wheel(car, Vector2(15.0 * side, -15.0), lit_front))
		_rear_wheels.append(_wheel(car, Vector2(15.0 * side, 15.0), lit_rear))
	return car


func _wheel(car: Node2D, pos: Vector2, lit: bool) -> Node2D:
	var w := _poly(car, [Vector2(-3, -8), Vector2(3, -8), Vector2(3, 8), Vector2(-3, 8)],
		WHEEL_LIT if lit else WHEEL_DIM)
	w.position = pos
	return w


func _poly(parent: Node, points: Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.color = color
	p.polygon = PackedVector2Array(points)
	parent.add_child(p)
	HudStyle.feather(p)
	return p


func _rect(parent: Control, pos: Vector2, size: Vector2, color: Color) -> void:
	var r := ColorRect.new()
	r.color = color
	r.position = pos
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


## Poses the car for the card's move, from the clock. Turning the car follows
## its wheels: front wheels swing the nose round the rear axle, rear wheels the
## tail round the front one; opposite ways spin it on the spot, the same way
## slide it across.
func _process(delta: float) -> void:
	if _car == null or not is_instance_valid(_car):
		return
	_clock += delta
	var c := _stage_size * 0.5
	var z := _zoom
	var front := 0.0   # wheel angles, degrees (+ = turned right)
	var rear := 0.0
	var speed := ROAD_SPEED
	match _demo:
		"front":
			var ph := TAU * _clock / 2.6
			front = 26.0 * cos(ph)
			var yaw := 0.3 * sin(ph)
			_car.rotation = yaw
			_car.position = c + Vector2(0, 15.0 * z) + Vector2(0, -15.0 * z).rotated(yaw)
		"rear":
			var ph := TAU * _clock / 2.6
			rear = -26.0 * cos(ph)
			var yaw := 0.3 * sin(ph)
			_car.rotation = yaw
			_car.position = c - Vector2(0, 15.0 * z) + Vector2(0, 15.0 * z).rotated(yaw)
		"pivot":
			front = 30.0
			rear = -30.0
			speed = 0.0
			_car.rotation = TAU * fmod(_clock, 2.4) / 2.4
		"side":
			var ph := TAU * _clock / 2.6
			front = 28.0 * cos(ph)
			rear = front
			_car.position = c + Vector2(sin(ph) * 26.0 * z, 0)
		"boost":
			# One burst a press: the road rushes past, the flame flares, then both settle.
			var u := fmod(_clock, 2.6)
			var k := 0.0 if u < 0.5 else exp(-(u - 0.5) * 3.0)
			speed = ROAD_SPEED + 480.0 * k
			_car.position = c + Vector2(0, -16.0 * k)
			_flame.scale = Vector2(1.0, 0.3 + k)
			_flame.modulate.a = k
		"tight":
			_pose_tight(delta, c)
			return
	if _dashes != null:
		_road_shift = fmod(_road_shift + speed * delta, DASH)
		_dashes.position.y = _road_shift - DASH
	_set_wheels(front, rear)


## TIPS: up the hairpin's left leg, round its tight end with front and rear
## turned opposite ways (slowing for it), and away down the right leg.
func _pose_tight(delta: float, c: Vector2) -> void:
	var y0 := c.y + 40.0 * _zoom
	var yc := -c.y + _turn_r + 40.0 * _zoom
	var straight := y0 - yc
	var turning := _path_s > straight - 30.0 and _path_s < straight + PI * _turn_r
	_path_v = lerpf(_path_v, 60.0 if turning else 170.0, 1.0 - exp(-5.0 * delta))
	_path_steer = lerpf(_path_steer, 1.0 if turning else 0.0, 1.0 - exp(-8.0 * delta))
	_path_s = fmod(_path_s + _path_v * delta, straight * 2.0 + PI * _turn_r)
	var at := _path_point(_path_s, y0, yc)
	_car.position = c + at[0]
	_car.rotation = at[1] + PI * 0.5
	_set_wheels(30.0 * _path_steer, -30.0 * _path_steer)


## A point `s` px along the hairpin (from the stage's centre) and the heading
## there: [position, angle].
func _path_point(s: float, y0: float, yc: float) -> Array:
	var r := _turn_r
	var straight := y0 - yc
	if s < straight:
		return [Vector2(-r, y0 - s), -PI * 0.5]
	s -= straight
	if s < PI * r:
		var th := PI + s / r
		return [Vector2(r * cos(th), yc + r * sin(th)), atan2(cos(th), -sin(th))]
	return [Vector2(r, yc + s - PI * r), PI * 0.5]


func _set_wheels(front_deg: float, rear_deg: float) -> void:
	for w in _front_wheels:
		w.rotation = deg_to_rad(front_deg)
	for w in _rear_wheels:
		w.rotation = deg_to_rad(rear_deg)


# --- Rows: icon + words -----------------------------------------------------

func _row(icon: Control, words: String, fs: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != null:
		row.add_child(icon)
	var l := _label(words, fs)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	HudStyle.style_panel_label(l, Palette.TEXT)
	row.add_child(l)
	return row


## The pads (touch) or key caps (keyboard) that do a move, "+" / "/" between.
func _caps(tokens: Array, touch: bool, fs: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t in tokens:
		if t is String and (t == "+" or t == "/"):
			var joiner := _label(t, fs)
			joiner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			joiner.size_flags_vertical = Control.SIZE_FILL
			HudStyle.style_panel_label(joiner, Palette.TEXT_MUTED)
			box.add_child(joiner)
		elif touch:
			box.add_child(HudStyle.pad_icon(t[0], fs + 26.0, Palette.POP if int(t[1]) == 0 else Palette.GOLD))
		else:
			box.add_child(HudStyle.cap(HudStyle.axle_key(t), fs))   # Settings may swap the axles' keys
	return box


## A small speed gauge with its needle down low.
func _make_gauge(side: float) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(side, side * 0.72)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(func() -> void:
		var r := side * 0.42
		var c := Vector2(g.size.x * 0.5, g.size.y * 0.5 + r * 0.5)   # the dial's middle, centred
		g.draw_arc(c, r, PI * 0.95, PI * 2.05, 32, Palette.INK, 3.0, true)
		g.draw_line(c, c + Vector2.from_angle(PI * 1.15) * r * 0.85, Palette.POP, 3.0, true)
		g.draw_circle(c, 3.5, Palette.INK, true, -1.0, true)
	)
	return g


## The race's pause button (touch), as an icon: a cream chip with two bars.
func _make_pause_chip(side: float) -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(side, side)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", HudStyle.panel(10))
	var bar := HudStyle.pill(Palette.TEXT, 2)
	p.draw.connect(func() -> void:
		var b := Vector2(maxf(4.0, side * 0.11), side * 0.36)
		for sgn in [-1.0, 1.0]:
			var centre: Vector2 = Vector2(p.size.x, p.size.y - HudStyle.LIP) * 0.5 + Vector2(sgn * b.x * 0.95, 0.0)
			p.draw_style_box(bar, Rect2(centre - b * 0.5, b))
	)
	return p


## The wall-hit pips, all red, as the race HUD shows them once every hit is used.
func _make_strikes() -> Control:
	var box := Control.new()
	var n: int = Game.MAX_WALL_TOUCHES
	const GAP := 22.0
	box.custom_minimum_size = Vector2(GAP * (n - 1) + 24.0, 30)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.draw.connect(func() -> void:
		var c := box.size * 0.5
		for i in n:
			var at := c + Vector2((i - (n - 1) * 0.5) * GAP, 0.0)
			box.draw_circle(at + Vector2(0, 2), 9.5, Palette.INK, true, -1.0, true)   # the lip
			box.draw_circle(at, 9.5, Palette.INK, true, -1.0, true)
			box.draw_circle(at, 7.0, Palette.DANGER, true, -1.0, true)
	)
	return box


## Where you are: one dot a card, the current one gold, the ones seen cream.
func _draw_dots() -> void:
	var n := CARDS.size()
	var mid := _dots.size * 0.5
	for i in n:
		var c := mid + Vector2((i - (n - 1) * 0.5) * 22.0, 0.0)
		if i == _step:
			_dots.draw_circle(c, 7.5, Palette.INK, true, -1.0, true)
			_dots.draw_circle(c, 5.5, Palette.GOLD, true, -1.0, true)
		else:
			_dots.draw_circle(c, 5.0, Palette.SURFACE if i < _step else Color(Palette.SURFACE, 0.35), true, -1.0, true)


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l
