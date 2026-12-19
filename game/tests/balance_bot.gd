extends "res://tests/heroes_bot.gd"
## The heroes bot for tests/balance.gd. A probe run keeps nothing, so it never writes the save.
## With `smart` on, the bot looks at the dash preview in 32 directions and takes the one that strikes and knocks
## out the most, the way a player reads the aim line. Off, it plays exactly like the heroes bot.

var smart := false
## The hero skill: used as soon as it is full and a foe is up, the way a player taps it. Off with `noskill`.
var skills := true
## With `nofever` a combo of 20 starts no fever (the combo still stops at 20), to compare against.
var no_fever := false


func save() -> void:
	pass


func start_fever() -> void:
	if not no_fever:
		super()


func _auto(i: int) -> void:
	super(i)
	if skills and mode == "play" and not dash and not drag and skill_ready() and foes.any(func(e: Foe) -> bool: return e.h > 0):
		use_skill()
	if smart and i % 26 == 0 and _down.size() and _was in ["play", "rest"]:
		var best := -1.0
		var jitter := (i * 7919 % 100) / 100.0
		for j in 32:
			var a := TAU * (j + jitter) / 32
			var s := Step.new()
			s.x = cos(a)
			s.y = sin(a)
			s.left = reach() * .95
			var life := {}
			var hits := 0
			var kos := 0
			for seg: Seg in path(s, p, true):
				if seg.kind == "enemy" and seg.foe:
					hits += 1
					var was: int = life.get(seg.foe, seg.foe.h)
					life[seg.foe] = was - direct_damage(seg.foe, seg)
					if was > 0 and life[seg.foe] <= 0:
						kos += 1
			var score := hits + 2.0 * kos
			if score > best:
				best = score
				_aim = [-95 * cos(a), -95 * sin(a)]
