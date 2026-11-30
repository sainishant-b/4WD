class_name VectorMesh
extends RefCounted
## Many flat shapes as ONE mesh, so a figure drawn from dozens of polygons and
## lines costs a single draw call (2026-11-30, the user: "the frame is dropping
## on phone"). The Compatibility renderer batches rects but never polygons: the
## car's body alone was ~70 draw calls a frame (each polygon one, each
## antialiased outline more), and every draw call is dear through a phone's
## WebGL. Shapes are vertex-coloured triangles, painted in the order they are
## added, and their edges are smoothed by a thin rim that fades to clear
## (`FEATHER`), since 2D has no MSAA here. Still vectors: the mesh scales
## cleanly with the camera.
##
##   var vm := VectorMesh.new()
##   vm.fill(points, Palette.POP)
##   vm.stroke(points, Palette.INK, 1.6, true)
##   mesh_instance.mesh = vm.build()     # or draw_mesh(vm.build(), null) in _draw()
##
## Build once and keep the mesh (a MeshInstance2D, or `draw_mesh` in a `_draw`
## that runs only on change); never rebuild every frame.

const FEATHER := 0.7   # px of fade outside an edge

var _verts := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()


func is_empty() -> bool:
	return _index.is_empty()


## The mesh of everything added so far (null when nothing was).
func build() -> ArrayMesh:
	if is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A filled outline (any simple polygon, either winding), its edge feathered
## outward by `feather`.
func fill(points: PackedVector2Array, color: Color, feather := FEATHER) -> void:
	var pts := _open(points)
	var tris := Geometry2D.triangulate_polygon(pts)
	if tris.is_empty():
		return
	var base := _verts.size()
	_verts.append_array(pts)
	for k in pts.size():
		_colors.append(color)
	for t in tris:
		_index.append(base + t)
	if feather > 0.0:
		_band(pts, true, 0.0, feather, color, Color(color, 0.0))


## A line `width` wide along `points` (round the shape when `closed`), both
## edges feathered.
func stroke(points: PackedVector2Array, color: Color, width: float, closed := false, feather := FEATHER) -> void:
	var pts := _open(points) if closed else points
	if pts.size() < 2:
		return
	var h := width * 0.5
	_band(pts, closed, -h, h, color, color)
	if feather > 0.0:
		_band(pts, closed, h, h + feather, color, Color(color, 0.0))
		_band(pts, closed, -h, -h - feather, color, Color(color, 0.0))


## An open line like `stroke`, its colour running along it: `colors` holds
## one per point.
func stroke_colors(points: PackedVector2Array, colors: PackedColorArray, width: float, feather := FEATHER) -> void:
	if points.size() < 2 or colors.size() != points.size():
		return
	var h := width * 0.5
	var clear := PackedColorArray()
	for c in colors:
		clear.append(Color(c, 0.0))
	_band_each(points, -h, h, colors, colors)
	if feather > 0.0:
		_band_each(points, h, h + feather, colors, clear)
		_band_each(points, -h, -h - feather, colors, clear)


func circle(centre: Vector2, radius: float, color: Color, feather := FEATHER) -> void:
	fill(circle_points(centre, radius), color, feather)


func rect(r: Rect2, color: Color, feather := 0.0) -> void:
	fill(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), color, feather)


func round_rect(r: Rect2, radius: float, color: Color, feather := FEATHER) -> void:
	fill(round_rect_points(r, radius), color, feather)


## A raised key, as `HudStyle.panel()` / `chip()` draw one: a `face` rounded
## rect in an `ink` rim `border` px wide, `lip` px at the bottom. The face may
## be see-through: the rim is a ring round it, not a plate under it.
func raised(r: Rect2, radius: float, face: Color, ink: Color, border: float, lip: float) -> void:
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5 - 0.01)
	var inner_rect := Rect2(r.position + Vector2(border, border), r.size - Vector2(border * 2.0, border + lip))
	var steps := clampi(int(rad * 0.8) + 3, 3, 12)
	var outer := round_rect_points(r, rad, steps)
	var inner := round_rect_points(inner_rect, maxf(rad - border, 1.0), steps)
	fill(inner, face, 0.0)
	frame(outer, inner, ink)
	_band(outer, true, 0.0, FEATHER, ink, Color(ink, 0.0))


