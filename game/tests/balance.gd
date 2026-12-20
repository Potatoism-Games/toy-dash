extends Node
## godot --headless --path . res://tests/balance.tscn -- out.jsonl hero mastery seeds [top] [key=value ...]
## Balance probe. The replay bot's aim and dash (tests/heroes_bot.gd, no heart top-up) plays a whole run. Card,
## chest and relic picks are made here with the probe's own seeded numbers, so a preference can be forced.
## A death does not end the run: it is counted (with its wave) and the hero gets every heart back, so one run
## gives deaths per chapter all the way to `top`. "first" is the wave of the first death: where a real run ends.
## seeds: "1,2,3" or "1-24". hero -1 takes seed % the number of heroes. mastery: hero level 1 to 20 (0 reads as 1).
## Options:
##   card=k     take augment k whenever it is offered (else a random card)
##   relic=r    hold relic r from the start (and pick relics at random after each chapter boss)
##   norelic    skip the relic picks after chapter bosses
##   twist=id   fight every chapter from 2 on under this twist (gold, giant, quick, ...)
##   boon=k     take this start boon (-10 .. -15)
##   kit=a.b     start gear, e.g. kit=score.dash (screens.gd GEAR_ITEMS)
##   smart      aim by the dash preview (tests/balance_bot.gd) instead of at the first foe
##   noskill    never use the hero skill (the bot taps it when full otherwise)
##   tre=i.lv   wear treasure i (src/treasure.gd LIST) at level lv (default 1) in the first slot
##   nofever    a combo of 20 starts no fever, to measure what the fever adds
##   stop       end the run at the first death (for long endless runs)
##   work=a.b.c workshop levels in TALENTS order (heart.charge.xp.coin.reroll.reach.dash), e.g. work=2.4.2.2.1.1.1
## One JSON line per run.

const FRAME_CAP := 60 * 60 * 60


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var hero := int(args[1])
	var lv := int(args[2])
	var seeds := _seeds(args[3])
	var top: int = int(args[4]) if args.size() > 4 else 30
	var opt := {}
	for i in range(5, args.size()):
		var kv: PackedStringArray = args[i].split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	for s: int in seeds:
		var row := _one(hero if hero >= 0 else s % preload("res://src/core.gd").CAST.size(), lv, s, top, opt)
		f.store_line(JSON.stringify(row))
		f.flush()
	f.close()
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


