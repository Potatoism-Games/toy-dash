extends "res://src/board.gd"
## The fight: waves, enemies, damage, pickups, augments and the touch controls.

const GUARD_WAIT := .4
const SLAM_R := 72.0
const SLAM_TIME := 1.15
const SLAM_DAZE := 1.35
const SLAM_EVERY := 4.6
## Before his rage the king slams too, less often. The first slam comes this long after he arrives.
const SLAM_CALM := 7.5
const SLAM_FIRST := 5.0
const GUARD_SPEED := 2.4
const NONE := -99.0

var paired: Array[Foe] = []
## Milliseconds for the touch trace. Tests replace it with their own clock.
var now_ms: Callable = func() -> float: return Time.get_ticks_usec() / 1000.0


# A run

func start(kit := {}) -> void:
	run_kit = kit
	board_run = {}
	gold_part = 0
	revived = false
	doubled = false
	demise = {}
	reset_bumps()
	pending_tone = {}
	last_tone = -1
	land = {}
	reward = {}
	record = 0
	fever = 0
	fever_from = -9.0
	fevers = 0
	held_notes = []
	fever_sparks = []
	fever_tune = false
	released_for = -1
	buttons = []
	xp = 0
	rank = 0
	stock = 0
	rest = 0
	last_chirp = -1
	streak = 0
	pulls = []
	gems = []
	pools = []
	quakes = []
	piles = []
	trunk = null
	gauge = 0.0
	armed = false
	arm_gift = false
	bombs = []
	jet = {}
	cast_t = -9.0
	skill_uses = 0
	shell_left = 0
	shell_t = 0.0
	ride_t = 0.0
	ride_next = {}
	fan_fx = {}
	traps = []
	tracks = []
	items = []
	hp_time = 0
	# Three hearts to start, so every hit counts. Workshop hearts and run picks add more.
	cap = (4 if power() == 5 else DOLL_HEARTS if power() == 14 else 3) + GRADE_HEARTS[Capsule.grade_of_hero(hero)] + talent("heart")
	hp = cap
	score = 0
	room = 0
	swipes = 0
	run_hits = 0
	kills = 0
	dodges = 0
	dodge_at = -9.0
	chest_due = false
	clean_waves = 0
	clean_run = 0
	spawned = 0
	high_before = high
	best_before = best
	cheered = false
	result_more = false
	combo_sum = {}
	crowns = []
	sum_best = 0
	run_elites = 0
	run_buys = 0
	run_missions = 0
	elites_told = []
	rerolls = REROLLS + talent("reroll")
	earned = 0
	run_dia = 0
	run_time = 0
	run_stars = []
	run_mastery = {}
	chapter_from = -1.0
	star_notes = []
	levels.fill(0)
	perks = []
	evolved = []
	rares = []
	boon_aug = -1
	relics = []
	relic_due = false
	tre_start()
	time = 0
	first = not kit.get("skip", false)
	if kit.get("skip", false):
		room = 4
		rank = SKIP_RANK
		stock = SKIP_RANK
	var aug: int = kit.get("aug", -1)
	if aug >= 0 and LIMIT[aug] > 0:
		levels[aug] = 1
		perks = [aug]
	var today: Dictionary = kit.get("daily", {})
	if today.size():
		first = false
		room = today.start - 1
		rank = floori(room * .8)
		stock = rank
		if today.rule == "augs":
			for k in today.augs:
				levels[k] = 1
				perks.append(k)
		if today.rule == "glass":
			cap = 2
			hp = cap
		run_kit.mult = 1.5 if today.rule == "glass" else 1.3 if today.rule == "crowd" else 1.0
		run_kit.dash = today.rule == "dash"
		run_kit.gold = false
	# The boss order: a daily run shares the day's, any other run draws its own.
	boss_deal = int(today.day) & 0xFFFF if today.size() else int(rnd.call() * 65536)
	# Chapter twists start over. A daily run that opens past chapter 1 gets its chapter's twist at once.
	twist = -1
	twist_ch = 0
	deal_twist(room + 1)
	# Greed held from the start costs its hearts too.
	cap = maxi(2, cap - greed())
	hp = cap
	drag = null
	dash = null
	punch_x = 0
	punch_y = 0
	zoom = 0
	hero_flash = 0
	finale = {}
	shove = {}
	acts = []
	corpses = []
	p = Pt.new(210, 607)
	foes = []
	shots = []
	fx = []
	trail = []
	stun = 0
	inv = 0
	shake = 0
	flash = 0
	msg = {}
	# The first wave can be a boss or a late one (a skipped start, a daily run). Its sheets are read on the tap,
	# not as they walk in. Before the art pack arrives on the web there is nothing to read yet.
	var first_ids: Array = big_sheets(room + 1)
	for type: int in wave_types(room + 1):
		first_ids += _type_sheets(type)
	for id: String in first_ids:
		if mob_sheet(id):
			toon_look("foes/" + id)
	drop_menu()
	fight_sheets = true
	next_wave()
	# No banner comes before the first wave, so a note names a twist the run opens with.
	if twist_now() >= 0:
		note(TWISTS[twist][1], GOLD, TWISTS[twist][2], 2.4)


func fresh() -> void:
	charges = slots()
	refill = 0
	charge_pulse = 0
	phase = 0
	locked = 0
	burst = 0


func next_wave() -> void:
	for e in paired:
		e.twin = null
	paired = []
	end_combo()
	stamp_time = 0
	pops = []
	pierce = {}
	fresh()
	mode = "play"
	room += 1
	wave_hurt = false
	tre_wave()
	# The turtle's shell is ready again each wave.
	if power() == 10:
		shell_left = shell_blocks()
	if room % CHAPTER_WAVES == 1:
		chapter_from = run_time
		# The dash count of a new chapter's twist counts from its first wave.
		if twist_now() >= 0:
			fresh()
	online.log_event("wave_reached", {"wave": room})
	mission("wave", room, true)
	# Each hero's first trip to wave 10 pays once.
	if room == HERO_GOAL and hero_best[hero] < HERO_GOAL and not first and not run_kit.has("daily"):
		pay(HERO_PRIZE)
		note("%s 첫 웨이브 %d  +%d 코인" % [CAST[hero][0], HERO_GOAL, HERO_PRIZE])
	items = items.filter(func(o: Item) -> bool: return o.wave + 1 >= room)
	boss = boss_wave(room)
	wave_from = clock
	if not boss:
		drop_king()
	portals = []
	spawn_timer = .62
	rebuild()
	ghost = null
	spawn_left = 0 if boss else mini(36, 5 + 2 * room) + mini(20, endless() * 2)
	if run_kit.get("daily", {}).get("rule") == "crowd":
		spawn_left = spawn_left * 3 / 2
	if not boss and twisted("giant"):
		spawn_left = ceili(spawn_left * TWIST_GIANT_COUNT)
	elif not boss and twisted("pop"):
		spawn_left = ceili(spawn_left * TWIST_POP_MORE)
	spawn_count = 1 if boss else spawn_left
	if relic(RELIC_GUARD) and not first:
		inv = maxf(inv, RELIC_GUARD_TIME)
		act("ring", p.x, p.y, {"col": "#74b8ff", "r": 60.0})
	if first:
		enemy(1, 232, 467, 1.6)
		enemy(1, 105, 496, 2)
		enemy(2, 102, 201, 1.1)
		spawn_left -= 3
	elif room == 2:
		# Place a target on the reflected line, whichever side the previous wave ended on.
		var sy := -1 if p.y > 401 else 1
		var sx := -1 if p.x > 210 else 1
		var x := clampf(p.x, 105, 315)
		var y := p.y + sy * 175
		var far := hypot(p.x - x, p.y - y)
		var nx := (p.x - x) / far
		var ny := (p.y - y) / far
		var ax := x - ny * 12 * sx * sy
		var ay := y + nx * 12 * sx * sy
		var run := hypot(ax - p.x, ay - p.y)
		var vx := (ax - p.x) / run
		var vy := (ay - p.y) / run
		var l := sqrt(31 * 31 - 144)
		var bx := ax - l * vx
		var by := ay - l * vy
		var dot := (vx * (bx - x) + vy * (by - y)) / 961
		_portal(6, x, y, .58)
		_portal(1, bx + 108 * (vx - 2 * dot * (bx - x)), by + 108 * (vy - 2 * dot * (by - y)), .58)
		spawn_left -= 2
		summon()
	elif room == 6:
		var y := 310.0 if p.y > 401 else 490.0
		_portal(10, 210, y, .58)
		_portal(2, 210, y + (-88 if y < 400 else 88), .58)
		spawn_left -= 2
		summon()
	elif boss:
		if not cue("boss_intro"): sample("creature_roar_01", .17)
		_lord()
		if room >= 10:
			summon(3)
		summon(1)
		_escort()
		spawn_timer = 3.4
	else:
		for i in 3:
			summon()
	if not first and not boss and room >= 4 and room % 3 == 1:
		_golden()
	if not first and not boss and INTRO.has(room) and KIND_TIPS.has(INTRO[room]):
		note("새 적  " + KINDS[INTRO[room]][0], GOLD, KIND_TIPS[INTRO[room]], 2.6)
	elif not first and not boss and band_line():
		note("적이 강해져요", RED, band_line(), 2.6)
		chime([392, 523, 392], .06, .04)
	_daily_goal()
	save()
	feats_check()


## Reaching the goal wave of today's challenge pays once a day.
func _daily_goal() -> void:
	var today: Dictionary = run_kit.get("daily", {})
	if today.is_empty() or room < today.goal or daily_paid or daily_day != today.day:
		return
	var prize := daily_prize()
	daily_streak = daily_run() + 1
	daily_last_win = today.day
	daily_paid = true
	daily_wins += 1
	online.log_event("daily_clear", {"day": today.day, "streak": daily_streak})
	bank += prize
	earned += prize
	note("오늘의 도전 성공  +%d 코인" % prize, GOLD, "연속 %d일째" % daily_streak if daily_streak > 1 else "", 2.0)
	sample("handleCoins", .2)


func _portal(type: int, x: float, y: float, t: float, mini := false) -> void:
	var o := Portal.new(x, y)
	o.type = type
	o.mini = mini
	o.t = t
	portals.append(o)


## The boss of this wave walks in: the king or the toy box, or the card king or the big train at boss strength.
func _lord() -> void:
	var kind := boss_kind(room)
	if kind == "king" or kind == "box":
		summon(4)
		return
	summon(FORMS[kind][1] if FORMS.has(kind) else 9 if kind == "card" else 5, true)
	portals[-1].lord = true
	portals[-1].form = kind if FORMS.has(kind) else ""


## Later boss cycles bring company. The king from wave 15 walks in with two crowned teeth, and from wave 25
## with the big train and one crown. The toy box from wave 20 brings the card king, and from wave 30 two crowns too.
## A card king or big train boss from wave 15 brings two crowns, and from wave 25 the other big one.
func _escort() -> void:
	if room < 15:
		return
	if guard_wave(room):
		if room >= KING_RING_FROM:
			summon(5, true)
		else:
			summon(1, false, 1)
		summon(1, false, 0)
	elif boss_kind(room) != "box":
		# The card king and the big train bring two crowned teeth, and from wave 25 the other one of them.
		summon(1, false, 1)
		summon(1, false, 0)
		if room >= 25:
			summon(5 if boss_kind(room) == "card" else 9, true)
	elif room >= 20:
		summon(9, true)
		if room >= 30:
			summon(1, false, 0)
			summon(1, false, 2)


func _special_spawn() -> int:
	var active := []
	for o in foes:
		if o.type >= 5:
			active.append(o.type)
	for o in portals:
		if o.type >= 5:
			active.append(o.type)
	var allowed := []
	for wave in INTRO:
		if wave <= room and INTRO[wave] != 12 and not active.has(INTRO[wave]):
			allowed.append(INTRO[wave])
	if allowed.is_empty() or active.size() >= (1 if room < 4 else 2 if room < 8 else 3 if room < 16 else 4 if room < 24 else 5 + mini(4, endless() / 3)):
		return 0
	if active.is_empty() or rnd.call() < .4 + minf(.3, maxi(0, room - 10) * .015):
		return allowed[int(rnd.call() * allowed.size())]
	return 0


func summon(type := 0, big := false, crown := -1) -> void:
	# From wave 26 a second big one walks in half way through ordinary waves. From 13 the mini boss brings a partner.
	var second := not type and partner(room) > 0 and spawn_left == spawn_count - 2
	var mini := big or not type and (room % 5 == 3 and spawn_left == spawn_count - 1 or room >= 26 and not boss and spawn_left * 2 == spawn_count) or second
	var form := ""
	if not type:
		spawn_left -= 1
		var n: float = rnd.call()
		if second:
			type = partner(room)
			form = partner_kind(room) if FORMS.has(partner_kind(room)) else ""
		elif mini:
			type = MINI_TYPES[mini_kind(room)]
			form = mini_kind(room) if FORMS.has(mini_kind(room)) else ""
		else:
			if spawn_left == spawn_count - 1:
				type = INTRO.get(room, 0)
			if not type:
				type = _special_spawn()
			if not type:
				type = 3 if room >= 2 and n < .24 else 2 if n < .48 else 1
	var pos: Pt
	var far := -1.0
	for j in 40:
		var x: float = 60 + rnd.call() * 300
		var q := Pt.new(x, 165 + rnd.call() * 455)
		keep(q, maxf(51 if type == 6 else 54 if type == 4 else 10, body_r(type, mini)))
		var gap := span(q, p) * .55
		for o in portals:
			gap = minf(gap, span(o, q))
		for o in foes:
			gap = minf(gap, span(o, q))
		if gap > far:
			far = gap
			pos = q
		if gap > 104:
			break
	_portal(type, pos.x, pos.y, .78 if boss else .58, mini)
	portals[-1].crown = crown
	portals[-1].form = form


func enemy(type: int, x: float, y: float, t: float, mini := false, plain := false) -> void:
	var life: int = boss_life() if type == 4 else foe_life(type)
	if mini:
		life = big_life()
	elif type < 4 and twisted("giant"):
		life *= TWIST_GIANT_LIFE
	var e := Foe.new(x, y)
	keep(e, maxf(48 if type == 6 else 53 if type == 4 else 6, body_r(type, mini)))
	e.type = type
	e.mini = mini
	e.t = t
	e.guard = type == 4 and guard_wave(room)
	e.h = life
	e.full = life
	e.r = body_r(type, mini)
	e.cd = KINDS[type][2] * fury() if KINDS.has(type) else [0, 2, 2.4, 3, 1.7][type] * maxf(.56, 1 - room * .018 + maxi(0, 5 - room) * .105)
	if twisted("stars"):
		e.cd *= TWIST_STARS_WAIT
	e.angle = atan2(p.y - e.y, p.x - e.x)
	if e.guard:
		e.slam_wait = SLAM_FIRST
	foes.append(e)
	e.side = 1 if (foes.size() + room) % 2 else -1
	if (room >= ELITE_FROM or twisted("crowns")) and not first and type != 4 and type != 12 and not mini and not plain:
		spawned += 1
		var every := maxi(3, elite_every() - 3) if relic(RELIC_CROWN) else elite_every()
		if twisted("crowns"):
			every = mini(every, TWIST_CROWN_EVERY)
		if spawned % every == 0:
			@warning_ignore("integer_division")
			_crown_up(e, (spawned / every) % (5 if room >= ELITE_MORE else 3))
	if type == 12:
		var other := e.copy()
		other.x = e.x - 99 if e.x > 210 else e.x + 99
		other.t = t + .45
		other.twin = e
		keep(other, body_pad(other, 7))
		e.leader = true
		e.twin = other
		foes.append(other)
		paired.append_array([e, other])


## A crowned elite: twice the life and its rank's own trick. 3 splits in two when it falls, 4 leaves embers.
func _crown_up(e: Foe, rank: int) -> void:
	e.elite = true
	e.h *= 2
	e.full *= 2
	e.rank = rank
	e.shell = rank == 2
	e.born = clock
	chime([1175, 1568], .07, .03)
	# Veterans who have beaten plenty of elites know them already.
	if life_elites < ELITE_TIPS_UNTIL and not elites_told.has(rank):
		elites_told.append(rank)
		note(ELITE_TIPS[rank][0], CROWN_INK[rank], ELITE_TIPS[rank][1], 2.2)


## A card king or big train that leads a boss wave has boss life.
func _make_lord(e: Foe) -> void:
	e.lord = true
	e.h = boss_life()
	e.full = e.h


func spawns(dt: float) -> void:
	run_time += dt
	spawn_timer -= dt
	var count := portals.size() + foes.size()
	if not boss and count == 1 and portals.is_empty() and spawn_left:
		spawn_timer = minf(spawn_timer, .22)
	if boss:
		if spawn_timer <= 0 and count < 5 and foes.any(func(f: Foe) -> bool: return leads(f)):
			summon(1)
			spawn_timer = 3.2
	elif spawn_left and count < crowd_cap() and (spawn_timer <= 0 or not count):
		for i in mini(spawn_left, mini(mini(4, 2 + room / 6), crowd_cap() - count)):
			summon()
		spawn_timer = maxf(.95, 1.95 - room * .07 + maxi(0, 5 - room) * .17)
	for f in portals:
		f.t -= dt
		if dash and f.t <= 0 and f.type in [4, 6, 13]:
			f.t = .01
		if f.t > 0:
			continue
		arrival(f.type if f.type < 14 else 6)
		var had := foes.size()
		enemy(f.type, f.x, f.y, 1.3 + rnd.call() * .8 + maxi(0, 5 - room) * .16, f.mini, f.plain or f.crown >= 0)
		if f.crown >= 0:
			_crown_up(foes[had], f.crown)
		if f.form:
			_form_init(foes[had], f.form)
		if f.lord:
			_make_lord(foes[had])
		for e: Foe in foes.slice(had):
			e.enter = .22
			sprite_effect(e.x, e.y + e.r * .6, 0, e.r * 4)
			if e.mini or e.type == 4:
				act("warpIn", e.x, e.y)
				shake = maxf(shake, 6)
	portals = portals.filter(func(f: Portal) -> bool: return f.t > 0)


## A golden teeth appears on the far side of the field.
func _golden() -> void:
	enemy(1, 210, 215 if p.y > 401 else 590, .6)
	var e: Foe = foes[-1]
	e.gold = true
	e.elite = false
	e.rank = 0
	e.shell = false
	e.h = 2
	e.full = 2
	e.flee = GOLD_STAY
	act("warpIn", e.x, e.y)


## It never attacks. It runs from the player and leaves when its time is up.
func _step_gold(e: Foe, dt: float, moving: bool) -> void:
	e.flee -= dt
	if e.flee <= 0:
		act("warpOut", e.x, e.y)
		e.h = 0
		return
	if moving or e.blink > 0:
		return
	e.stride += dt
	# It heads for the spot across the middle from the player, inside the walls, so it stays in sight.
	var gx := clampf(420 - p.x, 90, 330)
	var gy := clampf(800 - p.y, 230, 600)
	var dx := gx - e.x
	var dy := gy - e.y
	var r := hypot(dx, dy)
	var side := 50 * sin(e.stride * 2.3)
	var go := minf(GOLD_SPEED, r * 3)
	if r > 1:
		e.x += dt * (dx * go - dy * side) / r
		e.y += dt * (dy * go + dx * side) / r
	keep(e, body_pad(e, 6))
	e.angle = atan2(p.y - e.y, p.x - e.x)


func rest_now() -> void:
	clear_barrier()
	pools = []
	quakes = []
	piles = []
	shell_t = 0.0
	ride_t = 0.0
	ride_next = {}
	traps = []
	tracks = []
	shots = []
	portals = []
	msg = {}
	shake = 0
	flash = 0
	add_score(50 * hp)
	pay(15 if boss else 2)
	if boss and not first:
		chest_due = true
		boss_took = clock - wave_from
		# A chapter boss also leaves a relic to choose, after the chest.
		relic_due = room % CHAPTER_WAVES == 0
	if boss:
		chapter_clear()
	tre_rest()
	# A wave cleared without a scratch pays a little extra.
	if not wave_hurt and not first:
		clean_waves += 1
		clean_run += 1
		add_score(CLEAN_SCORE * room)
		var coins := clean_gold()
		pay(coins)
		var healed := ""
		if relic(RELIC_CLEAN) and hp < cap:
			hp += 1
			hp_time = 2
			healed = "%s  ♥ +1" % RELIC_INFO[RELIC_CLEAN][0]
		note("무사 통과 %d연속  +%d 코인" % [clean_run, coins] if clean_run > 1 else "무사 통과  +%d 코인" % coins, ICE, healed)
	elif not first:
		clean_run = 0
	fresh()
	rest = REST_TIME
	mode = "rest"
	warm_big(room + 1)
	if not cue("ui_wave"): beep(500, 1400, .45)
	if record_wave(room + 1):
		chime([784, 988, 1175, 1568], .07, .045)
	# The arena moves first in full view, then the wave banner dims it.
	if index_for(room + 1) != field:
		rest += .95
		warm_field(index_for(room + 1))
		begin_morph(index_for(room + 1))
	# The next chapter's twist is dealt as its banner comes up.
	if room % CHAPTER_WAVES == 0:
		deal_twist(room + 1)


