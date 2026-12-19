extends Node
## Aim sensitivity and easy aim: saves, the feel numbers, and the lean toward enemies.
## Run: godot --headless --path . res://tests/controls.tscn

const Core := preload("res://src/core.gd")
var SAVE := "user://controls_save_%d.json" % OS.get_process_id()
var BOARD := "user://controls_board_%d.json" % OS.get_process_id()
var failed := 0


func expect(what: String, ok: bool) -> void:
	if not ok:
		failed += 1
	print("ok    " if ok else "FAIL  ", what)


func fresh() -> Node2D:
	var game: Node2D = load("res://tests/replay.gd").new()
	game.prepare({})
	game.save_path = SAVE
	game.board_path = BOARD
	add_child(game)
	return game


func drop(game: Node2D) -> void:
	remove_child(game)
	game.queue_free()


func put(text: String) -> void:
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## A quiet arena with the hero at (210, 560), no pillars, and only the enemies placed.
func arena(g: Node2D, at: Array) -> void:
	g.hero = 1
	g.start({})
	g.first = false
	g.room = 6
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.hp = 99
	g.msg = {}
	# No pillars, so only the toys decide where the line goes.
	g.rocks.clear()
	g.p.x = 210
	g.p.y = 560
	for xy in at:
		g.enemy(1, xy[0], xy[1], .67, false, true)
		# Spawning spreads toys apart; put them back where the check wants them.
		g.foes[-1].x = xy[0]
		g.foes[-1].y = xy[1]


func deg(a: float) -> float:
	return rad_to_deg(a)


func aim_angle(g: Node2D) -> float:
	var s: Core.Step = g.pull()
	return atan2(s.y, s.x)


func _ready() -> void:
	DirAccess.remove_absolute(SAVE)
	var g := fresh()
	expect("no save: normal sensitivity, easy aim off", g.sense == 1 and not g.easy)
	g.sense = 0
	g.easy = true
	g.save()
	drop(g)
	g = fresh()
	expect("sensitivity and easy aim survive a restart", g.sense == 0 and g.easy)
	drop(g)
	put('{"bank": 5, "sound": true}')
	g = fresh()
	expect("an old save gets normal and off", g.sense == 1 and not g.easy and g.bank == 5)
	drop(g)
	put('{"bank": 5, "sense": 7, "easy": "yes"}')
	g = fresh()
	expect("broken values read as the defaults", g.sense == 1 and not g.easy)
	drop(g)
	put('{"sense": 2}')
	g = fresh()
	expect("high reads back", g.sense == 2)
	drop(g)
	DirAccess.remove_absolute(SAVE)

	_feel()
	_easy()
	DirAccess.remove_absolute(SAVE)
	DirAccess.remove_absolute(BOARD)
	print("failed ", failed)
	get_tree().quit()