## The ring between two closed outlines with the same number of points (the
## inner one inside the outer).
func frame(outer: PackedVector2Array, inner: PackedVector2Array, color: Color) -> void:
	var n := outer.size()
	if n < 3 or inner.size() != n:
		return
	var base := _verts.size()
	for k in n:
		_verts.append(outer[k])
		_colors.append(color)
		_verts.append(inner[k])
		_colors.append(color)
	for k in n:
		var p := base + k * 2
		var q := base + ((k + 1) % n) * 2
		_index.append_array(PackedInt32Array([p, p + 1, q + 1, p, q + 1, q]))


## Points round a circle, more for a bigger one.
static func circle_points(centre: Vector2, radius: float) -> PackedVector2Array:
	return arc_points(centre, radius, 0.0, TAU, clampi(int(radius * 1.2) + 10, 12, 72), false)


## Points along an arc from angle `from` to `to` (radians); `ends` keeps both
## ends (an open line), else the last is dropped (a closed loop).
static func arc_points(centre: Vector2, radius: float, from: float, to: float, steps: int, ends := true) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var count := steps + 1 if ends else steps
	for k in count:
		pts.append(centre + Vector2.from_angle(lerpf(from, to, float(k) / steps)) * radius)
	return pts


## A rounded rectangle's outline (`radius` clamped to fit), `steps` per
## corner (0: by its size).
static func round_rect_points(r: Rect2, radius: float, steps := 0) -> PackedVector2Array:
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5 - 0.01)   # sides never shrink to a point
	if rad <= 0.0:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	if steps <= 0:
		steps = clampi(int(rad * 0.8) + 3, 3, 12)
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for c in corners:
		pts.append_array(arc_points(c[0], rad, c[1], c[1] + PI * 0.5, steps))
	return pts


## `points` without a last point that repeats the first.
static func _open(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() > 2 and points[0].is_equal_approx(points[points.size() - 1]):
		var pts := points.duplicate()
		pts.remove_at(pts.size() - 1)
		return pts
	return points


## A strip between offsets `a` and `b` along the points' normals (outward on a
## closed outline), coloured `col_a` at `a` and `col_b` at `b`.
func _band(points: PackedVector2Array, closed: bool, a: float, b: float, col_a: Color, col_b: Color) -> void:
	var n := points.size()
	var normals := _normals(points, closed)
	var base := _verts.size()
	for k in n:
		_verts.append(points[k] + normals[k] * a)
		_colors.append(col_a)
		_verts.append(points[k] + normals[k] * b)
		_colors.append(col_b)
	var segments := n if closed else n - 1
	for k in segments:
		var p := base + k * 2
		var q := base + ((k + 1) % n) * 2
		_index.append_array(PackedInt32Array([p, p + 1, q + 1, p, q + 1, q]))


## `_band` along an open line with a colour per point at each offset.
func _band_each(points: PackedVector2Array, a: float, b: float, cols_a: PackedColorArray, cols_b: PackedColorArray) -> void:
	var n := points.size()
	var normals := _normals(points, false)
	var base := _verts.size()
	for k in n:
		_verts.append(points[k] + normals[k] * a)
		_colors.append(cols_a[k])
		_verts.append(points[k] + normals[k] * b)
		_colors.append(cols_b[k])
	for k in n - 1:
		var p := base + k * 2
		var q := p + 2
		_index.append_array(PackedInt32Array([p, p + 1, q + 1, p, q + 1, q]))


## Per-point miter normals: outward on a closed outline (either winding), the
## right-hand side of an open line; a corner's grows so a band keeps its width
## (capped, so a sharp point does not spike).
static func _normals(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var n := points.size()
	var side := 1.0
	if closed:
		var area := 0.0
		for k in n:
			area += points[k].cross(points[(k + 1) % n])
		side = 1.0 if area > 0.0 else -1.0
	var out := PackedVector2Array()
	out.resize(n)
	for k in n:
		var has_in := closed or k > 0
		var has_out := closed or k < n - 1
		var d_out := (points[(k + 1) % n] - points[k]).normalized() if has_out else Vector2.ZERO
		var d_in := (points[k] - points[(k - 1 + n) % n]).normalized() if has_in else d_out
		if not has_out:
			d_out = d_in
		var n_in := Vector2(d_in.y, -d_in.x)
		var n_out := Vector2(d_out.y, -d_out.x)
		var m := n_in + n_out
		m = n_in if m.length_squared() < 1e-6 else m.normalized()
		out[k] = m * side / maxf(m.dot(n_in), 0.4)
	return out