## Clean waves in a row pay one more each, up to the cap.
func clean_gold() -> int:
	return CLEAN_GOLD + mini(clean_run - 1, CLEAN_STEPS)


# Treasures (src/treasure.gd). With none worn tre_lv is empty and every call below changes nothing.
# They draw no shared random numbers: pictures go through act() and add_fx().

## The doll was used, a bubble is up, this wave's first hit has struck, the bird's clock, when this wave began.
var tre_risen := false
var tre_bubble := false
var tre_struck := false
var tre_tick := 0.0
var tre_wave_at := 0.0


func tre_start() -> void:
	tre_lv = tre_worn()
	tre_risen = false
	tre_bubble = false
	tre_struck = false
	tre_tick = 0.0
	tre_wave_at = 0.0


## A new wave: the bubble comes back on its waves, the thunder waits for the first hit again.
func tre_wave() -> void:
	tre_struck = false
	tre_wave_at = time
	if tre(Treasure.BUBBLE) and (room - 1) % int(tre_value(Treasure.BUBBLE)) == 0:
		if not tre_bubble:
			act("ring", p.x, p.y, {"col": "#9fe6ff", "r": 46.0})
		tre_bubble = true


## The charge speed: the wheel on the last heart, the key in a wave's first seconds. 1.0 with neither.
func tre_charge() -> float:
	var k := 1.0
	if tre(Treasure.WHEEL) and hp == 1:
		k *= 1 + tre_value(Treasure.WHEEL) / 100
	if tre(Treasure.KEY) and time - tre_wave_at < tre_value(Treasure.KEY):
		k *= 2
	return k


## The wind-up bird fires a homing star on its clock while there is a foe to chase.
func tre_step(dt: float) -> void:
	if not tre(Treasure.BIRD) or mode != "play":
		return
	tre_tick += dt
	if tre_tick >= tre_value(Treasure.BIRD) and foes.any(func(e: Foe) -> bool: return e.h > 0):
		tre_tick = 0.0
		shoot(1)
		act("ring", p.x, p.y - 40, {"col": GOLD, "r": 22.0})
		chime([1319, 1760], .03, .02)


## A dash leaves: the bomb stays where it began.
func tre_dash() -> void:
	if tre(Treasure.BOMB):
		_bomb("bomb", p.x, p.y, Treasure.BOMB_FUSE, tre_value(Treasure.BOMB), int(tre_value(Treasure.BOMB, true)))


## A dash strikes a foe. The wave's first strike sends the thunder to the closest others.
func tre_hit(e: Foe) -> void:
	if not tre(Treasure.THUNDER) or tre_struck:
		return
	tre_struck = true
	var close := foes.filter(func(o: Foe) -> bool: return o != e and o.h > 0 and span(o, e) < ARC_REACH * 1.5)
	close.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, e) < span(b, e))
	for o: Foe in close.slice(0, int(tre_value(Treasure.THUNDER))):
		add_fx("bolt", e.x, e.y).to = Pt.new(o.x, o.y)
		harm(o, int(tre_value(Treasure.THUNDER, true)), e)
	act("ring", e.x, e.y, {"col": "#ffe066", "r": 60.0})
	chime([1047, 1568, 2093], .03, .03)


## A wall bounce puts charge back into the next dash.
func tre_bounce() -> void:
	if not tre(Treasure.SPRING) or charges >= slots():
		return
	refill += delay() * tre_value(Treasure.SPRING) / 100
	charge_pulse = .1
	if refill >= delay():
		gain(0)


## A landing after three or more foes struck in the dash shakes the floor.
func tre_land() -> void:
	if not tre(Treasure.HAMMER) or dash.contacts < Treasure.HAMMER_HITS:
		return
	var r := tre_value(Treasure.HAMMER)
	for e in foes:
		if e.h > 0 and span(p, e) < r + e.r:
			harm(e, int(tre_value(Treasure.HAMMER, true)), p)
	act("ring", p.x, p.y, {"col": "#ff9d7a", "r": r})
	act("dust", p.x, p.y)
	shake = maxf(shake, 7)
	beep(110, 45, .3, .08)


## A crowned foe or a mini boss falls and bursts.
func tre_pop(e: Foe) -> void:
	if not tre(Treasure.ROCKET):
		return
	var r := tre_value(Treasure.ROCKET)
	act("blast", e.x, e.y, {"r": r * .8})
	act("ring", e.x, e.y, {"col": "#ff93ad", "r": r})
	beep(150, 60, .2)
	for o in foes:
		if o != e and o.h > 0 and span(o, e) < r + o.r:
			harm(o, int(tre_value(Treasure.ROCKET, true)), e)


## A blow about to cost a heart. The bubble takes it instead and pops. True when it was taken.
## The turtle's shell takes the blow, once a wave (twice at mastery 10). At mastery 5 it knocks the close foes.
func _shell_block() -> bool:
	if power() != 10 or shell_left <= 0:
		return false
	shell_left -= 1
	inv = .85
	hp_time = 2
	act("shell_bits", p.x, p.y, {"r": 58.0})
	act("dust", p.x, p.y)
	note("등껍질이 막았어요", SKILL_INK[10])
	beep(240, 120, .12, .05)
	if skill_boost():
		for e in foes:
			if e.h > 0 and span(p, e) < 90 + e.r:
				harm(e, 1, p)
	return true


func tre_block() -> bool:
	if not tre_bubble:
		return false
	tre_bubble = false
	inv = .85
	hp_time = 2
	act("ring", p.x, p.y, {"col": "#9fe6ff", "r": 64.0})
	chime([1175, 880], .04, .03)
	var n := int(tre_value(Treasure.BUBBLE, true))
	if n:
		for e in foes:
			if e.h > 0 and span(p, e) < Treasure.BUBBLE_R + e.r:
				harm(e, n, p)
	note("%s  막았어요" % Treasure.LIST[Treasure.BUBBLE][1], "#9fe6ff")
	return true


## The last heart is gone. The doll stands the hero back up once a run. True when it did.
func tre_rise() -> bool:
	if not tre(Treasure.DOLL) or tre_risen:
		return false
	tre_risen = true
	hp = mini(int(tre_value(Treasure.DOLL)), cap)
	hp_time = 2
	inv = tre_value(Treasure.DOLL, true)
	shots = shots.filter(func(o: Shot) -> bool: return o.own)
	impact(p.x, p.y, 4, GOLD)
	act("ring", p.x, p.y, {"col": GOLD, "r": 90.0})
	note("%s  다시 일어나요" % Treasure.LIST[Treasure.DOLL][1], GOLD)
	chime([523, 659, 784, 1046], .06, .04)
	return true


## A wave is cleared: the magnet pulls in what is left, the lunchbox feeds the hero after a chapter boss.
func tre_rest() -> void:
	if tre(Treasure.MAGNET) and gems.size():
		_item(p, 0, Pt.new(p.x, p.y))
		items[-1].born = -1
		collect()
	if tre(Treasure.LUNCH) and boss and room % CHAPTER_WAVES == 0 and not first:
		var n := int(tre_value(Treasure.LUNCH))
		if hp < cap:
			var had := hp
			hp = mini(cap, hp + n)
			hp_time = 2
			note("%s  ♥ +%d" % [Treasure.LIST[Treasure.LUNCH][1], hp - had], "#ff8079")
		else:
			var coins := int(tre_value(Treasure.LUNCH, true))
			pay(coins)
			note("%s  +%d 코인" % [Treasure.LIST[Treasure.LUNCH][1], coins], GOLD)


## A combo ends: the piggy bank pays part of it.
func tre_combo(n: int) -> void:
	if not tre(Treasure.PIG) or n < Treasure.PIG_FROM:
		return
	var coins := maxi(1, floori(n * tre_value(Treasure.PIG) / 100))
	pay(coins)
	note("%s  +%d 코인" % [Treasure.LIST[Treasure.PIG][1], coins], GOLD, "", 1.2)


## Count towards today's missions. Kinds that keep a best value pass top = true.
func mission(kind: String, n: int, top := false) -> void:
	# Daily runs start part way in, so their waves do not count.
	if first or kind == "wave" and run_kit.has("daily"):
		return
	var list := missions_today()
	for i in 3:
		var m: Array = MISSIONS[list[i]]
		if m[0] != kind or mission_paid[i]:
			continue
		mission_got[i] = maxi(mission_got[i], n) if top else mission_got[i] + n
		if mission_got[i] >= m[2]:
			mission_got[i] = m[2]
			mission_paid[i] = true
			run_missions += 1
			bank += MISSION_GOLD
			earned += MISSION_GOLD
			if not mission_paid.has(false):
				bank += MISSION_ALL
				earned += MISSION_ALL
				dia += MISSION_DIA
				run_dia += MISSION_DIA
				note("오늘의 임무 모두 완료  +%d 코인" % (MISSION_GOLD + MISSION_ALL), GOLD, "%s %d  다이아 +%d" % [m[1], m[2], MISSION_DIA], 2.0)
				if not cue("ui_mission"): chime([523, 659, 784, 1046, 1318], .07, .05)
			else:
				note("오늘의 임무 완료  +%d 코인" % MISSION_GOLD, GOLD, "%s %d" % [m[1], m[2]], 1.6)
				if not cue("ui_mission"): chime([659, 784, 1046], .06, .04)


func pay(n: float) -> void:
	gold_part += n * coin_rate * (1 + GREED_GOLD * greed()) * (1.5 if run_kit.get("gold", false) else 1.0) * (1.25 if power() == 7 else 1.0) * (2.0 if run_kit.get("daily", {}).get("rule") == "rich" else 1.0) * (1 + TALENT_COIN * talent("coin")) * (1 + BOON_GOLD_MORE if boon() == BOON_GOLD else 1.0) * (2.0 if twisted("gold") else 1.0) * (1 + LEVEL_COIN_UP * (mastery_level() - 1))
	var coins := floori(gold_part)
	gold_part -= coins
	bank += coins
	earned += coins
	life_coins += coins
	save()


# Charges, combos, pickups

func gain(dt: float) -> void:
	if (not dash or dt == 0) and charges < slots():
		refill += dt * tre_charge() * (FEVER_CHARGE if fever > 0 else 1.0)
		if refill >= delay():
			refill -= delay()
			charges += 1
			charge_pulse = .16
			if charges == slots():
				refill = 0
			if charges == 1:
				chime([659, 988], .055, .029)
	phase -= dt
	locked -= dt
	charge_pulse = maxf(0, charge_pulse - dt)


func chain(e: Foe) -> void:
	# A fever holds the combo at its top: kills in it count, the number does not climb.
	var held: bool = combo.size() and combo.n >= FEVER_AT
	var n: int = mini(FEVER_AT, combo.n + 1 if combo.size() and combo.left > 0 else 1)
	if dash:
		burst += 1
	var from: int = combo.get("from", score) if n > 1 else score
	combo = {"n": n, "left": WINDOW_TIME + tre_value(Treasure.RATTLE), "multi": burst if dash else 0, "from": from}
	record = maxi(n, record)
	if engine_stars() and not held and n % engine_step() == 0:
		shoot(engine_stars(), false, base_damage())
		if not aug_fx("volley", p.x, p.y, 52.0):
			act("ring", p.x, p.y, {"col": "#ffd15c", "r": 52.0})
	mission("combo", n, true)
	best_combo = maxi(best_combo, n)
	var o := Pop.new(e.x, e.y)
	o.n = n
	o.col = "#ff93ad" if n >= 5 else "#ffbc52" if n >= 3 else "#fff1a7"
	if dash and dash.path.size():
		var seg := dash.path[0]
		o.angle = atan2(seg.b.y - seg.a.y, seg.b.x - seg.a.x)
	else:
		o.angle = atan2(e.y - p.y, e.x - p.x)
	o.badge = _badge_position(e, o.angle, n)
	pops.append(o)
	if pops.size() > 12:
		pops.pop_front()
	shake = minf(6, n + 2)
	tone(n, e.x)
	if n >= 2:
		stamp_time = .32
	if n >= FEVER_AT and fever <= 0:
		start_fever()


## A combo of FEVER_AT: a short fever (core.gd FEVER_*). Sound and pictures only beyond the rules, no rnd.
func start_fever() -> void:
	# The bonus is paid before the doubling starts, so it is the same in every run.
	add_score(FEVER_BONUS * room)
	fever = FEVER_TIME
	fever_from = time
	fevers += 1
	life_fevers += 1
	feats_check()
	if charges < slots():
		charges += 1
		charge_pulse = .16
		if charges == slots():
			refill = 0
	tap("fever")
	# The fever tune takes over while this is on (sound.gd tune_for), once its file is read.
	fever_tune = true
	if not cue("fever_start"): chime([523, 659, 784, 1046, 1318, 1568], .045, .05)


## The fever runs out: the held combo closes and shows what it earned.
func end_fever() -> void:
	fever = 0
	fever_tune = false
	end_combo()
	if not cue("fever_end"): chime([1318, 1046, 784], .05, .035)


## Sparkles the hero sheds while the fever lasts: a few a second where it stands or runs, each drifting up and
## fading. Their colour and drift come from their number, never from a roll.
func fever_step(dt: float) -> void:
	for o in fever_sparks:
		o.t += dt
		o.y -= 26 * dt
	fever_sparks = fever_sparks.filter(func(o: Dictionary) -> bool: return o.t < .55)
	if fever <= 0:
		return
	var k := fevers * 997 + int((time - fever_from) * 24)
	if fever_sparks.is_empty() or fever_sparks[-1].k != k:
		var a := k * 2.399
		var r := 14.0 + (k * 7 % 17)
		fever_sparks.append({"x": p.x + cos(a) * r, "y": p.y - 18 + sin(a) * r * .8, "t": 0.0, "k": k})
		if fever_sparks.size() > 24:
			fever_sparks.pop_front()


## Pick a free spot once. A moving target must not make labels jump sides.
func _badge_position(e: Foe, angle: float, n: int) -> Pt:
	if n < 2:
		return null
	for turn in [1, -1, .62, -.62, 1.38, -1.38]:
		var a: float = angle + turn * (1 if n % 2 else -1) * PI / 2
		var q := Pt.new(e.x + cos(a) * 52, e.y + sin(a) * 52)
		if q.x < 34 or q.x > 386 or q.y < 133 or q.y > 677 or span(p, q) < 50:
			continue
		if foes.any(func(f: Foe) -> bool: return f.h > 0 and span(q, f) < f.r + 23):
			continue
		if pops.any(func(o: Pop) -> bool: return o.badge and span(q, o.badge) < 34):
			continue
		return q
	return null


## Close the combo and, if it was a good one, show what it earned.
func end_combo() -> void:
	# A fever keeps its combo through the end of a wave; end_fever closes it.
	if fever > 0:
		return
	if combo.size():
		tre_combo(combo.n)
	if combo.size() and combo.n >= COMBO_SUM:
		combo_sum = {"n": combo.n, "gain": score - combo.from, "t": 1.4}
		sum_best = maxi(sum_best, combo_sum.gain)
	combo = {}


func tick_chain(dt: float) -> void:
	for c in crowns:
		c.t += dt
		c.x += c.vx * dt
		c.y += c.vy * dt
		c.vy += 900 * dt
	crowns = crowns.filter(func(c: Dictionary) -> bool: return c.t < .8)
	if fever > 0:
		var was := fever
		fever -= dt
		# One second left: a short tick, as the hero starts to blink.
		if was > FEVER_WARN and fever <= FEVER_WARN and fever > 0:
			if not cue("fever_tick"): chime([1568, 1568], .09, .03)
		if combo.size():
			combo.left = maxf(combo.left, WINDOW_TIME)
		if fever <= 0:
			end_fever()
	fever_step(dt)
	show_held_note()
	if combo_sum.size():
		combo_sum.t -= dt
		if combo_sum.t <= 0:
			combo_sum = {}
	if combo.size():
		combo.left -= dt
		if combo.left <= 0:
			end_combo()
	stamp_time = maxf(0, stamp_time - dt)
	for o in pops:
		o.life -= dt
	pops = pops.filter(func(o: Pop) -> bool: return o.life > 0)
	if pierce.size():
		pierce.left -= dt
		if pierce.left <= 0:
			pierce = {}


func _item(e: Pt, value: int, at: Pt) -> void:
	var o := Item.new(at.x, at.y)
	o.value = value
	o.wave = room
	o.born = swipes
	o.at = time
	o.ox = e.x
	o.oy = e.y
	items.append(o)


func drop(e: Foe) -> void:
	var roll: float = rnd.call()
	var value := 2 if leads(e) else 1 if e.mini else 0 if roll < .03 else -1
	# 무사 회복 takes the boss's hearts only, as its card says. Mini bosses keep theirs.
	if value > 1 and relic(RELIC_CLEAN):
		value = -1
	if value >= 0:
		_item(e, value, keep(Pt.new(e.x + (-26 if e.x > 210 else 26), e.y), ITEM_PAD))
	var total := 6 if leads(e) else 2 if e.type == 3 else 1
	if e.type < 4 and not e.mini and twisted("giant"):
		total *= 2
	var count := mini(12, total * (6 if twisted("stars") else 4))
	var angle: float = rnd.call() * TAU
	for i in count:
		var q: Gem
		for j in 10:
			var a: float = angle + TAU * i / count + (rnd.call() - .5) * .34 + j * 2.4
			var radius: float = 23 + rnd.call() * 32 + i % 2 * 13 + (13 if count == 12 else 0)
			q = Gem.new(e.x + cos(a) * radius, e.y + sin(a) * radius)
			keep(q, GEM_PAD)
			var clear := true
			for g in range(maxi(0, gems.size() - 24), gems.size()):
				if span(q, gems[g]) < 19:
					clear = false
					break
			if clear:
				break
		q.v = float(total) * (TWIST_STARS_XP if twisted("stars") else 1.0) / count
		q.ox = e.x
		q.oy = e.y
		q.at = time
		q.span = .19 + .09 * rnd.call()
		q.lift = 12 + rnd.call() * 16
		q.style = i % 3
		gems.append(q)


func usable(o: Item) -> bool:
	return hp < cap if o.value else gems.size() > 0


## Without a stretch of path, only what the hero is standing on.
func collect(a: Pt = null, d := 0.0) -> void:
	if items.is_empty() and gems.is_empty():
		return
	var n := 0.0
	var magnet := false
	var left: Array[Item] = []
	for o in items:
		if o.born == swipes or not usable(o) or (near(o, a, p, d) if a else span(o, p)) > width() + 16:
			left.append(o)
		elif o.value:
			var amount := mini(cap - hp, o.value)
			hp += amount
			hp_time = 2
			note("체력 +%d" % amount, "#ff96ab")
			impact(o.x, o.y, 2, "#ff647e")
			if not cue("pickup_heart"): beep(550, 1100, .22)
		elif magnet:
			left.append(o)
		else:
			magnet = true
			note("경험치 모두 흡수", "#73caff")
			impact(o.x, o.y, 3, "#73caff")
	items = left
	var kept: Array[Gem] = []
	var radius := width() + gem_reach()
	for g in gems:
		if not magnet and (time - g.at < g.span or (near(g, a, p, d) if a else span(p, g)) > radius):
			kept.append(g)
			continue
		if pulls.size() < 32:
			var o := Pull.new()
			o.g = g
			o.start = time
			o.span = .27 if magnet else .115
			pulls.append(o)
		n += g.v
	gems = kept
	if not n:
		return
	var popup: Fx = null
	for o in fx:
		if o.kind == "xp" and o.t > .22:
			popup = o
			break
	if popup:
		popup.t = .4
		popup.x = p.x
		popup.y = p.y
	else:
		popup = add_fx("xp", p.x, p.y)
		popup.vy = -65
	popup.amount += 4 * n
	xp += n * (1 + TALENT_XP * talent("xp")) * (1 + BOON_XP_MORE if boon() == BOON_XP else 1.0) * (2.0 if relic(RELIC_LOW) and hp < cap else 1.0) * (1 + tre_value(Treasure.MAGNET) / 100)
	streak = (streak + 1) % 8 if time - last_chirp < .28 else 0
	last_chirp = time
	if not cue("pickup_gem", 0, 1.06 + .085 * streak): sample("item_gem_01", .076, 1.06 + .085 * streak, .035, "pickup")
	if n >= 1 or streak == 4:
		pluck(1175, .11, .016, "sine", .036, 1568)
	while xp >= need() and (pool_now().size() or evolve_ready().size()):
		xp -= need()
		act("level", p.x, p.y + 10)
		rank += 1
		stock += 1
		beep(730, 1640, .32)


# Augments

## Swap the three cards for others, once a run. The first two guided picks stay as they are.
func can_reroll() -> bool:
	return rerolls > 0 and mode == "pick" and choices.size() and choices[0] >= 0 and choices[0] < RELIC and rank - stock >= 2


func reroll() -> void:
	if not can_reroll():
		return
	rerolls -= 1
	var pool := pool_now().filter(func(i: int) -> bool: return not choices.has(i))
	var old := choices.duplicate()
	choices = old.filter(func(i: int) -> bool: return i >= EVO)
	while pool.size() and choices.size() < 3:
		choices.append(pool.pop_at(int(rnd.call() * pool.size())))
	# Too few new ones left: fill up with the old cards.
	for i in old:
		if choices.size() < 3 and not choices.has(i):
			choices.append(i)
	roll_rares()
	buttons = []
	reveal = ui_time
	if not cue("ui_cards"): sample("reveal", .6, 1.15)


