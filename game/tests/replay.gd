extends "res://src/main.gd"
## Replays a job file frame by frame with fixed time and a seeded random source, and logs every frame.
## Used to compare this version with the web original. Run with tests/replay.tscn.

var rolls := 0
var virtual := 0.0
var _seed := 7
var _i := 0
var _down: Array = []
var _was := ""


func _roll() -> float:
	rolls += 1
	_seed = (_seed + 0x6D2B79F5) & 0xFFFFFFFF
	var t := _seed
	t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF
	t ^= (t + ((t ^ (t >> 7)) * (t | 61) & 0xFFFFFFFF)) & 0xFFFFFFFF
	return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0


func prepare(job: Dictionary) -> void:
	_seed = int(job.get("seed", 7))
	show_title = false
	# Tests open on the lobby, so the first-launch story (src/intro.gd) counts as seen; checks.gd _intro turns it back on.
	intro_seen = true
	rnd = _roll
	now_ms = func() -> float: return virtual
	save_path = "user://test_save_%d.json" % OS.get_process_id()
	board_path = "user://test_board_%d.json" % OS.get_process_id()
	for pair in [["save", save_path], ["board", board_path]]:
		DirAccess.remove_absolute(pair[1])
		if job.has(pair[0]):
			var file := FileAccess.open(pair[1], FileAccess.WRITE)
			file.store_string(JSON.stringify(job[pair[0]]))


func _process(_delta: float) -> void:
	pass


func _leave() -> void:
	pass


func play(frames: int, auto: bool, tap: Variant, hold: Variant) -> Array:
	var out := []
	for n in frames:
		var i := _i
		_i += 1
		if tap:
			if n == 2:
				touch_down(1, Pt.new(tap[0], tap[1]))
			if n == 4:
				touch_up(1, Pt.new(tap[0], tap[1]))
		if hold:
			if n == 2:
				touch_down(1, Pt.new(210, 600))
			if n >= 3 and n < 9:
				touch_move(1, Pt.new(210 + hold[0] * (n - 2) / 6.0, 600 + hold[1] * (n - 2) / 6.0))
			if hold.size() > 2 and hold[2] and n == 16:
				touch_up(1, Pt.new(210 + hold[0], 600 + hold[1]))
		if auto:
			_auto(i)
		virtual += 16
		frame(.016)
		var sum := 0.0
		for e in foes:
			sum += e.x + e.y * 2 + e.h * 1000
		out.append("%d %s %d %d %d %.4f %.4f %d %.3f %d %d %.2f %d %d" % [i, mode, room, hp, score, p.x, p.y, foes.size(), sum, shots.size(), gems.size(), xp, charges, rolls])
	return out


## Rounds positions between dashes. Both engines differ in the last digit of sin and cos, and bounces amplify it.
func _settle() -> void:
	for o in [p] + foes + shots + gems + items + portals:
		for key in ["x", "y", "angle", "vx", "vy", "fan", "turn"]:
			if key in o:
				o.set(key, floorf(o.get(key) * 1e4 + .5) / 1e4)


func _auto(i: int) -> void:
	if not dash:
		_settle()
	var m := i % 26
	if m == 0:
		if mode == "pick" and ui_time - reveal > .5 and choices.size():
			var n := (i / 26) % choices.size()
			# Start boons: an upgrade to start with, else a heart, else the first.
			if BOONS.has(choices[0]):
				n = maxi(0, choices.find(BOON_AUG) if choices.has(BOON_AUG) else choices.find(BOON_HEART))
			# Relics: the first card.
			elif choices[0] >= RELIC:
				n = 0
			var at := card_spot(n, choices.size()) + Vector2(86, 113) if choices[0] >= 0 else Vector2(210, 344 + 116 * n)
			_down = [at.x, at.y]
		elif mode == "revive":
			_down = [270, 505]
		elif mode == "play" or mode == "rest":
			var a := float(i)
			for e in foes:
				if e.h > 0:
					a = atan2(p.y - e.y, p.x - e.x) + (i * 7919 % 100 - 50) / 260.0
					break
			_aim = [95 * cos(a), 95 * sin(a)]
			_down = [210, 600]
		if _down.size():
			_was = mode
			touch_down(1, Pt.new(_down[0], _down[1]))
	if _down.size() and _was in ["play", "rest"] and m > 0 and m < 7:
		touch_move(1, Pt.new(210 + _aim[0] * m / 6, 600 + _aim[1] * m / 6))
	if _down.size() and m == 12:
		if _was in ["play", "rest"]:
			touch_up(1, Pt.new(210 + _aim[0], 600 + _aim[1]))
		else:
			touch_up(1, Pt.new(_down[0], _down[1]))
		_down = []
	if hp > 0 and hp < 3 and i % 200 == 0:
		hp = cap


var _aim := [0.0, 0.0]
