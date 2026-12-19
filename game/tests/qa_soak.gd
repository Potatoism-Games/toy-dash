extends Node
## godot --headless --path . res://tests/qa_soak.tscn -- out.jsonl seeds [top]
## QA soak: the replay bot (without its own heart top-up, tests/heroes_bot.gd) plays whole runs with everything tonight
## added mixed in, and every frame is checked.
## seeds: "1,2,3" or "1-48". A seed of 1000 or more plays the daily challenge of that day instead of a normal run.
## Each seed decides its own setup, so a line can be replayed alone: hero = seed % the number of heroes, mastery 0 / Lv 5 / Lv 10,
## random workshop talents, a random start boon, sometimes relics up front, sometimes a forced twist, random relic
## picks after each chapter boss. The hero is healed when low (every third seed drops to one heart on wave 10 and
## dies, so the paid revive is played) and the run goes on to wave `top` (default 28).
## One JSON line per run. "issues" lists the first few of each kind; script errors show in the console output,
## after the "RUN" line of the run they happened in.

const Core := preload("res://src/core.gd")
const FRAME_CAP := 60 * 60 * 40
## A wave that has not ended after this much fight time is stuck.
const WAVE_STUCK := 60 * 60 * 5
## A rest, pick or pause screen that has not moved on after this many frames is stuck.
const SCREEN_STUCK := 60 * 40
## How far past the fence (px) and for how many frames in a row a living foe may be before it counts.
const OUT_PAD := 3.0
const OUT_FRAMES := 45

var issues: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[1] == "combos":
		var n := _combos()
		print("combos ", n, " issues ", JSON.stringify(issues))
		# A finished probe can wait at exit for the art warm-up task; nothing is left to save, so it ends here.
		OS.kill(OS.get_process_id())
		return
	var seeds := _seeds(args[1])
	var top: int = int(args[2]) if args.size() > 2 else 28
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	for s: int in seeds:
		var row := _run(s, top)
		f.store_line(JSON.stringify(row))
		f.flush()
		print("DONE ", JSON.stringify(row))
	f.close()
	# A finished probe can wait at exit for the art warm-up task; nothing is left to save, so it ends here.
	OS.kill(OS.get_process_id())


func _seeds(text: String) -> Array:
	var out := []
	for part in text.split(","):
		if part.contains("-"):
			for s in range(int(part.get_slice("-", 0)), int(part.get_slice("-", 1)) + 1):
				out.append(s)
		else:
			out.append(int(part))
	return out


func flag(kind: String, what: String) -> void:
	if not issues.has(kind):
		issues[kind] = []
	if issues[kind].size() < 4:
		issues[kind].append(what)
		print("ISSUE ", kind, ": ", what)