func choose(chained := false) -> void:
	if not stock or dash or drag or not mode in ["play", "rest"]:
		return
	var pool := pool_now()
	choices = []
	var add := func(i: int) -> void:
		if pool.has(i) and choices.size() < 3:
			pool.erase(i)
			choices.append(i)
	var prior := pool.filter(func(i: int) -> bool: return levels[i] > 0)
	var ready := evolve_ready()
	if ready.size():
		choices.append(EVO + ready[0])
	if rank - stock == 0:
		for i in [7, 5, 8]:
			add.call(i)
	elif rank - stock == 1:
		for i in [16, 15, 14]:
			add.call(i)
	else:
		if prior.size():
			add.call(prior[int(rnd.call() * prior.size())])
		var build := [8, 11, 12, 13, 14, 15, 16, 17, 19, 20]
		add.call(build[int(rnd.call() * build.size())])
	while pool.size() and choices.size() < 3:
		add.call(pool[int(rnd.call() * pool.size())])
	if choices.is_empty():
		stock = 0
		return
	roll_rares()
	buttons = []
	back = mode
	mode = "pick"
	reveal = ui_time
	if not chained:
		if not cue("ui_cards"): sample("reveal", .6)


## Which of the cards on offer come up rare: two levels in one pick. The two guided picks never do.
func roll_rares() -> void:
	rares = []
	if rank - stock < 2:
		return
	for k: int in choices:
		if k >= 0 and k < EVO and LIMIT[k] - levels[k] >= 2 and rnd.call() < rare_chance():
			rares.append(k)


## Three start boons to choose from at the start of a normal run.
func offer_boons() -> void:
	var held := BOON_AUGS.filter(func(k: int) -> bool: return levels[k] == 0)
	boon_aug = held[int(rnd.call() * held.size())] if held.size() else -1
	var pool := BOONS.filter(func(k: int) -> bool: return k != BOON_AUG or boon_aug >= 0)
	choices = []
	while pool.size() and choices.size() < 3:
		choices.append(pool.pop_at(int(rnd.call() * pool.size())))
	rares = []
	buttons = []
	back = mode
	mode = "pick"
	reveal = ui_time
	if not cue("ui_cards"): sample("reveal", .6)


func take_boon(k: int) -> void:
	run_kit.boon = k
	if k == BOON_AUG and boon_aug >= 0:
		levels[boon_aug] = 1
		if not perks.has(boon_aug):
			perks.append(boon_aug)
		note("%s  Lv.1" % AUGMENTS[boon_aug], ICE)
	elif k == BOON_HEART:
		cap += 1
		hp = cap
		hp_time = 2
		note("하트 +1  ♥ %d / %d" % [hp, cap], "#ff8079")
	elif k == BOON_REROLL:
		rerolls += BOON_REROLLS
		note("다시 뽑기 +%d번" % BOON_REROLLS, ICE)
	else:
		note(boon_title(k), GOLD)


func boon_title(k: int) -> String:
	match k:
		BOON_AUG: return "강화 하나 들고 출발"
		BOON_HEART: return "하트 +1"
		BOON_GOLD: return "코인 +%d%%" % roundi(BOON_GOLD_MORE * 100)
		BOON_XP: return "경험치 +%d%%" % roundi(BOON_XP_MORE * 100)
		BOON_REROLL: return "다시 뽑기 +%d번" % BOON_REROLLS
		BOON_RARE: return "희귀 카드 더 자주"
	return ""


func boon_line(k: int) -> String:
	match k:
		BOON_AUG: return "%s Lv.1로 시작해요" % AUGMENTS[boon_aug] if boon_aug >= 0 else ""
		BOON_HEART: return "이번 판 최대 하트 +1칸"
		BOON_GOLD: return "이번 판 코인을 더 받아요"
		BOON_XP: return "경험치 조각을 더 받아요"
		BOON_REROLL: return "강화 카드를 더 바꿀 수 있어요"
		BOON_RARE: return "희귀 카드 확률 %d%% → %d%%" % [roundi(RARE_CHANCE * 100), roundi(RARE_BOON_CHANCE * 100)]
	return ""


func open_chest() -> void:
	chest_due = false
	rares = []
	choices = [CHEST_GOLD, MERCH_HEART, MERCH_LEVEL] if merchant_wave() else [CHEST_GOLD, CHEST_HEART, CHEST_LEVEL]
	if merchant_wave():
		chime([1319, 1047], .16, .05)
	buttons = []
	back = mode
	mode = "pick"
	reveal = ui_time
	if not cue("ui_chest"): sample("reveal", .6, .9)


func merchant_line() -> String:
	return MERCH_LINES[(room / 10 - 1) % MERCH_LINES.size()]


## Whether the five waves holding this one end with the merchant.
static func merchant_ahead(n: int) -> bool:
	@warning_ignore("integer_division")
	var end := ((n - 1) / 5 + 1) * 5
	return end >= 10 and end % 10 == 0


func merchant_wave() -> bool:
	return room >= 10 and room % 10 == 0


## What a merchant's card costs, and whether it can be had now.
func price(k: int) -> int:
	return MERCH_HEART_COST if k == MERCH_HEART else MERCH_LEVEL_COST if k == MERCH_LEVEL else 0


func can_buy(k: int) -> bool:
	return bank >= price(k) and (k != MERCH_LEVEL or pool_now().size() > 0)


func chest_gold() -> int:
	return 20 + 2 * room


## What a chest gives. A level chest with nothing left to learn and no evolution ready pays gold instead.
func open_reward(k: int) -> void:
	if k == CHEST_GOLD or k == CHEST_LEVEL and pool_now().is_empty() and evolve_ready().is_empty():
		pay(chest_gold())
		note("코인 주머니  +%d 코인" % chest_gold())
	elif k == MERCH_HEART:
		run_buys += 1
		life_buys += 1
		bank -= MERCH_HEART_COST
		cap += 1
		hp = cap
		hp_time = 2
		note("큰 하트  ♥ %d / %d" % [hp, cap], "#ff8079", "-%d 코인" % MERCH_HEART_COST)
	elif k == MERCH_LEVEL:
		run_buys += 1
		life_buys += 1
		bank -= MERCH_LEVEL_COST
		rank += 2
		stock += 2
		note("강화 두 번", ICE, "-%d 코인" % MERCH_LEVEL_COST)
	elif k == CHEST_HEART:
		if hp >= cap:
			cap += 1
		hp = mini(cap, hp + 2)
		hp_time = 2
		note("하트 상자  ♥ %d / %d" % [hp, cap], "#ff8079")
	else:
		rank += 1
		stock += 1
		note("강화 상자", ICE)


func take(k: int) -> void:
	if mode != "pick" or not choices.has(k):
		return
	if BOONS.has(k):
		buttons = []
		mode = back
		take_boon(k)
		sample("reveal", .6, 1.25)
		if stock:
			choose(true)
		return
	if k >= RELIC:
		take_relic(k - RELIC)
		return
	if k >= EVO:
		take_evolution(k - EVO)
		return
	if k < 0 and not can_buy(k):
		sample("metal_01", .1, .6)
		return
	if k < 0:
		buttons = []
		mode = back
		life_chests += 1
		mission("chests", 1)
		open_reward(k)
		feats_check()
		sample("reveal", .6, 1.25)
		if stock:
			choose(true)
		return
	var last := slots()
	var part := refill / delay()
	var up := mini(2 if rares.has(k) else 1, LIMIT[k] - levels[k])
	levels[k] += up
	online.log_event("upgrade_pick", {"id": k, "level": levels[k]})
	stock -= 1
	if k == 18:
		cap = maxi(2, cap - up)
		hp = mini(hp, cap)
		hp_time = 2
	if not perks.has(k):
		perks.append(k)
	charges += slots() - last
	refill = part * delay()
	if pool_now().is_empty() and evolve_ready().is_empty():
		stock = 0
	buttons = []
	mode = back
	sample("reveal", .6, 1.25)
	best_pairs = maxi(best_pairs, pairs_done())
	feats_check()
	var mate := pair_of(k)
	if levels[k] == 1 and mate >= 0:
		note("궁합 완성  점수 +%d%%" % roundi(PAIR_SCORE * 100 * pairs_done()), GOLD, "%s + %s" % [AUGMENTS[mate], AUGMENTS[k]], 2.2)
		chime([659, 880, 1175], .06, .04)
	elif up > 1:
		note("희귀  %s  Lv.%d" % [AUGMENTS[k], levels[k]], "#c39bff")
		chime([988, 1319], .05, .03)
	else:
		note("%s  Lv.%d" % [AUGMENTS[k], levels[k]], ICE)
	if stock:
		choose(true)


func take_evolution(i: int) -> void:
	evolved.append(i)
	online.log_event("upgrade_pick", {"id": EVO + i, "level": 1})
	stock -= 1
	if pool_now().is_empty() and evolve_ready().is_empty():
		stock = 0
	buttons = []
	mode = back
	sample("reveal", .6, 1.25)
	note("진화  %s" % EVOLVE[i][2], GOLD, "%s + %s" % [AUGMENTS[EVOLVE[i][0]], AUGMENTS[EVOLVE[i][1]]], 2.2)
	chime([659, 880, 1175, 1568], .06, .04)
	if stock:
		choose(true)


## Three relics not held yet, drawn from the run's random numbers like the cards.
func open_relics() -> void:
	relic_due = false
	var pool := range(RELIC_INFO.size()).filter(func(i: int) -> bool: return not relics.has(i))
	choices = []
	while pool.size() and choices.size() < 3:
		choices.append(RELIC + pool.pop_at(int(rnd.call() * pool.size())))
	if choices.is_empty():
		return
	rares = []
	buttons = []
	back = mode
	mode = "pick"
	reveal = ui_time
	if not cue("ui_cards"): sample("reveal", .6, .8)


func take_relic(i: int) -> void:
	if relics.has(i):
		return
	relics.append(i)
	buttons = []
	mode = back
	if i == RELIC_HEART:
		cap += 1
		hp = mini(cap, hp + 1)
		hp_time = 2
	elif i == RELIC_GLASS:
		cap = maxi(2, cap - RELIC_GLASS_HEARTS)
		hp = mini(hp, cap)
		hp_time = 2
	elif i == RELIC_BEAT:
		charges = mini(charges, slots())
	var info: Array = RELIC_INFO[i]
	note("유물  %s" % info[0], GOLD, info[1], 2.2)
	sample("reveal", .6, 1.25)
	chime([523, 784, 1047, 1568], .06, .04)
	if stock:
		choose(true)


func shoot(n := -1, capped := false, power := 1) -> void:
	if n < 0:
		n = levels[3]
		capped = true
	if capped and dash:
		n = mini(n, star_cap() - dash.stars)
		dash.stars += maxi(0, n)
	if n <= 0:
		return
	var targets := foes.filter(func(e: Foe) -> bool: return e.h > 0)
	if targets.is_empty():
		return
	targets.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, p) < span(b, p))
	for j in n:
		var t: Foe = targets[j % targets.size()]
		var a: float = atan2(t.y - p.y, t.x - p.x) + (j - (n - 1) / 2.0) * .32
		var o := _shot(p, a, 390)
		o.own = true
		o.target = t
		o.magic = true
		o.power = power


func _shot(at: Pt, a: float, speed: float, owner: Foe = null) -> Shot:
	var o := Shot.new(at.x, at.y)
	o.vx = cos(a) * speed
	o.vy = sin(a) * speed
	o.owner = owner
	shots.append(o)
	return o


func reflect(o: Shot) -> void:
	var target: Foe = null
	for e in foes:
		if e.h > 0 and (not target or span(e, o) < span(target, o)):
			target = e
	var a := atan2(target.y - o.y, target.x - o.x) if target else atan2(-o.vy, -o.vx)
	o.vx = cos(a) * 520
	o.vy = sin(a) * 520
	o.own = true
	impact(o.x, o.y, 1, GOLD)
	beep(840, 1540)
	add_score(10)


# Damage

func push(angle: float, speed: float) -> void:
	shove = {"x": cos(angle) * speed, "y": sin(angle) * speed, "t": .2}


func kick(x: float, y: float, n: float) -> void:
	punch_x = clampf(punch_x + x * n, -12, 12)
	punch_y = clampf(punch_y + y * n, -12, 12)


func hurt(moving: bool, why := "알 수 없는 공격", src: Pt = null, poison := false, angle := NONE) -> void:
	# A fever lets every blow pass, telegraphed or not, with no knock back and no stop.
	if fever > 0:
		return
	# A blow that reaches the hero mid-dash is a dodge at the last moment. Bullets count as a barrage instead.
	if moving and phase <= 0 and inv <= 0 and hp > 0 and not poison and angle == NONE and time - dodge_at > 1:
		dodge_at = time
		dodges += 1
		life_dodges += 1
		mission("dodges", 1)
		feats_check()
		var bonus := DODGE_SCORE * room
		add_score(bonus)
		prize = {"why": "회피 성공", "until": time + 1.05, "n": bonus, "head": "아슬아슬"}
		if relic(RELIC_DODGE) and charges < slots():
			charges += 1
			charge_pulse = .16
			if charges == slots():
				refill = 0
		chime([880, 1175], .04, .025)
	if moving or phase > 0 or inv > 0 or hp <= 0:
		return
	if tre_block() or _shell_block():
		return
	hp -= 1
	run_hits += 1
	buzz(70)
	wave_hurt = true
	hp_time = 2
	inv = .85
	flash = HURT_TIME
	shake = 11
	hero_flash = .16
	beep(180, 48, .32, .11)
	haptic(45)
	act("heart", p.x, p.y - 64)
	hurt_burst(src, angle)
	if hp:
		if power() == 5:
			trunk = Pt.new(p.x, p.y)
		zoom = maxf(zoom, .03)
		if not poison:
			push(angle if angle != NONE else atan2(p.y - src.y, p.x - src.x) if src and span(p, src) > 1 else PI / 2, 520)
	particles(p.x, p.y, "#db8aff" if poison else RED)
	if poison:
		note("물웅덩이  −1", "#dda0ff")
	if hp == 1:
		note("마지막 하트", RED)
	if not hp and tre_rise():
		return
	if not hp:
		demise = {"x": p.x, "y": p.y, "src": Pt.new(src.x, src.y) if src else null, "why": why, "t": ui_time}
		mode = "dying"
		drag = null
		dash = null
		pressed = {}
		ghost = null
		buttons = []
		msg = {}
		save()
		pending_tone = {}
		if not cue("hero_down"): sample("death", .6)


func revive_cost() -> int:
	return 30 + 5 * room


func end_death() -> void:
	buttons = []
	mode = "revive" if not revived and (bank >= revive_cost() or ads.can_show()) else "lost"
	if mode == "lost":
		mastery_award()
		save()
		board_submit()
		online.log_event("run_end", {"wave": room, "score": score, "time": roundi(run_time), "cause": demise.get("why", "그만하기"), "hero": hero})


## A rewarded ad on the result screen doubles this run's coins, once.
func double_coins() -> void:
	if doubled or earned <= 0 or mode != "lost":
		return
	doubled = true
	bank += earned
	earned *= 2
	online.log_event("double_coins", {"coins": earned})
	save()


## One second chance per run, paid in coins or, when free, by a rewarded ad.
func revive(free := false) -> void:
	if mode != "revive" or (not free and bank < revive_cost()):
		return
	if not free:
		bank -= revive_cost()
	revived = true
	online.log_event("revive", {"wave": room, "cost": revive_cost()})
	# Never past the cap: 유리 몸 or greed can leave only 2.
	hp = mini(3, cap)
	hp_time = 2
	inv = 2.5
	shots = []
	pools = []
	quakes = []
	traps = []
	tracks = []
	shake = 0
	flash = 0
	for e in foes:
		e.aim = null
		e.rush = null
		e.lay = null
		e.rounds = 0
		e.swing = false
		e.volley = null
		e.t = maxf(e.t, 1.6)
	fresh()
	demise = {}
	buttons = []
	mode = "play"
	impact(p.x, p.y, 5, GOLD)
	save()
	if not cue("hero_revive"): sample("revive", .6)


func give_up() -> void:
	buttons = []
	mode = "lost"
	mastery_award()
	save()
	board_submit()
	online.log_event("run_end", {"wave": room, "score": score, "time": roundi(run_time), "cause": demise.get("why", "그만하기"), "hero": hero})


func harm(e: Foe, n: int, source: Pt, direct := false) -> void:
	if not vulnerable(e, source) or ward(e) or e.type == 12 and not direct or e.h <= 0:
		return
	# A tough elite's shell takes the first hit and breaks.
	if e.shell:
		e.shell = false
		e.blink = .13
		# Shake and particles stay as they were: both draw on the shared random numbers.
		shake = 4
		var mid := e.y - e.r * .55
		particles(e.x, mid, "#c9a6ff", 12)
		act("ring", e.x, mid, {"col": CROWN_INK[2], "r": e.r * 3.2})
		sample("metal_01", .16, .7)
		chime([392, 330], .05, .035)
		if not levels[19]:
			return
	var before := e.h
	e.h -= n
	if not direct and e.h > 0:
		sprite_effect(e.x, e.y, 1, e.r * 4)
	# A gold-crowned elite rings like a piggy bank when it takes a hit and stands.
	if e.elite and e.rank == 0 and e.h > 0:
		act("ring", e.x, e.y - e.r * .55, {"col": CROWN_INK[0], "r": e.r * 2.0})
		chime([1568, 2093], .04, .03)
	if e.guard and e.h > 0 and ceili(before * 4.0 / e.full) > ceili(e.h * 4.0 / e.full):
		e.volley = Timed.new(e.x, e.y)
		e.volley.t = .45
		if not e.leap:
			e.warp = true
	if e.guard and not e.rage and e.h > 0 and e.h <= e.full / 2.0:
		_enrage(e)
	elif e.type == 4 and not e.guard and not e.rage and e.h > 0 and e.h <= e.full / 2.0:
		_enrage_box(e)
	elif e.form and (room >= 8 or e.lord) and not e.rage and e.h > 0 and e.h <= e.full / 2.0:
		_enrage_form(e)
	elif e.mini and (e.type == 5 or e.type == 9) and (room >= 8 or e.lord) and not e.rage and e.h > 0 and e.h <= e.full / 2.0:
		_enrage_big(e)
	var far := span(e, source)
	if not far:
		far = 1
	e.kick = Pt.new((e.x - source.x) / far, (e.y - source.y) / far)
	e.blink = .13
	shake = 4
	if e.mini:
		particles(e.x, e.y, "#bad2dc", 9)
		sample("metal_01", .12, .86)
	elif e.h > 0 and not direct:
		particles(e.x, e.y, RED, 8)
	if not direct:
		strike(e.x, burst, e.h <= 0)
	if e.h > 0:
		return
	if dash and e.elite:
		dash.crowned += 1
	if dash and direct:
		dash.kos += 1
		if dash.ric:
			dash.bank_kill = true
	if e.type == 11:
		impact(e.x, e.y, 4, GOLD)
		beep(170, 50)
		var wave := add_fx("ring", e.x, e.y)
		wave.r = 98
		wave.col = GOLD
		for o in foes:
			if o != e and o.h > 0 and span(o, e) < 98:
				harm(o, 2, e)
	if twisted("pop"):
		_twist_pop(e)
	if e.elite and e.rank == 3:
		_split_up(e)
	if e.elite and e.rank == 4:
		_embers(e)
	if e.elite or e.mini:
		tre_pop(e)
	var big := e.type == 4 or e.mini
	var speed := 260.0 if big else 470.0 + 30 * mini(5, burst)
	if corpses.size() < 8:
		var body := Corpse.new()
		body.e = e.copy()
		body.vx = e.kick.x * speed
		body.vy = e.kick.y * speed
		body.life = .46 if big else .27
		body.spin = (-1 if e.kick.x < 0 else 1) * (.7 if big else 3.4)
		corpses.append(body)
	if big:
		for i in 3:
			act("blast", e.x + (i - 1) * e.r * .8, e.y + (-12 if i % 2 else 10), {"r": 64.0 if leads(e) else 46.0, "delay": .1 + i * .11})
	# The camera leans in on the last enemy of a wave.
	var last := leads(e) or not boss and not spawn_left and portals.is_empty() and not foes.any(func(o: Foe) -> bool: return o != e and o.h > 0)
	if last and not first:
		finale = {"x": e.x, "y": e.y, "t": 0.0, "n": .17 if leads(e) else .12}
		finish_sound()
	chain(e)
	drop(e)
	kills += 1
	life_kills += 1
	mission("kills", 1)
	if leads(e):
		life_bosses += 1
		mission("bosses", 1)
		boss_cleared()
		buzz(180)
	feats_check()
	add_score(100 * room)
	pay(10 if leads(e) else 2 if e.type == 3 else 1)
	if e.elite:
		life_elites += 1
		run_elites += 1
		mission("elites", 1)
		pay(2 + (RELIC_CROWN_GOLD if relic(RELIC_CROWN) else 0) + (TWIST_CROWN_GOLD if twisted("crowns") else 0))
		add_score(100 * room)
		# Chips in the crown's colour burst from where it fell.
		act("ring", e.x, e.y - e.r * .55, {"col": CROWN_INK[e.rank], "r": e.r * 2.4})
		crowns.append({"x": e.x, "y": e.y - e.r, "vx": 70.0 if e.x < 210 else -70.0, "vy": -330.0, "t": 0.0, "rank": e.rank})
		chime([784, 1047, 1319], .045, .035)
	if e.gold:
		pay(GOLD_PRIZE)
		note("황금 딱딱이  +%d 코인" % GOLD_PRIZE)
		chime([988, 1318, 1568], .05, .03)
	if power() == 1 and kills % bear_every() == 0:
		_item(e, 1, keep(Pt.new(e.x, e.y), ITEM_PAD))


