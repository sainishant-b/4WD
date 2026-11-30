extends Node2D
## The player's car as drawn (car.gd adds it as "Look"; it only draws, car.gd
## owns the physics). An open-wheel racer: the four steered wheels stand clear
## of the body so both axles can be seen turning, the body is the player's
## red-orange outlined in INK like every raised thing in Cobalt & Sun, and a
## gold-helmeted driver sits in the cockpit.
##
## Its tyres roll: tread bars run round them as the car moves (`roll`, the
## distance driven, set by car.gd), slower than true speed so they read as
## spinning instead of flickering.
##
## Its lights suit the night circuit: headlight beams and a red underglow
## (additive), tail lights (they flare when `braking`, which nothing sets since
## the car lost its brakes on 2026-11-25), and an exhaust flame while
## boosting. In the air (`set_air`, the dormant obstacle ramps' hop) it grows
## toward the camera.
##
## Drawn once, moved every frame (2026-11-26, the user: a low frame rate on
## desktop). Every polygon a `_draw()` makes is a vertex buffer the renderer
## builds again on each redraw, which costs a lot through a browser's WebGL, so
## nothing here redraws per frame: the suspension arms and the body (`_body`)
## are each one `VectorMesh` (one draw call; the body's ~40 polygons and
## outlines were ~70 draw calls before 2026-11-30, the user: "the frame is
## dropping on phone"), the body built again only when `braking` changes, each
## wheel is its own node that turns with `rotation` (it redraws only its tread
## bars, plain rects), and the flame is drawn once at full length and
## stretched with `scale`.
##
## Car-local space: -y is forward. Its footprint (wheels included) matches the
## car's collision box in Car.tscn, 38 x 60, centred at (0, -2).

const WHEEL_X := 16.0
const WHEEL_FRONT_Y := -18.0
const WHEEL_REAR_Y := 21.0
const WHEEL := Rect2(-3.0, -7.0, 6.0, 14.0)
const OUTLINE := 1.6
const TREAD_GAP := 3.0      # px between tread bars
const ROLL_SHOWN := 0.12    # share of the distance driven the treads show (keeps them readable)
const FLAME_AT := 27.5      # y of the flame's base (under the rear wing)
const FLAME_REACH := 30.0   # the flame's longest reach; `_flame` is drawn at this and scaled

const FRONT_WING := [Vector2(-17, -27), Vector2(-17, -30), Vector2(-5, -32), Vector2(5, -32), Vector2(17, -30), Vector2(17, -27)]
const NOSE := [Vector2(-3.5, -31), Vector2(3.5, -31), Vector2(6.5, -14), Vector2(-6.5, -14)]
const POD := [
	Vector2(-6.5, -15), Vector2(6.5, -15), Vector2(11, -8), Vector2(12.5, 6), Vector2(10.5, 16),
	Vector2(5, 22), Vector2(-5, 22), Vector2(-10.5, 16), Vector2(-12.5, 6), Vector2(-11, -8),
]
const DECK := [
	Vector2(-4.5, -12.5), Vector2(4.5, -12.5), Vector2(8.6, -6.5), Vector2(9.8, 5), Vector2(8, 13),
	Vector2(3.5, 18.5), Vector2(-3.5, 18.5), Vector2(-8, 13), Vector2(-9.8, 5), Vector2(-8.6, -6.5),
]
const COCKPIT := [Vector2(-4.5, -9), Vector2(4.5, -9), Vector2(5.5, 1), Vector2(3.5, 6), Vector2(-3.5, 6), Vector2(-5.5, 1)]
const REAR_WING := [Vector2(-12, 22.5), Vector2(12, 22.5), Vector2(12, 28), Vector2(-12, 28)]

var front_steer := 0.0
var rear_steer := 0.0
var braking := false
var flame := 0.0           # 0..1: how hard the exhaust is burning (boost)
var roll := 0.0            # px driven forward (car.gd adds to it; backwards takes away)

var _t := 0.0
var _airborne := false
var _glow: Sprite2D        # red underglow
var _beams: Node2D         # headlight cones
var _tail_glow: Sprite2D
var _flame_glow: Sprite2D
var _flame: Node2D         # the exhaust flame, drawn at FLAME_REACH
var _wheels: Array[Node2D] = []   # front left, front right, rear left, rear right
var _body: MeshInstance2D  # wings, body and driver, one mesh
var _tread_shift := -1.0   # the treads' offset as last drawn
var _drawn_braking := false


