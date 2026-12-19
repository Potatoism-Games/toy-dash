extends "res://tests/balance_bot.gd"
## tests/track_probe.gd's bot: the smart balance bot that also writes down what hurt it.

var hurt_log: Array = []


func hurt(moving: bool, why := "알 수 없는 공격", src: Pt = null, poison := false, angle := NONE) -> void:
	var before := hp
	super(moving, why, src, poison, angle)
	if hp < before:
		hurt_log.append(why)
