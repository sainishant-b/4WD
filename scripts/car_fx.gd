extends Node2D
## The player's car's effects and sounds (car.gd adds it as "Fx" and calls in):
##  - `contact`: sparks off a wall while the car scrapes it, and a grinding sound
##    (a loop, stopped by `update` once the scraping ends; if the car stops
##    mid-scrape, at game over or on pause, `_process` fades it out over
##    `STOP_FADE` s instead: 2026-12-01, the user: "after the crash the car still
##    makes noise indefinetly");
##  - `crash`: a counted wall hit: a burst of sparks, flying bits and a crunch;
##  - `update` (every physics step): tyre smoke on a slide, red light trails off
##    the tail lights when fast, and speed lines streaming past the screen;
##  - `boost_pad`: a whoosh; `launch`, `land` (the dormant obstacle ramps' hop):
##    a take-off swoop, then a dust ring and a thump.
## Particles are emitted into world space; this node sits in car space, which
## the camera follows (it turns with the car), so the speed lines it draws stay
## lined up with the screen. Sounds come from res://audio (tools/generate_sfx.py).
## The speed lines are rects of one soft-sided texture (`_line_tex`), turned
## with `draw_set_transform`: rects batch into one draw call and redrawing them
## builds no buffers, where antialiased `draw_line`s were 18 new polygons a
## frame (2026-11-26, the user: a low frame rate on desktop).

const TRAIL_POINTS := 16
const SPEED_LINES := 18
const SCRAPE_DB := -12.0      # the grinding loop's volume
const STOP_FADE := 1.0        # s it fades over once the car stops mid-scrape
const PRE_ROLL := 0.01        # s of lead-in before its loop (tools/generate_sfx.py PRE_ROLL)

var car: CharacterBody2D

var _sparks: CPUParticles2D
var _burst: CPUParticles2D
var _bits: CPUParticles2D
var _smoke: CPUParticles2D
var _ring: CPUParticles2D
var _trails: Array = []          # two Line2D, world space
var _lines: Array = []           # speed lines: [Vector2 pos, float length]
var _line_k := 0.0               # 0..1, how strongly the speed lines show
var _line_dir := Vector2.UP      # which way the world streams past (car space)
var _since_contact := 1.0
var _stopped_t := 0.0            # s since the car stopped with a scrape still going
var _sfx := {}
var _add: CanvasItemMaterial
var _line_tex: GradientTexture2D  # clear - white - clear across, for the speed lines


func _ready() -> void:
	_add = CanvasItemMaterial.new()
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var spark_tex := _streak_texture()

	_sparks = _particles(60, 0.35, false, spark_tex, true)
	_sparks.spread = 28.0
	_sparks.initial_velocity_min = 160.0
	_sparks.initial_velocity_max = 420.0
	_sparks.damping_min = 300.0
	_sparks.damping_max = 600.0
	_sparks.scale_amount_min = 0.7
	_sparks.scale_amount_max = 1.3
	_sparks.color_ramp = _ramp([Color.WHITE, Palette.GOLD_BRIGHT, Palette.POP, Color(Palette.POP, 0.0)], [0.0, 0.25, 0.65, 1.0])

	_burst = _particles(46, 0.6, true, spark_tex, true)
	_burst.spread = 75.0
	_burst.initial_velocity_min = 220.0
	_burst.initial_velocity_max = 560.0
	_burst.damping_min = 380.0
	_burst.damping_max = 700.0
	_burst.scale_amount_min = 1.0
	_burst.scale_amount_max = 1.9
	_burst.color_ramp = _sparks.color_ramp

	_bits = _particles(16, 0.8, true, null, false)
	_bits.spread = 90.0
	_bits.initial_velocity_min = 90.0
	_bits.initial_velocity_max = 300.0
	_bits.damping_min = 250.0
	_bits.damping_max = 400.0
	_bits.angular_velocity_min = -720.0
	_bits.angular_velocity_max = 720.0
	_bits.scale_amount_min = 3.0
	_bits.scale_amount_max = 6.0
	_bits.color_initial_ramp = _ramp([Palette.POP, Palette.GOLD, Palette.SURFACE, Palette.INK], [0.0, 0.3, 0.6, 1.0], true)
	_bits.color_ramp = _ramp([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.7, 1.0])

	_smoke = _particles(28, 0.9, false, HudStyle.glow(), false)
	_smoke.top_level = false
	_smoke.position = Vector2(0, 22)
	_smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_smoke.emission_rect_extents = Vector2(16, 3)
	_smoke.direction = Vector2(0, 1)
	_smoke.spread = 40.0
	_smoke.initial_velocity_min = 10.0
	_smoke.initial_velocity_max = 40.0
	_smoke.scale_amount_min = 0.12
	_smoke.scale_amount_max = 0.2
	_smoke.scale_amount_curve = _curve(0.6, 1.8)
	_smoke.color_ramp = _ramp([Palette.SMOKE, Color(Palette.SMOKE, 0.0)], [0.0, 1.0])

	_ring = _particles(26, 0.55, true, HudStyle.glow(), false)
	_ring.spread = 180.0
	_ring.initial_velocity_min = 150.0
	_ring.initial_velocity_max = 210.0
	_ring.damping_min = 280.0
	_ring.damping_max = 340.0
	_ring.scale_amount_min = 0.14
	_ring.scale_amount_max = 0.24
	_ring.color_ramp = _ramp([Palette.DUST, Color(Palette.DUST, 0.0)], [0.0, 1.0])

	for x in [-8.0, 8.0]:
		var t := Line2D.new()
		t.top_level = true
		t.width = 5.0
		t.material = _add
		t.begin_cap_mode = Line2D.LINE_CAP_ROUND
		t.end_cap_mode = Line2D.LINE_CAP_ROUND
		t.gradient = _ramp([Color(Palette.POP_BRIGHT, 0.0), Color(Palette.POP_BRIGHT, 0.55)], [0.0, 1.0])
		t.set_meta("x", x)
		_trails.append(t)
	_attach_trails.call_deferred()

	for i in SPEED_LINES:
		_lines.append([Vector2.ZERO, 0.0])
	_line_tex = GradientTexture2D.new()
	_line_tex.gradient = _ramp([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.3, 0.7, 1.0])
	_line_tex.width = 8
	_line_tex.height = 1
	z_index = 5   # the speed lines draw over the road and the car

	for spec in [["scrape", SCRAPE_DB], ["crash", -2.0], ["boost", -4.0], ["jump", -6.0], ["land", -5.0]]:
		var player := AudioStreamPlayer.new()
		var stream: Resource = load("res://audio/%s.wav" % spec[0])
		if stream is AudioStreamWAV and spec[0] == "scrape":
			# Loops past its lead-in, as the engine's do (engine_audio.gd PRE_ROLL).
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = roundi(PRE_ROLL * stream.mix_rate)
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		player.stream = stream
		player.volume_db = spec[1]
		add_child(player)
		_sfx[spec[0]] = player