func _run(s: int, top: int) -> Dictionary:
	issues = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 7477 + 13
	var daily := s >= 1000
	var g: Node2D = load("res://tests/heroes_bot.gd").new()
	g.prepare({"seed": s * 977 + 5})
	g.save_path = "user://qa_save_%d_%d.json" % [OS.get_process_id(), s]
	g.board_path = "user://qa_board_%d_%d.json" % [OS.get_process_id(), s]
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	add_child(g)
	g.hero = s % g.CAST.size()
	if not g.owned.has(g.hero):
		g.owned.append(g.hero)
	var lv: int = [0, 5, 10][(s / 8) % 3]
	g.mastery[g.hero] = 0 if lv == 0 else g.MASTERY_NEED[lv - 1]
	for i in g.TALENTS.size():
		g.talents[i] = rng.randi_range(0, g.TALENTS[i][3].size())
	for i in g.CHAPTERS:
		g.stars[i] = rng.randi_range(0, 7) if rng.randf() < .3 else 0
	g.plays = 5
	var setup := {"seed": s, "hero": g.hero, "mastery": lv, "talents": g.talents.duplicate(), "daily": daily}
	print("RUN ", JSON.stringify(setup))
	if daily:
		g.start({"daily": g.daily_of(s)})
		setup.rule = g.daily_rule()
		setup.start = g.room
	else:
		g.start({})
		g.offer_boons()
		_check_pick(g)
		var k: int = g.choices[rng.randi() % g.choices.size()]
		g.take(k)
		setup.boon = k
		# Some runs carry relics from the start, so combinations meet early.
		if rng.randf() < .5:
			var held := []
			for n in rng.randi_range(1, 3):
				var i: int = rng.randi() % g.RELIC_INFO.size()
				if not g.relics.has(i):
					g.mode = "pick"
					g.back = "play"
					g.choices = [g.RELIC + i]
					g.take(g.RELIC + i)
					held.append(i)
			setup.relics0 = held
		# And some fight chapter 2 under a twist chosen here.
		if rng.randf() < .4:
			g.twist = rng.randi() % g.TWISTS.size()
			g.twist_ch = 2
			setup.twist2 = g.TWISTS[g.twist][0]
	g.first = false
	_check(g, "start")
	var frames := 0
	var room_at := 0
	var room_was: int = g.room
	var mode_at := 0
	var mode_was: String = g.mode
	var out_for := {}
	var deaths := 0
	var twists_seen := []
	var relic_picks := []
	var picks := 0
	var revives := 0
	var lost := false
	var dropped := false
	while frames < FRAME_CAP and g.room <= top:
		# Relic and boon cards: a random one, not always the first.
		if g.mode == "pick" and g.ui_time - g.reveal > .5 and g.choices.size() and g.choices[0] >= g.RELIC:
			_check_pick(g)
			var k: int = g.choices[rng.randi() % g.choices.size()]
			relic_picks.append(k - g.RELIC)
			g.take(k)
		g.play(1, true, null, null)
		frames += 1
		if g.mode == "pick" and mode_was != "pick":
			picks += 1
		_check(g, "w%d %s" % [g.room, g.mode])
		if g.mode == "pick":
			_check_pick(g)
		if g.twist_now() >= 0 and not twists_seen.has(g.TWISTS[g.twist_now()][0]):
			twists_seen.append(g.TWISTS[g.twist_now()][0])
		# Kept alive: healed when low. Every third seed drops to one heart on wave 10 and goes unhealed to wave 12,
		# so a death and the paid revive (the bot taps it) are played too. A death past the revive is noted, then undone here.
		var unhealed: bool = s % 3 == 0 and g.room >= 10 and g.room <= 12 and not g.revived
		if unhealed and g.mode == "play" and not dropped:
			dropped = true
			g.hp = 1
		if g.hp > 0 and g.hp <= mini(2, g.cap - 1) and not unhealed:
			g.hp = g.cap
		if g.mode == "dying":
			g.bank = maxi(g.bank, g.revive_cost())
		if g.mode == "revive" and mode_was != "revive":
			revives += 1
		if g.mode == "lost":
			deaths += 1
			lost = true
			flag("death", "w%d hp %d cap %d by %s" % [g.room, g.hp, g.cap, g.demise.get("why", "?")])
			g.mode = "play"
			g.hp = g.cap
			g.demise = {}
			g.inv = 2.0
		# Soft locks.
		if g.room != room_was:
			room_was = g.room
			room_at = frames
		elif g.mode == "play" and frames - room_at > WAVE_STUCK:
			flag("wave stuck", _state(g))
			break
		if g.mode != mode_was:
			mode_was = g.mode
			mode_at = frames
		elif g.mode != "play" and frames - mode_at > SCREEN_STUCK:
			flag("screen stuck", _state(g))
			break
		# Foes past the fence.
		var alive := {}
		for e: Core.Foe in g.foes:
			if e.h <= 0:
				continue
			var gap := _gap(g, e, e.r)
			if gap < -OUT_PAD:
				var id := e.get_instance_id() if e is Object else 0
				alive[id] = out_for.get(id, 0) + 1
				if alive[id] == OUT_FRAMES:
					flag("foe outside", "w%d type %d%s at %.0f,%.0f gap %.1f mode %s morph %s" % [g.room, e.type, " mini" if e.mini else "", e.x, e.y, gap, g.mode, not g.morph.is_empty()])
		out_for = alive
	# Run end: the result screen, then the save is read back by a new game.
	var before: int = g.mastery[g.hero]
	var gain: int = g.mastery_gain()
	g.give_up()
	if not lost and g.mastery[g.hero] != mini(before + gain, g.MASTERY_NEED[-1]):
		flag("mastery", "%d + %d -> %d" % [before, gain, g.mastery[g.hero]])
	var h: Node2D = load("res://tests/replay.gd").new()
	h.prepare({})
	h.save_path = g.save_path
	h.board_path = g.board_path
	add_child(h)
	for key in ["talents", "stars", "mastery", "bank", "dia", "best", "hero_best", "owned", "hero", "plays"]:
		if str(h.get(key)) != str(g.get(key)):
			flag("save", "%s: %s -> %s" % [key, str(g.get(key)), str(h.get(key))])
	var row := setup.duplicate()
	row.merge({"wave": g.room, "frames": frames, "secs": snappedf(g.time, .1), "kills": g.kills, "cap": g.cap, "slots": g.slots(),
		"relics": g.relics, "relic_picks": relic_picks, "twists": twists_seen, "evolved": g.evolved, "rank": g.rank,
		"deaths": deaths, "revives": revives, "picks": picks, "earned": g.earned, "issues": issues})
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	remove_child(h)
	h.queue_free()
	remove_child(g)
	g.queue_free()
	return row


