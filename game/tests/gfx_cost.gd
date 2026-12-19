extends Node

## godot --headless --path . res://tests/gfx_cost.tscn
## Script time of paint() on home, the shop, the pause popup and a crowded fight (wave 15, 24 foes, the bot playing).
## Prints the median and the mean in microseconds a frame. Swap src/pen.gd to compare two pens on the same scenes.

func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3, "save": {"bank": 900, "dia": 50, "owned": [0, 1], "hero": 1, "best": 12, "high": 34567}})
	add_child(g)
	g.pen.sharp = 2.6
	var out := []
	g.go_home()
	out.append(_time(g, "home", false))
	g.open_shop()
	out.append(_time(g, "shop", false))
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
	g.play(30, true, null, null)
	out.append(_time(g, "fight", true))
	g.pause()
	out.append(_time(g, "pause", false))
	print("RESULT " + "  ".join(out))
	OS.kill(OS.get_process_id())


func _time(g: Node2D, name: String, auto: bool) -> String:
	var times: Array[int] = []
	for n in 240:
		if auto:
			g.play(1, true, null, null)
		else:
			g.ui_time += .016
		var t0 := Time.get_ticks_usec()
		g.paint()
		times.append(Time.get_ticks_usec() - t0)
	times = times.slice(40)
	var total := 0
	for t in times:
		total += t
	times.sort()
	return "%s median %d mean %d" % [name, times[times.size() / 2], total / times.size()]
