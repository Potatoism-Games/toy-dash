extends Node
## godot --headless --path . res://tests/tap_sizes.tscn
## Every tap area the fight screens make, in game units and in CSS px on a 360 x 640 phone (scale .78) and a
## 390 x 844 phone (scale .929). Flags anything under 44 CSS px on the small phone.

const SMALL := 640.0 / 820.0
const TALL := 390.0 / 420.0


func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.start({})
	g.first = false
	g.room = 3
	g.next_wave()
	g.play(20, false, null, null)
	g.gauge = g.skill_need()
	_list(g, "play (skill ready)")
	g.mode = "rest"
	g.rest = 3.0
	_list(g, "rest")
	g.mode = "play"
	g.choose()
	g.play(40, false, null, null)
	_list(g, "pick (cards)")
	g.mode = "play"
	g.choices = []
	g.pause()
	_list(g, "pause")
	g.mode = "play"
	g.hp = 0
	g.demise = {"x": g.p.x, "y": g.p.y, "src": null, "why": "test", "t": g.ui_time}
	g.mode = "revive"
	_list(g, "revive")
	OS.kill(OS.get_process_id())


func _list(g: Node2D, name: String) -> void:
	g.paint()
	print("== ", name)
	for b in g.buttons:
		var side: float = minf(b.w, b.h)
		var small := side * SMALL
		print("  %-22s game %3d x %3d at (%3d, %3d)  css small %4.1f x %4.1f  tall %4.1f x %4.1f %s" % [b.go.get_method(), b.w, b.h, b.x, b.y,
			b.w * SMALL, b.h * SMALL, b.w * TALL, b.h * TALL, "  <44" if small < 44 else ""])