func bash(e: Foe, s: Seg) -> void:
	var angle := atan2(s.b.y - s.a.y, s.b.x - s.a.x)
	var damage := direct_damage(e, s)
	dash.hit[e] = true
	if e.type == 12 and e.twin and e.twin.h > 0:
		if not dash.hit.has(e.twin):
			e.blink = .13
			return
		harm(e.twin, e.twin.h, s.a, true)
	harm(e, damage, s.a, true)
	if e.h <= 0:
		_dash_kill(e)
	if levels[11] and e.type != 4 and not shield(e) and e.type != 13:
		var q := Pt.new(e.x, e.y)
		for i in 12:
			q.x += cos(angle) * 7
			q.y += sin(angle) * 7
			keep(q, body_pad(e, 8))
			var other: Foe = null
			for o in foes:
				if o != e and o.h > 0 and span(o, q) < o.r + 14:
					other = o
					break
			if other:
				impact(q.x, q.y, 1, GOLD)
				harm(other, 1, q)
				break
		if e.h > 0:
			e.x = q.x
			e.y = q.y


## The bat earns a dash on its fourth hit. The dragon's first hit arcs to two more foes.
func hero_hit(e: Foe) -> void:
	if power() == 0 and refill_hit(dash.contacts) and charges < slots():
		charges += 1
		charge_pulse = .16
		if charges == slots():
			refill = 0
		note("%s   돌진 +1" % CAST[hero][0], ICE)
		chime([659, 988], .05, .04)
	if power() == 3 and dash.contacts == 1:
		var close := foes.filter(func(o: Foe) -> bool: return o != e and o.h > 0 and span(o, e) < zap_reach())
		close.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, e) < span(b, e))
		for o: Foe in close.slice(0, zap_count()):
			add_fx("bolt", e.x, e.y).to = Pt.new(o.x, o.y)
			harm(o, 1, e)
	if power() == 8:
		freeze(e, chill_time())
	if power() == 11:
		_punch(e, p, punch_push(), punch_wall())
	if power() == 12 and dash.contacts == INK_AT:
		_ink(e)
	# The armed bunny: every foe the dash strikes gives a dash back.
	if armed and hero == 9 and charges < slots():
		charges += 1
		charge_pulse = .16
		if charges == slots():
			refill = 0
		act("ring", p.x, p.y, {"col": SKILL_INK[9], "r": 44.0})
		chime([784, 1175], .04, .03)


func finish_dash() -> void:
	var d := dash
	var clean := foes.all(func(e: Foe) -> bool: return e.h <= 0) and portals.is_empty() and not spawn_left
	var bull := d.crossed.any(func(o: Shot) -> bool: return o.owner and d.hit.has(o.owner) and o.owner.h <= 0)
	var why := "연속 처치" if d.kos >= 3 else "반사 처치" if d.bank_kill else "탄막 돌파" if bull else "전멸" if clean and d.kos else ""
	if why:
		var bonus := 450 if daily_rule() == "trick" else 150
		prize = {"why": why, "until": time + 1.05, "n": bonus, "head": "완벽한 돌진"}
		add_score(bonus)
		if charges < slots():
			refill += delay() * .18
			if refill >= delay():
				gain(0)
		chime([784, 988, 1318], .045, .022)
		if levels[13]:
			shoot(PERFECT_STARS, false, base_damage())
			if not aug_fx("volley", p.x, p.y, 64.0):
				act("ring", p.x, p.y, {"col": "#ffe884", "r": 64.0})
		if relic(RELIC_MAGNET) and gems.size():
			# A magnet at the hero's feet, picked up at once.
			_item(p, 0, Pt.new(p.x, p.y))
			items[-1].born = -1
			collect()
	if levels[14]:
		var o := Fire.new()
		o.segs = d.history
		# What this dash already struck does not burn on the same pass.
		o.hit = d.hit.duplicate()
		o.t = BLAZE_LIFE if evo(2) else FIRE_LIFE
		o.life = o.t
		fires.append(o)


## A dash kill sets off chain lightning and fireworks. What they knock out sets off nothing more.
func _dash_kill(e: Foe) -> void:
	if levels[16]:
		var r: float = POP_R[levels[16]]
		act("blast", e.x, e.y, {"r": r * .8})
		act("ring", e.x, e.y, {"col": "#ffb35c", "r": r})
		beep(150, 60, .2)
		var fell := []
		for o in foes:
			if o != e and o.h > 0 and span(o, e) < r + o.r:
				harm(o, pop_damage(), e)
				if o.h <= 0:
					fell.append(o)
		if evo(4):
			_pop_again(fell, 1)
	if levels[15]:
		var done := _arc(e)
		if done.size() > 1:
			chime([1319, 1760, 2093].slice(0, mini(3, done.size() - 1)), .03, .03)


## The fireworks twist: any toy that falls bursts and knocks 1 off those next to it. What that knocks out bursts
## too, up to POP_CHAIN deep. Only act() pictures, so no shared random numbers are drawn.
var twist_depth := 0


func _twist_pop(e: Foe) -> void:
	act("blast", e.x, e.y, {"r": TWIST_POP_R * .8})
	act("ring", e.x, e.y, {"col": "#ffb35c", "r": TWIST_POP_R})
	if twist_depth >= POP_CHAIN:
		return
	twist_depth += 1
	for o in foes:
		if o != e and o.h > 0 and span(o, e) < TWIST_POP_R + o.r:
			harm(o, 1, e)
	twist_depth -= 1


## The fireworks evolution: what a pop knocks out pops too, a little smaller, up to POP_CHAIN deep.
func _pop_again(fell: Array, depth: int) -> void:
	var r: float = POP_R[levels[16]] * .8
	var more := []
	for e: Foe in fell:
		act("ring", e.x, e.y, {"col": "#ffb35c", "r": r})
		for o in foes:
			if o != e and o.h > 0 and span(o, e) < r + o.r:
				harm(o, pop_damage(), e)
				if o.h <= 0:
					more.append(o)
	if more.size() and depth < POP_CHAIN:
		_pop_again(more, depth + 1)


## 연쇄 번개, from a dash kill and (the evolution) from any hit: levels[15] jumps, each to the nearest enemy whose
## edge is within BOLT_REACH. The bolt is BOLT_W wide and hits what it crosses on the way too, once a chain.
## Returns every enemy the chain reached, e first.
func _arc(e: Foe) -> Dictionary:
	var from: Foe = e
	var done := {e: true}
	for j in levels[15]:
		var next: Foe = null
		for o in foes:
			if o.h > 0 and not done.has(o) and span(o, from) < BOLT_REACH + o.r and (not next or span(o, from) < span(next, from)):
				next = o
		if not next:
			break
		done[next] = true
		var bolt := add_fx("bolt", from.x, from.y)
		bolt.to = Pt.new(next.x, next.y)
		bolt.size = BOLT_W
		var d := span(from, next)
		var crossed := []
		for o in foes:
			if o.h > 0 and not done.has(o) and d > .5 and near(o, from, next, d) < BOLT_W / 2 + o.r:
				crossed.append(o)
		harm(next, base_damage(), from)
		for o: Foe in crossed:
			done[o] = true
			harm(o, base_damage(), from)
		from = next
	return done


func pop_damage() -> int:
	return levels[16] + rank / 12


func star_damage() -> int:
	return (levels[1] + 1) / 2 + (NOVA_DAMAGE if evo(0) else 0)


func mirror_damage() -> int:
	return 1 + levels[9]


## Homing stars one dash may send: the start and the wall bounces share this.
func star_cap() -> int:
	return 2 * levels[3] * (2 if evo(1) else 1)


## Split shards fly out from the first enemy a dash strikes.
func _split(e: Foe, seg: Seg) -> void:
	dash.split = true
	var a := atan2(seg.b.y - seg.a.y, seg.b.x - seg.a.x)
	for j in 2 * levels[17]:
		var turn: float = [.55, -.55, 1.1, -1.1][j]
		var o := _shot(Pt.new(e.x + cos(a + turn) * (e.r + 14), e.y + sin(a + turn) * (e.r + 14)), a + turn, 520)
		o.own = true
	act("ring", e.x, e.y, {"col": "#9fe6ff", "r": e.r * 2.2})
	chime([988, 1319], .03, .03)


## 강타: the first enemy a dash strikes sends a quake ring that hits and shoves those around it.
func _slam(e: Foe) -> void:
	var r: float = HAMMER_R[mini(levels[5], LIMIT[5])]
	for o in foes:
		if o != e and o.h > 0 and span(o, e) < r + o.r:
			harm(o, levels[5], e)
			throw(o, e, HAMMER_PUSH, 0)
	if not aug_fx("quake", e.x, e.y, r):
		act("blast", e.x, e.y, {"r": r * .7})
		act("ring", e.x, e.y, {"col": "#ff8a6a", "r": r})
		act("dust", e.x, e.y)
	beep(130, 50, .22)


## 질풍: the dash sets off with a gust that hits and pushes back whatever stands close.
func _gust() -> void:
	var r: float = GUST_R[mini(levels[7], LIMIT[7])]
	for o in foes:
		if o.h > 0 and span(o, p) < r + o.r:
			harm(o, gust_damage(), p)
			throw(o, p, GUST_PUSH, 0)
	if aug_fx("gust", p.x, p.y, r):
		return
	var wave := add_fx("ring", p.x, p.y)
	wave.col = "#6fe0c4"
	wave.r = r
	act("ring", p.x, p.y, {"col": "#8ff0d6", "r": r * .75})
	act("dust", p.x, p.y)


## 도탄: each wall bounce sends a shockwave from where the hero struck the wall.
func _wall_shock() -> void:
	var r: float = WALL_R[mini(levels[0], LIMIT[0])]
	for o in foes:
		if o.h > 0 and span(o, p) < r + o.r:
			harm(o, wall_damage(), p)
	if aug_fx("wall", p.x, p.y, r):
		return
	var wave := add_fx("ring", p.x, p.y)
	wave.col = "#5fd6b0"
	wave.r = r
	act("ring", p.x, p.y, {"col": "#93e6c6", "r": r * .8})


## 도탄's shockwave damage and 질풍's gust damage.
func wall_damage() -> int:
	@warning_ignore("integer_division")
	return (levels[0] + 1) / 2


func gust_damage() -> int:
	return 2 if levels[7] >= LIMIT[7] else 1


# Enemy behaviour

func _in_swing(e: Foe, q: Pt) -> bool:
	var r := span(e, q)
	return r <= MELEE[e.type] and (q.x - e.x) * cos(e.angle) + (q.y - e.y) * sin(e.angle) >= r * .5


func _melee_step(e: Foe, moving: bool) -> void:
	var far: float = MELEE[e.type]
	if not e.swing:
		if e.t > .65:
			return
		if moving or span(e, p) > far:
			e.t = .66
			return
		e.swing = true
		cast_sound(e)
		e.angle = atan2(p.y - e.y, p.x - e.x)
	if e.t > 0:
		return
	if _in_swing(e, p):
		hurt(moving, foe_name(e) + "의 공격", e)
	e.pop = .2
	e.struck = time
	act("slash", e.x, e.y, {"a": e.angle, "r": far, "col": "#ff7a5c"})
	if not cue("foe_claw" if e.type == 6 else "foe_swing", (e.x - 210) / 600): sample("metal_01" if e.type == 6 else "blade_01", .09, .85)
	# The drum monkey's cymbals send a ring out along the ground. Dash through it or stay out of reach.
	if e.type == 3:
		var q := Timed.new(e.x, e.y)
		q.t = far
		quakes.append(q)
		shake = maxf(shake, 4)
		if not cue("foe_cymbal", (e.x - 210) / 600): sample("thud3", .16, .9)
	e.swing = false
	e.t = maxf(1.6, e.cd)


## The king loses his temper at half life. Two teeth join in and the slams begin once the warp is over.
func _enrage(e: Foe) -> void:
	e.rage = true
	rage_at = ui_time
	e.slam_wait = 2.2
	note("태엽 왕이 화났다!", RED)
	if not cue("boss_rage"): sample("creature_roar_01", .2, .8)
	shake = maxf(shake, 10)
	for i in 2:
		if portals.size() + foes.size() < 7:
			summon(1)


## The card king adds a whirl of twelve cards to its turns, and leading a boss wave it calls two card soldiers.
## The big train puffs a ring of steam each time it stops.
func _enrage_big(e: Foe) -> void:
	e.rage = true
	rage_at = ui_time
	note(("카드 킹이" if e.type == 9 else "큰 꼬마 기차가") + " 화났다!", RED)
	if not cue("boss_rage"): sample("creature_roar_01", .16, 1.1)
	shake = maxf(shake, 8)
	# A card king that leads a boss wave calls two card soldiers to its side.
	if e.lord and e.type == 9:
		var crowd := portals.size() + foes.filter(func(o: Foe) -> bool: return o.h > 0).size()
		for side in [-1, 1]:
			if crowd < 8:
				crowd += 1
				var q := Pt.new(e.x + side * 62, e.y + 44)
				keep(q, body_r(2, false))
				_portal(2, q.x, q.y, .5)
				portals[-1].plain = true


## A green crown falls apart into two plain ones of its kind.
func _split_up(e: Foe) -> void:
	var crowd := portals.size() + foes.filter(func(o: Foe) -> bool: return o.h > 0).size()
	for side in [-1, 1]:
		if crowd >= crowd_cap() + 2:
			break
		crowd += 1
		var q := Pt.new(e.x + side * 30, e.y + 6)
		keep(q, body_r(e.type, false))
		_portal(e.type, q.x, q.y, .3)
		portals[-1].plain = true
	act("ring", e.x, e.y - e.r * .55, {"col": CROWN_INK[3], "r": e.r * 2.8})


## An orange crown leaves embers where it fell. They catch after half a second and burn a little while.
func _embers(e: Foe) -> void:
	var o := Track.new(e.x - 1, e.y)
	o.bx = e.x + 1
	o.by = e.y
	o.w = 38
	o.arm = .5
	o.t = 2.9
	o.ember = true
	o.why = "주황 왕관의 불씨"
	tracks.append(o)


## The toy box spits out two teeth beside it, and from now on every bomb comes with a second one.
func _enrage_box(e: Foe) -> void:
	e.rage = true
	rage_at = ui_time
	note("장난감 상자가 화났다!", RED)
	if not cue("boss_rage"): sample("creature_roar_01", .2, .9)
	shake = maxf(shake, 10)
	var crowd := portals.size() + foes.filter(func(o: Foe) -> bool: return o.h > 0).size()
	for side in [-1, 1]:
		if crowd < 8:
			crowd += 1
			var q := Pt.new(e.x + side * 62, e.y + 44)
			keep(q, body_r(1, false))
			_portal(1, q.x, q.y, .5)


## A ring marks where the player stood. Stay inside when it closes and it hurts.
## The king then stands dizzy with his shield down, open from every side.
func _step_slam(e: Foe, dt: float, moving: bool) -> void:
	if e.slam:
		e.slam.t -= dt
		if e.slam.t > 0:
			return
		var q := e.slam
		e.slam = null
		if span(p, q) <= SLAM_R:
			hurt(moving, "태엽 왕의 내려찍기", q)
		act("blast", q.x, q.y, {"r": SLAM_R, "col": "#ffb347"})
		e.pop = .2
		e.struck = time
		shake = maxf(shake, 9)
		if not cue("boss_slam"):
			sample("thud3", .3, .7)
			sample("metal_01", .14, .6)
		# A warp that started meanwhile goes first.
		if not e.leap and not e.warp:
			e.dazed = SLAM_DAZE
			e.turning = false
			# No volley warning while he is dizzy.
			e.t = maxf(e.t, .9)
		return
	if e.dazed > 0 or e.leap or e.warp or dash or e.h <= 0 or e.aim or e.rush:
		return
	e.slam_wait -= dt
	if e.slam_wait > 0:
		return
	e.slam = Timed.new(p.x, p.y)
	e.slam.t = SLAM_TIME
	e.slam_wait = SLAM_EVERY if e.rage else SLAM_CALM
	# The volley waits until the dizzy spell is over.
	e.t = maxf(e.t, SLAM_TIME + .35)
	cast_sound(e)


## Half a turn takes 1.7 seconds in all, long enough to dash past and strike the back. Angry, about one.
## What the boss does next and how much of the wait is left, 1 to 0. Only for the picture.
func boss_next(e: Foe) -> Array:
	if e.form and e.dazed <= 0:
		if e.aim or e.rush or e.rounds:
			return [FORM_MOVES.get(e.plan, "탄환"), 0.0]
		var plans: Array = FORMS[e.form][5]
		return [FORM_MOVES[plans[(e.turns + 1) % (plans.size() - (0 if e.rage else 1))]], clampf((e.t - FORM_WARN) / (_form_wait(e) - FORM_WARN), 0, 1)]
	if e.dazed > 0:
		return ["빈틈!", clampf(e.dazed / SLAM_DAZE, 0, 1)]
	if e.leap or e.warp:
		return ["순간이동", 0.0]
	if e.slam:
		return ["내려찍기", 0.0]
	if e.guard:
		if e.rush:
			return ["돌진", 0.0]
		if e.slam_wait < e.t:
			return ["내려찍기", clampf(e.slam_wait / (SLAM_EVERY if e.rage else SLAM_CALM), 0, 1)]
		return ["돌진" if e.plan == "charge" else "탄환", clampf(e.t / maxf(e.cd, .9), 0, 1)]
	if e.type == 9:
		return [{"fan": "카드 부채", "row": "카드 줄", "whirl": "회오리"}.get(e.plan, "탄환") if not e.rounds else "탄환", clampf(e.t / maxf(e.cd, .9), 0, 1)]
	if e.type == 5:
		return ["돌진" if e.rush or e.plan != "loop" else "선로", 0.0 if e.rush else clampf(e.t / maxf(e.cd, .9), 0, 1)]
	if e.plan == "spit":
		return ["뱉기", clampf(e.t / 2.25, 0, 1)]
	if e.plan == "ring":
		return ["폭탄 고리", clampf(e.t / 2.25, 0, 1)]
	if e.bomb:
		return ["폭탄 둘" if e.rage else "폭탄", clampf(e.t / 2.25, 0, 1)]
	return ["탄환", clampf(e.t / 2.25, 0, 1)]


func _swing_guard(e: Foe, dt: float) -> void:
	if not e.turning:
		return
	e.turn_wait -= dt
	if e.turn_wait > 0:
		return
	var gap := atan2(sin(e.turn - e.angle), cos(e.turn - e.angle))
	var step := GUARD_SPEED * (1.7 if e.rage else 1.0) * dt
	if absf(gap) <= step:
		e.angle = e.turn
		e.turning = false
	else:
		e.angle += signf(gap) * step


## Walk during the safe part of the attack cycle. Never rotate a shield to follow a drift.
func _patrol(e: Foe, dt: float) -> void:
	var k := e.type
	var wait := .65 if MELEE[k] else .58 if k == 2 or e.guard else .9
	if e.dazed > 0 or e.t <= wait or e.aim or e.rush or e.rounds or e.blink > 0:
		return
	var dx := p.x - e.x
	var dy := p.y - e.y
	var r := hypot(dx, dy)
	if not r:
		r = 1
	var forward: float = APPROACH[k] if r > 62 else 0
	var side: float = e.side * STRAFE[k] * cos(e.stride * 1.65)
	var x := e.x
	var y := e.y
	var raw := dt
	dt *= pace()
	if e.rank == 1:
		dt *= FAST_ELITE
	e.x += dt * (side if k == 12 else (dx * forward - dy * side) / r)
	e.y += dt * (0.0 if k == 12 else (dy * forward + dx * side) / r)
	keep(e, body_pad(e, 53 if e.guard else 42 if k == 6 else 0))
	# A fast elite kicks up dust every few steps, so its speed reads at a glance.
	if e.rank == 1 and floorf(clock * 5) != floorf((clock - raw) * 5) and hypot(e.x - x, e.y - y) > .2:
		act("dust", e.x - (e.x - x) / hypot(e.x - x, e.y - y) * e.r * .6, e.y + e.r * .35)
	if k == 12 and e.twin:
		var twin := e.twin
		if twin.leader or twin.blink > 0 or twin.t <= .9 or twin.aim:
			e.x = x
			e.y = y
			return
		var goal := twin.x + (e.x - x)
		var ox := twin.x
		var oy := twin.y
		twin.x = goal
		keep(twin, body_pad(twin))
		if absf(twin.x - goal) + absf(twin.y - oy) > .00001:
			twin.x = ox
			twin.y = oy
			e.x = x
			e.y = y
		twin.stride = e.stride + dt
	e.stride += dt


