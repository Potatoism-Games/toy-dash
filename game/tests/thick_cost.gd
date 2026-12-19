extends Node

const Core := preload("res://src/core.gd")
## godot --headless --path . res://tests/thick_cost.tscn
## Script time of paint() with 6 long burning paths, 9 lightning jumps and 3 laid tracks on the field, against the
## same field without them. Prints microseconds a frame.

func _ready() -> void:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.hero = 0
	g.start({})
	g.first = false
	g.room = 13
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	for k in 6:
		g.enemy(1, 80 + k * 50, 260 + (k % 3) * 90, .1)
	g.play(30, false, null, null)
	var only := OS.get_cmdline_user_args()
	var plain := _time(g)
	for k in (6 if only.is_empty() or only.has("fire") else 0):
		var o := Core.Fire.new()
		var pts := [Vector2(60 + k * 10, 700), Vector2(360, 420 - k * 20), Vector2(70, 200 + k * 15), Vector2(300, 120)]
		for i in 3:
			var s: Core.Seg = Core.Seg.new()
			s.a = Core.Pt.new(pts[i].x, pts[i].y)
			s.b = Core.Pt.new(pts[i + 1].x, pts[i + 1].y)
			s.d = pts[i].distance_to(pts[i + 1])
			o.segs.append(s)
		o.t = 2.0
		if "life" in o:
			o.set("life", 2.2)
		g.fires.append(o)
	for k in (3 if only.is_empty() or only.has("track") else 0):
		var tr: Core.Track = Core.Track.new(60 + k * 100, 650)
		tr.bx = 120 + k * 100
		tr.by = 250
		tr.t = 3.0
		tr.w = g.TRACK_W
		g.tracks.append(tr)
	var busy := _time(g, only.is_empty() or only.has("bolt"))
	print("RESULT plain %d us, busy %d us, added %d us a frame" % [plain, busy, busy - plain])
	OS.kill(OS.get_process_id())


func _time(g: Node2D, bolts := false) -> int:
	var total := 0
	for n in 120:
		if true:
			g.fx = g.fx.filter(func(o) -> bool: return o.kind != "bolt")
			for k in (9 if bolts else 0):
				var b = g.add_fx("bolt", 60 + k * 35, 300 + (k % 2) * 60)
				b.to = Core.Pt.new(90 + k * 30, 140 + (k % 3) * 40)
				b.t = .4 - (n % 20) * .015
				b.size = 34.0
			for o in g.fires:
				o.t = 2.0
			for o in g.tracks:
				o.t = 3.0
		var t0 := Time.get_ticks_usec()
		g.paint()
		total += Time.get_ticks_usec() - t0
		g.time += .016
	return total / 120
