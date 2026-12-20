class_name Pen
extends RefCounted
## Immediate drawing with the same habits as an HTML canvas: save, restore, translate, rotate, scale, alpha.
## Shapes go straight to the RenderingServer. A new canvas item starts only when the clip or shader changes.
## Shapes that come back every frame are kept as meshes, which is what makes a crowded fight cheap on a phone.

const CAP := 6
## Meshes kept before starting over.
const KEEP := 600

var alpha := 1.0
var dash := 0.0
var gap := 0.0
var sharp := 1.0
var font: Font
var body_font: Font

var _root: RID
var _items: Array[RID] = []
var _used := 0
var _ci: RID
var _xf := Transform2D.IDENTITY
var _moved := false
## Saved states, kept in place so a save makes no new array.
var _depth := 0
var _saved_xf: Array[Transform2D] = []
var _saved_alpha := PackedFloat64Array()
var _saved_clipped: Array[bool] = []
var _saved_clip: Array[Rect2] = []
var _clip := Rect2()
var _clipped := false
var _material := RID()
## How each open layer is set up, so a layer only starts when the look really changes.
var _looks: Array[RID] = []
var _cut_on: Array[bool] = []
var _cuts: Array[Rect2] = []
## The shader or the clip may have changed since the last thing drawn.
var _dirty := true
var _tones := {}
var _circle := PackedVector2Array()
var _arcs := {}
var _blank := PackedVector2Array()
var _glow: Texture2D
var _dot: ImageTexture
var _fans := {}
## Triangles for strip() and quads(), by point count.
var _strips := {}
var _quad_index := {}
var _meshes := {}
var _round := RID()
var _kept: Array[RID] = []
## Shaders the game let go of (toys.gd drop_toon). A pooled layer may still name one, and changing a layer away
## from a freed shader reads it (an engine error per layer, a burst of them at every rest). They stay alive until
## two pictures later, when no layer names them any more: finish() leaves idle layers with no shader.
var _dying: Array[Material] = []
## How many layers the last picture used (finish).
var _was_used := 0
var _dying_old: Array[Material] = []
## Meshes kept for good under the caller's key: shapes that are drawn again and again.
var _shapes := {}
const _NONE := RID()
## Soft edges. The web build draws through WebGL, where msaa_2d does nothing, so a shape made of plain triangles shows
## stair steps on every curve. Filled shapes, outlines and rings carry their own edge instead: a band one screen pixel
## wide, centred on the outline, that fades from the shape's colour to nothing. The shape looks the same size.
## Pixels of the band, and the steps its width is kept in (8 to a doubling), so a shape that grows or shrinks on
## screen reuses a few meshes.
const FEATHER := 1.0
const _STEPS := 11.5416
## Discs and ovals by edge width as a share of each radius.
var _soft_rounds := {}
## Rings by thickness and edge width.
var _soft_rings := {}
## The last _pixel(), for the transform and sharpness it was worked out for.
var _pixel_xf := Transform2D()
var _pixel_sharp := 0.0
var _pixel_size := 1.0
## Triangles of a capsule and its soft edge, by point count.
var _soft_index := {}
## Shapes drawn with a soft edge that are not meshes: [points, triangles] by the shape, its size and the pixel.
var _soft_geo := {}
## kept_shape() meshes: by the caller's key, then by the width step of their soft edge.
var _soft_shapes := {}
## The width step of the last _pixel().
var _pixel_step := 0


func _init(root: RID) -> void:
	_root = root
	for i in 49:
		_circle.append(Vector2.from_angle(TAU * i / 48.0))
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = ramp
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(.5, .5)
	disc.fill_to = Vector2(1, .5)
	disc.width = 128
	disc.height = 128
	_glow = disc
	_round = _build(_fan(48), _circle.slice(0, 48))
	var image := Image.create(64, 64, false, Image.FORMAT_LA8)
	for y in 64:
		for x in 64:
			image.set_pixel(x, y, Color(1, 1, 1, clampf(30.5 - Vector2(x - 31.5, y - 31.5).length(), 0, 1)))
	image.generate_mipmaps()
	_dot = ImageTexture.create_from_image(image)


func free_items() -> void:
	for rid in _items:
		RenderingServer.free_rid(rid)
	_items.clear()
	_looks.clear()
	_cut_on.clear()
	_cuts.clear()
	_used = 0
	_was_used = 0
	_forget()
	for rid in _kept:
		RenderingServer.free_rid(rid)
	_kept.clear()
	for key in _shapes:
		RenderingServer.free_rid(_shapes[key])
	_shapes.clear()
	for bank in [_soft_rounds, _soft_rings]:
		for key in bank:
			RenderingServer.free_rid(bank[key])
		bank.clear()
	for key in _soft_shapes:
		for q in _soft_shapes[key]:
			RenderingServer.free_rid(_soft_shapes[key][q])
	_soft_shapes.clear()
	RenderingServer.free_rid(_round)


func _forget() -> void:
	for key in _meshes:
		RenderingServer.free_rid(_meshes[key])
	_meshes.clear()