## The trails live in world space beside the car, ahead of it in the tree so
## the car draws over them.
func _attach_trails() -> void:
	var holder := car.get_parent()
	if holder == null:
		return
	for t in _trails:
		holder.add_child(t)
		holder.move_child(t, 0)


func _exit_tree() -> void:
	for t in _trails:
		if is_instance_valid(t):
			t.queue_free()


## A world-space particle emitter (`top_level`, so it is placed in world
## coordinates and its direction is a world direction).
func _particles(amount: int, life: float, one_shot: bool, tex: Texture2D, additive: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.top_level = true
	p.local_coords = false
	p.emitting = false
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	p.amount = amount
	p.lifetime = life
	p.gravity = Vector2.ZERO
	p.texture = tex
	p.particle_flag_align_y = tex != null and tex.get_height() > tex.get_width()
	if additive:
		p.material = _add
	add_child(p)
	return p


## A short white streak, bright in the middle: a spark (stretched along its flight).
func _streak_texture() -> Texture2D:
	var img := Image.create(4, 18, false, Image.FORMAT_RGBA8)
	for y in 18:
		for x in 4:
			var a := sin(PI * (y + 0.5) / 18.0) * (1.0 - absf(x - 1.5) / 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _ramp(colors: Array, offsets: Array, constant := false) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	if constant:
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	return g


func _curve(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(from, to)
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	return c


func _play(sound: String, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = _sfx.get(sound)
	if p != null and p.stream != null:
		p.pitch_scale = pitch
		p.play()


## Moves a world-space emitter to `point` at once. With the project's physics
## interpolation on, Godot's CPUParticles2D in global coords always emits from
## a blend of its last two physics-step positions (cpu_particles_2d.cpp,
## `interpolated_follow`, whatever the node's own interpolation mode), so a
## burst moved to a new wall hit came out at the PREVIOUS hit's spot and along
## the line between the two (2026-12-01, the user: sparks "in a different place
## as well"). Resetting makes both of those positions the new one.
func _jump_to(p: CPUParticles2D, point: Vector2) -> void:
	p.global_position = point
	p.reset_physics_interpolation()


## The car is touching a wall this step, at `point` (world) with the wall's `normal`.
func contact(point: Vector2, normal: Vector2, velocity: Vector2) -> void:
	_since_contact = 0.0
	var along := velocity.slide(normal)
	if along.length() < 40.0:
		return   # leaning on the wall, not scraping along it
	if _sparks.emitting:
		_sparks.global_position = point   # scraping on: glide along the wall
	else:
		_jump_to(_sparks, point)          # a new scrape, maybe far from the last
	_sparks.direction = (along.normalized() + normal * 0.7).normalized()
	_sparks.emitting = true
	var scrape: AudioStreamPlayer = _sfx["scrape"]
	if scrape.stream != null and not scrape.playing:
		scrape.pitch_scale = randf_range(0.9, 1.15)
		scrape.volume_db = SCRAPE_DB
		scrape.play()


## The car's physics step drives everything here, so when it is switched off
## mid-scrape (game over, the pause menu) nothing would stop the grinding loop
## or the sparks: they ran on forever. Here they end on their own: the sparks
## at once, the grinding faded out over STOP_FADE s.
func _process(delta: float) -> void:
	if car == null or car.is_physics_processing():
		_stopped_t = 0.0
		return
	_sparks.emitting = false
	var scrape: AudioStreamPlayer = _sfx.get("scrape")
	if scrape == null or not scrape.playing:
		return
	_stopped_t += delta
	var left := 1.0 - _stopped_t / STOP_FADE
	if left <= 0.0:
		scrape.stop()
		scrape.volume_db = SCRAPE_DB
	else:
		scrape.volume_db = SCRAPE_DB + linear_to_db(left)


## A counted wall hit: the big burst.
func crash(point: Vector2, normal: Vector2, speed: float) -> void:
	for p in [_burst, _bits]:
		_jump_to(p, point)
		p.direction = normal
		p.restart()
	_play("crash", randf_range(0.9, 1.1) * lerpf(1.1, 0.9, clampf(speed / 500.0, 0.0, 1.0)))


func boost_pad() -> void:
	_play("boost", randf_range(0.95, 1.08))


func launch() -> void:
	_play("jump")


func land() -> void:
	_jump_to(_ring, car.global_position)
	_ring.restart()
	_play("land", randf_range(0.95, 1.05))


## Every physics step. `speed_k` = speed / max_speed; `pushed` = boosting or on
## a boost pad's push.
func update(delta: float, speed_k: float, skidding: bool, pushed: bool) -> void:
	_since_contact += delta
	if _since_contact > 0.06:
		_sparks.emitting = false
		var scrape: AudioStreamPlayer = _sfx["scrape"]
		if scrape.playing:
			scrape.stop()
	_smoke.emitting = skidding

	# Light trails off the tail lights once the car is quick.
	var fast := speed_k > 0.5 or pushed
	for t in _trails:
		if not t.is_inside_tree():
			continue
		if fast:
			t.add_point(car.to_global(Vector2(t.get_meta("x"), 28.0)))
			if t.get_point_count() > TRAIL_POINTS:
				t.remove_point(0)
		elif t.get_point_count() > 0:
			t.remove_point(0)

	# Speed lines: from about cruising pace on boost, from well above it otherwise.
	var want := maxf(smoothstep(0.62, 0.95, speed_k), 0.7 if pushed else 0.0)
	_line_k = move_toward(_line_k, want, delta * 3.0)
	if car.velocity.length() > 1.0:
		_line_dir = car.velocity.rotated(-car.rotation).normalized()
	if _line_k > 0.01:
		var half := _half_view()
		var travel := (900.0 + 1400.0 * _line_k) * delta
		for line in _lines:
			line[0] -= _line_dir * travel
			if line[1] <= 0.0 or absf(line[0].x) > half.x or absf(line[0].y) > half.y:
				_respawn_line(line, half)
	queue_redraw()


func _half_view() -> Vector2:
	var cam := car.get_node("Camera2D") as Camera2D
	return get_viewport_rect().size * 0.5 / maxf(cam.zoom.x, 0.01)


## A new speed line somewhere ahead of the car (in its direction of travel),
## off to the sides so it never crosses the car itself.
func _respawn_line(line: Array, half: Vector2) -> void:
	var side := Vector2(-_line_dir.y, _line_dir.x)
	var across := randf_range(80.0, maxf(half.x, half.y)) * (1.0 if randf() < 0.5 else -1.0)
	line[0] = side * across + _line_dir * randf_range(-half.y, half.y * 1.2)
	line[1] = randf_range(40.0, 130.0)


func _draw() -> void:
	if _line_k <= 0.01:
		return
	var color := Color(Palette.TEXT_LIGHT, 0.22 * _line_k)
	var turn := (-_line_dir).angle() - PI / 2.0   # the rects' +y runs along the line
	for line in _lines:
		if line[1] > 0.0:
			draw_set_transform(line[0], turn)
			draw_texture_rect(_line_tex, Rect2(-1.5, 0.0, 3.0, line[1] * _line_k), false, color)
	draw_set_transform_matrix(Transform2D.IDENTITY)