## A full pull straight down, then a 10 Hz side tremble of 7 units (about 1 mm on a phone) for a second.
func _feel() -> void:
	print("step  full_pull  tremble_pp_deg  tip_pp_at_340  settle_90pct_ms")
	var swings := []
	for k in 3:
		var g := fresh()
		arena(g, [])
		g.sense = k
		var full: float = g.full_pull()
		g.touch_down(1, Core.Pt.new(210, 600))
		for i in 6:
			g.touch_move(1, Core.Pt.new(210, 600 + full * (i + 1) / 6.0))
			g.frame(1 / 60.0)
		var lo := INF
		var hi := -INF
		for i in 60:
			var side := 7 * sin(TAU * 10 * i / 60.0 + .4)
			g.touch_move(1, Core.Pt.new(210 + side, 600 + full))
			g.frame(1 / 60.0)
			var a := deg(aim_angle(g))
			if i >= 12:
				lo = minf(lo, a)
				hi = maxf(hi, a)
		# A deliberate 20 degree turn of the pull: how long until the line has gone 90% of the way.
		var start := aim_angle(g)
		var turn := deg_to_rad(20)
		g.touch_move(1, Core.Pt.new(210 - full * sin(turn), 600 + full * cos(turn)))
		var ms := 0
		for i in 60:
			g.frame(1 / 60.0)
			if absf(angle_difference(start, aim_angle(g))) >= .9 * turn:
				ms = roundi((i + 1) * 1000 / 60.0)
				break
		swings.append(hi - lo)
		print("%s  %d  %.2f  %.1f  %d" % [g.SENSE[k][0], full, hi - lo, 340 * deg_to_rad(hi - lo), ms])
		g.touch_cancel(1)
		drop(g)
	expect("low and normal swing less than high under a trembling thumb", swings[0] < swings[1] and swings[1] < swings[2] * .5)

	# High is the feel before 12-19: the line follows the finger in the same moment, and a full pull is 100.
	var h := fresh()
	arena(h, [])
	h.sense = 2
	h.touch_down(1, Core.Pt.new(210, 600))
	h.touch_move(1, Core.Pt.new(240, 680))
	h.touch_move(1, Core.Pt.new(180, 650))
	var s: Core.Step = h.pull()
	expect("high follows the finger at once", absf(atan2(s.y, s.x) - atan2(-50, 30)) < 1e-6 and absf(s.left - h.reach() * minf(1, Vector2(30, 50).length() / 100)) < .01)
	h.touch_cancel(1)
	drop(h)


func _easy() -> void:
	# A far toy 8.7 degrees right of straight up, which the finger's own line passes by, and one far off to the left.
	var g := fresh()
	arena(g, [[250, 300], [120, 420]])
	g.easy = true
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 650))
	g.touch_move(1, Core.Pt.new(210, 710))
	expect("the finger's own line misses it", g.path(g.pull(), g.p, false, 1)[0].kind != "enemy")
	for i in 30:
		g.frame(1 / 60.0)
	var got := aim_angle(g)
	var lock: Core.Foe = g.drag.lock
	var lean := absf(angle_difference(-PI / 2, got))
	expect("easy aim marks the far toy", lock == g.foes[0])
	expect("the line leans onto it (%.1f deg off the finger)" % deg(lean), lean > deg_to_rad(2) and lean <= g.EASY_CONE + .001 and g.path(g.pull(), g.p, false, 1)[0].foe == lock)
	g.touch_up(1, Core.Pt.new(210, 710))
	var seg: Core.Seg = g.dash.path[0]
	expect("release dashes along the leaning line", absf(angle_difference(got, atan2(seg.b.y - seg.a.y, seg.b.x - seg.a.x))) < .001)
	drop(g)

	# A near toy the finger's line already hits: the line stays on the finger.
	g = fresh()
	arena(g, [[225, 440], [255, 330]])
	g.easy = true
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 710))
	for i in 30:
		g.frame(1 / 60.0)
	expect("a line that already hits is left alone", g.drag.lock == g.foes[0] and absf(angle_difference(-PI / 2, aim_angle(g))) < .001)
	g.touch_cancel(1)
	drop(g)

	# Nothing within 10 degrees: the line stays on the finger.
	g = fresh()
	arena(g, [[300, 440]])
	g.easy = true
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 710))
	for i in 30:
		g.frame(1 / 60.0)
	expect("no toy in the cone: no mark, no lean", g.drag.lock == null and absf(angle_difference(-PI / 2, aim_angle(g))) < .001)
	g.touch_cancel(1)
	drop(g)

	# Easy aim off: the same toy at 7 degrees is left alone.
	g = fresh()
	arena(g, [[225, 440]])
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 710))
	for i in 30:
		g.frame(1 / 60.0)
	expect("easy aim off: no mark, no lean", g.drag.lock == null and absf(angle_difference(-PI / 2, aim_angle(g))) < .001)
	g.touch_cancel(1)
	drop(g)
