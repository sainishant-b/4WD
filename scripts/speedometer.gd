extends Control
## Radial speedometer gauge (design system): a raised cream disc with an INK rim
## and lip over a soft shadow, an inset background arc, a value arc that runs
## gold -> red-orange with speed and ends in a glowing tip, tick marks, and a
## centre numeric readout. Floats over the play area.
##
## `set_max(top_speed)` once per race sets the scale; `set_value(px_per_sec)`
## each frame moves the arc. Colors come from the Palette autoload.
##
## Nothing is redrawn as the speed changes (2026-11-26, the user: a low frame
## rate on desktop; rebuilding the gauge every frame cost ~2 ms through the
## browser's WebGL). The dial is drawn on a resize, as one `VectorMesh` (its
## discs, arc and ticks were ~20 draw calls before 2026-11-30, the user: "the
## frame is dropping on phone"), the value arc (`_arc`) is drawn once at full
## sweep, also one mesh, and `ARC_SHADER` hides the part past the speed, and
## the glowing tip (`_tip`, textured rects) is moved along it.

const START_ANGLE := deg_to_rad(135.0)   # low end: down-left ...
const SWEEP := deg_to_rad(270.0)         # ... sweeping over the top to down-right
const ARC_STEPS := 48                    # points along the full sweep

## Shows the value arc from START_ANGLE to `cut` radians round from it. The
## start cap reaches a little before START_ANGLE, so angles in the half of the
## gap next to it count as just before the start.
const ARC_SHADER := """
shader_type canvas_item;
uniform vec2 centre;
uniform float start_angle;
uniform float sweep;
uniform float cut;
varying vec2 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec2 d = local - centre;
	float rel = mod(atan(d.y, d.x) - start_angle, 6.2831853);
	if (rel > sweep + 0.5 * (6.2831853 - sweep)) {
		rel -= 6.2831853;
	}
	if (rel > cut) {
		discard;
	}
}
"""

var _value: float = 0.0
var _max: float = 600.0

var _value_label: Label
var _caption: Label
var _arc: Node2D           # the value arc at full sweep, cut by ARC_SHADER
var _arc_material: ShaderMaterial
var _tip: Node2D           # the arc's glowing end (self_modulate = its colour) ...
var _tip_dot: Node2D       # ... and the white glint in it
var _dial: ArrayMesh       # the disc, the arc's well and the ticks (made in _draw)
var _arc_mesh: ArrayMesh   # the value arc (made in _draw_arc)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # never steal taps from the touch controls
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # smooth discs at any size
	var shader := Shader.new()
	shader.code = ARC_SHADER
	_arc_material = ShaderMaterial.new()
	_arc_material.shader = shader
	_arc_material.set_shader_parameter("start_angle", START_ANGLE)
	_arc_material.set_shader_parameter("sweep", SWEEP)
	_arc = Node2D.new()
	_arc.material = _arc_material
	_arc.draw.connect(_draw_arc)
	add_child(_arc)
	_tip = Node2D.new()
	_tip.draw.connect(_draw_tip)
	add_child(_tip)
	_tip_dot = Node2D.new()
	_tip_dot.draw.connect(func() -> void:
		HudStyle.draw_disc(_tip_dot, Vector2.ZERO, _width() * 0.24, Palette.TEXT_LIGHT))
	_tip.add_child(_tip_dot)

	_value_label = _make_label(Palette.TEXT)
	_value_label.text = "0"
	_caption = _make_label(Palette.TEXT_MUTED)
	_caption.text = "SPD"
	_relayout()


func _make_label(color: Color) -> Label:
	var l := Label.new()
	HudStyle.style_panel_label(l, color)   # sits on the gauge's own disc
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_relayout()
		queue_redraw()


## Everything scales with the gauge, so the HUD can size it for a phone.
func _relayout() -> void:
	if _value_label == null:
		return
	var d := minf(size.x, size.y)
	_value_label.add_theme_font_size_override("font_size", roundi(d * 0.27))
	_value_label.position = Vector2(0, size.y * 0.5 - d * 0.2)
	_value_label.size = Vector2(size.x, d * 0.3)
	_caption.add_theme_font_size_override("font_size", roundi(d * 0.11))
	_caption.position = Vector2(0, size.y * 0.5 + d * 0.12)
	_caption.size = Vector2(size.x, d * 0.14)
	_arc_material.set_shader_parameter("centre", size * 0.5)
	_arc.queue_redraw()
	_tip.queue_redraw()
	_tip_dot.queue_redraw()
	_show_value()


