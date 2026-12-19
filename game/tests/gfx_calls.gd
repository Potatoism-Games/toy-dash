extends Node

## godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 res://tests/gfx_calls.tscn
## Draw calls and drawn primitives a frame on home, the shop, a crowded fight (fixed, no bot) and the pause popup,
## with the renderer the web build uses. Swap src/pen.gd to compare two pens.

func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3, "save": {"bank": 900, "dia": 50, "owned": [0, 1], "hero": 1, "best": 12, "high": 34567}})
	add_child(g)
	var out := []
	g.go_home()
	out.append(await _count(g, "home"))
	g.open_shop()
	out.append(await _count(g, "shop"))
	g.go_home()
	g.hero = 1
	g.start({})
	g.first = false
	g.room = 14
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	for k in 24:
		g.enemy(1 + k % 4, 50 + (k % 8) * 45, 180 + (k / 8) * 120, .2)
	g.play(40, true, null, null)
	out.append(await _count(g, "fight"))
	g.pause()
	out.append(await _count(g, "pause"))
	print("CALLS " + "  ".join(out))
	get_tree().quit()


func _count(g: Node2D, name: String) -> String:
	var calls := 0.0
	var prims := 0.0
	for n in 40:
		g.ui_time += .016
		g.paint()
		await RenderingServer.frame_post_draw
		if n >= 20:
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	return "%s calls %.0f prims %.0f" % [name, calls / 20, prims / 20]
