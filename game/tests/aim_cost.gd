extends Node
## godot --headless --path . res://tests/aim_cost.tscn
## Script time of one frame while aiming, and of its parts: the full preview path, the drawn ribbon, the rest.

const Core := preload("res://src/core.gd")


func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.start({})
	g.first = false
	g.room = 12
	g.next_wave()
	g.play(240, false, null, null)
	var still := _avg(func() -> void: g.paint())
	g.drag = Core.Drag.new()
	g.drag.a = Core.Pt.new(210, 600)
	g.drag.b = Core.Pt.new(236, 690)
	g.drag.id = 0
	g.drag.t = g.ui_time - 1
	g.drag.trace = []
	var aiming := _avg(func() -> void: g.paint())
	var preview := _avg(func() -> void: g.path(g.pull(), g.p, true))
	var route: Array[Core.Seg] = g.path(g.pull(), g.p, true)
	var glimpse: Array = g._glimpse(route)
	var ribbon := _avg(func() -> void: g._ribbon(glimpse, g.width(), "#aaffec"))
	print("RESULT foes %d  segments %d  frame still %d us  aiming %d us  preview path %d us  ribbon %d us" % [g.foes.size(), route.size(), still, aiming, preview, ribbon])
	OS.kill(OS.get_process_id())


func _avg(f: Callable) -> int:
	f.call()
	var t0 := Time.get_ticks_usec()
	for i in 60:
		f.call()
	return (Time.get_ticks_usec() - t0) / 60