func _spread(e: Foe) -> void:
	var n := 2 if e.type == 4 else 1
	for j in range(-n, n + 1):
		_shot(e, e.angle + j * .27, 207, e)


## The body snaps forward and the shot leaves with a flash.
func _release(e: Foe, quiet := false) -> void:
	e.pop = .2
	e.struck = time
	if quiet:
		return
	if e.guard:
		act("ring", e.x, e.y, {"r": e.r + 26, "col": "#ffcf6a"})
	else:
		act("muzzle", e.x + cos(e.angle) * (e.r + 4), e.y + sin(e.angle) * (e.r + 4), {"a": e.angle, "col": cast_colour(e), "size": 1.5 if e.type == 4 or e.mini else 1.0})


## The boss folds away, marks its landing spot, then slams in.
func _step_warp(e: Foe, dt: float) -> void:
	if not e.leap:
		e.leap = Timed.new(78 if e.x > 210 else 342, 216 if e.y > 385 else 540)
		keep(e.leap, 53)
		e.leap.t = WARP_TIME
		e.warp = false
		e.turning = false
		e.swing = false
		e.aim = null
		e.rush = null
		warp_sound(false)
		return
	e.leap.t -= dt
	if e.leap.t > 0:
		return
	act("warpOut", e.x, e.y)
	e.x = e.leap.x
	e.y = e.leap.y
	e.leap = null
	e.enter = .22
	e.angle = atan2(p.y - e.y, p.x - e.x)
	e.fan = e.angle
	e.fan_set = true
	e.t = .96
	act("warpIn", e.x, e.y)
	shake = maxf(shake, 7)
	warp_sound(true)
	# Nobody gets trapped under it. This shove does no damage.
	if span(p, e) < e.r + 34:
		push(atan2(p.y - e.y, p.x - e.x) if span(p, e) > 1 else PI / 2, 620)


func _aim_rush(e: Foe, a := NONE) -> void:
	var dx := cos(e.angle if a == NONE else a)
	var dy := sin(e.angle if a == NONE else a)
	var far := minf(360, minf(INF if absf(dx) < .0001 else ((375 if dx > 0 else 45) - e.x) / dx, INF if absf(dy) < .0001 else ((658 if dy > 0 else 140) - e.y) / dy))
	# It runs until its body meets a wall or a pillar, where the walk stops it.
	var pad := body_pad(e)
	for w in edges:
		var dot := dx * w.nx + dy * w.ny
		if dot < 0:
			far = minf(far, maxf(0, (inset(e, w) - pad) / -dot))
	for r in rocks:
		var h := ray_rock(_rock(r.x, r.y, r.r + pad, r.hw, r.hh), e, dx, dy)
		if h.size():
			far = minf(far, h[0])
	far = maxf(0, far)
	e.aim.x = e.x + far * dx
	e.aim.y = e.y + far * dy
	e.aim.dx = dx
	e.aim.dy = dy
	e.aim.left = far


func _special_step(e: Foe, dt: float, moving: bool) -> void:
	var k := e.type
	if e.dazed > 0:
		e.dazed -= dt
		return
	if e.rush:
		if moving:
			return
		var u := e.rush
		var d := minf(u.left, dt * 690)
		var x := e.x + u.dx * d
		var y := e.y + u.dy * d
		e.x = x
		e.y = y
		keep(e, body_pad(e))
		if e.lay:
			e.lay.bx = e.x
			e.lay.by = e.y
		# It may have walked since it aimed, so a wall ends the charge early.
		u.left = u.left - d if hypot(e.x - x, e.y - y) < 1 else 0.0
		if floorf((u.left + d) / 22) != floorf(u.left / 22):
			act("dust", e.x - u.dx * e.r * .7, e.y - u.dy * e.r * .7)
		if span(e, p) < e.r + 13:
			hurt(moving, foe_name(e) + "의 돌진", e)
		if u.left <= 0:
			e.rush = null
			e.lay = null
			e.struck = time - .2
			e.t = e.cd
			# On a track run the big train turns and goes again until its legs are used up.
			if e.mini and e.plan == "loop":
				e.legs -= 1
				e.second = e.legs > 0
				if e.second:
					e.t = .62
				else:
					_train_rest(e)
			# A big train, or a hurt one, runs twice and then stands dazed.
			elif e.mini or e.h * 2 <= e.full:
				e.second = not e.second
				if e.second:
					e.t = .9
				else:
					_train_rest(e)
			impact(e.x, e.y, 1, KINDS[k][1])
		return
	if e.rounds:
		if e.t <= 0:
			if e.mini:
				_spread(e)
			else:
				_shot(e, e.angle, 305, e)
			_release(e)
			if not cue("boss_spread" if e.mini else "foe_rapid", (e.x - 210) / 600): beep(310, 160, .07, .016)
			e.rounds -= 1
			e.t = .115 if e.rounds else e.cd
		return
	if not e.aim and e.t <= (TWIST_FOG_AIM if twisted("fog") and not e.mini and not leads(e) else .9):
		e.aim = Aim.new(p.x, p.y)
		cast_sound(e)
		e.angle = atan2(p.y - e.y, p.x - e.x)
		if k == 5 and e.mini and e.plan == "loop" and e.second:
			_turn_leg(e)
		elif k == 5:
			_aim_rush(e)
		if k == 14:
			_aim_rush(e)
			e.aim.left = minf(e.aim.left, LID_REACH)
			e.aim.x = e.x + e.aim.dx * e.aim.left
			e.aim.y = e.y + e.aim.dy * e.aim.left
		_plan_marks(e)
		# The angry toy box drops a second bomb beside the first, so stepping sideways is not enough.
		if k == 4 and e.bomb and e.rage:
			var far := maxf(1, span(p, e))
			for side in [1 if e.h % 2 else -1, -1 if e.h % 2 else 1]:
				e.echo = Pt.new(p.x - (p.y - e.y) / far * 120 * side, p.y + (p.x - e.x) / far * 120 * side)
				keep(e.echo, 20)
				if span(e.echo, p) > 90:
					break
	if e.t > 0:
		return
	var target := e.aim
	e.aim = null
	e.t = e.cd
	_release(e, k == 5 or k == 7 or k == 8 or k == 4 and (e.bomb or e.plan == "ring"))
	# Named before the toy box turns to its next move.
	var said := attack_cue(e)
	if k >= 10 and k < 14:
		_shot(e, e.angle, 157, e)
	if k == 14:
		var lid := _shot(e, e.angle, LID_SPEED, e)
		lid.back = maxf(1, target.left)
	if k == 5:
		e.rush = target
		e.heading = e.angle
		if e.mini and e.plan == "loop":
			e.lay = Track.new(e.x, e.y)
			e.lay.bx = e.x
			e.lay.by = e.y
			e.lay.t = TRACK_LIFE
			e.lay.w = TRACK_W
			e.lay.why = "큰 꼬마 기차의 선로"
			tracks.append(e.lay)
	if k == 4 and (e.plan == "" or e.plan == "spread"):
		_spread(e)
	if k == 4 and e.plan == "ring":
		e.warp = true
	if k == 7 and not e.mini or k == 4 and e.bomb:
		if span(p, target) <= 82:
			hurt(moving, foe_name(e) + "의 폭발", target)
		act("blast", target.x, target.y, {"r": 82.0, "col": "#a66bf0" if k == 4 else "#ff8a3c"})
		shake = maxf(shake, 6)
		# The frog's landing hurts its friends too, so luring it over a crowd pays.
		if k == 7:
			for o in foes:
				if o != e and o.h > 0 and o.type != 4 and span(o, target) <= 82 + o.r * .5:
					harm(o, 1, target)
		if k == 4 and e.echo:
			if span(p, e.echo) <= 82:
				hurt(moving, foe_name(e) + "의 폭발", e.echo)
			act("blast", e.echo.x, e.echo.y, {"r": 82.0, "col": "#a66bf0"})
			e.echo = null
	if k == 8:
		var o := Pool.new(target.x, target.y)
		o.t = 4.2
		pools.append(o)
		act("splash", target.x, target.y)
	if k == 4:
		_next_plan(e, BOX_PLANS)
		e.t = 1.75 if e.h <= e.full / 2.0 else 2.25
	if k == 9:
		if e.mini:
			_card_king(e)
		else:
			_shot(e, e.angle, 305, e)
			e.rounds = 4
			e.t = .115
	if not cue(said, (e.x - 210) / 600): beep(230, 100, .14, .025)


## The next move in a boss's turn. The last one of the list only comes once it is angry.
func _next_plan(e: Foe, plans: Array) -> void:
	e.turns += 1
	e.plan = plans[e.turns % (plans.size() - (0 if e.rage else 1))]
	e.bomb = e.plan == "bomb"


## The card king turns through five cards in a row, a fan of seven over 120 degrees and a row of cards on the floor.
## Angry, it adds a whirl of twelve.
func _card_king(e: Foe) -> void:
	if e.plan == "fan":
		for j in 7:
			_shot(e, e.angle + (j - 3) * PI / 9, 215, e)
	elif e.plan == "whirl":
		for j in 12:
			_shot(e, e.angle + TAU * j / 12, 175, e)
	elif e.plan != "row":
		_spread(e)
		e.rounds = 1
		e.t = .42
	_next_plan(e, CARD_PLANS)


## The big train stands dazed after a run. Then it picks its next run; angry, it puffs a ring of steam first.
func _train_rest(e: Foe) -> void:
	e.dazed = 1.5
	e.t += e.dazed
	shake = 6
	if not cue("boss_bonk"): sample("metal_01", .16, .72)
	if not e.mini:
		return
	e.second = false
	e.turns += 1
	e.plan = TRAIN_PLANS[e.turns % TRAIN_PLANS.size()] if room >= 10 or e.lord else "rush"
	e.legs = LOOP_LEGS + (1 if e.rage else 0)
	if e.rage:
		var q := Timed.new(e.x, e.y)
		q.why = "큰 꼬마 기차의 증기"
		quakes.append(q)
		if not cue("boss_steam"): sample("spell_02", .14, .6)


## The next leg of a track run turns a quarter towards the player, or the other way when a wall is too close.
func _turn_leg(e: Foe) -> void:
	var cross := cos(e.heading) * (p.y - e.y) - sin(e.heading) * (p.x - e.x)
	var turn := PI / 2 if cross >= 0 else -PI / 2
	e.angle = e.heading + turn
	_aim_rush(e)
	if e.aim.left < 70:
		e.angle = e.heading - turn
		_aim_rush(e)


## Floor marks laid while a boss winds up, so each one shows for the whole wait before it goes off.
func _plan_marks(e: Foe) -> void:
	var far := maxf(1, span(p, e))
	var dx := (p.x - e.x) / far
	var dy := (p.y - e.y) / far
	if e.type == 4 and not e.guard and e.plan == "spit":
		# Three teeth land around the player. Each landing hurts, then stands up and fights.
		for side in [0, -1, 1]:
			var q := Pt.new(p.x - dy * 80 * side, p.y + dx * 80 * side)
			keep(q, 20)
			_trap("spit", q.x, q.y, SPIT_R, e.t + .35, "장난감 상자의 뱉기", "#c79bff")
	elif e.type == 4 and not e.guard and e.plan == "ring":
		# The box warps away and leaves six bombs in a ring where it stood.
		for j in 6:
			var a := TAU * j / 6 + .52
			var q := Pt.new(e.x + cos(a) * 96, e.y + sin(a) * 96)
			keep(q, 12)
			_trap("pop", q.x, q.y, RING_R, e.t + .8, "장난감 상자의 폭탄 고리", "#a66bf0")
	elif e.type == 9 and e.mini and e.plan == "row":
		# A row of cards across the player's spot. Angry, a second row crosses it.
		_row(p.x, p.y, -dy, dx)
		if e.rage:
			_row(p.x, p.y, dx, dy)
	elif e.type == 7 and e.mini:
		# The big frog hops three times: on the player, then on past.
		for j in 3:
			var q := Pt.new(p.x + dx * 92 * j, p.y + dy * 92 * j)
			keep(q, 24)
			var hop := _trap("pop", q.x, q.y, HOP_R, e.t + .42 * j, "큰 스프링 개구리의 착지", KINDS[7][1])
			hop.friends = true


func _row(x: float, y: float, dx: float, dy: float) -> void:
	var a := Pt.new(x - dx * 140, y - dy * 140)
	var b := Pt.new(x + dx * 140, y + dy * 140)
	keep(a, 16)
	keep(b, 16)
	var o := _trap("lane", a.x, a.y, ROW_R, 1.35, "카드 킹의 카드 줄", KINDS[9][1])
	o.bx = b.x
	o.by = b.y


# New boss and mini boss kinds (core.gd FORMS). Each turns through its moves; every move shows its warning for
# FORM_WARN before it goes: lanes for a run, circles on the floor, a fan, a ring, or the paths of its shots.

## Seconds from one move to the next, calm and angry. Late waves shorten it with fury, never below FORM_FAST of it.
const FORM_WAIT := 2.3
const FORM_RAGE_WAIT := 1.75
const FORM_FAST := .72
const FORM_WARN := 1.05
## Standing dazed after a run ends at a wall: the moment to hit back.
const FORM_DAZE := 1.4
const FORM_RUSH := 600.0
const FORM_POOL_LIFE := 3.6
## The drum major's beats, the crab's claw fan, the puffer's spikes and the music box queen's lullaby circles.
const BEAT_R := 54.0
const PINCH_R := 118.0
const PUFF_R := 96.0
const LULLABY_R := 38.0
const LULLABY_RING := 94.0


func _form_init(e: Foe, form: String) -> void:
	e.form = form
	# Its first warning deals the first move of its list (_next_plan).
	e.turns = -1
	e.plan = ""
	e.marks = []
	e.t += .8


func _form_wait(e: Foe) -> float:
	return (FORM_RAGE_WAIT if e.rage else FORM_WAIT) * maxf(FORM_FAST, fury())


## Half life: a sharper turn of moves with the angry one in it. A boss calls two teeth.
func _enrage_form(e: Foe) -> void:
	e.rage = true
	rage_at = ui_time
	var name := foe_name(e)
	var last := name.unicode_at(name.length() - 1) - 0xAC00
	note(name + ("이" if last >= 0 and last < 11172 and last % 28 else "가") + " 화났다!", RED)
	if not cue("boss_rage"): sample("creature_roar_01", .18, 1.0)
	shake = maxf(shake, 8)
	if e.lord:
		for i in 2:
			if portals.size() + foes.size() < 7:
				summon(1)


func _form_step(e: Foe, dt: float, moving: bool) -> void:
	if e.dazed > 0:
		e.dazed -= dt
		return
	if e.rush:
		_form_run(e, dt, moving)
		return
	e.t -= dt
	if e.rounds > 0:
		if e.t <= 0:
			_form_round(e, moving)
		return
	if not e.aim:
		if not moving:
			_patrol(e, dt)
			_form_face(e, dt)
		if e.t > FORM_WARN:
			return
		e.aim = Aim.new(p.x, p.y)
		_form_face(e, 9)
		cast_sound(e)
		_next_plan(e, FORMS[e.form][5])
		_form_marks(e)
	if e.t > 0:
		return
	var at := e.aim
	e.aim = null
	e.t = _form_wait(e)
	_release(e, e.marks.size() > 0)
	_form_act(e, at, moving)


## The crab turns its shield after the player slowly, so its back can be reached. The others look straight at them.
func _form_face(e: Foe, dt: float) -> void:
	var a := atan2(p.y - e.y, p.x - e.x)
	if e.form != "crab":
		e.angle = a
		return
	var gap := atan2(sin(a - e.angle), cos(a - e.angle))
	e.angle += clampf(gap, -1.5 * dt, 1.5 * dt)


## The warning laid when a move begins: the lanes of a run, or marks on the floor.
func _form_marks(e: Foe) -> void:
	var far := maxf(1, span(p, e))
	var dx := (p.x - e.x) / far
	var dy := (p.y - e.y) / far
	var fuse := maxf(.1, e.t)
	e.marks = []
	match e.plan:
		"bounce", "storm":
			# Aimed a little to one side of the player, so it zigzags off the walls.
			e.marks = _form_path(e, atan2(dy, dx) + .3 * e.side, (5 if e.plan == "storm" else 3), 600)
		"chomp", "roll", "bump":
			e.marks = _form_lane(e, atan2(dy, dx), 240 if e.plan == "bump" else 420)
			# Hemmed in by a pillar or a wall: it does its first move instead.
			if e.marks.is_empty():
				e.plan = FORMS[e.form][5][0]
				_form_marks(e)
		"scuttle":
			# A crab runs sideways: along its shield, to the side with more room.
			var a := e.angle + PI / 2
			var left := _form_path(e, a, 1, 300)
			var right := _form_path(e, a + PI, 1, 300)
			e.marks = left if span(left[0][0], left[0][1]) >= span(right[0][0], right[0][1]) else right
		"beat", "march":
			_trap("pop", p.x, p.y, BEAT_R, fuse, foe_name(e) + "의 북소리", "#ff8a6b")
		"puddle", "flood":
			var spots := [Pt.new(p.x, p.y)]
			if e.plan == "puddle":
				spots += [Pt.new(p.x - dy * 96, p.y + dx * 96), Pt.new(p.x + dy * 96, p.y - dx * 96)]
			else:
				for j in 4:
					spots.append(Pt.new(p.x + cos(PI / 2 * j + .4) * 104, p.y + sin(PI / 2 * j + .4) * 104))
			for q: Pt in spots:
				keep(q, 20)
				_trap("puddle", q.x, q.y, 58, fuse + .1, foe_name(e) + "의 물웅덩이", "#5fd0c8")
		"lullaby":
			# A ring of circles round the player with one gap, on the far side from the queen, and one in the middle.
			_trap("pop", p.x, p.y, LULLABY_R, fuse + .3, foe_name(e) + "의 자장가", "#e9a2ff")
			var gap := atan2(dy, dx)
			for j in range(1, 7):
				var q := Pt.new(p.x + cos(gap + TAU * j / 7) * LULLABY_RING, p.y + sin(gap + TAU * j / 7) * LULLABY_RING)
				keep(q, 14)
				_trap("pop", q.x, q.y, LULLABY_R, fuse + .3, foe_name(e) + "의 자장가", "#e9a2ff")


## A straight run at the player, or the nearest clearer line when a pillar stands in the way, like the king's charge.
## Empty when every line nearby is shorter than FORM_LANE_MIN.
func _form_lane(e: Foe, a: float, cap: float) -> Array:
	var best := []
	var score := -INF
	for turn: float in [0.0, .3, -.3, .6, -.6, .9, -.9, 1.3, -1.3, 1.6, -1.6]:
		var leg := _form_path(e, a + turn, 1, cap)
		var far := span(leg[0][0], leg[0][1])
		if far >= FORM_LANE_MIN and far - 150 * absf(turn) > score:
			score = far - 150 * absf(turn)
			best = leg
	return best


const FORM_LANE_MIN := 90.0


## Where a run goes from e along a: straight to a wall or pillar, then off it like a ball, legs times,
## each leg at most cap long. Worked out by the same rule that stops a body (field.gd keep).
func _form_path(e: Foe, a: float, legs: int, cap: float) -> Array:
	var out := []
	var q := Pt.new(e.x, e.y)
	var dx := cos(a)
	var dy := sin(a)
	var pad := body_pad(e)
	for leg in legs:
		var from := Pt.new(q.x, q.y)
		var went := 0.0
		var nx := 0.0
		var ny := 0.0
		while went < cap:
			var x := q.x + dx * 8
			var y := q.y + dy * 8
			q.x = x
			q.y = y
			keep(q, pad)
			var back := hypot(q.x - x, q.y - y)
			if back >= 1:
				nx = (q.x - x) / back
				ny = (q.y - y) / back
				break
			went += 8
		out.append([from, Pt.new(q.x, q.y)])
		if not nx and not ny:
			break
		var dot := dx * nx + dy * ny
		dx -= 2 * dot * nx
		dy -= 2 * dot * ny
	return out


func _form_act(e: Foe, at: Aim, moving: bool) -> void:
	match e.plan:
		"spin":
			_form_ring(e, 8 if not e.rage else 10, 0.0, 175)
			e.rounds = 2
			e.t = .38
		"bounce", "storm", "chomp", "scuttle", "roll", "bump":
			# The croc captain bites twice: a second lane comes after the first run.
			e.rounds = 1 if e.plan == "chomp" else 0
			e.second = false
			_form_leg(e)
		"beat", "march":
			e.rounds = 4 if e.plan == "march" else 2
			e.t = 0
		"quake":
			_form_quake(e)
			e.rounds = 1
			e.t = .5
		"spiral", "duet":
			e.rounds = 6
			e.t = 0
		"pinch", "snap":
			_form_pinch(e, moving)
			if e.plan == "snap":
				e.rounds = 1
				e.second = false
				e.t = 0
		"lids", "lids5":
			var n := 5 if e.plan == "lids5" else 3
			for j in n:
				var lid := _shot(e, e.angle + (j - (n - 1) / 2.0) * .38, LID_SPEED, e)
				lid.back = LID_REACH
			if not cue("boss_lids"): sample("metal_01", .12, 1.2)
		"puff", "burst":
			_form_puff(e, moving, 0.0)
			if e.plan == "burst":
				e.rounds = 1
				e.t = .55
		_:
			# Floor marks go off by themselves (lullaby, puddle, flood).
			if not cue("boss_puff"): sample("spell_02", .1, 1.1)
	if at and e.plan in ["lullaby", "puddle", "flood"]:
		act("ring", e.x, e.y, {"r": e.r + 22, "col": FORMS[e.form][3]})


