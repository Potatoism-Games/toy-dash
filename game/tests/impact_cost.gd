extends Node
## godot [--headless] --path . res://tests/impact_cost.tscn
## A busy wave played by the auto aim for 900 frames: frame() time a frame (update + paint), how many effect
## pieces are alive, and in a window the draw calls the renderer reports. Prints one RESULT line.
## With -- fever the whole wave runs in a fever (dashes pierce, combo held), the busiest the field gets.

func _ready() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(420, 820)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 11})
	view.add_child(g)
	g.hero = 1
	g.start({})
	g.first = false
	g.room = 13
	g.next_wave()
	g.hp = 99
	for k in 12:
		g.enemy(1 + k % 3, 70 + (k % 6) * 56, 220 + (k / 6) * 120, .4)
		g.foes[-1].h = 1 + k % 2
		g.foes[-1].full = 1 + k % 2
	var hot := OS.get_cmdline_user_args().has("fever")
	var windowed := DisplayServer.get_name() != "headless"
	var times: Array[int] = []
	var calls: Array[int] = []
	var items: Array[int] = []
	var most := 0
	var hits := 0
	for n in 900:
		if g.foes.size() < 10 and g.mode == "play":
			for k in 6:
				g.enemy(1 + k % 3, 70 + k * 56, 200 + (n % 3) * 90, .4)
				g.foes[-1].h = 1 + k % 2
				g.foes[-1].full = 1 + k % 2
		g.hp = 99
		g.charges = g.slots()
		if hot and g.mode == "play":
			g.fever = g.FEVER_TIME
		var t0 := Time.get_ticks_usec()
		g.play(1, true, null, null)
		if n >= 30:
			times.append(Time.get_ticks_usec() - t0)
			items.append(g.pen._used)
		var live: int = g.fx.size() + g.corpses.size() + g.bumps.size() + g.blows.size()
		for key in ["bursts", "dents"]:
			if key in g:
				live += g.get(key).size()
		if "jolts" in g:
			live += g.jolts.size()
		most = maxi(most, live)
		if g.dash:
			hits = maxi(hits, g.dash.contacts)
		if windowed:
			await RenderingServer.frame_post_draw
			if n >= 30:
				calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var sorted := times.duplicate()
	sorted.sort()
	var sum := 0
	for t in times:
		sum += t
	var its := items.duplicate()
	its.sort()
	var isum := 0
	for c in items:
		isum += c
	var line := "RESULT frame median %d us, avg %d us, p95 %d us, worst %d us, most live fx %d, longest dash %d hits, kills %d, canvas items avg %d p95 %d max %d" % [sorted[sorted.size() / 2], sum / times.size(), sorted[int(sorted.size() * .95)], sorted[-1], most, hits, g.life_kills, isum / items.size(), its[int(its.size() * .95)], its[-1]]
	if windowed:
		var cs := calls.duplicate()
		cs.sort()
		var csum := 0
		for c in calls:
			csum += c
		line += ", draw calls avg %d p95 %d max %d" % [csum / calls.size(), cs[int(cs.size() * .95)], cs[-1]]
	print(line)
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	get_tree().quit()
