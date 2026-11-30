extends Area2D
## A boost pad, laid on the road by track_builder.gd: a dark plate of gold
## chevrons with a wave of light running through them in the direction of
## travel, glowing on the night asphalt. Driving over it calls the car's
## `hit_boost_pad(forward)`. The node is turned so local +x points along the road.
##
## Drawn once (2026-11-26, the user: a low frame rate on desktop; every pad
## used to rebuild its plate and chevrons each frame, on screen or not), and
## in four draw calls (2026-11-30, the user: frame drops; it was 13): the glow,
## the plate and its rim as one `VectorMesh`, the three chevrons' fills as one
## (`FILLS_SHADER` runs the wave of light through them; each chevron's vertex
## colour says which it is) and their INK outlines as one on top. Nothing runs
## per frame in script: the glow's pulse is a shader too.

const LENGTH := 92.0
const CHEVRON_DEPTH := 15.0
const CHEVRON_THICK := 9.0

## The chevrons' fills: chevron i (vertex colour red = i / 2) lights up as the
## wave passes it, gold-deep to gold-bright; the feathered edge keeps its alpha.
const FILLS_SHADER := """
shader_type canvas_item;
uniform vec4 dim : source_color;
uniform vec4 lit : source_color;
void fragment() {
	float i = COLOR.r * 2.0;
	float k = 0.5 + 0.5 * sin(TIME * 9.0 - i * 1.7);
	COLOR = vec4(mix(dim.rgb, lit.rgb, k), COLOR.a);
}
"""

## The glow under the pad, added on, breathing.
const GLOW_SHADER := """
shader_type canvas_item;
render_mode blend_add;
void fragment() {
	COLOR *= texture(TEXTURE, UV);
	COLOR.a *= 0.24 + 0.1 * sin(TIME * 6.0);
}
"""

static var _fills_material: ShaderMaterial
static var _glow_material: ShaderMaterial

var width := 64.0
var _base: ArrayMesh       # the plate and its gold rim
var _fills: ArrayMesh      # the three chevrons, white (the shader colours them)
var _outlines: ArrayMesh   # their INK outlines


## Sizes the pad for a road `road_width` px wide (it covers about 60% of it,
## centred) and gives it its trigger area.
func setup(road_width: float) -> void:
	width = clampf(road_width * 0.6, 46.0, 72.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(LENGTH, width)
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

	var glow := Sprite2D.new()
	glow.texture = HudStyle.glow()
	glow.material = _glow_shader()
	glow.scale = Vector2(LENGTH, width) * 2.0 / glow.texture.get_size()
	glow.modulate = Palette.GOLD
	glow.show_behind_parent = true
	add_child(glow)

	var rect := Rect2(-LENGTH * 0.5, -width * 0.5, LENGTH, width)
	var base := VectorMesh.new()
	base.raised(rect, 10.0, Palette.BG_RAISED, Palette.INK, 3.0, 3.0)
	base.stroke(VectorMesh.round_rect_points(rect.grow(-6.0), 6.0), Palette.GOLD_DEEP, 2.0, true)
	_base = base.build()

	var fills := VectorMesh.new()
	var outlines := VectorMesh.new()
	for i in 3:
		var pts := _chevron(i)
		fills.fill(pts, Color(i / 2.0, 0.0, 0.0, 1.0))
		outlines.stroke(pts, Palette.INK, 1.5, true)
	_fills = fills.build()
	_outlines = outlines.build()

	var fill_node := Node2D.new()   # chevrons never overlap: all fills, then all outlines
	fill_node.material = _fills_shader()
	fill_node.draw.connect(func() -> void: fill_node.draw_mesh(_fills, null))
	add_child(fill_node)
	var outline_node := Node2D.new()
	outline_node.draw.connect(func() -> void: outline_node.draw_mesh(_outlines, null))
	add_child(outline_node)
	queue_redraw()

	body_entered.connect(_on_body_entered)


func _draw() -> void:
	if _base != null:
		draw_mesh(_base, null)


## Chevron `i` (0 = the back one), pointing +x.
func _chevron(i: int) -> PackedVector2Array:
	var x := -LENGTH * 0.5 + 13.0 + i * 25.0
	var half := width * 0.5 - 10.0
	return PackedVector2Array([
		Vector2(x, -half), Vector2(x + CHEVRON_THICK, -half), Vector2(x + CHEVRON_THICK + CHEVRON_DEPTH, 0),
		Vector2(x + CHEVRON_THICK, half), Vector2(x, half), Vector2(x + CHEVRON_DEPTH, 0),
	])


## One material for every pad's fills (and one for the glows): shared, so
## pads on screen together can share state.
static func _fills_shader() -> ShaderMaterial:
	if _fills_material == null:
		var shader := Shader.new()
		shader.code = FILLS_SHADER
		_fills_material = ShaderMaterial.new()
		_fills_material.shader = shader
		_fills_material.set_shader_parameter("dim", Palette.GOLD_DEEP)
		_fills_material.set_shader_parameter("lit", Palette.GOLD_BRIGHT)
	return _fills_material


static func _glow_shader() -> ShaderMaterial:
	if _glow_material == null:
		var shader := Shader.new()
		shader.code = GLOW_SHADER
		_glow_material = ShaderMaterial.new()
		_glow_material.shader = shader
	return _glow_material


func _on_body_entered(body: Node) -> void:
	if body.has_method("hit_boost_pad"):
		body.hit_boost_pad(Vector2.RIGHT.rotated(global_rotation))
