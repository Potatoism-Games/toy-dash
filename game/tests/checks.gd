extends Node
## Saving, shop, names and broken files. Run: godot --headless --path . res://tests/checks.tscn

const Core := preload("res://src/core.gd")
const Tre := preload("res://src/treasure.gd")
## One file per run, so checks started by different sessions at once never share a save.
var SAVE := "user://check_save_%d.json" % OS.get_process_id()
var BOARD := "user://check_board_%d.json" % OS.get_process_id()
var failed := 0


func expect(what: String, ok: bool) -> void:
	if not ok:
		failed += 1
	print("ok    " if ok else "FAIL  ", what)


func put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)


## Every check runs on the same day and clock, so daily missions and challenges never
## depend on when the checks are run. Pass -- --day=N to try another day.
func test_day() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--day="):
			return int(a.trim_prefix("--day="))
	return 20500


func fresh() -> Node2D:
	var game: Node2D = load("res://tests/replay.gd").new()
	var day := test_day()
	game.day_now = func() -> int: return day
	game.local_now = func() -> float: return day * 86400.0 + 13 * 3600 + 20 * 60
	game.prepare({})
	# Coin rules are checked at the full rate; _coin_rate checks the real one.
	game.coin_rate = 1.0
	game.save_path = SAVE
	game.board_path = BOARD
	add_child(game)
	return game


func drop(game: Node2D) -> void:
	remove_child(game)
	game.queue_free()


func clear() -> void:
	for path in [SAVE, BOARD]:
		DirAccess.remove_absolute(path)


func _ready() -> void:
	# The checks read Korean on screen, whatever the machine's language (src/words.gd).
	Words.pinned = "ko"
	_hitch()
	clear()
	var g := fresh()
	expect("first launch starts empty", g.bank == 0 and g.owned == [0] and g.hero == 0 and g.sound and g.music)
	g.bank = 100
	g.open_shop()
	g.select(1)
	expect("first tap only asks", g.bank == 100 and g.buying == 1)
	g.select(1, true)
	g.select(1, true)
	expect("double tap pays once", g.bank == 40 and g.owned == [0, 1] and g.hero == 1)
	g.select(7)
	expect("too expensive is refused", g.bank == 40 and g.buying == -1 and g.toast.contains("60"))
	g.toggle_music()
	drop(g)
	g = fresh()
	expect("purchase and settings survive a restart", g.bank == 40 and g.owned == [0, 1] and g.hero == 1 and not g.music)
	g._gear_roll()
	var rolled: int = g.gear_aug
	expect("rolled augment is paid", g.bank == 25 and rolled >= 0)
	drop(g)
	g = fresh()
	expect("rolled augment survives a restart", g.gear_aug == rolled and g.bank == 25)
	g.begin_run()
	expect("the run starts with it and it is used up", g.levels[rolled] == 1 and g.gear_aug == -1 and g.mode == "play")
	g.pause()
	expect("pause", g.mode == "pause")
	g._go_back()
	expect("back resumes", g.mode == "play")
	g.score = 1234
	g.give_up()
	expect("score reaches the board once", g.board_list().size() == 1 and g.board_list()[0].name == "탐험가")
	g.edit_name()
	var input: LineEdit = g.name_box.find_children("*", "LineEdit", true, false)[0]
	input.text = "  뷁쀍  감자왕임 "
	input.text_submitted.emit(input.text)
	await get_tree().process_frame
	expect("name is cleaned and claims the run", g.board_me() == "뷁쀍 감자왕임" and g.board_list()[0].name == "뷁쀍 감자왕임" and g.name_box == null)
	expect("the typeface shows or falls back for rare letters", g.pen.measure("뷁쀍", 20) > 20)
	drop(g)
	g = fresh()
	expect("board survives a restart", g.board_list().size() == 1 and g.board_list()[0].score == 1234 and g.high == 1234)
	drop(g)
	for text in ["", "{", "[]", "null", "{\"bank\":-5,\"owned\":\"x\",\"hero\":99,\"best\":1.5,\"high\":null,\"aug\":4}", "{\"bank\":1e30,\"owned\":[70,\"a\",null],\"hero\":\"2\"}"]:
		put(SAVE, text)
		put(BOARD, text)
		g = fresh()
		g.frame(.016)
		g.open_board()
		g.frame(.016)
		expect("broken file: " + text.left(30), g.bank == 0 and g.owned == [0] and g.hero == 0 and g.gear_aug == -1 and g.board_list().is_empty())
		drop(g)
	g = fresh()
	g.start({})
	g.boss_deal = -1
	g.first = false
	g.room = 4
	g.next_wave()
	for i in 80:
		g.frame(.016)
	var king: Variant = null
	for e in g.foes:
		if e.guard:
			king = e
	expect("wave 5 brings the shield king", king != null)
	g.harm(king, king.h - king.full / 2, Core.Pt.new(king.x - cos(king.angle) * 60, king.y - sin(king.angle) * 60), true)
	expect("half life makes him angry", king.rage and king.h > 0)
	g.hp = 99
	var slammed := false
	var dizzy := false
	for i in 900:
		g.frame(.016)
		slammed = slammed or king.slam != null
		if king.dazed > 0 and not dizzy:
			dizzy = true
			var front := Core.Pt.new(king.x + cos(king.angle) * 60, king.y + sin(king.angle) * 60)
			expect("a dizzy king can be hit from the front", g.vulnerable(king, front) and not g.shield(king))
	expect("an angry king marks a slam and gets dizzy", slammed and dizzy)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.enemy(3, 210, 487, 0)
	g.foes[0].swing = true
	g.inv = 0
	var hearts: int = g.hp
	for i in 60:
		g.frame(.016)
	expect("the drum monkey's ring reaches past its swing", g.hp == hearts - 1 and g.p.y - 487 > 86)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 2
	g.next_wave()
	var cash1: int = g.bank
	g.rest_now()
	expect("a wave with no hearts lost pays extra", g.clean_waves == 1 and g.bank == cash1 + 2 + g.CLEAN_GOLD)
	g.next_wave()
	g.hurt(false, "test", g.p)
	cash1 = g.bank
	g.rest_now()
	expect("a scratched wave does not", g.clean_waves == 1 and g.bank == cash1 + 2)
	for i in 3:
		g.next_wave()
		cash1 = g.bank
		g.rest_now()
	expect("clean waves in a row pay more", g.clean_run == 3 and g.bank == cash1 + 2 + g.CLEAN_GOLD + 2)
	g.next_wave()
	g.inv = 0
	g.hurt(false, "test", g.p)
	g.rest_now()
	expect("a lost heart ends the run of clean waves", g.clean_run == 0 and g.clean_waves == 4)
	g.room = 8
	g.next_wave()
	var cash3: int = g.bank
	g.next_wave()
	expect("a hero's first wave 10 pays once", g.bank >= cash3 + g.HERO_PRIZE and g.hero_best[g.hero] == 10)
	g.room = 8
	g.next_wave()
	cash3 = g.bank
	g.next_wave()
	expect("and only once", g.bank < cash3 + g.HERO_PRIZE)
	g.spawned = 0
	g.room = 9
	g.foes.clear()
	for i in 8:
		g.enemy(1, 100 + i * 25, 300, 5)
	var crowned: Array = g.foes.filter(func(o): return o.elite)
	expect("every eighth enemy from wave 8 wears a crown", crowned.size() == 1 and crowned[0].full == 2 * g.foes[0].full)
	var cash4: int = g.bank
	g.harm(crowned[0], crowned[0].h, g.p)
	expect("and pays more", g.bank >= cash4 + 3)
	expect("and its crown flies off", g.crowns.size() == 1)
	expect("with a chip burst in the crown's colour", g.acts.filter(func(o): return o.kind == "ring" and o.col == g.CROWN_INK[crowned[0].rank]).size() >= 1)
	g.tick_chain(1.0)
	expect("then is gone", g.crowns.is_empty())
	g.foes.clear()
	var ranks: Array = []
	for i in 24:
		g.enemy(1, 100 + (i % 8) * 25, 300, 5)
	for o in g.foes:
		if o.elite:
			ranks.append(o.rank)
	expect("an elite notes when it arrived, for its crown pop", g.foes.filter(func(o): return o.elite).all(func(o): return o.born == g.clock))
	expect("each elite kind is explained once a run", g.elites_told.size() == 3 and g.elites_told.has(0) and g.elites_told.has(1) and g.elites_told.has(2))
	expect("elites come in three kinds", ranks.size() == 3 and ranks.has(0) and ranks.has(1) and ranks.has(2))
	var told_life: int = g.life_elites
	g.life_elites = g.ELITE_TIPS_UNTIL
	g.elites_told = []
	g.enemy(1, 210, 300, 5)
	for i in 23:
		g.enemy(1, 100 + (i % 8) * 25, 300, 5)
	expect("veterans are not told about elites again", g.elites_told.is_empty())
	g.life_elites = told_life
	var runner = g.foes.filter(func(o): return o.rank == 1 and o.elite)[0]
	runner.x = 210
	runner.y = 200
	g.acts.clear()
	for i in 30:
		g.clock += 1.0 / 60
		g._patrol(runner, 1.0 / 60)
	expect("a fast elite kicks up dust as it walks", g.acts.filter(func(o): return o.kind == "dust").size() >= 2)
	var piggy = g.foes.filter(func(o): return o.rank == 0 and o.elite)[0]
	g.acts.clear()
	piggy.h = 3
	g.harm(piggy, 1, Core.Pt.new(piggy.x, piggy.y + 60))
	expect("a gold elite rings gold when hit and still standing", piggy.h == 2 and g.acts.any(func(o): return o.kind == "ring" and o.col == g.CROWN_INK[0]))
	var tough = g.foes.filter(func(o): return o.elite and o.rank == 2)[0]
	var tough_h: int = tough.h
	g.harm(tough, 1, Core.Pt.new(tough.x, tough.y + 60))
	expect("a tough elite's shell takes the first hit", tough.h == tough_h and not tough.shell)
	expect("and breaks with a purple ring", g.acts.any(func(o): return o.kind == "ring" and o.col == g.CROWN_INK[2]))
	g.harm(tough, 1, Core.Pt.new(tough.x, tough.y + 60))
	expect("then it gets hurt", tough.h == tough_h - 1)
	g.foes.clear()
	g.spawned = 0
	for i in 16:
		g.enemy(1, 100 + (i % 8) * 25, 300, 5)
	var pair: Array = g.foes.filter(func(o): return o.elite)
	for o in pair:
		o.shell = false
	g.dash = Core.Dash.new()
	for o in pair:
		g.harm(o, o.h, Core.Pt.new(o.x, o.y + 60))
	var cash6: int = g.bank
	var buzz6: int = g.buzzes
	var loud: bool = g.sound
	g.sound = true
	expect("two elites on one dash are counted", g.dash.crowned == 2)
	expect("the run counts its elites", g.run_elites >= 2)
	g.buzz_at = 0
	g._land()
	g.sound = loud
	expect("a sweep gives the phone a short buzz", g.buzzes > buzz6)
	expect("and pay a sweep bonus", g.bank >= cash6 + 2 * g.CROWN_SWEEP and g.dash == null)
	expect("a sweep counts towards its achievement", g.life_sweeps == 1 and g.feat_value("sweeps") == 1)
	g.foes.clear()
	g.combo = {}
	g.combo_sum = {}
	var foes3: Array = []
	for i in 4:
		g.enemy(1, 120 + i * 40, 420, 5)
		foes3.append(g.foes[-1])
	var score3: int = g.score
	for o in foes3:
		g.harm(o, o.h, g.p)
	g.tick_chain(g.WINDOW_TIME + .1)
	expect("a finished combo shows what it earned", g.combo_sum.get("n", 0) == 4 and g.combo_sum.gain == g.score - score3)
	expect("and the run keeps its best", g.sum_best >= g.combo_sum.gain)
	g.rerolls = 1
	g.mode = "play"
	g.rank = 5
	g.stock = 1
	g.choose()
	var first3: Array = g.choices.duplicate()
	expect("the cards can be drawn again once", g.can_reroll())
	g.reroll()
	expect("into three other cards", g.choices.size() == 3 and not g.choices.any(func(i): return first3.has(i)) and not g.can_reroll())
	g.take(g.choices[0])
	var hp5: int = g.hp
	g.hp = 1
	g.mode = "play"
	g.beat_at = 0
	var beats0: int = g.beats
	for i in 30:
		g.step_sound(.1)
	expect("the last heart beats about once a second", g.beats - beats0 == 3)
	g.hp = hp5
	for i in g.levels.size():
		g.levels[i] = 0
	g.levels[0] = 1
	expect("a held augment marks its partner card", g.pair_of(11) == 0 and g.pair_of(2) == -1 and g.pairs_done() == 0)
	g.run_kit = {}
	var plain: int = g.score
	g.add_score(1000)
	plain = g.score - plain
	g.levels[11] = 1
	var score7: int = g.score
	g.add_score(1000)
	expect("a finished pair adds score", g.pairs_done() == 1 and g.score - score7 == roundi(plain * 1.05))
	expect("the pause screen names the pair", "도탄+당구왕" in g.pair_line() and "+5%" in g.pair_line())
	g.levels[0] = 0
	g.levels[11] = 0
	g.high_before = 5000
	g.score = 6000
	g.run_kit = {}
	expect("a higher score than before is a new record", g.new_record())
	g.high_before = 0
	expect("but not on the very first run", not g.new_record())
	g.local_now = func() -> float: return 20000 * 86400.0 + 13 * 3600 + 20 * 60
	expect("the daily card counts down to the next day", g.daily_left() == "새 도전까지 10시간 40분")
	g.local_now = func() -> float: return 20001 * 86400.0 - 30
	expect("down to the last minute", g.daily_left() == "새 도전까지 1분")
	# The phone follows 진동 only: 효과음 off keeps it buzzing.
	g.sound = false
	g.buzz_at = 0
	var buzz0: int = g.buzzes
	g.buzz(70)
	var quiet_buzz: bool = g.buzzes == buzz0 + 1
	g.vibe = false
	g.buzz_at = 0
	g.buzz(70)
	expect("phones buzz with 효과음 off, but not with 진동 off", quiet_buzz and g.buzzes == buzz0 + 1)
	g.vibe = true
	g.sound = true
	var mday := 20000
	while not g.missions_of(mday).has(1):
		mday += 1
	g.day_now = func() -> int: return mday
	var picks: Array = g.missions_of(mday)
	expect("three different missions a day", picks.size() == 3 and picks[0] != picks[1] and picks[1] != picks[2] and picks[0] != picks[2] and picks == g.missions_of(mday))
	g.first = false
	g.missions_today()
	var slot: int = picks.find(1)
	var cash5: int = g.bank
	var done5: int = g.run_missions
	for i in 4:
		g.mission("elites", 1)
	expect("the pause screen lists today's missions", g.mission_line().begins_with("오늘의 임무") and g.mission_line().count("/") + g.mission_line().count("완료") >= 3)
	expect("the run counts finished missions", g.run_missions == done5 + 1)
	expect("a mission pays once when done", g.mission_paid[slot] and g.mission_got[slot] == 3 and g.bank == cash5 + g.MISSION_GOLD)
	var cash7: int = g.bank
	g.mission_paid = [true, true, true]
	g.mission_paid[slot] = false
	g.mission_got[slot] = 0
	for i in 3:
		g.mission("elites", 1)
	expect("finishing all three missions pays a bonus", not g.mission_paid.has(false) and g.bank == cash7 + g.MISSION_GOLD + g.MISSION_ALL)
	g.day_now = func() -> int: return mday + 1
	g.missions_today()
	g.go_home()
	g.open_missions()
	expect("the mission window opens and closes", g.mode == "missions")
	g.go_home()
	expect("a new day brings fresh missions", not g.mission_paid.has(true) and g.mission_got == [0, 0, 0])
	g.rage_at = g.ui_time
	var glow0: float = g.rage_glow()
	g.rage_at = g.ui_time - g.RAGE_GLOW
	expect("a raging boss flashes the screen edge, then stops", glow0 > .4 and g.rage_glow() == 0.0)
	g.rage_at = -9.0
	expect("the pause screen sums up the run", "무사 통과 4" in g.run_line() and not "회피" in g.run_line())
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 4
	g.next_wave()
	g.rest_now()
	g.frame(.016)
	expect("the boss fight is timed", g.boss_took >= 0.0 and g.wave_from <= g.clock)
	expect("a beaten boss leaves three chests", g.mode == "pick" and g.choices == [g.CHEST_GOLD, g.CHEST_HEART, g.CHEST_LEVEL])
	var cash2: int = g.bank
	g.take(g.CHEST_GOLD)
	expect("the gold chest pays", g.mode == "rest" and g.bank >= cash2 + 30)
	g.hp = g.cap
	g.open_reward(g.CHEST_HEART)
	expect("the heart chest grows a full bar", g.cap == 4 and g.hp == 4)
	var stock0: int = g.stock
	g.open_reward(g.CHEST_LEVEL)
	expect("the level chest gives one more augment", g.stock == stock0 + 1)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 9
	g.next_wave()
	g.rest_now()
	g.frame(.016)
	expect("the wave bar shows the merchant ahead", g.merchant_ahead(6) and g.merchant_ahead(10) and not g.merchant_ahead(5) and not g.merchant_ahead(11) and g.merchant_ahead(16) and not g.merchant_ahead(3))
	expect("wave 10's boss brings the merchant", g.mode == "pick" and g.choices == [g.CHEST_GOLD, g.MERCH_HEART, g.MERCH_LEVEL])
	g.bank = 50
	g.take(g.MERCH_HEART)
	expect("the merchant will not sell without the gold", g.mode == "pick" and g.bank == 50)
	g.bank = 200
	g.missions_today()
	g.mission_paid = [true, true, true]
	var cap8: int = g.cap
	g.take(g.MERCH_HEART)
	expect("a big heart costs gold and fills every heart", g.mode != "pick" or g.choices[0] >= 0)
	expect("and grows the bar", g.bank == 200 - g.MERCH_HEART_COST and g.cap == cap8 + 1 and g.hp == g.cap)
	var stock8: int = g.stock
	g.bank = 200
	g.open_reward(g.MERCH_LEVEL)
	expect("two augments for gold", g.stock == stock8 + 2 and g.bank == 200 - g.MERCH_LEVEL_COST)
	expect("and the run counts both buys", g.run_buys == 2 and g.feat_value("buys") == 2)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.boss_deal = -1
	g.room = 9
	g.next_wave()
	g.foes.clear()
	g.enemy(4, 210, 300, 2)
	var toybox: Variant = g.foes[0]
	toybox.bomb = true
	expect("the toy box shows its bomb coming", g.boss_next(toybox)[0] == "폭탄")
	toybox.bomb = false
	expect("then its bullets", g.boss_next(toybox)[0] == "탄환")
	toybox.dazed = 1
	expect("and a dizzy boss shows an opening", g.boss_next(toybox)[0] == "빈틈!")
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 4
	var score0: int = g.score
	var life: int = g.hp
	g.hurt(true, "test", g.p)
	expect("a blow mid-dash is a dodge that scores", g.hp == life and g.dodges == 1 and g.score - score0 == g.DODGE_SCORE * 4 * g.run_kit.get("mult", 1.0))
	g.hurt(true, "test", g.p)
	expect("only once a second", g.dodges == 1)
	expect("dodges add up over all runs", g.life_dodges == 1 and g.feat_value("dodges") == 1)
	g.time += 2
	g.hurt(true, "test", null, false, 1.0)
	expect("bullets do not count", g.dodges == 1)
	g.run_kit = {"daily": {"rule": "trick"}}
	g.dash = Core.Dash.new()
	g.dash.kos = 3
	g.finish_dash()
	expect("the trick bonus shows what it pays", g.prize.n == 450)
	g.run_kit = {}
	g.dash = null
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.hp = 99
	g.enemy(7, 210, 250, 5)
	g.enemy(1, g.p.x + 30, g.p.y - 20, 5)
	g.enemy(1, 60, 250, 5)
	var frog: Variant = g.foes[0]
	var near_one: Variant = g.foes[1]
	var far_one: Variant = g.foes[2]
	near_one.h = 1
	frog.t = 0
	for i in 200:
		g.frame(.016)
		if near_one.h <= 0:
			break
	expect("a frog's landing hurts the foes it lands on", near_one.h <= 0 and far_one.h > 0)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 3
	g.next_wave()
	var golds: Array = g.foes.filter(func(o): return o.gold)
	expect("a golden teeth comes on wave 4", golds.size() == 1)
	var goldie: Variant = golds[0]
	var far0: float = g.span(goldie, g.p)
	for i in 60:
		g.frame(.016)
	expect("it keeps away from the player, inside the walls", g.span(goldie, g.p) > 150 and goldie.y >= 220 and goldie.y <= 610)
	g.hp = 99
	var kills0: int = g.kills
	for i in 400:
		g.frame(.016)
	expect("and slips away uncaught", not g.foes.has(goldie) and g.kills == kills0)
	g.room = 6
	g.next_wave()
	goldie = g.foes.filter(func(o): return o.gold)[0]
	var cash0: int = g.bank
	g.harm(goldie, 2, g.p)
	expect("catching it pays", g.bank >= cash0 + g.GOLD_PRIZE)
	drop(g)
	g = fresh()
	g.life_kills = 40
	g.life_sweeps = 0
	g.life_buys = 0
	g.best_combo = 1
	g.best = 1
	g.feats_paid = []
	expect("the result screen points to the closest achievement", g.feat_next()[0][0] == "kills" and g.feat_line() == "다음 업적  적 50마리 처치  40 / 50")
	g.life_kills = 50
	expect("or to rewards waiting", g.feat_line() == "받을 업적 보상 1개")
	g.life_kills = 0
	g.boss_deal = -1
	expect("boss banners name the boss", g.boss_intro(5)[0] == "태엽 왕" and g.boss_intro(10)[0] == "장난감 상자" and g.boss_intro(13)[0] == "큰 꼬마 기차" and g.boss_intro(8)[1] != "")
	g.hero = 5
	g.start({})
	expect("the elephant starts with four hearts", g.cap == 4 and g.hp == 4)
	g.hero = 7
	g.start({})
	var coins: int = g.bank
	g.pay(4)
	expect("the dump truck carries a quarter more gold", g.bank == coins + 5)
	g.hero = 4
	g.start({})
	g.first = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.enemy(1, g.p.x + 60, g.p.y, 3)
	g.enemy(1, g.p.x - 200, g.p.y - 200, 3)
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	expect("the dinosaur's stomp hits only the close foe", g.foes[0].h <= 0 and g.foes[1].h > 0)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.enemy(5, 210, 250, .5)
	var train: Variant = g.foes[0]
	train.h = 1
	g.hp = 99
	var runs := 0
	var dazed_after := false
	var rushing := false
	for i in 500:
		g.frame(.016)
		if train.rush and not rushing:
			runs += 1
		rushing = train.rush != null
		if runs == 2 and not rushing and train.dazed > 0:
			dazed_after = true
	expect("a hurt train runs twice in a row, then stands dazed", runs >= 2 and dazed_after)
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.boss_deal = -1
	g.room = 9
	g.next_wave()
	for i in 80:
		g.frame(.016)
	var box: Variant = null
	for e in g.foes:
		if e.type == 4:
			box = e
	expect("wave 10 brings the toy box", box != null and not box.guard)
	var before: int = g.portals.size()
	g.harm(box, box.h - box.full / 2, Core.Pt.new(box.x, box.y + 60), true)
	expect("half life makes it angry and it spits two teeth", box.rage and g.portals.size() == before + 2)
	g.hp = 99
	var paired := false
	for i in 900:
		g.frame(.016)
		paired = paired or box.echo != null and box.aim != null
	expect("an angry toy box throws bombs in pairs", paired)
	drop(g)
	clear()
	g = fresh()
	g.day_now = func() -> int: return 20800
	var d: Dictionary = g.daily_of(20800)
	expect("the same day gives the same challenge", d == g.daily_of(20800))
	var rules := {}
	for day in range(20000, 20060):
		rules[g.daily_of(day).rule] = true
	expect("every rule comes up", rules.size() == g.DAILY_RULES.size())
	var slow: float = g.delay()
	g.run_kit = {"daily": {"rule": "quick"}}
	expect("the quick rule halves the charge time", is_equal_approx(g.delay(), slow * .5))
	g.run_kit = {"daily": {"rule": "trick"}, "mult": 1.0}
	g.dash = Core.Dash.new()
	g.dash.kos = 3
	var had: int = g.score
	g.finish_dash()
	expect("the trick rule triples the trick bonus", g.score - had == 450)
	g.dash = null
	g.run_kit = {"daily": {"rule": "boss"}, "mult": 1.0}
	g.boss_deal = -1
	expect("the boss rush puts a boss in every wave", g.boss_wave(7) and g.boss_wave(8) and g.guard_wave(7) and not g.guard_wave(8) and g.boss_intro(8, true)[0] == "장난감 상자")
	g.run_kit = {}
	expect("and only in the boss rush", not g.boss_wave(7) and g.boss_wave(10) and g.boss_intro(8)[0] == g.CARD_KING)
	g.run_kit = {}
	g.dash = null
	g.bank = 7
	g.begin_daily()
	expect("the challenge is free and starts on its wave", g.bank == 7 and g.room == d.start and not g.first and g.mode == "play")
	for i in d.goal - d.start:
		g.next_wave()
	expect("reaching the goal pays once", g.bank == 7 + g.DAILY_PRIZE and g.daily_paid)
	g.next_wave()
	expect("and only once", g.bank == 7 + g.DAILY_PRIZE)
	g.score = 500
	g.give_up()
	# The hero mastery gift of the run end comes on top.
	var gift: int = g.run_mastery.coins
	expect("a daily run stays off the main board", g.board_list().is_empty() and g.board_list(20800).size() == 1 and g.daily_best == 500)
	g.again()
	expect("retry plays the challenge again", g.run_kit.has("daily") and g.room == d.start)
	drop(g)
	g = fresh()
	g.day_now = func() -> int: return 20800
	g.daily_today()
	expect("today's record survives a restart", g.daily_paid and g.daily_best == 500 and g.bank == 7 + g.DAILY_PRIZE + gift)
	g.day_now = func() -> int: return 20801
	g.daily_today()
	expect("a new day opens a new prize", not g.daily_paid and g.daily_best == 0)
	expect("the next day in a row pays more", g.daily_run() == 1 and g.daily_prize() == g.DAILY_PRIZE + g.DAILY_STEP)
	var cash: int = g.bank
	g.begin_daily()
	g.room = g.run_kit.daily.goal - 1
	g.next_wave()
	expect("clearing it makes a streak of two", g.daily_streak == 2 and g.bank == cash + g.DAILY_PRIZE + g.DAILY_STEP)
	g.day_now = func() -> int: return 20803
	g.daily_today()
	expect("a missed day ends the streak", g.daily_run() == 0 and g.daily_prize() == g.DAILY_PRIZE)
	drop(g)
	clear()
	put(SAVE, "{\"bank\":10,\"owned\":[0,1,2,3],\"hero\":0,\"best\":6,\"high\":900}")
	g = fresh()
	expect("an old save starts the counts at zero", g.life_kills == 0 and g.feats_paid.is_empty() and g.feats_ready() == 2)
	g.feat_claim("wave")
	g.feat_claim("wave")
	g.feat_claim("kills")
	expect("a finished achievement pays once, an unfinished one not at all", g.dia == g.LADDER_DIA[0] and g.bank == 10 and g.feats_paid == ["w5"] and g.feat_tier == {"wave": 1})
	g.start({})
	g.first = false
	var foe: Variant = g.foes[0]
	g.harm(foe, foe.h, Core.Pt.new(foe.x - 40, foe.y), true)
	expect("kills and combos count for life", g.life_kills == 1 and g.best_combo >= 1)
	g.life_dodges = 3
	g.hero_best[2] = 14
	g.life_elites = 4
	g.life_sweeps = 2
	g.life_buys = 2
	g.life_chests = 2
	g.best_pairs = 1
	g.mission_day = 777
	g.mission_got = [2, 0, 1]
	g.mission_paid = [false, false, true]
	g.save()
	drop(g)
	g = fresh()
	expect("counts and paid achievements survive a restart", g.life_kills == 1 and g.life_dodges == 3 and g.hero_best[2] == 14 and g.life_elites == 4 and g.life_sweeps == 2 and g.life_buys == 2 and g.life_chests == 2 and g.best_pairs == 1 and g.mission_day == 777 and g.mission_got == [2, 0, 1] and g.mission_paid == [false, false, true] and g.feats_paid == ["w5"] and g.feats_ready() == 3)
	drop(g)
	put(SAVE, "{\"stats\":{\"kills\":-3,\"combo\":\"x\"},\"feats\":[5,null,\"w5\",\"w5\"]}")
	g = fresh()
	expect("broken counts read as zero", g.life_kills == 0 and g.best_combo == 0 and g.feats_paid == ["w5"])
	drop(g)
	clear()
	g = fresh()
	expect("the plain trail is owned and chosen", g.trails_owned == [0] and g.trail_style == 0)
	g.bank = 100
	g.open_shop()
	g.pick_trail(5)
	expect("too expensive trail is refused", g.bank == 100 and g.trail_buying == -1 and g.trail_style == 0)
	g.pick_trail(2)
	expect("first tap on a trail only asks", g.bank == 100 and g.trail_buying == 2)
	g.pick_trail(2)
	g.pick_trail(2)
	expect("second tap buys once and wears it", g.bank == 20 and g.trails_owned == [0, 2] and g.trail_style == 2)
	g.pick_trail(0)
	drop(g)
	g = fresh()
	expect("ten trails to choose from", g.TRAILS.size() == 10 and g.TRAILS[9][0] == "나뭇잎")
	expect("trails survive a restart", g.trails_owned == [0, 2] and g.trail_style == 0 and g.bank == 20)
	drop(g)
	put(SAVE, "{\"trails\":[12,\"x\",3],\"trail\":5}")
	g = fresh()
	expect("unknown or unowned trails are dropped", g.trails_owned == [0, 3] and g.trail_style == 0)
	expect("ten tail styles fit the shop", g.TRAILS.size() == 10 and g.trail_ink(8, 0, "#fff")[0] != g.trail_ink(9, 0, "#fff")[0])
	drop(g)
	clear()
	put(BOARD, "{\"name\":5,\"runs\":[{\"score\":10,\"hero\":77},{\"score\":\"x\"},3,{\"name\":\"가나다라마바사아자차\",\"score\":50,\"wave\":2,\"hero\":1}]}")
	g = fresh()
	expect("bad rows are dropped", g.board_list().size() == 1 and g.board_list()[0].name == "가나다라마바사아")
	drop(g)
	_balance()
	_variety()
	_money()
	_store()
	_store_restore()
	_ledger()
	_account_delete()
	_flow()
	_intro()
	_fence()
	_workshop()
	_treasure()
	_board_kit()
	_board_online()
	_board_guard()
	_heroes()
	_mastery()
	_skills()
	_heroes2()
	_builds()
	_chapters()
	_bosses()
	_relics()
	_twists()
	_polish()
	_twist_result()
	_qa()
	_hints()
	_balance_pass()
	_stamps()
	_ladders()
	_tutor()
	_nudge()
	_signin_gift()
	_screen_flow()
	_qa_round()
	_ad_dia()
	_sound_cues()
	_fever()
	_coin_rate()
	_impact()
	_aim_cancel()
	_words()
	_skill_cancel()
	clear()
	print("failed ", failed)
	get_tree().quit(failed)


## The workshop: buying talents, keeping them, and what they change in a run.
func _workshop() -> void:
	clear()
	# A save from before the workshop.
	put(SAVE, "{\"bank\":200,\"owned\":[0],\"hero\":0,\"best\":3,\"high\":500,\"sound\":true,\"music\":true}")
	var g := fresh()
	expect("an old save has no talents", g.talents == [0, 0, 0, 0, 0, 0, 0] and g.bank == 200)
	g.begin_run()
	var base_delay: float = g.delay()
	expect("no talents leave the run as it was", g.cap == 3 and g.hp == 3 and g.rerolls == 1 and g.gem_reach() == 22.0 and is_equal_approx(base_delay, 1.45))
	g.go_home()
	g.bank = 400
	g.ui_time = 10.0
	g.open_workshop()
	g.buy_talent(0)
	g.buy_talent(3)
	expect("one tap buys one level, a quick second tap is ignored", g.bank == 80 and g.talents == [1, 0, 0, 0, 0, 0, 0])
	g.ui_time += 1
	g.buy_talent(3)
	expect("the next tap buys again", g.bank == 30 and g.talents == [1, 0, 0, 1, 0, 0, 0])
	g.ui_time += 1
	g.buy_talent(0)
	expect("too few coins is refused", g.bank == 30 and g.talents[0] == 1 and g.workshop_note.contains("930"))
	g.bank = 2000
	g.talents[4] = 2
	g.ui_time += 1
	g.buy_talent(4)
	expect("a full talent costs nothing more", g.bank == 2000 and g.talents[4] == 2 and g.talent_price(4) == 0)
	g.save()
	drop(g)
	g = fresh()
	var saved: Variant = g.read_json(SAVE)
	expect("talents survive a restart", g.talents == [1, 0, 0, 1, 2, 0, 0] and g.bank == 2000 and saved.talents.heart == 1 and saved.talents.reroll == 2)
	drop(g)
	put(SAVE, "{\"bank\":5,\"talents\":{\"heart\":99,\"xp\":-3,\"coin\":\"x\",\"reach\":1.5,\"charge\":4,\"zap\":3}}")
	g = fresh()
	expect("broken talent values read safely", g.talents == [4, 4, 0, 0, 0, 0, 0])
	g.talents = [2, 5, 5, 5, 2, 3, 1]
	g.begin_run()
	expect("talents apply at the start", g.cap == 5 and g.hp == 5 and g.rerolls == 3 and is_equal_approx(g.delay(), 1.45 * .85) and is_equal_approx(g.gem_reach(), 32.5) and g.slots() == 3)
	var was: int = g.bank
	g.pay(10)
	expect("coins come in 20% faster", g.bank - was == 12)
	g.gems.clear()
	g.items.clear()
	var o := Core.Gem.new(g.p.x + 40, g.p.y)
	o.v = 1.0
	o.at = g.time - 1
	g.gems.append(o)
	g.xp = 0
	g.collect()
	expect("shards are picked up from further and give 20% more", g.gems.is_empty() and is_equal_approx(g.xp, 1.2))
	g.talents = [0, 0, 0, 0, 0, 0, 0]
	g.gems.append(o)
	g.xp = 0
	g.collect()
	expect("without the magnet the same shard stays", g.gems.size() == 1 and g.xp == 0.0)
	drop(g)
	clear()


## Board records carry the hero's level and the treasures worn. Old records without them still load and show as before.
func _board_kit() -> void:
	clear()
	put(SAVE, "{\"bank\":0,\"owned\":[0],\"hero\":0,\"best\":3,\"high\":500,\"plays\":3,\"stars\":[7,7,0],\"hero_lv\":{\"duck\":7},\"treasure\":{\"have\":{\"bird\":2,\"key\":5},\"on\":[\"bird\",\"key\"]}}")
	put(BOARD, "{\"name\":\"감자\",\"runs\":[{\"name\":\"옛날\",\"score\":700,\"wave\":5,\"hero\":1,\"at\":\"2026-12-01T00:00:00Z\",\"daily\":0}]}")
	var g := fresh()
	var old: Dictionary = g.board_list()[0]
	expect("an old record loads with no level and no treasures", g.board_list().size() == 1 and old.name == "옛날" and old.lv == 0 and old.tre == [] and g.board_worn(old) == [])
	var sent: Dictionary = g.board_payload(old)
	expect("an old record sends only the old fields", sent.keys() == ["name", "score", "wave", "hero"] and sent.score == 700)
	g.begin_run()
	g.score = 900
	g.room = 4
	g.give_up()
	var run: Dictionary = g.board_run
	expect("a run records the hero's level and the treasures worn", run.lv == 7 and g.hero_lv[0] == 7 and run.tre == ["bird:2", "key:4"])
	sent = g.board_payload(run)
	expect("the submit payload has hero, level and treasures", sent.hero == 0 and sent.lv == 7 and sent.tre == ["bird:2", "key:4"] and sent.score == 900 and sent.wave == 4 and sent.name == "감자" and not sent.has("at"))
	sent.tre.append("pig:1")
	expect("the payload is a copy", run.tre.size() == 2)
	drop(g)
	g = fresh()
	var list: Array = g.board_list()
	expect("the local board keeps both after a restart", list.size() == 2 and list[0].score == 900 and list[0].lv == 7 and list[0].tre == ["bird:2", "key:4"] and list[1].name == "옛날" and list[1].lv == 0 and list[1].tre == [])
	expect("worn treasures read back as index and level", g.board_worn(list[0]) == [[Tre.BIRD, 2], [Tre.KEY, 4]])
	g.open_board()
	g._board_open_card(list[0])
	g.board_back()
	expect("back closes the card first", g.mode == "board" and g.board_card.is_empty())
	g.board_back()
	expect("then the board", g.mode != "board")
	drop(g)
	# Only the board file: the save's best (900) is not on this new file and would be added as an old best.
	DirAccess.remove_absolute(SAVE)
	put(BOARD, "{\"runs\":[{\"name\":\"a\",\"score\":10,\"hero\":0,\"lv\":99,\"tre\":[\"bird:9\",\"zzz:1\",\"bird:2\",\"bird:3\",5,\"key:4\",\"pig:1\",\"doll:1\"]},{\"name\":\"b\",\"score\":20,\"hero\":0,\"lv\":\"x\",\"tre\":\"bird:2\"},{\"name\":\"c\",\"score\":30,\"hero\":0,\"lv\":20,\"tre\":[]}]}")
	g = fresh()
	list = g.board_list()
	expect("broken levels and treasures are dropped, at most one per slot", list.size() == 3 and list[2].lv == 0 and list[2].tre == ["bird:2", "key:4", "pig:1"] and list[1].lv == 0 and list[1].tre == [] and list[0].lv == 20)
	drop(g)
	clear()


## The online lists as web/online.js hands them over, and what the board shows from them or from this device.
func _board_online() -> void:
	clear()
	put(BOARD, "{\"name\":\"감자\",\"runs\":[{\"name\":\"감자\",\"score\":900,\"wave\":4,\"hero\":0,\"lv\":7,\"tre\":[\"bird:2\"]},{\"name\":\"옛날\",\"score\":700,\"wave\":5,\"hero\":1},{\"name\":\"감자\",\"score\":5000,\"wave\":5,\"hero\":1,\"daily\":20500}]}")
	var g := fresh()
	expect("the best run under this name, daily runs left out", g.board_best().score == 900 and g.board_payload(g.board_best()).tre == ["bird:2"])
	var v: Dictionary = g.board_rows()
	expect("offline the board shows this device's records", not g.online.ready and v.rows.size() == 2 and v.note == "" and v.mine.is_empty())
	g.online.ready = true
	g.board_net = "all"
	expect("online, a list not read yet waits", g.board_rows().get("wait", false) and g.board_rows().rows.is_empty())
	var top := [{"name": "하늘", "score": 5000.0, "wave": 20.0, "hero": 2.0, "lv": 20.0, "tre": ["thunder:4", "zzz:1"], "me": false},
		{"name": "x", "score": "bad"}, {"name": "나", "score": 3000.0, "wave": 9.0, "hero": 1.0, "me": true}, {"name": "y", "score": 10.0, "hero": 99.0}, 7]
	g.online.take_board({"kind": "board", "list": "all", "rows": top, "mine": null})
	v = g.board_rows()
	expect("online rows are cleaned and old ones without a level stay", v.rows.size() == 2 and v.rows[0].lv == 20 and v.rows[0].tre == ["thunder:4"] and v.rows[1].lv == 0 and v.rows[1].tre == [] and v.mine.is_empty())
	expect("the account's own row is marked, not a row with the same name", v.rows[1].me and not v.rows[0].me and g.board_mine(v.rows[1]) and not g.board_mine({"name": "감자", "score": 1, "me": false}))
	expect("a guest is told signing in puts their records up", v.note.contains("로그인"))
	g.online.signed_in = true
	g.online.take_board({"list": "week", "rows": [top[0]], "mine": {"name": "나", "score": 100.0, "wave": 3.0, "hero": 0.0, "lv": 4.0, "rank": 120.0}})
	g.board_net = "week"
	v = g.board_rows()
	expect("my record below the top comes with its rank", v.rows.size() == 1 and v.mine.rank == 120 and v.mine.me and v.mine.lv == 4 and v.note == "")
	g.online.take_board({"list": "all", "failed": "unavailable"})
	g.board_net = "all"
	expect("a failed read keeps the rows it had", g.board_rows().rows.size() == 2 and g.online.boards.all.state == "failed")
	g.online.boards = {}
	g.online.take_board({"list": "all", "failed": "unavailable"})
	v = g.board_rows()
	expect("with nothing read, a failed list shows this device's records", v.rows.size() == 2 and v.rows[0].name == "감자" and v.note.contains("기기"))
	g.online.take_board({"list": "zzz", "rows": []})
	g.online.take_board({"list": "week", "rows": "x", "mine": 5})
	expect("unknown lists and broken events change nothing harmful", not g.online.boards.has("zzz") and g.online.boards.week.rows == [] and g.online.boards.week.mine.is_empty())
	g.board_day = test_day()
	expect("daily lists stay on this device", g.board_rows().rows.size() == 1 and g.board_rows().rows[0].score == 5000 and g.board_rows().note == "")
	g.online.ready = false
	g.online.signed_in = false
	drop(g)
	clear()


## The online board's guards: the name filter (src/names.gd), the run bounds (board.gd run_ok), both kept in step with
## the rules file next to the project (../firestore.rules), and the cloud save when accounts switch on one device.
func _board_guard() -> void:
	clear()
	var g := fresh()
	var bad := ["시발", "시1발", "시 발", "씨.발", "ㅅㅂ", "ㅅ발", "ㅆㅂ", "ㅂㅅ", "ㅄ", "병1신", "븅신", "개새끼", "좆밥", "존나", "지랄", "섹스",
		"FUCK", "f u c k", "fu_ck", "sh1t", "$hit", "ｓｈｉｔ", "ѕhit", "Bitch", "ass", "a55", "nigga", "운영자", "운 영 자", "관리자", "공식",
		"Admin", "ADMIN1", "official", "GM", "GM감자", "gm_1", "dev", "넷마블", "ㅗㅗ", "ㅁㅊ"]
	var good := ["감자", "탐험가", "수박", "사비", "시바견", "서버", "class", "grape", "title", "Ashton", "gmon", "devil", "model", "1004", "a1b2",
		"하늘", "새벽", "Dino", "고양이", "바람돌이", "kkkk ㅋㅋ"]
	var caught := bad.filter(func(n: String) -> bool: return g.name_bad(n))
	var passed := good.filter(func(n: String) -> bool: return not g.name_bad(n))
	expect("bad words, spaced, marked, digit, look-alike and jamo tricks, and official names are refused (%d/%d)" % [caught.size(), bad.size()], caught.size() == bad.size())
	expect("clean names pass, 수박 and 사비 included (%d/%d)" % [passed.size(), good.size()], passed.size() == good.size())
	put(BOARD, "{\"name\":\"감자\",\"runs\":[{\"name\":\"시1발\",\"score\":900,\"wave\":4,\"hero\":0}]}")
	g.board_data = {}
	expect("a bad name already on a board shows as the default name", g.board_open().runs[0].name == g.NOBODY and g.board_clean({"name": "ㅅㅂ", "score": 5.0, "hero": 0.0}).name == g.NOBODY)
	g.board_rename("병 신")
	expect("renaming to a bad name changes nothing", g.board_open().name == "감자")
	var pay: Dictionary = g.board_payload({"name": "f.u.c.k", "score": 900, "wave": 4, "hero": 0,
		"run": {"time": 50.0, "kills": 20, "dashes": 14, "hits": 2, "skills": 1, "coins": 80, "extra": 5}})
	expect("a run goes up with its stats only, a bad old name as the default", pay.name == g.NOBODY and pay.run.time == 50 and pay.run.kills == 20
		and pay.run.keys() == ["time", "kills", "dashes", "hits", "skills", "coins"] and not g.board_payload({"name": "a", "score": 1, "wave": 1, "hero": 0}).has("run"))
	var Online := preload("res://src/online.gd")
	expect("the game version goes with the stats", Online._versioned(pay).run.ver == Online.VERSION and not Online._versioned({"score": 1}).has("run"))
	# A real run: its stats come from the fight.
	g.begin_run()
	g.score = 1234
	g.room = 3
	g.kills = 17
	g.swipes = 9
	g.run_hits = 2
	g.skill_uses = 1
	g.earned = 60
	g.run_time = 41.7
	g.board_submit()
	expect("a finished run keeps its stats", g.board_run.run == {"time": 41, "kills": 17, "dashes": 9, "hits": 2, "skills": 1, "coins": 60})
	g.start({})
	expect("a new run counts hits from zero", g.run_hits == 0)
	g.board_run = {}
	g.score = 0
	drop(g)
	# The rules file says the same.
	var rules_path := ProjectSettings.globalize_path("res://").path_join("../firestore.rules")
	var rules := FileAccess.get_file_as_string(rules_path)
	if rules.is_empty():
		print("note  no rules file at ", rules_path, ": rule checks skipped")
		return
	var B := preload("res://src/board.gd")
	var grab := func(pattern: String) -> PackedStringArray:
		var m := RegEx.create_from_string(pattern).search(rules)
		return m.strings.slice(1) if m else PackedStringArray()
	var words: PackedStringArray = grab.call("\\.matches\\('\\.\\*\\(([^)]+)\\)\\.\\*'\\)")
	var missed := Array(words[0].split("|") if words.size() else PackedStringArray()).filter(func(w: String) -> bool: return not B.name_bad(w))
	expect("every word the rules refuse in a name, the game refuses first", words.size() == 1 and words[0].split("|").size() > 20 and missed.is_empty())
	expect("the rules check only types and sizes, nothing from the score formula", not rules.contains("d.score <=") and not rules.contains("runs/") and rules.contains("d.score < 1000000000"))
	var tool := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../tools/review_board.cjs"))
	var salt := RegEx.create_from_string("const SUM_SALT = '([^']+)'").search(FileAccess.get_file_as_string("res://web/online.js"))
	expect("the review tool and web/online.js use the same check sum and know this version", salt != null and tool.contains("const SUM_SALT = '%s'" % salt.strings[1])
		and tool.contains("'%s'" % Online.VERSION))
	# Two accounts on one phone: switching back and forth must not copy money from one to the other.
	var phone := {"bank": 0.0, "dia": 0.0, "owned": [0.0]}
	var acc_a := {"bank": 0.0, "dia": 0.0, "owned": [0.0]}
	var acc_b := {"bank": 900.0, "dia": 5000.0, "owned": [0.0, 3.0]}
	var on_b: Dictionary = Online.combine(phone, acc_b, true, "A", "B")
	var on_a: Dictionary = Online.combine(on_b, acc_a, true, "B", "A")
	expect("switching accounts on one phone gives each account its own save, nothing copied", on_b == acc_b and on_a.dia == 0.0 and on_a.bank == 0.0 and on_a.owned == [0.0])
	var guest := {"bank": 300.0, "dia": 40.0, "owned": [0.0, 2.0]}
	var joined: Dictionary = Online.combine(guest, {"bank": 100.0, "dia": 60.0, "owned": [0.0]}, true, "", "A")
	expect("a guest save still joins an account once with nothing lost", joined.bank == 300.0 and joined.dia == 60.0 and joined.owned.has(2.0))
	var same_acc: Dictionary = Online.combine({"bank": 10.0, "best": 9.0}, {"bank": 50.0, "best": 3.0}, true, "A", "A")
	expect("the same account merges as before", same_acc.bank == 50.0 and same_acc.best == 9.0)
	expect("a new account with an empty cloud gets this device's save", Online.combine(guest, {}, true, "B", "A") == guest)
	clear()


## Treasures (src/treasure.gd): the save, the draw and its odds, slots and star gifts, and what each one does in a run.
func _treasure() -> void:
	clear()
	put(SAVE, "{\"bank\":200,\"owned\":[0],\"hero\":0,\"best\":3,\"high\":500,\"sound\":true,\"music\":true}")
	var g := fresh()
	expect("an old save holds no treasures", g.tre_have.size() == Tre.count() and g.tre_have.all(func(n: int) -> bool: return n == 0) and g.tre_on.is_empty() and g.tre_pity == 0 and g.tre_gifts.is_empty())
	expect("one slot before any star", g.tre_slots() == 1)
	g.begin_run()
	expect("nothing worn leaves the run as it was", g.tre_lv.is_empty() and g.tre_charge() == 1.0 and range(Tre.count()).all(func(i: int) -> bool: return g.tre_value(i) == 0.0))
	drop(g)
	expect("fourteen treasures, every line filled", Tre.count() == 14 and range(Tre.count()).all(func(i: int) -> bool: return range(1, 6).all(func(lv: int) -> bool: return Tre.line(i, lv).length() > 4)))
	expect("levels from copies", [0, 1, 2, 3, 4, 5, 7, 8, 9].map(func(n: int) -> int: return Tre.level(n)) == [0, 1, 2, 3, 3, 4, 4, 5, 5] and Tre.to_next(3) == 2 and Tre.to_next(8) == 0)
	var sum := 0.0
	for i in Tre.count():
		sum += Tre.percent(i)
	expect("the odds add up to 100 and the grades to 60, 30, 10", is_equal_approx(sum, 100.0) and is_equal_approx(Tre.grade_percent(0), 60.0) and is_equal_approx(Tre.grade_percent(1), 30.0) and is_equal_approx(Tre.grade_percent(2), 10.0))
	var rng := RandomNumberGenerator.new()
	var sure := true
	for k in 200:
		rng.seed = k
		sure = sure and Tre.LIST[Tre.roll(rng, Tre.PITY - 1)][2] == 2
	expect("the pity draw is always 전설", sure)
	var seen := {}
	rng.seed = 5
	for k in 4000:
		var i := Tre.roll(rng, 0)
		seen[i] = seen.get(i, 0) + 1
	expect("every treasure can come out, the common ones most", seen.size() == Tre.count() and seen[Tre.WHEEL] > seen[Tre.BIRD] and seen[Tre.BIRD] > seen[Tre.DOLL])
	# Broken values read safely.
	put(SAVE, "{\"bank\":5,\"stars\":[7,7,0],\"treasure\":{\"have\":{\"bird\":99,\"zzz\":3,\"pig\":-1,\"key\":\"x\",\"doll\":2.5},\"on\":[\"pig\",\"bird\",\"bird\",5,\"zzz\"],\"pity\":999,\"draws\":\"x\",\"gifts\":[3,\"x\",7]}}")
	g = fresh()
	expect("broken treasure values read safely", g.tre_have[Tre.BIRD] == 8 and g.tre_have[Tre.PIG] == 0 and g.tre_have[Tre.KEY] == 0 and g.tre_have[Tre.DOLL] == 0 and g.tre_on == [Tre.BIRD] and g.tre_pity == Tre.PITY - 1 and g.tre_draws == 0 and g.tre_gifts == [3])
	expect("six stars open the second slot", g.stars_lit() == 6 and g.tre_slots() == 2)
	drop(g)
	# Drawing: paid at once, saved, and a quick second tap is ignored.
	clear()
	put(SAVE, "{\"bank\":650,\"dia\":25}")
	g = fresh()
	g.ui_time = 10.0
	g.tre_rng.seed = 3
	var got: Array = g.draw_treasures(1, true)
	var again: Array = g.draw_treasures(1, true)
	expect("one coin draw pays once, a quick second tap is ignored", got.size() == 1 and again.is_empty() and g.bank == 350 and g.tre_draws == 1)
	expect("the first treasure goes straight into the open slot", g.tre_on == [got[0].i] and got[0].new and got[0].to == 1)
	g.ui_time += 1
	g.draw_treasures(1, false)
	expect("a diamond draw", g.dia == 5 and g.tre_draws == 2)
	g.ui_time += 1
	g.draw_treasures(10, true)
	expect("too few coins is refused", g.bank == 350 and g.tre_draws == 2 and g.tre_note.contains("2350"))
	g.ui_time += 1
	g.draw_treasures(1, false)
	expect("too few diamonds is refused", g.dia == 5 and g.tre_note.contains("15"))
	drop(g)
	g = fresh()
	var saved: Variant = g.read_json(SAVE)
	expect("draws survive a restart", g.tre_draws == 2 and g.bank == 350 and g.dia == 5 and saved.treasure.have is Dictionary and saved.treasure.on.size() == 1)
	# Pity counts draws with no 전설.
	g.tre_pity = Tre.PITY - 1
	g.bank = 3000
	g.ui_time += 1
	var ten: Array = g.draw_treasures(10, true)
	expect("ten draws, the first one past the pity is 전설", ten.size() == 10 and ten[0].grade == 2 and g.bank == 300)
	# Copies past the top level are coins.
	g.tre_have[Tre.PIG] = 8
	var was: int = g.bank
	var r: Dictionary = g.tre_gain(Tre.PIG)
	expect("a copy past the top level pays coins", g.tre_have[Tre.PIG] == 8 and r.coins == Tre.SPARE_COINS[0] and g.bank - was == Tre.SPARE_COINS[0])
	# Wearing: slots fill, a full row refuses, taking off frees one.
	g.tre_on = []
	g.tre_have[Tre.BIRD] = 1
	g.tre_have[Tre.KEY] = 1
	g.ui_time += 1
	g.equip_treasure(Tre.BIRD)
	g.ui_time += 1
	g.equip_treasure(Tre.KEY)
	expect("one slot holds one treasure", g.tre_on == [Tre.BIRD] and g.tre_bad)
	g.ui_time += 1
	g.equip_treasure(Tre.BIRD)
	g.ui_time += 1
	g.equip_treasure(Tre.KEY)
	expect("taking one off frees the slot", g.tre_on == [Tre.KEY])
	# Star gifts: once each, only with the stars.
	g.stars[0] = 7
	g.ui_time += 1
	g.claim_gift(1)
	expect("a gift waits for its stars", not g.tre_gifts.has(8))
	var birds: int = g.tre_have[Tre.BIRD]
	g.claim_gift(0)
	g.ui_time += 1
	g.claim_gift(0)
	expect("three stars give the bird, once", g.tre_gifts == [3] and g.tre_have[Tre.BIRD] == birds + 1 and g.tre_gift_ready() == -1)
	drop(g)
	# The cloud merge keeps the larger copy count and every gift taken.
	var Online := preload("res://src/online.gd")
	var mixed: Dictionary = Online.merge({"treasure": {"have": {"bird": 3, "pig": 1}, "on": ["bird"], "gifts": [3]}}, {"treasure": {"have": {"bird": 1, "key": 2}, "on": ["key"], "gifts": [8]}}, true, false)
	expect("the cloud merge keeps copies and gifts from both sides", mixed.treasure.have.bird == 3 and mixed.treasure.have.key == 2 and mixed.treasure.have.pig == 1 and mixed.treasure.gifts.has(3) and mixed.treasure.gifts.has(8) and mixed.treasure.on == ["key"])
	# What each one does in a run.
	g = _tre_run([[Tre.BIRD, 1]])
	var e: Core.Foe = _foe(g, 210, 300, 5)
	g.tre_step(Tre.LIST[Tre.BIRD][4][0] - .1)
	var before: int = g.shots.size()
	g.tre_step(.2)
	expect("the bird fires a homing star on its clock", g.shots.size() == before + 1 and g.shots[-1].own and g.shots[-1].target == e and g.tre_tick == 0.0)
	drop(g)
	g = _tre_run([[Tre.BOMB, 1]])
	g.tre_dash()
	expect("the bomb is left where the dash begins", g.bombs.size() == 1 and g.bombs[0].x == g.p.x and g.bombs[0].r == float(Tre.LIST[Tre.BOMB][4][0]) and g.bombs[0].n == Tre.LIST[Tre.BOMB][5][0])
	drop(g)
	g = _tre_run([[Tre.HAMMER, 3]])
	e = _foe(g, g.p.x + 80, g.p.y, 5)
	g.dash = Core.Dash.new()
	g.dash.contacts = Tre.HAMMER_HITS - 1
	g.tre_land()
	expect("the hammer waits for %d in one dash" % Tre.HAMMER_HITS, e.h == 5)
	g.dash.contacts = Tre.HAMMER_HITS
	g.tre_land()
	expect("that many or more shake the floor", e.h == 5 - Tre.LIST[Tre.HAMMER][5][2])
	g.dash = null
	drop(g)
	g = _tre_run([[Tre.ROCKET, 1]])
	var crown: Core.Foe = _foe(g, 210, 300, 0)
	var near: Core.Foe = _foe(g, 260, 300, 5)
	g.tre_pop(crown)
	expect("the crown rocket bursts round a fallen crown", near.h == 5 - Tre.LIST[Tre.ROCKET][5][0])
	drop(g)
	g = _tre_run([[Tre.THUNDER, 1]])
	var hit: Core.Foe = _foe(g, 210, 300, 5)
	var a: Core.Foe = _foe(g, 280, 300, 5)
	var b: Core.Foe = _foe(g, 140, 300, 5)
	var c: Core.Foe = _foe(g, 210, 380, 5)
	var d: Core.Foe = _foe(g, 210, 200, 5)
	g.tre_hit(hit)
	g.tre_hit(hit)
	var zap: int = Tre.LIST[Tre.THUNDER][5][0]
	expect("the wave's first hit sends thunder to the three closest, once", a.h == 5 - zap and b.h == 5 - zap and c.h == 5 - zap and d.h == 5)
	g.tre_wave()
	g.tre_hit(hit)
	expect("the next wave's first hit sends it again", a.h == 5 - 2 * zap and d.h == 5)
	drop(g)
	g = _tre_run([[Tre.BUBBLE, 1]])
	g.room = 1
	g.tre_wave()
	var hp: int = g.hp
	g.hurt(false, "test", Core.Pt.new(g.p.x, g.p.y - 50))
	expect("the bubble takes one blow", g.hp == hp and not g.tre_bubble and g.inv > 0)
	g.room = 2
	g.tre_wave()
	expect("level 1 brings it back every third wave", not g.tre_bubble)
	g.room = 4
	g.tre_wave()
	expect("on the fourth wave it is back", g.tre_bubble)
	drop(g)
	g = _tre_run([[Tre.DOLL, 3]])
	g.hp = 1
	g.hurt(false, "test", Core.Pt.new(g.p.x, g.p.y - 50))
	expect("the doll stands the hero up with two hearts", g.hp == 2 and g.mode == "play" and g.tre_risen and is_equal_approx(g.inv, 2.5))
	g.inv = 0
	g.hp = 1
	g.hurt(false, "test", Core.Pt.new(g.p.x, g.p.y - 50))
	expect("only once a run", g.hp == 0 and g.mode == "dying")
	drop(g)
	g = _tre_run([[Tre.WHEEL, 1], [Tre.KEY, 1]])
	g.hp = 1
	g.tre_wave_at = g.time - 10
	expect("the wheel speeds the charge on the last heart", is_equal_approx(g.tre_charge(), 1.3))
	g.hp = 2
	g.tre_wave_at = g.time - 1
	expect("the key doubles it at a wave's start", is_equal_approx(g.tre_charge(), 2.0))
	g.tre_wave_at = g.time - 4.5
	expect("for four seconds at level 1", g.tre_charge() == 1.0)
	drop(g)
	g = _tre_run([[Tre.SPRING, 1]])
	g.charges = 0
	g.refill = 0
	g.tre_bounce()
	expect("the spring fills a tenth of a dash per wall", is_equal_approx(g.refill, g.delay() * .1))
	drop(g)
	g = _tre_run([[Tre.RATTLE, 5]])
	g.chain(_foe(g, 210, 300, 0))
	expect("the rattle holds the combo longer", is_equal_approx(g.combo.left, g.WINDOW_TIME + 1.2))
	drop(g)
	g = _tre_run([[Tre.PIG, 1]])
	was = g.bank
	g.tre_combo(4)
	g.tre_combo(10)
	expect("the piggy bank pays a tenth of a combo of five or more", g.bank - was == 1)
	drop(g)
	g = _tre_run([[Tre.MAGNET, 2]])
	var o := Core.Gem.new(g.p.x + 300, g.p.y - 300)
	o.v = 1.0
	o.at = g.time - 1
	g.gems.append(o)
	g.xp = 0
	g.tre_rest()
	expect("the magnet pulls every shard in at the wave's end, with 3% more", g.gems.is_empty() and is_equal_approx(g.xp, 1.03))
	drop(g)
	g = _tre_run([[Tre.LUNCH, 3]])
	g.boss = true
	g.room = 5
	g.hp = 1
	g.tre_rest()
	expect("the lunchbox heals after a chapter boss", g.hp == 3)
	was = g.bank
	g.tre_rest()
	expect("at full hearts it pays coins", g.hp == 3 and g.bank - was == 10)
	drop(g)
	# Worn treasures reach the run through the save; slots past the open ones are not used.
	clear()
	put(SAVE, "{\"treasure\":{\"have\":{\"bird\":2,\"key\":1},\"on\":[\"bird\",\"key\"]}}")
	g = fresh()
	g.begin_run()
	expect("a run reads what is worn, up to the open slots", g.tre_lv == {Tre.BIRD: 2})
	drop(g)
	clear()


## A run past the tutorial with these [treasure, level] worn and an empty field.
func _tre_run(worn: Array) -> Node2D:
	var g := fresh()
	g.start({})
	g.first = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.p = Core.Pt.new(210, 600)
	for w: Array in worn:
		g.tre_lv[w[0]] = w[1]
	return g


## A game in the middle of a run on this wave, with no enemies on the field. Bosses keep the old order (no deal).
func _at(room: int) -> Node2D:
	var g := fresh()
	g.start({})
	g.boss_deal = -1
	g.first = false
	g.room = room
	g.boss = false
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.p = Core.Pt.new(210, 600)
	return g


## Steps one enemy and the floor traps for n frames.
func _run(g: Node2D, e: Core.Foe, n: int) -> void:
	for i in n:
		g._step_foe(e, .016, false)
		g._step_traps(.016, false)
		g._step_shots(.016, false)
		g.inv -= .016


## Boss moves, the second big one, the tin can and the new crowns.
func _variety() -> void:
	clear()
	var g := _at(15)
	var king := _foe(g, 210, 250, 40, 4)
	expect("wave 15 has the king", king.guard)
	g._king_next(king)
	var first: String = king.plan
	g._king_next(king)
	expect("the king charges after two volleys from wave 15", first == "volley" and king.plan == "charge")
	king.t = .9
	king.angle = PI
	var hp0: int = g.hp
	var lane := false
	for i in 200:
		_run(g, king, 1)
		lane = lane or king.aim != null
		if king.rush == null and king.aim == null:
			break
	expect("the charge shows its lane, runs it and hurts on it", lane and g.hp == hp0 - 1 and king.plan == "volley")
	expect("the shield faces the charge", absf(king.angle - PI / 2) < .05)
	drop(g)
	g = _at(5)
	king = _foe(g, 210, 250, 40, 4)
	var charged := false
	for i in 9:
		g._king_next(king)
		charged = charged or king.plan == "charge"
	king.rage = true
	var rage_charge := false
	for i in 3:
		g._king_next(king)
		rage_charge = rage_charge or king.plan == "charge"
	expect("the wave 5 king only charges once angry", not charged and rage_charge and king.legs == 0)
	drop(g)

	# The toy box: spread, bomb, spit, and the bomb ring once angry.
	g = _at(10)
	var box := _foe(g, 210, 250, 40, 4)
	var seen := []
	for i in 6:
		g._next_plan(box, g.BOX_PLANS)
		seen.append(box.plan)
	box.rage = true
	for i in 4:
		g._next_plan(box, g.BOX_PLANS)
		seen.append(box.plan)
	expect("the toy box turns through its moves, the ring only angry", seen.slice(0, 6) == ["bomb", "spit", "spread", "bomb", "spit", "spread"] and seen.slice(6).has("ring") and box.bomb == (box.plan == "bomb"))
	box.plan = "spit"
	box.t = .9
	box.aim = null
	_run(g, box, 1)
	expect("spitting marks three circles", g.traps.size() == 3 and g.traps.all(func(o: Core.Trap) -> bool: return o.kind == "spit" and o.t > .9))
	hp0 = g.hp
	var had: int = g.foes.size()
	for i in 90:
		g._step_traps(.016, false)
	var spat: Array = g.foes.slice(had)
	expect("each landing stands up as a plain teeth and hurts the player under it", g.traps.is_empty() and spat.size() == 3 and spat.all(func(o: Core.Foe) -> bool: return o.type == 1 and not o.elite) and g.hp == hp0 - 1)
	drop(g)
	g = _at(10)
	box = _foe(g, 300, 250, 40, 4)
	box.rage = true
	box.plan = "ring"
	box.t = .9
	_run(g, box, 1)
	var ring_ok: bool = g.traps.size() == 6 and g.traps.all(func(o: Core.Trap) -> bool: return absf(Core.span(o, box) - 96) < 30)
	_run(g, box, 110)
	expect("the bomb ring is laid round the box, then it warps away", ring_ok and Core.span(box, Core.Pt.new(300, 250)) > 100)
	drop(g)

	# The card king.
	g = _at(8)
	var card := _foe(g, 210, 250, 30, 9)
	card.mini = true
	card.turns = 1
	card.plan = "fan"
	card.t = .9
	_run(g, card, 1)
	var fan_aim: bool = card.aim != null
	_run(g, card, 60)
	expect("the card fan throws seven cards over 120 degrees", fan_aim and g.shots.size() == 7 and card.plan == "row")
	g.shots.clear()
	card.t = .9
	_run(g, card, 1)
	expect("the card row lies across the player", g.traps.size() == 1 and g.traps[0].kind == "lane" and g.near(g.p, g.traps[0], Core.Pt.new(g.traps[0].bx, g.traps[0].by), 280) < 1)
	hp0 = g.hp
	_run(g, card, 100)
	expect("the row pops and hurts", g.traps.is_empty() and g.hp == hp0 - 1)
	g.harm(card, card.h - card.full / 2, Core.Pt.new(210, 200), true)
	expect("the card king flies into a rage at half life from wave 8", card.rage)
	card.plan = "whirl"
	card.t = .9
	card.aim = null
	g.shots.clear()
	_run(g, card, 70)
	expect("angry, it throws a whirl of twelve", g.shots.size() == 12)
	drop(g)
	g = _at(3)
	card = _foe(g, 210, 250, 30, 5)
	card.mini = true
	g.harm(card, card.h - card.full / 2, Core.Pt.new(210, 200), true)
	g._train_rest(card)
	expect("the wave 3 train stays calm and never lays track", not card.rage and card.plan == "rush")
	drop(g)

	# The big train's track run.
	g = _at(13)
	var train := _foe(g, 100, 300, 30, 5)
	train.mini = true
	g._train_rest(train)
	expect("from wave 13 the train's next run lays track", train.plan == "loop" and train.legs == g.LOOP_LEGS)
	train.dazed = 0
	train.t = .9
	for i in 600:
		_run(g, train, 1)
		if train.dazed > 0:
			break
	expect("the track run turns and lays three stretches", g.tracks.size() == 3 and g.tracks.all(func(o: Core.Track) -> bool: return Core.hypot(o.bx - o.x, o.by - o.y) > 40))
	var bit: Core.Track = g.tracks[0]
	g.p = Core.Pt.new((bit.x + bit.bx) / 2, (bit.y + bit.by) / 2)
	g.inv = 0
	g.hp = g.cap
	hp0 = g.hp
	g._step_traps(.016, false)
	var hurt_on: bool = g.hp == hp0 - 1
	g.inv = 0
	g._step_traps(.016, true)
	expect("standing on the track hurts, dashing over it does not", hurt_on and g.hp == hp0 - 1)
	# The hurt band is TRACK_W either side of the line, which is how wide track_art draws the rails.
	var dx: float = bit.by - bit.y
	var dy: float = bit.x - bit.bx
	var dl := Core.hypot(dx, dy)
	var mid := Core.Pt.new((bit.x + bit.bx) / 2, (bit.y + bit.by) / 2)
	g.p = Core.Pt.new(mid.x + dx / dl * (g.TRACK_W - 1), mid.y + dy / dl * (g.TRACK_W - 1))
	g.inv = 0
	g._step_traps(.016, false)
	var edge_in: bool = g.hp == hp0 - 2
	g.p = Core.Pt.new(mid.x - dx / dl * (g.TRACK_W + 1), mid.y - dy / dl * (g.TRACK_W + 1))
	g.inv = 0
	g._step_traps(.016, false)
	expect("the track hurts within its drawn %d either side, not past it" % g.TRACK_W, edge_in and g.hp == hp0 - 2 and bit.w == g.TRACK_W)
	for i in 260:
		g._step_traps(.016, false)
	expect("the track fades", g.tracks.is_empty())
	expect("mini boss partners from wave 13", g.partner(3) == 0 and g.partner(8) == 0 and g.partner(13) == 7 and g.partner(18) == 7 and g.partner(23) == 9 and g.partner(28) == 5 and g.partner(14) == 0)
	drop(g)

	# The second big one.
	g = _at(12)
	g.p = Core.Pt.new(210, 600)
	g.next_wave()
	var bigs: Array = g.portals.filter(func(o: Core.Portal) -> bool: return o.mini).map(func(o: Core.Portal) -> int: return o.type)
	expect("wave 13 brings the big train and a big frog", bigs.size() == 2 and bigs.has(5) and bigs.has(7))
	drop(g)
	g = _at(13)
	var frog := _foe(g, 210, 250, 12, 7)
	frog.mini = true
	var pal := _foe(g, 210, 560, 3, 1)
	frog.t = .9
	_run(g, frog, 1)
	expect("the big frog marks three hops in a row", g.traps.size() == 3 and g.traps[2].t > g.traps[1].t and g.traps[1].t > g.traps[0].t)
	g.p = Core.Pt.new(60, 650)
	_run(g, frog, 140)
	expect("its landings hurt enemies too", pal.h < 3 and g.traps.is_empty())
	drop(g)

	# Later boss cycles bring company.
	for pair in [[14, "crowns"], [19, "card"], [24, "train"]]:
		g = _at(pair[0])
		g.next_wave()
		var crowns: int = g.portals.filter(func(o: Core.Portal) -> bool: return o.crown >= 0).size()
		var big: Array = g.portals.filter(func(o: Core.Portal) -> bool: return o.mini).map(func(o: Core.Portal) -> int: return o.type)
		var ok: bool = crowns == 2 if pair[1] == "crowns" else big == [9] if pair[1] == "card" else big == [5] and crowns == 1
		expect("wave %d boss brings company: %s" % [g.room, pair[1]], g.boss and ok)
		drop(g)
	g = _at(4)
	g.next_wave()
	expect("wave 5 boss comes alone", g.portals.all(func(o: Core.Portal) -> bool: return not o.mini and o.crown < 0))
	drop(g)

	# The tin can.
	g = _at(14)
	var can := _foe(g, 210, 300, 2, 14)
	expect("the tin can has its tip and picture", g.KIND_TIPS.has(14) and g.MOBS.has(g.foe_sprite(can)) and g.INTRO[14] == 14)
	can.t = .9
	_run(g, can, 1)
	var lid_aim: bool = can.aim != null and can.aim.left <= g.LID_REACH
	_run(g, can, 58)
	var out: bool = g.shots.size() == 1 and g.shots[0].back > 0
	var far := 0.0
	for i in 200:
		_run(g, can, 1)
		if g.shots.size():
			far = maxf(far, Core.span(g.shots[0], can))
		else:
			break
	expect("the lid flies out to its mark and comes home", lid_aim and out and far > 150 and g.shots.is_empty())
	drop(g)

	# Green and orange crowns.
	g = _at(16)
	var split := _foe(g, 210, 300, 2, 3)
	g._crown_up(split, 3)
	g.harm(split, 99, Core.Pt.new(210, 400), true)
	expect("a green crown splits into two plain ones", g.portals.size() == 2 and g.portals.all(func(o: Core.Portal) -> bool: return o.plain and o.type == 3))
	var fire := _foe(g, 300, 300, 2, 1)
	g._crown_up(fire, 4)
	g.harm(fire, 99, Core.Pt.new(300, 400), true)
	g.p = Core.Pt.new(300, 310)
	g.inv = 0
	hp0 = g.hp
	g._step_traps(.1, false)
	var early: bool = g.hp == hp0
	for i in 10:
		g._step_traps(.1, false)
	expect("an orange crown leaves embers that catch after a moment", g.tracks.size() == 1 and g.tracks[0].ember and early and g.hp == hp0 - 1)
	expect("five crowns have colours and tips", g.CROWN_INK.size() == 5 and g.ELITE_TIPS.size() == 5)
	g.room = g.ELITE_MORE
	g.spawned = 0
	var ranks := {}
	for i in 40:
		g.enemy(1, 210, 300, 5)
		if g.foes[-1].elite:
			ranks[g.foes[-1].rank] = true
	expect("from wave %d all five crowns turn up" % g.ELITE_MORE, ranks.size() == 5)
	g.room = 12
	ranks = {}
	for i in 40:
		g.enemy(1, 210, 300, 5)
		if g.foes[-1].elite:
			ranks[g.foes[-1].rank] = true
	expect("before wave 16 only the first three", ranks.keys().all(func(k: int) -> bool: return k < 3))
	for w in [3, 5, 8, 10, 13, 15, 18, 20, 23, 25, 28, 30]:
		var line: Array = g.boss_intro(w, w % 5 == 0)
		if line[1] == "" or line[1].contains("·") or line[1].length() > 24:
			expect("boss line for wave %d is short and plain" % w, false)
	drop(g)


func _seg(ax: float, ay: float, bx: float, by: float, kind := "", foe: Core.Foe = null) -> Core.Seg:
	var s := Core.Seg.new()
	s.a = Core.Pt.new(ax, ay)
	s.b = Core.Pt.new(bx, by)
	s.d = Core.hypot(bx - ax, by - ay)
	s.kind = kind
	s.foe = foe
	return s


func _foe(g: Node2D, x: float, y: float, h: int, type := 1) -> Core.Foe:
	g.enemy(type, x, y, 5)
	var e: Core.Foe = g.foes[-1]
	e.h = h
	e.full = h
	e.elite = false
	e.shell = false
	return e


## Wave strength, the toned down fire and stars, and the seven newer augments.
func _balance() -> void:
	clear()
	put(SAVE, "{\"aug\":21,\"bank\":7}")
	var g := fresh()
	expect("a newer augment in an old save slot still loads", g.gear_aug == 21 and g.bank == 7)
	drop(g)
	put(SAVE, "{\"aug\":14}")
	g = fresh()
	expect("an old saved augment keeps its meaning", g.gear_aug == 14 and g.AUGMENTS[14] == "불길")
	drop(g)
	clear()
	g = fresh()
	g.start({})
	g.first = false
	var cards := true
	for k in g.LIMIT.size():
		for l in g.LIMIT[k]:
			g.levels[k] = l
			var stats: Array = g._aug_stats(k)
			cards = cards and stats.size() > 0 and stats.all(func(s: Array) -> bool: return s[2] != "" and (l == 0 or s[1] != "" or s[0] in ["불길", "불길 폭", "거리", "피해", "하트", "회복"]))
			cards = cards and g.AUG_LINES.has(k) and g.ICON_CELLS.has(k) and g.aug_ink(k).begins_with("#") and g.AUGMENTS[k] != ""
		g.levels[k] = 0
	expect("every augment has a name, a line, an icon and real numbers on its card", cards)
	expect("seven new augments sit at the end", g.LIMIT.size() == 22 and g.AUGMENTS.size() == 22 and g.AUGMENTS[15] == "연쇄 번개" and g.AUGMENTS[21] == "생명 수확")
	# The curve
	var at := func(n: int) -> Array:
		g.room = n
		return [g.foe_life(1), g.pace(), g.fury(), g.elite_every(), g.crowd_cap(), g.boss_life(), g.big_life()]
	var w3: Array = at.call(3)
	var w12: Array = at.call(12)
	var w22: Array = at.call(22)
	var w32: Array = at.call(32)
	expect("the first waves stay friendly", w3[0] == 1 and w3[1] == 1.0 and w3[2] == 1.0 and w3[4] == 8)
	expect("enemy life climbs band by band", w3[0] < w12[0] and w12[0] < w22[0] and w22[0] < w32[0])
	expect("enemies walk faster and attack sooner late on", w32[1] > w22[1] and w22[1] > w12[1] and w32[2] < w22[2] and w22[2] < w12[2])
	expect("crowns come more often and the field holds more", w12[3] == 8 and w32[3] < w22[3] and w32[4] > w12[4])
	expect("bosses and big ones get tougher", w32[5] > w22[5] and w22[5] > w12[5] and w32[6] > w12[6])
	var w30: Array = at.call(30)
	var w30_zero: bool = g.endless() == 0
	var w44: Array = at.call(44)
	expect("past wave 30 it keeps climbing: more crowns, a fuller field, tougher bosses", w30_zero and g.endless() == 14 and w44[3] < w30[3] and w44[4] > w30[4] and w44[5] > w30[5])
	g.room = 16
	expect("a new band says what got harder", g.band_line() != "" and g.BANDS.has(13) and g.BANDS.has(31))
	g.room = 12
	# Fire burns each enemy once per pass, not on the dash's own hits, and overlaps do not stack
	g.foes.clear()
	g.levels[14] = 1
	var e := _foe(g, 210, 300, 10)
	var f1 := Core.Fire.new()
	f1.segs = [_seg(100, 300, 320, 300)]
	var f2 := Core.Fire.new()
	f2.segs = [_seg(100, 310, 320, 310)]
	g.fires.clear()
	g.fires.append_array([f1, f2])
	g.time = 5.0
	g._step_puzzles(.016)
	g._step_puzzles(.016)
	expect("two burning paths on one enemy burn once", e.h == 9)
	g.time += g.FIRE_GAP + .05
	g._step_puzzles(.016)
	expect("the second path burns it after the gap", e.h == 8)
	var f3 := Core.Fire.new()
	f3.segs = [_seg(100, 300, 320, 300)]
	f3.hit = {e: true}
	g.fires.clear()
	g.fires.append(f3)
	g.time += 2
	g._step_puzzles(.016)
	expect("a dash's own fire skips what the dash struck", e.h == 8)
	# The burning band is FIRE_EDGE either side of the path, measured to the enemy's edge, as drawn and as the card says.
	g.foes.clear()
	var inside := _foe(g, 210, 300, 10)
	inside.y = 300 + inside.r + g.FIRE_EDGE - 1
	var outside := _foe(g, 260, 300, 10)
	outside.y = 300 - outside.r - g.FIRE_EDGE - 1
	var f4 := Core.Fire.new()
	f4.segs = [_seg(100, 300, 320, 300)]
	g.fires.clear()
	g.fires.append(f4)
	g.time += 2
	g._step_puzzles(.016)
	expect("fire burns within its band and not past it", inside.h == 9 and outside.h == 10)
	expect("the fire card shows the band and life it burns with", g._aug_stats(14)[0][2] == "%.1f초" % g.FIRE_LIFE and g._aug_stats(14)[1][2] == str(roundi(g.FIRE_EDGE * 2)) and g.FIRE_EDGE >= 10)
	g.fires.clear()
	g.levels[14] = 0
	# Stars: the start and wall bounces share one cap
	g.levels[3] = 2
	g.shots.clear()
	g.dash = Core.Dash.new()
	g.shoot()
	for i in 3:
		g.shoot(1, true)
	expect("homing stars stop at twice their level per dash", g.shots.size() == 4)
	g.shots.clear()
	g.levels[3] = 0
	g.levels[1] = 5
	g.levels[9] = 4
	expect("landing burst hits softer, mirror shots as before", g.star_damage() == 3 and g.mirror_damage() == 5)
	g.levels[1] = 0
	g.levels[9] = 0
	# Chain lightning
	g.foes.clear()
	g.levels[15] = 2
	var a := _foe(g, 210, 300, 1)
	var b := _foe(g, 300, 300, 10)
	var c := _foe(g, 380, 330, 10)
	var far := _foe(g, 380, 600, 10)
	g.dash = Core.Dash.new()
	g.fx.clear()
	g.bash(a, _seg(150, 300, 210, 300, "enemy", a))
	var bolts: int = g.fx.filter(func(o) -> bool: return o.kind == "bolt").size()
	expect("chain lightning jumps from a dash kill", a.h <= 0 and b.h == 10 - g.base_damage() and c.h == 10 - g.base_damage() and far.h == 10 and bolts == 2)
	# Its reach runs to the next enemy's edge, the bolt is drawn BOLT_W wide, and what it crosses is hit too.
	g.foes.clear()
	g.levels[15] = 1
	a = _foe(g, 100, 300, 1)
	b = _foe(g, 100, 300, 10)
	b.x = 100 + g.BOLT_REACH + b.r - 2
	c = _foe(g, 100, 300, 10)
	# Beside the target, a little farther than it, still under the drawn bolt's end.
	c.x = b.x
	c.y = 300 + g.BOLT_W / 2 + c.r - 3
	far = _foe(g, 100, 300, 10)
	far.y = 300 - g.BOLT_REACH - far.r - 2
	g.dash = Core.Dash.new()
	g.fx.clear()
	g.bash(a, _seg(40, 300, 100, 300, "enemy", a))
	var wide: Array = g.fx.filter(func(o) -> bool: return o.kind == "bolt")
	expect("chain lightning reaches an edge %d away and hits what its bolt crosses" % g.BOLT_REACH, a.h <= 0 and b.h == 10 - g.base_damage() and c.h == 10 - g.base_damage() and far.h == 10 and wide.size() == 1 and wide[0].size == g.BOLT_W)
	expect("the lightning card shows its reach", g._aug_stats(15)[1][2] == str(roundi(g.BOLT_REACH)))
	g.levels[15] = 0
	# Fireworks
	g.foes.clear()
	g.levels[16] = 1
	a = _foe(g, 210, 300, 1)
	b = _foe(g, 260, 300, 10)
	c = _foe(g, 380, 300, 10)
	g.dash = Core.Dash.new()
	g.bash(a, _seg(150, 300, 210, 300, "enemy", a))
	expect("a dash kill bursts on its neighbours only", b.h == 10 - g.pop_damage() and c.h == 10)
	g.levels[16] = 0
	# Split shards
	g.foes.clear()
	g.levels[17] = 1
	a = _foe(g, 210, 300, 10)
	g.shots.clear()
	g.dash = Core.Dash.new()
	g._contact(_seg(150, 300, 210 - 40, 300, "enemy", a))
	var shards: Array = g.shots.filter(func(o) -> bool: return o.own)
	g._contact(_seg(150, 300, 210 - 40, 300, "enemy", a))
	expect("the first hit splits off two shards, once a dash", shards.size() == 2 and g.shots.size() == 2 and g.dash.split)
	g.shots.clear()
	g.levels[17] = 0
	# Shield break
	g.foes.clear()
	g.levels[19] = 1
	var tough := _foe(g, 210, 300, 6)
	tough.shell = true
	g.harm(tough, 1, Core.Pt.new(210, 360))
	expect("shield break goes through a shell", not tough.shell and tough.h == 5)
	var claw := _foe(g, 210, 450, 6, 6)
	claw.angle = PI / 2
	g.dash = Core.Dash.new()
	g.p = Core.Pt.new(210, 480)
	var bounce := _seg(210, 560, 210, 480, "shield", claw)
	bounce.ny = 1
	g._bounce(bounce)
	expect("shield break hurts through a shield it bounces off", claw.h == 5 and not g.breaking)
	g.levels[19] = 0
	g.harm(claw, 1, Core.Pt.new(210, 520))
	expect("without it the shield still blocks", claw.h == 5)
	# Combo engine: every fifth kill in a combo fires level + 1 stars that hit like a dash. It adds no damage.
	g.foes.clear()
	g.levels[20] = 1
	a = _foe(g, 210, 300, 10)
	g.shots.clear()
	g.combo = {"n": 3, "left": 1.0}
	g.chain(a)
	var none: int = g.shots.size()
	g.chain(a)
	var stars: Array = g.shots.filter(func(o) -> bool: return o.own and o.magic and o.power == g.base_damage())
	g.combo = {"n": 30, "left": 1.0}
	expect("combo engine fires 2 stars on the fifth, none before, and adds no damage", none == 0 and stars.size() == 2 and g.shots.size() == 2 and g.combo_bonus() == 0)
	g.shots.clear()
	g.combo = {}
	g.levels[20] = 0
	# Reaping and greed
	g.levels[21] = 1
	g.hp = g.cap - 1
	g.dash = Core.Dash.new()
	g.dash.kos = 5
	g._land()
	expect("five kills on one dash give back a heart", g.hp == g.cap)
	g.levels[21] = 0
	g.run_kit = {}
	var cap0: int = g.cap
	g.mode = "play"
	g.choose()
	g.choices = [18]
	g.mode = "pick"
	g.stock = 1
	g.take(18)
	var bank0: int = g.bank
	g.gold_part = 0
	g.pay(10)
	expect("greed costs a heart and pays more gold", g.cap == cap0 - 1 and g.hp <= g.cap and g.bank - bank0 == 16)
	drop(g)
	g = fresh()
	g.start({"aug": 18})
	expect("greed held from the start costs its heart too", g.cap == 2 and g.hp == 2)
	drop(g)


## Coins, diamonds, the hero split and the capsule draw.
func _money() -> void:
	var Cap := preload("res://src/capsule.gd")
	clear()
	var g := fresh()
	expect("a new save has no diamonds and no draws", g.dia == 0 and g.pity == 0 and g.draws == 0 and g.boss_paid == 0)
	drop(g)
	# A save from before diamonds: capsule heroes already bought with gold stay owned and chosen.
	put(SAVE, "{\"bank\":345,\"owned\":[0,1,2,3],\"hero\":3,\"best\":12,\"high\":9000,\"sound\":true,\"music\":true,\"trails\":[0,2],\"trail\":2}")
	g = fresh()
	expect("an old save loads with its coins and heroes", g.bank == 345 and g.owned == [0, 1, 2, 3] and g.hero == 3 and g.best == 12 and g.trail_style == 2)
	expect("and starts with no diamonds", g.dia == 0 and g.pity == 0 and g.attend_day == 0)
	g.dia = 77
	g.pity = 4
	g.draws = 13
	g.boss_paid = 15
	g.save()
	drop(g)
	g = fresh()
	expect("diamonds, pity and boss clears survive a restart", g.dia == 77 and g.pity == 4 and g.draws == 13 and g.boss_paid == 15 and g.bank == 345)
	expect("an old save without the 전설 count starts it at 0", g.legend_pity == 0)
	var saved: Variant = g.read_json(SAVE)
	expect("coins keep the old save name", saved is Dictionary and saved.bank == 345 and saved.dia == 77)
	drop(g)
	put(SAVE, "{\"dia\":-3,\"capsule\":{\"pity\":44,\"draws\":\"x\",\"legend\":999},\"attend\":null,\"boss_dia\":2.5}")
	g = fresh()
	expect("broken diamond fields read as safe values", g.dia == 0 and g.pity == Cap.PITY - 1 and g.legend_pity == Cap.PITY_LEGEND - 1 and g.draws == 0 and g.attend_day == 0 and g.boss_paid == 0)
	g.legend_pity = 12
	g.save()
	drop(g)
	g = fresh()
	expect("the 전설 count survives a restart", g.legend_pity == 12 and g.read_json(SAVE).capsule.legend == 12)
	g.legend_pity = 0
	drop(g)
	# The split: the duck is free, the other 레어 heroes for coins, every 에픽 and 전설 from the capsule only.
	clear()
	g = fresh()
	var coin_heroes := []
	for i in g.CAST.size():
		if g.CAST[i][2] > 0:
			coin_heroes.append(i)
	expect("coin heroes and capsule heroes split the cast", coin_heroes == [1, 5, 7, 8, 9, 10] and Cap.HEROES == [2, 6, 4, 11, 12, 3, 13, 14] and g.CAST[0][2] == 0)
	expect("the coin heroes are the 레어 ones, the capsule ones 에픽 and 전설", coin_heroes.all(func(h: int) -> bool: return Cap.grade_of_hero(h) == 0) and Cap.HEROES.all(func(h: int) -> bool: return Cap.grade_of_hero(h) >= 1))
	var every := true
	for h in Cap.HEROES:
		every = every and g.CAST[h][2] == 0 and Cap.POOL.any(func(o: Array) -> bool: return o[0] == "hero" and o[1] == h)
	expect("every capsule hero is in the capsule and has no coin price", every)
	g.bank = 999
	g.open_shop()
	g.select(4, true)
	expect("a capsule hero in the shop opens the capsule and costs nothing", g.mode == "capsule" and g.bank == 999 and not g.owned.has(4))
	g.close_capsule()
	expect("closing goes back to the shop", g.mode == "shop")
	# Odds.
	var total := 0.0
	var sure := 0.0
	var legend := 0.0
	var grades := 0.0
	for i in Cap.POOL.size():
		total += Cap.percent(i)
		sure += Cap.percent(i, true)
		legend += Cap.percent(i, false, true)
	for k in Cap.GRADES.size():
		grades += Cap.grade_percent(k)
	expect("the odds add to 100%, on a plain draw, the 에픽 pity draw and the 전설 pity draw", Cap.weight_sum(false) == 1000 and is_equal_approx(total, 100) and is_equal_approx(sure, 100) and is_equal_approx(legend, 100) and is_equal_approx(grades, 100))
	var shown := {}
	for i in Cap.POOL.size():
		shown[g.CAST[Cap.POOL[i][1]][1]] = Cap.percent(i)
	expect("the shown odds: 레어 11% each, 에픽 3.7%, 전설 1.5%", shown.duck == 11 and shown.penguin == 11 and shown.turtle == 11 and is_equal_approx(shown.plane, 3.7) and is_equal_approx(shown.octopus, 3.7)
		and is_equal_approx(shown.robot, 1.5) and is_equal_approx(shown.matryoshka, 1.5) and Cap.grade_percent(0) == 77 and is_equal_approx(Cap.grade_percent(1), 18.5) and is_equal_approx(Cap.grade_percent(2), 4.5))
	expect("on the 에픽 pity draw each 에픽 is 37 in 230 and each 전설 15 in 230; on the 전설 pity draw each 전설 is a third",
		is_equal_approx(Cap.percent(7, true), 3700.0 / 230) and is_equal_approx(Cap.percent(12, true), 1500.0 / 230) and Cap.percent(0, true) == 0 and is_equal_approx(Cap.percent(12, false, true), 100.0 / 3) and Cap.percent(7, false, true) == 0)
	expect("every draw is a hero, every hero once, shards by grade", Cap.POOL.all(func(o: Array) -> bool: return o[0] == "hero") and Cap.POOL.size() == g.CAST.size()
		and range(g.CAST.size()).all(func(h: int) -> bool: return Cap.POOL.filter(func(o: Array) -> bool: return o[1] == h).size() == 1) and Cap.SHARDS == [10, 30, 70])
	expect("7 레어, 5 에픽, 3 전설", Cap.grade_count(0) == 7 and Cap.grade_count(1) == 5 and Cap.grade_count(2) == 3)
	expect("three tiers, blue, purple and gold", Cap.GRADES == ["레어", "에픽", "전설"] and Cap.SHEET == ["blue", "purple", "gold"] and Cap.GRADE_INK.size() == 3 and Cap.DUPE_COINS.size() == 3)
	var per_hero := []
	for i in Cap.POOL.size():
		per_hero.append(Cap.percent(i) / 100 * Cap.SHARDS[Cap.POOL[i][3]])
	expect("each hero gets about the same shards a draw, 1 to 1.2", per_hero.min() >= 1.0 and per_hero.max() <= 1.2)
	var Rv := preload("res://art/ui/capsule/reveal/list.gd")
	var art_ok: bool = Rv.SHEETS.has("machine") and Rv.SHEETS.has("machine_ten_a") and Rv.SHEETS.has("machine_ten_b")
	for k in 3:
		for name in ["cap_" + Cap.SHEET[k], "cap_%s_s" % Cap.SHEET[k], "pop_%d" % (k + 1)]:
			art_ok = art_ok and Rv.SHEETS.has(name) and ResourceLoader.exists("res://art/ui/capsule/reveal/%s.webp" % name)
	for o in Cap.POOL:
		if o[0] == "hero" and o[1] < 8:
			var id: String = g.CAST[o[1]][1]
			art_ok = art_ok and Rv.ANCHORS.has(id) and Rv.SHEETS.get("hero_" + id, {}).get("frames", 0) == 32 and Rv.SHEETS.has("hero_%s_s" % id)
	expect("every tier and the first eight heroes have their reveal art", art_ok)
	expect("the new heroes stand in their menu pose until they have one", range(8, g.CAST.size()).all(func(h: int) -> bool: return g.STAND_INS.has(g.CAST[h][1]) or Rv.SHEETS.has("hero_" + g.CAST[h][1])))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var heroes := 0
	var gold := 0
	for n in 20000:
		var i: int = Cap.roll(rng, 0)
		if Cap.POOL[i][3] == 0:
			heroes += 1
		if Cap.POOL[i][3] == 2:
			gold += 1
	expect("20000 draws land near the odds", absf(heroes / 200.0 - 77) < 1.2 and absf(gold / 200.0 - 4.5) < .6)
	var pity_ok := true
	for n in 2000:
		pity_ok = pity_ok and Cap.POOL[Cap.roll(rng, Cap.PITY - 1)][3] >= 1
	expect("the tenth draw with nothing 에픽 is always 에픽 or better", pity_ok)
	pity_ok = true
	for n in 2000:
		pity_ok = pity_ok and Cap.POOL[Cap.roll(rng, 0, Cap.PITY_LEGEND - 1)][3] == 2
	expect("the fiftieth draw with no 전설 is always 전설", pity_ok)
	# Drawing.
	g.dia = 29
	var none: Array = g.draw_capsules(1)
	expect("too few diamonds draws nothing", none.is_empty() and g.dia == 29 and g.cap_show.is_empty() and g.toast.contains("1"))
	g.dia = Cap.COST_TEN + 5
	g.bank = 0
	g.capsule_rng.seed = 3
	var rolls0: int = g.rolls
	var got: Array = g.draw_capsules(10)
	var coins := 0
	var expect_same := true
	var fresh_heroes := 0
	var tail := 0
	for r in got:
		coins += r.coins
		if r.new:
			fresh_heroes += 1
		tail = 0 if r.grade >= 1 else tail + 1
	var bits := 0
	for r in got:
		bits += r.shards
		if r.shards:
			expect_same = expect_same and not r.new and r.coins == 0 and r.shards == Cap.SHARDS[r.grade]
	expect("ten draws cost their price and pay out at once", got.size() == 10 and g.dia == 5 and g.draws == 10 and g.bank == coins and coins == 0 and g.owned.size() == 1 + fresh_heroes)
	expect("a repeat gives its hero's shards, the first draw the hero", expect_same and bits > 0 and g.hero_shards.reduce(func(a: int, b: int) -> int: return a + b) == bits and fresh_heroes + got.filter(func(r: Dictionary) -> bool: return r.shards > 0).size() == 10)
	expect("the pity counter counts draws since the last 에픽", g.pity == tail)
	expect("a draw never touches the fight's random source", g.rolls == rolls0)
	expect("the show starts with the best prize", g.cap_show.size() and g.cap_show.list[g.cap_show.lead].grade == got.map(func(r: Dictionary) -> int: return r.grade).max())
	g.cap_skip()
	expect("a tap jumps to the prize", g.ui_time - g.cap_show.t0 >= g._cap_reveal(g.cap_show))
	expect("ten draws reveal once every capsule is open", g.cap_show.ten and is_equal_approx(g._cap_reveal(g.cap_show), Cap.ten_reveal(got.map(func(r: Dictionary) -> int: return r.grade))))
	g.cap_done()
	expect("and then the machine again", g.cap_show.is_empty())
	expect("one draw follows the art's frames", is_equal_approx(Cap.one_reveal(), (25 + 56) / 24.0) and Cap.hero_frame(40) == 0 and Cap.hero_frame(44) == 0 and Cap.hero_frame(56) == 10 and Cap.hero_frame(200) == 31)
	var starts: Array = Cap.ten_starts([0, 0, 2, 0, 1, 0, 0, 0, 0, 0])
	expect("ten open two frames apart, the 전설 last and a beat later", starts[0] == 54 and starts[1] == 56 and starts[3] == 58 and starts[9] == 70 and starts[2] == 83)
	expect("a 전설 rests at its frame 37", Cap.ten_frame(83 + 23, 83, true) == 37 and Cap.ten_frame(83 + 30, 83, true) == 37 and Cap.ten_frame(83 + 31, 83, true) == 38 and Cap.ten_frame(54 + 30, 54, false) == 44)
	drop(g)
	g = fresh()
	expect("a draw is saved before its show ends", g.dia == 5 and g.draws == 10 and g.owned.size() == 1 + fresh_heroes)
	# Pity and duplicates.
	g.owned = range(g.CAST.size())
	g.pity = Cap.PITY - 1
	g.hero_shards = g.per_hero(0)
	g.dia = Cap.COST_ONE
	g.bank = 0
	var one: Array = g.draw_capsules(1)
	expect("pity gives 에픽 or better on the tenth draw", one.size() == 1 and one[0].grade >= 1 and one[0].hero >= 0 and g.pity == 0)
	expect("a hero already owned gives its shards", not one[0].new and one[0].coins == 0 and one[0].shards == Cap.SHARDS[one[0].grade] and g.hero_shards[one[0].hero] == one[0].shards and g.bank == 0 and g.owned.size() == g.CAST.size())
	g.cap_show = {}
	g.hero_lv = g.per_hero(20)
	g.hero_shards = g.per_hero(0)
	g.dia = Cap.COST_ONE
	one = g.draw_capsules(1)
	expect("a hero at the top level gives coins for its shards", one[0].shards == 0 and one[0].coins == Cap.SHARDS[one[0].grade] * g.SHARD_COIN and g.bank == one[0].coins and g.hero_shards.max() == 0)
	g.cap_show = {}
	drop(g)
	# Free diamonds: attendance once a day, the first clear of each boss wave once.
	clear()
	g = fresh()
	var day: int = g.day_now.call()
	expect("attendance pays once a day", g.stamp() and g.dia == g.STAMP_GIFTS[0][0] and not g.stamp() and g.dia == g.STAMP_GIFTS[0][0])
	g.day_now = func() -> int: return day + 1
	expect("and again the next day", g.stamp() and g.bank == g.STAMP_GIFTS[1][1])
	drop(g)
	g = _at(5)
	var d0: int = g.dia
	g.boss_cleared()
	g.boss_cleared()
	expect("a boss wave's first clear pays diamonds once", g.dia == d0 + g.BOSS_DIA and g.boss_paid == 5 and g.run_dia == g.BOSS_DIA)
	g.room = 7
	g.boss_cleared()
	g.room = 10
	g.boss_cleared()
	g.room = 5
	g.boss_cleared()
	expect("only boss waves, only further ones", g.dia == d0 + 2 * g.BOSS_DIA and g.boss_paid == 10)
	g.run_kit = {"daily": g.daily_today()}
	g.room = 15
	g.boss_cleared()
	expect("daily runs pay no boss diamonds", g.dia == d0 + 2 * g.BOSS_DIA)
	g.run_kit = {}
	var list: Array = g.missions_today()
	g.mission_paid = [true, true, false]
	var m: Array = g.MISSIONS[list[2]]
	g.mission(m[0], m[2], true)
	expect("finishing all three missions pays diamonds too", not g.mission_paid.has(false) and g.dia == d0 + 2 * g.BOSS_DIA + g.MISSION_DIA)
	g.start({})
	expect("a new run counts its own diamonds", g.run_dia == 0)
	drop(g)
	clear()


## The story before the first run: a new install sees it once from the title, an old save never does by itself,
## a tap goes on, 건너뛰기 and back skip, and the settings play it again over the screen it came from.
func _intro() -> void:
	clear()
	var g := fresh()
	g.intro_seen = false
	g.mode = "title"
	g.enter_lobby()
	expect("intro: a new install sees the story before the lobby", g.mode == "intro" and g.intro_show != null)
	g.frame(.016)
	expect("intro: the story draws 건너뛰기 and the tap anywhere", g.buttons.size() >= 2)
	g.intro_show.next()
	expect("intro: a tap shows the next panel", g.intro_show.page == 0 and g.intro_show.shown.size() == 2 and g.mode == "intro")
	for i in 3:
		g.intro_show.next()
	expect("intro: a tap on a full page turns it", g.intro_show.page == 1 and g.intro_show.shown.size() == 1)
	g._go_back()
	expect("intro: back skips to the lobby and marks it seen", g.mode != "intro" and g.mode != "title" and g.intro_seen and g.intro_show == null)
	expect("intro: seen is saved", g.read_json(SAVE).get("intro") == true)
	drop(g)
	g = fresh()
	g.intro_seen = false
	g.mode = "title"
	g.enter_lobby()
	for i in 10:
		g.intro_show.next()
	expect("intro: tapping through every panel also ends in the lobby", g.mode != "intro" and g.intro_seen)
	drop(g)
	put(SAVE, "{\"bank\":40,\"plays\":3}")
	g = fresh()
	g.intro_seen = false
	g.load_save()
	expect("intro: an old save without the key never plays it by itself", g.intro_seen)
	g.mode = "title"
	g.enter_lobby()
	expect("intro: so the title goes straight on", g.mode != "intro")
	g.go_home()
	g.play_intro(func() -> void: pass)
	expect("intro: the settings play it again", g.mode == "intro")
	var t0: float = g.ui_time
	for i in 2400:
		g.frame(.016)
		if g.mode != "intro":
			break
	expect("intro: it ends by itself in 30 to 40 s, back on the screen it came from", g.mode == "home" and g.ui_time - t0 > 30 and g.ui_time - t0 < 40)
	drop(g)
	clear()


## Title, lobby, profile and the departure items: every screen opens and comes back.
func _flow() -> void:
	clear()
	var g := fresh()
	expect("tests open on the lobby, not the title", g.mode == "home" and not g.show_title)
	expect("a first visit has no login yet", g.account == "" and g.plays == 0)
	g.mode = "title"
	g._title_soon("google")
	expect("Google sign-in is only a coming-soon panel", g.title_panel == "google" and g.account == "" and g.mode == "title")
	g.title_back()
	expect("back closes the panel", g.title_panel == "" and g.mode == "title")
	g._title_soon("apple")
	g._title_soon("")
	g.enter_lobby()
	expect("a tap on the title goes to the lobby as a guest; a new player's stamp board waits for the first run", g.mode == "home" and g.account == "guest" and g.tutor == 0)
	g.tutor = 2
	g.mode = "title"
	g.enter_lobby()
	expect("after the first run the stamp board is on top on a new day", g.mode == "stamps")
	drop(g)
	g = fresh()
	var saved: Variant = g.read_json(SAVE)
	expect("the guest login is saved", g.account == "guest" and saved is Dictionary and saved.login == "guest")
	drop(g)
	put(SAVE, "{\"bank\":50,\"owned\":[0,1],\"hero\":1,\"best\":7,\"high\":1200}")
	g = fresh()
	expect("a save from before the title counts as a returning guest", g.account == "guest" and g.bank == 50 and g.hero == 1)
	# A Google sign-in on the web marks the save, and survives a restart.
	g.online.ready = true
	g.online.signed_in = true
	g.online.user_name = "감자"
	g.save()
	saved = g.read_json(SAVE)
	expect("a Google sign-in is saved", g.account == "google" and saved is Dictionary and saved.login == "google")
	drop(g)
	g = fresh()
	expect("the Google login survives a restart", g.account == "google")
	g.online.ready = true
	g.save()
	saved = g.read_json(SAVE)
	expect("signing out turns it back to a guest", g.account == "guest" and saved.login == "guest")
	g.open_profile()
	expect("the profile opens", g.mode == "profile")
	g._go_back()
	expect("and back goes to the lobby", g.mode == "home")
	g.open_shop()
	g.open_capsule()
	g.close_capsule()
	expect("the shop's capsule tab comes back to the shop", g.mode == "shop")
	g.close_shop()
	g.go_ready()
	g.bank = 100
	g._gear_toggle("heart", "하트 +1")
	expect("a heart can be bought for one run", g.gear_picks.has("heart") and g._gear_total() == g.GEAR_PRICE.heart)
	var plays0: int = g.plays
	g.begin_run()
	expect("it adds a heart to this run only", g.mode == "play" and g.cap == 4 and g.hp == 4 and g.bank == 100 - g.GEAR_PRICE.heart)
	expect("a run counts as a play", g.plays == plays0 + 1)
	g.give_up()
	g.go_home()
	g.go_ready()
	g.begin_run()
	expect("the next run is back to three hearts", g.cap == 3)
	drop(g)
	g = fresh()
	expect("plays survive a restart", g.plays == plays0 + 2)
	drop(g)
	clear()


## How far o sits inside the fence and outside every pillar, less pad. Negative means it is past one.
func _gap(g: Node2D, o: Core.Pt, pad: float) -> float:
	var m := INF
	for w in g.edges:
		m = minf(m, g.inset(o, w) - pad)
	for r in g.rocks:
		m = minf(m, g.rock_gap(o, r) - pad)
	return m


## The first thing on the floor that is past the fence or in a pillar, or empty.
func _stray(g: Node2D) -> String:
	for e: Core.Foe in g.foes:
		if e.h > 0 and _gap(g, e, e.r) < -.01:
			return "enemy %d at %.1f, %.1f" % [e.type, e.x, e.y]
	for o: Core.Gem in g.gems:
		if _gap(g, o, g.GEM_PAD) < -.01:
			return "XP shard at %.1f, %.1f" % [o.x, o.y]
	for o: Core.Item in g.items:
		if _gap(g, o, g.ITEM_PAD) < -.01:
			return "item at %.1f, %.1f" % [o.x, o.y]
	for o: Core.Portal in g.portals:
		if _gap(g, o, g.body_r(o.type, o.mini)) < -.01:
			return "spawn point at %.1f, %.1f" % [o.x, o.y]
	for o: Core.Trap in g.traps:
		if _gap(g, o, 0) < -.01:
			return "bomb mark at %.1f, %.1f" % [o.x, o.y]
	for o: Core.Corpse in g.corpses:
		if _gap(g, o.e, o.e.r) < -.01:
			return "thrown body at %.1f, %.1f" % [o.e.x, o.e.y]
	return ""


## The first wave that is played on floor f.
func _floor_wave(g: Node2D, f: int) -> int:
	return 2 * g.TOUR.find(f) + 1


## Nothing that moves leaves the fence or stands in a pillar or the pond, on every floor and while one bends into the next.
func _fence() -> void:
	clear()
	var g := _at(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	g.levels[11] = 1
	var kinds := [1, 2, 3, 4, 5, 7]
	for f in 6:
		g.room = _floor_wave(g, f)
		g.rebuild()
		var where := ""
		var tried := 0
		# The shared clamp, from anywhere, with any pad up to the king's.
		for i in 400:
			var o := Core.Pt.new(rng.randf_range(-60, 480), rng.randf_range(60, 740))
			var pad := rng.randf_range(0, 53)
			g.keep(o, pad)
			if _gap(g, o, pad) < -.01 and where.is_empty():
				where = "clamp %.1f, %.1f pad %.1f" % [o.x, o.y, pad]
		# Bosses and big ones beaten anywhere, walls and corners too: shards, hearts and magnets land inside.
		for i in 60:
			var big := i % 3 == 0
			var e := _foe(g, rng.randf_range(0, 420), rng.randf_range(100, 700), 3, 4 if i % 2 else kinds[i % kinds.size()])
			e.mini = big and e.type != 4
			g.drop(e)
			if where.is_empty():
				where = _stray(g)
			g.foes.clear()
		tried += g.gems.size() + g.items.size()
		g.gems.clear()
		g.items.clear()
		# Knocked back hard along a random line.
		for i in 60:
			var e := _foe(g, rng.randf_range(20, 400), rng.randf_range(110, 690), 999, kinds[i % 3])
			var a := rng.randf_range(0, TAU)
			g.dash = Core.Dash.new()
			g.bash(e, _seg(e.x - cos(a) * 60, e.y - sin(a) * 60, e.x, e.y, "enemy", e))
			g.dash = null
			if where.is_empty():
				where = _stray(g)
			g.foes.clear()
		# Walking at a hero who stands past the fence, then charging at the wall.
		for i in 12:
			var e := _foe(g, rng.randf_range(20, 400), rng.randf_range(110, 690), 999, kinds[i % kinds.size()])
			e.mini = i % 4 == 0
			e.r = g.body_r(e.type, e.mini)
			var a := rng.randf_range(0, TAU)
			g.p = Core.Pt.new(210 + cos(a) * 420, 400 + sin(a) * 420)
			for j in 240:
				e.t = 5
				g._patrol(e, .016)
			if where.is_empty():
				where = _stray(g)
			if e.type != 5:
				g.foes.clear()
				continue
			e.angle = a
			e.aim = Core.Aim.new(g.p.x, g.p.y)
			g._aim_rush(e)
			e.rush = e.aim
			e.aim = null
			e.dazed = 0
			for j in 90:
				if e.rush:
					g._special_step(e, .016, false)
			if where.is_empty():
				where = _stray(g)
			g.foes.clear()
		g.p = Core.Pt.new(210, 600)
		# Beaten bodies thrown at the rail.
		for i in 8:
			var e := _foe(g, rng.randf_range(20, 400), rng.randf_range(110, 690), 1)
			var body := Core.Corpse.new()
			body.e = e.copy()
			var a := rng.randf_range(0, TAU)
			body.vx = cos(a) * 620
			body.vy = sin(a) * 620
			g.corpses.append(body)
			g.foes.clear()
		for j in 20:
			g.step_acts(.016)
			if where.is_empty():
				where = _stray(g)
		g.corpses.clear()
		expect("floor %d keeps everything inside its fence and out of its pillars (%d drops) %s" % [f, tried, where], where.is_empty() and tried > 100)
	# Every floor bends into the next with a field full of shards, items and spawn points.
	for i in g.TOUR.size():
		var from: int = g.TOUR[i]
		var to: int = g.TOUR[(i + 1) % g.TOUR.size()]
		g.room = _floor_wave(g, from)
		g.rebuild()
		g.gems.clear()
		g.items.clear()
		g.portals.clear()
		for j in 80:
			var q := Core.Gem.new(rng.randf_range(0, 420), rng.randf_range(100, 700))
			g.gems.append(g.keep(q, g.GEM_PAD))
		for j in 8:
			var o := Core.Item.new(rng.randf_range(0, 420), rng.randf_range(100, 700))
			g.items.append(g.keep(o, g.ITEM_PAD))
		for j in 4:
			var q: Core.Pt = g.keep(Core.Pt.new(rng.randf_range(0, 420), rng.randf_range(100, 700)), 19)
			g._portal(1, q.x, q.y, 9)
		var before: Array = g.gems.map(func(o: Core.Gem) -> Vector2: return Vector2(o.x, o.y))
		var start: Array = g.gems.map(func(o: Core.Gem) -> Core.Pt: return Core.Pt.new(o.x, o.y))
		g.begin_morph(to)
		var where := ""
		var steps := 0
		while g.morph.size() and steps < 200:
			g.step_morph(.016)
			steps += 1
			if where.is_empty():
				where = _stray(g)
		# Shards the wall swept up slide along it to about the nearest spot inside: none is thrown across the field.
		var far := 0.0
		var moved := 0
		for j in g.gems.size():
			var end: Core.Pt = g.keep(start[j], g.GEM_PAD)
			far = maxf(far, Core.hypot(end.x - g.gems[j].x, end.y - g.gems[j].y))
			if before[j].distance_to(Vector2(g.gems[j].x, g.gems[j].y)) > 1:
				moved += 1
		expect("floor %d bends into %d with nothing left outside %s, %d shards swept, at most %.0f from the nearest spot" % [from, to, where, moved, far], where.is_empty() and steps < 200 and far < 40)
	drop(g)


## A game with one hero on wave 3, the hero at the bottom middle and no enemies yet.
func _hero_at(who: int) -> Node2D:
	var g := fresh()
	g.hero = who
	g.start({})
	g.first = false
	g.room = 3
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.p = Core.Pt.new(210, 600)
	return g


## The four later heroes each play their own way: stomp and shove, shockwave when hit, volley, block pile.
func _heroes() -> void:
	expect("every hero's shop line gives a real number", Core.CAST.all(func(c: Array) -> bool: return RegEx.create_from_string("[0-9]").search(c[3]) != null))
	var powers := {}
	for c in Core.CAST:
		powers[c[4]] = true
	expect("every hero has its own power", powers.size() == Core.CAST.size())
	# Dinosaur: the stomp hurts, throws the close foe back and puts off its attack. A foe out of reach is left alone.
	var g := _hero_at(4)
	var near := _foe(g, 270, 600, 3)
	var far := _foe(g, 210, 420, 3)
	var wait0 := near.t
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	expect("the dinosaur's stomp costs the close foe a heart and adds STOMP_WAIT to its attack wait", near.h == 2 and is_equal_approx(near.t, wait0 + g.STOMP_WAIT) and far.h == 3)
	expect("and throws it straight away from the landing", near.slide.x > 0 and absf(near.slide.y) < .01 and near.slide_t > 0)
	var x0 := near.x
	var slid := 0.0
	while near.slide_t > 0:
		var before := near.x
		g._step_foe(near, .016, false)
		slid += near.x - before
	expect("about %d px" % g.STOMP_PUSH, slid > g.STOMP_PUSH * .75 and slid < g.STOMP_PUSH * 1.1 and near.x > x0)
	g.dash = Core.Dash.new()
	var h0 := near.h
	g.p = Core.Pt.new(near.x - 30, near.y)
	g._land()
	expect("so no stomp then", near.h == h0)
	drop(g)
	g = _hero_at(4)
	var king := _foe(g, 260, 600, 40, 4)
	var kx := king.x
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	for i in 20:
		g._step_foe(king, .016, false)
	expect("a boss is not thrown by the stomp", absf(king.x - kx) < 30)
	drop(g)
	# Elephant: four hearts, and a lost heart sends a shockwave that hurts close foes and wipes close enemy shots.
	g = _hero_at(5)
	near = _foe(g, 270, 600, 4)
	far = _foe(g, 210, 300, 4)
	var shot: Core.Shot = g._shot(Core.Pt.new(210, 520), PI / 2, 100, far)
	var away: Core.Shot = g._shot(Core.Pt.new(60, 200), 0, 100, far)
	g.inv = 0
	g.hurt(false, "x", near)
	g._hero_step(.016)
	expect("the elephant's shockwave deals %d to a close foe and none to a far one" % g.TRUNK_HIT, g.hp == g.cap - 1 and near.h == 4 - g.TRUNK_HIT and far.h == 4)
	expect("and wipes the enemy shots in reach only", not g.shots.has(shot) and g.shots.has(away))
	expect("it goes off once per lost heart", g.trunk == null)
	drop(g)
	g = _hero_at(0)
	near = _foe(g, 270, 600, 4)
	g.inv = 0
	g.hurt(false, "x", near)
	g._hero_step(.016)
	expect("other heroes have no shockwave", near.h == 4 and g.trunk == null)
	drop(g)
	# Soldier: a dash that hit no one ends with a homing volley. No volley with nothing to aim at.
	g = _hero_at(6)
	g.dash = Core.Dash.new()
	g._land()
	expect("no volley without enemies", g.shots.is_empty())
	_foe(g, 210, 300, 4)
	_foe(g, 100, 300, 4)
	g.dash = Core.Dash.new()
	g._land()
	expect("the soldier fires %d homing shots as a missed dash stops" % g.VOLLEY, g.shots.size() == g.VOLLEY and g.shots.all(func(o) -> bool: return o.own and o.magic))
	g.shots.clear()
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	expect("a dash that struck someone fires none", g.shots.is_empty())
	drop(g)
	# Dump truck: a pile where it stops. Each block stops one enemy shot. Two piles at most, gone after a while.
	g = _hero_at(7)
	var shooter := _foe(g, 60, 160, 4)
	g.dash = Core.Dash.new()
	g._land()
	expect("the dump truck tips a pile of %d blocks where it stops" % g.PILE_BLOCKS, g.piles.size() == 1 and g.piles[0].n == g.PILE_BLOCKS and g.piles[0].x == 210 and g.piles[0].y == 600)
	g.p = Core.Pt.new(210, 300)
	var into: Core.Shot = g._shot(Core.Pt.new(210, 600 - g.PILE_R - 2), PI / 2, 200, shooter)
	g._step_shots(.016, false)
	expect("a block stops an enemy shot", not g.shots.has(into) and g.piles[0].n == g.PILE_BLOCKS - 1)
	var mine: Core.Shot = g._shot(Core.Pt.new(210, 600 - g.PILE_R - 4), PI / 2, 200)
	mine.own = true
	g._step_shots(.016, false)
	expect("the hero's own shots pass", g.shots.has(mine) and g.piles[0].n == g.PILE_BLOCKS - 1)
	for i in 3:
		g.p = Core.Pt.new(100 + i * 60, 400)
		g.dash = Core.Dash.new()
		g._land()
	expect("no more than %d piles at once" % g.PILE_MAX, g.piles.size() == g.PILE_MAX and g.piles[-1].x == 220)
	for i in int(g.PILE_STAY / .1) + 2:
		g._hero_step(.1)
	expect("piles go after %d seconds" % g.PILE_STAY, g.piles.is_empty())
	g.dash = Core.Dash.new()
	g._land()
	g.rest_now()
	expect("and the rest between waves clears them", g.piles.is_empty())
	drop(g)
	g = _hero_at(2)
	g.dash = Core.Dash.new()
	g._land()
	expect("other heroes leave no pile", g.piles.is_empty())
	drop(g)


## Hero levels: shards from runs and the capsule, the level-up price, gifts, the skill boosts at 5 and 10,
## old mastery saves, the save and the cloud merge.
func _mastery() -> void:
	clear()
	put(SAVE, "{\"bank\":100,\"owned\":[0,4,5],\"hero\":4,\"heroes\":[3,0,0,0,5]}")
	var g := fresh()
	expect("an old save starts every hero at level 1 with no shards and no boost", g.hero_lv == g.per_hero(1) and g.hero_shards == g.per_hero(0) and g.hero_lv.size() == 15 and g.mastery_level() == 1 and g.skill_boost() == 0)
	expect("so every skill keeps its plain numbers", g.stomp_r() == g.STOMP_R and g.trunk_r() == g.TRUNK_R and g.trunk_hit() == g.TRUNK_HIT and g.volley() == g.VOLLEY
		and g.pile_blocks() == g.PILE_BLOCKS and g.pile_stay() == g.PILE_STAY and g.bear_every() == g.BEAR_EVERY and g.zap_reach() == 170.0 and g.zap_count() == g.ZAP_COUNT
		and g.refill_hit(4) and not g.refill_hit(8) and not g.refill_hit(3) and g.bank_bonus() == 0)
	var lv := [0, 59, 60, 149, 150, 449, 450, 2249, 2250, 99999].map(func(n: int) -> int: return Core.mastery_level_of(n))
	expect("old mastery XP still reads as levels 1 to 10", lv == [1, 1, 2, 2, 3, 4, 5, 9, 10, 10])
	var steps: Array = Core.LEVEL_SHARDS.slice(1)
	expect("levels 1 to 20, each costing more shards than the last", Core.LEVEL_MAX == 20 and steps.size() == 19 and range(1, steps.size()).all(func(i: int) -> bool: return steps[i] > steps[i - 1]))
	var total := 0
	for n: int in steps:
		total += n
	expect("1194 shards from level 1 to 20", total == 1194 and Core.LEVEL_SHARDS.slice(1, 10).reduce(func(a: int, b: int) -> int: return a + b) == 194)
	expect("diamonds at 4, 8, 12, 16 and 20, the boost at 5 and 10, no coin gifts", range(2, 21).filter(func(l: int) -> bool: return Core.MASTERY_DIA[l] > 0) == [4, 8, 12, 16, 20]
		and Core.MASTERY_COINS.all(func(c: int) -> bool: return c == 0) and Core.MASTERY_UP == [5, 10] and Core.MASTERY_SKILL.size() == Core.CAST.size())
	# A run gives shards from the old XP formula: 10 a wave reached, 1 per 10 kills, 5 a star goal, 12 XP a shard.
	g.hero_shards[4] = 3
	g.begin_run()
	g.first = false
	g.room = 7
	g.kills = 64
	g.run_stars = [[1, 0, true]]
	expect("a run earns shards from waves, kills and stars", g.mastery_gain() == 81 and g.run_shards() == 7)
	var bank0: int = g.bank
	var dia0: int = g.dia
	g.give_up()
	expect("the run end gives the hero its shards and no level by itself", g.hero_shards[4] == 10 and g.hero_lv[4] == 1 and g.bank == bank0 and g.dia == dia0
		and g.run_mastery.xp == 7 and g.run_mastery.from == 3 and g.run_mastery.to == 10)
	g.mastery_award()
	g.give_up()
	expect("a second end of the same run gives nothing more", g.hero_shards[4] == 10)
	g.ui_time += 3
	g.frame(.016)
	expect("the result draws the row and the shards-are-in line", g.mode == "lost" and g.run_mastery.has("up_at"))
	g.begin_run()
	expect("a new run clears the last one's row", g.run_mastery.is_empty())
	g.first = false
	g.room = 1
	g.kills = 0
	g.give_up()
	expect("any XP gives at least one shard", g.hero_shards[4] == 11)
	g.begin_run()
	g.first = true
	expect("a run that never dashed earns nothing", g.run_shards() == 0)
	g.first = false
	g.revived = false
	g.bank = 9999
	g.room = 2
	g.demise = {"why": "x", "t": 0.0}
	g.end_death()
	expect("a death that can still revive gives no shards yet", g.mode == "revive" and g.run_mastery.is_empty() and g.hero_shards[4] == 11)
	g.give_up()
	expect("giving up then does", g.hero_shards[4] == 13)
	g.begin_run()
	g.first = false
	g.run_kit = {"daily": {"start": 11}}
	g.room = 13
	g.kills = 25
	expect("a daily run counts the waves it played", g.mastery_gain() == 32 and g.run_shards() == 3)
	g.run_kit = {}
	# Levelling up in the shop: shards and coins, one level a tap.
	g.bank = 14
	expect("the price is the level's shards and 3 coins a shard", g.level_cost(4) == [5, 15] and not g.can_level(4) and not g.level_up(4) and g.hero_shards[4] == 13 and g.bank == 14)
	g.bank = 1000
	expect("an unowned hero cannot level", not g.can_level(3) and not g.level_up(3))
	expect("one level costs its price", g.level_up(4) and g.hero_lv[4] == 2 and g.hero_shards[4] == 8 and g.bank == 985 and g.level_pop.to == 2)
	expect("and coins in that hero's runs grow 1% a level", g.mastery_held(4) == "코인 +1%")
	g.hero_shards[4] = 200
	dia0 = g.dia
	var ok := true
	for n in 3:
		ok = ok and g.level_up(4)
	expect("level 4 pays its diamonds, level 5 the boost", ok and g.hero_lv[4] == 5 and g.dia == dia0 + 5 and g.skill_boost(4) == 1 and g.hero_shards[4] == 200 - 8 - 12 - 16)
	g.hero_shards[4] = 0
	expect("too few shards levels nothing", not g.level_up(4) and g.hero_lv[4] == 5)
	# The top level: shards turn into coins.
	g.hero_lv[5] = 19
	g.hero_shards[5] = 170
	bank0 = g.bank
	expect("the last level turns the shards left into coins", g.level_up(5) and g.hero_lv[5] == 20 and g.hero_shards[5] == 0 and g.bank == bank0 - 480 + 10 * g.SHARD_COIN and not g.can_level(5) and g.level_cost(5) == [0, 0])
	g.hero = 5
	g.begin_run()
	g.first = false
	g.room = 5
	bank0 = g.bank
	g.give_up()
	expect("a top-level hero's run shards come as coins", g.hero_shards[5] == 0 and g.run_mastery.coins == 4 * g.SHARD_COIN and g.bank >= bank0 + 4 * g.SHARD_COIN)
	g.save()
	drop(g)
	g = fresh()
	var saved: Variant = g.read_json(SAVE)
	expect("levels and shards survive a restart, keyed by hero id", g.hero_lv[4] == 5 and g.hero_lv[5] == 20 and g.hero_shards[4] == 0 and saved.hero_lv.dino == 5 and saved.hero_lv.elephant == 20 and saved.shards.duck == 0)
	expect("mastery is written as the level's XP for older builds", saved.mastery.dino == 450 and saved.mastery.elephant == 2250 and saved.mastery.duck == 0)
	drop(g)
	# A save from before shards keeps each level; XP past it becomes shards.
	put(SAVE, "{\"owned\":[0,4,5,7],\"mastery\":{\"duck\":100,\"dino\":500,\"elephant\":2250,\"truck\":59}}")
	g = fresh()
	expect("old mastery keeps its level and turns the XP past it into shards", g.hero_lv.slice(0, 8) == [2, 1, 1, 1, 5, 10, 1, 1] and g.hero_shards.slice(0, 8) == [3, 0, 0, 0, 4, 0, 0, 4])
	drop(g)
	put(SAVE, "{\"mastery\":{\"duck\":-5,\"bear\":\"x\",\"plane\":1.5,\"robot\":1e30,\"dino\":99999,\"truck\":70,\"zzz\":3}}")
	g = fresh()
	expect("broken mastery values read safely", g.mastery.slice(0, 8) == [0, 0, 0, 0, 2250, 0, 0, 70] and g.hero_lv.slice(0, 8) == [1, 1, 1, 1, 10, 1, 1, 2])
	drop(g)
	put(SAVE, "{\"hero_lv\":{\"duck\":-2,\"bear\":\"x\",\"dino\":99,\"truck\":3.5,\"plane\":4},\"shards\":{\"duck\":-1,\"plane\":7.5,\"truck\":12,\"dino\":40},\"mastery\":{\"robot\":450}}")
	g = fresh()
	expect("broken levels and shards read safely, never below old mastery", g.hero_lv.slice(0, 8) == [1, 1, 4, 5, 20, 1, 1, 1] and g.hero_shards.slice(0, 8) == [0, 0, 0, 0, 0, 0, 0, 12])
	drop(g)
	put(SAVE, "{\"bank\":5,\"mastery\":[1,2],\"hero_lv\":[3],\"shards\":7}")
	g = fresh()
	expect("fields that are not tables read as none", g.mastery == g.per_hero(0) and g.hero_lv == g.per_hero(1) and g.hero_shards == g.per_hero(0) and g.bank == 5)
	drop(g)
	# The cloud keeps the larger XP and level of each hero; shards follow the newer side.
	var online: Script = load("res://src/online.gd")
	var m: Dictionary = online.merge({"mastery": {"dino": 300, "duck": 50}}, {"mastery": {"dino": 100, "truck": 70, "duck": "x"}}, true, false)
	expect("the cloud merge takes each hero's larger XP", m.mastery.dino == 300 and m.mastery.duck == 50 and m.mastery.truck == 70)
	m = online.merge({"mastery": {"dino": 300}}, {"bank": 5}, false, false)
	var n: Dictionary = online.merge({"bank": 5}, {"mastery": {"dino": 300}}, false, false)
	expect("and keeps one side's mastery when the other has none", m.mastery.dino == 300 and n.mastery.dino == 300)
	m = online.merge({"hero_lv": {"dino": 6, "duck": 2}, "shards": {"dino": 9}}, {"hero_lv": {"dino": 4, "truck": 3}, "shards": {"dino": 30, "truck": 5}}, true, false)
	expect("levels take the higher, shards the newer side", m.hero_lv.dino == 6 and m.hero_lv.duck == 2 and m.hero_lv.truck == 3 and m.shards.dino == 30 and not m.shards.has("duck"))
	m = online.merge({"shards": {"dino": 40}}, {"shards": {"dino": 30, "truck": 5}}, true, true)
	expect("the first link keeps the larger shards", m.shards.dino == 40 and m.shards.truck == 5)
	# The boosts: each hero's own skill grows at 5 and again at 10.
	g = _hero_at(4)
	var near := _foe(g, 210, 600, 3)
	near.x = 210 + g.STOMP_R + near.r + 4
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	expect("a foe just past the plain stomp is left alone", near.h == 3)
	g.hero_lv[4] = 5
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g._land()
	expect("the dinosaur's stomp reaches 15% further at level 5", near.h == 2 and is_equal_approx(g.stomp_r(), g.STOMP_R * 1.15))
	g.hero_lv[4] = 10
	expect("and 30% at 10", is_equal_approx(g.stomp_r(), g.STOMP_R * 1.3))
	g.hero_lv[5] = 10
	g.hero_lv[4] = 1
	expect("another hero's mastery does not count", g.stomp_r() == g.STOMP_R)
	drop(g)
	g = _hero_at(5)
	g.hero_lv[5] = 5
	expect("the elephant's shockwave reaches 15% further at 5", is_equal_approx(g.trunk_r(), g.TRUNK_R * 1.15) and g.trunk_hit() == g.TRUNK_HIT)
	g.hero_lv[5] = 10
	near = _foe(g, 270, 600, 4)
	g.inv = 0
	g.hurt(false, "x", near)
	g._hero_step(.016)
	expect("and hits for one more at 10", near.h == 4 - g.TRUNK_HIT - 1)
	drop(g)
	g = _hero_at(6)
	_foe(g, 210, 300, 9)
	g.hero_lv[6] = 5
	g.dash = Core.Dash.new()
	g._land()
	expect("the soldier fires 2 at level 5", g.shots.size() == 2)
	g.shots.clear()
	g.hero_lv[6] = 10
	g.dash = Core.Dash.new()
	g._land()
	expect("and 3 at 10", g.shots.size() == 3)
	drop(g)
	g = _hero_at(7)
	g.hero_lv[7] = 5
	g.dash = Core.Dash.new()
	g._land()
	expect("the dump truck's pile has 4 blocks at 5", g.piles[-1].n == 4 and g.piles[-1].t == g.PILE_STAY)
	g.hero_lv[7] = 10
	g.dash = Core.Dash.new()
	g._land()
	expect("and stays 8 seconds at 10", g.piles[-1].n == 4 and g.piles[-1].t == 8.0)
	drop(g)
	g = _hero_at(3)
	var hit := _foe(g, 100, 300, 3)
	var far := _foe(g, 280, 300, 3)
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g.hero_hit(hit)
	expect("the golem's lightning misses a foe 180 away", far.h == 3)
	g.hero_lv[3] = 5
	g.hero_hit(hit)
	expect("but reaches it at level 5", far.h == 2)
	g.hero_lv[3] = 10
	expect("and jumps to 4 at 10", g.zap_count() == 4)
	drop(g)
	g = _hero_at(1)
	g.hero_lv[1] = 5
	var bear5: int = g.bear_every()
	g.hero_lv[1] = 10
	expect("the bear's heart comes every 27 kills at 5, 24 at 10", bear5 == 27 and g.bear_every() == 24)
	drop(g)
	g = _hero_at(2)
	g.hero_lv[2] = 5
	var plane5: Array = range(1, 10).filter(func(i: int) -> bool: return g.refill_hit(i))
	g.hero_lv[2] = 10
	var plane10: Array = range(1, 10).filter(func(i: int) -> bool: return g.refill_hit(i))
	expect("the plane's dash comes back on hit 3 at 5, 3 and 6 at 10", plane5 == [3] and plane10 == [3, 6])
	g.charges = 0
	g.dash = Core.Dash.new()
	g.dash.contacts = 3
	g.hero_hit(_foe(g, 300, 300, 3))
	expect("and really refills", g.charges == 1)
	drop(g)
	g = _hero_at(0)
	var e := _foe(g, 210, 300, 9)
	e.angle = PI / 2
	var s := _seg(210, 400, 210, 300)
	s.banks = 1
	var plain: int = g.direct_damage(e, s)
	g.hero_lv[0] = 5
	var five: int = g.direct_damage(e, s)
	g.hero_lv[0] = 10
	var ten: int = g.direct_damage(e, s)
	s.banks = 0
	expect("the duck's hit after a wall gains 1 at 5 and 2 at 10, none without a wall", five == plain + 1 and ten == plain + 2 and g.direct_damage(e, s) == plain - 1)
	drop(g)
	# The screens draw.
	g = fresh()
	g.hero_lv[0] = 7
	g.hero_shards[0] = 31
	g.bank = 500
	g.go_home()
	g.frame(.016)
	g.open_shop()
	g.frame(.016)
	expect("home and shop draw with levels", g.mode == "shop" and g.mastery_next(0) == "다음 Lv 8   다이아 +10" and g.mastery_held(0) == g.MASTERY_SKILL[0][0] + "   코인 +6%")
	var lv_button: Array = g.buttons.filter(func(b): return b.kind == "buy")
	expect("the panel has a level-up button", lv_button.size() == 1)
	var info: Array = g.buttons.filter(func(b): return b.go == Callable(g, "open_hero_info").bind(0))
	expect("the hero's details sit behind one button", info.size() == 1 and info[0].h >= 44)
	_tap(g, info[0].x + info[0].w / 2, info[0].y + info[0].h / 2)
	expect("it opens the detail card over the shop", g.hero_info == 0 and g.buttons.size() == 2)
	_tap(g, 210, 100)
	expect("a tap anywhere closes it", g.hero_info == -1 and g.buttons.filter(func(b): return b.kind == "buy").size() == 1)
	_tap(g, lv_button[0].x + 5, lv_button[0].y + 5)
	_tap(g, lv_button[0].x + 5, lv_button[0].y + 5)
	expect("a double tap levels once", g.hero_lv[0] == 8 and g.hero_shards[0] == 1 and g.bank == 410 and g.toast.contains("Lv 8"))
	g.ui_time += 1
	g.frame(.016)
	g.tap_level(0)
	expect("too few shards says how many are missing", g.hero_lv[0] == 8 and g.toast.contains("35"))
	g.hero_lv[0] = 20
	g.frame(.016)
	expect("a full hero says so", g.mastery_next(0) == "모든 보상을 받았어요")
	drop(g)
	clear()


## Rare cards, evolutions and the start boons.
func _builds() -> void:
	clear()
	var g := _at(12)
	var zero := func() -> float: return 0.0
	var one := func() -> float: return .999
	# Rare cards: two levels in one pick, never on the guided picks, never past the cap.
	g.rnd = zero
	g.rank = 1
	g.stock = 1
	g.mode = "play"
	g.choose()
	expect("the guided first picks are never rare", g.mode == "pick" and g.rares.is_empty())
	g.mode = "play"
	g.rank = 6
	g.stock = 1
	g.choose()
	var two: Array = g.choices.filter(func(k: int) -> bool: return g.LIMIT[k] - g.levels[k] >= 2)
	expect("a low roll makes every card with two levels left rare", two.size() > 0 and g.rares == two)
	var k: int = two[0]
	var l0: int = g.levels[k]
	g.take(k)
	expect("a rare card gives two levels", g.levels[k] == l0 + 2)
	g.levels[0] = g.LIMIT[0] - 1
	g.choices = [0]
	g.roll_rares()
	expect("a card one level from its cap is never rare", g.rares.is_empty())
	g.rnd = one
	g.choices = [1, 3, 9]
	g.roll_rares()
	expect("a high roll keeps cards normal", g.rares.is_empty())
	g.levels.fill(0)
	g.run_kit = {}
	# Room for both hearts above the floor of two.
	g.cap = 5
	g.hp = 5
	var cap0: int = g.cap
	g.choices = [18]
	g.rares = [18]
	g.mode = "pick"
	g.stock = 1
	g.take(18)
	expect("rare greed costs both its hearts", g.levels[18] == 2 and g.cap == cap0 - 2)
	g.cap = cap0
	g.hp = cap0
	g.levels[18] = 0
	var rare_line := true
	for j in g.LIMIT.size():
		if g.LIMIT[j] >= 2:
			var st: Array = g._rare_stats(j)
			g.levels[j] += 1
			var after: Array = g._aug_stats(j)
			g.levels[j] -= 1
			rare_line = rare_line and st.size() > 0 and g.levels[j] == 0 and st[0][2] == after[0][2] and st[0][2] != g._aug_stats(j)[0][2]
	expect("a rare card shows the values two levels on", rare_line)
	# Evolutions
	g.levels.fill(0)
	g.evolved = []
	expect("no evolution without its pair at the top", g.evolve_ready().is_empty())
	g.levels[1] = g.LIMIT[1]
	expect("a maxed augment alone does not evolve", g.evolve_ready().is_empty())
	g.levels[2] = 1
	expect("a maxed augment with its partner can evolve", g.evolve_ready() == [0])
	g.rnd = zero
	g.mode = "play"
	g.rank = 10
	g.stock = 1
	g.choose()
	expect("the evolution takes the top card", g.mode == "pick" and g.choices[0] == g.EVO and not g.rares.has(g.EVO))
	g.rerolls = 1
	g.reroll()
	expect("a reroll keeps the evolution", g.choices[0] == g.EVO and g.choices.size() == 3)
	var area0: float = g.area()
	var star0: int = g.star_damage()
	g.take(g.EVO)
	expect("taking it evolves once", g.evolved == [0] and g.evolve_ready().is_empty() and g.mode == "play")
	expect("supernova: a wider blast and more damage, as the card says", is_equal_approx(g.area(), area0 * g.NOVA_AREA) and g.star_damage() == star0 + g.NOVA_DAMAGE)
	g.evolved = []
	var shown: Array = g._evo_stats(0)
	g.evolved = [0]
	expect("the supernova card shows the real numbers", shown[0][2] == str(roundi(g.area())) and shown[1][2] == str(g.star_damage()))
	var evo_cards := true
	for i in g.EVOLVE.size():
		var e: Array = g.EVOLVE[i]
		evo_cards = evo_cards and g.PAIRS.any(func(p: Array) -> bool: return p.has(e[0]) and p.has(e[1])) and g.LIMIT[e[0]] > 0
		evo_cards = evo_cards and g.EVO_LINES[i] != "" and g._evo_stats(i).size() in [2, 3] and g._evo_stats(i).all(func(st: Array) -> bool: return st[2] != "")
	expect("six evolutions, each from a real pair, with a line and numbers", g.EVOLVE.size() == 6 and evo_cards)
	# Meteor shower doubles the stars, overdrive the combo engine.
	g.levels[3] = 5
	var cap_stars: int = g.star_cap()
	g.evolved = [1]
	expect("meteor shower doubles the stars a dash may send", g.star_cap() == 2 * cap_stars and g._evo_stats(1)[1][2] == "%d발" % g.star_cap())
	g.levels[20] = 2
	g.evolved = [5]
	var fast := [g.engine_step(), g.engine_stars()]
	g.evolved = []
	var slow := [g.engine_step(), g.engine_stars()]
	expect("overdrive: stars every three combo and one more", fast == [3, 4] and slow == [5, 3] and g._evo_stats(5)[1][2] == "4발")
	g.combo = {}
	g.levels.fill(0)
	# Fireworks that pop again
	for chain in [false, true]:
		g.foes.clear()
		g.levels[16] = 2
		g.evolved = [4] if chain else []
		var a := _foe(g, 100, 400, 1)
		var b := _foe(g, 170, 400, 1)
		var c := _foe(g, 235, 400, 1)
		a.h = 0
		g._dash_kill(a)
		expect("fireworks %s the next one in line" % ("chain to" if chain else "stop before"), b.h <= 0 and (c.h <= 0) == chain)
	# Lightning on every hit
	g.foes.clear()
	g.levels.fill(0)
	g.levels[15] = 1
	g.evolved = [3]
	var hit := _foe(g, 200, 400, 9)
	var near_one := _foe(g, 280, 400, 9)
	g._arc(hit)
	expect("the storm sends lightning from a hit that does not kill", hit.h == 9 and near_one.h < 9)
	g.foes.clear()
	g.evolved = []
	g.levels.fill(0)
	drop(g)
	# Start boons
	clear()
	put(SAVE, "{\"plays\":3}")
	g = fresh()
	g.go_ready()
	g.begin_run()
	var offered: Array = g.choices.duplicate()
	expect("a normal run opens on three different start boons", g.mode == "pick" and offered.size() == 3 and offered.all(func(b: int) -> bool: return g.BOONS.has(b)) and offered[0] != offered[1] and offered[1] != offered[2] and offered[0] != offered[2])
	expect("each boon has a title and a line", offered.all(func(b: int) -> bool: return g.boon_title(b) != "" and g.boon_line(b) != ""))
	g.take(offered[0])
	expect("picking one starts the fight and keeps it for the run", g.mode == "play" and g.boon() == offered[0])
	var kinds := {}
	for b: int in g.BOONS:
		g.give_up()
		g.go_home()
		g.go_ready()
		g.begin_run()
		g.choices = [b]
		g.boon_aug = 15
		var cap1: int = g.cap
		var rr: int = g.rerolls
		g.take(b)
		g.gold_part = 0
		var bank1: int = g.bank
		g.pay(10)
		var xp1: float = g.xp
		g.xp = 0
		g.gems.clear()
		var gem := Core.Gem.new(g.p.x, g.p.y)
		gem.v = 1
		gem.at = g.time - 1
		g.gems.append(gem)
		g.collect()
		match b:
			g.BOON_AUG: kinds[b] = g.levels[15] == 1 and g.perks.has(15)
			g.BOON_HEART: kinds[b] = g.cap == cap1 + 1 and g.hp == g.cap
			g.BOON_GOLD: kinds[b] = g.bank - bank1 == 13
			g.BOON_XP: kinds[b] = is_equal_approx(g.xp, 1.25)
			g.BOON_REROLL: kinds[b] = g.rerolls == rr + g.BOON_REROLLS
			g.BOON_RARE: kinds[b] = g.rare_chance() == g.RARE_BOON_CHANCE
		if b != g.BOON_GOLD and g.bank - bank1 != 10:
			kinds[b] = false
	expect("every boon does what its card says %s" % str(kinds), kinds.size() == 6 and kinds.values().all(func(v: bool) -> bool: return v))
	g.give_up()
	g.go_home()
	g.start({})
	expect("a run started without the ready screen has no boon", g.mode == "play" and g.boon() == 0 and g.rare_chance() == g.RARE_CHANCE)
	drop(g)
	clear()
	g = fresh()
	g.go_ready()
	g.begin_run()
	expect("the very first run skips the boons", g.mode == "play" and g.plays == 1)
	drop(g)
	clear()


## Chapter goals: which goal lights when, the one-time coins, saving, broken saves, and a fight that runs the same.
func _chapters() -> void:
	clear()
	# A save from before chapters.
	put(SAVE, "{\"bank\":120,\"owned\":[0],\"hero\":0,\"best\":3,\"high\":500,\"sound\":true,\"music\":true}")
	var g := fresh()
	expect("an old save has no stars", g.stars.size() == g.CHAPTERS and not g.stars.any(func(b: int) -> bool: return b != 0) and g.bank == 120)
	expect("the first goal is chapter 1's boss", g.next_goal() == [1, 0] and g.chapter_of(1) == 1 and g.chapter_of(5) == 1 and g.chapter_of(6) == 2 and g.chapter_of(0) == 1)
	drop(g)
	# The boss of chapter 1, without a scratch.
	g = _at(5)
	g.boss = true
	g.wave_hurt = false
	var bank0: int = g.bank
	var earned0: int = g.earned
	g.rest_now()
	expect("a clean chapter boss lights two stars", g.star_bits(1) == 3 and g.run_stars.size() == 2)
	expect("each new star pays its coins once", g.bank - bank0 >= 2 * g.STAR_GOLD and g.earned - earned0 == g.bank - bank0)
	expect("two notes queue one after the other", g.star_notes.size() == 2 and is_equal_approx(g.star_notes[1].at - g.star_notes[0].at, g.STAR_NOTE_TIME))
	var paid: int = g.bank
	g.chapter_clear()
	g.earn_star(1, 0)
	expect("the same goal again pays nothing", g.bank == paid and g.run_stars.size() == 2 and g.star_notes.size() == 2)
	expect("the result counts two new stars", g.run_new_stars() == 2)
	# One dash that hits three, in chapter 1.
	g.room = 3
	g.chapter_dash(2)
	expect("two hits are not enough", g.star_bits(1) == 3)
	g.chapter_dash(3)
	expect("a dash that hits three lights the third star", g.star_bits(1) == 7 and g.bank == paid + g.STAR_GOLD)
	drop(g)
	g = fresh()
	expect("stars survive a restart", g.star_bits(1) == 7 and g.star_count(1) == 3 and g.read_json(SAVE).stars[0] == 7)
	expect("the next goal moves on", g.next_goal() == [2, 0])
	g.best = 12
	expect("and back to the first one missing up to the furthest chapter", g.next_goal() == [2, 0] and g.next_goal_line().contains("챕터 2"))
	drop(g)
	# A boss that cost a heart, and the time goal of an even chapter.
	g = _at(10)
	g.boss = true
	g.wave_hurt = true
	g.chapter_from = 10.0
	g.run_time = 10.0 + g.star_secs(2) + 1
	g.chapter_clear()
	expect("a hurt boss lights only the first star, too slow lights no third", g.star_bits(2) == 1)
	g.run_stars = []
	g.run_time = 10.0 + g.star_secs(2) - 1
	g.chapter_clear()
	expect("in time lights the third star of an even chapter", g.star_bits(2) == 5)
	g.run_stars = []
	g.chapter_dash(9)
	expect("even chapters have no dash goal", g.star_bits(2) == 5)
	g.room = 15
	g.chapter_from = -1.0
	g.run_time = 1.0
	g.wave_hurt = false
	g.chapter_clear()
	expect("a chapter not played from its start has no time star", g.star_bits(3) == 3)
	g.room = 7
	g.chapter_clear()
	expect("only the fifth wave ends a chapter", g.star_bits(2) == 5)
	var was: int = g.bank
	g.run_kit = {"daily": g.daily_today()}
	g.room = 20
	g.chapter_clear()
	expect("daily runs light no stars", g.star_bits(4) == 0 and g.bank == was)
	g.run_kit = {}
	g.first = true
	g.chapter_clear()
	expect("nor does the first dash of a first run", g.star_bits(4) == 0)
	g.start({})
	expect("a new run starts with no stars of its own", g.run_stars.is_empty() and g.star_notes.is_empty() and g.chapter_from == 0.0)
	g.first = false
	g.room = 20
	g.chapter_from = -1.0
	g.chapter_clear()
	expect("past chapters keep their stars", g.star_bits(1) == 7 and g.star_bits(2) == 5 and g.star_bits(4) == 3)
	g.room = g.CHAPTERS * g.CHAPTER_WAVES + 5
	g.chapter_clear()
	expect("chapters past the last are not kept", g.stars.size() == g.CHAPTERS)
	g.stars.fill(7)
	g.best = 999
	expect("every star lit leaves no next goal", g.next_goal() == [0, 0] and g.next_goal_line() == "모든 별을 모았어요")
	drop(g)
	# Broken values read as no star.
	put(SAVE, "{\"bank\":5,\"stars\":[7,\"x\",-1,9,2.5,3,null,{}]}")
	g = fresh()
	expect("broken stars read as none", g.stars.slice(0, 8) == [7, 0, 0, 0, 0, 3, 0, 0] and g.stars.size() == g.CHAPTERS and g.bank == 5)
	drop(g)
	put(SAVE, "{\"bank\":5,\"stars\":\"lots\"}")
	g = fresh()
	expect("stars that are not a list read as none", g.stars.size() == g.CHAPTERS and g.star_bits(1) == 0 and g.next_goal() == [1, 0])
	drop(g)
	var many := []
	many.resize(40)
	many.fill(7)
	put(SAVE, JSON.stringify({"stars": many}))
	g = fresh()
	expect("a list too long is cut", g.stars.size() == g.CHAPTERS)
	drop(g)
	# Two devices: stars from both are kept.
	var merged: Dictionary = load("res://src/online.gd").merge({"stars": [1, 4, "x"]}, {"stars": [2, 0, 1, 6]}, true, false)
	expect("a cloud merge keeps the stars of both", merged.stars == [3, 4, 1, 6])
	# The fight is the same whether a run lights stars or not.
	clear()
	var logs := []
	var lit := []
	for full in [false, true]:
		g = fresh()
		g.hero = 2
		g.start({})
		if full:
			g.stars.fill(7)
		g.levels = [0, 5, 4, 5, 0, 2, 0, 4, 1, 4, 3, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]
		g.room = 3
		g.rank = 7
		g.first = false
		g.bank = 500
		g.next_wave()
		logs.append(g.play(2400, true, null, null))
		lit.append(g.run_new_stars())
		drop(g)
		clear()
	expect("the run reached chapter goals", lit[0] > 0 and lit[1] == 0)
	expect("a run that lights stars fights exactly the same", logs[0] == logs[1])


## A deal whose boss wave n is led by kind.
func _deal_for(g: Node2D, n: int, kind: String) -> int:
	for d in 400:
		g.boss_deal = d
		if g.boss_kind(n) == kind:
			return d
	return -1


## A boss wave n led by kind, with its boss on the field.
func _boss_at(n: int, kind: String) -> Node2D:
	var g := _at(n - 1)
	g.boss_deal = _deal_for(g, n, kind)
	g.next_wave()
	g.hp = 99
	for i in 70:
		g.frame(.016)
		if g.foes.any(func(o: Core.Foe) -> bool: return g.leads(o)):
			break
	return g


func _lord_of(g: Node2D) -> Core.Foe:
	for e: Core.Foe in g.foes:
		if g.leads(e):
			return e
	return null


## Boss waves: the order each run draws, and each boss's own moves with their floor warnings.
func _bosses() -> void:
	clear()
	var g := fresh()
	g.start({})
	var deal: int = g.boss_deal
	drop(g)
	g = fresh()
	g.start({})
	expect("the same seed draws the same boss order", g.boss_deal == deal and deal >= 0)
	var rounds_ok := true
	var firsts := {}
	var seams_ok := true
	var late_ok := true
	var after_own := 0
	var orders := {}
	for d in 300:
		g.boss_deal = d
		var order := []
		for w in range(5, 205, 5):
			order.append(g.boss_kind(w))
		firsts[order[0]] = true
		orders[str(order.slice(0, 8))] = true
		# Every kind leads one of the first eight boss waves, and then once in each eight after.
		for r in 5:
			var eight: Array = order.slice(r * 8, r * 8 + 8)
			rounds_ok = rounds_ok and g.BOSS_KINDS.all(func(k: String) -> bool: return eight.count(k) == 1)
		for i in order.size() - 1:
			seams_ok = seams_ok and order[i] != order[i + 1]
		for i in order.size():
			late_ok = late_ok and g.BOSS_FROM.get(order[i], 0) <= 5 * (i + 1)
			if order[i] == g.mini_kind(5 * (i + 1) - 2):
				after_own += 1
		for w in range(5, 205, 5):
			rounds_ok = rounds_ok and g.guard_wave(w) == (g.boss_kind(w) == "king")
	expect("every boss kind leads one of each eight boss waves", rounds_ok)
	expect("the same boss never leads two boss waves in a row", seams_ok)
	expect("wave 5 opens with a gentle boss, and the harder ones only come later", firsts.keys().all(func(k: String) -> bool: return g.BOSS_EASY.has(k)) and firsts.size() >= 3 and late_ok)
	expect("a boss almost never follows its own mini boss wave", after_own < 300 * 40 / 50)
	expect("deals give many different orders", orders.size() > 200)
	g.boss_deal = -1
	expect("without a deal the old order stays", g.boss_kind(5) == "king" and g.boss_kind(10) == "box" and g.boss_kind(15) == "king")
	g.run_kit = {"daily": {"rule": "boss"}, "mult": 1.0}
	g.boss_deal = 9
	var rush := []
	for w in range(1, 9):
		rush.append(g.boss_kind(w))
	expect("the boss rush deals its bosses wave after wave", range(7).all(func(i: int) -> bool: return rush[i] != rush[i + 1]) and rush.slice(0, 4).all(func(k: String) -> bool: return g.BOSS_EASY.has(k)) and rush.slice(0, 4).count(rush[0]) == 1)
	g.run_kit = {}
	g.boss_deal = _deal_for(g, 10, "train")
	expect("the banner shows the boss of the deal", g.boss_intro(10)[0] == "큰 꼬마 기차" and g.big_sheets(10) == ["train_giant"])
	_forms()
	drop(g)

	# The king slams before his rage too, and stands dizzy after.
	g = _at(5)
	var king := _foe(g, 210, 250, 40, 4)
	expect("the king's first slam waits a while", king.guard and king.slam_wait == g.SLAM_FIRST and g.boss_next(king)[0] != "빈틈!")
	king.slam_wait = .02
	king.t = 3
	g.p = Core.Pt.new(260, 520)
	_run(g, king, 3)
	var slam_mark: bool = king.slam != null and absf(king.slam.x - 260) < 1 and king.slam.t > 1
	var hp0: int = g.hp
	_run(g, king, 80)
	expect("a calm king marks a slam ring on the player, then slams it", slam_mark and not king.rage and g.hp == hp0 - 1 and king.slam == null)
	expect("and stands dizzy with his shield down", king.dazed > 0 and not g.shield(king) and g.boss_next(king)[0] == "빈틈!" and king.slam_wait > g.SLAM_EVERY)
	drop(g)

	# The toy box: a bomb marks a circle first.
	g = _at(10)
	var box := _foe(g, 210, 250, 40, 4)
	box.plan = "bomb"
	box.bomb = true
	box.t = .9
	g.p = Core.Pt.new(210, 520)
	_run(g, box, 1)
	var bomb_mark: bool = box.aim != null and Core.span(box.aim, g.p) < 1 and g.boss_next(box)[0] == "폭탄"
	hp0 = g.hp
	_run(g, box, 60)
	expect("the toy box marks its bomb, then it goes off there", bomb_mark and g.hp == hp0 - 1)
	drop(g)

	# The card king leads a boss wave.
	g = _boss_at(5, "card")
	var card := _lord_of(g)
	expect("a card king leads a wave 5 boss", card != null and card.type == 9 and card.lord and card.mini and card.full == g.boss_life())
	expect("the boss banner and big sheet are the card king's", g.boss_intro(5)[0] == g.CARD_KING and g.big_sheets(5) == ["card_king"])
	card.x = 210
	card.y = 250
	card.plan = "fan"
	card.rounds = 0
	card.aim = null
	card.t = .9
	g.p = Core.Pt.new(210, 500)
	g.shots.clear()
	_run(g, card, 1)
	var fan_mark: bool = card.aim != null and g.boss_next(card)[0] == "카드 부채"
	_run(g, card, 60)
	expect("its card fan is marked, then throws seven cards", fan_mark and g.shots.size() == 7)
	var had: int = g.portals.size()
	g.harm(card, card.h - card.full / 2, Core.Pt.new(card.x, card.y + 60), true)
	expect("at half life it rages and calls two card soldiers", card.rage and g.portals.size() == had + 2 and g.portals.slice(had).all(func(o: Core.Portal) -> bool: return o.type == 2))
	card.plan = "row"
	card.aim = null
	card.rounds = 0
	card.t = .9
	g.traps.clear()
	_run(g, card, 1)
	expect("angry, its card rows cross on the player", g.traps.size() == 2 and g.traps.all(func(o: Core.Trap) -> bool: return o.kind == "lane"))
	g.shots.clear()
	g.traps.clear()
	g.harm(card, card.h, Core.Pt.new(card.x, card.y + 60), true)
	for i in 10:
		g.frame(.016)
	expect("the wave ends when the card king falls", g.mode != "play" and g.life_bosses >= 1)
	drop(g)

	# The big train leads a boss wave.
	g = _boss_at(10, "train")
	var train := _lord_of(g)
	expect("a big train leads a wave 10 boss", train != null and train.type == 5 and train.lord and train.full == g.boss_life())
	# The drawn arena may stand pillars in the lane or narrow it, so the player waits close by.
	g.rocks.clear()
	train.x = 100
	train.y = 300
	train.t = .9
	train.aim = null
	train.rush = null
	train.dazed = 0
	g.p = Core.Pt.new(220, 300)
	_run(g, train, 1)
	var lane_mark: bool = train.aim != null and train.aim.left > 150 and train.aim.dx > .9 and g.boss_next(train)[0] == "돌진"
	hp0 = g.hp
	var ran := false
	var dazed := false
	for i in 300:
		_run(g, train, 1)
		ran = ran or train.rush != null
		if train.dazed > 0:
			dazed = true
			break
	expect("its charge lane is marked, then it runs it and hurts on it", lane_mark and ran and g.hp < hp0)
	expect("it runs twice, then stands dazed", dazed and g.boss_next(train)[0] == "빈틈!" and train.plan == "loop")
	train.dazed = 0
	train.t = .9
	var laid := false
	for i in 120:
		_run(g, train, 1)
		laid = laid or g.tracks.size() > 0
	expect("then it lays track on a loop run", laid)
	g.harm(train, train.h - train.full / 2, Core.Pt.new(train.x, train.y + 60), true)
	expect("at half life the train rages", train.rage)
	drop(g)

	# Later boss waves of the card king and the train bring company.
	g = _at(24)
	g.boss_deal = _deal_for(g, 25, "card")
	g.next_wave()
	var crowns: int = g.portals.filter(func(o: Core.Portal) -> bool: return o.crown >= 0).size()
	var bigs: Array = g.portals.filter(func(o: Core.Portal) -> bool: return o.mini).map(func(o: Core.Portal) -> int: return o.type)
	expect("the wave 25 card king brings two crowns and a big train", g.boss and crowns == 2 and bigs.has(9) and bigs.has(5) and g.big_sheets(25) == ["card_king", "train_giant"])
	drop(g)
	clear()


## A new boss or mini boss kind on the field, standing still with its first move a little off.
func _form_foe(g: Node2D, form: String, lord := false) -> Core.Foe:
	g.enemy(g.FORMS[form][1], 210, 260, 5, true, true)
	var e: Core.Foe = g.foes[-1]
	g._form_init(e, form)
	if lord:
		g._make_lord(e)
	e.t = g.FORM_WARN + .05
	return e


## Steps a form foe with the floor (traps, pools, quakes) and the shots; the player never dies.
func _form_run(g: Node2D, e: Core.Foe, n: int, seen: Dictionary) -> void:
	for i in n:
		g.hp = 99
		g._step_foe(e, .016, false)
		g._field_step(.016, false)
		g._step_shots(.016, false)
		g.inv = 0
		if e.aim:
			seen["warn " + e.plan] = true
		if e.rush:
			seen.rush = true
		if e.dazed > 0:
			seen.daze = true
			seen.next = g.boss_next(e)[0]
		seen.shots = maxi(seen.get("shots", 0), g.shots.size())
		seen.traps = maxi(seen.get("traps", 0), g.traps.size())
		seen.quakes = maxi(seen.get("quakes", 0), g.quakes.size())
		seen.pools = maxi(seen.get("pools", 0), g.pools.size())
		seen.legs = maxi(seen.get("legs", 0), e.marks.size())
		seen.hurt = seen.get("hurt", 0) + (99 - g.hp)


## Each new kind warns before every move, then does it, and hurts a player who stays in it.
func _forms() -> void:
	# Mini bosses and arenas are dealt from the same deal.
	var g := fresh()
	var seams := true
	var opens := true
	var all_six := true
	var arenas := true
	var partners := true
	var tours := {}
	for d in 200:
		g.boss_deal = d
		var minis := []
		for w in range(3, 103, 5):
			minis.append(g.mini_kind(w))
			partners = partners and (g.partner_kind(w) == "" if w < 13 else g.partner_kind(w) != g.mini_kind(w) and g.partner(w) == g.MINI_TYPES[g.partner_kind(w)])
		opens = opens and g.MINI_EASY.has(minis[0])
		all_six = all_six and g.MINI_KINDS.all(func(k: String) -> bool: return minis.slice(0, 6).count(k) == 1)
		for i in minis.size() - 1:
			seams = seams and minis[i] != minis[i + 1]
		var tour := []
		for w in range(1, 73, 2):
			tour.append(g.index_for(w))
		tours[str(tour.slice(0, 12))] = true
		arenas = arenas and tour[0] == 0 and g.index_for(2) == 0
		for lap in 6:
			var six: Array = tour.slice(lap * 6, lap * 6 + 6)
			arenas = arenas and range(6).all(func(f: int) -> bool: return six.count(f) == 1)
			arenas = arenas and range(6).all(func(i: int) -> bool: return (six[i] >= 3) == (i % 2 == 1))
		for i in tour.size() - 1:
			arenas = arenas and tour[i] != tour[i + 1]
	expect("each run deals its mini bosses: a gentle one first, all six by wave 28, never twice in a row", opens and all_six and seams)
	expect("partners from wave 13 are dealt too and never the wave's own mini boss", partners)
	expect("the arenas come in a dealt order: forest first, open and blocked in turn, all six each round", arenas and tours.size() > 20)
	g.boss_deal = -1
	expect("without a deal the old arenas and mini bosses stay", range(1, 25).all(func(w: int) -> bool: return g.index_for(w) == g.TOUR[(w - 1) / 2 % 6]) and g.mini_kind(3) == "train" and g.mini_kind(8) == "card" and g.partner(13) == 7)
	var day: Dictionary = g.daily_today()
	g.boss_deal = 5
	expect("the daily screen shows the day's own arena", g.index_for(day.start, int(day.day) & 0xFFFF) == g.index_for(day.start, int(day.day) & 0xFFFF) and g.boss_deal == 5)
	drop(g)

	# A run keeps its deal through a revive.
	g = fresh()
	g.start({})
	var before := [g.boss_kind(15), g.mini_kind(13), g.index_for(9)]
	g.bank = 999
	g.mode = "revive"
	g.revive()
	expect("a revive keeps the run's bosses, mini bosses and arenas", before == [g.boss_kind(15), g.mini_kind(13), g.index_for(9)])
	drop(g)

	# A dealt wave brings what it says.
	for form: String in ["top", "drum", "music", "croc"]:
		g = _at(14)
		g.boss_deal = _deal_for(g, 15, form)
		g.next_wave()
		var lord: Core.Portal = null
		for o: Core.Portal in g.portals:
			if o.lord:
				lord = o
		expect("a %s boss wave brings it as the boss, with its banner and sheet" % form, lord != null and lord.form == form and g.boss_intro(15)[0] == g.FORMS[form][0] and g.big_sheets(15).has(g.form_sheet(form)))
		drop(g)
	for form: String in ["crab", "can", "puffer"]:
		g = _at(12)
		for d in 400:
			g.boss_deal = d
			if g.mini_kind(13) == form:
				break
		g.next_wave()
		var big: Core.Portal = null
		for o: Core.Portal in g.portals:
			if o.mini and o.form == form:
				big = o
		for i in 90:
			g.frame(.016)
		var e: Core.Foe = null
		for o: Core.Foe in g.foes:
			if o.form == form:
				e = o
		# Its own sheet once both pictures are in art/foes, untinted; until then the chassis sheet, tinted.
		var own := ResourceLoader.exists("res://art/foes/%s.webp" % g.FORMS[form][4]) and ResourceLoader.exists("res://art/foes/%s_light.webp" % g.FORMS[form][4])
		expect("a %s mini boss wave brings it, drawn in its own sheet or its stand-in" % form, big != null and e != null and e.mini and e.type == g.FORMS[form][1] and g.boss_intro(13)[0] == g.FORMS[form][0] and g.form_sheet(form) == g.FORMS[form][4 if own else 2] and (g.form_tint(form) == Color.WHITE) == own)
		drop(g)

	# Each kind on its own: the warning, then the move.
	var seen := {}
	g = _at(15)
	var top := _form_foe(g, "top", true)
	g.p = Core.Pt.new(210, 560)
	_form_run(g, top, 600, seen)
	expect("팽이 대왕 warns its spin with shot lanes, then fires rings", seen.has("warn spin") and seen.shots >= 16)
	expect("then warns a bouncing run of three lanes, runs it and stands dazed", seen.has("warn bounce") and seen.legs == 3 and seen.rush and seen.daze and seen.next == "빈틈!")
	expect("and its runs and rings hurt", seen.hurt > 0)
	g.msg = {}
	g.harm(top, top.h - top.full / 2, Core.Pt.new(top.x, top.y + 60), true)
	expect("at half life it rages", top.rage and g.msg.size() > 0)
	seen = {}
	top.rounds = 0
	top.rush = null
	top.aim = null
	top.dazed = 0
	top.turns = 1
	top.t = g.FORM_WARN + .05
	_form_run(g, top, 30, seen)
	expect("angry, it adds a five lane storm", seen.has("warn storm") and seen.legs == 5)
	drop(g)

	seen = {}
	g = _at(15)
	var drum := _form_foe(g, "drum", true)
	g.p = Core.Pt.new(210, 380)
	_form_run(g, drum, 360, seen)
	expect("북 대장 marks beats on the player one after another", seen.has("warn beat") and seen.traps >= 1 and seen.hurt >= 2)
	expect("and pounds rings along the ground", seen.has("warn quake") and seen.quakes >= 1)
	drop(g)

	seen = {}
	g = _at(15)
	var music := _form_foe(g, "music", true)
	g.p = Core.Pt.new(210, 520)
	_form_run(g, music, 330, seen)
	expect("오르골 여왕 warns four arms, then turns a spiral of notes", seen.has("warn spiral") and seen.shots >= 20)
	expect("then rings the player with circles and leaves one gap", seen.has("warn lullaby") and seen.traps == 7 and seen.hurt > 0)
	drop(g)

	seen = {}
	g = _at(15)
	var croc := _form_foe(g, "croc", true)
	g.p = Core.Pt.new(210, 520)
	_form_run(g, croc, 420, seen)
	expect("악어 대장 marks three puddles that stay on the floor", seen.has("warn puddle") and seen.traps == 3 and seen.pools == 3)
	expect("then bites along a lane twice and stands dazed", seen.has("warn chomp") and seen.rush and seen.daze)
	drop(g)

	seen = {}
	g = _at(13)
	var crab := _form_foe(g, "crab")
	crab.angle = PI / 2
	g.p = Core.Pt.new(210, 360)
	_form_run(g, crab, 200, seen)
	expect("큰 집게 로봇 marks a claw fan and pinches in it", seen.has("warn pinch") and seen.hurt > 0)
	expect("its front is shielded, its back is open", not g.vulnerable(crab, Core.Pt.new(crab.x + cos(crab.angle) * 60, crab.y + sin(crab.angle) * 60)) and g.vulnerable(crab, Core.Pt.new(crab.x - cos(crab.angle) * 60, crab.y - sin(crab.angle) * 60)))
	_form_run(g, crab, 200, seen)
	expect("then runs sideways along a marked lane", seen.has("warn scuttle") and seen.rush)
	drop(g)

	seen = {}
	g = _at(13)
	var can := _form_foe(g, "can")
	g.p = Core.Pt.new(210, 480)
	_form_run(g, can, 75, seen)
	var lids: int = g.shots.filter(func(o: Core.Shot) -> bool: return o.back > 0 and o.owner == can).size()
	expect("큰 깡통 marks three lanes, then throws three lids that come back", seen.has("warn lids") and lids == 3)
	_form_run(g, can, 300, seen)
	expect("then rolls along a lane and stops dazed", seen.has("warn roll") and seen.rush and seen.daze)
	drop(g)

	seen = {}
	g = _at(13)
	var puffer := _form_foe(g, "puffer")
	g.p = Core.Pt.new(210, 330)
	_form_run(g, puffer, 75, seen)
	expect("큰 풍선 복어 marks how far it swells, then hurts within it and fires ten spikes", seen.has("warn puff") and seen.hurt > 0 and seen.shots == 10)
	drop(g)


## Takes relic i the way a tap on its card does.
func _give(g: Node2D, i: int) -> void:
	g.mode = "pick"
	g.back = "rest"
	g.choices = [g.RELIC + i]
	g.take(g.RELIC + i)


## One drag straight down from the hero's side, so the dash goes up.
func _dash_up(g: Node2D) -> void:
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 640))
	g.touch_move(1, Core.Pt.new(210, 680))
	g.touch_up(1, Core.Pt.new(210, 680))


## Relics: when they are offered, that none comes twice, that the draw is the run's own, and what each one does.
func _relics() -> void:
	clear()
	var g := fresh()
	g.start({})
	g.first = false
	g.room = 4
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	expect("a new run holds no relics", g.relics.is_empty() and not g.relic_due)
	g.rest_now()
	expect("a chapter boss leaves a chest and a relic", g.chest_due and g.relic_due)
	g.frame(.016)
	expect("the chest opens first", g.mode == "pick" and g.choices == [g.CHEST_GOLD, g.CHEST_HEART, g.CHEST_LEVEL])
	g.take(g.CHEST_GOLD)
	expect("the relic waits for the next frame", g.mode == "rest" and g.relic_due)
	g.frame(.016)
	var offered: Array = g.choices.duplicate()
	expect("then three relic cards", g.mode == "pick" and offered.size() == 3 and offered.all(func(k: int) -> bool: return k >= g.RELIC and k < g.RELIC + g.RELIC_INFO.size()))
	expect("three different relics", offered[0] != offered[1] and offered[1] != offered[2] and offered[0] != offered[2])
	expect("relic cards cannot be swapped", not g.can_reroll())
	g.ui_time += 1.0
	g.frame(.016)
	expect("each card is a button", g.buttons.filter(func(b: Core.Hit) -> bool: return b.kind == "card").size() == 3)
	var rest0: float = g.rest
	g.frame(.016)
	expect("the rest waits while choosing", g.rest == rest0 and g.mode == "pick")
	g._pick(offered[1], 210.0, 400.0)
	expect("the picked relic is held and the rest goes on", g.relics == [offered[1] - g.RELIC] and g.mode == "rest" and not g.relic_due)
	g.frame(.016)
	expect("one relic per chapter", g.mode == "rest")
	expect("a relic note shows its name", g.msg.size() and g.msg.t.contains(g.RELIC_INFO[g.relics[0]][0]))
	# Only the boss that ends a chapter.
	for room in [3, 7, 9]:
		g.room = room
		g.boss = true
		g.rest_now()
		expect("a boss on wave %d leaves no relic" % room, not g.relic_due)
		g.chest_due = false
	g.room = 10
	g.boss = false
	g.rest_now()
	expect("a plain wave 10 leaves no relic", not g.relic_due)
	g.boss = true
	g.rest_now()
	expect("the boss of wave 10 does", g.relic_due)
	g.chest_due = false
	g.first = true
	g.relic_due = false
	g.rest_now()
	expect("the first run's tutorial leaves none", not g.relic_due)
	g.first = false
	# Augments still to pick come before the relic.
	g.mode = "rest"
	g.relic_due = true
	g.stock = 1
	g.frame(.016)
	expect("an augment pick waits in front of the relic", g.mode == "pick" and g.choices[0] >= 0 and g.choices[0] < g.RELIC and g.relic_due)
	g.take(g.choices[0])
	g.frame(.016)
	expect("and the relic follows", g.mode == "pick" and g.choices[0] >= g.RELIC)
	# Never twice.
	var held: int = g.relics[0]
	expect("a relic held is not offered again", not g.choices.has(g.RELIC + held))
	g.choices.append(g.RELIC + held)
	g.take(g.RELIC + held)
	expect("nor taken twice", g.relics.size() == 1 and g.mode == "pick")
	g.relics = range(g.RELIC_INFO.size()).filter(func(i: int) -> bool: return i != 6)
	g.mode = "rest"
	g.open_relics()
	expect("with one left only that one comes", g.choices == [g.RELIC + 6])
	g.take(g.RELIC + 6)
	g.relic_due = true
	g.open_relics()
	expect("with all held no card comes", g.mode == "rest" and not g.relic_due and g.relics.size() == g.RELIC_INFO.size())
	var twice := false
	for n in 60:
		g.relics = range(n % g.RELIC_INFO.size())
		g.mode = "rest"
		g.open_relics()
		var seen := {}
		for k: int in g.choices:
			if seen.has(k) or g.relics.has(k - g.RELIC):
				twice = true
			seen[k] = true
		g.mode = "rest"
	expect("sixty draws never repeat a card or offer one held", not twice)
	# The draw is the run's seeded random, three numbers for three cards.
	g.relics = []
	g.mode = "rest"
	var rolls0: int = g.rolls
	g.open_relics()
	expect("three cards take three of the run's numbers", g.rolls - rolls0 == 3)
	g.mode = "rest"
	g.save()
	expect("relics are not saved", not JSON.stringify(g.read_json(SAVE)).contains("relic"))
	drop(g)
	var draws := []
	for n in 2:
		g = fresh()
		g.start({})
		g.open_relics()
		draws.append(g.choices.duplicate())
		drop(g)
	expect("the same seed offers the same relics", draws[0] == draws[1] and draws[0].size() == 3)
	g = fresh()
	expect("a restart holds none", g.relics.is_empty())
	g.relics = [1, 2]
	g.start({})
	expect("a new run clears them", g.relics.is_empty())
	drop(g)

	# 반사 일격: double on the first hit after a wall, one less on a straight hit.
	g = _at(6)
	g.rank = 12
	var e: Core.Foe = _foe(g, 210, 300, 40)
	var s := _seg(210, 500, 210, 320, "enemy", e)
	var plain: int = g.direct_damage(e, s)
	s.banks = 1
	var plain_bank: int = g.direct_damage(e, s)
	_give(g, g.RELIC_BANK)
	var banked: int = g.direct_damage(e, s)
	s.banks = 0
	var straight: int = g.direct_damage(e, s)
	expect("반사 일격 doubles after a wall, takes one off a straight hit", plain == 3 and banked == plain_bank * 2 and straight == 2)
	g.rank = 0
	s.banks = 0
	expect("but never below one", g.direct_damage(e, s) == 1)
	# 유리 몸 and 가득한 힘.
	g.rank = 12
	g.relics = []
	var cap0: int = g.cap
	g.hp = cap0
	_give(g, g.RELIC_GLASS)
	expect("유리 몸 costs one heart and adds one damage", g.cap == cap0 - 1 and g.hp == g.cap and g.direct_damage(e, s) == plain + 1)
	g.relics = [g.RELIC_FULL]
	g.hp = g.cap
	var full: int = g.direct_damage(e, s)
	g.hp = g.cap - 1
	expect("가득한 힘 adds one only at full hearts", full == plain + 1 and g.direct_damage(e, s) == plain)
	drop(g)
	# 큰 심장.
	g = _at(6)
	g.hp = g.cap - 1
	cap0 = g.cap
	var delay0: float = g.delay()
	_give(g, g.RELIC_HEART)
	expect("큰 심장 adds a heart and fills one", g.cap == cap0 + 1 and g.hp == cap0)
	expect("and the dash charges slower", is_equal_approx(g.delay(), delay0 * g.RELIC_SLOW) and is_equal_approx(g.delay_at(0, g.hero), g.BASE_COOLDOWN[g.hero] * g.RELIC_SLOW))
	drop(g)
	# 위기 수확.
	var gained := []
	for hurt in [false, true]:
		g = _at(6)
		g.relics = [g.RELIC_LOW]
		g.hp = g.cap - (1 if hurt else 0)
		var q := Core.Gem.new(g.p.x, g.p.y)
		q.v = 1.0
		q.at = -9.0
		g.gems.clear()
		g.gems.append(q)
		g.collect()
		gained.append(g.xp)
		drop(g)
	expect("위기 수확 doubles experience while a heart is missing", gained[0] == 1.0 and gained[1] == 2.0)
	# 박자 돌진.
	g = _at(6)
	var slots0: int = g.slots()
	_give(g, g.RELIC_BEAT)
	expect("박자 돌진 leaves a two-dash hero both dashes", slots0 == 2 and g.slots() == slots0)
	var left := []
	for n in 4:
		g.charges = g.slots()
		g.mode = "play"
		_dash_up(g)
		left.append(g.charges)
		g.dash = null
	var top: int = g.slots()
	expect("and every fourth dash gives its charge back", g.swipes == 4 and left == [top - 1, top - 1, top - 1, top])
	drop(g)
	# 별 자석.
	var swept := []
	for on in [false, true]:
		g = _at(6)
		var reach0: float = g.gem_reach()
		if on:
			_give(g, g.RELIC_MAGNET)
			expect("별 자석 halves the pickup reach", is_equal_approx(g.gem_reach(), reach0 / 2))
		var q := Core.Gem.new(60, 200)
		q.v = 1.0
		q.at = -9.0
		g.gems.clear()
		g.gems.append(q)
		g.dash = Core.Dash.new()
		g.dash.kos = 3
		g.finish_dash()
		g.dash = null
		swept.append(g.gems.is_empty() and g.xp > 0)
		drop(g)
	expect("and pulls every shard in after a perfect dash", swept == [false, true])
	# 탄환 사냥.
	var paid := []
	for on in [false, true]:
		g = _at(6)
		if on:
			g.relics = [g.RELIC_SHOTS]
		g.shots.clear()
		g.shots.append(Core.Shot.new(g.p.x, g.p.y))
		g.dash = Core.Dash.new()
		var bank0: int = g.bank
		g._step_shots(0.0, true)
		paid.append(g.bank - bank0)
		g.dash = null
		drop(g)
	expect("탄환 사냥 pays a coin for a shot dashed through", paid == [0, 1])
	# 출발 방패.
	g = _at(6)
	g.inv = 0.0
	g.next_wave()
	var bare: float = g.inv
	_give(g, g.RELIC_GUARD)
	g.mode = "play"
	g.next_wave()
	expect("출발 방패 starts each wave untouchable", bare <= 0 and g.inv >= g.RELIC_GUARD_TIME)
	g.update(.5)
	var had: int = g.hp
	g.hurt(false, "test")
	expect("and a blow in those seconds does nothing", g.hp == had)
	drop(g)
	# 회피 충전.
	for on in [false, true]:
		g = _at(6)
		if on:
			g.relics = [g.RELIC_DODGE]
		g.charges = g.slots() - 1
		g.phase = 0.0
		g.inv = 0.0
		var hp0: int = g.hp
		g.hurt(true, "test")
		expect("a close dodge gives a dash with 회피 충전" if on else "and none without it", g.dodges == 1 and g.hp == hp0 and g.charges == g.slots() - (0 if on else 1))
		drop(g)
	# 무사 회복.
	g = _at(6)
	_give(g, g.RELIC_CLEAN)
	g.hp = g.cap - 2
	g.wave_hurt = false
	g.rest_now()
	var healed: int = g.hp
	g.hp = g.cap - 2
	g.wave_hurt = true
	g.rest_now()
	expect("무사 회복 heals one after a clean wave only", healed == g.cap - 1 and g.hp == g.cap - 2)
	var hearts := []
	for on in [false, true]:
		g.relics = [g.RELIC_CLEAN] if on else []
		for lead in [false, true]:
			g.items.clear()
			var big: Core.Foe = _foe(g, 210, 300, 1, 4 if lead else 1)
			big.mini = not lead
			g.drop(big)
			hearts.append(g.items.filter(func(o: Core.Item) -> bool: return o.value > 0).size())
	expect("and the boss drops no heart, while a mini boss still does", hearts == [1, 1, 1, 0])
	drop(g)
	# 왕관 사냥.
	var crowned := []
	var coins := []
	for on in [false, true]:
		g = _at(12)
		if on:
			g.relics = [g.RELIC_CROWN]
		g.spawned = 0
		var n := 0
		for i in 40:
			g.enemy(1, 80 + i % 6 * 50, 300, 5)
			if g.foes[-1].elite:
				n += 1
		crowned.append(n)
		g.foes.clear()
		var king: Core.Foe = _foe(g, 210, 300, 1)
		king.elite = true
		king.rank = 1
		var bank0: int = g.bank
		g.harm(king, 5, Core.Pt.new(210, 400), true)
		coins.append(g.bank - bank0)
		drop(g)
	expect("왕관 사냥 brings more crowns", crowned[1] > crowned[0] and crowned[0] == 5)
	expect("and pays more for each", coins[1] - coins[0] == g.RELIC_CROWN_GOLD)
	# The screens that list them, and the bot that picks the first card.
	g = _at(6)
	g.relics = range(g.RELIC_INFO.size())
	g.evolved = [0, 3]
	g.pause()
	g.frame(.016)
	expect("the pause screen draws with every relic", g.mode == "pause")
	g.give_up()
	g.frame(.016)
	expect("so does the result", g.mode == "lost")
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 4
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.rest_now()
	var first_card := -1
	for f in 900:
		g.play(1, true, null, null)
		if first_card < 0 and g.mode == "pick" and g.choices.size() and g.choices[0] >= g.RELIC:
			first_card = g.choices[0] - g.RELIC
		if g.relics.size():
			break
	expect("the replay bot takes the first relic card", first_card >= 0 and g.relics == [first_card])
	drop(g)
	clear()


## A tap on the pause or result screen: down and up on one spot, then a frame to draw what it changed.
func _tap(g: Node2D, x: float, y: float) -> void:
	g.touch_down(1, Core.Pt.new(x, y))
	g.touch_up(1, Core.Pt.new(x, y))
	g.frame(.016)


## Polish: the time star's clock, the beat pips, relic names on pause, the result column, the level chest and the
## big bosses' look, and the tag on the first wave past the old best.
func _polish() -> void:
	clear()
	# The time star's clock.
	var g := _at(5)
	g.next_wave()
	expect("an even chapter's clock starts at its limit", is_equal_approx(g.chapter_left(), g.star_secs(2)))
	g.run_time += 30.0
	expect("and counts fight time down", is_equal_approx(g.chapter_left(), g.star_secs(2) - 30.0))
	var left0: float = g.chapter_left()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.mode = "rest"
	g.rest = 3.0
	g.frame(.25)
	expect("it stands still between waves of the chapter", is_equal_approx(g.chapter_left(), left0))
	g.stars[1] = 4
	expect("no clock once the time star is lit", g.chapter_left() < 0)
	g.stars[1] = 0
	g.run_time = g.chapter_from + g.star_secs(2) + .1
	expect("no clock once the time is up", g.chapter_left() < 0)
	g.run_time = g.chapter_from + 10.0
	g.room = 10
	g.rest = 0.0
	expect("the clock runs through the boss wave", g.chapter_left() > 0)
	g.mode = "play"
	g.spawn_left = 1
	g.spawn_timer = 9.0
	g.ui_skin = "toy"
	g.frame(.016)
	g.ui_skin = "flat"
	g.frame(.016)
	expect("the fight bar draws the clock in both looks", g.mode == "play" and g.chapter_left() > 0)
	g.rest = 3.0
	expect("and hides it in the rest after the boss", g.chapter_left() < 0)
	g.rest = 0.0
	g.room = 11
	expect("odd chapters have no clock", g.chapter_left() < 0)
	g.room = 9
	g.first = true
	expect("no clock in the first run", g.chapter_left() < 0)
	g.first = false
	g.run_kit = {"daily": {"goal": 10}}
	expect("nor in a daily run", g.chapter_left() < 0)
	drop(g)
	# The clock and the star agree: time left when the boss falls lights it, none left does not.
	expect("it turns red in the last seconds", g.STAR_WARN > 0 and g.STAR_WARN < g.star_secs(2))
	var lit := []
	for spare in [.5, -.5]:
		clear()
		g = _at(5)
		g.next_wave()
		g.room = 10
		g.boss = true
		g.run_time = g.chapter_from + g.star_secs(2) - spare
		var shown: bool = g.chapter_left() > 0
		g.rest_now()
		lit.append([shown, g.star_bits(2) & 4 > 0])
		drop(g)
	expect("the clock shows exactly while the time star can still be lit", lit == [[true, true], [false, false]])
	# 박자 돌진 pips: the gold one stands for the dash that comes back.
	g = _at(6)
	_give(g, g.RELIC_BEAT)
	g.mode = "play"
	g.swipes = g.RELIC_BEAT_EVERY - 1
	g.charges = 1
	_dash_up(g)
	expect("with three pips lit the next dash is free", g.charges == 1 and g.swipes % g.RELIC_BEAT_EVERY == 0)
	g.dash = null
	g.charges = 1
	_dash_up(g)
	expect("and the pips start over after it", g.charges == 0 and g.swipes % g.RELIC_BEAT_EVERY == 1)
	g.dash = null
	g.swipes = g.RELIC_BEAT_EVERY - 1
	g.spawn_left = 1
	g.spawn_timer = 9.0
	g.frame(.016)
	expect("the pips draw under the dash ring", g.mode == "play")
	drop(g)
	# Relic names on the pause screen.
	g = _at(6)
	g.relics = [9, 0]
	g.levels[1] = g.LIMIT[1]
	g.levels[2] = 1
	g.perks = [1, 2]
	g.evolved = [0]
	g.mode = "play"
	g.pause()
	g.frame(.016)
	expect("each relic badge is a button", g.buttons.size() >= 4)
	expect("no relic named before a tap", g.relic_tip == -1)
	# Relic badges come in relic order. The resume bar is the wide one inside the panel; the X and the strips outside resume too.
	var badges: Array = g.buttons.filter(func(b: Variant) -> bool: return b.go.get_method() == &"_relic_tip")
	var nine := Vector2(badges[0].x + badges[0].w / 2, badges[0].y + badges[0].h / 2) if badges.size() == 2 else Vector2(-99, -99)
	var zero := Vector2(badges[1].x + badges[1].w / 2, badges[1].y + badges[1].h / 2) if badges.size() == 2 else Vector2(-99, -99)
	var spot := func(go: Callable) -> Vector2:
		var hit: Array = g.buttons.filter(func(b: Variant) -> bool: return b.go == go and b.w > 100 and b.w < 400)
		return Vector2(hit[0].x + hit[0].w / 2, hit[0].y + hit[0].h / 2) if hit.size() else Vector2(-99, -99)
	expect("each relic badge is a button in the popup", nine.x > 24 and zero.x > nine.x and zero.x < 396 and absf(nine.y - zero.y) < 1)
	_tap(g, nine.x, nine.y)
	expect("a tap on a badge names that relic", g.relic_tip == 9 and g.mode == "pause")
	_tap(g, zero.x, zero.y + 12)
	expect("a tap just under a badge names it too", g.relic_tip == 0)
	_tap(g, 210, g.relic_tip_y + 10)
	expect("a tap on the line puts it away", g.relic_tip == -1)
	_tap(g, nine.x, nine.y)
	g.ui_time += g.RELIC_TIP_TIME + .1
	g.frame(.016)
	expect("and it goes away by itself", g.relic_tip == -1)
	expect("the pause screen names the evolution", g.evolved_name(1) == g.EVOLVE[0][2] and g.evolved_name(2) == "")
	var inner: Vector2 = spot.call(Callable(g, "_resume"))
	_tap(g, 30, inner.y + 70)
	expect("a tap inside the popup between its buttons stays paused", g.mode == "pause")
	_tap(g, inner.x, inner.y)
	expect("the resume button still works with relics shown", g.mode != "pause")
	g.pause()
	g.frame(.016)
	_tap(g, 210, 6)
	expect("a tap outside the pause popup goes back to the fight", g.mode != "pause")
	drop(g)
	# The result column.
	g = _at(6)
	g.demise = {"why": "카드 병정", "t": 0.0}
	g.run_missions = 1
	g.evolved = [0]
	g.give_up()
	g.frame(.016)
	expect("the full result draws", g.mode == "lost")
	var more: Array = g.buttons.filter(func(b: Variant) -> bool: return b.go == Callable(g, "open_result_more"))
	expect("the run's details sit behind one button", more.size() == 1 and more[0].h >= 44 and more[0].y + more[0].h <= 558)
	g.open_result_more()
	g.frame(.016)
	expect("the detail card covers the result", g.result_more and g.buttons.size() == 2)
	_tap(g, 210, 100)
	expect("a tap anywhere closes it", not g.result_more)
	expect("the buttons are back", g.buttons.filter(func(b: Variant) -> bool: return b.go == Callable(g, "again")).size() == 1)
	drop(g)
	# The level chest with every augment learnt and an evolution ready.
	g = _at(5)
	for k in g.LIMIT.size():
		g.levels[k] = g.LIMIT[k]
	g.perks = [1, 2]
	g.mode = "rest"
	g.rest = 3.0
	g.chest_due = true
	g.frame(.016)
	var bank0: int = g.bank
	g.take(g.CHEST_LEVEL)
	expect("a level chest offers the ready evolution", g.bank == bank0 and g.mode == "pick" and g.choices == [g.EVO + 0])
	g.take(g.EVO + 0)
	expect("which can be taken", g.evolved == [0] and g.mode == "rest")
	g.evolved = range(g.EVOLVE.size())
	g.chest_due = true
	g.frame(.016)
	bank0 = g.bank
	g.take(g.CHEST_LEVEL)
	expect("with nothing at all left it still pays coins", g.bank > bank0 and g.mode == "rest")
	drop(g)
	# The big bosses: drawn bigger with a gold rim and crown, the same reach as the mini boss.
	g = _at(4)
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.enemy(9, 120, 330, 9.0, true, true)
	g._make_lord(g.foes[-1])
	g.enemy(9, 300, 330, 9.0, true, true)
	g.enemy(5, 210, 230, 9.0, true, true)
	g._make_lord(g.foes[-1])
	g.mode = "play"
	g.frame(.016)
	expect("a lord is drawn bigger than its mini boss self", g.LORD_SIZE > 1.1)
	expect("but keeps the same reach", g.foes[0].r == g.foes[1].r and g.foes[0].lord and not g.foes[1].lord)
	drop(g)
	# The first wave past the old best.
	g = fresh()
	g.best = 12
	g.start({})
	g.first = false
	expect("the first wave past the old best is tagged", g.record_wave(13) and not g.record_wave(12) and not g.record_wave(14))
	g.run_kit = {"daily": {"goal": 10}}
	expect("but not in a daily run", not g.record_wave(13))
	g.run_kit = {}
	g.room = 12
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.boss = false
	g.mode = "play"
	g.rest_now()
	g.ui_time += 1.0
	g.frame(.3)
	expect("its banner draws", g.mode == "rest")
	drop(g)
	g = fresh()
	g.start({})
	g.first = false
	expect("a first run has no old best to pass", not g.record_wave(1))
	drop(g)
	clear()


## Index of the chapter twist named id.
func _twist_id(g: Node2D, id: String) -> int:
	for i in g.TWISTS.size():
		if g.TWISTS[i][0] == id:
			return i
	return -1


## A run on wave n under the twist named id ("" for none), its field left empty.
func _twist_at(id: String, n: int) -> Node2D:
	var g := fresh()
	g.start({})
	g.first = false
	g.room = n - 1
	g.twist = _twist_id(g, id) if id else -1
	g.twist_ch = (n - 1) / g.CHAPTER_WAVES + 1 if id else 0
	g.next_wave()
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	return g


## Chapter twists: none in chapter 1, one seeded draw per chapter from chapter 2, the day's for a daily run,
## and what each of the eight does.
func _twists() -> void:
	clear()
	var g := fresh()
	expect("eight twists, each with a name, a line and an icon", g.TWISTS.size() == 8 and g.TWISTS.all(func(t: Array) -> bool: return t[1] != "" and t[2] != "" and t[3] >= 0 and t[3] < 63))
	g.start({})
	g.first = false
	var none := true
	for n in 4:
		g.foes.clear()
		g.portals.clear()
		g.spawn_left = 0
		g.rest_now()
		none = none and g.twist == -1 and g.twist_now() == -1
		g.next_wave()
	expect("chapter 1 has no twist", none and g.room == 5 and g.twist_now() == -1)
	g.foes.clear()
	g.portals.clear()
	var rolls: int = g.rolls
	g.rest_now()
	expect("the boss rest of wave 5 deals chapter 2's twist with one draw", g.rolls == rolls + 1 and g.twist >= 0 and g.twist_ch == 2)
	expect("the banner of wave 6 knows it, the rest still has none", g.twist_for(6) == g.twist and g.twist_now() == -1)
	var first_twist: int = g.twist
	g.ui_time += 1.0
	g.frame(.3)
	expect("the banner with the twist draws", g.mode in ["rest", "pick"])
	g.mode = "rest"
	g.chest_due = false
	g.relic_due = false
	g.rest = .01
	g.frame(.016)
	expect("wave 6 is fought under it", g.room == 6 and g.twist_now() == first_twist)
	g.frame(.016)
	expect("the fight tag draws", g.mode == "play")
	g.pause()
	g.frame(.016)
	expect("the pause line draws", g.mode == "pause")
	g._resume()
	rolls = g.rolls
	g.rest_now()
	expect("a wave inside the chapter deals nothing", g.twist == first_twist and g.twist_ch == 2)
	g.room = 10
	g.rest_now()
	expect("the next chapter gets a new twist", g.twist_ch == 3 and g.twist >= 0 and g.twist != first_twist and g.twist_now() == -1)
	g.room = 11
	expect("and wave 11 is fought under the new one", g.twist_now() == g.twist and g.twist_now() != first_twist)
	drop(g)
	# The same seed deals the same twists; over many seeds every twist comes up and never twice in a row.
	var seen := {}
	var twice := false
	var same := true
	for s in 40:
		var a := fresh()
		a.prepare({"seed": s + 1})
		a.start({})
		a.room = 5
		a.rest_now()
		var t2: int = a.twist
		a.room = 10
		a.rest_now()
		twice = twice or a.twist == t2
		seen[t2] = true
		seen[a.twist] = true
		var b := fresh()
		b.prepare({"seed": s + 1})
		b.start({})
		b.room = 5
		b.rest_now()
		same = same and b.twist == t2
		drop(a)
		drop(b)
	expect("the same seed deals the same twist", same)
	expect("every twist comes up", seen.size() == 8)
	expect("no chapter repeats the one before", not twice)
	# A skipped start opens on wave 5, still chapter 1.
	g = fresh()
	g.start({"skip": true})
	expect("a skipped start has no twist on wave 5", g.room == 5 and g.twist == -1)
	drop(g)
	# Daily runs take the twist from the day, with no draw.
	g = fresh()
	var found := -1
	for k in 400:
		if g.daily_of(20800 + k).start == 11:
			found = 20800 + k
			break
	var d: Dictionary = g.daily_of(found)
	g.prepare({"seed": 3})
	g.start({"daily": d})
	var day_twist: int = g.twist
	expect("a daily run on wave 11 opens with chapter 3's twist", g.room == 11 and g.twist_ch == 3 and g.twist_now() >= 0)
	expect("and a note names it", g.msg.size() and g.msg.t == g.TWISTS[day_twist][1])
	rolls = g.rolls
	g.room = 15
	g.rest_now()
	expect("its next chapter takes the day's too, with no draw", g.rolls == rolls and g.twist_ch == 4 and g.twist != day_twist)
	drop(g)
	g = fresh()
	g.prepare({"seed": 99})
	g.start({"daily": d})
	expect("everyone gets the same twist that day", g.twist == day_twist)
	drop(g)

	# 황금 비: coins x2, faster walking.
	var plain := _twist_at("", 6)
	g = _twist_at("gold", 6)
	var bank0: int = plain.bank
	plain.pay(10)
	var bank1: int = g.bank
	g.pay(10)
	expect("황금 비 pays twice the coins", g.bank - bank1 == 2 * (plain.bank - bank0) and plain.bank - bank0 == 10)
	expect("and toys walk faster", is_equal_approx(g.pace(), plain.pace() * g.TWIST_PACE))
	# It ends with its chapter.
	g.room = 11
	expect("황금 비 ends with its chapter", is_equal_approx(g.pace(), 1.0 + minf(.5, 3 * .02)) and not g.twisted("gold"))
	drop(g)
	drop(plain)

	# 거인의 날: fewer, bigger, tougher, more XP each.
	plain = _twist_at("", 7)
	g = _twist_at("giant", 7)
	expect("거인의 날 sends fewer toys", g.spawn_count == ceili(plain.spawn_count * g.TWIST_GIANT_COUNT) and g.spawn_count < plain.spawn_count)
	g.enemy(1, 210, 300, 1.0)
	plain.enemy(1, 210, 300, 1.0)
	var big: Core.Foe = g.foes[-1]
	var small: Core.Foe = plain.foes[-1]
	expect("bigger", is_equal_approx(big.r, small.r * g.TWIST_GIANT_SIZE))
	expect("with twice the life", big.h == small.h * 2 and big.full == big.h)
	g.enemy(7, 210, 500, 1.0)
	expect("special toys keep their size", is_equal_approx(g.foes[-1].r, 19.0))
	g.gems.clear()
	plain.gems.clear()
	g.drop(big)
	plain.drop(small)
	var xp_big := 0.0
	for q: Core.Gem in g.gems:
		xp_big += q.v
	expect("and twice the XP each", g.gems.size() == 2 * plain.gems.size() and is_equal_approx(xp_big, 2.0))
	drop(g)
	drop(plain)

	# 짧은 충전: faster refill, one dash fewer, from the chapter's first wave.
	plain = _twist_at("", 6)
	g = fresh()
	g.start({})
	g.first = false
	g.room = 5
	g.twist = _twist_id(g, "quick")
	g.twist_ch = 2
	g.next_wave()
	expect("짧은 충전 takes one dash away", g.slots() == plain.slots() - 1 and g.charges == g.slots())
	expect("and refills faster", is_equal_approx(g.delay(), plain.delay() * g.TWIST_QUICK))
	g.room = 11
	expect("the dashes come back after its chapter", g.slots() == plain.slots())
	drop(g)
	drop(plain)

	# 폭죽 잔치: more toys, and a toy that falls bursts on its neighbours.
	plain = _twist_at("", 7)
	g = _twist_at("pop", 7)
	expect("폭죽 잔치 sends more toys", g.spawn_count == ceili(plain.spawn_count * g.TWIST_POP_MORE))
	var a := _foe(g, 200, 300, 1)
	var near := _foe(g, 250, 300, 2)
	var far := _foe(g, 380, 620, 2)
	g.harm(a, 1, Core.Pt.new(200, 380))
	expect("a falling toy knocks one off its neighbour", a.h <= 0 and near.h == 1 and far.h == 2)
	var b := _foe(plain, 200, 300, 1)
	var c := _foe(plain, 250, 300, 2)
	plain.harm(b, 1, Core.Pt.new(200, 380))
	expect("without the twist it does not", b.h <= 0 and c.h == 2)
	g.foes.clear()
	var row := []
	for i in 6:
		row.append(_foe(g, 70 + i * 55, 300, 1))
	g.harm(row[0], 1, Core.Pt.new(70, 380))
	expect("bursts set off bursts, but only so deep", row[1].h <= 0 and row[2].h <= 0 and row[3].h == 1 and row[5].h == 1)
	drop(g)
	drop(plain)

	# 안개: shorter warnings, +1 dash damage.
	plain = _twist_at("", 6)
	g = _twist_at("fog", 6)
	var card := _foe(g, 210, 300, 3, 2)
	var card0 := _foe(plain, 210, 300, 3, 2)
	expect("안개 shows a card soldier's lanes later", is_equal_approx(g.shot_warn(card), g.TWIST_FOG_SHOT) and is_equal_approx(plain.shot_warn(card0), .58))
	var frog := _foe(g, 210, 300, 3, 7)
	var frog0 := _foe(plain, 210, 300, 3, 7)
	frog.t = .7
	frog0.t = .7
	g._special_step(frog, .001, false)
	plain._special_step(frog0, .001, false)
	expect("a frog aims later", frog.aim == null and frog0.aim != null)
	var seg := _seg(210, 400, 210, 250, "enemy", card)
	expect("and the dash hits 1 harder", g.direct_damage(card, seg) == plain.direct_damage(card0, seg) + 1)
	drop(g)
	drop(plain)

	# 별 소나기: half again the shards and XP, toys attack more often.
	plain = _twist_at("", 6)
	g = _twist_at("stars", 6)
	a = _foe(g, 210, 300, 1)
	b = _foe(plain, 210, 300, 1)
	expect("별 소나기 toys attack more often", is_equal_approx(a.cd, b.cd * g.TWIST_STARS_WAIT))
	g.gems.clear()
	plain.gems.clear()
	g.drop(a)
	plain.drop(b)
	var xp_star := 0.0
	for q: Core.Gem in g.gems:
		xp_star += q.v
	expect("more shards and half again the XP", g.gems.size() == 6 and plain.gems.size() == 4 and is_equal_approx(xp_star, 1.5))
	drop(g)
	drop(plain)

	# 왕관 행진: crowns from wave 6, more of them, more coins each.
	plain = _twist_at("", 6)
	g = _twist_at("crowns", 6)
	g.spawned = 0
	plain.spawned = 0
	for i in 8:
		g.enemy(1, 60 + i * 40, 300, 1.0)
		plain.enemy(1, 60 + i * 40, 300, 1.0)
	expect("왕관 행진 crowns one in four from wave 6", g.foes.filter(func(e: Core.Foe) -> bool: return e.elite).size() == 2 and not plain.foes.any(func(e: Core.Foe) -> bool: return e.elite))
	var crowned: Core.Foe = g.foes.filter(func(e: Core.Foe) -> bool: return e.elite)[0]
	crowned.shell = false
	var other := _foe(plain, 210, 500, 1)
	other.elite = true
	bank0 = plain.bank
	bank1 = g.bank
	g.harm(crowned, 99, Core.Pt.new(crowned.x, crowned.y + 60))
	plain.harm(other, 99, Core.Pt.new(other.x, other.y + 60))
	expect("and a crowned kill pays 3 more", g.bank - bank1 == plain.bank - bank0 + g.TWIST_CROWN_GOLD)
	drop(g)
	drop(plain)

	# 벽 튕기기: each wall bounce before a hit adds 1, dashes charge slower.
	plain = _twist_at("", 6)
	g = _twist_at("bank", 6)
	a = _foe(g, 210, 300, 9)
	b = _foe(plain, 210, 300, 9)
	seg = _seg(210, 400, 210, 250, "enemy", a)
	seg.banks = 2
	var flat := _seg(210, 400, 210, 250, "enemy", a)
	expect("벽 튕기기 adds 1 a bounce", g.direct_damage(a, seg) == plain.direct_damage(b, seg) + 2 and g.direct_damage(a, flat) == plain.direct_damage(b, flat))
	expect("and a dash charges slower", is_equal_approx(g.delay(), plain.delay() * g.TWIST_BANK_SLOW) and is_equal_approx(g.reach(), plain.reach()))
	drop(g)
	drop(plain)
	clear()


## The result lists the twists of the chapters a run reached, beside the relics. Keeping the list draws nothing.
func _twist_result() -> void:
	clear()
	var g := fresh()
	g.start({})
	g.first = false
	expect("a run starts with no twists to list", g.twist_log.is_empty() and g.run_twists().is_empty())
	g.room = 5
	g.foes.clear()
	g.portals.clear()
	var rolls: int = g.rolls
	g.rest_now()
	var t2: int = g.twist
	expect("the deal is logged with its chapter, with the one draw it always took", g.rolls == rolls + 1 and g.twist_log == [[2, t2]])
	expect("a twist dealt in the boss rest is not listed before its chapter", g.run_twists().is_empty())
	g.room = 6
	expect("it is listed once its chapter is reached", g.run_twists() == [t2])
	g.rest_now()
	expect("a rest inside the chapter adds nothing", g.twist_log.size() == 1)
	g.room = 10
	g.rest_now()
	g.room = 11
	expect("two chapters, two twists, in order", g.run_twists() == [t2, g.twist] and g.twist != t2)
	g.relics = [1, 5]
	g.score = 4321
	g.give_up()
	g.frame(.016)
	g.frame(.4)
	expect("the result draws them beside the relics", g.mode == "lost")
	g.relics = []
	g.frame(.016)
	expect("and alone, named", g.mode == "lost")
	g.start({})
	expect("a new run clears the list", g.twist_log.is_empty())
	drop(g)


## QA pass over tonight's merges: things that only break when two features meet.
func _qa() -> void:
	clear()
	# Mastery Lv 5 gives the dump truck a fourth block; the pile drawing had spots for three, so the draw stopped
	# part way with a script error and left the pen one save deep.
	var g := _hero_at(7)
	var most := 0
	for xp in [0, 450, 2250]:
		g.mastery[7] = xp
		most = maxi(most, g.pile_blocks())
	expect("every block of a mastered dump truck pile has a spot and a colour", g.PILE_SPOTS.size() >= most and g.PILE_INK.size() >= most)
	g.mastery[7] = 2250
	g.dash = Core.Dash.new()
	g._land()
	g.piles[-1].age = 1.0
	var depth: int = g.pen._depth if "_depth" in g.pen else 0
	g.draw_piles()
	var after: int = g.pen._depth if "_depth" in g.pen else 0
	expect("a pile of %d blocks draws whole" % g.piles[-1].n, g.piles[-1].n == most and after == depth)
	drop(g)
	# A revive gave 3 hearts even when 유리 몸 or greed had left a cap of 2.
	g = _hero_at(0)
	g.mode = "pick"
	g.back = "play"
	g.choices = [g.RELIC + g.RELIC_GLASS]
	g.take(g.RELIC + g.RELIC_GLASS)
	g.levels[18] = 2
	g.cap = maxi(2, g.cap - 2)
	g.hp = 0
	g.mode = "revive"
	g.bank = 999
	g.revive()
	expect("a revive with a cap of 2 fills it and goes no further", g.cap == 2 and g.hp == 2 and g.mode == "play")
	drop(g)
	g = _hero_at(5)
	g.hp = 0
	g.mode = "revive"
	g.bank = 999
	g.revive()
	expect("a revive still gives 3 hearts with room for them", g.hp == 3)
	drop(g)
	# The floors that keep a hero playable: at least one dash and two hearts, whatever is stacked.
	var worst_slots := 99
	var worst_cap := 99
	for who in 8:
		for daily in ["", "glass"]:
			g = fresh()
			g.hero = who
			var kit := {}
			if daily:
				var d: Dictionary = g.daily_of(test_day())
				d.rule = daily
				d.start = 6
				kit = {"daily": d}
			g.start(kit)
			g.first = false
			for k in 2:
				g.mode = "pick"
				g.back = "play"
				g.stock = 1
				g.choices = [18]
				g.take(18)
			for i in [g.RELIC_BEAT, g.RELIC_GLASS, g.RELIC_HEART]:
				g.mode = "pick"
				g.back = "play"
				g.choices = [g.RELIC + i]
				g.take(g.RELIC + i)
			g.twist = _twist_id(g, "quick")
			g.twist_ch = (g.room - 1) / g.CHAPTER_WAVES + 1
			g.fresh()
			worst_slots = mini(worst_slots, g.slots())
			worst_cap = mini(worst_cap, g.cap)
			if g.hp < 1 or g.hp > g.cap or g.charges > g.slots():
				worst_cap = -1
			drop(g)
	expect("박자 돌진 with 짧은 충전 still leaves a dash on every hero", worst_slots >= 1)
	expect("유리 몸, greed and a 3 heart day still leave 2 hearts", worst_cap >= 2)
	# 질풍 no longer moves the dash count or the charge: the workshop and the twist do.
	g = _hero_at(1)
	g.talents[1] = 5
	g.talents[6] = 1
	g.twist = _twist_id(g, "quick")
	g.twist_ch = 1
	g.fresh()
	var now_slots: int = g.slots()
	var now_wait: float = g.delay()
	g.levels[7] = 3
	expect("질풍 leaves the dashes and the charge alone", g.slots() == now_slots and is_equal_approx(g.delay(), now_wait) and now_slots == g.slots_now(1))
	expect("and the workshop charge and the twist both apply", is_equal_approx(now_wait, g.BASE_COOLDOWN[1] * (1 - 5 * g.TALENT_CHARGE) * g.TWIST_QUICK))
	drop(g)
	# A cloud merge kept the newer side whole, so workshop levels bought on the other side were lost.
	var online: Script = load("res://src/online.gd")
	var merged: Dictionary = online.merge({"bank": 10, "talents": {"heart": 2, "xp": 1, "coin": "x"}}, {"bank": 40, "talents": {"heart": 0, "xp": 3, "reach": 1}}, true, true)
	expect("a cloud merge keeps each workshop talent at its higher level", merged.talents.heart == 2 and merged.talents.xp == 3 and merged.talents.reach == 1 and merged.bank == 40)
	merged = online.merge({"talents": {"charge": 4}}, {"bank": 5}, true, false)
	expect("and a side without talents keeps the other side's", merged.talents.charge == 4)


## Frames of dt seconds, enough for a hint on screen to run out.
func _wait(g: Node2D, n: int, dt := .1) -> void:
	for i in n:
		g.frame(dt)


## A pick screen of these cards over a quiet run.
func _pick_of(g: Node2D, cards: Array, rare: Array = []) -> void:
	g.back = "play"
	g.mode = "pick"
	g.choices = cards
	g.rares = rare
	g.reveal = g.ui_time - 1
	g.frame(.016)


## First-time hints: each shows once per save and only draws, the save field round-trips, old and broken saves read
## safely, the dots on the workshop and shop buttons, and the replay bot walks through a hint.
func _hints() -> void:
	clear()
	var old := "{\"bank\":500,\"owned\":[0,1,3],\"hero\":0,\"best\":6,\"high\":900,\"plays\":1}"
	put(SAVE, old)
	var g := fresh()
	expect("an old save has seen no hint", g.hints_seen.is_empty() and g.work_seen.is_empty() and g.bank == 500)
	expect("and the heroes it owns are not news", g.shop_seen == ["h1", "h3"])
	# Hints only draw: the same boon pick with and without its hint keeps rules, clock and taps alike.
	g.begin_run()
	g.frame(.016)
	expect("the start boons show their hint", g.hint_on.get("id") == "boon" and g.hints_seen == ["boon"] and g.mode == "pick")
	var with_hint := [g.rolls, g.clock, g.choices.duplicate(), g.buttons.size(), g.mode, g.time]
	var file: Variant = g.read_json(SAVE)
	expect("the hint is in the save at once", file.hints.seen == ["boon"] and file.plays == 2)
	drop(g)
	put(SAVE, old.replace("}", ",\"hints\":{\"seen\":[\"boon\"]}}"))
	g = fresh()
	g.begin_run()
	g.frame(.016)
	expect("a hint seen before stays away", g.hint_on.is_empty() and g.hints_seen == ["boon"])
	expect("with or without a hint the rules, clock and taps match", [g.rolls, g.clock, g.choices.duplicate(), g.buttons.size(), g.mode, g.time] == with_hint)
	drop(g)
	# The replay bot picks through a boon screen with its hint up.
	put(SAVE, old)
	g = fresh()
	g.begin_run()
	for i in 100:
		g._auto(i)
		g.frame(.016)
	expect("the bot is never held by a hint", g.hints_seen.has("boon") and g.mode == "play")
	drop(g)
	# Card picks: rare, evolution (first when both are up), relics. One hint at a time.
	g = _at(8)
	_pick_of(g, [1, 2, 3], [1])
	expect("the first rare card shows its hint", g.hint_on.get("id") == "rare")
	_pick_of(g, [g.EVO, 2, 3], [2])
	expect("a new hint waits for the one on screen", g.hint_on.get("id") == "rare" and not g.hints_seen.has("evo"))
	_wait(g, 50)
	_pick_of(g, [g.EVO, 2, 3], [2])
	expect("then the evolution card shows its own", g.hint_on.get("id") == "evo")
	_wait(g, 50)
	_pick_of(g, [g.RELIC, g.RELIC + 1, g.RELIC + 2])
	expect("the first relic pick points at the cost line", g.hint_on.get("id") == "treasure")
	_wait(g, 50)
	_pick_of(g, [1, 2, 3], [1])
	expect("a hint that ran out does not come back", g.hint_on.get("id") == "treasure" and g.hint_on.shown >= g.HINT_TIME)
	# A hint's time runs only while it is drawn.
	g.hint_on = {}
	g.hints_seen.erase("rare")
	_pick_of(g, [1, 2, 3], [1])
	g.mode = "play"
	_wait(g, 30)
	_pick_of(g, [1, 2, 3], [1])
	expect("time off screen does not count", g.hint_on.get("id") == "rare" and g.hint_on.shown < 1.0)
	drop(g)
	# The twist banner and the fight under a twist.
	g = _twist_at("gold", 6)
	g.room = 5
	g.mode = "rest"
	g.rest = 1.0
	g.frame(.016)
	expect("the twist banner plays its call once and shows the hint", g.twist_heard.wave == 6 and g.hint_on.get("id") == "twist")
	var heard: float = g.twist_heard.at
	g.frame(.016)
	expect("while it stays up the call is not played again", g.twist_heard.wave == 6 and g.twist_heard.at > heard)
	_wait(g, 60)
	expect("the twist hint keeps to its time", g.hint_on.shown >= 5.0)
	drop(g)
	# The first star.
	g = _at(3)
	g.mode = "play"
	g.spawn_left = 1
	g.spawn_timer = 9.0
	g.earn_star(1, 2)
	g.frame(.016)
	expect("the first star shows its hint", g.hint_on.get("id") == "star" and g.star_notes.size() == 1)
	g.earn_star(1, 0)
	g.hint_on = {}
	g.frame(.016)
	expect("the next star does not", g.hint_on.is_empty())
	drop(g)
	# Hero mastery: the first level-up on the result.
	g = _at(3)
	g.hero_shards[g.hero] = 4
	g.give_up()
	_wait(g, 25)
	expect("the first full shard bar says so on the result, with no second note", g.mode == "lost" and g.run_mastery.has("up_at") and g.hint_on.get("id") != "level" and g.hero_shards[g.hero] >= 5 and g.mastery_level() == 1)
	g._mastery_panel(640)
	expect("the shard hint shows in the shop panel instead", g.hint_on.get("id") == "level")
	drop(g)
	# The workshop: a hint the first time a level is in reach, and a dot only for a level not looked at.
	g = fresh()
	g.go_home()
	g.frame(.016)
	expect("the workshop hint shows once coins are enough", g.hint_on.get("id") == "work" and g.talent_ready())
	expect("the workshop has news", g.unseen(g.work_keys(), g.work_seen))
	g.open_workshop()
	g.frame(.016)
	expect("a visit makes it old news", not g.unseen(g.work_keys(), g.work_seen) and g.work_seen.has("coin1"))
	g.ui_time += 1
	g.buy_talent(3)
	expect("a new level in reach is news again", g.unseen(g.work_keys(), g.work_seen) and not g.work_seen.has("coin2"))
	g.bank = 0
	expect("no dot without coins", not g.unseen(g.work_keys(), g.work_seen))
	g.bank = 500
	g.save()
	# The shop: heroes on one tab, trails on the other.
	g.go_home()
	g.frame(.016)
	expect("the shop has news: two heroes and the trails", g.unseen(g.shop_keys(0), g.shop_seen) and g.unseen(g.shop_keys(1), g.shop_seen))
	g.shop_tab = 0
	g.open_shop()
	g.frame(.016)
	expect("the hero tab seen, the trail tab still new", not g.unseen(g.shop_keys(0), g.shop_seen) and g.unseen(g.shop_keys(1), g.shop_seen))
	g._shop_show(1)
	g.frame(.016)
	expect("then nothing new in the shop", not g.unseen(g.shop_keys(0) + g.shop_keys(1), g.shop_seen))
	g.owned.append(2)
	expect("a hero from the capsule is news", g.unseen(g.shop_keys(0), g.shop_seen))
	g.owned.erase(2)
	drop(g)
	# Every hint once per save: all eight seen, kept through a restart, and none starts again.
	g = fresh()
	expect("all eight hints were seen once", g.hints_seen.size() == 8 and g.HINT_IDS.all(func(id: String) -> bool: return g.hints_seen.count(id) == 1))
	expect("the looked-at lists survive a restart", g.work_seen.has("coin1") and g.shop_seen.has("t1") and g.shop_seen.has("h5"))
	expect("no hint starts again", g.HINT_IDS.all(func(id: String) -> bool: return not g.hint_up(id)) and g.hint_on.is_empty())
	# A hint writes only its lists: the run in memory is not saved with it.
	g.bank = 4321
	g.hints_seen.erase("star")
	g.hint_up("star")
	file = g.read_json(SAVE)
	expect("a hint saves its lists and nothing else", file.bank == 500 and file.hints.seen.has("star"))
	g.save()
	file = g.read_json(SAVE)
	expect("a full save keeps them too", file.bank == 4321 and file.hints.seen.size() == 8 and file.hints.work.has("coin1"))
	drop(g)
	# Broken hint fields.
	put(SAVE, "{\"owned\":[0,4],\"hints\":{\"seen\":[5,\"boon\",\"nope\",\"boon\",null],\"work\":\"x\",\"shop\":[null,\"h3\",3.5,\"h3\"]}}")
	g = fresh()
	expect("broken hint lists read safely", g.hints_seen == ["boon"] and g.work_seen.is_empty() and g.shop_seen == ["h3"])
	drop(g)
	put(SAVE, "{\"owned\":[0,4],\"hints\":\"x\"}")
	g = fresh()
	expect("a broken hints field reads like an old save", g.hints_seen.is_empty() and g.shop_seen == ["h4"])
	drop(g)
	var long := []
	for i in 200:
		long.append("k%d" % i)
	put(SAVE, JSON.stringify({"hints": {"seen": ["star"], "work": long, "shop": ["a".repeat(40)]}}))
	g = fresh()
	expect("long or huge lists are cut", g.work_seen.size() == 80 and g.shop_seen.is_empty() and g.hints_seen == ["star"])
	drop(g)
	# Cloud merge keeps what either side has seen.
	var m: Dictionary = load("res://src/online.gd").merge({"hints": {"seen": ["boon"], "shop": ["h1"]}}, {"hints": {"seen": ["star", "boon"], "work": ["coin1"]}, "bank": 3}, true, false)
	expect("a merge keeps hints seen on either side", m.hints.seen.size() == 2 and m.hints.seen.has("boon") and m.hints.seen.has("star") and m.hints.shop == ["h1"] and m.hints.work == ["coin1"])
	clear()


## Pictures read ahead: with threads a sheet is read beside the game and put in place a few frames later; without
## them (the web) it is read whole on a quiet frame. Distance field glyphs are made one a frame. Runs first, while the
## big sheets are not in memory yet.
func _hitch() -> void:
	clear()
	var g := _hero_at(0)
	var free_sheets := []
	for id: String in g.BIG_FOES + g.MOBS.values():
		if not g.mob_sheets.has(id) and not free_sheets.has(id) and not ResourceLoader.has_cached("res://art/foes/%s.webp" % id):
			free_sheets.append(id)
	expect("there are sheets not in memory to read (%d)" % free_sheets.size(), free_sheets.size() >= 5)
	if free_sheets.size() < 5:
		drop(g)
		return
	g.warm_queued = true
	g.foes.clear()
	g.corpses.clear()
	# With threads, on a pick screen.
	var id: String = free_sheets[0]
	g.load_threads = true
	g.mode = "pick"
	g.warm_mode = "pick"
	g.reveal = g.ui_time
	expect("a sheet not in memory is read by its job", g._warm_paths("mob:" + id) == ["res://art/foes/%s.webp" % id])
	g.warm_list.assign(["mob:" + id, "foes/" + id])
	g.warm_step()
	expect("with threads the frame that asks for a sheet goes on without it", g.warm_job == "mob:" + id and not g.mob_sheets.has(id) and g.warming("mob:" + id))
	for i in 600:
		if g.mob_sheets.has(id):
			break
		OS.delay_msec(5)
		g.warm_step()
	expect("and puts it in place once it is read", g.mob_sheets.has(id) and g.warm_job == "" and g.warm_list == ["foes/" + id])
	for i in 600:
		if g.toons.has("foes/" + id):
			break
		OS.delay_msec(5)
		g.warm_step()
	expect("its light comes the same way", g.toons.has("foes/" + id) and g.warm_list.is_empty() and g._warm_held.is_empty())
	# A read still going when the run ends is let go of.
	id = free_sheets[1]
	g.warm_list.assign(["mob:" + id])
	g.warm_step()
	g.mode = "home"
	g.fight_sheets = true
	g.warm_step()
	g.warm_step()
	expect("a read cut off by the lobby is marked to be let go", g.warm_job == "-" or not g.mob_sheets.has(id))
	for i in 600:
		if g.warm_job == "":
			break
		OS.delay_msec(5)
		g.warm_step()
	expect("and is not kept", not g.mob_sheets.has(id) and g._warm_held.is_empty())
	# Without threads, in the rest: not while aiming or dashing, unless the rest is nearly over.
	g.load_threads = false
	g.warm_queued = true
	g.warm_list.clear()
	g.mode = "rest"
	g.warm_mode = "rest"
	g.room = 3
	g.rest = 1.0
	g.drag = Core.Drag.new()
	id = free_sheets[2]
	g.warm_list.assign(["mob:" + id, "foes/" + id])
	g.warm_step()
	expect("without threads nothing is read while the player aims in the rest", not g.mob_sheets.has(id) and g.warm_list[0] == "mob:" + id)
	g.drag = null
	g.dash = Core.Dash.new()
	g.warm_step()
	expect("or while the hero dashes", not g.mob_sheets.has(id) and g.warm_list[0] == "mob:" + id)
	g.dash = null
	g.warm_step()
	expect("but on the next quiet frame", g.mob_sheets.has(id) and g.warm_list == ["foes/" + id])
	id = free_sheets[3]
	g.drag = Core.Drag.new()
	g.rest = .3
	g.warm_list.assign(["mob:" + id])
	g.warm_step()
	expect("aiming holds it even near the end of the rest (the rest waits for the aim too)", not g.mob_sheets.has(id))
	g.drag = null
	g.dash = Core.Dash.new()
	g.warm_step()
	expect("near the end of the rest a dash no longer holds it, so the wave does not read it", g.mob_sheets.has(id))
	g.dash = null
	# Without threads, on a pick screen: once its cards are in.
	id = free_sheets[4]
	g.mode = "pick"
	g.warm_mode = "pick"
	g.reveal = g.ui_time
	g.warm_list.assign(["mob:" + id])
	g.warm_step()
	expect("not while the pick cards come in", not g.mob_sheets.has(id))
	g.reveal = g.ui_time - 1
	g.warm_step()
	expect("but after", g.mob_sheets.has(id))
	# The rest lets the fight's old sheets go once, not every frame: a lobby sheet read in the rest (the pause screen
	# draws the big toy) stays until the next rest.
	g.warm_list.clear()
	g.foes.clear()
	g.corpses.clear()
	g.morph = {}
	g.mode = "rest"
	g.warm_mode = "rest"
	g.room = 4
	g.released_for = -1
	var big_id: String = g.CAST[g.hero][1]
	g.toy_sheet(big_id, true)
	g.warm_step()
	var big_key: String = g.toy_art(big_id) + "_menu"
	expect("the rest lets the menu sheet go", not g.toy_sheets.has(big_key) and g.released_for == 5)
	g.toy_sheet(big_id, true)
	g.warm_step()
	g.warm_step()
	expect("once: a menu sheet read again in the same rest stays", g.toy_sheets.has(big_key))
	g.room = 5
	g.warm_step()
	expect("the next rest lets it go again", not g.toy_sheets.has(big_key) and g.released_for == 6)
	# Ordinary enemies: the twins come only on their own wave, so their sheet goes after it; every type a later wave
	# can bring (any newcomer so far, see _special_spawn) stays, and the plain three always do.
	var twin_wave := -1
	for wave: int in g.INTRO:
		if g.INTRO[wave] == 12:
			twin_wave = wave
	expect("the twins' wave reads their sheet", g.wave_types(twin_wave + 1).has(12) and not g.wave_types(twin_wave + 2).has(12))
	expect("a later wave still reads every other newcomer", g.INTRO.keys().all(func(w: int) -> bool:
		return g.INTRO[w] == 12 or g.wave_types(30).has(g.INTRO[w])))
	var yoyo: String = g._type_sheets(12)[0]
	var croc: String = g._type_sheets(g.INTRO[9])[0]
	g.mob_sheet(yoyo)
	g.mob_sheet(croc)
	g.mob_sheet("teeth")
	g.foes.clear()
	g.corpses.clear()
	g.release_for(twin_wave + 1)
	expect("the rest before the twins' wave keeps their sheet", g.mob_sheets.has(yoyo))
	g.release_for(twin_wave + 2)
	expect("the rest after it lets it go, and keeps the others", not g.mob_sheets.has(yoyo) and not g.toons.has("foes/" + yoyo) and g.mob_sheets.has(croc) and g.mob_sheets.has("teeth"))
	# Glyphs: one a frame, each once, the pick, chest, merchant, revive and pause titles too.
	g.warm_queued = false
	g.warm_list.clear()
	g.mode = "home"
	g.warm_mode = "home"
	g.fight_sheets = false
	g.warm_step()
	var glyphs: Array = g.warm_list.filter(func(job: String) -> bool: return job.begins_with("glyphs:"))
	var letters := {}
	for part: String in g.BIG_GLYPHS:
		for c in part:
			letters[c] = true
	expect("every big glyph is its own job, once", glyphs.size() == letters.size() and glyphs.all(func(job: String) -> bool: return job.length() == 8))
	var titles := ["강화 선택", "유물 하나 고르기", "보물 상자 하나 열기", "떠돌이 상인", "다시 일어날까요?", "잠시 멈춤", "탐험 종료", "이번 판 보너스", "점"]
	expect("the fight's big titles are warmed", titles.all(func(t: String) -> bool:
		return Array(t.replace(" ", "").split("")).all(func(c: String) -> bool: return letters.has(c))))
	drop(g)


## Balance pass (night-balance): every number the bot probe moved, pinned to what the cards and lines say.
## The older _balance() above holds the wave curve; this one is the hero, card and relic tuning.
func _balance_pass() -> void:
	clear()
	# 박자 돌진 never leaves fewer than two dashes. A three-dash hero still gives one up.
	var kept := []
	for who in [0, 3]:
		var h := _hero_at(who)
		var before: int = h.slots()
		_give(h, h.RELIC_BEAT)
		kept.append([before, h.slots()])
		h.talents[6] = 1
		kept.append(h.slots())
		drop(h)
	expect("박자 돌진 leaves a two-dash hero two and takes one from a three-dash hero", kept == [[2, 2], 2, [3, 2], 3])
	var g := fresh()
	expect("its card names the floor", g.RELIC_INFO[g.RELIC_BEAT][2] == "돌진 -1회, 최소 %d회" % g.RELIC_BEAT_FLOOR)
	expect("유리 몸's card names the one heart it takes", g.RELIC_INFO[g.RELIC_GLASS][2] == "최대 하트 -%d칸" % g.RELIC_GLASS_HEARTS and g.RELIC_GLASS_HEARTS == 1)
	# Levels cost the same up to 20, then one XP more each.
	var needs := []
	for r in [0, 5, 10, 20, 21, 30]:
		g.rank = r
		needs.append(g.need())
	expect("levels cost the same up to level 20, then one XP more each", needs == [4, 14, 24, 24, 25, 34])
	drop(g)
	# The bear: a heart every 30 kills, and its line says so.
	g = _hero_at(1)
	expect("the bear's heart comes every 30 kills, as its line says", g.bear_every() == 30 and g.CAST[1][3].contains("%d명" % g.bear_every()))
	g.kills = 29
	var dropped: Array = []
	for n in 2:
		g.items.clear()
		var e := _foe(g, 210, 300, 1)
		g.harm(e, 5, g.p, true)
		dropped.append(g.items.filter(func(o: Core.Item) -> bool: return o.value == 1).size())
	expect("the 30th kill drops the heart and the 31st does not", g.kills == 31 and dropped[0] == 1 and dropped[1] == 0)
	drop(g)
	# The golem's lightning jumps to three foes.
	g = _hero_at(3)
	var hit := _foe(g, 210, 300, 3)
	var near := []
	for i in 4:
		near.append(_foe(g, 150 + i * 40, 380, 3))
	g.dash = Core.Dash.new()
	g.dash.contacts = 1
	g.hero_hit(hit)
	var struck := near.filter(func(e: Core.Foe) -> bool: return e.h < 3).size()
	expect("the golem's lightning jumps to 3 foes, as its line says", struck == 3 and g.CAST[3][3].contains("%d명" % g.zap_count()))
	g.hero_lv[3] = 10
	expect("and to 4 at mastery 10", g.zap_count() == 4 and g.MASTERY_SKILL[3][1].contains("4명"))
	drop(g)
	# The plane's mastery 5 now pays on the 3rd hit.
	g = _hero_at(2)
	g.hero_lv[2] = 5
	var five: Array = range(1, 10).filter(func(i: int) -> bool: return g.refill_hit(i))
	expect("a plane at mastery 5 gets its dash back on the 3rd hit", five == [3] and g.MASTERY_SKILL[2][0].begins_with("3번"))
	drop(g)
	# The dump truck charges a little quicker (was 1.45). The elephant stays at 1.25: 1.3 and 1.35 did not move it in the probe.
	g = _hero_at(7)
	var truck: float = g.delay()
	drop(g)
	g = _hero_at(5)
	expect("the dump truck charges in 1.35 s and the elephant still in 1.25 s", is_equal_approx(truck, 1.35) and is_equal_approx(g.delay(), 1.25))
	drop(g)
	# The workshop charge: 3% a level off the hero's own time.
	g = _hero_at(0)
	var gale := true
	for l in 9:
		g.talents[1] = l
		gale = gale and is_equal_approx(g.delay(), 1.45 * (1 - .03 * l))
	expect("the workshop charge trims 3% a level", gale)
	g.talents[1] = 0
	# 강타 no longer costs reach or adds damage: it quakes instead.
	g.levels[5] = 2
	expect("강타 keeps the full reach and the plain damage", is_equal_approx(g.reach(), g.BASE_REACH) and g.base_damage() == 1 + g.rank / 6)
	g.levels[5] = 0
	drop(g)
	_meta()
	clear()


## night-meta: the stat cards now add attacks you can see. Each one is checked against its card.
func _meta() -> void:
	# 질풍: a gust where the dash sets off hits and pushes back what is close, not what is far.
	var g := _hero_at(0)
	g.levels[7] = 1
	var near := _foe(g, 260, 600, 10)
	var far := _foe(g, 210, 300, 10)
	var near_x: float = near.x
	g._gust()
	for i in 20:
		g._step_foe(near, .016, false)
	var card: Array = g._aug_stats(7)
	expect("질풍's gust hits 1 and shoves the close foe, the far one is untouched", near.h == 9 and near.x > near_x + 20 and far.h == 10)
	expect("and its card shows the gust range and damage", card[0][2] == "%d" % g.GUST_R[2] and card[1][2] == "1")
	g.levels[7] = g.LIMIT[7] - 1
	var top_card: Array = g._aug_stats(7)
	g.levels[7] = g.LIMIT[7]
	g._gust()
	expect("at the top level the gust hits 2, as the card before it says", near.h == 7 and top_card[1][2] == "2")
	g.levels[7] = 0
	g.foes.clear()
	# 강타: the first foe struck sends a quake to those around it, once a dash.
	g.levels[5] = 2
	var a := _foe(g, 210, 300, 30)
	var b := _foe(g, 270, 300, 10)
	var c := _foe(g, 210, 520, 10)
	g.dash = Core.Dash.new()
	g._contact(_seg(150, 300, 210 - 40, 300, "enemy", a))
	var first_b: int = b.h
	g._contact(_seg(150, 300, 210 - 40, 300, "enemy", a))
	expect("강타 quakes for its level around the first foe struck, once a dash", first_b == 8 and b.h == 8 and c.h == 10)
	expect("and its card shows the range and damage", g._aug_stats(5)[0][1] == "%d" % g.HAMMER_R[2] and g._aug_stats(5)[1][2] == "3")
	g.levels[5] = 0
	g.foes.clear()
	g.dash = null
	# 도탄: a wall bounce sends a shockwave.
	g.levels[0] = 3
	a = _foe(g, 250, 600, 10)
	b = _foe(g, 210, 300, 10)
	var wall := _seg(210, 500, 210, 600)
	wall.wall = true
	wall.nx = 0
	wall.ny = -1
	g.dash = Core.Dash.new()
	g._bounce(wall)
	expect("도탄 sends a shockwave from the wall for its damage", a.h == 10 - g.wall_damage() and g.wall_damage() == 2 and b.h == 10)
	expect("and its card shows range and damage", g._aug_stats(0)[0][1] == "%d" % g.WALL_R[3] and g._aug_stats(0)[1][2] == "2")
	g.levels[0] = 0
	g.foes.clear()
	# 완벽한 일격: a perfect dash fires stars that hit like a dash, no refill bonus.
	g.levels[13] = 1
	a = _foe(g, 210, 300, 1)
	b = _foe(g, 300, 300, 1)
	c = _foe(g, 120, 300, 1)
	var d := _foe(g, 210, 200, 30)
	g.dash = Core.Dash.new()
	g.dash.kos = 3
	g.shots.clear()
	g.charges = 0
	g.refill = 0
	g.finish_dash()
	var stars: Array = g.shots.filter(func(o) -> bool: return o.own and o.magic and o.power == g.base_damage())
	expect("완벽한 일격 fires 4 stars on a perfect dash and keeps the plain refill", stars.size() == g.PERFECT_STARS and is_equal_approx(g.refill, g.delay() * .18))
	g.dash = Core.Dash.new()
	g.shots.clear()
	g.finish_dash()
	expect("an ordinary dash fires none", g.shots.is_empty())
	g.levels[13] = 0
	drop(g)
	# Every card in the pool now adds an attack: the old stat cards are not dash or charge any more.
	g = fresh()
	g.start({})
	var lines := true
	for k in [0, 5, 7, 13, 20]:
		lines = lines and not g.AUG_LINES[k].contains("충전") and not g.AUG_LINES[k].contains("돌진을 더")
	expect("the reworked cards say what they fire", lines and g.LIMIT[5] == 3 and g.LIMIT[7] == 3)
	# Enemy life: as before up to wave 9, then FOE_TOUGH more a wave on top.
	g.room = 9
	var early: int = g.foe_life(1)
	g.room = 20
	var late: int = g.foe_life(1)
	var soft: int = g.foe_life(11)
	expect("enemy life is as before to wave 9, then grows a share every wave", early == 2 and late == roundi(5 * (1 + g.FOE_TOUGH * 11)) and soft == roundi(2 * (1 + g.FOE_TOUGH * 11)))
	drop(g)


## Hero skills: the gauge fills from dash hits, the button fires once, and each hero's skill does what its line says.
func _skills() -> void:
	expect("every hero has a skill with a name and a line with a real number", Core.SKILLS.size() == Core.CAST.size() and Core.SKILLS.all(func(s: Array) -> bool: return s[0] != "" and RegEx.create_from_string("[0-9]").search(s[1]) != null and s[2] > 0))
	var g := _hero_at(4)
	expect("a run starts with an empty gauge", g.gauge == 0 and not g.skill_ready())
	g.skill_gain(3)
	g.use_skill()
	expect("a gauge not yet full does nothing", g.gauge == 3 and g.skill_uses == 0)
	var e := _foe(g, 270, 600, 3)
	g.dash = Core.Dash.new()
	var seg := Core.Seg.new()
	seg.a = Core.Pt.new(200, 600)
	seg.b = Core.Pt.new(270, 600)
	seg.d = 70
	seg.nx = 1
	seg.foe = e
	seg.kind = "enemy"
	g._contact(seg)
	expect("a dash hit fills 1 point", g.gauge == 4)
	g.dash = null
	g.skill_gain(99)
	expect("the gauge stops at full", g.gauge == g.skill_need() and g.skill_ready())
	g.mode = "rest"
	g.use_skill()
	expect("not between waves", g.skill_uses == 0)
	g.mode = "play"
	g.dash = Core.Dash.new()
	g.use_skill()
	expect("not mid-dash", g.skill_uses == 0)
	g.dash = null
	drop(g)
	# Dinosaur: the big stomp hurts and throws what is in reach, and leaves the rest.
	g = _hero_at(4)
	var near := _foe(g, 300, 600, 5)
	var far := _foe(g, 210, 380, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("대지 쿵: %d damage in reach %d, thrown, the far foe untouched, the gauge empty" % [g.QUAKE_HIT, g.QUAKE_R], near.h == 5 - g.QUAKE_HIT and near.slide.x > 0 and far.h == 5 and g.gauge == 0 and g.skill_uses == 1)
	drop(g)
	# Bear: the close foes are pulled in, then the slam hits them.
	g = _hero_at(1)
	var out := _foe(g, 370, 600, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("모아 쿵 pulls a foe in", out.slide.x < 0)
	for i in 30:
		g._step_foe(out, .016, false)
		g._skill_step(.016)
	expect("and slams it for %d once the pull is over" % g.HUG_HIT, out.h == 5 - g.HUG_HIT and out.x < 290 and g.bombs.is_empty())
	drop(g)
	# Duck: the next dash carries the splash; it goes off where the dash lands.
	g = _hero_at(0)
	var wet := _foe(g, 260, 600, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("물보라 arms the next dash", g.armed and g.gauge == 0 and not g.skill_ready())
	g.skill_gain(5)
	expect("an armed skill does not fill", g.gauge == 0)
	g._skill_land()
	expect("the landing splash costs %d and disarms" % g.SPLASH_HIT, wet.h == 5 - g.SPLASH_HIT and not g.armed)
	drop(g)
	# Plane: a dash back now, and bombs along the next dash.
	g = _hero_at(2)
	g.charges = 0
	var under := _foe(g, 210, 560, 7)
	g.skill_gain(99)
	g.use_skill()
	expect("폭격 비행 gives a dash back and arms", g.charges == 1 and g.armed)
	g.p = Core.Pt.new(210, 560)
	g._skill_trail(g.BOMB_GAP * 2 + 1)
	g._skill_land()
	expect("a bomb every %d px and one where it lands" % g.BOMB_GAP, g.bombs.size() == 3 and not g.armed)
	for i in 30:
		g._skill_step(.016)
	expect("each bomb hurts %d" % g.BOMB_HIT, under.h == 7 - 3 * g.BOMB_HIT and g.bombs.is_empty())
	drop(g)
	# Golem: the lightning runs through the nearest foes in turn, CHAIN_FOES of them.
	g = _hero_at(3)
	var row: Array[Core.Foe] = []
	for i in g.CHAIN_FOES + 1:
		row.append(_foe(g, 210, 520 - i * 70, 5))
	g.skill_gain(99)
	g.use_skill()
	expect("번개 사슬 hits %d foes for %d and stops" % [g.CHAIN_FOES, g.CHAIN_HIT], row.slice(0, g.CHAIN_FOES).all(func(o: Core.Foe) -> bool: return o.h == 5 - g.CHAIN_HIT) and row[-1].h == 5)
	drop(g)
	# Elephant: a jet towards the nearest foe hurts what is in its lane and washes enemy shots in it away.
	g = _hero_at(5)
	var front := _foe(g, 210, 480, 5)
	var back := _foe(g, 210, 300, 5)
	var side := _foe(g, 330, 600, 5)
	side.x = 360
	var bullet: Core.Shot = g._shot(Core.Pt.new(210, 400), PI / 2, 100, front)
	var other: Core.Shot = g._shot(Core.Pt.new(60, 300), PI / 2, 100, front)
	g.skill_gain(99)
	g.use_skill()
	expect("물줄기 hurts the lane for %d and leaves the side alone" % g.JET_HIT, front.h == 5 - g.JET_HIT and back.h == 5 - g.JET_HIT and side.h == 5)
	expect("and washes the shots in the lane away", not g.shots.has(bullet) and g.shots.has(other))
	drop(g)
	# Soldier: a volley of homing shots.
	g = _hero_at(6)
	_foe(g, 210, 400, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("일제 사격 fires %d homing shots" % g.SALVO, g.shots.filter(func(o: Core.Shot) -> bool: return o.own and o.magic).size() == g.SALVO)
	drop(g)
	# Truck: blocks fall on the close foes and a big pile is left.
	g = _hero_at(7)
	var hit := _foe(g, 300, 600, 5)
	var away := _foe(g, 210, 300, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("와르르 drops a block on each foe in reach and leaves %d blocks" % g.RAIN_PILE, g.bombs.size() == 1 and g.piles.size() == 1 and g.piles[0].n == g.RAIN_PILE)
	for i in 30:
		g._skill_step(.016)
	expect("each block costs %d" % g.RAIN_HIT, hit.h == 5 - g.RAIN_HIT and away.h == 5)
	g.start({})
	expect("a new run empties the gauge and the skill state", g.gauge == 0 and not g.armed and g.bombs.is_empty() and g.skill_uses == 0)
	drop(g)


## A dash contact with foe e, as a dash makes it.
func _touch(g: Node2D, e: Core.Foe) -> void:
	if not g.dash:
		g.dash = Core.Dash.new()
	var seg := Core.Seg.new()
	seg.a = Core.Pt.new(g.p.x, g.p.y)
	seg.b = Core.Pt.new(e.x, e.y)
	seg.d = maxf(1, Core.span(seg.a, seg.b))
	seg.nx = (e.x - g.p.x) / seg.d
	seg.ny = (e.y - g.p.y) / seg.d
	seg.foe = e
	seg.kind = "enemy"
	g._contact(seg)


## The seven later heroes (8-14): grades, passives, skills and the stand-in pictures.
func _heroes2() -> void:
	var Cap := preload("res://src/capsule.gd")
	var n: int = Core.CAST.size()
	expect("15 heroes, every table has one entry each", n == 15 and Core.BASE_SLOTS.size() == n and Core.BASE_COOLDOWN.size() == n and Core.SKILLS.size() == n
		and Core.SKILL_INK.size() == n and Core.MASTERY_SKILL.size() == n and Core.MASTERY_SKILL.all(func(m: Array) -> bool: return m.size() == 2))
	expect("the first eight keep their numbers", Core.BASE_SLOTS.slice(0, 8) == [2, 2, 2, 3, 3, 2, 2, 2] and Core.BASE_COOLDOWN.slice(0, 8) == [1.45, 1.25, 1.35, 1.55, 1.55, 1.25, 1.35, 1.35]
		and Core.CAST.slice(0, 8).map(func(c: Array) -> String: return c[1]) == ["duck", "bear", "plane", "robot", "dino", "elephant", "soldier", "truck"])
	expect("every new hero has its own power number", range(8, n).all(func(i: int) -> bool: return Core.CAST[i][4] == i))
	_grades()
	var g := fresh()
	g.open_shop()
	var seen := []
	var pages_ok := true
	for k in 3:
		g.shop_grade = k
		var page: Array = g.shop_page()
		pages_ok = pages_ok and page.size() <= 8 and page.all(func(i: int) -> bool: return Cap.grade_of_hero(i) == k)
		seen += page
	seen.sort()
	expect("the shop's three grade pages hold every hero once, eight at most a page", pages_ok and seen == range(n))
	expect("hero cards are tall enough to tap", g.HERO_CARD_H >= 44 and g.HERO_CARD_TOP + 3 * g.HERO_CARD_STEP + g.HERO_CARD_H <= 616)
	g.hero = 13
	g.owned = [0, 13]
	g.open_shop()
	expect("the shop opens on the chosen hero's page", g.shop_grade == 2)
	var all_own := range(8).all(func(i: int) -> bool: return g.toy_art(Core.CAST[i][1]) == Core.CAST[i][1] and g.toy_tint(Core.CAST[i][1]) == Color.WHITE)
	# A newer hero draws its own sheets once all six files are in (art/toys/<id>, _light, _face, _face_light, _menu,
	# _menu_light), else a tinted stand-in that exists.
	var stands := true
	for i in range(8, n):
		var id: String = Core.CAST[i][1]
		var own := ["", "_light", "_face", "_face_light", "_menu", "_menu_light"].all(func(part: String) -> bool: return ResourceLoader.exists("res://art/toys/%s%s.webp" % [id, part]))
		if own:
			stands = stands and g.toy_art(id) == id and g.toy_tint(id) == Color.WHITE
		else:
			stands = stands and g.toy_art(id) != id and g.toy_tint(id) != Color.WHITE and ResourceLoader.exists("res://art/toys/%s.webp" % g.toy_art(id))
		stands = stands and g.TOYS.has(id)
	expect("the first eight draw their own sheets, a newer one its own once all six files are in, else a tinted stand-in", all_own and stands)
	drop(g)
	# Penguin: a struck foe freezes, neither stepping nor counting down; the blizzard hurts and freezes what is in reach.
	g = _hero_at(8)
	var e := _foe(g, 270, 600, 5)
	_touch(g, e)
	expect("펭귄: a hit freezes the foe for %s s" % g.CHILL, is_equal_approx(e.chill, g.CHILL))
	var t0 := e.t
	var x0 := e.x
	g._step_foe(e, .1, false)
	expect("a frozen foe does not step or count down to its attack", e.t == t0 and e.x == x0 and is_equal_approx(e.chill, g.CHILL - .1))
	var king := _foe(g, 120, 300, 40, 4)
	var kt := king.t
	g.freeze(king, 2.0)
	expect("a boss is not frozen, its attack only waits", king.chill == 0 and is_equal_approx(king.t, kt + 1.0))
	drop(g)
	g = _hero_at(8)
	var near := _foe(g, 300, 600, 5)
	var far := _foe(g, 210, 380, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("눈보라: %d damage and %s s frozen in reach %d, the far foe untouched" % [g.SNOW_HIT, g.SNOW_CHILL, g.SNOW_R], near.h == 5 - g.SNOW_HIT and is_equal_approx(near.chill, g.SNOW_CHILL) and far.h == 5 and far.chill == 0 and g.skill_uses == 1)
	drop(g)
	# Bunny: a kick on landing; armed, each foe struck gives a dash back.
	g = _hero_at(9)
	near = _foe(g, 290, 600, 4)
	far = _foe(g, 210, 380, 4)
	g.dash = Core.Dash.new()
	g._land()
	expect("토끼: landing kicks the closest foe for %d and leaves the far one" % g.KICK_HIT, near.h == 4 - g.KICK_HIT and far.h == 4 and near.slide.x > 0)
	g.dash = null
	g.skill_gain(99)
	g.use_skill()
	g.charges = 0
	var a := _foe(g, 250, 560, 5)
	var b := _foe(g, 170, 560, 5)
	_touch(g, a)
	_touch(g, b)
	expect("깡충깡충: each foe the armed dash strikes gives a dash back", g.armed and g.charges == 2)
	g._skill_land()
	g.charges = 0
	g.dash = Core.Dash.new()
	_touch(g, a)
	expect("and not once the dash has landed", not g.armed and g.charges == 0)
	drop(g)
	# Turtle: the shell takes the first blow of each wave; its skill stops shots and bursts at the end.
	g = _hero_at(10)
	expect("거북이: the shell is ready in the first wave", g.shell_left == g.shell_blocks())
	g.shell_left = 0
	g.next_wave()
	expect("and again in each new wave", g.shell_left == g.shell_blocks())
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	g.shots.clear()
	near = _foe(g, 290, 600, 5)
	var hp0: int = g.hp
	g.inv = 0
	g.hurt(false, "x", near)
	expect("the shell takes the first blow of the wave", g.hp == hp0 and g.shell_left == 0)
	g.inv = 0
	g.hurt(false, "x", near)
	expect("the next one costs a heart", g.hp == hp0 - 1)
	g.skill_gain(99)
	g.use_skill()
	var bullet: Core.Shot = g._shot(Core.Pt.new(210, 600 - g.SHELL_R + 12), PI / 2, 60, near)
	var wide: Core.Shot = g._shot(Core.Pt.new(60, 300), PI / 2, 60, near)
	g._step_shots(.016, false)
	expect("등껍질 stops an enemy shot that comes close and leaves the rest", not g.shots.has(bullet) and g.shots.has(wide))
	for i in int(g.SHELL_TIME / .1) + 3:
		g._hero_step(.1)
	expect("and bursts for %d when it ends" % g.SHELL_HIT, g.shell_t <= 0 and near.h == 5 - g.SHELL_HIT)
	drop(g)
	# Kangaroo: a struck foe flies; into a wall it takes more. The punch fan hurts the foes in front.
	g = _hero_at(11)
	e = _foe(g, 270, 600, 5)
	_touch(g, e)
	expect("캥거루: a hit throws the foe away", e.slide.x > 0)
	g.p = Core.Pt.new(345, 600)
	var walled := _foe(g, 380, 600, 9)
	g.dash = Core.Dash.new()
	_touch(g, walled)
	var h1 := walled.h
	for i in 20:
		g._skill_step(.016)
	expect("and if a wall stops it, %d more" % g.PUNCH_WALL, walled.h == h1 - g.PUNCH_WALL)
	drop(g)
	g = _hero_at(11)
	var front := _foe(g, 210, 560, 5)
	var behind := _foe(g, 210, 655, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("원투 펀치 hurts the foe in front for %d and leaves the one behind" % g.FAN_HIT, front.h == 5 - g.FAN_HIT and behind.h == 5 and g.fan_fx.size() > 0)
	drop(g)
	# Octopus: the second hit of a dash splashes ink; the cannon fires eight straight blobs.
	g = _hero_at(12)
	var hit3 := _foe(g, 270, 600, 9)
	var side := _foe(g, 270, 660, 5)
	g.dash = Core.Dash.new()
	g.dash.contacts = g.INK_AT - 2
	_touch(g, hit3)
	expect("문어: no ink on the hit before", side.h == 5)
	_touch(g, hit3)
	expect("ink on hit %d: %d to the close foes" % [g.INK_AT, g.INK_HIT], side.h == 5 - g.INK_HIT)
	drop(g)
	g = _hero_at(12)
	var up := _foe(g, 210, 470, 5)
	g.skill_gain(99)
	g.use_skill()
	expect("먹물 대포 fires %d ink blobs" % g.INK_SHOTS, g.shots.filter(func(o: Core.Shot) -> bool: return o.own and o.ink and not o.magic).size() == g.INK_SHOTS)
	for i in 30:
		g._step_shots(.016, false)
	expect("a blob costs %d" % g.INK_SHOT_HIT, up.h == 5 - g.INK_SHOT_HIT)
	drop(g)
	# Rocking horse: one dash, back at once after a dash that struck two; the carousel's ponies hurt what they meet.
	g = _hero_at(13)
	expect("흔들목마: one dash on a %s s charge" % g.base_delay(13), g.slots() == 1 and is_equal_approx(g.delay(), g.base_delay(13)))
	g.charges = 0
	g.dash = Core.Dash.new()
	g._land()
	expect("a dash that struck nothing does not come back", g.charges == 0)
	g.dash = Core.Dash.new()
	g.dash.contacts = g.ROCK_HITS - 1
	g._land()
	expect("a dash that struck too few does not come back", g.charges == 0)
	g.dash = Core.Dash.new()
	g.dash.contacts = g.ROCK_HITS
	g._land()
	expect("a dash that struck %d comes back at once" % g.ROCK_HITS, g.charges == 1)
	g.dash = null
	g.skill_gain(99)
	g.use_skill()
	var q: Core.Pt = g.ride_spot(0)
	var pony := _foe(g, q.x, q.y, 5)
	pony.x = q.x
	pony.y = q.y
	g._hero_step(.016)
	g._hero_step(.016)
	expect("회전목마: a pony hurts the foe it meets for %d, once in %s s" % [g.RIDE_HIT, g.RIDE_GAP], pony.h == 5 - g.RIDE_HIT)
	g.time += g.RIDE_GAP
	q = g.ride_spot(0)
	pony.x = q.x
	pony.y = q.y
	g._hero_step(.016)
	expect("and again after the gap", pony.h == 5 - 2 * g.RIDE_HIT)
	for i in int(g.RIDE_TIME / .1) + 1:
		g._hero_step(.1)
	expect("the carousel stops after %d s" % g.RIDE_TIME, g.ride_t <= 0)
	drop(g)
	# Nesting doll: two hearts; each lost heart a dash more and a quicker charge. Its dolls go for the toughest foes.
	g = _hero_at(14)
	var s0: int = g.slots()
	var d0: float = g.delay()
	expect("마트료시카: %d hearts and the 전설 hearts" % g.DOLL_HEARTS, g.cap == g.DOLL_HEARTS + g.GRADE_HEARTS[2] and g.hp == g.cap)
	g.hp -= 1
	expect("a lost heart is a dash more and a charge %d%% quicker" % roundi(g.DOLL_QUICK * 100), g.slots() == s0 + 1 and is_equal_approx(g.delay(), d0 * (1 - g.DOLL_QUICK)))
	g.hp = g.cap
	expect("healed, it is as before", g.slots() == s0 and is_equal_approx(g.delay(), d0))
	var tough := [_foe(g, 120, 300, 9), _foe(g, 300, 300, 7), _foe(g, 210, 250, 6), _foe(g, 260, 560, 3)]
	g.skill_gain(99)
	g.use_skill()
	for i in 40:
		g._skill_step(.016)
	expect("인형 셋: %d dolls, %d damage each, on the three toughest" % [g.DOLLS, g.DOLL_HIT], tough.map(func(o: Core.Foe) -> int: return o.h) == [9 - g.DOLL_HIT, 7 - g.DOLL_HIT, 6 - g.DOLL_HIT, 3] and g.bombs.is_empty())
	drop(g)
	g = _hero_at(0)
	expect("the duck keeps three hearts, its dashes and charge", g.cap == 3 and g.slots() == 2 and is_equal_approx(g.delay(), 1.45) and g.layers() == 0)
	drop(g)


## Grades are stronger by a measured step: charge and skill gauge. 레어 keeps its numbers. Treasures share the names.
func _grades() -> void:
	var Cap := preload("res://src/capsule.gd")
	var Tre := preload("res://src/treasure.gd")
	expect("grade names are 레어, 에픽, 전설 for heroes and treasures alike", Cap.GRADES == ["레어", "에픽", "전설"] and Tre.GRADES == Cap.GRADES)
	expect("the bonus grows with the grade, none for 레어", Core.GRADE_QUICK[0] == 0.0 and Core.GRADE_SKILL[0] == 0.0
		and Core.GRADE_QUICK[0] < Core.GRADE_QUICK[1] and Core.GRADE_QUICK[1] < Core.GRADE_QUICK[2]
		and Core.GRADE_SKILL[0] < Core.GRADE_SKILL[1] and Core.GRADE_SKILL[1] < Core.GRADE_SKILL[2] and Core.GRADE_QUICK[2] <= .25 and Core.GRADE_SKILL[2] <= .3 and Core.GRADE_HEARTS == [0, 1, 1])
	var g := fresh()
	var plain := true
	var faster := true
	for i in Core.CAST.size():
		var gr: int = Cap.grade_of_hero(i)
		if gr == 0:
			plain = plain and is_equal_approx(g.base_delay(i), Core.BASE_COOLDOWN[i]) and g.skill_need_of(i) == Core.SKILLS[i][2]
		else:
			faster = faster and g.base_delay(i) < Core.BASE_COOLDOWN[i] - .05 and g.skill_need_of(i) < Core.SKILLS[i][2]
	expect("레어 heroes charge and fill as before", plain)
	expect("에픽 and 전설 heroes charge and fill sooner", faster)
	g.hero = 3
	g.start({})
	g.first = false
	expect("the fight reads the grade: 블록 골렘 (전설) needs %d hits for its skill, not %d" % [g.skill_need_of(3), Core.SKILLS[3][2]], g.skill_need() == g.skill_need_of(3) and is_equal_approx(g.delay(), g.base_delay(3)))
	g.skill_gain(g.skill_need_of(3))
	expect("and its skill is ready then", g.skill_ready())
	expect("and it starts with %d hearts more" % Core.GRADE_HEARTS[2], g.cap == 3 + Core.GRADE_HEARTS[2] and g.hp == g.cap)
	drop(g)
	clear()


## Stands in for the Play Billing plugin: records calls, and the test emits Play's answers.
class FakeBill extends RefCounted:
	signal connected
	signal disconnected
	signal connect_error(code: int, message: String)
	signal query_product_details_response(r: Dictionary)
	signal query_purchases_response(r: Dictionary)
	signal on_purchase_updated(r: Dictionary)
	signal consume_purchase_response(r: Dictionary)
	signal acknowledge_purchase_response(r: Dictionary)
	var calls: Array = []

	func startConnection() -> void:
		calls.append(["start"])

	func queryProductDetails(ids: PackedStringArray, kind: String) -> void:
		calls.append(["details", ids, kind])

	func queryPurchases(kind: String, _subs: bool) -> void:
		calls.append(["owned", kind])

	func purchase(id: String, _a: String, _b: String, _c: bool) -> Dictionary:
		calls.append(["buy", id])
		return {"response_code": 0}

	func consumePurchase(token: String) -> void:
		calls.append(["consume", token])

	func acknowledgePurchase(token: String) -> void:
		calls.append(["ack", token])

	func count(kind: String) -> int:
		return calls.filter(func(c: Array) -> bool: return c[0] == kind).size()


## Diamond store, rewarded ads and the Android cloud layer, without Play, AdMob or the network.
## A one-time pack Play already finished comes back owned after a reinstall, and never pays again.
func _store_restore() -> void:
	clear()
	var g := fresh()
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	g.store.set_key(key.save_to_string(true).replace("-----BEGIN PUBLIC KEY-----", "").replace("-----END PUBLIC KEY-----", "").replace("\n", ""))
	var owned := func(id: String, token: String, acked: bool) -> Dictionary:
		var json := JSON.stringify({"orderId": "GPA." + token, "packageName": "com.potatoism.BouncySquad", "productId": id, "purchaseToken": token})
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA1)
		ctx.update(json.to_utf8_buffer())
		return {"purchase_state": 1, "original_json": json, "signature": Marshalls.raw_to_base64(crypto.sign(HashingContext.HASH_SHA1, ctx.finish(), key)),
			"purchase_token": token, "product_ids": [id], "is_acknowledged": acked}
	var bill := FakeBill.new()
	g.store.attach(bill)
	bill.connected.emit()
	var dia: int = g.dia
	var coins: int = g.bank
	bill.query_purchases_response.emit({"response_code": 0, "purchases": [owned.call("starter", "r1", true), owned.call("noads", "r2", true)]})
	expect("after a reinstall an owned starter pack and no-ads come back without paying again",
		g.bought.has("starter") and g.bought.has("noads") and g.dia == dia and g.bank == coins and g.paid.is_empty() and bill.count("ack") == 0)
	bill.query_purchases_response.emit({"response_code": 0, "purchases": [owned.call("starter", "r1", true)]})
	expect("and seen again it still pays nothing", g.dia == dia and g.bank == coins and g.bought.size() == 2)
	drop(g)
	clear()
	g = fresh()
	g.store.set_key(key.save_to_string(true).replace("-----BEGIN PUBLIC KEY-----", "").replace("-----END PUBLIC KEY-----", "").replace("\n", ""))
	bill = FakeBill.new()
	g.store.attach(bill)
	bill.connected.emit()
	dia = g.dia
	bill.query_purchases_response.emit({"response_code": 0, "purchases": [owned.call("starter", "r3", false)]})
	expect("a starter pack paid but never finished pays once and is acknowledged", g.dia == dia + 300 and g.bought == ["starter"] and bill.count("ack") == 1)


## The attendance stamp board: once a day, a missed day goes on, day 7 pays big and the board starts again,
## an old save that took today's attendance cannot stamp twice, the board opens by itself once a day.
func _stamps() -> void:
	clear()
	var g := fresh()
	var day: int = g.day_now.call()
	expect("stamps: a new player can stamp", g.stamp_due() and g.stamp_board() == [0, 0] and g.stamp_week() == 1)
	expect("stamps: day 1 pays its diamonds once", g.stamp() and not g.stamp() and g.dia == g.STAMP_GIFTS[0][0] and g.stamp_count == 1 and g.attend_day == day)
	expect("stamps: today stays stamped", not g.stamp_due() and g.stamp_board() == [0, 1])
	drop(g)
	g = fresh()
	expect("stamps: a restart keeps today's stamp", g.stamp_count == 1 and not g.stamp_due() and not g.stamp())
	g.day_now = func() -> int: return day + 1
	var coins: int = g.bank
	expect("stamps: day 2 pays coins", g.stamp() and g.bank == coins + g.STAMP_GIFTS[1][1] and g.stamp_count == 2)
	g.day_now = func() -> int: return day + 5
	var dia: int = g.dia
	expect("stamps: a missed day goes on to the next box, no reset", g.stamp() and g.stamp_count == 3 and g.dia == dia + g.STAMP_GIFTS[2][0] and g.stamp_board() == [0, 3])
	g.stamp_count = 6
	g.day_now = func() -> int: return day + 6
	dia = g.dia
	coins = g.bank
	var week := [0, 0]
	for gift in g.STAMP_GIFTS:
		week[0] += gift[0]
		week[1] += gift[1]
	expect("stamps: day 7 is 50 diamonds, a week 65 diamonds and 450 coins", g.STAMP_GIFTS[6] == [50, 0] and week == [65, 450])
	expect("stamps: the painted card is in the build", g.stamp_art() != null and g.stamp_art().get_size() == Vector2(558, 798))
	expect("stamps: day 7 pays the big gift", g.stamp() and g.dia == dia + g.STAMP_GIFTS[6][0] and g.bank == coins + g.STAMP_GIFTS[6][1])
	expect("stamps: the full board stays up the day it filled", g.stamp_board() == [0, 7] and g.stamp_week() == 1)
	g.day_now = func() -> int: return day + 7
	expect("stamps: the next day a fresh board begins", g.stamp_board() == [7, 0] and g.stamp_week() == 2 and g.stamp_due())
	dia = g.dia
	expect("stamps: and its day 1 pays like the first", g.stamp() and g.dia == dia + g.STAMP_GIFTS[0][0] and g.stamp_board() == [7, 1])
	expect("stamps: the stamp ladder counts every stamp", g.feat_value("stamps") == 8)
	drop(g)
	# An old save that already took today's attendance under the banner.
	clear()
	put(SAVE, "{\"bank\":3,\"dia\":5,\"attend\":%d}" % day)
	g = fresh()
	expect("stamps: an old save keeps today's attendance, no second gift", not g.stamp_due() and not g.stamp() and g.dia == 5 and g.stamp_count == 0 and g.stamp_board() == [0, 0])
	g.day_now = func() -> int: return day + 1
	expect("stamps: the old save stamps day 1 the next day", g.stamp() and g.stamp_count == 1 and g.dia == 10)
	drop(g)
	put(SAVE, "{\"stamps\":-4,\"stamp_seen\":\"x\",\"attend\":2.5}")
	g = fresh()
	expect("stamps: broken stamp fields read as zero", g.stamp_count == 0 and g.stamp_seen == 0 and g.attend_day == 0)
	drop(g)
	# Opens by itself once a day, from the title.
	clear()
	g = fresh()
	g.tutor = 2
	g.mode = "title"
	g.enter_lobby()
	expect("stamps: the board opens by itself on the first visit of the day", g.mode == "stamps" and g.stamp_seen == day)
	g.go_home()
	g.mode = "title"
	g.enter_lobby()
	expect("stamps: only once that day, stamped or not", g.mode == "home")
	g.day_now = func() -> int: return day + 1
	g.stamp()
	g.day_now = func() -> int: return day + 2
	g.stamp()
	g.mode = "title"
	g.enter_lobby()
	expect("stamps: not when today is already stamped", g.mode == "home")
	# The screen: today's box and the button both stamp, once; every tap is 44px or more.
	g.day_now = func() -> int: return day + 3
	g.open_stamps()
	g.frame(.016)
	var r: Array = g.stamp_rect(g.stamp_board()[1])
	var small: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.h < 44 or b.w < 44)
	expect("stamps: every tap on the board is 44px or more", small.is_empty() and g.buttons.size() >= 4)
	expect("stamps: the popup holds only its own taps and the outside catcher", g.buttons[-1].w == g.W and g.buttons[-1].h == g.H and g.buttons.size() == 5)
	var n: int = g.stamp_count
	_tap(g, 210, 716)
	_tap(g, 210, 20)
	expect("stamps: outside the popup does nothing before today is stamped, the lobby under it neither", g.mode == "stamps" and g.stamp_count == n and g.stamp_due())
	_tap(g, r[0] + 20, r[1] + 20)
	_tap(g, r[0] + 20, r[1] + 20)
	g.frame(.016)
	expect("stamps: a tap on today's box stamps once", g.stamp_count == n + 1 and not g.stamp_due())
	for t in 10:
		g.frame(.05)
	expect("stamps: a double tap on today's box keeps the board up to show the stamp", g.mode == "stamps")
	_tap(g, 210, 300)
	expect("stamps: a tap on the card itself never closes it", g.mode == "stamps")
	_wait(g, 4)
	_tap(g, 210, 760)
	expect("stamps: once stamped, a tap outside closes it", g.mode == "home")
	g.open_stamps()
	g.frame(.016)
	var x: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.w == 52 and b.y < g.STAMP_PANEL.position.y + 60)
	_tap(g, x[0].x + 26, x[0].y + 26)
	expect("stamps: the X closes it", x.size() == 1 and g.mode == "home")
	# The home button and its dot.
	g.day_now = func() -> int: return day + 4
	g.go_home()
	g.frame(.016)
	var at: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.x == 6 and b.y == g.TAB_TOP and b.w == 64)
	expect("stamps: the board's tile tops the lobby's left column", at.size() == 1)
	var row: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.y < 20 and b.h <= 52)
	row.sort_custom(func(a: Core.Hit, b: Core.Hit) -> bool: return a.x < b.x)
	var apart := row.size() == 4
	for k in range(1, row.size()):
		apart = apart and row[k].x >= row[k - 1].x + row[k - 1].w
	expect("stamps: the top row holds 프로필, 설정, 소리, 음악 side by side", apart)
	g.bank = 98765
	g.dia = 12345
	expect("stamps: 5-digit coins and diamonds end before 설정", 74 + 26 + g.pen.measure("98765", 18) < row[1].x and 74 + 26 + g.pen.measure("12345", 18) < row[1].x)
	# Two columns of four 64px tiles down the sides, clear of the hero's tap, the title, the chapter line and 탐험 시작.
	# The ad diamonds' tile stands alone over them, left of the logo and above the mission chips (y 256).
	var tiles: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.w == 64 and b.h == 64 and b.y >= 300)
	var ad: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.w == 64 and b.h == 64 and b.y < 300)
	expect("stamps: the ad diamonds' tile sits over 출석, clear of the logo and the mission chips",
		ad.size() == 1 and ad[0].x == 6 and ad[0].x + ad[0].w <= 210 - 196 / 2.0 and ad[0].y >= 80 and ad[0].y + ad[0].h <= 256)
	var hero_tap: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.w == 250 and b.h == 250)
	var start: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.w == 320 and b.h == 52)
	var clear_of := tiles.size() == 8 and hero_tap.size() == 1 and start.size() == 1
	for t in tiles:
		clear_of = clear_of and (t.x + t.w <= hero_tap[0].x or t.x >= hero_tap[0].x + hero_tap[0].w) and t.y >= 300 and t.y + t.h <= 666 and (t.x == 6 or t.x == 350)
	expect("stamps: eight tiles in two side columns, none over the hero, the chapter line or the start", clear_of and start[0].y >= 666 + 44)
	_tap(g, 38, g.TAB_TOP + 32)
	expect("stamps: it opens the board", g.mode == "stamps")
	drop(g)
	clear()


## Money as per-device gained and spent totals (core.gd ledger, online.gd join_money).
func _ledger() -> void:
	clear()
	var Online := preload("res://src/online.gd")
	put(SAVE, "{\"bank\": 50, \"dia\": 100}")
	var g := fresh()
	expect("an old save's money counts as gained on device old", g.ledger.dia == {"in": {"old": 100}, "out": {}} and g.dia == 100)
	g.device = "aaaaaaaa"
	g.save()
	var start: Dictionary = g.read_json(SAVE)
	expect("a save with no change adds nothing", JSON.stringify(start.ledger.dia) == JSON.stringify({"in": {"old": 100.0}, "out": {}}))
	# Phone A spends 80 diamonds.
	g.dia -= 80
	g.save()
	var phone_a: Dictionary = g.read_json(SAVE)
	expect("spending goes to this device's spent total", JSON.stringify(phone_a.ledger.dia.out) == JSON.stringify({"aaaaaaaa": 80.0}) and phone_a.dia == 20)
	drop(g)
	# Phone B starts from the same older copy and earns 30.
	put(SAVE, JSON.stringify(start))
	g = fresh()
	g.device = "bbbbbbbb"
	g.dia += 30
	g.bank += 5
	g.save()
	var phone_b: Dictionary = g.read_json(SAVE)
	drop(g)
	var ab: Dictionary = Online.merge(phone_a, phone_b, true, false)
	var ba: Dictionary = Online.merge(phone_b, phone_a, false, false)
	expect("the older copy's merge keeps the spending and the new gain", ab.dia == 50 and ba.dia == 50 and ab.bank == 55)
	expect("merging the same save again changes nothing", Online.merge(ab, phone_b, true, false).dia == 50 and Online.merge(ab, ab, true, false).dia == 50)
	expect("a first link does not double either side", Online.merge(phone_a, phone_b, true, true).dia == 50)
	var old_build := {"bank": 50.0, "dia": 130.0}
	expect("a save from an older build counts as gained on device old", Online.merge(phone_a, old_build, true, false).dia == 50)
	var joined: Dictionary = Online.merge(phone_a, phone_b, true, false)
	put(SAVE, JSON.stringify(joined))
	g = fresh()
	expect("the merged save loads with the joined money", g.dia == 50 and g.bank == 55)
	drop(g)
	var edited := phone_a.duplicate(true)
	edited.dia = 9999
	put(SAVE, JSON.stringify(edited))
	g = fresh()
	g.save()
	var fixed: Dictionary = g.read_json(SAVE).ledger.dia
	expect("a balance edited past its ledger is counted on this device", g.dia == 9999 and fixed.in.get(g.device_id()) == 9979.0 and Online.ledger_balance(fixed) == 9999)
	drop(g)
	put(SAVE, "{\"dia\": 5, \"ledger\": {\"dia\": {\"in\": {\"x\": -3, \"y\": \"9\", \"z\": 1.5, \"ok\": 5}}, \"bank\": 7}}")
	g = fresh()
	expect("broken ledger parts are dropped", g.ledger.dia.in == {"ok": 5} and g.dia == 5)
	drop(g)
	clear()


## 계정 삭제: the Android layer stops backing up after it, and the game shows each step.
func _account_delete() -> void:
	clear()
	var rest: RefCounted = load("res://src/rest.gd").new(self)
	var state: Variant = JSON.parse_string(rest.poll())
	expect("the REST layer says backups are on at first", state.off == false)
	rest._off = true
	rest._ready = true
	state = JSON.parse_string(rest.poll())
	expect("after deleting it says backups are off and holds no account", state.off == true and state.user == null)
	var g := fresh()
	var fake := FakeOnline.new()
	g.online._js = fake
	fake.state = {"ready": true, "user": {"uid": "u1234567890", "name": "감자"}, "events": []}
	g.online._read_events()
	expect("signed in, the settings offer 계정 삭제", g.online.signed_in)
	g.online._ask_delete()
	expect("계정 삭제 asks first", g.online._panel == "delete" and g.online._delete == "ask" and not fake.calls.has("deleteAccount"))
	g.online._linked = "u1234567890"
	g.online.delete_account()
	g.online.delete_account()
	expect("지우기 deletes once and waits", fake.calls.count("deleteAccount") == 1 and g.online._delete == "busy")
	fake.state = {"ready": true, "user": null, "events": [{"kind": "deleted", "ok": true, "auth": true}]}
	g.online._read_events()
	expect("then says it is done, and the device's save is a guest's again", g.online._delete == "done" and g.online._linked == "")
	fake.state = {"ready": true, "user": null, "events": [{"kind": "deleted", "ok": true, "auth": false}]}
	g.online._read_events()
	expect("when Google wants a fresh sign-in it says to sign in and ask again", g.online._delete == "half")
	g.online.close()
	drop(g)
	clear()


## Stands in for web/online.js: poll answers state, every other call is recorded.
class FakeOnline extends RefCounted:
	var state := {}
	var calls: Array = []

	func poll() -> String:
		return JSON.stringify(state)

	func load() -> void:
		calls.append("load")

	func submitScore(_text: String, _weekly: bool) -> void:
		calls.append("submitScore")

	func deleteAccount() -> void:
		calls.append("deleteAccount")


func _store() -> void:
	clear()
	var g := fresh()
	expect("off Android the store cannot sell and ads cannot show", not g.store.can_buy() and not g.ads.can_show())
	expect("prices show a hint before Play answers", g.store.price("dia_s") == "₩1,200" and g.store.price("noads") != "")
	# Play signs the purchase JSON with the app's key. Here a key made on the spot stands in.
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var pub := key.save_to_string(true).replace("-----BEGIN PUBLIC KEY-----", "").replace("-----END PUBLIC KEY-----", "").replace("\n", "")
	g.store.set_key(pub)
	var sign := func(json: String) -> String:
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA1)
		ctx.update(json.to_utf8_buffer())
		return Marshalls.raw_to_base64(crypto.sign(HashingContext.HASH_SHA1, ctx.finish(), key))
	var buy := func(id: String, token: String, state := 1, signed := true) -> Dictionary:
		var json := JSON.stringify({"orderId": "GPA." + token, "packageName": "com.potatoism.BouncySquad", "productId": id, "purchaseToken": token})
		return {"purchase_state": state, "original_json": json, "signature": sign.call(json) if signed else sign.call(json + " "),
			"purchase_token": token, "product_ids": [id], "is_acknowledged": false}
	expect("a true signature passes and a changed one fails", g.store.verify("{\"a\":1}", sign.call("{\"a\":1}")) and not g.store.verify("{\"a\":2}", sign.call("{\"a\":1}")))
	var bill := FakeBill.new()
	g.store.attach(bill)
	expect("attaching starts the connection", bill.count("start") == 1 and not g.store.can_buy())
	bill.connected.emit()
	expect("once connected it asks for prices and unfinished purchases", g.store.can_buy() and bill.count("details") == 1 and bill.count("owned") == 1)
	bill.query_product_details_response.emit({"response_code": 0, "product_details": [{"product_id": "dia_m", "one_time_purchase_offer_details": {"formatted_price": "₩6,000"}}]})
	expect("Play's price replaces the hint", g.store.price("dia_m") == "₩6,000")
	g.store.buy("dia_m")
	expect("buying opens Play's sheet and waits", bill.count("buy") == 1 and g.store.busy == "dia_m" and not g.store.can_buy())
	bill.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("dia_m", "t1")]})
	expect("a paid pack gives its diamonds and is consumed", g.dia == 330 and bill.count("consume") == 1 and g.store.busy == "" and g.paid.size() == 1)
	bill.query_purchases_response.emit({"response_code": 0, "purchases": [buy.call("dia_m", "t1")]})
	expect("the same purchase seen again pays nothing but is consumed again", g.dia == 330 and bill.count("consume") == 2)
	bill.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("dia_l", "t2", 1, false)]})
	expect("a forged signature pays nothing", g.dia == 330 and bill.count("consume") == 2)
	bill.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("dia_l", "t3", 2)]})
	expect("a pending purchase waits and says so", g.dia == 330 and g.store.note.contains("기다리고"))
	bill.on_purchase_updated.emit({"response_code": 1})
	expect("a cancel says so", g.store.note.contains("취소"))
	var coins: int = g.bank
	bill.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("starter", "t4")]})
	expect("the starter pack gives diamonds and coins, is owned and acknowledged", g.dia == 630 and g.bank == coins + 500 and g.bought == ["starter"] and bill.count("ack") == 1)
	g.store.buy("starter")
	expect("an owned one-time pack cannot be bought again", bill.count("buy") == 1)
	g.store.set_key("")
	bill.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("dia_s", "t5")]})
	expect("without the Play key nothing is paid", g.dia == 630)
	drop(g)
	g = fresh()
	expect("diamonds, granted purchases and owned packs survive a restart", g.dia == 630 and g.paid.size() == 2 and g.bought == ["starter"])
	var merged: Dictionary = g.online.merge({"paid": ["a"], "bought": ["noads"]}, {"paid": ["b"], "bought": ["starter"]}, true, false)
	expect("a cloud merge keeps purchases from both sides", merged.paid.has("a") and merged.paid.has("b") and merged.bought.has("noads") and merged.bought.has("starter"))
	# The 30-day pass: consumed like a diamond pack so it can be bought again, 300 at once, then 30 a day.
	g.store.set_key(pub)
	var bill2 := FakeBill.new()
	g.store.attach(bill2)
	bill2.connected.emit()
	bill2.on_purchase_updated.emit({"response_code": 0, "purchases": [buy.call("pass30", "t6")]})
	expect("the pass is paid once, consumed, never owned, and runs 30 days", g.dia == 930 and bill2.count("consume") == 1
		and not g.bought.has("pass30") and g.pass_left() == 30 and g.pass_due())
	bill2.query_purchases_response.emit({"response_code": 0, "purchases": [buy.call("pass30", "t6")]})
	expect("the same pass seen again adds no days", g.dia == 930 and g.pass_left() == 30)
	var pday := [21000]
	g.day_now = func() -> int: return pday[0]
	g.pass_end = 0
	g.pass_day = 0
	g.dia = 0
	g.store.grant(g.store.product("pass30"), "p1")
	var bought_now: bool = g.dia == 300 and g.pass_left() == 30 and g.pass_due()
	var took: bool = g.pass_take() and not g.pass_take() and g.dia == 330 and g.pass_left() == 29
	pday[0] = 20990
	var back: bool = not g.pass_due() and not g.pass_take() and g.dia == 330
	pday[0] = 21005
	var missed: bool = g.pass_take() and g.pass_left() == 24
	g.store.grant(g.store.product("pass30"), "p2")
	var stacked: bool = g.pass_left() == 54 and g.dia == 660
	expect("the pass: 30 a day once, a clock turned back pays nothing, missed days are gone, a second one adds 30 days",
		bought_now and took and back and missed and stacked)
	# However the clock jumps, one purchase pays at most 30 days.
	g.pass_end = 0
	g.pass_day = 0
	pday[0] = 21000
	g.pass_add()
	var days := 0
	for k in 400:
		pday[0] = 20980 + (k * 37) % 90
		if g.pass_take():
			days += 1
	for d in range(21000, 21100):
		pday[0] = d
		if g.pass_take():
			days += 1
	expect("a clock moved back and forth still pays at most 30 days for one pass", days <= 30 and days > 0 and g.pass_left() == 0)
	var kept_end: int = g.pass_end
	var kept_day: int = g.pass_day
	drop(g)
	g = fresh()
	expect("the pass's end and last paid day survive a restart", g.pass_end == kept_end and g.pass_day == kept_day)
	var joined: Dictionary = g.online.merge({"pass_end": 21060, "pass_day": 21003}, {"pass_end": 21030, "pass_day": 21005}, false, false)
	expect("a cloud merge keeps the later end and the later paid day", joined.pass_end == 21060 and joined.pass_day == 21005)
	expect("the shop says the pass's price and the new no-ads price", g.store.price("pass30") == "₩5,900" and g.store.price("noads") == "₩7,900")
	drop(g)
	put(SAVE, "{\"paid\":[\"x\",3,null],\"bought\":\"noads\"}")
	g = fresh()
	expect("broken purchase fields read as safe values", g.paid == ["x"] and g.bought == [])
	expect("a save from before the pass has none", g.pass_end == 0 and g.pass_day == 0 and not g.pass_due() and g.pass_left() == 0)
	# Rewarded ads: a free revive, and doubled coins once.
	g.start()
	g.bank = 0
	g.revived = false
	g.end_death()
	expect("with no coins and no ad the run just ends", g.mode == "lost")
	g.start()
	g.bank = 0
	g.ads.fake = true
	g.end_death()
	expect("an ad offers a revive even with no coins", g.mode == "revive")
	g.ads.show("revive", g.revive.bind(true))
	expect("the ad revive is free and once per run", g.mode != "revive" and g.bank == 0 and g.revived)
	g.mode = "lost"
	g.earned = 40
	g.bank = 100
	g.double_coins()
	g.double_coins()
	expect("an ad doubles the run's coins once", g.bank == 140 and g.earned == 80 and g.doubled)
	g.bought = ["noads"]
	g.ads.fake = false
	expect("the no-ads pack gives ad rewards without an ad", g.ads.can_show() and g.ads.no_ads())
	drop(g)
	# The Android cloud layer answers like web/online.js.
	var rest: RefCounted = load("res://src/rest.gd").new(self)
	var state: Variant = JSON.parse_string(rest.poll())
	expect("the REST layer starts signed out and quiet", state is Dictionary and state.ready == false and state.user == null and state.events == [])
	expect("its document ids are 20 letters", rest._new_id().length() == 20 and rest._new_id() != rest._new_id())
	clear()
## Achievement ladders: steps in order, diamonds per step, old one-time achievements map to their steps,
## the save keeps steps and the new counts, cloud merges keep the higher step, and a month pays a modest amount.
func _ladders() -> void:
	clear()
	var g := fresh()
	expect("ladders: every ladder climbs and every old achievement has a step", _ladder_shape(g))
	g.life_kills = 600
	expect("ladders: two steps reached wait together", g.feats_ready(0) == 2 and g.feat_ready(g.ladder_of("kills")))
	expect("ladders: the first step pays its diamonds", g.feat_claim("kills") == g.LADDER_DIA[0] and g.dia == g.LADDER_DIA[0])
	expect("ladders: the old achievement is marked too", g.feats_paid == ["k50"])
	expect("ladders: then the next step", g.feat_claim("kills") == g.LADDER_DIA[1] and g.feat_step(g.ladder_of("kills")) == 2 and g.feats_paid == ["k50", "k500"])
	expect("ladders: a step not reached pays nothing", g.feat_claim("kills") == 0 and g.feat_claim("nope") == 0 and g.dia == g.LADDER_DIA[0] + g.LADDER_DIA[1])
	g.life_kills = 2000
	expect("ladders: climbing on opens the next step", g.feats_ready(0) == 1 and g.feat_line() == "받을 업적 보상 1개")
	g.feat_claim("kills")
	expect("ladders: the line points at the next goal", g.feat_line().begins_with("다음 업적") and g.feat_next().size() == 2)
	g.pay(7.0)
	expect("ladders: picked-up coins count", g.life_coins == 7)
	g.life_skills = 12
	g.save()
	drop(g)
	g = fresh()
	expect("ladders: steps and new counts survive a restart", g.feat_step(g.ladder_of("kills")) == 3 and g.life_coins == 7 and g.life_skills == 12 and g.feat_ready(g.ladder_of("skills")))
	drop(g)
	# Old one-time achievements: each counts as its step and the steps under it, and pays nothing again.
	clear()
	put(SAVE, "{\"feats\":[\"k500\",\"w15\",\"c5\",\"h8\",\"d3\"],\"stats\":{\"kills\":600,\"combo\":9,\"dailies\":3},\"best\":16,\"owned\":[0,1,2,3,4,5,6,7]}")
	g = fresh()
	expect("ladders: old achievements map to their steps", g.feat_step(g.ladder_of("kills")) == 2 and g.feat_step(g.ladder_of("wave")) == 3 and g.feat_step(g.ladder_of("combo")) == 1 and g.feat_step(g.ladder_of("heroes")) == 2 and g.feat_step(g.ladder_of("dailies")) == 2)
	expect("ladders: nothing old is paid twice", g.feat_claim("kills") == 0 and g.feat_claim("wave") == 0 and g.feat_claim("heroes") == 0 and g.feat_claim("dailies") == 0)
	expect("ladders: a step past the old ones still pays", g.feat_claim("combo") == g.LADDER_DIA[1] and g.dia == g.LADDER_DIA[1])
	g.save()
	drop(g)
	g = fresh()
	expect("ladders: mapped and claimed steps survive a restart", g.feat_step(g.ladder_of("combo")) == 2 and g.feat_step(g.ladder_of("wave")) == 3 and g.feats_paid.has("w15"))
	drop(g)
	put(SAVE, "{\"tiers\":{\"kills\":-1,\"wave\":\"x\",\"zz\":3,\"combo\":2.5,\"bosses\":999}}")
	g = fresh()
	expect("ladders: broken steps read as zero, too high stops at the top", g.feat_step(g.ladder_of("kills")) == 0 and g.feat_step(g.ladder_of("wave")) == 0 and g.feat_step(g.ladder_of("combo")) == 0 and g.feat_step(g.ladder_of("bosses")) == g.ladder_of("bosses")[3].size() and g.feat_goal(g.ladder_of("bosses")) == 0)
	drop(g)
	# 모두 받기 pays every waiting step of one tab, once.
	clear()
	g = fresh()
	g.life_kills = 2000
	g.best = 12
	g.life_chests = 5
	var want: int = g.LADDER_DIA[0] + g.LADDER_DIA[1] + g.LADDER_DIA[2] + g.LADDER_DIA[0] + g.LADDER_DIA[1]
	expect("ladders: 모두 받기 pays one tab's steps", g.feat_claim_all(0) == want and g.dia == want and g.feats_ready(0) == 0 and g.feats_ready(1) == 1)
	expect("ladders: and nothing twice", g.feat_claim_all(0) == 0 and g.dia == want)
	# The screen: opens on the tab with a reward, taps are 44px, a claim tap pays.
	g.feat_tab = 0
	g.open_feats()
	expect("ladders: the screen opens on the tab with a reward", g.feat_tab == 1)
	g.frame(.016)
	var small: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.h < 44 or b.w < 44)
	var claim: Array = g.buttons.filter(func(b: Core.Hit) -> bool: return b.x == 293 and b.w == 104)
	expect("ladders: every tap is 44px or more, one claim button", small.is_empty() and claim.size() == 1)
	_tap(g, claim[0].x + 50, claim[0].y + 20)
	_tap(g, claim[0].x + 50, claim[0].y + 20)
	expect("ladders: the claim button pays once", g.dia == want + g.LADDER_DIA[0] and g.feats_ready() == 0)
	g.life_kills = 5000
	g.frame(.016)
	expect("ladders: the profile dot follows", g.feats_ready() == 1)
	drop(g)
	# Cloud merge keeps the higher step and the larger stamp count.
	var On := preload("res://src/online.gd")
	var m: Dictionary = On.merge({"tiers": {"kills": 2.0}, "stamps": 3.0, "feats": ["k50"]}, {"tiers": {"kills": 1.0, "wave": 3.0}, "stamps": 5.0}, true, false)
	expect("ladders: a cloud merge keeps the higher step on each side", m.tiers.kills == 2.0 and m.tiers.wave == 3.0 and m.stamps == 5.0 and m.feats == ["k50"])
	# A month of normal play: 30 days, 4 runs a day (about 200 kills, 150 coins and 5 skills a run, best wave 25).
	var month := {"kills": 24000, "wave": 25, "combo": 12, "bosses": 240, "elites": 240, "dodges": 120, "sweeps": 24,
		"skills": 600, "pairs": 2, "coins": 18000, "chests": 60, "buys": 120, "heroes": 8, "levels": 10, "draws": 20,
		"dailies": 15, "runs": 120, "stamps": 30, "fevers": 120}
	var paid := 0
	var every := 0
	for l in g.LADDERS:
		for s in l[3].size():
			var gift: int = g.LADDER_DIA[mini(s, g.LADDER_DIA.size() - 1)]
			every += gift
			if month[l[0]] >= l[3][s]:
				paid += gift
	print("ladders: a month pays %d diamonds, every step %d" % [paid, every])
	expect("ladders: a month of play pays under 330 diamonds (one 330 pack)", paid > 150 and paid < 330)
	clear()


func _ladder_shape(g: Node2D) -> bool:
	var ids := []
	for l in g.LADDERS:
		if ids.has(l[0]) or l[3].size() < 4:
			return false
		ids.append(l[0])
		for s in range(1, l[3].size()):
			if l[3][s] <= l[3][s - 1]:
				return false
		for old in l[4]:
			ids.append(old)
	for old in ["k50", "k500", "c5", "c12", "w5", "w15", "w25", "b1", "b10", "h4", "h8", "d3", "v10", "e10", "p1", "t5", "s1", "m3"]:
		if not ids.has(old):
			return false
	return true


## A silent stand-in for a recorded file, long enough to still sound while the next copies start.
func _quiet_wav(seconds := 2.0) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 24000
	var bytes := PackedByteArray()
	bytes.resize(int(seconds * 24000) * 2)
	w.data = bytes
	return w


## Recorded sounds from the sound brief: today's sound until a file is there, then the file, in turns of its
## variants, a few copies at most, and never a roll taken from the fight or from the global random source.
func _sound_cues() -> void:
	var g := fresh()
	g.sound = true
	g.audible = true
	var rolls := [0]
	g.rnd = func() -> float:
		rolls[0] += 1
		return .5
	seed(4242)
	var want := randf()
	seed(4242)
	expect("sound: a file is named by its cue, a variant by its number", g.cue_name("hit_wall.wav") == "hit_wall"
		and g.cue_name("hit_wall_2.wav.import") == "hit_wall" and g.cue_name("ui_tap.mp3") == "ui_tap"
		and g.cue_name("hit_wall_b.wav") == "" and g.cue_name("music_main.ogg") == "" and g.cue_name("hit_wall.txt") == "")
	# A typo in a name would fall back for ever without a sound, so every name the code asks for must be listed.
	var names := RegEx.create_from_string("\"([a-z]+_[a-z_]+)\"")
	var asks := RegEx.create_from_string("\\b(has_)?cue\\(|return \"|SAMPLE_CUES :=")
	var unknown: Array = []
	var asked := 0
	for file in DirAccess.get_files_at("res://src"):
		if not file.ends_with(".gd"):
			continue
		for line in FileAccess.get_file_as_string("res://src/" + file).split("\n"):
			if not asks.search(line) or line.contains("func ") or line.contains("return \"") and file != "sound.gd":
				continue
			for m in names.search_all(line):
				var name := m.get_string(1)
				if name.begins_with("bgm_") or name in ["ui_time"]:
					continue
				asked += 1
				if not g.SFX.has(name):
					unknown.append(file + " " + name)
	expect("sound: every name the code asks for is in the table %s" % [unknown], unknown.is_empty() and asked > 80
		and g.CAST.size() == 15 and g.FIELD_TUNES.size() == g.FIELDS.size())
	# The made files: every tune has its file and the effects load with their variants.
	var tune_files: Array = g.TUNES.filter(func(t: String) -> bool: return g.tune_file(t) != "")
	expect("sound: the made files are found (%d tunes, %d effects)" % [tune_files.size(), g.cues.size()],
		tune_files.size() == g.TUNES.size() and g.cues.size() >= 60 and g.cues.get("hit_wall", []).size() == 3)
	# No files: each call plays what it played before.
	g.cues = {}
	g.tune_wait = {}
	for t in g.TUNES:
		g.lanes.erase(t)
	g.fired = {}
	g.now = 10.0
	var played0: int = g.cues_played
	g.enemy(1, 120, 300, 5)
	var foe: Object = g.foes[-1]
	g.bump_sound("wall", 1, 210)
	g.cast_sound(foe)
	g.sample("bookFlip1", .15)
	g.strike(210, 1)
	expect("sound: with no files the old samples play", g.fired.has("bump") and g.fired.has("windup")
		and g.fired.has("bookFlip1") and g.fired.has("impact") and g.cues_played == played0)
	expect("sound: and cue() says so", not g.cue("hit_wall") and not g.cue("skill_robot"))
	g.mode = "home"
	var tunes := [g.tune_for()]
	g.mode = "play"
	g.boss = false
	tunes.append(g.tune_for())
	g.boss = true
	tunes.append(g.tune_for())
	g.mode = "lost"
	tunes.append(g.tune_for())
	g.mode = "capsule"
	g.boss = false
	tunes.append(g.tune_for())
	expect("sound: with no new music today's tunes play, the result stays quiet", tunes == ["main", "battle", "boss", "", "battle"])
	# Three takes of the wall bounce.
	for i in 3:
		g.add_cue("hit_wall", _quiet_wav())
	g.fired = {}
	g.now = 20.0
	g.bump_sound("wall", 1, 210)
	expect("sound: once the file is there it plays instead", g.cues_played == played0 + 1 and not g.fired.has("bump")
		and g.last_cue[0] == "hit_wall")
	expect("sound: at a little random pitch", absf(g.last_cue[2] - 1.0) <= g.SFX.hit_wall[1] + .0001)
	var seen := {}
	var last := -1
	var twice := false
	for i in 90:
		var k: int = g.cue_pick("hit_wall")
		twice = twice or k == last
		last = k
		g.cue_last["hit_wall"] = k
		seen[k] = true
	expect("sound: variants take turns, never the same one twice running", seen.size() == 3 and not twice)
	g.add_cue("ui_page", _quiet_wav())
	g.fired = {}
	g.sample("bookFlip1", .15)
	expect("sound: a plain page turn uses its file too", g.last_cue[0] == "ui_page" and not g.fired.has("bookFlip1"))
	var at: int = g.cues_played
	g.cue("hit_wall")
	expect("sound: a second copy right away is skipped", g.cues_played == at)
	# hit_wall sounds at most three at once: a fourth start, well apart in time, is dropped while they ring.
	g.cue_live = {}
	for i in 4:
		g.now += .1
		g.cue("hit_wall")
	var live: Array = g.cue_live.get("hit_wall", [])
	expect("sound: copies of one sound are capped", live.size() == g.SFX.hit_wall[2] and g.cues_played == at + g.SFX.hit_wall[2])
	g.sound = false
	at = g.cues_played
	g.now += 1
	g.cue("hit_wall")
	expect("sound: nothing plays with sound off", g.cues_played == at)
	g.sound = true
	# The toy box names its attack before it turns to the next move.
	foe.type = 4
	foe.bomb = true
	expect("sound: each enemy attack has its own name", g.attack_cue(foe) == "boss_bomb" and g.SFX.has(g.attack_cue(foe)))
	foe.type = 14
	expect("sound: the tin can throws its lid", g.attack_cue(foe) == "foe_lid")
	# New music: the arena's tune, the forest for an arena still without one, the boss as before.
	g.add_tune("bgm_forest", _quiet_wav(.5))
	g.mode = "play"
	g.field = 0
	var forest: String = g.tune_for()
	g.field = 1
	var desert: String = g.tune_for()
	g.boss = true
	var big: String = g.tune_for()
	g.boss = false
	g.mode = "lost"
	var result: String = g.tune_for()
	g.add_tune("bgm_result", _quiet_wav(.5))
	expect("sound: new tunes play where they are, fall back where not", forest == "bgm_forest" and desert == "bgm_forest"
		and big == "boss" and result == "" and g.tune_for() == "bgm_result")
	# Fever time: its tune over the arena's while on, back after; nothing changes while it is not loaded.
	g.mode = "play"
	g.field = 0
	g.fever_tune = true
	var early: String = g.tune_for()
	g.add_tune("bgm_fever", _quiet_wav(.5))
	var fever: String = g.tune_for()
	g.fever_tune = false
	expect("sound: the fever tune plays only in fever time", early == "bgm_forest" and fever == "bgm_fever"
		and g.tune_for() == "bgm_forest")
	g.mode = "lost"
	expect("sound: a recorded tune loops", (g.lanes.bgm_forest.player.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD)
	g.music = true
	g.last_music = ""
	g.soundtrack()
	expect("sound: the result tune plays once it is there", g.lane == "bgm_result")
	expect("sound: no roll from the fight's random source", rolls[0] == 0)
	expect("sound: nor from the global one", randf() == want)
	drop(g)


## Fever: a combo of FEVER_AT starts it and holds the combo there, every blow passes, points count double, dashes
## charge faster and run through foes (a shield still turns them), the music swaps and swaps back, the ladders and
## stats still count, and none of it takes a roll from the fight's random source or the global one.
func _fever() -> void:
	clear()
	var g := _tre_run([])
	g.room = 3
	g.sound = true
	g.audible = true
	var rolls := [0]
	g.rnd = func() -> float:
		rolls[0] += 1
		return .37
	seed(777)
	var want := randf()
	seed(777)
	var target := _foe(g, 210, 300, 5)
	var played: int = g.cues_played
	g.cues.erase("fever_start")
	g.cues.erase("fever_end")
	for i in g.FEVER_AT - 1:
		g.chain(target)
	expect("fever: a combo of 19 is not yet a fever", g.combo.n == g.FEVER_AT - 1 and g.fever == 0 and g.fevers == 0)
	var score0: int = g.score
	g.chain(target)
	var start_rolls: int = rolls[0]
	expect("fever: the 20th starts it", g.combo.n == g.FEVER_AT and is_equal_approx(g.fever, g.FEVER_TIME) and g.fevers == 1 and g.life_fevers == 1)
	expect("fever: with its bonus, not doubled", g.score - score0 == g.FEVER_BONUS * g.room)
	expect("fever: without its sound file the old notes play", g.cues_played == played)
	g.chain(target)
	g.chain(target)
	expect("fever: the combo holds at 20 and the bests stop there", g.combo.n == g.FEVER_AT and g.best_combo == g.FEVER_AT and g.record == g.FEVER_AT)
	expect("fever: the combo ladder and its stat still count", g.feat_value("combo") == g.FEVER_AT and g.feat_ready(g.ladder_of("combo"))
		and g.ladder_of("combo")[3][-1] == g.FEVER_AT)
	expect("fever: and it has a ladder of its own", g.feat_value("fevers") == 1 and g.feat_ready(g.ladder_of("fevers")))
	# Every blow passes: a plain hit, a puddle, a telegraphed slam from a foe, a bullet.
	var hp: int = g.hp
	var inv: float = g.inv
	g.stun = 0
	g.hurt(false, "test", Core.Pt.new(g.p.x, g.p.y - 50))
	g.hurt(false, "test", null, true)
	g.hurt(false, "test", target, false, 1.0)
	var bullet: Core.Shot = g._shot(Core.Pt.new(g.p.x, g.p.y), 0.0, 1.0, target)
	g._step_shots(1 / 120.0, false)
	expect("fever: no blow takes a heart, knocks back or stops the field", g.hp == hp and g.inv == inv and g.stun == 0
		and g.shove.is_empty() and g.mode == "play" and g.run_hits == 0)
	expect("fever: a bullet passes through", not bullet.dead)
	g.shots.clear()
	score0 = g.score
	g.add_score(100)
	expect("fever: points count double", g.score - score0 == 200)
	g.charges = 0
	g.refill = 0
	g.gain(.1)
	expect("fever: dashes charge twice as fast", is_equal_approx(g.refill, .1 * g.FEVER_CHARGE))
	# A struck foe makes no hit stop.
	g.dash = Core.Dash.new()
	var tough := _foe(g, 210, 450, 9)
	g._contact(_seg(210, 600, 210, 450 + tough.r + 13, "enemy", tough))
	expect("fever: a dash hit makes no hit stop", g.stun == 0 and tough.h < 9)
	g.dash = null
	# The dash runs on through a foe; out of fever it bounces back.
	g.foes.clear()
	var wall := _foe(g, 210, 400, 50)
	var through: Array = g.path(g._step_of(0, -1, 400, false), Core.Pt.new(210, 600), true)
	expect("fever: a dash runs straight on through a foe", through.size() >= 2 and through[0].kind == "enemy"
		and absf(through[1].b.x - 210) < .01 and through[1].b.y < wall.y - wall.r)
	var shield := _foe(g, 210, 250, 50, 6)
	var turned: Array = g.path(g._step_of(0, -1, 600, false), Core.Pt.new(210, 600), true)
	expect("fever: a shield still turns it", turned.size() >= 3 and turned[1].foe == shield and turned[1].kind == "shield" and turned[2].b.y > turned[2].a.y)
	g.foes.erase(shield)
	var left_wall: float = g.fever
	g.fever = 0
	var back: Array = g.path(g._step_of(0, -1, 400, false), Core.Pt.new(210, 600), true)
	expect("fever: out of fever the same dash bounces back", back.size() >= 2 and back[0].kind == "enemy" and back[1].b.y > back[1].a.y)
	g.fever = left_wall
	g.foes.clear()
	# The hit that starts a fever was planned as a bounce before it began: it runs on through instead.
	var hold: float = g.fever
	var held_combo: Dictionary = g.combo
	g.fever = 0
	g.combo = {"n": g.FEVER_AT - 1, "left": 1.0, "multi": 0, "from": g.score}
	g.foes.clear()
	var twentieth := _foe(g, 210, 400, 1)
	g.p = Core.Pt.new(210, 600)
	g.dash = Core.Dash.new()
	g.dash.path = g.path(g._step_of(0, -1, 500, false), g.p)
	var planned_back: bool = g.dash.path[0].bounced and g.dash.path[0].next.y > 0
	for i in 40:
		if not g.dash or twentieth.h <= 0:
			break
		g._step_dash(1 / 120.0)
	expect("fever: the hit that starts it runs on through, not back", planned_back and g.fever > 0 and g.dash and g.dash.path.size()
		and g.dash.path[0].b.y < g.dash.path[0].a.y)
	g.dash = null
	g.fever = hold
	g.combo = held_combo
	g.foes.clear()
	g.p = Core.Pt.new(210, 600)
	# A wave's end does not close the held combo.
	g.next_wave()
	expect("fever: a new wave keeps the held combo", g.combo.size() and g.combo.n == g.FEVER_AT and g.fever > 0)
	g.foes.clear()
	g.portals.clear()
	g.spawn_left = 0
	# The clock runs out; the last second blinks.
	var lit_early := true
	var lit_late := {}
	var steps := 0
	var tick_from: int = rolls[0]
	while g.fever > 0 and steps < 2000:
		g.tick_chain(1 / 60.0)
		steps += 1
		if g.fever > g.FEVER_WARN:
			lit_early = lit_early and g.fever_lit() == 1.0
		elif g.fever > 0:
			lit_late[g.fever_lit()] = true
	var tick_rolls: int = rolls[0] - tick_from
	expect("fever: it lasts %.1f seconds" % g.FEVER_TIME, absi(steps - roundi(g.FEVER_TIME * 60)) <= 1)
	expect("fever: steady until its last second, then it blinks", lit_early and lit_late.size() == 2)
	expect("fever: then the held combo closes and shows what it earned", g.combo.is_empty() and g.combo_sum.get("n", 0) == g.FEVER_AT)
	g.chain(target)
	expect("fever: the next kill starts a new combo", g.combo.n == 1 and g.fever == 0)
	# Pictures: drawn with fever on and off, the same rolls (none of its own).
	g.shake = 0
	g.zoom = 0
	g.punch_x = 0
	g.punch_y = 0
	g.combo = {}
	g.trail.clear()
	for i in 6:
		var t := Core.Trail.new(210, 600 - i * 20)
		t.index = i
		t.t = .2
		g.trail.append(t)
	g.rnd = func() -> float:
		rolls[0] += 1
		return .37
	var off_from: int = rolls[0]
	g.paint()
	var off: int = rolls[0] - off_from
	g.fever = 3.0
	g.fever_from = g.time - .5
	g.fever_step(1 / 60.0)
	g.fever_step(1 / 60.0)
	var on_from: int = rolls[0]
	g.paint()
	g.fever = .5
	g.paint()
	var on: int = rolls[0] - on_from
	expect("fever: its pictures draw sparkles and take no roll (%d, %d)" % [off, on], g.fever_sparks.size() >= 1 and on == 2 * off)
	g.fever = 0
	# Music: starting the fever turns its tune on, which takes over quickly; the end gives the arena tune back
	# where it was. The real files are dropped first, so the check reads the same with or without them.
	g.music = true
	g.cues = {}
	g.tune_wait = {}
	for t in g.TUNES:
		g.lanes.erase(t)
	g.add_tune("bgm_forest", _quiet_wav(3.0))
	g.add_tune("bgm_fever", _quiet_wav(3.0))
	g.mode = "play"
	g.boss = false
	g.field = 0
	g.drag = null
	g.soundtrack()
	var before: String = g.lane
	g.combo = {"n": g.FEVER_AT, "left": 1.0, "multi": 0, "from": g.score}
	g.start_fever()
	var tune_on: bool = g.fever_tune
	g.soundtrack()
	var during: String = g.lane
	var fade_out: Array = g.lanes.bgm_forest.gain.points
	# The arena tune is faded and then paused, never stopped (sound.gd step_sound), so it goes on where it was.
	var kept: bool = g.lanes.bgm_forest.player.playing
	# Its tick comes once, as one second is left.
	var ticks0: int = g.cues_played
	g.add_cue("fever_tick", _quiet_wav(.2))
	# A tick left playing by the dash above never ends in a headless run; start this one with none sounding.
	g.cue_live.erase("fever_tick")
	g.now += 5
	var tick_at := -1.0
	while g.fever > 0:
		var n0: int = g.cues_played
		g.tick_chain(1 / 60.0)
		if g.cues_played > n0 and g.last_cue[0] == "fever_tick":
			tick_at = g.fever if g.fever > 0 else 0.0
			if g.fever > 0:
				g.now += 1
	var ticked: int = g.cues_played - ticks0
	g.soundtrack()
	expect("fever: the music swaps to the fever tune and back", before == "bgm_forest" and tune_on and during == "bgm_fever"
		and not g.fever_tune and g.lane == "bgm_forest")
	expect("fever: with a short fade, and the arena tune picks up where it was", fade_out.size() == 1 and fade_out[0][0] == 0
		and fade_out[0][1] == g.FEVER_FADE and kept and g.lanes.bgm_forest.player.playing and not g.lanes.bgm_forest.player.stream_paused
		and g.lanes.bgm_fever.gain.points[0][0] == 0)
	expect("fever: its tick sounds once, with a second left (%.2f)" % tick_at, tick_at > g.FEVER_WARN - .05 and tick_at <= g.FEVER_WARN and ticked >= 1)
	g.lanes.erase("bgm_fever")
	g.fever_tune = true
	expect("fever: with no fever tune the arena tune plays on", g.tune_for() == "bgm_forest")
	g.fever_tune = false
	g.fever = 0
	g.add_cue("fever_start", _quiet_wav(.3))
	g.add_cue("fever_end", _quiet_wav(.3))
	g.now += 5
	g.start_fever()
	var start_cue: String = g.last_cue[0]
	# The hero's own sprite steps through the colours, quickly, then slower and blinking in the last second.
	var seen := {}
	var lit_steps := 0
	for i in 60:
		g.ui_time += 1 / 60.0
		var tint: Array = g.fever_tint()
		seen[tint[0]] = true
		lit_steps += 1 if tint[1] > .5 else 0
	g.fever = .6
	var dark := 0
	var slow := {}
	for i in 60:
		g.ui_time += 1 / 60.0
		var tint: Array = g.fever_tint()
		dark += 1 if tint[1] == 0 else 0
		if tint[1] > 0:
			slow[tint[0]] = true
	expect("fever: the hero steps through %d colours a second, strongly" % seen.size(), seen.size() >= 8 and lit_steps == 60)
	expect("fever: slower and blinking in its last second", slow.size() <= 3 and dark >= 20 and dark <= 40)
	g.fever = 2.0
	g.now += 5
	g.end_fever()
	expect("fever: its start and end sounds play once their files are there", start_cue == "fever_start" and g.last_cue[0] == "fever_end")
	# Kept for life, merged by the cloud.
	g.save()
	var life: int = g.life_fevers
	drop(g)
	g = fresh()
	expect("fever: the fever count survives a restart", g.life_fevers == life and life == 4 and g.feat_value("fevers") == life)
	drop(g)
	put(SAVE, "{\"tiers\":{\"combo\":7},\"stats\":{\"combo\":30}}")
	g = fresh()
	expect("fever: an old save past the new combo top reads as done", g.feat_step(g.ladder_of("combo")) == g.ladder_of("combo")[3].size()
		and g.feat_goal(g.ladder_of("combo")) == 0 and not g.feat_ready(g.ladder_of("combo")))
	drop(g)
	var On := preload("res://src/online.gd")
	var m: Dictionary = On.merge({"stats": {"fevers": 3}}, {"stats": {"fevers": 5}}, true, false)
	expect("fever: a cloud merge keeps the larger count", m.stats.fevers == 5)
	var face: Font = load("res://fonts/GongGothicBold.woff")
	expect("fever: the font has every letter it shows", Array("피버타임무적점수배".split("")).all(func(c: String) -> bool: return face.has_char(c.unicode_at(0))))
	expect("fever: starting, holding, timing and ending it take no roll from the fight's random source", start_rolls == 0 and tick_rolls == 0)
	expect("fever: nor from the global one", randf() == want)
	clear()


## Fight coins pay at COIN_RATE (12-20: three quarters), the workshop costs 1.6 times the old prices.
func _coin_rate() -> void:
	clear()
	var g := fresh()
	g.coin_rate = g.COIN_RATE
	g.begin_run()
	var was: int = g.bank
	g.pay(4)
	expect("coin rate: four coins picked up pay three", g.bank - was == 3 and g.COIN_RATE == .75)
	expect("coin rate: the first heart talent costs 320", g.TALENTS[0][3][0] == 320 and g.TALENTS[6][3][1] == 4800)
	drop(g)


## The center of the lobby tile in slot i (screens.gd TAB_SLOTS).
func _tile(g: Node2D, i: int) -> Vector2:
	return Vector2(g.TAB_COLS[g.TAB_SLOTS[i][0]] + g.TAB_W / 2, g.TAB_TOP + g.TAB_SLOTS[i][1] * (g.TAB_W + g.TAB_GAP) + 32)


## The first run: locked lobby tiles, the guided run, 건너뛰기, the menus opening, old saves and the replay.
func _tutor() -> void:
	var Online := preload("res://src/online.gd")
	clear()
	var g := fresh()
	expect("tutor: a fresh install starts before its first run", g.tutor == 0)
	g.mode = "title"
	g.enter_lobby()
	_wait(g, 1, .016)
	expect("tutor: the stamp board waits until the first run is over", g.mode == "home" and g.stamp_seen == 0)
	var shut := true
	for i in g.TUT_LOCKED:
		var at := _tile(g, i)
		_tap(g, at.x, at.y)
		shut = shut and g.mode == "home" and g.tut_tap.get("i") == i
	expect("tutor: 오늘의 도전, 업적, 상점, 뽑기, 공방, 보물 stay shut and say when they open", shut)
	_tap(g, 210, 450)
	expect("tutor: the hero does not open the shop either", g.mode == "home")
	var rank := _tile(g, 5)
	_tap(g, rank.x, rank.y)
	expect("tutor: 랭킹 is open", g.mode == "board")
	g.go_home()
	var stamp := _tile(g, 6)
	_wait(g, 1, .016)
	_tap(g, stamp.x, stamp.y)
	expect("tutor: 출석 is open", g.mode == "stamps")
	g.go_home()
	_wait(g, 1, .016)
	_tap(g, 210, 766)
	expect("tutor: 탐험 시작 goes straight into the guided first run", g.mode == "play" and g.tut_run and g.first and g.plays == 1 and g.tut_step() == "freeze")
	_wait(g, 2, .016)
	_tap(g, 363, 120)
	expect("tutor: 건너뛰기 ends the guide, opens the menus and the run goes on", not g.tut_run and g.tutor == 1 and g.mode == "play")
	drop(g)
	g = fresh()
	expect("tutor: a skip is saved", g.tutor == 1 and g.plays == 1)
	g.go_home()
	_wait(g, 2, .016)
	var mid: float = g.tut_pop(0)
	_wait(g, 14)
	expect("tutor: the tiles open one after another; the 공방 hint waits for coins", mid >= 0 and mid < 1 and g.tutor == 2 and not g.hints_seen.has("work"))
	var shop := _tile(g, 1)
	_tap(g, shop.x, shop.y)
	expect("tutor: open tiles work", g.mode == "shop")
	g.go_home()
	_wait(g, 45)
	expect("tutor: the stamp board opens a moment after the menus", g.mode == "stamps")
	drop(g)
	# Every step, in order, then the card.
	clear()
	g = fresh()
	g.go_home()
	g.begin_run()
	_wait(g, 1, .016)
	var order := []
	g.drag = Core.Drag.new()
	g.drag.a = Core.Pt.new(286, 571)
	g.drag.b = g.drag.a
	_wait(g, 1, .016)
	order.append(g.tut_step())
	g.drag = null
	g.first = false
	g.land = {"x": 200.0, "y": 400.0, "t": g.time + 1, "count": 1}
	_wait(g, 1, .016)
	order.append(g.tut_step())
	g.land = {"x": 200.0, "y": 400.0, "t": g.time + 2, "count": 2}
	_wait(g, 1, .016)
	order.append(g.tut_step())
	var bump := Core.Seg.new()
	bump.wall = true
	g.dash = Core.Dash.new()
	g.dash.history.append(bump)
	g.frame(0)
	g.dash = null
	g.mode = "play"
	g.frame(0)
	order.append(g.tut_step())
	var full: bool = g.skill_ready()
	g.use_skill()
	g.frame(0)
	order.append(g.tut_step())
	expect("tutor: freeze, pull, two in one dash, wall, skill, then the card", order == ["pull", "two", "wall", "skill", "card"])
	expect("tutor: the skill comes full as a gift once the wall is learned", full)
	expect("tutor: the first run still holds the menus", g.tutor == 0 and g.tut_run)
	g.mode = "pick"
	g.frame(0)
	g.mode = "play"
	g.frame(0)
	expect("tutor: picking cards ends the guide", not g.tut_run and g.tut_end == g.ui_time)
	g.give_up()
	g.frame(0)
	expect("tutor: the first run's end opens the menus", g.tutor == 1)
	drop(g)
	# Saves from before: any run means no guide and no locks.
	put(SAVE, "{\"bank\":40,\"plays\":3,\"best\":2,\"high\":500}")
	g = fresh()
	expect("tutor: an old save with runs is past the first run", g.tutor == 2 and not g.tut_shut(1))
	g.go_home()
	g.begin_run()
	expect("tutor: and its runs are not guided", not g.tut_run and g.mode == "pick")
	drop(g)
	put(SAVE, "{\"bank\":40,\"best\":4}")
	g = fresh()
	var best_only: int = g.tutor
	drop(g)
	put(SAVE, "{\"tutor\":9,\"plays\":0}")
	g = fresh()
	var big: int = g.tutor
	drop(g)
	put(SAVE, "{\"tutor\":1}")
	g = fresh()
	expect("tutor: saved values read back, and too big is done", best_only == 2 and big == 2 and g.tutor == 1)
	# 튜토리얼 다시 보기: a guided run now, the menus left open.
	g.tutor = 2
	g.go_home()
	g.tutor_again()
	expect("tutor: 다시 보기 starts a guided run from the lobby", g.mode == "play" and g.tut_run and g.tutor == 2 and not g.tut_shut(1))
	g.give_up()
	g.frame(0)
	g.go_home()
	g.begin_run()
	expect("tutor: and only that one run", not g.tut_run)
	drop(g)
	expect("tutor: a merge keeps the furthest", Online.merge({"tutor": 2.0}, {"tutor": 0.0}, true, false).tutor == 2.0)


## The guest nudge: when it comes, its cap, and never in a fight.
func _nudge() -> void:
	clear()
	var g := fresh()
	g.tutor = 2
	g.plays = 3
	g.online.android = false
	g.online.ready = false
	expect("nudge: not where sign-in is impossible", not g.nudge_due())
	g.online.ready = true
	g.online.signed_in = false
	g.plays = 2
	var early: bool = g.nudge_due()
	g.plays = 3
	g.mode = "play"
	g.frame(0)
	expect("nudge: never in a fight", g.mode == "play")
	g.home_was = "lost"
	g.go_home()
	g.frame(0)
	var breath: bool = g.mode == "home"
	_wait(g, 9)
	expect("nudge: after the third run, in the lobby, a breath after it comes back", not early and breath and g.mode == "nudge" and g.nudge.n == 1)
	_wait(g, 4)
	_tap(g, 210, 616)
	g.frame(0)
	expect("nudge: 나중에 closes it and it stays away for now", g.mode == "home")
	var shows := [g.nudge.n]
	for k in [[6, 0], [7, 0], [7, 1], [7, 2], [40, 2], [80, 30]]:
		g.plays = k[0]
		var today: int = test_day() + k[1]
		g.day_now = func() -> int: return today
		g.home_was = "lost"
		g.go_home()
		_wait(g, 11)
		if g.mode == "nudge":
			_wait(g, 4)
			_tap(g, 210, 566)
			g.frame(0)
		shows.append(g.nudge.n)
	expect("nudge: again after 4 more runs or 2 days, 3 times at most", shows == [1, 1, 2, 2, 3, 3, 3])
	expect("nudge: 로그인 goes back to the lobby", g.mode == "home")
	drop(g)
	g = fresh()
	expect("nudge: its count is saved", g.nudge.n == 3)
	g.nudge = {"n": 0, "plays": 0, "day": 0}
	g.tutor = 2
	g.plays = 5
	g.online.ready = true
	g.online.android = true
	g.lobby_after_run = true
	var phone: bool = g.nudge_due()
	g.online.android = false
	g.online.signed_in = true
	expect("nudge: not on Android yet, not when signed in", not phone and not g.nudge_due())
	g.online.signed_in = false
	g.tutor = 1
	expect("nudge: not before the first run's menus open", not g.nudge_due())
	drop(g)


## The first sign-in gift: 30 diamonds once per account, through sign-out, sign-in, other accounts and merges.
func _signin_gift() -> void:
	var Online := preload("res://src/online.gd")
	clear()
	var g := fresh()
	g.device = "aaaa0001"
	g.load_save()
	var dia: int = g.dia
	expect("gift: no account, no gift", not g.signin_gift(""))
	g.online.signed_in = true
	g.online._uid = "acc-A"
	g.online._gift()
	expect("gift: the first sign-in pays %d diamonds" % g.SIGNIN_DIA, g.dia == dia + g.SIGNIN_DIA and g.signin_paid.size() == 1)
	g.online._gift()
	g.online.signed_in = false
	g.online._gift()
	g.online.signed_in = true
	g.online._gift()
	expect("gift: signing out and in again pays nothing more", g.dia == dia + g.SIGNIN_DIA)
	expect("gift: the ledger counts it", Online.ledger_balance(g.ledger.dia) == g.dia and int(g.ledger.dia["in"].get("aaaa0001", 0)) >= g.SIGNIN_DIA)
	var cloud_a: Dictionary = g.read_json(SAVE)
	expect("gift: the account is kept as a short hash, not its id", not JSON.stringify(cloud_a).contains("acc-A") and cloud_a.signin.size() == 1)
	g.online.signed_in = false
	g.online._uid = "anon-1"
	g.online._gift()
	expect("gift: Android's anonymous backup is not a sign-in", g.dia == dia + g.SIGNIN_DIA)
	g.online.signed_in = true
	g.online._uid = "acc-B"
	g.online._gift()
	expect("gift: another account gets its own", g.dia == dia + 2 * g.SIGNIN_DIA and g.signin_paid.size() == 2)
	drop(g)
	g = fresh()
	expect("gift: a restart remembers both", not g.signin_gift("acc-A") and not g.signin_gift("acc-B"))
	drop(g)
	# Another phone: a guest save joins account A, whose cloud copy already had the gift. It is not paid twice.
	clear()
	g = fresh()
	g.device = "bbbb0002"
	g.load_save()
	g.dia = 5
	g.save()
	var mine: Dictionary = g.read_json(SAVE)
	var joined: Dictionary = Online.combine(mine, cloud_a, true, "", "acc-A")
	g.write_json(SAVE, joined)
	g.load_save()
	var paid: bool = g.signin_gift("acc-A")
	expect("gift: another phone joining the account pays nothing again", not paid and g.dia == 5 + int(cloud_a.dia))
	expect("gift: a merge keeps both sides' gifts", Online.merge({"signin": ["a1"]}, {"signin": ["b2"]}, true, false).signin == ["b2", "a1"])
	g.online.signed_in = false
	drop(g)


## Bumper feel (effects.gd): springs settle and reset, the shake has a cap and an off switch, a rolling knocked-out
## toy knocks a bounded number of toys and nothing is drawn past the fence, and none of it draws the fight's rnd.
func _impact() -> void:
	# A real dash through two toys, then a second of play: every spring is back at rest.
	var g := _at(2)
	var a := _foe(g, 210, 470, 3)
	_foe(g, 214, 300, 1)
	_dash_up(g)
	var moved := false
	var squashed := false
	for i in 90:
		g.frame(.016)
		squashed = squashed or absf(g.hero_k) > .1
		moved = moved or g.jolts.has(a) and Vector2(g.jolts[a].x, g.jolts[a].y).length() > 8
	expect("impact: a dash contact squashes the hero and knocks the struck toy off its spot", squashed and moved)
	for i in 60:
		g.frame(.016)
	expect("impact: a second after the dash the hero's squash and every knock are at rest",
		g.hero_k == 0 and g.hero_kv == 0 and g.jolts.is_empty() and g.squash() == [g.squash_angle, 1.0, 1.0])
	expect("impact: star bursts, damage pops and rail flexes are gone by then",
		g.bursts.is_empty() and g.dents.is_empty() and g.flexes.is_empty())
	g.bump(210, 400, 0, 1, 5, "kill")
	g.jolt(a, Vector2.UP, 1.2)
	g.flex_at(34, 400, 1, 0, 9)
	g.reset_bumps()
	expect("impact: a new run starts with no squash, knock, burst, pop, flex or shake",
		g.hero_k == 0 and g.jolts.is_empty() and g.bursts.is_empty() and g.dents.is_empty() and g.flexes.is_empty() and g.quake == 0)
	# The spring holds still through the aim: no time passes while aiming.
	g.bump(210, 400, 0, 1, 3, "wall")
	var k0: float = g.hero_k
	g.step_bumps(0)
	expect("impact: the squash waits while time is held (aiming)", g.hero_k == k0)
	drop(g)

	# The shake: never past SHAKE_CAP however hard and often, and none with calm_view.
	g = _at(2)
	var boss := _foe(g, 210, 300, 40, 5)
	var most := 0.0
	var far := 0.0
	for i in 40:
		g._smack(boss, 210, 330, -PI / 2, 8, i % 3 == 0, true)
		g.quake_add(99)
		g.bump(34 + i, 400, 1, 0, 8, "wall")
		g.step_bumps(.004)
		g.ui_time += .016
		most = maxf(most, g.quake)
		far = maxf(far, g.quake_offset().length())
	expect("impact: the shake stays within %.0f px (most %.2f, furthest offset %.2f)" % [g.SHAKE_CAP, most, far],
		most <= g.SHAKE_CAP and far <= g.SHAKE_CAP + .001)
	g.calm_view = true
	expect("impact: calm view turns the bumper shake off", g.quake_offset() == Vector2.ZERO)
	g.quake = 0
	g.quake_add(5)
	expect("impact: and adds none", g.quake == 0)
	for i in 60:
		g.step_bumps(.016)
	drop(g)

	# Billiards: fast knocked-out toys fired into a crowd by the fence. Each knocks at most ROLL_KNOCKS toys, each of
	# those one more, and every drawn toy and body stays inside the fence the whole time.
	g = _at(2)
	var crowd: Array[Core.Foe] = []
	for k in 10:
		crowd.append(_foe(g, 60 + (k % 5) * 30, 200 + (k / 5) * 34, 3))
	var spots := crowd.map(func(e: Core.Foe) -> Vector2: return Vector2(e.x, e.y))
	for k in 6:
		var body := Core.Corpse.new()
		var src := _foe(g, 120 + k * 40, 420, 1)
		body.e = src.copy()
		src.h = 0
		body.vx = -500.0 + k * 60
		body.vy = -900.0
		body.life = .27
		g.corpses.append(body)
	g.foes = g.foes.filter(func(o: Core.Foe) -> bool: return o.h > 0)
	var outside := ""
	var knocks := 0
	var longest := 0
	for i in 160:
		g.step_acts(1 / 120.0)
		g.step_bumps(1 / 120.0)
		for o in g.rolled.values():
			longest = maxi(longest, o.size())
		for e: Core.Foe in g.foes:
			var j: Array = g.jolt_of(e)
			if j.size():
				var drawn := Core.Pt.new(e.x + j[0], e.y + j[1])
				if _gap(g, drawn, e.r) < -.01:
					outside = "knocked toy drawn at %.1f, %.1f" % [drawn.x, drawn.y]
		if outside.is_empty():
			outside = _stray(g)
		knocks = maxi(knocks, g.jolts.size())
	expect("impact: rolling bodies knocked live toys like billiard balls (%d at once)" % knocks, knocks >= 2)
	expect("impact: each body knocks at most %d toys and one neighbour each (most %d)" % [g.ROLL_KNOCKS, longest], longest <= g.ROLL_KNOCKS * 2)
	expect("impact: no knocked toy or rolling body is drawn past the fence %s" % outside, outside.is_empty())
	var still := true
	for k in crowd.size():
		still = still and Vector2(crowd[k].x, crowd[k].y) == spots[k] and crowd[k].h == 3
	expect("impact: knocks never move a toy in the fight or hurt it", still)
	drop(g)

	# The fight's random numbers: bumps, blows, knocks, bursts, flexes, pops, rolling bodies and their drawing draw none.
	g = _at(2)
	var t := _foe(g, 210, 400, 4)
	_foe(g, 250, 380, 4)
	g.shake = 0
	g.zoom = 0
	g.punch_x = 0
	g.punch_y = 0
	var before: int = g.rolls
	for kind in ["enemy", "kill", "wall", "shield"]:
		g.bump(210, 420, 0, 1, 4, kind)
	g._smack(t, 210, 420, -PI / 2, 4, false, true)
	g.jolt(t, Vector2.UP, 1)
	g.flex_at(34, 400, 1, 0, 8)
	var body2 := Core.Corpse.new()
	body2.e = t.copy()
	body2.vx = 0
	body2.vy = -600
	g.corpses.append(body2)
	for i in 30:
		g.step_acts(1 / 120.0)
		g.step_bumps(.016)
		g.shake = 0
		g.zoom = 0
		g.punch_x = 0
		g.punch_y = 0
		g.paint()
	expect("impact: none of it draws the fight's random numbers (%d drawn)" % (g.rolls - before), g.rolls == before)
	drop(g)

	# 화면 흔들림 in the settings: on in a new or old save, kept when turned off, and off keeps the fight's draws.
	clear()
	g = fresh()
	expect("impact: screen shake is on in a new save", not g.calm_view)
	g.calm_view = true
	g.save()
	drop(g)
	g = fresh()
	expect("impact: 화면 흔들림 off is kept in the save", g.calm_view)
	drop(g)
	put(SAVE, JSON.stringify({"bank": 5, "sound": true, "vibe": false}))
	g = fresh()
	expect("impact: an old save without the switch has the shake on", not g.calm_view and g.bank == 5)
	g.online.open("settings")
	var found := false
	if g.online._layer:
		for n in g.online._layer.find_children("*", "Label", true, false):
			found = found or (n as Label).text == "화면 흔들림"
	expect("impact: the settings show a 화면 흔들림 row", found)
	g.online.close()
	# The whole settings popup, in its tallest state (signed in), fits the 820-high screen of a 360 x 640 phone.
	g.online.ready = true
	g.online.signed_in = true
	g.online.open("settings")
	var tall := 0.0
	if g.online._layer:
		for n in g.online._layer.find_children("*", "ScrollContainer", true, false):
			var rest: float = n.get_parent().get_parent().get_parent().get_parent().get_combined_minimum_size().y - n.get_combined_minimum_size().y
			tall = rest + (n as ScrollContainer).get_child(0).get_combined_minimum_size().y
	expect("ui: the settings fit a 360 x 640 phone whole, signed in", tall > 400 and tall <= 820 - 16)
	g.online.close()
	g.online.ready = false
	g.online.signed_in = false
	drop(g)
	clear()
	var draws := []
	for calm in [false, true]:
		g = _at(2)
		g.calm_view = calm
		var r0: int = g.rolls
		for i in 10:
			g.shake = 6
			g.paint()
		draws.append(g.rolls - r0)
		drop(g)
	expect("impact: with the shake off the fight draws the same random numbers (%d, %d)" % draws, draws[0] == draws[1] and draws[0] > 0)

	# Round 3 hit feel: judgement words, a pentatonic hit ladder, the held hit count and kill taps.
	g = _at(2)
	expect("impact: a dash's kills earn 좋아, 멋져, 최고 and 싹쓸이, a bank kill 원 쿠션 or 투 쿠션",
		g.shout_for(1, 0) == "" and g.shout_for(2, 0) == "좋아!" and g.shout_for(3, 2) == "멋져!" and g.shout_for(4, 0) == "최고!"
		and g.shout_for(9, 0) == "싹쓸이!" and g.shout_for(1, 1) == "원 쿠션!" and g.shout_for(1, 4) == "투 쿠션!")
	var face3: Font = load("res://fonts/GongGothicBold.woff")
	var words := "".join(g.SHOUT_KOS + g.SHOUT_BANK).replace(" ", "")
	var warm := "".join(g.BIG_GLYPHS)
	expect("impact: the font has every letter of the words, and each is warmed as a big glyph",
		Array(words.split("")).all(func(c: String) -> bool: return face3.has_char(c.unicode_at(0)) and warm.contains(c)))
	var key := true
	for k in g.HIT_LADDER:
		key = key and [0, 2, 4, 7, 9, 12].has(k)
	expect("impact: hit pitches climb a major pentatonic ladder and hold at the top",
		key and g.hit_rung(0, 4) == 1.0 and g.hit_rung(1, 4) > 1.0 and g.hit_rung(4, 4) > g.hit_rung(3, 4) and g.hit_rung(7, 4) == g.hit_rung(4, 4)
		and is_equal_approx(g.hit_rung(5, 9), 2.0))
	drop(g)
	# A long pull from low down through a column of weak toys (the sweep capture): two knocked out in one dash.
	g = _at(2)
	g.p = Core.Pt.new(210, 690)
	for y in [560, 470, 380]:
		_foe(g, 210, y, 1)
	g.touch_down(1, Core.Pt.new(210, 690))
	g.touch_move(1, Core.Pt.new(210, 750))
	g.touch_move(1, Core.Pt.new(210, 810))
	g.touch_up(1, Core.Pt.new(210, 810))
	var words_seen := {}
	var held := false
	var ended := -1
	var taps0: int = g.haptics
	var most_tap := 0.0
	for i in 120:
		g.buzz_at = -1000
		g.frame(.016)
		g.paint()
		if g.last_tap.size():
			most_tap = maxf(most_tap, g.last_tap[0] * g.last_tap[1])
		if g.shout.size():
			words_seen[g.shout.t] = true
		if g.dash == null and ended < 0:
			ended = i
		held = held or g.count_hold.size() > 0 and g.count_hold.n >= 2
	expect("impact: a dash that knocks out two toys shows 좋아 (%s)" % ", ".join(words_seen.keys()), words_seen.has("좋아!"))
	expect("impact: its hit count holds after landing, then is gone with the word", held and ended >= 0 and g.count_hold.is_empty() and g.shout.is_empty())
	expect("haptic: the launch and every contact of that dash tap the phone (%d taps, strongest %.1f)" % [g.haptics - taps0, most_tap],
		g.haptics - taps0 >= 3 and most_tap >= g.kill_tap(2)[0] * g.kill_tap(2)[1] - .001)
	g.shout_kill(null, 210, 400, 5, 0)
	g.count_hold = {"n": 3, "x": 210.0, "y": 500.0, "t": g.ui_time}
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 650))
	g.paint()
	expect("impact: aiming the next dash clears the held count", g.count_hold.is_empty())
	g.touch_up(1, Core.Pt.new(210, 600))
	drop(g)
	g = _at(2)
	var r3: int = g.rolls
	var t3 := _foe(g, 210, 400, 4)
	for i in 40:
		g.shout_kill(t3, 210, 420, 2 + i % 4, i % 3)
		g.count_hold = {"n": 4, "x": 210.0, "y": 500.0, "t": g.ui_time}
		g.step_bumps(.016)
		g.ui_time += .016
		g.shake = 0
		g.zoom = 0
		g.punch_x = 0
		g.punch_y = 0
		g.paint()
	expect("impact: the words and the held count draw none of the fight's random numbers (%d)" % (g.rolls - r3), g.rolls == r3)
	g.reset_bumps()
	expect("impact: a new run starts with no word up", g.shout.is_empty())
	g.vibe = false
	var h0: int = g.haptics
	g.haptic(40)
	var off: bool = g.haptics == h0
	g.vibe = true
	g.buzz_at = 0
	g.haptic(10)
	g.haptic(10)
	var merged: bool = g.haptics == h0 + 1
	g.haptic(34)
	expect("impact: hit taps follow the 진동 switch, close taps merge, a kill still gets through", off and merged and g.haptics == h0 + 2)
	var shortest := 99
	for k in g.TAPS:
		shortest = mini(shortest, g.TAPS[k][0])
	for n in 6:
		shortest = mini(shortest, g.kill_tap(n)[0])
	expect("haptic: no tap is shorter than %d ms, which many phones drop (shortest %d)" % [g.TAP_MIN, shortest], shortest >= g.TAP_MIN)
	var hit_p: float = g.TAPS.hit[0] * g.TAPS.hit[1]
	var kills_up := true
	for n in range(1, 4):
		kills_up = kills_up and g.kill_tap(n + 1)[0] * g.kill_tap(n + 1)[1] > g.kill_tap(n)[0] * g.kill_tap(n)[1]
	expect("haptic: a kill taps harder than a hit, and harder with each kill in the dash", kills_up and g.kill_tap(1)[0] * g.kill_tap(1)[1] > hit_p
		and g.kill_tap(9) == g.kill_tap(4))
	expect("haptic: a wall bank is a longer, softer knock than a toy; a fever start is long",
		g.TAPS.wall[0] > g.TAPS.hit[0] and g.TAPS.wall[1] < g.TAPS.hit[1] and g.TAPS.fever[0] >= 60)
	g.sound = false
	g.buzz_at = 0
	var h1: int = g.haptics
	g.tap("hit")
	var quiet_tap: bool = g.haptics == h1 + 1
	g.sound = true
	g.tap("wall")
	var merged_weak: bool = g.haptics == h1 + 1
	g.tap("fever")
	expect("haptic: 효과음 off still taps; inside the gap a weaker tap merges and a stronger one takes over",
		quiet_tap and merged_weak and g.haptics == h1 + 2 and g.last_tap == [g.TAPS.fever[0], g.TAPS.fever[1]])
	g.buzz_at = 0
	g.haptic(5)
	expect("haptic: a short ask is played at %d ms" % g.TAP_MIN, g.last_tap[0] == g.TAP_MIN)
	drop(g)


## Controls: a pull that comes back to where the finger came down gives the aim up, and says so; a pull that starts on
## the skill button aims instead of firing the skill; the pause tap area reaches the corner.
func _aim_cancel() -> void:
	clear()
	var g := _at(3)
	g.mode = "play"
	g.spawn_left = 1
	var n0: int = g.charges
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 700))
	expect("a pull past the cancel reach marks the spot", g.drag != null and g.drag.out)
	g.touch_move(1, Core.Pt.new(214, 618))
	g.frame(.016)
	expect("back inside, the aim waits and time stays stopped", g.drag != null and g.dash == null and g.pull() == null)
	g.touch_up(1, Core.Pt.new(214, 618))
	expect("letting go inside the cancel reach is no dash and keeps the charge", g.drag == null and g.dash == null and g.charges == n0)
	g.touch_down(1, Core.Pt.new(210, 600))
	g.touch_move(1, Core.Pt.new(210, 630))
	g.touch_up(1, Core.Pt.new(210, 630))
	expect("a short pull of 30 still dashes", g.dash != null and g.charges == n0 - 1)
	drop(g)
	g = _at(3)
	g.mode = "play"
	g.spawn_left = 1
	g.gauge = g.skill_need()
	g.frame(.016)
	var skill: Variant = null
	var stop: Variant = null
	for b in g.buttons:
		if b.go == g.use_skill:
			skill = b
		if b.go == g.pause:
			stop = b
	expect("a full gauge shows the skill button", skill != null)
	expect("the pause tap area is 64 x 62 in the corner", stop != null and stop.w >= 57 and stop.h >= 57 and stop.x + stop.w >= 419 and stop.y <= 0)
	expect("the pause tap area stays clear of the coin pill", stop != null and stop.x >= 356)
	g.touch_down(1, Core.Pt.new(368, 754))
	g.touch_move(1, Core.Pt.new(368, 770))
	expect("a small slip on the skill button is still a press", g.drag == null and g.pressed.size() > 0)
	g.touch_move(1, Core.Pt.new(360, 800))
	expect("a pull that leaves the skill button starts an aim from the press", g.drag != null and g.pressed.is_empty() and is_equal_approx(g.drag.a.x, 368) and is_equal_approx(g.drag.a.y, 754))
	g.touch_up(1, Core.Pt.new(360, 800))
	expect("and dashes without using the skill", g.dash != null and g.skill_uses == 0 and g.gauge == g.skill_need())
	drop(g)
	g = _at(3)
	g.mode = "play"
	g.spawn_left = 1
	g.gauge = g.skill_need()
	g.frame(.016)
	g.touch_down(1, Core.Pt.new(368, 754))
	g.touch_up(1, Core.Pt.new(368, 754))
	expect("a tap on the skill button still uses it", g.skill_uses == 1)
	drop(g)
	clear()



## An armed skill (duck, plane, bunny) shows a white rim, and a second tap on its button takes it back for free.
func _skill_cancel() -> void:
	clear()
	for who in [0, 2, 9]:
		var g := _hero_at(who)
		g.mode = "play"
		g.spawn_left = 1
		g.charges = g.slots() - 1
		var c0: int = g.charges
		g.gauge = g.skill_need()
		g.frame(.016)
		g.touch_down(1, Core.Pt.new(368, 754))
		g.touch_up(1, Core.Pt.new(368, 754))
		var armed_now: bool = g.armed and g.skill_uses == 1 and g.gauge == 0
		g.frame(.016)
		var cancel: Variant = null
		for b in g.buttons:
			if b.go == g.cancel_skill:
				cancel = b
		var r0: int = g.rolls
		g.touch_down(1, Core.Pt.new(368, 754))
		g.touch_up(1, Core.Pt.new(368, 754))
		expect("skill cancel (%s): a tap arms it, the armed button stays tappable, a second tap takes it back" % Core.SKILLS[who][0],
			armed_now and cancel != null and cancel.w >= 57 and not g.armed)
		expect("skill cancel (%s): the gauge is full again, the use uncounted, the dashes as before, no random draw" % Core.SKILLS[who][0],
			g.gauge == g.skill_need() and g.skill_ready() and g.skill_uses == 0 and g.charges == c0 and g.rolls == r0)
		drop(g)
	# Arming and taking back again and again earns nothing: the plane's extra dash does not pile up.
	var g := _hero_at(2)
	g.mode = "play"
	g.spawn_left = 1
	g.charges = 0
	var lives: int = g.life_skills
	for i in 5:
		g.gauge = g.skill_need() if i == 0 else g.gauge
		g.use_skill()
		g.cancel_skill()
	expect("skill cancel: five arm-and-back rounds leave the dashes, uses and gauge as they were",
		g.charges == 0 and g.skill_uses == 0 and g.life_skills == lives and g.gauge == g.skill_need() and not g.armed)
	# With full dashes the plane gives none, so taking it back takes none.
	g.charges = g.slots()
	g.use_skill()
	g.cancel_skill()
	expect("skill cancel: with full dashes the plane keeps them all", g.charges == g.slots())
	# Not mid-dash or mid-aim: the armed skill goes with the dash.
	g.use_skill()
	g.dash = Core.Dash.new()
	g.cancel_skill()
	var kept: bool = g.armed
	g.dash = null
	g.drag = Core.Drag.new()
	g.cancel_skill()
	expect("skill cancel: never mid-dash or mid-aim", kept and g.armed)
	g.drag = null
	drop(g)
	# A pull that starts on the armed button aims, as on a full one, and keeps the skill armed.
	g = _hero_at(0)
	g.mode = "play"
	g.spawn_left = 1
	g.gauge = g.skill_need()
	g.use_skill()
	g.frame(.016)
	g.touch_down(1, Core.Pt.new(368, 754))
	g.touch_move(1, Core.Pt.new(368, 770))
	g.touch_move(1, Core.Pt.new(360, 800))
	var aimed: bool = g.drag != null and g.pressed.is_empty() and is_equal_approx(g.drag.a.x, 368)
	g.touch_up(1, Core.Pt.new(360, 800))
	expect("skill cancel: a pull from the armed button aims and dashes with the skill armed", aimed and g.dash != null and g.armed)
	drop(g)
	# A hero whose skill fires at once has no armed state and no cancel button.
	g = _hero_at(4)
	g.mode = "play"
	g.spawn_left = 1
	g.gauge = g.skill_need()
	g.use_skill()
	g.frame(.016)
	expect("skill cancel: a skill that fires at once leaves no cancel button",
		not g.armed and g.buttons.all(func(b: Variant) -> bool: return b.go != g.cancel_skill))
	drop(g)
	var face: Font = load("res://fonts/GongGothicBold.woff")
	expect("skill cancel: the font has 눌러서 취소", Array("눌러서취소".split("")).all(func(c: String) -> bool: return face.has_char(c.unicode_at(0))))
	clear()


## Moving between screens: the back key everywhere it matters, sign-in failures in words, the lobby's popups one at a
## time, and the guided run's one line.
func _screen_flow() -> void:
	var Online := preload("res://src/online.gd")
	clear()
	var g := fresh()
	g.tutor = 2
	g.go_home()
	g._go_back()
	expect("flow: one back on the lobby only says how to leave", g.mode == "home" and g.say_note.get("t") == "한 번 더 누르면 나가요")
	g.online.ready = true
	g.online.android = false
	g.online.open("settings")
	var opened: bool = g.online.showing()
	g._go_back()
	expect("flow: back closes the settings and stays in the lobby", opened and not g.online.showing() and g.name_box == null and g.mode == "home" and g.online._panel == "")
	g.online._delete = "ask"
	g.online.open("delete")
	g._go_back()
	var to_settings: bool = g.online._panel == "settings"
	g._go_back()
	expect("flow: back from 계정 삭제 goes to the settings, then closes", to_settings and g.online._panel == "")
	g.online._delete = ""
	g.start({})
	g.first = false
	g.give_up()
	g.open_result_more()
	g._go_back()
	var more_shut: bool = not g.result_more and g.mode == "lost"
	g._go_back()
	expect("flow: back on the result closes 기록 보기 first, then goes home", more_shut and g.mode == "home")
	g.start({})
	g.mode = "revive"
	g._go_back()
	expect("flow: back on 다시 일어날까요 answers 그만하기", g.mode == "lost")
	g.go_home()
	g.frame(0)
	expect("flow: sign-in failures read as short Korean", Online.sign_text("auth/popup-closed-by-user") == "로그인을 취소했어요" and Online.sign_text("auth/network-request-failed") == "인터넷 연결을 확인해 주세요" and Online.sign_text("auth/internal-error") == "로그인하지 못했어요. 잠시 뒤 다시 해 주세요")
	g.online._sign_failed("auth/popup-closed-by-user")
	var said: bool = g.say_note.get("t") == "로그인을 취소했어요"
	g.open_missions()
	g.frame(0)
	expect("flow: a failure is said on its screen and ends when the screen changes", said and g.say_note.is_empty())
	g.go_home()
	g.online.open("settings")
	g.online._sign_failed("auth/network-request-failed")
	expect("flow: with the settings open the failure goes under the sign-in row", g.online.showing() and g.online.sign_note == "인터넷 연결을 확인해 주세요")
	g.online.close()
	drop(g)
	# The lobby's popups: the attendance board on the visit, then after a breath the gift's note, then the nudge.
	clear()
	g = fresh()
	g.tutor = 2
	g.plays = 3
	g.online.ready = true
	g.online.android = false
	g.online.signed_in = false
	g.mode = "title"
	g.enter_lobby()
	g.frame(0)
	var first_up: String = g.mode
	g.signin_at = g.ui_time
	g.go_home()
	_wait(g, 5)
	var after_board: String = g.mode
	_wait(g, 37)
	var noted: bool = g.signin_told == g.signin_at and g.mode == "home"
	_wait(g, 20)
	var held: bool = g.mode == "home"
	g.mode = "lost"
	g.frame(0)
	g.go_home()
	_wait(g, 12)
	expect("flow: the board, then the gift note, one at a time; the nudge waits for the lobby a run comes back to", first_up == "stamps" and after_board == "home" and noted and held and g.mode == "nudge")
	drop(g)
	clear()
	g = fresh()
	g.tutor = 2
	g.plays = 3
	g.online.ready = true
	g.online.android = false
	g.online.rate_plays = 3
	g.go_home()
	_wait(g, 12)
	var waits: bool = g.mode == "home"
	g.plays = 4
	g.mode = "lost"
	g.frame(0)
	g.go_home()
	_wait(g, 12)
	expect("flow: the nudge waits a run when the rating was just asked", waits and g.mode == "nudge")
	drop(g)


## The full play-through findings: the first dash's guide for new players only, a rank only with rivals, an old best
## on the board, notes and hints held through a fever.
## Ad diamonds from the lobby: +5 an ad, six a day, counted again on a new day, paid at once with the no-ads
## pack, kept in the save, and a short line instead of a dead tile when no ad is loaded.
func _ad_dia() -> void:
	clear()
	var g := fresh()
	expect("ad dia: no tile before the first run", g.tutor == 0 and not g.ad_dia_shown())
	g.tutor = 2
	g.go_home()
	g.frame(.016)
	var at := _tile(g, 8)
	expect("ad dia: a new day has 6 of 6 and the tile is up", g.ad_dia_shown() and g.ad_dia_left() == 6 and g.AD_DIA == 5 and g.AD_DIA_MAX == 6)
	_tap(g, at.x, at.y)
	expect("ad dia: with no ad loaded a tap pays nothing and says so", g.dia == 0 and g.ad_dia_left() == 6 and g.say_note.get("t") == "광고 준비 중")
	g.ads.fake = true
	_tap(g, at.x, at.y)
	_tap(g, at.x, at.y)
	expect("ad dia: an ad pays 5, and a second tap while it opens pays nothing", g.dia == 5 and g.ad_dia_left() == 5 and g.ad_dia_at > 0)
	for n in 6:
		g.ad_dia_asked = -9.0
		_tap(g, at.x, at.y)
	expect("ad dia: six a day, 30 diamonds, then none", g.dia == 30 and g.ad_dia_left() == 0 and g.ad_dia_n == 6 and not g.ad_dia_pay() and g.dia == 30)
	expect("ad dia: a tap with none left says when", g.say_note.get("t") == "내일 다시 받을 수 있어요")
	drop(g)
	g = fresh()
	expect("ad dia: the save keeps today's count", g.dia == 30 and g.ad_dia_n == 6 and g.ad_dia_day == test_day() and g.ad_dia_left() == 0)
	var day := test_day() + 1
	g.day_now = func() -> int: return day
	g.ads.fake = true
	expect("ad dia: the next day counts from 6 again", g.ad_dia_left() == 6 and g.ad_dia_pay() and g.ad_dia_n == 1 and g.ad_dia_day == day and g.dia == 35)
	g.ads.fake = false
	g.bought = ["noads"]
	g.tutor = 2
	g.go_home()
	g.frame(.016)
	g.ad_dia_asked = -9.0
	_tap(g, at.x, at.y)
	expect("ad dia: the no-ads pack pays at once, without an ad", g.dia == 40 and g.ad_dia_left() == 4)
	g.ad_dia_n = 6
	g.ad_dia_asked = -9.0
	_tap(g, at.x, at.y)
	expect("ad dia: the no-ads pack still has the six a day", g.dia == 40 and g.ad_dia_left() == 0)
	drop(g)
	put(SAVE, "{\"dia\":7,\"tutor\":2}")
	g = fresh()
	expect("ad dia: a save from before has the whole day", g.dia == 7 and g.ad_dia_left() == 6 and g.ad_dia_n == 0)
	drop(g)
	put(SAVE, "{\"ad_dia_day\":\"x\",\"ad_dia_n\":-3}")
	g = fresh()
	expect("ad dia: broken counts read as none", g.ad_dia_day == 0 and g.ad_dia_n == 0 and g.ad_dia_left() == 6)
	drop(g)
	clear()


func _qa_round() -> void:
	clear()
	var g := fresh()
	g.tutor = 2
	g.plays = 1
	g.start({})
	var new_player: bool = g.first and g.first_look()
	g.plays = 30
	expect("qa: the first dash guide is for a new player's first runs, not an old player", new_player and g.first and not g.first_look())
	g.frame(0)
	drop(g)
	# A rank only once someone else is on the board.
	clear()
	g = fresh()
	g.start({})
	g.score = 500
	g.room = 3
	g.board_submit()
	var alone: bool = not g.board_rivals() and g.board_place().size() > 0
	g.board_open().runs.append({"name": "친구", "score": 900, "wave": 6, "hero": 0, "lv": 0, "tre": [], "at": "", "daily": 0})
	expect("qa: no rank when the board holds only this player's runs; a rank once a friend is there", alone and g.board_rivals())
	drop(g)
	# An old save's best goes on a board that never saw it, once.
	clear()
	put(SAVE, JSON.stringify({"high": 12345, "best": 17, "bank": 5}))
	put(BOARD, JSON.stringify({"name": "", "runs": [{"name": "탐험가", "score": 300, "wave": 2, "hero": 0, "at": "2026-12-19T00:00:00Z", "daily": 0}]}))
	g = fresh()
	var rows: Array = g.board_list()
	g.board_save()
	drop(g)
	g = fresh()
	expect("qa: an old best shows on the ranking, once", rows.size() > 0 and rows[0].score == 12345 and g.board_open().runs.filter(func(r: Dictionary) -> bool: return r.score == 12345).size() == 1)
	drop(g)
	clear()
	put(SAVE, JSON.stringify({"high": 800, "best": 5}))
	g = fresh()
	expect("qa: with no board file the best is still there", g.board_list().size() == 1 and g.board_list()[0].score == 800)
	drop(g)
	# Notes wait for a fever to end; a warning does not.
	clear()
	g = _at(3)
	g.fever = 2.0
	g.msg = {}
	g.note("오늘의 임무 완료  +20 코인")
	var waited: bool = g.msg.is_empty() and g.held_notes.size() == 1
	g.note("마지막 하트", g.RED)
	var warned: bool = g.msg.get("t") == "마지막 하트"
	g.msg = {}
	g.fever = 0.0
	g.show_held_note()
	expect("qa: a note waits for the fever to end, a warning shows at once", waited and warned and g.msg.get("t") == "오늘의 임무 완료  +20 코인" and g.held_notes.is_empty())
	drop(g)


## Languages (src/words.gd, lang/*.json): every table has every key, the save keeps the choice, and the matcher
## turns built lines (numbers, names) into whole translations. Korean passes through untouched.
func _words() -> void:
	var keys: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://lang/keys.json"))
	var slot := RegEx.create_from_string("\\{\\d\\}")
	var hangul := RegEx.create_from_string("[가-힣]")
	for code in Words.LANGS.slice(1):
		var table: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://lang/%s.json" % code))
		var lost: Array = []
		for k: String in keys:
			var t: Variant = table.get(k) if table is Dictionary else null
			var want := slot.search_all(k).map(func(m: RegExMatch) -> String: return m.get_string())
			var have := slot.search_all(t).map(func(m: RegExMatch) -> String: return m.get_string()) if t is String else []
			want.sort()
			have.sort()
			if not t is String or (t as String).strip_edges().is_empty() or want != have or hangul.search(t):
				lost.append(k)
		expect("words: %s has every key with its slots (%d missing or off: %s)" % [code, lost.size(), ", ".join(lost.slice(0, 3))], lost.is_empty())
		Words.use(code)
		# A line with slots is drawn with numbers in them, so it is asked that way too.
		var left: Array = keys.keys().filter(func(k: String) -> bool:
			return not Words.knows(slot.sub(k, "3", true) if slot.search(k) else k))
		expect("words: %s leaves no Korean in any key (%s)" % [code, ", ".join(left.slice(0, 3))], left.is_empty())
	Words.use("en")
	var unwarmed: Array = Words.BIG_KEYS.filter(func(k: String) -> bool: return not keys.has(k))
	expect("words: the big-text warm-up lines are all keys (%s)" % ", ".join(unwarmed), unwarmed.is_empty() and Words.big_glyphs().contains("!"))
	var logos := {}
	for code in Words.LANGS:
		Words.use(code)
		logos[code] = Words.logo().get_file()
	Words.use("en")
	expect("words: each language has its title logo (%s)" % str(logos), logos.ko == "logo.webp" and logos.ja == "logo_ja.webp"
		and logos.zh_Hans == "logo_sc.webp" and logos.zh_Hant == "logo_tc.webp"
		and ["en", "es", "pt_BR", "id"].all(func(c: String) -> bool: return logos[c] == "logo_en.webp"))
	expect("words: a number line finds its shape", Words.say("웨이브 12").contains("12") and not hangul.search(Words.say("웨이브 12")))
	expect("words: a foe's move finds both names", not hangul.search(Words.say("태엽 왕의 돌진")))
	expect("words: parts between double spaces", not hangul.search(Words.say("오늘의 도전 성공  +30 코인")))
	expect("words: text without Korean is left alone", Words.say("Lv 5  1,234") == "Lv 5  1,234")
	Words.use("ko")
	expect("words: Korean is untouched", Words.say("웨이브 12") == "웨이브 12" and TranslationServer.get_locale().begins_with("ko"))
	var places := {"ko_KR": "ko", "ja_JP": "ja", "zh_TW": "zh_Hant", "zh_Hant_HK": "zh_Hant", "zh_CN": "zh_Hans", "zh": "zh_Hans",
		"es_MX": "es", "es_ES": "es", "pt_BR": "pt_BR", "pt_PT": "pt_BR", "id_ID": "id", "in_ID": "id", "en_US": "en", "fr_FR": "en", "": "en"}
	var wrong: Array = places.keys().filter(func(p: String) -> bool: return Words.for_locale(p) != places[p])
	expect("words: devices map to languages, others to English (%s)" % ", ".join(wrong), wrong.is_empty())
	# The save: an old one has no language and follows the device; a choice is kept; a broken value is ignored.
	clear()
	put(SAVE, JSON.stringify({"bank": 7}))
	Words.pinned = "ja"
	var g := fresh()
	expect("words: an old save follows the device", Words.wanted == "ja" and g.bank == 7)
	Words.use("es")
	g.save()
	drop(g)
	Words.pinned = "ko"
	g = fresh()
	var kept: Variant = Core.read_json(SAVE)
	expect("words: the choice is kept in the save as a readable code", Words.wanted == "es" and kept is Dictionary and kept.get("lang") == "es")
	drop(g)
	put(SAVE, JSON.stringify({"bank": 7, "lang": "xx"}))
	g = fresh()
	expect("words: an unknown language falls back to the device", Words.wanted == "ko")
	# The settings: the language row sits beside 평가하기, and the picker shows every language.
	g.online.ready = true
	g.online.open("settings")
	var names: Array = g.name_box.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	expect("words: settings show the language in its own name", names.has("한국어"))
	g.online.open("lang")
	var labels: Array = g.name_box.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	expect("words: the picker lists all %d languages" % Words.LANGS.size(), Words.NAMES.values().all(func(n: String) -> bool: return labels.has(n)))
	g.online.close()
	drop(g)
	clear()
	Words.use("ko")