## The follow-ups of a move, one each time the wait runs out.
func _form_round(e: Foe, moving: bool) -> void:
	var k := e.rounds
	match e.plan:
		"spin":
			_form_ring(e, 8 if not e.rage else 10, (3 - k) * .2, 175)
			e.t = .38
		"beat", "march":
			var fuse := .62 if e.plan == "march" else .78
			_trap("pop", p.x, p.y, BEAT_R, fuse, foe_name(e) + "의 북소리", "#ff8a6b")
			cast_sound(e)
			e.pop = .2
			e.struck = time
			e.t = fuse
			if e.plan == "march" and k == 1:
				_form_quake(e)
		"quake":
			_form_quake(e)
		"spiral", "duet":
			var turn := (6 - k) * .28
			for j in 4:
				_shot(e, e.angle + PI / 2 * j + turn, 165, e)
				if e.plan == "duet":
					_shot(e, e.angle + PI / 4 + PI / 2 * j - turn, 165, e)
			if not cue("boss_spiral", 0, 1 + .06 * (6 - k)): beep(520 + 40 * (6 - k), 90, .06, .012)
			e.t = .2
		"chomp":
			# A second bite: a new lane at the player, then the run. With no clear lane there is no second bite.
			if not e.second:
				e.marks = _form_lane(e, atan2(p.y - e.y, p.x - e.x), 420)
				if e.marks.size():
					e.second = true
					cast_sound(e)
					e.t = .62
					return
			else:
				e.second = false
				_form_leg(e)
		"snap":
			if not e.second:
				_form_face(e, 9)
				cast_sound(e)
				e.second = true
				e.t = .55
				return
			e.second = false
			_form_pinch(e, moving)
		"burst":
			_form_puff(e, moving, PI / 14)
	e.rounds -= 1
	if e.rounds <= 0 and not e.rush:
		e.rounds = 0
		e.t = _form_wait(e)


## Runs the first lane in marks.
func _form_leg(e: Foe) -> void:
	if e.marks.is_empty():
		return
	var b: Pt = e.marks[0][1]
	var far := span(e, b)
	e.rush = Aim.new(b.x, b.y)
	e.rush.dx = (b.x - e.x) / far if far >= 1 else cos(e.angle)
	e.rush.dy = (b.y - e.y) / far if far >= 1 else sin(e.angle)
	e.rush.left = far
	if e.form != "crab":
		e.angle = atan2(e.rush.dy, e.rush.dx)
	if not cue("boss_run"): sample("metal_01", .13, .7)


## A run along a lane. It ends at the lane's end or where something stops it; a bounce goes on along the next.
## A long run ends dazed at the wall.
func _form_run(e: Foe, dt: float, moving: bool) -> void:
	if moving:
		return
	var u := e.rush
	var d := minf(u.left, dt * FORM_RUSH * (1.15 if e.rage else 1.0))
	var x := e.x + u.dx * d
	var y := e.y + u.dy * d
	e.x = x
	e.y = y
	keep(e, body_pad(e))
	u.left = u.left - d if hypot(e.x - x, e.y - y) < 1 else 0.0
	if floorf((u.left + d) / 22) != floorf(u.left / 22):
		act("dust", e.x - u.dx * e.r * .7, e.y - u.dy * e.r * .7)
	if span(e, p) < e.r + 13:
		hurt(moving, foe_name(e) + ("의 " + FORM_MOVES.get(e.plan, "돌진")), e)
	if u.left > 0:
		return
	e.rush = null
	e.struck = time - .2
	if e.marks.size():
		e.marks.pop_front()
	if e.marks.size():
		shake = maxf(shake, 4)
		if not cue("boss_run"): sample("thud3", .14, 1.1)
		_form_leg(e)
		return
	if e.plan == "chomp" and e.rounds > 0:
		e.t = .45
		e.marks = []
		return
	e.rounds = 0
	e.t = _form_wait(e)
	if e.plan in ["bounce", "storm", "chomp", "roll"]:
		e.dazed = FORM_DAZE
		e.t += e.dazed
		shake = maxf(shake, 7)
		if not cue("boss_bonk"): sample("metal_01", .16, .72)
		impact(e.x, e.y, 1, FORMS[e.form][3])


## Shots all round, turned by `turn`.
func _form_ring(e: Foe, n: int, turn: float, speed: float) -> void:
	for j in n:
		_shot(e, e.angle + turn + TAU * j / n, speed, e)
	if not cue("boss_ring"): beep(300, 150, .1, .015)


## A ring along the ground from where it stands, like the drum monkey's but from a boss.
func _form_quake(e: Foe) -> void:
	var q := Timed.new(e.x, e.y)
	q.why = foe_name(e) + "의 충격파"
	quakes.append(q)
	e.pop = .2
	e.struck = time
	shake = maxf(shake, 6)
	if not cue("boss_quake"): sample("thud3", .22, .7)


## The crab's claws close over the fan in front of it.
func _form_pinch(e: Foe, moving: bool) -> void:
	var gap := absf(atan2(sin(atan2(p.y - e.y, p.x - e.x) - e.angle), cos(atan2(p.y - e.y, p.x - e.x) - e.angle)))
	if span(e, p) <= PINCH_R + 10 and gap <= PI / 3:
		hurt(moving, foe_name(e) + "의 집게", e)
	act("slash", e.x, e.y, {"a": e.angle, "r": PINCH_R, "col": "#ff7a5c"})
	e.pop = .2
	e.struck = time
	if not cue("boss_pinch"): sample("metal_01", .12, .8)


## The puffer swells out to PUFF_R, then fires spikes all round.
func _form_puff(e: Foe, moving: bool, turn: float) -> void:
	if span(e, p) <= PUFF_R:
		hurt(moving, foe_name(e) + "의 가시", e)
	act("blast", e.x, e.y, {"r": PUFF_R, "col": "#8ec5ff"})
	_form_ring(e, 14 if e.plan == "burst" else 10, turn, 150)
	shake = maxf(shake, 5)


func _trap(kind: String, x: float, y: float, r: float, t: float, why: String, col: String) -> Trap:
	var o := Trap.new(x, y)
	o.kind = kind
	o.r = r
	o.t = t
	o.span = t
	o.why = why
	o.col = col
	traps.append(o)
	return o


## The point of a stretch nearest to q.
func _nearest(q: Pt, ax: float, ay: float, bx: float, by: float) -> Pt:
	var d := (bx - ax) * (bx - ax) + (by - ay) * (by - ay)
	var h := 0.0 if d < 1 else clampf(((q.x - ax) * (bx - ax) + (q.y - ay) * (by - ay)) / d, 0, 1)
	return Pt.new(ax + h * (bx - ax), ay + h * (by - ay))


## Traps go off when their time is up. Track and embers hurt whoever stands on them.
func _step_traps(dt: float, moving: bool) -> void:
	var boom := false
	for o in traps:
		o.t -= dt
		if o.t > 0:
			continue
		boom = true
		var at := _nearest(p, o.x, o.y, o.bx, o.by) if o.kind == "lane" else Pt.new(o.x, o.y)
		if span(p, at) <= o.r and hp > 0:
			hurt(moving, o.why, at)
		if o.kind == "lane":
			var n := maxi(2, roundi(hypot(o.bx - o.x, o.by - o.y) / 46))
			act("cards", o.x, o.y, {"a": atan2(o.by - o.y, o.bx - o.x), "r": hypot(o.bx - o.x, o.by - o.y), "n": n})
			for j in n + 1:
				act("blast", o.x + (o.bx - o.x) * j / n, o.y + (o.by - o.y) * j / n, {"r": o.r * 1.5, "col": o.col, "delay": j * .03})
		elif o.kind == "spit":
			# A spat teeth lands in a puff of dust as wide as the spot it hurts.
			act("spit_land", o.x, o.y, {"r": o.r})
		elif o.kind == "puddle":
			# The croc captain's spit lands as a puddle that hurts to stand in, like the rubber croc's.
			var pool := Pool.new(o.x, o.y)
			pool.t = FORM_POOL_LIFE
			pools.append(pool)
			act("splash", o.x, o.y)
		else:
			act("blast", o.x, o.y, {"r": o.r, "col": o.col})
		if o.friends:
			for e in foes:
				if e.h > 0 and e.type != 4 and not e.mini and span(e, o) <= o.r + e.r * .5:
					harm(e, 1, o)
		if o.kind == "spit" and foes.filter(func(e: Foe) -> bool: return e.h > 0).size() + portals.size() < crowd_cap():
			enemy(1, o.x, o.y, 1.1, false, true)
			foes[-1].enter = .22
	if boom:
		shake = maxf(shake, 5)
		if not cue("foe_trap"): sample("thud3", .18, .85)
	traps = traps.filter(func(o: Trap) -> bool: return o.t > 0)
	for o in tracks:
		o.t -= dt
		o.arm -= dt
		if o.t <= 0 or o.arm > 0 or moving or phase > 0 or inv > 0 or hp <= 0:
			continue
		var at := _nearest(p, o.x, o.y, o.bx, o.by)
		if span(p, at) <= o.w:
			hurt(moving, o.why, at)
	tracks = tracks.filter(func(o: Track) -> bool: return o.t > 0)


## Every third move the king turns his shield to the front and charges along a lane to the wall. Angry, he goes
## every other move and runs it twice. From wave 25 the wall he hits sends a ring out along the ground.
func _king_charge(e: Foe, dt: float, moving: bool) -> bool:
	if e.rush:
		if moving:
			return true
		var u := e.rush
		var d := minf(u.left, dt * KING_RUSH)
		var x := e.x + u.dx * d
		var y := e.y + u.dy * d
		e.x = x
		e.y = y
		keep(e, 53)
		u.left = u.left - d if hypot(e.x - x, e.y - y) < 1 else 0.0
		if floorf((u.left + d) / 26) != floorf(u.left / 26):
			act("dust", e.x - u.dx * e.r * .7, e.y - u.dy * e.r * .7)
		if span(e, p) < e.r + 13:
			hurt(moving, "태엽 왕의 돌진", e)
		if u.left > 0:
			return true
		e.rush = null
		e.struck = time - .2
		shake = maxf(shake, 7)
		if not cue("boss_charge"): sample("thud3", .22, .75)
		if room >= KING_RING_FROM:
			var q := Timed.new(e.x, e.y)
			q.why = "태엽 왕의 충격파"
			quakes.append(q)
		if e.legs > 0:
			e.legs -= 1
			e.t = .75
		else:
			e.plan = "volley"
			e.t = e.cd
		return true
	if e.plan != "charge" or e.slam:
		return false
	if not e.aim:
		if e.t > .9:
			return false
		e.aim = Aim.new(p.x, p.y)
		cast_sound(e)
		# A pillar in the way would end the charge at once, so he leans to a clearer line nearby.
		var a := atan2(p.y - e.y, p.x - e.x)
		var best := a
		var score := -INF
		var far := 0.0
		for turn in [0.0, .3, -.3, .6, -.6, .9, -.9, 1.2, -1.2]:
			var reach := _charge_reach(e, a + turn)
			if reach - 150 * absf(turn) > score:
				score = reach - 150 * absf(turn)
				best = a + turn
				far = reach
		# Hemmed in, he throws a volley instead.
		if far < 90:
			e.aim = null
			e.plan = "volley"
			return false
		a = best
		e.aim.dx = cos(a)
		e.aim.dy = sin(a)
		e.aim.left = far
		e.aim.x = e.x + e.aim.dx * far
		e.aim.y = e.y + e.aim.dy * far
		e.turn = a
		e.turning = true
		e.turn_wait = 0
	if not moving:
		_swing_guard(e, dt)
	if e.t > 0:
		return true
	e.rush = e.aim
	e.aim = null
	e.angle = atan2(e.rush.dy, e.rush.dx)
	e.turning = false
	_release(e, true)
	if not cue("boss_bonk"): sample("metal_01", .14, .6)
	return true


## How far the king's body can charge along a before a wall or pillar stops it, by the rule that ends the run.
func _charge_reach(e: Foe, a: float) -> float:
	var q := Pt.new(e.x, e.y)
	var went := 0.0
	while went < 420:
		var x := q.x + cos(a) * 8
		var y := q.y + sin(a) * 8
		q.x = x
		q.y = y
		keep(q, 53)
		if hypot(q.x - x, q.y - y) >= 1:
			break
		went += 8
	return went


## The king's next move after a volley.
func _king_next(e: Foe) -> void:
	e.turns += 1
	if room < 15:
		e.plan = KING_PLANS[e.turns % KING_PLANS.size()] if e.rage else "volley"
		e.legs = 0
		return
	e.plan = ["volley", "charge"][e.turns % 2] if e.rage else KING_PLANS[e.turns % KING_PLANS.size()]
	e.legs = 1 if e.rage else 0


## The tin can's lid flies out, then turns and heads home to the can. It is gone once it gets there.
func _steer_lid(o: Shot, dt: float) -> void:
	if not o.home:
		o.back -= LID_SPEED * dt
		if o.back <= 0:
			o.home = true
		return
	if not o.owner or o.owner.h <= 0:
		o.dead = true
		return
	var d := span(o, o.owner)
	if d < o.owner.r:
		o.dead = true
		return
	o.vx = (o.owner.x - o.x) / d * LID_SPEED * 1.15
	o.vy = (o.owner.y - o.y) / d * LID_SPEED * 1.15


func _field_step(dt: float, moving: bool) -> void:
	for o in pools:
		o.t -= dt
		if span(o, p) > 58 or moving or phase > 0:
			o.tick = 0
			continue
		o.tick += dt
		if o.tick >= .6:
			hurt(moving, "고무 악어의 물웅덩이", o, true)
			o.tick = 0
	pools = pools.filter(func(o: Pool) -> bool: return o.t > 0)
	for q in quakes:
		var was := q.t
		q.t += QUAKE_SPEED * dt
		var d := span(q, p)
		if d > was - QUAKE_BAND and d < q.t + QUAKE_BAND and d <= QUAKE_REACH + QUAKE_BAND:
			hurt(moving, q.why if q.why else "북치는 원숭이의 충격파", q)
	quakes = quakes.filter(func(q: Timed) -> bool: return q.t < QUAKE_REACH)
	_step_traps(dt, moving)


# Walls that rise mid-fight, fire, and the twin dash

func clear_barrier() -> void:
	if barrier and barrier.up:
		rocks = rocks.filter(func(r: Rock) -> bool: return not r.barrier)
	barrier = null
	wall_delay = 3


func _wall_space(parts: Array[Rock]) -> bool:
	for r in parts:
		var s := rock_size(r)
		if span(r, p) <= s + 22:
			return false
		for w in edges:
			if inset(r, w) <= s + 24:
				return false
		for o in rocks:
			if span(o, r) < rock_size(o) + s + 20:
				return false
		for o in gates:
			if span(o, r) < o.r + s + 20:
				return false
		for e in foes:
			if e.h > 0 and span(e, r) < e.r + s + 5:
				return false
		for o in portals:
			if span(o, r) < s + 35:
				return false
	return true


func _step_barrier(dt: float) -> void:
	if dash or ghost or mode != "play":
		return
	if barrier:
		if barrier.owner.h <= 0:
			clear_barrier()
			return
		barrier.t -= dt
		if barrier.t > 0:
			return
		if barrier.up or not _wall_space(barrier.parts) or foes.any(func(e: Foe) -> bool: return e.type == 5 and (e.aim or e.rush)):
			clear_barrier()
			return
		rocks.append_array(barrier.parts)
		# Nothing left on the floor ends up inside the new wall.
		keep_all()
		barrier.up = true
		barrier.t = 3
		if not cue("field_barrier"): sample("thud3", .21, .65)
		return
	var owner: Foe = null
	for e in foes:
		if e.h > 0 and (e.type == 4 and not e.guard or room >= 11 and e.type == 10):
			owner = e
			break
	if not owner:
		return
	wall_delay -= dt
	if wall_delay > 0:
		return
	for i in 3:
		var y: float = [400, 250, 550][wall_row % 3]
		wall_row += 1
		var parts: Array[Rock] = []
		for x in [170, 210, 250]:
			var o := _rock(x, y, 12, 12, 12)
			o.barrier = true
			parts.append(o)
		if not _wall_space(parts):
			continue
		barrier = Barrier.new()
		barrier.owner = owner
		barrier.parts = parts
		return
	wall_delay = .5


func _step_puzzles(dt: float) -> void:
	_step_barrier(dt)
	for trail in fires:
		trail.t -= dt
		if trail.t <= 0:
			continue
		for e in foes:
			# One burn at a time: overlapping paths do not stack on the same enemy.
			if e.h <= 0 or trail.hit.has(e) or time - e.burnt < FIRE_GAP:
				continue
			for s in trail.segs:
				if s.foe == e and s.kind == "enemy" or near(e, s.a, s.b, s.d) < e.r + FIRE_EDGE:
					trail.hit[e] = true
					e.burnt = time
					harm(e, 2 if evo(2) else 1, s.a)
					break
	fires = fires.filter(func(o: Fire) -> bool: return o.t > 0)
	if ghost:
		_step_clone(dt)


func clone_path() -> Array[Seg]:
	return path(pull(25 * PI / 180) if levels[8] else null, p, false, 2)


func _step_of(x: float, y: float, left: float, warped: bool, ric := false, banks := 0) -> Step:
	var o := Step.new()
	o.x = x
	o.y = y
	o.left = left
	o.warped = warped
	o.ric = ric
	o.banks = banks
	return o


func _step_clone(dt: float) -> void:
	var g := ghost
	var move := dt * 1480
	while g.seg and move > 0:
		var s := g.seg
		if s.foe and s.foe.h <= 0:
			var again := path(_step_of(s.b.x - s.a.x, s.b.y - s.a.y, s.energy - g.pos, g.warped), g)
			g.seg = again[0] if again.size() else null
			g.pos = 0
			continue
		var n := minf(s.d - g.pos, move)
		g.pos += n
		move -= n
		g.x = s.a.x + (s.b.x - s.a.x) * g.pos / s.d
		g.y = s.a.y + (s.b.y - s.a.y) * g.pos / s.d
		if g.pos < s.d - .0001:
			return
		if s.kind == "enemy" and not g.hit.has(s.foe):
			g.hit[s.foe] = true
			harm(s.foe, 1, s.a)
		if s.exit:
			g.x = s.exit.x
			g.y = s.exit.y
			g.warped = true
		g.pos = 0
		g.seg = null
		if s.next:
			g.steps += 1
			if g.steps < 18:
				var more := path(s.next, g)
				if more.size():
					g.seg = more[0]
	if not g.seg:
		ghost = null


# One small step of the fight

func update(dt: float) -> void:
	if not mode in ["play", "rest"] or first or drag:
		return
	if stun > 0:
		stun -= dt
		return
	tick_chain(dt)
	hp_time = maxf(0, hp_time - dt)
	gain(dt)
	time += dt
	if mode == "play":
		spawns(dt)
	inv -= dt
	flash -= dt
	shake = maxf(0, shake - dt * 28)
	var calm := exp(-dt * 24)
	punch_x *= calm
	punch_y *= calm
	zoom *= exp(-dt * 11)
	step_acts(dt)
	hero_flash -= dt
	if shove.size():
		if not dash:
			p.x += shove.x * dt
			p.y += shove.y * dt
			keep(p)
		var k := exp(-dt * 15)
		shove.x *= k
		shove.y *= k
		if not dash:
			shove.t -= dt
		if dash or shove.t <= 0:
			shove = {}
	for o in fx:
		o.t -= dt
		o.x += o.vx * dt
		o.y += o.vy * dt
	fx = fx.filter(func(o: Fx) -> bool: return o.t > 0)
	pulls = pulls.filter(func(o: Pull) -> bool: return time - o.start < o.span)
	for o in trail:
		o.t -= dt
	trail = trail.filter(func(o: Trail) -> bool: return o.t > 0)
	var moving := dash != null
	_step_puzzles(dt)
	step_morph(dt)
	if dash:
		_step_dash(dt)
	foes = foes.filter(func(e: Foe) -> bool: return e.h > 0)
	for e in foes:
		_step_foe(e, dt, moving)
		if not hp:
			return
	_field_step(dt, moving)
	if not hp:
		return
	_step_shots(dt, moving)
	if not hp:
		return
	_hero_step(dt)
	tre_step(dt)
	foes = foes.filter(func(e: Foe) -> bool: return e.h > 0)
	if mode == "play" and not dash:
		var over := foes.is_empty() and portals.is_empty() and not spawn_left
		if boss:
			over = not foes.any(func(e: Foe) -> bool: return leads(e)) and not portals.any(func(o: Portal) -> bool: return o.type == 4 or o.lord)
		if over:
			foes = []
			drag = null
			rest_now()
	if not dash and gems.any(func(g: Gem) -> bool: return time - g.at >= g.span and span(g, p) <= width() + gem_reach()):
		collect()
	if chest_due and not dash and not drag and mode == "rest":
		open_chest()
	elif relic_due and not stock and not dash and not drag and mode == "rest":
		open_relics()
	if stock and not dash:
		choose()