func _build(index: PackedInt32Array, points: PackedVector2Array, colors := PackedColorArray()) -> RID:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	if colors.size():
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := RenderingServer.mesh_create()
	RenderingServer.mesh_add_surface_from_arrays(mesh, RenderingServer.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Triangles for a closed shape that bulges outward everywhere.
func _fan(n: int) -> PackedInt32Array:
	if not _fans.has(n):
		var index := PackedInt32Array()
		index.resize((n - 2) * 3)
		for i in n - 2:
			index[i * 3 + 1] = i + 1
			index[i * 3 + 2] = i + 2
		_fans[n] = index
	return _fans[n]


## Triangles between two outlines of the same length, stored one after the other.
func _band(n: int, closed: bool) -> PackedInt32Array:
	var index := PackedInt32Array()
	for i in n if closed else n - 1:
		var j := (i + 1) % n
		index.append_array([i, j, n + j, i, n + j, n + i])
	return index


## Units of the current space in one screen pixel.
func _pixel() -> float:
	if _xf != _pixel_xf or sharp != _pixel_sharp:
		_pixel_xf = _xf
		_pixel_sharp = sharp
		_pixel_size = FEATHER / maxf((_xf.x.length() + _xf.y.length()) * .5 * sharp, .001)
		_pixel_step = _step(_pixel_size)
	return _pixel_size


## The step a width falls in, and the width of a step.
static func _step(f: float) -> int:
	return roundi(log(maxf(f, 1e-6)) * _STEPS)


static func _width(q: int) -> float:
	return exp(q / _STEPS)


## For each point of a closed outline, the way out of the shape, one unit from the outline at the sides and mitred at
## corners. A point repeated takes the corner made by the points either side of it.
static func _outward(points: PackedVector2Array) -> PackedVector2Array:
	var n := points.size()
	var out := PackedVector2Array()
	out.resize(n)
	var area := 0.0
	for i in n:
		area += points[i - 1].cross(points[i])
	var turn := 1.0 if area >= 0 else -1.0
	# The way out of each side, from point i to the next. A side of no length takes the one before it.
	var sides := PackedVector2Array()
	sides.resize(n)
	var last := Vector2.ZERO
	for i in range(n - 1, -1, -1):
		var e := points[(i + 1) % n] - points[i]
		if e.length_squared() > 1e-10:
			last = e.normalized().orthogonal() * turn
			break
	for i in n:
		var e := points[(i + 1) % n] - points[i]
		if e.length_squared() > 1e-10:
			last = e.normalized().orthogonal() * turn
		sides[i] = last
	for i in n:
		var a := sides[i - 1]
		var mid := (a + sides[i]).normalized()
		out[i] = a if mid == Vector2.ZERO else mid / maxf(mid.dot(a), .5)
	return out


## index moved to the ring of points that starts at ring * n.
static func _shift(index: PackedInt32Array, by: int) -> PackedInt32Array:
	var out := index.duplicate()
	for i in out.size():
		out[i] += by
	return out


## A filled outline as one white mesh with a soft edge f wide: index cuts the solid part, which stops f / 2 inside the
## outline, and a band fades it out to f / 2 outside.
func _soft_fill(points: PackedVector2Array, index: PackedInt32Array, f: float) -> RID:
	var o := _soft_fill_parts(points, index, f)
	return _build(o[0], o[1], o[2])


## What _soft_fill builds, as [triangles, points, colours].
func _soft_fill_parts(points: PackedVector2Array, index: PackedInt32Array, f: float) -> Array:
	var n := points.size()
	var way := _outward(points)
	var all := PackedVector2Array()
	all.resize(n * 2)
	var colors := PackedColorArray()
	colors.resize(n * 2)
	for i in n:
		all[i] = points[i] - way[i] * f / 2
		all[n + i] = points[i] + way[i] * f / 2
		colors[i] = Color.WHITE
		colors[n + i] = Color(1, 1, 1, 0)
	var tris := index.duplicate()
	tris.append_array(_band(n, true))
	return [tris, all, colors]


## The band between two outlines with as many points each, outer first, with a soft edge on both sides. thick is how far
## apart they are, so a band thinner than a pixel keeps a solid middle.
func _soft_band(outer: PackedVector2Array, inner: PackedVector2Array, f: float, thick: float) -> RID:
	var n := outer.size()
	var h := minf(f / 2, thick * .35)
	var wo := _outward(outer)
	var wi := _outward(inner)
	var all := PackedVector2Array()
	all.resize(n * 4)
	var colors := PackedColorArray()
	colors.resize(n * 4)
	for i in n:
		all[i] = outer[i] + wo[i] * f / 2
		all[n + i] = outer[i] - wo[i] * h
		all[n * 2 + i] = inner[i] + wi[i] * h
		all[n * 3 + i] = inner[i] - wi[i] * f / 2
		colors[i] = Color(1, 1, 1, 0)
		colors[n + i] = Color.WHITE
		colors[n * 2 + i] = Color.WHITE
		colors[n * 3 + i] = Color(1, 1, 1, 0)
	var band := _band(n, true)
	var tris := band.duplicate()
	tris.append_array(_shift(band, n))
	tris.append_array(_shift(band, n * 2))
	return _build(tris, all, colors)


## A unit circle stretched to radii a and b, with a soft edge one pixel wide at that size.
func _round_mesh(a: float, b: float) -> RID:
	var f := _pixel()
	var qa := _step(minf(f / a, .5))
	var qb := qa if a == b else _step(minf(f / b, .5))
	var key := Vector2i(qa, qb)
	var mesh: RID = _soft_rounds.get(key, _NONE)
	if mesh.is_valid():
		return mesh
	var fa := _width(qa)
	var fb := _width(qb)
	var all := PackedVector2Array()
	all.resize(96)
	var colors := PackedColorArray()
	colors.resize(96)
	for i in 48:
		var c := _circle[i]
		# Out along the stretched circle's own normal, half a pixel each way.
		var way := Vector2(c.x * fa, c.y * fb).normalized()
		var step := Vector2(way.x * fa, way.y * fb) / 2
		all[i] = c - step
		all[48 + i] = c + step
		colors[i] = Color.WHITE
		colors[48 + i] = Color(1, 1, 1, 0)
	var tris := _fan(48).duplicate()
	tris.append_array(_band(48, true))
	mesh = _build(tris, all, colors)
	_soft_rounds[key] = mesh
	return mesh


func _mesh(mesh: RID, at: Transform2D, color: Variant) -> void:
	_sync()
	RenderingServer.canvas_item_add_mesh(_ci, mesh, at, tone(color))


func begin(origin: Vector2) -> void:
	if _meshes.size() > KEEP:
		_forget()
	if _box_rows.size() > KEEP:
		for key in _box_rows:
			RenderingServer.free_rid(_box_rows[key])
		_box_rows.clear()
	if _soft_geo.size() > KEEP:
		_soft_geo.clear()
	for bank in [_soft_rounds, _soft_rings]:
		if bank.size() > KEEP:
			for key in bank:
				RenderingServer.free_rid(bank[key])
			bank.clear()
	_used = 0
	_multi_used = 0
	_depth = 0
	_xf = Transform2D(0, origin)
	alpha = 1.0
	_clipped = false
	_material = RID()
	_dirty = true


func finish() -> void:
	# Layers past the last picture's are already empty and have no shader: only the ones it used and this one did
	# not are cleared. The pool grows to the busiest picture (hundreds of layers late in a run).
	for i in range(_used, maxi(_used, _was_used)):
		RenderingServer.canvas_item_clear(_items[i])
		if _looks[i] != RID():
			RenderingServer.canvas_item_set_material(_items[i], RID())
			_looks[i] = RID()
	_was_used = _used
	_dying_old = _dying
	_dying = []


## Keeps a shader the game is done with alive until no layer can name it (see _dying).
func let_go(look: Material) -> void:
	if look:
		_dying.append(look)


## Called before anything is drawn. A new layer only starts when the shader or the clip really changed since the
## last thing drawn; switching away and back with nothing drawn in between keeps the layer.
func _open() -> void:
	_dirty = false
	if _used > 0:
		var at := _used - 1
		if _looks[at] == _material and _cut_on[at] == _clipped and (not _clipped or _cuts[at] == _clip):
			return
	if _used == _items.size():
		var rid := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(rid, _root)
		RenderingServer.canvas_item_set_draw_index(rid, _used)
		RenderingServer.canvas_item_set_default_texture_filter(rid, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
		RenderingServer.canvas_item_set_clip(rid, false)
		_items.append(rid)
		_looks.append(RID())
		_cut_on.append(false)
		_cuts.append(Rect2())
	_ci = _items[_used]
	_used += 1
	RenderingServer.canvas_item_clear(_ci)
	_set_look(_used - 1)
	_moved = true


func _same(at: int) -> bool:
	return _looks[at] == _material and _cut_on[at] == _clipped and (not _clipped or _cuts[at] == _clip)


func _set_look(at: int) -> void:
	var rid := _items[at]
	if _looks[at] != _material:
		RenderingServer.canvas_item_set_material(rid, _material)
		_looks[at] = _material
	# Set the clip every time: clearing a canvas item does not keep it.
	RenderingServer.canvas_item_set_clip(rid, _clipped)
	RenderingServer.canvas_item_set_custom_rect(rid, _clipped, _clip)
	_cut_on[at] = _clipped
	_cuts[at] = _clip


func _sync() -> void:
	if _dirty:
		_open()
	if _moved:
		RenderingServer.canvas_item_add_set_transform(_ci, _xf)
		_moved = false


func tone(value: Variant) -> Color:
	var shade: Color
	if value is Color:
		shade = value
	elif _tones.has(value):
		shade = _tones[value]
	else:
		shade = Color.html(value)
		_tones[value] = shade
	shade.a *= alpha
	return shade


func save() -> void:
	if _depth == _saved_xf.size():
		_saved_xf.append(_xf)
		_saved_alpha.append(alpha)
		_saved_clipped.append(_clipped)
		_saved_clip.append(_clip)
	else:
		_saved_xf[_depth] = _xf
		_saved_alpha[_depth] = alpha
		_saved_clipped[_depth] = _clipped
		_saved_clip[_depth] = _clip
	_depth += 1


func restore() -> void:
	# One restore too many leaves everything as it is, as popping an empty list always did.
	if _depth <= 0:
		return
	_depth -= 1
	var xf := _saved_xf[_depth]
	if xf != _xf:
		_xf = xf
		_moved = true
	alpha = _saved_alpha[_depth]
	var clipped := _saved_clipped[_depth]
	if _clipped != clipped or (_clipped and _clip != _saved_clip[_depth]):
		_clipped = clipped
		_clip = _saved_clip[_depth]
		_dirty = true


func translate(x: float, y: float) -> void:
	_xf = _xf.translated_local(Vector2(x, y))
	_moved = true


func rotate(a: float) -> void:
	_xf = _xf.rotated_local(a)
	_moved = true


func scale(x: float, y: float) -> void:
	_xf = _xf.scaled_local(Vector2(x, y))
	_moved = true


## Only for unrotated space. The previous clip comes back with restore().
func clip(x: float, y: float, w: float, h: float) -> void:
	var area := _xf * Rect2(x, y, w, h)
	_clip = _clip.intersection(area) if _clipped else area
	_clipped = true
	_dirty = true


func shader(material: RID) -> void:
	_material = material
	_dirty = true


func rect(x: float, y: float, w: float, h: float, color: Variant) -> void:
	_sync()
	RenderingServer.canvas_item_add_rect(_ci, Rect2(x, y, w, h), tone(color))


func fade_rect(x: float, y: float, w: float, h: float, top: Variant, bottom: Variant) -> void:
	_sync()
	var a := tone(top)
	var b := tone(bottom)
	RenderingServer.canvas_item_add_triangle_array(_ci, PackedInt32Array([0, 1, 2, 0, 2, 3]),
		PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), PackedColorArray([a, a, b, b]))


## Like fade_rect, but from the left edge to the right.
func side_fade(x: float, y: float, w: float, h: float, left: Variant, right: Variant) -> void:
	_sync()
	var a := tone(left)
	var b := tone(right)
	RenderingServer.canvas_item_add_triangle_array(_ci, PackedInt32Array([0, 1, 2, 0, 2, 3]),
		PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), PackedColorArray([a, b, b, a]))