func _ready() -> void:
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_glow = _glow_sprite(add, Vector2(0, -2), Vector2(84, 104), Color(Palette.POP_BRIGHT, 0.5))
	_glow.show_behind_parent = true

	_beams = Node2D.new()
	_beams.material = add
	_beams.show_behind_parent = true
	add_child(_beams)
	for x in [-10.0, 10.0]:
		var beam := Polygon2D.new()
		beam.polygon = PackedVector2Array([
			Vector2(x - 2.5, -31), Vector2(x + 2.5, -31), Vector2(x + 26.0, -170), Vector2(x - 26.0, -170),
		])
		var near := Color(Palette.LAMP, 0.26)
		var far := Color(Palette.LAMP, 0.0)
		beam.vertex_colors = PackedColorArray([near, near, far, far])
		beam.use_parent_material = true
		_beams.add_child(beam)

	# Drawn in this order: the arms, the flame, wheels, body, then the tail
	# and flame glows on top.
	var arms := VectorMesh.new()
	for sx in [-1.0, 1.0]:
		arms.stroke(PackedVector2Array([Vector2(sx * 6.0, -17.0), Vector2(sx * WHEEL_X, WHEEL_FRONT_Y)]), Palette.INK, 2.4)
		arms.stroke(PackedVector2Array([Vector2(sx * 7.0, 19.0), Vector2(sx * WHEEL_X, WHEEL_REAR_Y)]), Palette.INK, 2.4)
	var arms_node := MeshInstance2D.new()
	arms_node.mesh = arms.build()
	add_child(arms_node)
	_flame = Node2D.new()
	_flame.position = Vector2(0, FLAME_AT)
	_flame.visible = false
	_flame.draw.connect(_draw_flame)
	add_child(_flame)
	for at in [Vector2(-WHEEL_X, WHEEL_FRONT_Y), Vector2(WHEEL_X, WHEEL_FRONT_Y),
			Vector2(-WHEEL_X, WHEEL_REAR_Y), Vector2(WHEEL_X, WHEEL_REAR_Y)]:
		var wheel := Node2D.new()
		wheel.position = at
		wheel.draw.connect(_draw_wheel.bind(wheel))
		add_child(wheel)
		_wheels.append(wheel)
	_body = MeshInstance2D.new()
	_body.mesh = _body_mesh()
	add_child(_body)

	_tail_glow = _glow_sprite(add, Vector2(0, 28), Vector2(56, 26), Color(Palette.DANGER, 0.25))
	_flame_glow = _glow_sprite(add, Vector2(0, 36), Vector2(40, 52), Color(Palette.GOLD, 0.0))