func _step_dash(dt: float) -> void:
	# Guided projectiles can remove a target before arrival.
	var target := dash.path[0]
	if target.foe and target.foe.h <= 0:
		var again := path(_step_of((target.b.x - target.a.x) / target.d, (target.b.y - target.a.y) / target.d, target.energy - dash.pos,
			dash.history.any(func(s: Seg) -> bool: return s.exit != null), target.ric, target.banks), p)
		if again.size():
			if dash.pos > 0:
				var done := Seg.new()
				done.a = target.a
				done.b = Pt.new(p.x, p.y)
				done.d = dash.pos
				done.kind = target.kind
				done.foe = target.foe
				dash.history.append(done)
			dash.path = again
			dash.pos = 0
	var remaining := dash.path[0].energy - dash.pos
	var speed := sqrt(3100 * remaining)
	var step := remaining if speed <= 1550 * dt else dt * (speed - 775 * dt)
	while step > 0 and dash.path.size():
		var seg := dash.path[0]
		var d := minf(step, seg.d - dash.pos)
		step -= d
		dash.pos += d
		var from := Trail.new(p.x, p.y)
		from.index = dash.steps
		dash.steps += 1
		p.x = seg.a.x + (seg.b.x - seg.a.x) * dash.pos / seg.d
		p.y = seg.a.y + (seg.b.y - seg.a.y) * dash.pos / seg.d
		trail.append(from)
		collect(from if d > 0 else null, d)
		_skill_trail(d)
		if dash.pos < seg.d - .00001:
			continue
		dash.path.pop_front()
		dash.pos = 0
		dash.history.append(seg)
		if seg.kind == "enemy":
			if seg.foe.h > 0:
				_contact(seg)
			# The hit that started the fever was planned as a bounce: it runs on through like the rest of it.
			if fever > 0 and seg.bounced and seg.next:
				var on := _step_of((seg.b.x - seg.a.x) / seg.d, (seg.b.y - seg.a.y) / seg.d, seg.next.left / .90 * (1 - FEVER_DRAG), seg.next.warped, true)
				on.through = [seg.foe]
				seg.next = on
		elif seg.bounced or seg.exit:
			_bounce(seg)
		if seg.next and dash.history.size() < 18:
			dash.path = path(seg.next, p)
		step = 0
	if dash.path.is_empty():
		_land()


func _contact(seg: Seg) -> void:
	var e := seg.foe
	dash.contacts += 1
	bash(e, seg)
	hero_hit(e)
	if levels[5] and dash.contacts == 1:
		_slam(e)
	tre_hit(e)
	if levels[17] and not dash.split:
		_split(e, seg)
	if evo(3) and levels[15] and e.h > 0:
		_arc(e)
	var dead := e.h <= 0
	skill_gain(2 if dead else 1)
	bump(e.x + seg.nx * e.r, e.y + seg.ny * e.r, seg.nx, seg.ny, dash.contacts, "kill" if dead else "enemy")
	act("cut", e.x, e.y, {"a": atan2(seg.b.y - seg.a.y, seg.b.x - seg.a.x), "n": dash.contacts, "dead": dead})
	zoom = maxf(zoom, (.026 if dead else .014) + .003 * mini(5, dash.contacts))
	kick((seg.b.x - seg.a.x) / seg.d, (seg.b.y - seg.a.y) / seg.d, 9 if dead else 5)
	# Every contact taps the phone (sound.gd TAPS): a kill harder with each one in the dash, a boss's body hard.
	if dead:
		var t := kill_tap(dash.kos)
		haptic(t[0], t[1])
	else:
		tap("boss_hit" if e.type == 4 or e.mini or e.r >= 30 else "hit")
	dash.ric = true


func _bounce(seg: Seg) -> void:
	dash.ric = true
	if seg.kind == "shield":
		shake = 4
		# Shield break: the blow goes through the shield it bounced off.
		if levels[19] and seg.foe.h > 0:
			breaking = true
			harm(seg.foe, levels[19], Pt.new(p.x, p.y))
			breaking = false
			act("ring", seg.foe.x, seg.foe.y, {"col": "#ffd15c", "r": seg.foe.r * 2.4})
		if seg.foe.type == 13:
			seg.foe.dizzy = true
			seg.foe.type = 1
			seg.foe.swing = false
			seg.foe.t = 1.8
			seg.foe.cd = 2
			dash.hit[seg.foe] = true
	elif seg.exit:
		chime([587, 880], .04, .03)
	if seg.exit:
		impact(p.x, p.y, 2, ICE)
		p.x = seg.exit.x
		p.y = seg.exit.y
		impact(p.x, p.y, 2, ICE)
	else:
		bump(p.x - seg.nx * 18, p.y - seg.ny * 18, seg.nx, seg.ny, dash.contacts + 1, "shield" if seg.kind == "shield" else "wall")
		kick(-seg.nx, -seg.ny, 3)
		tap("shield" if seg.kind == "shield" else "wall")
	if seg.wall:
		tre_bounce()
	if levels[3] and seg.wall:
		shoot(ceili(levels[3] / 2.0) * (2 if evo(1) else 1), true)
	if armed and hero == 0 and not seg.exit:
		_splash(Pt.new(p.x, p.y))
	if levels[0] and (seg.wall or seg.kind == "shield"):
		_wall_shock()


func _land() -> void:
	_skill_land()
	# The dinosaur lands with a stomp after any dash that struck someone, and throws the close foes back.
	if power() == 4 and dash.contacts:
		shake = maxf(shake, 7)
		beep(120, 40, .25)
		for e in foes:
			if e.h > 0 and span(p, e) < stomp_r() + e.r:
				harm(e, 1, p)
				throw(e, p, STOMP_PUSH, STOMP_WAIT)
		var thump := add_fx("ring", p.x, p.y)
		thump.col = "#9fe36b"
		thump.r = stomp_r()
		act("dust", p.x, p.y)
	# A soldier's dash that struck no one ends in a homing volley. The dump truck tips its blocks where it stops.
	if power() == 6 and not dash.contacts:
		shoot(volley())
	# The bunny kicks the closest foes where it lands. The rocking horse rocks straight back after a dash that struck ROCK_HITS.
	if power() == 9:
		_kick()
	if power() == 13 and dash.contacts >= ROCK_HITS and charges < slots():
		charges = slots()
		refill = 0
		charge_pulse = .16
		act("ring", p.x, p.y, {"col": SKILL_INK[13], "r": 40.0})
		chime([659, 988], .04, .03)
	if power() == 7:
		var pile := Pile.new(p.x, p.y)
		pile.n = pile_blocks()
		pile.t = pile_stay()
		piles.append(pile)
		if piles.size() > PILE_MAX:
			piles.pop_front()
		beep(150, 90, .12)
	if levels[1]:
		impact(p.x, p.y, levels[1], GOLD)
		beep(170, 50, .23)
		for e in foes:
			if span(p, e) < area() + e.r:
				harm(e, star_damage(), p)
		var wave := add_fx("ring", p.x, p.y)
		wave.col = GOLD
		wave.r = area()
	tre_land()
	collect()
	finish_dash()
	if dash.crowned >= 2:
		life_sweeps += 1
		feats_check()
		pay(CROWN_SWEEP * dash.crowned)
		note("왕관 %d개 쓸어 담기  +%d 코인" % [dash.crowned, CROWN_SWEEP * dash.crowned], GOLD, "", 1.4)
		chime([784, 988, 1175, 1568], .05, .04)
		buzz(40)
	var n := dash.contacts
	chapter_dash(n)
	if n > 1:
		pierce_sound(n)
		var had := score
		# Worth as much as a kill on the same wave for every contact after the first.
		add_score(100 * room * (n - 1))
		save()
		pierce = {"n": n, "gain": score - had, "left": .9}
	if levels[10]:
		phase = .2 + .15 * levels[10]
	if levels[21] and dash.kos >= REAP_KILLS[levels[21]]:
		act("ring", p.x, p.y - 30, {"col": "#ff8fa8", "r": 70.0})
		if hp < cap:
			hp += 1
			hp_time = 2
			note("생명 수확  ♥ +1", "#ff8079")
		else:
			add_score(50 * room)
		chime([784, 1047], .05, .04)
	sprite_effect(p.x, p.y + 12, 0, 72)
	land = {"x": p.x, "y": p.y, "t": time, "count": n}
	dash = null


func _step_foe(e: Foe, dt: float, moving: bool) -> void:
	if e.slide_t > 0:
		e.slide_t -= dt
		e.x += e.slide.x * dt
		e.y += e.slide.y * dt
		var k := exp(-dt * 9)
		e.slide.x *= k
		e.slide.y *= k
		keep(e, body_pad(e, 6))
	if e.volley:
		e.volley.t -= dt
		if e.volley.t <= 0:
			for j in 12:
				_shot(e.volley, TAU * j / 12, 165, e)
			act("ring", e.volley.x, e.volley.y, {"r": 46.0, "col": "#ff7a5c"})
			e.volley = null
	e.blink -= dt
	if e.pop > 0:
		e.pop -= dt
	if e.enter > 0:
		e.enter -= dt
	# Frozen by the penguin: it neither steps nor counts down to its attack.
	if e.chill > 0:
		e.chill -= dt
		return
	if e.form:
		_form_step(e, dt, moving)
		return
	if e.gold:
		_step_gold(e, dt, moving)
		return
	if e.guard:
		_step_slam(e, dt, moving)
		if e.dazed > 0:
			e.dazed -= dt
			return
	if e.leap or e.warp and not dash:
		if not dash:
			_step_warp(e, dt)
		return
	e.t -= dt
	if not moving:
		_patrol(e, dt)
	if MELEE[e.type]:
		_melee_step(e, moving)
		return
	if e.type != 2 and not e.guard:
		_special_step(e, dt, moving)
		return
	if e.guard and _king_charge(e, dt, moving):
		return
	var a := atan2(p.y - e.y, p.x - e.x)
	if not moving and e.t > .58 and not e.guard:
		e.angle = a
	if e.guard and not moving:
		_swing_guard(e, dt)
	if e.t > 0:
		return
	var fan := (10 if e.h <= e.full / 2.0 else 7) if e.guard else 3
	for j in fan:
		var angle := (e.fan if e.fan_set else e.angle) + TAU * j / fan if e.guard else e.angle + (j - (fan - 1) / 2.0) * .29
		_shot(e, angle, 138 + mini(90, room * 4), e)
	# Each volley marks where the player stood. The shield swings there late and slowly.
	if e.guard and not dash:
		e.turning = true
		e.turn = a
		e.turn_wait = GUARD_WAIT * (.5 if e.rage else 1.0)
		e.fan = a
		e.fan_set = true
	e.t = e.cd * .72 if e.type == 4 and e.h <= e.full / 2.0 else e.cd
	if e.guard:
		_king_next(e)
	_release(e)
	if not cue("boss_volley" if e.guard else "foe_card", (e.x - 210) / 600): beep(260, 145, .16, .017)


func _step_shots(dt: float, moving: bool) -> void:
	for o in shots:
		if o.magic:
			if o.target and o.target.h <= 0:
				o.target = null
				for f in foes:
					if f.h > 0:
						o.target = f
						break
			if not o.target:
				o.dead = true
				continue
			var a := atan2(o.target.y - o.y, o.target.x - o.x)
			o.vx = .65 * o.vx + 174 * cos(a)
			o.vy = .65 * o.vy + 174 * sin(a)
		elif not o.own and (o.back > 0 or o.home):
			_steer_lid(o, dt)
			if o.dead:
				continue
		o.x += o.vx * dt
		o.y += o.vy * dt
		if o.own:
			for e in foes:
				if e.h > 0 and span(o, e) < e.r + 8:
					o.dead = true
					harm(e, o.power if o.magic or o.ink else mirror_damage(), Pt.new(o.x - o.vx * dt, o.y - o.vy * dt))
					impact(o.x, o.y, 2, GOLD)
					break
			continue
		if (piles.size() or shell_t > 0) and _stopped(o):
			continue
		if span(o, p) >= 18:
			continue
		if moving:
			if dash:
				dash.crossed.append(o)
			if relic(RELIC_SHOTS):
				pay(1)
				act("ring", o.x, o.y, {"col": GOLD, "r": 22.0})
			if levels[9]:
				reflect(o)
			else:
				o.dead = true
				particles(o.x, o.y, ICE, 6)
				add_score(10)
		elif phase <= 0 and inv <= 0 and fever <= 0:
			o.dead = true
			hurt(moving, foe_name(o.owner) + ("의 뚜껑" if o.owner.type == 14 else "의 탄환"), o.owner if o.owner.h > 0 else o, false, atan2(o.vy, o.vx))
			if not hp:
				return
	shots = shots.filter(func(o: Shot) -> bool:
		return not o.dead and o.x > 18 and o.x < 402 and o.y > 106 and o.y < 694 \
			and edges.all(func(w: Edge) -> bool: return inset(o, w) >= -4) \
			and not rocks.any(func(r: Rock) -> bool: return rock_gap(o, r) < -10))


# Hero skills

## A hero skill throws a foe back from a point and puts its next attack off a little. Bosses only wait.
func throw(e: Foe, from: Pt, d: float, wait: float) -> void:
	if e.h <= 0:
		return
	e.t += wait
	if e.type == 4 or e.guard:
		return
	var far := maxf(1.0, span(e, from))
	# The slide slows by exp(-9 t), so it ends about d pixels away.
	e.slide = Pt.new((e.x - from.x) / far * d * 9, (e.y - from.y) / far * d * 9)
	e.slide_t = .25


## A dump truck block takes the shot.
func _stopped(o: Shot) -> bool:
	if shell_t > 0 and span(o, p) < SHELL_R:
		o.dead = true
		act("shell_bits", o.x, o.y, {"r": 16.0})
		beep(620, 300, .04, .02)
		return true
	for b in piles:
		if b.n > 0 and span(o, b) < PILE_R:
			b.n -= 1
			if not b.n:
				b.t = minf(b.t, .3)
			o.dead = true
			act("dust", o.x, o.y)
			beep(520, 260, .05, .03)
			return true
	return false


## After the enemies and shots have moved: block piles age, and the elephant stamps back once it was hurt.
func _hero_step(dt: float) -> void:
	_skill_step(dt)
	_shell_step(dt)
	_ride_step(dt)
	for b in piles:
		b.t -= dt
		b.age += dt
	piles = piles.filter(func(b: Pile) -> bool: return b.t > 0)
	if not trunk:
		return
	var at := trunk
	trunk = null
	shake = maxf(shake, 9)
	beep(110, 38, .3)
	for e in foes:
		if e.h > 0 and span(at, e) < trunk_r() + e.r:
			harm(e, trunk_hit(), at)
			throw(e, at, STOMP_PUSH, STOMP_WAIT)
	shots = shots.filter(func(o: Shot) -> bool: return o.own or span(at, o) >= trunk_r())
	act("ring", at.x, at.y, {"col": "#8fe0c8", "r": trunk_r()})


# Hero signature skills

## The plane's skill gave a dash when it was armed (charges were short), so taking the skill back takes it away.
var arm_gift := false


## The gauge points the chosen hero's skill needs.
func skill_need() -> float:
	return float(skill_need_of(hero))


func skill_ready() -> bool:
	return gauge >= skill_need() and not armed and hp > 0


## A dash hit fills the gauge. It chimes once when it becomes full.
func skill_gain(n: float) -> void:
	if armed or gauge >= skill_need():
		return
	gauge = minf(skill_need(), gauge + n)
	if gauge >= skill_need():
		skill_lit = ui_time
		if not cue("skill_ready"): chime([784, 1175], .05, .035)


## The skill button. Only while a wave is on and the hero stands still.
func use_skill() -> void:
	if mode != "play" or dash or drag or first or not skill_ready():
		return
	gauge = 0.0
	skill_uses += 1
	life_skills += 1
	skill_lit = ui_time
	tap("skill")
	if not cue("skill_button"): pluck(660, .12, .05, "triangle", 0, 990)
	match hero:
		0:
			armed = true
			note(SKILLS[0][0] + "  다음 돌진에", SKILL_INK[0])
		1:
			_hug()
		2:
			armed = true
			bomb_run = 0.0
			arm_gift = charges < slots()
			if charges < slots():
				charges += 1
				charge_pulse = .16
			note(SKILLS[2][0] + "  다음 돌진에", SKILL_INK[2])
		3:
			_chain()
		4:
			_quake()
		5:
			_jet()
		6:
			_salvo()
			if not cue("skill_soldier"): beep(300, 900, .2, .05)
		7:
			_rain()
		8:
			_snow()
		9:
			armed = true
			note(SKILLS[9][0] + "  다음 돌진에", SKILL_INK[9])
			cue("skill_bunny")
		10:
			_shell()
		11:
			_fan()
		12:
			_ink_cannon()
		13:
			_ride()
		14:
			_dolls()
	# The hero's own pose and burst (effects.gd), or the old ring until its art is there.
	cast_begin()


## A second tap on an armed skill (duck, plane, bunny) takes it back before its dash: the gauge is full again and
## nothing the arming gave stays (the plane's extra dash, the use counts), so arming and taking back costs and pays
## nothing. Only while the hero stands still.
func cancel_skill() -> void:
	if mode != "play" or dash or drag or first or not armed:
		return
	armed = false
	gauge = skill_need()
	skill_uses = maxi(0, skill_uses - 1)
	life_skills = maxi(0, life_skills - 1)
	if arm_gift:
		charges = maxi(0, charges - 1)
	arm_gift = false
	bomb_run = 0.0
	skill_lit = ui_time
	tap("launch")
	if not cue("skill_button", 0, .75): pluck(660, .12, .05, "triangle", 0, 990)
	note(SKILLS[hero][0] + "  취소", CREAM)


## The soldier's volley: two homing shots for each of the closest SALVO / 2 foes, so they fall rather than scratch.
func _salvo() -> void:
	var targets := foes.filter(func(e: Foe) -> bool: return e.h > 0)
	if targets.is_empty():
		return
	targets.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, p) < span(b, p))
	@warning_ignore("integer_division")
	targets = targets.slice(0, SALVO / 2)
	for j in SALVO:
		var t: Foe = targets[j % targets.size()]
		var o := _shot(p, atan2(t.y - p.y, t.x - p.x) + (j - (SALVO - 1) / 2.0) * .2, 390)
		o.own = true
		o.target = t
		o.magic = true


## The feel of a big skill without the shared shake (that one draws random numbers).
func _skill_thud(n: float) -> void:
	feel_zoom = maxf(feel_zoom, .012 * n)
	feel_y = clampf(feel_y + 4 * n, -16, 16)
	haptic(int(20 * n), .8)


func _bomb(kind: String, x: float, y: float, t: float, r: float, n: int) -> void:
	var b := Bomb.new(x, y)
	b.kind = kind
	b.t = t
	b.fuse = t
	b.r = r
	b.n = n
	bombs.append(b)


## The duck's splash at a wall and where it lands.
func _splash(at: Pt) -> void:
	for e in foes:
		if e.h > 0 and span(at, e) < SPLASH_R + e.r:
			harm(e, SPLASH_HIT, at)
			throw(e, at, 40, 0)
	act("splash", at.x, at.y)
	act("wave", at.x, at.y, {"r": SPLASH_R})
	if not cue("skill_duck"): beep(900, 300, .14, .04)
	_skill_thud(1)


## The bear pulls the close foes in, then slams where it stood.
func _hug() -> void:
	var at := Pt.new(p.x, p.y)
	for e in foes:
		var d := span(at, e)
		if e.h > 0 and d < HUG_R + e.r and d > HUG_STOP:
			throw(e, at, -(d - HUG_STOP), .4)
	_bomb("slam", at.x, at.y, HUG_WAIT, HUG_SLAM_R, HUG_HIT)
	if not cue("skill_bear"): beep(220, 520, .3, .05)


## The golem's lightning runs from the hero through the nearest foes in turn.
func _chain() -> void:
	var from := Pt.new(p.x, p.y)
	var reach := CHAIN_FIRST
	var hit := {}
	for k in CHAIN_FOES:
		var best: Foe = null
		for e in foes:
			if e.h > 0 and not hit.has(e) and span(from, e) < reach + e.r and (not best or span(from, e) < span(from, best)):
				best = e
		if not best:
			break
		hit[best] = true
		_bomb("link", from.x, from.y, .3, 0, 0)
		bombs[-1].to = Pt.new(best.x, best.y)
		act("ring", best.x, best.y, {"col": SKILL_INK[3], "r": best.r * 2.4, "delay": k * .04})
		harm(best, CHAIN_HIT, from)
		from = Pt.new(best.x, best.y)
		reach = CHAIN_HOP
	if not cue("skill_robot"): beep(1400, 200, .25, .05)
	_skill_thud(1)


