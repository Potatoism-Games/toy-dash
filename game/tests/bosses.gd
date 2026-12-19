extends Node
## godot --headless --path . res://tests/bosses.tscn -- out.jsonl fight|run seeds [bosses]
## Boss balance probe, one JSON line per try.
## fight: the replay bot meets one boss wave (5 or 10) with the cards a run would have by then, healed every frame.
##   hurts counts the hearts it would have lost, secs how long the boss took.
## run: whole runs from wave 1 with the bot never healed; the deal is set so wave 5 has the boss named, and the
##   line says where the run ended and the hearts lost on waves 5 and 10.

const FIGHTS := [[5, "king"], [5, "box"], [5, "card"], [10, "king"], [10, "box"], [10, "train"],
	[5, "drum"], [10, "top"], [10, "croc"], [15, "music"], [15, "card"], [15, "top"],
	[3, "train"], [3, "crab"], [3, "puffer"], [8, "card"], [8, "frog"], [8, "can"], [8, "crab"]]
const OPENERS := ["old", "king", "box", "card"]
const FRAME_CAP := 60 * 60 * 20


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds: Array = Array(args[2].split(",")).map(func(s: String) -> int: return int(s))
	var openers: Array = Array(args[3].split(",")) if args.size() > 3 else OPENERS
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	for s: int in seeds:
		if args[1] == "fight":
			for pair: Array in FIGHTS:
				if args.size() > 3 and not openers.has(pair[1]):
					continue
				f.store_line(JSON.stringify(_fight(pair[0], pair[1], s)))
		else:
			for kind: String in openers:
				f.store_line(JSON.stringify(_run(kind, s)))
		f.flush()
	f.close()
	get_tree().quit()


func _game(s: int) -> Node2D:
	var g: Node2D = load("res://tests/bosses_bot.gd").new()
	g.prepare({"seed": s})
	add_child(g)
	g.hero = 0
	g.start({})
	g.first = false
	g.bank = 0
	return g


## Also runs on a copy with the old src (no deal there), as a base to compare with.
func _deal(g: Node2D, n: int, kind: String) -> void:
	if not "boss_deal" in g:
		return
	if kind == "old":
		g.boss_deal = -1
		return
	for d in 400:
		g.boss_deal = d
		if (g.mini_kind(n) if n % 5 == 3 and g.has_method("mini_kind") else g.boss_kind(n)) == kind:
			return


func _fight(wave: int, kind: String, s: int) -> Dictionary:
	var g := _game(s * 31 + wave)
	_deal(g, wave, kind)
	g.fixed = false
	g.room = wave - 1
	g.rank = floori(g.room * .8)
	g.stock = g.rank
	g.next_wave()
	var t0: float = g.time
	var frames := 0
	while g.room == wave and g.mode != "rest" and frames < 60 * 120:
		g.play(1, true, null, null)
		g.hp = g.cap
		frames += 1
	var row := {"wave": wave, "boss": kind, "seed": s, "hurts": g.hurts, "secs": snappedf(g.time - t0, .1), "done": g.mode == "rest" or g.room > wave}
	_done(g)
	return row


func _run(kind: String, s: int) -> Dictionary:
	var g := _game(s * 7919 + 1)
	_deal(g, 5, kind)
	g.fixed = false
	g.topup = false
	var frames := 0
	var lost := {}
	var last_hp: int = g.hp
	while g.mode in ["play", "rest", "pick"] and g.room <= 12 and frames < FRAME_CAP:
		g.play(1, true, null, null)
		if g.hp < last_hp and g.room % 5 == 0:
			lost[g.room] = lost.get(g.room, 0) + last_hp - g.hp
		last_hp = g.hp
		frames += 1
	var row := {"opener": kind, "w10": g.boss_kind(10) if "boss_deal" in g else "old", "seed": s, "wave": g.room, "lost5": lost.get(5, 0), "lost10": lost.get(10, 0), "mode": g.mode}
	_done(g)
	return row


func _done(g: Node2D) -> void:
	DirAccess.remove_absolute(g.save_path)
	DirAccess.remove_absolute(g.board_path)
	g.queue_free()