func _glow_sprite(mat: Material, pos: Vector2, size: Vector2, color: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = HudStyle.glow()
	s.material = mat
	s.position = pos
	s.scale = size / s.texture.get_size()
	s.modulate = color
	add_child(s)
	return s


func _process(delta: float) -> void:
	_t += delta
	_glow.modulate.a = 0.0 if _airborne else 0.42 + 0.08 * sin(_t * 5.0)
	_beams.visible = not _airborne
	_tail_glow.modulate.a = 0.75 if braking else 0.22
	_flame_glow.modulate.a = 0.7 * flame

	for i in _wheels.size():
		_wheels[i].rotation = front_steer if i < 2 else rear_steer
	# Tread bars, moving toward the nose as the car drives forward (the top of a
	# rolling tyre moves forward); they wrap within the tyre.
	var shift := fposmod(-roll * ROLL_SHOWN, TREAD_GAP)
	if shift != _tread_shift:
		_tread_shift = shift
		for w in _wheels:
			w.queue_redraw()
	if braking != _drawn_braking:
		_drawn_braking = braking
		_body.mesh = _body_mesh()

	_flame.visible = flame > 0.01
	if _flame.visible:
		var flick := 0.75 + 0.25 * sin(_t * 47.0) * sin(_t * 31.0)
		_flame.scale = Vector2(1.0, (12.0 + 18.0 * flame) * flick / FLAME_REACH)


## Height above the road: 0 on the ground .. 1 at the top of a hop.
func set_air(height: float) -> void:
	_airborne = height > 0.0
	scale = Vector2.ONE * (1.0 + height * 0.45)


## The suspension arms, under the wheels and the body (drawn once).
## Wings, body and driver as one mesh (see `VectorMesh`), in painting order.
func _body_mesh() -> ArrayMesh:
	var b := VectorMesh.new()
	_shape(b, FRONT_WING, Palette.POP_DEEP)
	for sx in [-1.0, 1.0]:   # gold end plates on the front wing
		_shape(b, [Vector2(sx * 15.0, -30.5), Vector2(sx * 18.5, -30.5), Vector2(sx * 18.5, -26.5), Vector2(sx * 15.0, -26.5)], Palette.GOLD)
		b.rect(Rect2(sx * 10.0 - 2.0, -31.2, 4.0, 1.8), Palette.SURFACE)   # headlight
	_shape(b, NOSE, Palette.POP)
	_shape(b, POD, Palette.POP_DEEP)
	_fill(b, DECK, Palette.POP)
	for sx in [-1.0, 1.0]:   # side-pod intakes
		_fill(b, [Vector2(sx * 11.0, -6.5), Vector2(sx * 8.6, -6.5), Vector2(sx * 8.8, -0.5), Vector2(sx * 11.6, -0.5)], Palette.INK)
	_fill(b, [Vector2(-1.4, -30), Vector2(1.4, -30), Vector2(1.9, -15), Vector2(-1.9, -15)], Palette.GOLD)   # nose stripe
	_fill(b, [Vector2(-1.7, 8), Vector2(1.7, 8), Vector2(1.3, 21), Vector2(-1.3, 21)], Palette.GOLD)        # engine-cover stripe
	_shape(b, COCKPIT, Palette.INK)
	b.circle(Vector2(0, -2.5), 3.8, Palette.GOLD)                                    # the driver's helmet
	b.stroke(VectorMesh.circle_points(Vector2(0, -2.5), 3.8), Palette.INK, 1.2, true)
	b.rect(Rect2(-2.4, -5.6, 4.8, 1.6), Palette.INK)                                 # visor
	b.circle(Vector2(-1.2, -1.4), 1.0, Color(Palette.TEXT_LIGHT, 0.7), 0.5)          # helmet glint
	b.stroke(PackedVector2Array([Vector2(-3.8, -8.2), Vector2(3.8, -8.2)]), Color(Palette.TEXT_LIGHT, 0.35), 1.2)   # screen glint

	_shape(b, REAR_WING, Palette.INK)
	_fill(b, [Vector2(-11, 23.4), Vector2(11, 23.4), Vector2(11, 25.4), Vector2(-11, 25.4)], Palette.POP)
	var tail := Palette.DANGER if braking else Palette.DANGER_DEEP
	for x in [-8.0, 0.0, 8.0]:
		b.rect(Rect2(x - 1.8, 26.2, 3.6, 1.6), tail)
	for sx in [-1.0, 1.0]:
		_fill(b, [Vector2(sx * 11.0, 22.0), Vector2(sx * 13.0, 22.0), Vector2(sx * 13.0, 28.5), Vector2(sx * 11.0, 28.5)], Palette.GOLD)
	return b.build()


## One tyre, in its own node's space (the node turns it). Rects only: they
## batch, and redrawing them builds no buffers.
func _draw_wheel(w: Node2D) -> void:
	w.draw_rect(WHEEL.grow(0.8), Palette.INK)
	w.draw_rect(WHEEL, Palette.BLACK)
	var y := WHEEL.position.y + maxf(_tread_shift, 0.0)
	while y < WHEEL.end.y:
		w.draw_rect(Rect2(-3.0, y - 0.55, 6.0, 1.1), Color(Palette.TEXT_LIGHT, 0.24))
		y += TREAD_GAP
	w.draw_rect(Rect2(-3.0, -7.0, 1.4, 14.0), Color(Palette.TEXT_LIGHT, 0.1))   # lit sidewall


## The flame at its full reach, from its base at the node's origin; `_process`
## stretches it to the current length.
func _draw_flame() -> void:
	var f := _flame
	f.draw_colored_polygon(PackedVector2Array([
		Vector2(-5.5, 0.0), Vector2(5.5, 0.0), Vector2(0, 0.5 + FLAME_REACH),
	]), Palette.POP_BRIGHT)
	f.draw_colored_polygon(PackedVector2Array([
		Vector2(-3.2, 0.0), Vector2(3.2, 0.0), Vector2(0, 0.5 + FLAME_REACH * 0.7),
	]), Palette.GOLD)
	f.draw_colored_polygon(PackedVector2Array([
		Vector2(-1.5, 0.0), Vector2(1.5, 0.0), Vector2(0, 0.5 + FLAME_REACH * 0.4),
	]), Palette.SURFACE)


## A filled shape with an INK outline (the outline also smooths its edges).
func _shape(b: VectorMesh, points: Array, color: Color) -> void:
	var pts := PackedVector2Array(points)
	b.fill(pts, color, 0.0)
	b.stroke(pts, Palette.INK, OUTLINE, true)


## A filled shape with soft edges of its own colour (no outline).
func _fill(b: VectorMesh, points: Array, color: Color) -> void:
	b.fill(PackedVector2Array(points), color, 0.6)
