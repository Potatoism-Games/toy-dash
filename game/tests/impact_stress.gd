extends Node
## godot --headless --path . res://tests/impact_stress.tscn
## Worst case of the bumper feel: every burst, damage pop, rail flex and toy knock slot full at once, on a field of
## 14 toys. Script time of paint() with them against the same frame without them, frames taken in turn so a busy
## machine slows both alike. Prints medians in microseconds and the canvas items drawn.

func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.hero = 1
	g.start({})
	g.first = false
	g.room = 13
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	for k in 14:
		g.enemy(1 + k % 3, 70 + (k % 7) * 46, 260 + (k / 7) * 110, 3)
		g.foes[-1].full = 3
	g.play(20, false, null, null)
	var only := OS.get_cmdline_user_args()
	var use := func(k: String) -> bool: return only.is_empty() or only.has(k)
	var plain: Array[int] = []
	var busy: Array[int] = []
	var items := [0, 0]
	for n in 400:
		var full := n % 2 == 1
		g.reset_springs()
		if full:
			for k in (g.BURST_MAX if use.call("bursts") else 0):
				g.star_burst(60 + k * 30, 300 + (k % 3) * 80, k, 12, 1.2, ["star", "chip", "block", "clack"][k % 4], PI)
				g.bursts[-1].age = (n % 10) * .02
			for k in (g.DENT_MAX if use.call("dents") else 0):
				g.dent(g.foes[k], 9, k % 2 == 0)
				g.dents[-1].age = .2
			for k in (6 if use.call("flex") else 0):
				g.flex_at(34, 200 + k * 80, 1, 0, 10)
				g.flexes[-1].age = .04
			for e in (g.foes if use.call("jolts") else []):
				g.jolt(e, Vector2.UP, 1)
				g.jolts[e].x = 10.0
			g.hero_k = .3
			g.quake = 4.0 if use.call("quake") else 0.0
		var t0 := Time.get_ticks_usec()
		g.paint()
		var t := Time.get_ticks_usec() - t0
		(busy if full else plain).append(t)
		items[1 if full else 0] = g.pen._used
		g.ui_time += .016
	plain.sort()
	busy.sort()
	print("RESULT worst case: paint median plain %d us, full %d us, added %d us; canvas items %d -> %d" % [plain[plain.size() / 2], busy[busy.size() / 2], busy[busy.size() / 2] - plain[plain.size() / 2], items[0], items[1]])
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	get_tree().quit()