## The dinosaur's big stomp.
func _quake() -> void:
	var at := Pt.new(p.x, p.y)
	for e in foes:
		if e.h > 0 and span(at, e) < QUAKE_R + e.r:
			harm(e, QUAKE_HIT, at)
			throw(e, at, QUAKE_PUSH, QUAKE_WAIT)
	act("ring", at.x, at.y, {"col": SKILL_INK[4], "r": QUAKE_R})
	act("dust", at.x - 30, at.y)
	act("dust", at.x + 30, at.y)
	act("dust", at.x, at.y + 10)
	_bomb("quake", at.x, at.y, .45, QUAKE_R, 0)
	if not cue("skill_dino"): beep(90, 36, .4, .09)
	_skill_thud(2.2)


## Where the elephant's jet goes: towards the nearest foe, or up the field.
func jet_angle() -> float:
	var best: Foe = null
	for e in foes:
		if e.h > 0 and (not best or span(p, e) < span(p, best)):
			best = e
	return atan2(best.y - p.y, best.x - p.x) if best else -PI / 2


## The elephant's water jet: a lane that hits, throws and washes enemy shots away.
func _jet() -> void:
	var a := jet_angle()
	var dx := cos(a)
	var dy := sin(a)
	var at := Pt.new(p.x, p.y)
	var inside_jet := func(q: Pt, pad: float) -> bool:
		var along := (q.x - at.x) * dx + (q.y - at.y) * dy
		var side := absf((q.x - at.x) * dy - (q.y - at.y) * dx)
		return along > -10 and along < JET_LONG + pad and side < JET_HALF + pad
	for e in foes:
		if e.h > 0 and inside_jet.call(e, e.r):
			harm(e, JET_HIT, at)
			throw(e, at, JET_PUSH, .3)
	shots = shots.filter(func(o: Shot) -> bool: return o.own or not inside_jet.call(o, 6.0))
	for i in 8:
		var d := 30.0 + i * (JET_LONG - 30) / 7.0
		act("splash", at.x + dx * d, at.y + dy * d, {"delay": i * .025})
	jet = {"a": a, "x": at.x, "y": at.y, "t": time}
	if not cue("skill_elephant"): beep(500, 160, .35, .05)
	_skill_thud(1.2)


## The dump truck tips blocks onto the closest foes and leaves a big pile.
func _rain() -> void:
	var close := foes.filter(func(e: Foe) -> bool: return e.h > 0 and span(p, e) < RAIN_R + e.r)
	close.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, p) < span(b, p))
	var i := 0
	for e: Foe in close.slice(0, RAIN_FOES):
		_bomb("block", e.x, e.y, .3 + i * .06, e.r + 14, RAIN_HIT)
		i += 1
	var pile := Pile.new(p.x, p.y)
	pile.n = RAIN_PILE
	pile.t = RAIN_STAY
	piles.append(pile)
	if piles.size() > PILE_MAX:
		piles.pop_front()
	if not cue("skill_truck"): beep(160, 80, .3, .06)


## Frozen in place for t seconds: no steps and no attack. A boss or a big foe only puts its attack off by half that.
func freeze(e: Foe, t: float) -> void:
	if e.h <= 0:
		return
	if e.type == 4 or e.guard or e.form or e.gold:
		e.t += t * .5
		return
	e.chill = maxf(e.chill, t)


## The kangaroo's punch: the foe flies d px away from the blow. If a wall stops it short it takes wall_hit.
func _punch(e: Foe, from: Pt, d: float, wall_hit: int) -> void:
	if e.h <= 0 or e.type == 4 or e.guard or e.form:
		return
	var far := maxf(1.0, span(e, from))
	var free := Pt.new(e.x + (e.x - from.x) / far * d, e.y + (e.y - from.y) / far * d)
	var q := Pt.new(free.x, free.y)
	keep(q, body_pad(e, 6))
	throw(e, from, d, 0.0)
	if wall_hit > 0 and span(q, free) > d * .3:
		_bomb("wall", q.x, q.y, .16, e.r + 10, wall_hit)


## The octopus's ink where its second hit of a dash lands: the close foes are hurt and attack later.
func _ink(e: Foe) -> void:
	var at := Pt.new(e.x, e.y)
	for o in foes:
		if o.h > 0 and span(at, o) < ink_r() + o.r:
			if o != e:
				harm(o, ink_hit(), at)
			o.t += INK_WAIT
	act("ring", at.x, at.y, {"col": SKILL_INK[12], "r": ink_r()})
	act("splash", at.x, at.y)
	if not cue("hero_ink"): beep(260, 90, .14, .04)


## The bunny kicks the closest foe (two at mastery 10) where it lands.
func _kick() -> void:
	var close := foes.filter(func(o: Foe) -> bool: return o.h > 0 and span(o, p) < kick_r() + o.r)
	if close.is_empty():
		return
	close.sort_custom(func(a: Foe, b: Foe) -> bool: return span(a, p) < span(b, p))
	for o: Foe in close.slice(0, kick_count()):
		harm(o, KICK_HIT, p)
		throw(o, p, 30, 0)
		act("ring", o.x, o.y, {"col": SKILL_INK[9], "r": o.r * 1.8})
	act("dust", p.x, p.y)
	if not cue("hero_kick"): beep(380, 160, .1, .04)


## The penguin's blizzard: the close foes are hurt and frozen.
func _snow() -> void:
	var at := Pt.new(p.x, p.y)
	for e in foes:
		if e.h > 0 and span(at, e) < SNOW_R + e.r:
			harm(e, SNOW_HIT, at)
			freeze(e, SNOW_CHILL)
	act("ring", at.x, at.y, {"col": SKILL_INK[8], "r": SNOW_R})
	act("ring", at.x, at.y, {"col": "#ffffff", "r": SNOW_R * .7, "delay": .06})
	act("ring", at.x, at.y, {"col": SKILL_INK[8], "r": SNOW_R * 1.1, "delay": .12})
	for k in 6:
		var a := k * TAU / 6
		act("splash", at.x + cos(a) * SNOW_R * .6, at.y + sin(a) * SNOW_R * .6, {"delay": k * .03})
	if not cue("skill_penguin"): beep(1200, 500, .3, .04)
	_skill_thud(1.2)


## The turtle's shell: for SHELL_TIME it stops every enemy shot that comes close, then bursts.
func _shell() -> void:
	shell_t = SHELL_TIME
	if not cue("skill_turtle"): beep(300, 600, .2, .05)
	_skill_thud(.8)


func _shell_step(dt: float) -> void:
	if shell_t <= 0:
		return
	shell_t -= dt
	if shell_t <= 0:
		_bomb("shell", p.x, p.y, .01, SHELL_BURST_R, SHELL_HIT)


## The kangaroo's one-two: a fan of punches towards the nearest foe. Each foe in it is hurt and flies.
func _fan() -> void:
	var a := jet_angle()
	var at := Pt.new(p.x, p.y)
	for e in foes:
		if e.h <= 0:
			continue
		var d := span(at, e)
		var off := absf(angle_difference(a, atan2(e.y - at.y, e.x - at.x)))
		if d < FAN_LONG + e.r and (off < FAN_HALF or d < e.r + 24):
			harm(e, FAN_HIT, at)
			_punch(e, at, FAN_PUSH, punch_wall())
	fan_fx = {"a": a, "x": at.x, "y": at.y, "t": time}
	for i in 4:
		var d := 50.0 + i * 45
		act("ring", at.x + cos(a) * d, at.y + sin(a) * d, {"col": SKILL_INK[11], "r": 26.0 + i * 8, "delay": i * .04})
	if not cue("skill_kangaroo"): beep(180, 90, .2, .06)
	_skill_thud(1.6)


## The octopus's ink cannon: eight blobs straight out, round the hero.
func _ink_cannon() -> void:
	for j in INK_SHOTS:
		var o := _shot(p, TAU * j / INK_SHOTS - PI / 2, INK_SPEED)
		o.own = true
		o.ink = true
		o.power = INK_SHOT_HIT
	act("splash", p.x, p.y)
	act("ring", p.x, p.y, {"col": SKILL_INK[12], "r": 70.0})
	if not cue("skill_octopus"): beep(220, 120, .2, .05)
	_skill_thud(.8)


## The rocking horse's carousel: RIDE_PONIES ponies turn round it for RIDE_TIME. Each hurts a foe it meets,
## the same foe again only after RIDE_GAP.
func _ride() -> void:
	ride_t = RIDE_TIME
	ride_next = {}
	if not cue("skill_horse"): beep(523, 784, .25, .04)


func _ride_step(dt: float) -> void:
	if ride_t <= 0:
		return
	ride_t -= dt
	for k in RIDE_PONIES:
		var q := ride_spot(k)
		for e in foes:
			if e.h > 0 and span(q, e) < 18 + e.r and time >= float(ride_next.get(e, -1.0)):
				ride_next[e] = time + RIDE_GAP
				harm(e, RIDE_HIT, q)
				act("ring", e.x, e.y, {"col": SKILL_INK[13], "r": e.r * 1.6})
				if not cue("skill_horse_hit"): beep(880, 660, .05, .025)


## The nesting doll sends its three smaller dolls at the toughest foes.
func _dolls() -> void:
	var targets := foes.filter(func(e: Foe) -> bool: return e.h > 0)
	targets.sort_custom(func(a: Foe, b: Foe) -> bool: return a.h > b.h or a.h == b.h and span(a, p) < span(b, p))
	var k := 0
	for e: Foe in targets.slice(0, DOLLS):
		_bomb("doll", e.x, e.y, DOLL_FLY + k * .08, 0, DOLL_HIT)
		bombs[-1].to = Pt.new(p.x, p.y)
		bombs[-1].foe = e
		k += 1
	if not cue("skill_doll"): beep(440, 880, .2, .04)


## The armed plane drops a bomb every BOMB_GAP of its dash.
func _skill_trail(d: float) -> void:
	if not armed or hero != 2:
		return
	bomb_run += d
	while bomb_run >= BOMB_GAP:
		bomb_run -= BOMB_GAP
		_bomb("bomb", p.x, p.y, BOMB_FUSE, BOMB_R, BOMB_HIT)


## The armed dash ends: the duck splashes where it lands, the plane drops a last bomb.
func _skill_land() -> void:
	if not armed:
		return
	armed = false
	arm_gift = false
	if hero == 9:
		act("ring", p.x, p.y, {"col": SKILL_INK[9], "r": 50.0})
	if hero == 0:
		_splash(Pt.new(p.x, p.y))
	elif hero == 2:
		_bomb("bomb", p.x, p.y, BOMB_FUSE, BOMB_R, BOMB_HIT)


## Skill blasts count down and go off.
func _skill_step(dt: float) -> void:
	if bombs.is_empty():
		return
	for b in bombs:
		b.t -= dt
	var due := bombs.filter(func(b: Bomb) -> bool: return b.t <= 0)
	bombs = bombs.filter(func(b: Bomb) -> bool: return b.t > 0)
	for b: Bomb in due:
		# A nesting doll lands on its own foe wherever that foe went.
		if b.foe:
			if b.foe.h > 0:
				b.x = b.foe.x
				b.y = b.foe.y
				harm(b.foe, b.n, b.to)
		for e in foes:
			if b.n > 0 and not b.foe and e.h > 0 and span(b, e) < b.r + e.r:
				harm(e, b.n, b)
				if b.kind == "slam":
					throw(e, b, 30, .5)
		match b.kind:
			"bomb":
				act("blast", b.x, b.y, {"r": b.r * 1.7})
				if not cue("skill_plane"): beep(140, 60, .18, .05)
				_skill_thud(.6)
			"block":
				act("dust", b.x, b.y)
				act("ring", b.x, b.y, {"col": SKILL_INK[7], "r": b.r * 1.6})
				if not cue("skill_truck_block"): beep(260, 120, .08, .04)
				_skill_thud(.4)
			"shell":
				act("shell_bits", b.x, b.y, {"r": b.r})
				act("dust", b.x, b.y)
				if not cue("skill_turtle_burst"): beep(200, 70, .25, .07)
				_skill_thud(1.4)
			"doll":
				act("ring", b.x, b.y, {"col": SKILL_INK[14], "r": 46.0})
				act("dust", b.x, b.y)
				if not cue("skill_doll_land"): beep(330, 140, .12, .05)
				_skill_thud(.8)
			"wall":
				act("ring", b.x, b.y, {"col": SKILL_INK[11], "r": b.r * 1.8})
				act("dust", b.x, b.y)
				if not cue("skill_kangaroo_wall"): beep(150, 70, .1, .05)
				_skill_thud(.5)
			"slam":
				act("ring", b.x, b.y, {"col": SKILL_INK[1], "r": b.r * 1.2})
				act("dust", b.x, b.y)
				if not cue("skill_bear_slam"): beep(110, 45, .3, .08)
				_skill_thud(1.8)


# Touch

## The smallest tap area in game units: 57 is 44 CSS px on a 360 x 640 phone (scale .78).
## A smaller button takes taps around its picture: on each side, by all it lacks, so a side with a neighbour close
## by is made up for on the other; where two reach, the nearer one takes the tap. The picture stays as it is.
const MIN_TAP := 57.0


func _exact(a: Pt, b: Hit) -> bool:
	return a.x >= b.x and a.x < b.x + b.w and a.y >= b.y and a.y < b.y + b.h


## The button's rect grown on each side by what it lacks of MIN_TAP.
func inside(a: Pt, b: Hit) -> bool:
	if not b.reach:
		return _exact(a, b)
	var px := maxf(0, MIN_TAP - b.w)
	var py := maxf(0, MIN_TAP - b.h)
	return a.x >= b.x - px and a.x < b.x + b.w + px and a.y >= b.y - py and a.y < b.y + b.h + py


## A "tap anywhere" layer: a button that holds another whole button.
func _layer(b: Hit) -> bool:
	for o in buttons:
		if o != b and o.x >= b.x and o.y >= b.y and o.x + o.w <= b.x + b.w and o.y + o.h <= b.y + b.h:
			return true
	return false


## What a touch presses: a button's own rect first, in order; then the nearest small button whose grown area
## holds the touch; a "tap anywhere" layer last.
func hit_at(at: Pt) -> Hit:
	var layers: Array[Hit] = []
	for b in buttons:
		if _exact(at, b):
			if not _layer(b):
				return b
			layers.append(b)
	var best: Hit = null
	var near := INF
	for b in buttons:
		if inside(at, b) and not _layer(b):
			var d := Vector2(maxf(maxf(b.x - at.x, at.x - b.x - b.w), 0), maxf(maxf(b.y - at.y, at.y - b.y - b.h), 0)).length()
			if d < near:
				near = d
				best = b
	if best:
		return best
	return layers[0] if layers.size() else null


func touch_down(id: int, at: Pt) -> void:
	if drag or pressed.size():
		return
	var b := hit_at(at)
	if b:
		pressed = {"id": id, "b": b, "in": true, "mode": mode, "t": ui_time, "at": at}
		ui_press(b.kind, b.row)
		return
	_begin_aim(id, at)


## The finger came down on the field (or a pull left the skill button): time stops and the aim starts here.
func _begin_aim(id: int, at: Pt) -> void:
	if not mode in ["play", "rest"] or dash:
		return
	if not charges:
		if locked <= 0:
			beep(170, 110, .1)
		locked = .24
		return
	drag = Drag.new()
	drag.a = at
	drag.b = at
	drag.id = id
	drag.t = ui_time
	drag.trace = [[at, now_ms.call()]]
	beep(520, 370, .1, .025)


func touch_move(id: int, at: Pt) -> void:
	if pressed.size() and pressed.id == id:
		pressed.in = inside(at, pressed.b)
		# The skill button sits where a thumb starts a pull. A press on it that moves past the cancel reach was a pull:
		# the aim starts from where the finger came down, and the skill stays unused.
		if (pressed.b.go == use_skill or pressed.b.go == cancel_skill) and span(pressed.at, at) >= CANCEL_R:
			var from: Pt = pressed.at
			pressed = {}
			_begin_aim(id, from)
	if not drag or drag.id != id:
		return
	drag.b = at
	if span(drag.a, at) >= CANCEL_R:
		drag.out = true
	# Each quarter of the pull clicks a little higher, so power is felt as well as seen.
	var step := int(4 * minf(1, span(drag.a, drag.b) / full_pull()) + .001)
	if is_nan(drag.turn) and span(drag.a, drag.b) >= CANCEL_R:
		drag.turn = atan2(drag.a.y - drag.b.y, drag.a.x - drag.b.x)
	if step > drag.step:
		pluck(440 + step * 120, .07, .03 if step == 4 else .018, "triangle", 0, 520 + step * 130)
		if step == 4:
			pluck(1320, .12, .014, "sine")
		# Only the full pull taps: the smaller steps were 5 ms, under what most phones play.
		if step == 4:
			tap("aim")
	drag.step = step
	var ms: float = now_ms.call()
	drag.trace.append([at, ms])
	while drag.trace.size() > 2 and ms - drag.trace[0][1] > 160:
		drag.trace.pop_front()


## Each frame of a pull: the aim line eases toward the finger's angle over SENSE's seconds, so a trembling thumb
## no longer swings it. With easy aim it eases toward the best line within EASY_CONE instead.
func aim_follow(dt: float) -> void:
	var x := drag.a.x - drag.b.x
	var y := drag.a.y - drag.b.y
	var len := hypot(x, y)
	if len < CANCEL_R:
		drag.turn = NAN
		drag.lock = null
		return
	var want := atan2(y, x)
	if is_nan(drag.turn):
		drag.turn = want
	var lag: float = SENSE[sense][2]
	if not easy or not mode in ["play", "rest"]:
		drag.lock = null
	else:
		want = _easy_turn(want, minf(1, len / full_pull()))
		lag = maxf(lag, EASY_FOLLOW)
	drag.turn = want if lag <= 0 else drag.turn + angle_difference(drag.turn, want) * (1 - exp(-dt / lag))


## The angle within EASY_CONE of the finger's whose dash hits the most enemies, nearest the finger's on a tie, so a
## line that already hits stays put. The enemy marked last frame keeps a small edge, so the mark does not flicker
## between two equal lines. Only straight lines at enemies are tried; no dashes, reach or damage come with it.
func _easy_turn(raw: float, power: float) -> float:
	var tries := [raw]
	for e in foes:
		var far := span(p, e)
		if e.h <= 0 or far < 1:
			continue
		# The middle, and a glancing line either side, since a dash bounces off whatever it hits.
		var half := .6 * asin(minf(1, (e.r + width()) / far))
		var mid := atan2(e.y - p.y, e.x - p.x)
		for a in [mid, mid - half, mid + half]:
			if absf(angle_difference(raw, a)) <= EASY_CONE:
				tries.append(a)
	var best := raw
	var top := 0.0
	var held := drag.lock
	drag.lock = null
	for a: float in tries:
		var o := Step.new()
		o.x = cos(a)
		o.y = sin(a)
		o.left = reach() * power
		var hits := 0
		var first: Foe = null
		for s in path(o, p, false, 4):
			if s.kind == "enemy":
				hits += 1
				if not first:
					first = s.foe
		if not first:
			continue
		var rank := hits - .9 * absf(angle_difference(raw, a)) / EASY_CONE + (.3 if first == held else 0.0)
		if rank > top:
			top = rank
			best = a
			drag.lock = first
	return best


## A finger lifting off rolls a few pixels. Keep the aim the player held just before.
func _steady() -> void:
	var ms: float = now_ms.call()
	for i in range(drag.trace.size() - 1, -1, -1):
		if ms - drag.trace[i][1] >= 45:
			var held: Pt = drag.trace[i][0]
			if span(held, drag.b) < 14 and span(held, drag.a) >= 20:
				drag.b = held
			return


func touch_up(id: int, at: Pt) -> void:
	if pressed.size() and pressed.id == id:
		var b: Hit = pressed.b
		var ok: bool = pressed.mode == mode and inside(at, b)
		pressed = {}
		if ok:
			ripple = {"x": at.x, "y": at.y, "t": ui_time, "mode": mode, "x0": b.x, "y0": b.y}
			buttons = []
			b.go.call()
		ui_release(b.kind, ok)
		return
	if not drag or drag.id != id:
		return
	drag.b = at
	_steady()
	var route := path(pull(), p, false, 2)
	var copy := clone_path()
	drag = null
	if route.is_empty():
		return
	if copy.size():
		ghost = Clone.new(p.x, p.y)
		ghost.seg = copy[0]
	if first: online.log_event("tutorial_done")
	first = false
	shove = {}
	charges -= 1
	burst = 0
	dash = Dash.new()
	dash.path = [route[0]]
	swipes += 1
	tre_dash()
	if relic(RELIC_BEAT) and swipes % RELIC_BEAT_EVERY == 0:
		charges += 1
		charge_pulse = .16
		act("ring", p.x, p.y, {"col": ICE, "r": 48.0})
	shoot()
	if levels[7]:
		_gust()
	beep(610, 90, .15, .052)
	var s := route[0]
	launch((s.b.x - s.a.x) / s.d, (s.b.y - s.a.y) / s.d)
	kick(-(s.b.x - s.a.x) / s.d, -(s.b.y - s.a.y) / s.d, 3)
	tap("launch")


func touch_cancel(id: int) -> void:
	if pressed.size() and pressed.id == id:
		pressed = {}
	if drag and drag.id == id:
		drag = null


func pause() -> void:
	pressed = {}
	buttons = []
	drag = null
	if mode == "play" or mode == "rest":
		resume_to = mode
		mode = "pause"
		score_gate.to(0, .05)