## Every hero against the things that take hearts or dashes away, taken in every order, plus a revive at the end.
## Returns how many setups were tried; problems go to `issues`.
func _combos() -> int:
	var g: Node2D = load("res://tests/replay.gd").new()
	g.prepare({"seed": 3})
	add_child(g)
	g.owned = range(g.CAST.size())
	var orders := [[1, 7, 3], [7, 1, 3], [3, 7, 1], [7, 3], [7], [3], [1, 7]]
	var n := 0
	for who in g.CAST.size():
		for heart in [0, 2]:
			for daily in ["", "glass", "dash", "quick"]:
				for greed in [0, 1, 2]:
					for quick in [false, true]:
						for order: Array in orders:
							for boon_heart in [false, true]:
								n += 1
								g.hero = who
								g.talents[0] = heart
								var kit := {}
								if daily:
									var d: Dictionary = g.daily_of(20500)
									d.rule = daily
									d.start = 6
									kit = {"daily": d}
								g.start(kit)
								g.first = false
								if boon_heart and not daily:
									g.take_boon(g.BOON_HEART)
								var tag := "hero %d heart %d daily %s greed %d quick %s relics %s boon %s" % [who, heart, daily, greed, quick, str(order), boon_heart]
								for k in greed:
									g.mode = "pick"
									g.back = "play"
									g.choices = [18]
									g.stock = 1
									g.take(18)
								if quick:
									g.twist = 2
									g.twist_ch = (g.room - 1) / g.CHAPTER_WAVES + 1
									g.fresh()
								for i: int in order:
									g.mode = "pick"
									g.back = "play"
									g.choices = [g.RELIC + i]
									g.take(g.RELIC + i)
								_check(g, tag)
								if g.hp < 1:
									flag("hp", "%s hp %d" % [tag, g.hp])
								# The revive puts hearts back; never past the cap.
								g.mode = "revive"
								g.bank = 9999
								g.revived = false
								g.revive()
								_check(g, tag + " revived")
	remove_child(g)
	g.queue_free()
	return n


func _gap(g: Node2D, o: Core.Pt, pad: float) -> float:
	var m := INF
	for w in g.edges:
		m = minf(m, g.inset(o, w) - pad)
	for r in g.rocks:
		m = minf(m, g.rock_gap(o, r) - pad)
	return m


static func bad(v: float) -> bool:
	return is_nan(v) or is_inf(v)


func _check(g: Node2D, at: String) -> void:
	for key in ["hp", "cap", "bank", "dia", "score", "charges", "earned", "rank", "stock", "rerolls", "kills"]:
		var v: int = g.get(key)
		if v < 0:
			flag("negative", "%s %s = %d" % [at, key, v])
	for key in ["xp", "refill", "gold_part", "time", "run_time"]:
		var v: float = g.get(key)
		if bad(v) or v < -0.001 and key != "refill":
			flag("nan", "%s %s = %s" % [at, key, str(v)])
	if bad(g.p.x) or bad(g.p.y):
		flag("nan", "%s hero at %s,%s" % [at, g.p.x, g.p.y])
	if g.cap < 2:
		flag("cap", "%s cap %d" % [at, g.cap])
	if g.hp > g.cap:
		flag("hp over cap", "%s hp %d cap %d" % [at, g.hp, g.cap])
	var n: int = g.slots()
	if n < 1:
		flag("dashes", "%s slots %d relics %s twist %d" % [at, n, str(g.relics), g.twist_now()])
	if g.charges > n:
		flag("charges over", "%s charges %d slots %d relics %s twist %d" % [at, g.charges, n, str(g.relics), g.twist_now()])
	var d: float = g.delay()
	if bad(d) or d < .1:
		flag("delay", "%s %s" % [at, d])
	for e: Core.Foe in g.foes:
		if bad(e.x) or bad(e.y) or e.h > 100000:
			flag("nan", "%s foe %d at %s,%s life %d" % [at, e.type, e.x, e.y, e.h])
			break


func _check_pick(g: Node2D) -> void:
	var c: Array = g.choices
	if c.size() < 1:
		flag("pick", "w%d empty pick" % g.room)
		return
	var seen := {}
	for k in c:
		if seen.has(k):
			flag("pick", "w%d duplicate %s" % [g.room, str(c)])
		seen[k] = true
		if k >= g.RELIC:
			if g.relics.has(k - g.RELIC):
				flag("pick", "w%d relic held %d" % [g.room, k - g.RELIC])
		elif k >= g.EVO:
			if g.evolved.has(k - g.EVO):
				flag("pick", "w%d evolution held %d" % [g.room, k - g.EVO])
		elif k >= 0 and g.levels[k] >= g.LIMIT[k]:
			flag("pick", "w%d card %d at its cap" % [g.room, k])
	if c.size() < 3 and c[0] >= g.RELIC and g.relics.size() + c.size() < g.RELIC_INFO.size():
		flag("pick", "w%d only %d relics" % [g.room, c.size()])


func _state(g: Node2D) -> String:
	var fs := []
	for e: Core.Foe in g.foes:
		fs.append("%d%s h%d (%.0f,%.0f)" % [e.type, "L" if e.lord else "M" if e.mini else "", e.h, e.x, e.y])
	return "w%d mode %s boss %s spawn_left %d portals %d stock %d chest %s relic %s morph %s dash %s drag %s stun %.2f foes %s" % [
		g.room, g.mode, g.boss, g.spawn_left, g.portals.size(), g.stock, g.chest_due, g.relic_due, not g.morph.is_empty(),
		g.dash != null, g.drag != null, g.stun, str(fs)]