func _one(hero: int, lv: int, s: int, top: int, opt: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = s * 6151 + hero * 31 + 7
	var g: Node2D = load("res://tests/balance_bot.gd").new()
	g.prepare({"seed": s * 7919 + hero})
	g.save_path = "user://bal_save_%d_%d.json" % [OS.get_process_id(), s]
	g.board_path = "user://bal_board_%d_%d.json" % [OS.get_process_id(), s]
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	g.smart = opt.has("smart")
	g.skills = not opt.has("noskill")
	g.no_fever = opt.has("nofever")
	add_child(g)
	g.hero = hero
	if not g.owned.has(hero):
		g.owned.append(hero)
	g.mastery[hero] = 0 if lv <= 1 else g.MASTERY_NEED[mini(lv, 10) - 1]
	g.hero_lv[hero] = maxi(1, lv)
	g.plays = 5
	if opt.has("tre"):
		var tp: PackedStringArray = str(opt.tre).split(".")
		var ti := int(tp[0])
		if g.tre_have.size() < g.Treasure.count():
			g.tre_have.resize(g.Treasure.count())
			g.tre_have.fill(0)
		g.tre_have[ti] = g.Treasure.LEVEL_AT[(int(tp[1]) if tp.size() > 1 else 1) - 1]
		g.tre_on = [ti]
	if opt.has("work"):
		var wl: PackedStringArray = str(opt.work).split(".")
		for i in mini(wl.size(), g.talents.size()):
			g.talents[i] = int(wl[i])
	var kit := {}
	if opt.has("kit"):
		for k in str(opt.kit).split("."):
			kit[k] = true
	g.start(kit)
	g.first = false
	g.bank = 0
	if opt.has("boon"):
		g.offer_boons()
		g.choices = [int(opt.boon)]
		g.take(int(opt.boon))
	if opt.has("relic"):
		g.mode = "pick"
		g.back = "play"
		g.choices = [g.RELIC + int(opt.relic)]
		g.take(g.RELIC + int(opt.relic))
	var force_twist := -1
	if opt.has("twist"):
		for i in g.TWISTS.size():
			if g.TWISTS[i][0] == opt.twist:
				force_twist = i
	var want := int(opt.get("card", "-1"))
	var frames := 0
	var deaths := []
	var causes := []
	var hurts := []
	var first := 0
	var first_coins := 0
	var first_kills := 0
	var wave_at := {}
	var score_at := {}
	var run_at := {}
	var kills_at := {}
	var rank_at := {}
	var picks := []
	var offers := {}
	var relic_picks := []
	var slots_seen := {}
	var last_hp: int = g.hp
	var refills := 0
	var dash_frames := 0
	var hits := {}
	var cur: Object = null
	var fever_waves := []
	var fever_secs := []
	var first_score := 0
	while frames < FRAME_CAP and g.room <= top:
		if opt.has("stop") and first:
			break
		if force_twist >= 0 and g.room > 5:
			@warning_ignore("integer_division")
			var ch: int = (g.room - 1) / 5 + 1
			if g.twist != force_twist or g.twist_ch != ch:
				g.twist = force_twist
				g.twist_ch = ch
				if g.mode == "play":
					g.charges = mini(g.charges, g.slots())
		var guard := 0
		while g.mode == "pick" and g.choices.size() and guard < 8:
			guard += 1
			var c: Array = g.choices
			var k: int = c[rng.randi() % c.size()]
			if c[0] >= g.RELIC:
				if opt.has("norelic"):
					g.mode = g.back
					g.relic_due = false
					break
				relic_picks.append(k - g.RELIC)
			elif c[0] >= 0 or c[0] >= g.EVO:
				for o in c:
					if o >= 0 and o < g.EVO:
						offers[o] = offers.get(o, 0) + 1
				if want >= 0 and c.has(want):
					k = want
				picks.append(k)
			else:
				# Chests and the merchant: whatever can be had.
				var can := c.filter(func(o: int) -> bool: return g.can_buy(o))
				k = can[rng.randi() % can.size()] if can.size() else c[0]
			g.take(k)
		g.play(1, true, null, null)
		frames += 1
		if g.dash:
			dash_frames += 1
		if cur and g.dash != cur:
			hits[cur.contacts] = hits.get(cur.contacts, 0) + 1
		cur = g.dash
		if g.fevers > fever_waves.size():
			fever_waves.append(g.room)
			fever_secs.append(snappedf(g.time, .1))
		if not wave_at.has(g.room):
			wave_at[g.room] = snappedf(g.time, .1)
			score_at[g.room] = g.score
			run_at[g.room] = snappedf(g.run_time, .1)
			kills_at[g.room] = g.kills
			rank_at[g.room] = g.rank
		var sl: int = g.slots()
		slots_seen[sl] = slots_seen.get(sl, 0) + 1
		if g.hp < last_hp and g.hp >= 0:
			hurts.append(g.room)
		last_hp = g.hp
		if g.mode == "dying" or g.mode == "lost" or g.mode == "revive":
			deaths.append(g.room)
			causes.append(str(g.demise.get("why", "?")))
			if not first:
				first = g.room
				first_coins = g.earned
				first_kills = g.kills
				first_score = g.score
			g.mode = "play"
			g.hp = g.cap
			last_hp = g.hp
			g.demise = {}
			g.inv = 2.5
			g.shots.clear()
			g.pools.clear()
			g.traps.clear()
			g.tracks.clear()
			g.quakes.clear()
			for e in g.foes:
				e.aim = null
				e.rush = null
				e.lay = null
				e.rounds = 0
				e.swing = false
				e.volley = null
				e.t = maxf(e.t, 1.6)
	var row := {"hero": hero, "lv": lv, "seed": s, "opt": opt, "wave": g.room, "first": first if first else g.room,
		"clear": first == 0, "deaths": deaths, "causes": causes, "hurts": hurts.size(), "hurt_waves": hurts, "coins": first_coins if first else g.earned,
		"coins_all": g.earned, "kills1": first_kills if first else g.kills, "kills": g.kills, "secs": snappedf(g.time, .1),
		"wave_at": wave_at, "rank_at": rank_at, "picks": picks, "offers": offers, "levels": g.levels, "evolved": g.evolved,
		"relics": g.relics, "relic_picks": relic_picks, "slots": slots_seen, "rank": g.rank, "cap": g.cap,
		"hits": hits, "skills": g.skill_uses, "dash_share": snappedf(dash_frames / maxf(1, frames), .001), "frames": frames, "score": g.score, "run_time": snappedf(g.run_time, .1), "score_at": score_at, "run_at": run_at, "kills_at": kills_at,
		"fevers": g.fevers, "fever_waves": fever_waves, "fever_secs": fever_secs, "best_combo": g.record, "score1": first_score if first else g.score}
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	remove_child(g)
	g.queue_free()
	return row
