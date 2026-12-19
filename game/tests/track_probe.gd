extends Node
## godot --headless --path . res://tests/track_probe.tscn -- seeds [frames]
## Fairness probe for the big train's track: the smart bot (tests/balance_bot.gd) fights a big train on its track run
## at wave 14 with three walkers kept on the field. The train cannot fall and the hero's hearts are kept full, so
## every seed plays the whole time. Prints hurts per minute, all and from the track.

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var seeds: Array = []
	for part in a[0].split(","):
		if part.contains("-"):
			for s in range(int(part.get_slice("-", 0)), int(part.get_slice("-", 1)) + 1):
				seeds.append(s)
		else:
			seeds.append(int(part))
	var frames := int(a[1]) if a.size() > 1 else 3600
	var all := 0
	var track := 0
	var tracks_up := 0
	for s: int in seeds:
		var g: Node2D = load("res://tests/track_bot.gd").new()
		g.prepare({"seed": s * 7919 + 1})
		g.save_path = "user://track_save_%d_%d.json" % [OS.get_process_id(), s]
		g.board_path = "user://track_board_%d_%d.json" % [OS.get_process_id(), s]
		g.smart = true
		add_child(g)
		g.hero = s % 8
		if not g.owned.has(g.hero):
			g.owned.append(g.hero)
		g.start({})
		g.first = false
		g.room = 13
		g.next_wave()
		g.foes.clear()
		g.portals.clear()
		g.spawn_left = 0
		g.boss = false
		g.enemy(5, 100, 300, .9, true, true)
		var train = g.foes[-1]
		train.plan = "loop"
		train.legs = g.LOOP_LEGS
		for i in frames:
			if g.mode != "play":
				g.mode = "play"
			train.h = maxi(train.h, 50)
			g.hp = g.cap
			if g.foes.filter(func(e) -> bool: return e.h > 0 and e != train).size() < 3:
				g.enemy(1, 60 + (i * 37) % 300, 200 + (i * 53) % 300, .6)
			g.play(1, true, null, null)
			if g.tracks.any(func(o) -> bool: return not o.ember and o.t > 0):
				tracks_up += 1
		var mine: int = g.hurt_log.filter(func(w: String) -> bool: return w.contains("선로")).size()
		print("seed %d hero %d hurts %d track %d" % [s, g.hero, g.hurt_log.size(), mine])
		all += g.hurt_log.size()
		track += mine
		DirAccess.remove_absolute(g.save_path)
		DirAccess.remove_absolute(g.board_path)
		remove_child(g)
		g.free()
	var minutes := seeds.size() * frames / 60.0 / 60.0
	print("RESULT seeds %d minutes %.1f hurts/min %.2f track hurts/min %.2f track share %.0f%% track on field %.0f%%" % [seeds.size(), minutes, all / minutes, track / minutes, 100.0 * track / maxi(1, all), 100.0 * tracks_up / (seeds.size() * frames)])
	OS.kill(OS.get_process_id())