func set_max(top_speed: float) -> void:
	_max = maxf(top_speed, 1.0)
	_show_value()


func set_value(px_per_sec: float) -> void:
	_value = px_per_sec
	_value_label.text = "%d" % int(px_per_sec)
	_show_value()


## Cuts the arc at the current speed and puts the tip there (no redrawing).
func _show_value() -> void:
	var frac := clampf(_value / _max, 0.0, 1.0)
	var shown := frac > 0.004
	_arc.visible = shown
	_tip.visible = shown
	if not shown:
		return
	_arc_material.set_shader_parameter("cut", SWEEP * frac)
	_tip.position = size * 0.5 + Vector2.from_angle(START_ANGLE + SWEEP * frac) * _radius()
	_tip.self_modulate = _heat(frac)


## Arc colour at `t` (0 = stopped, 1 = flat out).
func _heat(t: float) -> Color:
	if t < 0.6:
		return Palette.GOLD_DEEP.lerp(Palette.GOLD, t / 0.6)
	return Palette.GOLD.lerp(Palette.POP, (t - 0.6) / 0.4)


func _width() -> float:
	return minf(size.x, size.y) / 14.0


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - _width() * 1.6


func _draw() -> void:
	var c := size * 0.5
	var d := minf(size.x, size.y)
	var width := _width()
	var r := _radius()

	# Soft shadow, the INK lip, then the cream disc inside its INK rim.
	HudStyle.draw_glow(self, c + Vector2(0, d * 0.08), d * 0.62, Color(Palette.BLACK, 0.5))
	var dial := VectorMesh.new()
	dial.circle(c + Vector2(0, HudStyle.LIP), d * 0.5, Palette.INK)
	dial.circle(c, d * 0.5, Palette.INK)
	dial.circle(c, d * 0.5 - HudStyle.OUTLINE, Palette.SURFACE)

	# Inset background arc with rounded ends.
	var well := Palette.STROKE
	dial.stroke(VectorMesh.arc_points(c, r, START_ANGLE, START_ANGLE + SWEEP, ARC_STEPS), well, width)
	dial.circle(c + Vector2.from_angle(START_ANGLE) * r, width * 0.5, well)
	dial.circle(c + Vector2.from_angle(START_ANGLE + SWEEP) * r, width * 0.5, well)

	# Tick marks just inside the arc; every third one is brighter.
	var ticks := 9
	for i in ticks + 1:
		var dir := Vector2.from_angle(START_ANGLE + SWEEP * (float(i) / float(ticks)))
		var major := i % 3 == 0
		dial.stroke(PackedVector2Array([
			c + dir * (r - width * 0.5 - (d * 0.07 if major else d * 0.045)),
			c + dir * (r - width * 0.5 - d * 0.02),
		]), Palette.TEXT_MUTED if major else Palette.STROKE_STRONG, 1.5, false, 0.4)
	_dial = dial.build()
	draw_mesh(_dial, null)


## The value arc at full sweep, its colour running along its length (the
## shader shows only up to the speed): one mesh, one draw call.
func _draw_arc() -> void:
	var c := size * 0.5
	var r := _radius()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in ARC_STEPS + 1:
		var t := float(i) / float(ARC_STEPS)
		points.append(c + Vector2.from_angle(START_ANGLE + SWEEP * t) * r)
		colors.append(_heat(t))
	var arc := VectorMesh.new()
	arc.circle(points[0], _width() * 0.5, colors[0])
	arc.stroke_colors(points, colors, _width())
	_arc_mesh = arc.build()
	_arc.draw_mesh(_arc_mesh, null)


## The tip in white (its node's self_modulate colours it) with its glow, as
## textured rects (they batch; a circle is a draw call of its own).
func _draw_tip() -> void:
	var width := _width()
	HudStyle.draw_glow(_tip, Vector2.ZERO, width * 2.4, Color(1, 1, 1, 0.6))
	HudStyle.draw_disc(_tip, Vector2.ZERO, width * 0.5, Color.WHITE)