func _corner(steps: int) -> PackedVector2Array:
	if not _arcs.has(steps):
		var arc := PackedVector2Array()
		for side in 4:
			for i in steps + 1:
				arc.append(Vector2.from_angle(PI + (side + float(i) / steps) * PI / 2))
		_arcs[steps] = arc
	return _arcs[steps]


func round_shape(x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	r = minf(r, minf(w, h) / 2)
	if r < .75:
		return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])
	var steps := 3 if r < 4 else 5 if r < 11 else 7
	var arc := _corner(steps)
	var out := PackedVector2Array()
	out.resize(arc.size())
	var n := steps + 1
	for i in arc.size():
		var side := i / n
		out[i] = Vector2(x + r if side == 0 or side == 3 else x + w - r, y + r if side < 2 else y + h - r) + arc[i] * r
	return out


## The same corner count as another outline, whatever the radius.
func _round_like(count: int, x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	r = minf(r, minf(w, h) / 2)
	var out := PackedVector2Array()
	var n := count / 4
	for q in _corner(n - 1):
		var side := out.size() / n
		out.append(Vector2(x + r if side == 0 or side == 3 else x + w - r, y + r if side < 2 else y + h - r) + q * r)
	return out


func box(x: float, y: float, w: float, h: float, r: float, fill: Variant = null, edge: Variant = null, thick := 1.0) -> void:
	if w <= 0 or h <= 0:
		return
	if r < .75 and edge == null:
		rect(x, y, w, h, fill)
		return
	# Bars that slide reuse a handful of widths.
	w = snappedf(w, .25)
	h = snappedf(h, .25)
	if w <= 0 or h <= 0:
		return
	var at := Transform2D(0, Vector2(x, y))
	# The soft edge's width in steps: the fourth number of a fill's key is below -900, of an outline's above 500.
	var px := _pixel()
	var q := _pixel_step if px <= minf(w, h) * .5 else _step(minf(w, h) * .5)
	if fill != null:
		var key := Vector4(w, h, r, -1000 - q)
		var mesh: RID = _meshes.get(key, _NONE)
		if not mesh.is_valid():
			var points := round_shape(0, 0, w, h, r)
			mesh = _soft_fill(points, _fan(points.size()), _width(q))
			_meshes[key] = mesh
		_mesh(mesh, at, fill)
	if edge != null:
		var key := Vector4(w, h, r, thick + 512 * (q + 64))
		if not _meshes.has(key):
			var t := thick / 2
			# Both outlines need the same corners, so a nearly square corner keeps a hint of a curve.
			var points := round_shape(-t, -t, w + thick, h + thick, maxf(r, .75) + t)
			var inner := _round_like(points.size(), t, t, w - thick, h - thick, maxf(0, r - t))
			_meshes[key] = _soft_band(points, inner, _width(q), thick)
		_mesh(_meshes[key], at, edge)


## count of box(x, y, w, h, r, fill), each step further right, as one mesh. Every mesh is a draw call of its own, so
## a boss's life bar of 39 segments took 78 of them; a row is one. The same shapes with the same soft edge.
var _box_rows := {}


func box_row(x: float, y: float, w: float, h: float, r: float, count: int, step: float, fill: Variant) -> void:
	if count <= 0 or w <= 0 or h <= 0:
		return
	if count == 1 or r < .75:
		for i in count:
			box(x + i * step, y, w, h, r, fill)
		return
	w = snappedf(w, .25)
	h = snappedf(h, .25)
	if w <= 0 or h <= 0:
		return
	var px := _pixel()
	var q := _pixel_step if px <= minf(w, h) * .5 else _step(minf(w, h) * .5)
	var key := "%s %s %s %s %d %s" % [w, h, r, q, count, step]
	var mesh: RID = _box_rows.get(key, _NONE)
	if not mesh.is_valid():
		var points := round_shape(0, 0, w, h, r)
		var one := _soft_fill_parts(points, _fan(points.size()), _width(q))
		var tris := PackedInt32Array()
		var all := PackedVector2Array()
		var colors := PackedColorArray()
		var part: PackedVector2Array = one[1]
		for i in count:
			var base := all.size()
			for v in part:
				all.append(v + Vector2(i * step, 0))
			colors.append_array(one[2])
			for t: int in one[0]:
				tris.append(base + t)
		mesh = _build(tris, all, colors)
		_box_rows[key] = mesh
	_mesh(mesh, Transform2D(0, Vector2(x, y)), fill)


## A shape that bulges outward everywhere, with a soft edge one pixel wide.
func convex(points: PackedVector2Array, color: Variant) -> void:
	_sync()
	var n := points.size()
	if n < 3:
		return
	if n <= 4:
		# Primitives batch with each other and a triangle list does not, so a quad stays primitives. Sparks under
		# about 12 pixels across show no steps and stay a single one, as cheap as before.
		var px := _pixel()
		if points[0].distance_squared_to(points[n >> 1]) < 144 * px * px:
			RenderingServer.canvas_item_add_primitive(_ci, points, PackedColorArray([tone(color)]), PackedVector2Array(), RID())
			return
		var half := px / 2
		var way := _outward(points)
		var c := tone(color)
		var clear := Color(c, 0)
		var inner := PackedVector2Array()
		var outer := PackedVector2Array()
		inner.resize(n)
		outer.resize(n)
		for i in n:
			inner[i] = points[i] - way[i] * half
			outer[i] = points[i] + way[i] * half
		RenderingServer.canvas_item_add_primitive(_ci, inner, PackedColorArray([c]), PackedVector2Array(), RID())
		var shade := PackedColorArray([c, c, clear, clear])
		for i in n:
			var j := (i + 1) % n
			RenderingServer.canvas_item_add_primitive(_ci, PackedVector2Array([inner[i], inner[j], outer[j], outer[i]]), shade, PackedVector2Array(), RID())
		return
	_soft_once(points, true, color)


## A shape that is not kept as a mesh, with a soft edge. Its points and triangles are worked out once and kept by the
## points themselves (hashed natively, so a shape drawn again unchanged costs a lookup) and the pixel size.
## convex: it bulges outward everywhere and is cut as a fan; otherwise it is triangulated, and nothing is drawn when
## that fails.
func _soft_once(points: PackedVector2Array, convex: bool, color: Variant) -> void:
	var n := points.size()
	var px := _pixel()
	var key := Vector3i(hash(points), n, _pixel_step)
	var geo: Array = _soft_geo.get(key, [])
	if geo.is_empty():
		var index: PackedInt32Array
		if convex:
			index = _fan(n).duplicate()
		else:
			index = Geometry2D.triangulate_polygon(points)
			if index.is_empty():
				return
		index.append_array(_band(n, true))
		var way := _outward(points)
		var all := PackedVector2Array()
		all.resize(n * 2)
		for i in n:
			var d := way[i] * px / 2
			all[i] = points[i] - d
			all[n + i] = points[i] + d
		geo = [all, index]
		_soft_geo[key] = geo
	_sync()
	RenderingServer.canvas_item_add_triangle_array(_ci, geo[1], geo[0], _soft_colors(tone(color), n))


## n points in colour c, then n in c with nothing of it showing.
static func _soft_colors(c: Color, n: int) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(n * 2)
	colors.fill(c)
	c.a = 0
	for i in range(n, n * 2):
		colors[i] = c
	return colors


func points_of(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(flat.size() / 2)
	for i in out.size():
		out[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
	return out


## Filled shape from a flat list: x, y, x, y.
func poly(flat: Array, color: Variant) -> void:
	shape(points_of(flat), color)


func shape(points: PackedVector2Array, color: Variant) -> void:
	# A triangle or a simple four-sided shape is one primitive, which costs the renderer far less than a triangle list.
	var n := points.size()
	if n == 3 or n == 4:
		var start := _fan_start(points)
		if start >= 0:
			_sync()
			if start:
				points = points.slice(start) + points.slice(0, start)
			RenderingServer.canvas_item_add_primitive(_ci, points, PackedColorArray([tone(color)]), PackedVector2Array(), RID())
			return
	# Bigger outlines (marks, seals, icons drawn in code) get the soft edge; small marks stay one primitive.
	_soft_once(points, false, color)


## Where a fan of triangles can start so it covers exactly the shape: 0 when it bulges outward everywhere, the dent
## when one corner of four points inward, -1 when it is flat or crosses itself.
static func _fan_start(points: PackedVector2Array) -> int:
	var n := points.size()
	var outward := 0
	var dent := -1
	for i in n:
		var a := points[i - 1]
		var b := points[i]
		var c := points[(i + 1) % n]
		var turn := (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
		if turn == 0:
			return -1
		if turn > 0:
			outward += 1
	if outward == 0 or outward == n:
		return 0
	if n == 3 or outward == 2:
		return -1
	for i in n:
		var a := points[i - 1]
		var b := points[i]
		var c := points[(i + 1) % n]
		var turn := (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
		if (turn > 0) == (outward == 1):
			dent = i
	return dent


## A filled shape that comes back again and again, kept as a mesh under key and placed with at.
## Its soft edge is a pixel wide at the size it is drawn, so a mesh is kept for each width step it meets.
func kept_shape(key: Variant, points: Variant, at: Transform2D, color: Variant) -> void:
	var q := _step(_pixel() / maxf((at.x.length() + at.y.length()) * .5, .0001))
	var sizes: Dictionary = _soft_shapes.get(key, {})
	var mesh: RID = sizes.get(q, _NONE)
	if not mesh.is_valid():
		points = PackedVector2Array(points)
		var index := Geometry2D.triangulate_polygon(points)
		if index.is_empty():
			return
		mesh = _soft_fill(points, index, _width(q))
		sizes[q] = mesh
		_soft_shapes[key] = sizes
	_mesh(mesh, at, color)


## A mesh made by the caller and kept under key, or an empty RID the first time.
func kept_mesh(key: Variant) -> RID:
	return _shapes.get(key, RID())


func keep_mesh(key: Variant, index: PackedInt32Array, points: PackedVector2Array, colors := PackedColorArray()) -> RID:
	var mesh := _build(index, points, colors)
	_shapes[key] = mesh
	return mesh


## A kept mesh with its own vertex colours times modulate, which the pen alpha does not touch, like strip().
func mesh_raw(mesh: RID, at: Transform2D, modulate: Color) -> void:
	_sync()
	RenderingServer.canvas_item_add_mesh(_ci, mesh, at, modulate)


## Copies of a kept mesh, each like mesh_raw(mesh, at[i], modulate[i]), in one draw call (a multimesh). The shadows
## under the gems on the floor were a draw call each. Reused frame to frame; begin() hands them out again.
var _multis: Array[RID] = []
var _multi_used := 0


func mesh_raw_many(mesh: RID, at: Array[Transform2D], modulate: Array[Color]) -> void:
	var n := at.size()
	if n == 0:
		return
	if n == 1:
		mesh_raw(mesh, at[0], modulate[0])
		return
	_sync()
	if _multi_used == _multis.size():
		_multis.append(RenderingServer.multimesh_create())
	var mm := _multis[_multi_used]
	_multi_used += 1
	if RenderingServer.multimesh_get_instance_count(mm) != n:
		RenderingServer.multimesh_allocate_data(mm, n, RenderingServer.MULTIMESH_TRANSFORM_2D, true)
	RenderingServer.multimesh_set_mesh(mm, mesh)
	for i in n:
		RenderingServer.multimesh_instance_set_transform_2d(mm, i, at[i])
		RenderingServer.multimesh_instance_set_color(mm, i, modulate[i])
	RenderingServer.canvas_item_add_multimesh(_ci, mm)


func shaded(points: PackedVector2Array, colors: PackedColorArray) -> void:
	var index := Geometry2D.triangulate_polygon(points)
	if index.is_empty():
		return
	_sync()
	RenderingServer.canvas_item_add_triangle_array(_ci, index, points, colors)


## A band of triangles from points that alternate between its two edges, with a colour at every point.
## Cheaper than shaded() because nothing has to be triangulated.
func strip(points: PackedVector2Array, colors: PackedColorArray) -> void:
	_sync()
	var n := points.size()
	if not _strips.has(n):
		var index := PackedInt32Array()
		for i in range(0, n - 2, 2):
			index.append_array([i, i + 1, i + 2, i + 1, i + 3, i + 2])
		_strips[n] = index
	RenderingServer.canvas_item_add_triangle_array(_ci, _strips[n], points, colors)


func stroke(points: PackedVector2Array, color: Variant, w: float, closed := false) -> void:
	_sync()
	if closed:
		# Start in the middle of a side so the seam is never on a corner.
		var loop := PackedVector2Array([(points[points.size() - 1] + points[0]) / 2])
		loop.append_array(points)
		loop.append(loop[0])
		points = loop
	RenderingServer.canvas_item_add_polyline(_ci, points, PackedColorArray([tone(color)]), w)


## Round ends, like the rest of the game's lines.
func line(x: float, y: float, a: float, b: float, color: Variant, w := 1.0) -> void:
	var from := Vector2(x, y)
	var to := Vector2(a, b)
	var way := (to - from).normalized()
	if dash > 0:
		_sync()
		var marks := PackedVector2Array()
		var at := 0.0
		var total := from.distance_to(to)
		while at < total:
			marks.append(from + way * (at - w / 2))
			marks.append(from + way * (minf(total, at + dash) + w / 2))
			at += dash + gap
		if marks.size():
			RenderingServer.canvas_item_add_multiline(_ci, marks, PackedColorArray([tone(color)]), w)
		return
	if way == Vector2.ZERO:
		return
	if w <= 3:
		_sync()
		RenderingServer.canvas_item_add_line(_ci, from - way * w / 2, to + way * w / 2, tone(color), w)
		return
	# The capsule's points lie on two half circles, so the way out of each is known without working it out.
	_sync()
	var r := w / 2
	var half := _pixel() / 2
	var base := way.angle()
	var all := PackedVector2Array()
	all.resize(CAP * 4 + 4)
	var m := CAP * 2 + 2
	for i in CAP + 1:
		var d := Vector2.from_angle(base - PI / 2 + PI * i / CAP)
		all[i] = to + d * (r - half)
		all[m + i] = to + d * (r + half)
		d = -d
		all[CAP + 1 + i] = from + d * (r - half)
		all[m + CAP + 1 + i] = from + d * (r + half)
	var c := tone(color)
	if not _soft_index.has(m):
		var tris := _fan(m).duplicate()
		tris.append_array(_band(m, true))
		_soft_index[m] = tris
	RenderingServer.canvas_item_add_triangle_array(_ci, _soft_index[m], all, _soft_colors(c, m))


## Where line() puts a thin line's ends, for lines that never move: empty when there is nothing to draw.
func line_ends(x: float, y: float, a: float, b: float, w: float) -> Array:
	var from := Vector2(x, y)
	var to := Vector2(a, b)
	var way := (to - from).normalized()
	if way == Vector2.ZERO:
		return []
	return [from - way * w / 2, to + way * w / 2]


## A thin line between ends from line_ends.
func line_raw(from: Vector2, to: Vector2, color: Variant, w: float) -> void:
	_sync()
	RenderingServer.canvas_item_add_line(_ci, from, to, tone(color), w)


func capsule(from: Vector2, to: Vector2, r: float) -> PackedVector2Array:
	var base := (to - from).angle()
	var out := PackedVector2Array()
	for i in CAP + 1:
		out.append(to + Vector2.from_angle(base - PI / 2 + PI * i / CAP) * r)
	for i in CAP + 1:
		out.append(from + Vector2.from_angle(base + PI / 2 + PI * i / CAP) * r)
	return out


func disc(x: float, y: float, r: float, color: Variant) -> void:
	if r <= 9:
		# Small dots share one picture, so any number of them is a single draw.
		_sync()
		var d := r * 32 / 30
		RenderingServer.canvas_item_add_texture_rect(_ci, Rect2(x - d, y - d, d * 2, d * 2), _dot.get_rid(), false, tone(color))
		return
	_mesh(_round_mesh(r, r), Transform2D(Vector2(r, 0), Vector2(0, r), Vector2(x, y)), color)


func oval(x: float, y: float, a: float, b: float, color: Variant) -> void:
	a = absf(a)
	b = absf(b)
	if a == 0 or b == 0:
		return
	_mesh(_round_mesh(a, b), Transform2D(Vector2(a, 0), Vector2(0, b), Vector2(x, y)), color)


## w 0 fills the disc. k is how much of the circle is drawn, clockwise from the top.
func ring(x: float, y: float, r: float, color: Variant, w := 0.0, k := 1.0) -> void:
	if r <= 0:
		return
	if w <= 0:
		disc(x, y, r, color)
	elif k < 1:
		arc(x, y, r, -PI / 2, -PI / 2 + TAU * k, color, w)
	elif dash > 0:
		_sync()
		var marks := PackedVector2Array()
		var n := int(TAU * r / (dash + gap))
		for i in n:
			var a := TAU * i / n
			marks.append(Vector2(x, y) + Vector2.from_angle(a - w / 2 / r) * r)
			marks.append(Vector2(x, y) + Vector2.from_angle(a + (dash + w / 2) / r) * r)
		RenderingServer.canvas_item_add_multiline(_ci, marks, PackedColorArray([tone(color)]), w)
	else:
		# Thickness as a share of the radius, so a growing ring reuses a few meshes.
		var share := clampi(roundi(w / r * 200), 1, 400)
		var q := _step(minf(_pixel() / r, .5))
		var key := Vector2i(share, q)
		var mesh: RID = _soft_rings.get(key, _NONE)
		if not mesh.is_valid():
			var half := share / 400.0
			var outer := PackedVector2Array()
			var inner := PackedVector2Array()
			for i in 48:
				outer.append(_circle[i] * (1 + half))
				inner.append(_circle[i] * maxf(0, 1 - half))
			mesh = _soft_band(outer, inner, _width(q), minf(half * 2, 1 + half))
			_soft_rings[key] = mesh
		_mesh(mesh, Transform2D(Vector2(r, 0), Vector2(0, r), Vector2(x, y)), color)


func arc(x: float, y: float, r: float, from: float, to: float, color: Variant, w: float) -> void:
	var turn := snappedf(to - from, .02)
	if absf(turn) < .01:
		return
	r = snappedf(r, .25)
	w = snappedf(w, .25)
	var q := _step(minf(_pixel(), w * .5))
	var key := Vector4(turn, r, -w, q)
	if not _meshes.has(key):
		# One outline for the whole bar, so see-through arcs never double at the ends.
		var n := maxi(2, ceili(absf(turn) * 8))
		var out := PackedVector2Array()
		for i in n + 1:
			out.append(Vector2.from_angle(turn * i / n) * (r + w / 2))
		for i in range(1, CAP):
			out.append(Vector2.from_angle(turn) * r + Vector2.from_angle(turn + PI * i / CAP) * w / 2)
		for i in range(n, -1, -1):
			out.append(Vector2.from_angle(turn * i / n) * (r - w / 2))
		for i in range(1, CAP):
			out.append(Vector2(r, 0) + Vector2.from_angle(PI + PI * i / CAP) * w / 2)
		_meshes[key] = _soft_fill(out, Geometry2D.triangulate_polygon(out), _width(q))
	_mesh(_meshes[key], Transform2D(from, Vector2(x, y)), color)


func sector(x: float, y: float, r: float, from: float, to: float, color: Variant) -> void:
	if r <= 0:
		return
	var points := PackedVector2Array([Vector2(x, y)])
	var n := maxi(6, ceili(absf(to - from) * 6))
	for i in n + 1:
		points.append(Vector2(x, y) + Vector2.from_angle(lerpf(from, to, float(i) / n)) * r)
	convex(points, color)


## Everything outside a circle.
func outside(x: float, y: float, r: float, color: Variant) -> void:
	_sync()
	var points := PackedVector2Array()
	var index := PackedInt32Array()
	for i in 49:
		points.append(Vector2(x, y) + _circle[i] * r)
		points.append(Vector2(x, y) + _circle[i] * 1400)
		if i < 48:
			var at := i * 2
			index.append_array([at, at + 1, at + 3, at, at + 3, at + 2])
	RenderingServer.canvas_item_add_triangle_array(_ci, index, points, PackedColorArray([tone(color)]))


func glow(x: float, y: float, r: float, color: Variant) -> void:
	_sync()
	RenderingServer.canvas_item_add_texture_rect(_ci, Rect2(x - r, y - r, r * 2, r * 2), _glow.get_rid(), false, tone(color))


func picture(texture: Texture2D, x: float, y: float, w: float, h: float, tint: Variant = Color.WHITE) -> void:
	_sync()
	RenderingServer.canvas_item_add_texture_rect(_ci, Rect2(x, y, w, h), texture.get_rid(), false, tone(tint))


func part(texture: Texture2D, from: Rect2, x: float, y: float, w: float, h: float, tint: Variant = Color.WHITE) -> void:
	_sync()
	RenderingServer.canvas_item_add_texture_rect_region(_ci, Rect2(x, y, w, h), texture.get_rid(), from, tone(tint))


## A picture placed by its own transform on top of the current one, which saves a save, a few moves and a restore.
func part_at(texture: Texture2D, from: Rect2, at: Transform2D, to: Rect2, tint := Color.WHITE) -> void:
	if _dirty:
		_open()
	RenderingServer.canvas_item_add_set_transform(_ci, _xf * at)
	RenderingServer.canvas_item_add_texture_rect_region(_ci, to, texture.get_rid(), from, tone(tint))
	_moved = true


func textured(points: PackedVector2Array, uvs: PackedVector2Array, texture: Texture2D, tint: Color) -> void:
	_sync()
	var index := PackedInt32Array()
	for i in range(1, points.size() - 1):
		index.append_array([0, i, i + 1])
	RenderingServer.canvas_item_add_triangle_array(_ci, index, points, PackedColorArray([tint]), uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid())


## One quad with a colour at every corner, drawn as a primitive: far cheaper for the renderer than a triangle list.
func quad(points: PackedVector2Array, uvs: PackedVector2Array, colors: PackedColorArray, texture: Texture2D) -> void:
	_sync()
	RenderingServer.canvas_item_add_primitive(_ci, points, colors, uvs, texture.get_rid())


## Quads, four corners each, with a colour at every corner. A shader may read those colours as data.
func quads(points: PackedVector2Array, uvs: PackedVector2Array, colors: PackedColorArray, texture: Texture2D) -> void:
	_sync()
	var n := points.size()
	if not _quad_index.has(n):
		var index := PackedInt32Array()
		for i in range(0, n, 4):
			index.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
		_quad_index[n] = index
	RenderingServer.canvas_item_add_triangle_array(_ci, _quad_index[n], points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid())


## Glyphs are drawn from a few raster sizes in screen pixels, scaled to the size asked for. The font keeps a set of
## texture pages for every raster size it meets, at least 256² each (512² from 33 px, 1024² from 65 px), so sizes made
## by scaling, puffs and fit() used to pile up: 38 sizes and 17.6 MB after a long run on a PC, 57 sizes and 47 MB at a
## phone's sharpness. A raster is never more than a step (about 1.18 times) bigger than the screen size.
const RUNGS: Array[int] = [10, 12, 14, 16, 19, 22, 26, 31, 37, 44, 52, 62]
## Widths are measured at this rung, which small text is drawn at anyway.
const MEASURE := 16
## Text bigger than the last rung on screen comes from this copy of the font: one distance field atlas for every size.
var big: Font


## A copy of a font, and of its fallbacks, drawn from multichannel signed distance fields.
static func msdf_of(source: FontFile) -> FontFile:
	var out := FontFile.new()
	out.data = source.data
	out.multichannel_signed_distance_field = true
	out.msdf_pixel_range = 8
	out.msdf_size = 48
	var backs: Array[Font] = []
	for back in source.fallbacks:
		if back is FontFile:
			backs.append(msdf_of(back))
	out.fallbacks = backs
	return out


## The raster size for text px screen pixels tall: the smallest rung at least that big, or 4% under it.
static func rung(px: float) -> int:
	for r in RUNGS:
		if r * 1.04 >= px:
			return r
	return RUNGS[-1]


func measure(t: String, n: float) -> float:
	return font.get_string_size(Words.say(t), HORIZONTAL_ALIGNMENT_LEFT, -1, MEASURE).x * n / MEASURE


func text(t: String, x: float, y: float, n: float, color: Variant = "#fff9ea", align := "center") -> void:
	if t.is_empty() or n <= 0:
		return
	t = Words.say(t)
	var px := n * _xf.get_scale().x * sharp
	var face := font
	var size := rung(px)
	if big and px > RUNGS[-1] * 1.04:
		face = big
		size = maxi(1, roundi(n))
	# Font units are scaled to n, so the raster (size pixels, oversampling 1) lands on about px screen pixels.
	var k := n / size
	var wide := face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * k
	var left := x - wide / 2 if align == "center" else x - wide if align == "right" else x
	if Words.watch:
		Words.look(t, _xf * Vector2(left, y), _xf * Vector2(left + wide, y), n * _xf.get_scale().x)
	save()
	translate(left, y + n * MIDDLE)
	if absf(k - 1) > .001:
		scale(k, k)
	_sync()
	face.draw_string(_ci, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tone(color), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, 1.0)
	restore()


## From the line the text is centred on down to the baseline, per font pixel.
const MIDDLE := .306


## A drawing made of flat polygons, packed into one mesh.
class Stamp:
	var index := PackedInt32Array()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var mesh := RID()

	func add(shape: PackedVector2Array, color: Color) -> void:
		var cut := Geometry2D.triangulate_polygon(shape)
		var base := points.size()
		for i in cut:
			index.append(base + i)
		points.append_array(shape)
		for i in shape.size():
			colors.append(color)

	func add_rect(x: float, y: float, w: float, h: float, color: Color) -> void:
		var base := points.size()
		index.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		points.append_array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])
		colors.append_array([color, color, color, color])


## For shapes that change every frame and are not worth keeping.
func mesh_once(art: Stamp) -> void:
	_sync()
	RenderingServer.canvas_item_add_triangle_array(_ci, art.index, art.points, art.colors)


func stamp(art: Stamp, at := Transform2D.IDENTITY) -> void:
	if not art.mesh.is_valid():
		art.mesh = _build(art.index, art.points, art.colors)
		_kept.append(art.mesh)
	_mesh(art.mesh, at, Color.WHITE)
