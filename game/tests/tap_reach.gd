extends RefCounted
## In a replay job: {"gd": "preload(\"res://tests/tap_reach.gd\").report(g, \"name\")"} after a step that painted.
## For every button on screen, how far a tap reaches it through its middle, across and down, using the game's own
## hit_at(): its rect, grown to MIN_TAP, minus what a nearer button takes. In CSS px on a 360 x 640 phone (scale .78).
## Also the sign-in layer's Control buttons. Prints "TAP|" lines; "<44" marks a miss.

const Core := preload("res://src/core.gd")
const SMALL := 640.0 / 820.0


static func report(g: Node2D, name: String) -> void:
	for b in g.buttons:
		if g._layer(b) or not b.reach:
			continue
		var cx: float = b.x + b.w / 2
		var cy: float = b.y + b.h / 2
		var across := _run(g, b, Vector2(cx, cy), Vector2(1, 0))
		var down := _run(g, b, Vector2(cx, cy), Vector2(0, 1))
		var side := minf(across, down) * SMALL
		print("TAP|%s|%s|%d,%d %dx%d|reach %.1f x %.1f css|%s" % [name, b.go.get_method(), b.x, b.y, b.w, b.h,
			across * SMALL, down * SMALL, "<44" if side < 44 else "ok"])
	var layer: CanvasLayer = g.online._layer
	if layer and layer.visible:
		for c in _controls(layer):
			var r: Rect2 = c.get_global_rect()
			var side := minf(r.size.x, r.size.y) * SMALL
			print("TAP|%s|control %s|%d,%d %dx%d|%.1f x %.1f css|%s" % [name, c.text if c is Button else c.get_class(),
				r.position.x, r.position.y, r.size.x, r.size.y, r.size.x * SMALL, r.size.y * SMALL, "<44" if side < 44 else "ok"])


## The length of the line through the middle that still presses b.
static func _run(g: Node2D, b: Variant, mid: Vector2, step: Vector2) -> float:
	var n := 0.0
	for s in [-1.0, 1.0]:
		var d := .5
		while d < 200:
			var at: Vector2 = mid + step * d * s
			if g.hit_at(Core.Pt.new(at.x, at.y)) != b:
				break
			d += .5
		n += d - .5
	return n


static func _controls(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree():
			out.append(c)
		out.append_array(_controls(c))
	return out
